-- =====================================================================
-- El admin solo supervisa los reportes que ya tienen departamento
--
-- Cómo aplicarlo: copia todo este archivo en Supabase > SQL Editor y
-- ejecútalo una sola vez (después de 20261203000001). Se puede volver a
-- ejecutar sin romper nada.
--
-- Antes, el admin podía poner cualquier estado (incluso "resuelto") a
-- cualquier reporte, saltándose al funcionario y a la evidencia. Ahora:
--   * Reporte CON departamento: el admin solo puede marcarlo "en revisión"
--     (si está pendiente) o rechazarlo. El avance lo publica el
--     funcionario y el cierre llega al aprobar su solicitud con evidencia.
--   * Reporte SIN departamento (ej. categoría "Otro"): el admin lo maneja
--     completo, como antes.
--   * Para todos: el estado solo cambia publicando una actualización, así
--     el historial siempre coincide con el estado del reporte.
-- =====================================================================

begin;

-- ---------------------------------------------------------------------
-- 1. Qué actualizaciones puede publicar el admin
-- ---------------------------------------------------------------------
-- Dentro del "exists", las columnas de la actualización nueva se escriben
-- como actualizaciones.estado para no confundirlas con r.estado (el
-- estado actual del reporte).
drop policy if exists "Admins publican actualizaciones" on public.actualizaciones;
create policy "Admins publican actualizaciones"
  on public.actualizaciones for insert to authenticated
  with check (
    public.es_admin()
    and autor_id = (select auth.uid())
    and exists (
      select 1 from public.reportes r
      where r.id = actualizaciones.reporte_id
        and (
          -- sin departamento: puede todo
          r.departamento_id is null
          -- con departamento: rechazarlo...
          or actualizaciones.estado = 'rechazado'
          -- ...o marcarlo revisado si sigue pendiente
          or (actualizaciones.estado = 'en_revision' and r.estado = 'pendiente')
        )
    )
  );


-- ---------------------------------------------------------------------
-- 2. El estado no se puede cambiar con un update directo a reportes
-- ---------------------------------------------------------------------
-- Es la misma función de la migración anterior, con un bloque nuevo en
-- el update. pg_trigger_depth() dice cuántos triggers hay "encimados":
--   * 1 = el update vino directo del cliente -> el estado no se toca
--   * 2 = el update lo hizo el trigger aplicar_actualizacion (alguien
--         publicó una actualización) -> sí se permite
create or replace function public.proteger_campos_reporte()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  numero bigint;
begin
  if tg_op = 'INSERT' then
    new.estado := 'pendiente';
    new.usuario_id := auth.uid();
    new.created_at := now();
    numero := nextval('public.reportes_folio_seq');
    new.folio := 'MGD-' || lpad(numero::text, greatest(4, length(numero::text)), '0');
    -- Departamento según la categoría (null si la categoría no tiene)
    new.departamento_id := (
      select departamento_id from public.categorias where id = new.categoria_id
    );
  else
    new.usuario_id := old.usuario_id;
    new.created_at := old.created_at;
    new.folio := old.folio;
    -- El estado solo cambia publicando una actualización
    if pg_trigger_depth() = 1 then
      new.estado := old.estado;
    end if;
  end if;
  new.updated_at := now();
  return new;
end;
$$;


-- ---------------------------------------------------------------------
-- 3. Al cerrar un reporte, las solicitudes pendientes se dan por rechazadas
-- ---------------------------------------------------------------------
-- Por si el admin rechaza el reporte mientras el funcionario esperaba
-- respuesta: así la solicitud no se queda colgada en la bandeja.
-- (resolver_solicitud marca su solicitud como aprobada ANTES de publicar
-- la actualización, así que a esa no le afecta.)
create or replace function public.aplicar_actualizacion()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.reportes set estado = new.estado where id = new.reporte_id;

  if new.estado in ('resuelto', 'rechazado') then
    update public.solicitudes
    set estado = 'rechazada',
        respuesta_admin = 'El reporte se cerró antes de revisar esta solicitud',
        revisado_por = new.autor_id,
        revisado_at = now()
    where reporte_id = new.reporte_id and estado = 'pendiente';
  end if;

  return new;
end;
$$;

revoke execute on function public.aplicar_actualizacion() from public, anon, authenticated;


-- ---------------------------------------------------------------------
-- 4. resolver_solicitud: no aprobar cierres o rechazos de reportes cerrados
-- ---------------------------------------------------------------------
-- Es la misma función de la migración anterior, con un "if" nuevo
-- marcado abajo.
create or replace function public.resolver_solicitud(
  p_id bigint,
  p_aprobar boolean,
  p_respuesta text default null,
  p_departamento smallint default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  s public.solicitudes%rowtype;
  v_respuesta text;
begin
  if not public.es_admin() then
    raise exception 'Solo los admins pueden resolver solicitudes';
  end if;

  select * into s from public.solicitudes where id = p_id for update;

  if s.id is null then
    raise exception 'La solicitud no existe';
  end if;
  if s.estado <> 'pendiente' then
    raise exception 'Esta solicitud ya fue resuelta';
  end if;

  -- Nuevo: un reporte cerrado no se puede volver a cerrar o rechazar
  if p_aprobar and s.tipo in ('cierre', 'rechazo') and exists (
    select 1 from public.reportes
    where id = s.reporte_id and estado in ('resuelto', 'rechazado')
  ) then
    raise exception 'El reporte ya está cerrado';
  end if;

  v_respuesta := nullif(trim(coalesce(p_respuesta, '')), '');

  if not p_aprobar then
    if v_respuesta is null then
      raise exception 'Escribe por qué rechazas la solicitud';
    end if;
    update public.solicitudes
    set estado = 'rechazada', respuesta_admin = left(v_respuesta, 1000),
        revisado_por = auth.uid(), revisado_at = now()
    where id = p_id;
    return;
  end if;

  update public.solicitudes
  set estado = 'aprobada', respuesta_admin = left(v_respuesta, 1000),
      revisado_por = auth.uid(), revisado_at = now()
  where id = p_id;

  if s.tipo = 'cierre' then
    insert into public.actualizaciones (reporte_id, estado, comentario, autor_id)
    values (s.reporte_id, 'resuelto', left(coalesce(v_respuesta, s.comentario), 1000), auth.uid());

  elsif s.tipo = 'rechazo' then
    insert into public.actualizaciones (reporte_id, estado, comentario, autor_id)
    values (s.reporte_id, 'rechazado', left(coalesce(v_respuesta, s.comentario), 1000), auth.uid());

  elsif s.tipo = 'devolucion' then
    if p_departamento is null then
      raise exception 'Elige a qué departamento se reasigna el reporte';
    end if;
    if not exists (select 1 from public.departamentos where id = p_departamento) then
      raise exception 'El departamento no existe';
    end if;
    update public.reportes set departamento_id = p_departamento where id = s.reporte_id;
  end if;
end;
$$;

commit;

notify pgrst, 'reload schema';
