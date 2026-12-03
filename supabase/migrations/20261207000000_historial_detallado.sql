-- =====================================================================
-- Historial más claro: quién hizo cada paso
--
-- Cómo aplicarlo: copia todo este archivo en Supabase > SQL Editor y
-- ejecútalo una sola vez (después de 20261206000000). Se puede volver a
-- ejecutar sin romper nada. Aplícalo ANTES de publicar la app nueva.
--
-- Antes, en el historial todo salía como "Municipio:". Ahora cada paso
-- guarda:
--   * tipo:            'estado' (cambio de estado, como siempre) o
--                      'asignacion' (el reporte se asignó a un departamento)
--   * origen:          'funcionario', 'admin' o 'sistema' (automático)
--   * departamento_id: el departamento del reporte en ese momento
--   * solicitud_id:    si el paso viene de aprobar una solicitud del
--                      funcionario (cierre o rechazo)
-- Con eso la app muestra "Asignado a Alumbrado Público", "Alumbrado
-- Público: ...", "La administración aprobó el cierre", etc.
-- Nunca se muestra el nombre de la persona, solo el departamento.
-- =====================================================================

begin;

-- ---------------------------------------------------------------------
-- 1. Columnas nuevas
-- ---------------------------------------------------------------------
alter table public.actualizaciones
  add column if not exists tipo text not null default 'estado'
    check (tipo in ('estado', 'asignacion'));
alter table public.actualizaciones
  add column if not exists origen text
    check (origen in ('funcionario', 'admin', 'sistema'));
alter table public.actualizaciones
  add column if not exists departamento_id smallint
    references public.departamentos (id) on delete set null;
alter table public.actualizaciones
  add column if not exists solicitud_id bigint
    references public.solicitudes (id) on delete set null;


-- ---------------------------------------------------------------------
-- 2. Una asignación no cambia el estado del reporte
-- ---------------------------------------------------------------------
-- Es la misma función de 20261204000000, con el "if" del principio.
-- Va antes del relleno de abajo para que las asignaciones viejas que se
-- inserten no toquen el estado.
create or replace function public.aplicar_actualizacion()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.tipo = 'asignacion' then
    return new;  -- nuevo: solo queda en el historial
  end if;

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


-- ---------------------------------------------------------------------
-- 3. Rellenar el historial que ya existía
-- ---------------------------------------------------------------------
-- Origen según el rol actual de quien la escribió (si ya no existe, admin)
update public.actualizaciones a
set origen = case when p.rol = 'funcionario' then 'funcionario' else 'admin' end
from public.perfiles p
where p.id = a.autor_id and a.origen is null;

update public.actualizaciones set origen = 'admin' where origen is null;

-- Departamento: el que tiene hoy el reporte
update public.actualizaciones a
set departamento_id = r.departamento_id
from public.reportes r
where r.id = a.reporte_id and a.departamento_id is null;

-- Pasos que salieron de aprobar una solicitud. resolver_solicitud guarda
-- revisado_at y created_at en la misma transacción, por eso la hora es
-- exactamente la misma.
update public.actualizaciones a
set solicitud_id = s.id
from public.solicitudes s
where a.solicitud_id is null
  and s.reporte_id = a.reporte_id
  and s.estado = 'aprobada'
  and a.created_at = s.revisado_at
  and (
       (s.tipo = 'cierre'  and a.estado = 'resuelto')
    or (s.tipo = 'rechazo' and a.estado = 'rechazado')
  );

-- La asignación inicial de los reportes que ya tienen departamento
-- (con la fecha en que se creó el reporte)
insert into public.actualizaciones (reporte_id, estado, tipo, origen, departamento_id, autor_id, created_at)
select r.id, 'pendiente', 'asignacion', 'sistema', r.departamento_id, null, r.created_at
from public.reportes r
where r.departamento_id is not null
  and not exists (
    select 1 from public.actualizaciones a
    where a.reporte_id = r.id and a.tipo = 'asignacion'
  );


-- ---------------------------------------------------------------------
-- 4. Llenar origen y departamento solos en cada paso nuevo
-- ---------------------------------------------------------------------
-- La app no puede mandar estas columnas (ver los permisos del punto 7),
-- así que siempre las calcula la base de datos.
create or replace function public.completar_actualizacion()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  -- En las asignaciones el origen lo pone registrar_asignacion()
  if new.tipo = 'estado' then
    if public.es_funcionario() then
      new.origen := 'funcionario';
    elsif public.es_admin() then
      new.origen := 'admin';
    else
      new.origen := 'sistema';
    end if;
  end if;

  new.departamento_id := (
    select departamento_id from public.reportes where id = new.reporte_id
  );
  return new;
end;
$$;

revoke execute on function public.completar_actualizacion() from public, anon, authenticated;

drop trigger if exists completar_actualizacion on public.actualizaciones;
create trigger completar_actualizacion
  before insert on public.actualizaciones
  for each row execute function public.completar_actualizacion();


-- ---------------------------------------------------------------------
-- 5. Registrar en el historial cada vez que se asigna un departamento
-- ---------------------------------------------------------------------
--   * al crear el reporte (según su categoría)  -> origen 'sistema'
--   * cuando el admin lo cambia o aprueba una devolución -> origen 'admin'
-- "after update of departamento_id" solo se dispara si el update cambia
-- esa columna (no cuando cambia el estado).
create or replace function public.registrar_asignacion()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  if new.departamento_id is null then
    return new;
  end if;
  if tg_op = 'UPDATE' and new.departamento_id is not distinct from old.departamento_id then
    return new;
  end if;

  insert into public.actualizaciones (reporte_id, estado, tipo, origen, autor_id)
  values (
    new.id,
    new.estado,
    'asignacion',
    case when tg_op = 'INSERT' then 'sistema' else 'admin' end,
    auth.uid()
  );
  return new;
end;
$$;

revoke execute on function public.registrar_asignacion() from public, anon, authenticated;

drop trigger if exists registrar_asignacion on public.reportes;
create trigger registrar_asignacion
  after insert or update of departamento_id on public.reportes
  for each row execute function public.registrar_asignacion();


-- ---------------------------------------------------------------------
-- 6. resolver_solicitud guarda de qué solicitud salió el paso
-- ---------------------------------------------------------------------
-- Es la misma función de 20261206000000; lo nuevo es solicitud_id en
-- los dos insert.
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
    update public.reportes set foto_resolucion = s.foto_path where id = s.reporte_id;

    insert into public.actualizaciones (reporte_id, estado, comentario, autor_id, solicitud_id)
    values (s.reporte_id, 'resuelto', left(coalesce(v_respuesta, s.comentario), 1000), auth.uid(), s.id);

  elsif s.tipo = 'rechazo' then
    insert into public.actualizaciones (reporte_id, estado, comentario, autor_id, solicitud_id)
    values (s.reporte_id, 'rechazado', left(coalesce(v_respuesta, s.comentario), 1000), auth.uid(), s.id);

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


-- ---------------------------------------------------------------------
-- 7. Permisos por columna
-- ---------------------------------------------------------------------
-- Desde la app solo se pueden mandar reporte_id, estado y comentario.
-- tipo, origen, departamento_id, solicitud_id y autor_id los pone la base
-- de datos (así nadie puede inventar "aprobado por la administración").
revoke insert on public.actualizaciones from authenticated;
grant insert (reporte_id, estado, comentario) on public.actualizaciones to authenticated;

-- Las columnas nuevas se pueden leer; autor_id sigue oculto
revoke select on public.actualizaciones from anon, authenticated;
grant select (id, reporte_id, estado, comentario, created_at, tipo, origen, departamento_id, solicitud_id)
  on public.actualizaciones to anon, authenticated;


-- ---------------------------------------------------------------------
-- 8. La consulta por folio devuelve los datos nuevos del historial
-- ---------------------------------------------------------------------
-- Es la misma función de 20261206000000; cambia solo cómo se arma cada
-- paso del historial (ahora con tipo, origen, departamento y solicitud).
create or replace function public.consultar_folio(p_folio text)
returns jsonb
language plpgsql
stable
security definer
set search_path = ''
as $$
declare
  v_id uuid;
  v_estado public.estado_reporte;
  v_folio text;
  v_creado timestamptz;
  v_rechazado boolean;
  v_historial jsonb;
  resultado jsonb;
begin
  select id, estado, folio, created_at
  into v_id, v_estado, v_folio, v_creado
  from public.reportes
  where folio = upper(trim(p_folio));

  if v_id is null then
    return null;
  end if;

  v_rechazado := v_estado = 'rechazado';

  -- Historial. En los rechazados no se muestran los comentarios.
  select coalesce(jsonb_agg(
    jsonb_build_object(
      'id', a.id,
      'estado', a.estado,
      'comentario', case when v_rechazado then null else a.comentario end,
      'created_at', a.created_at,
      'tipo', a.tipo,
      'origen', a.origen,
      'solicitud_id', a.solicitud_id,
      'departamento', case when d.id is null then null else jsonb_build_object('nombre', d.nombre) end
    )
    order by a.created_at, a.id
  ), '[]'::jsonb)
  into v_historial
  from public.actualizaciones a
  left join public.departamentos d on d.id = a.departamento_id
  where a.reporte_id = v_id;

  if v_rechazado then
    return jsonb_build_object(
      'folio', v_folio,
      'estado', v_estado,
      'created_at', v_creado,
      'historial', v_historial
    );
  end if;

  select jsonb_build_object(
    'folio', p.folio,
    'titulo', p.titulo,
    'descripcion', p.descripcion,
    'estado', p.estado,
    'created_at', p.created_at,
    'foto_path', p.foto_path,
    'direccion', p.direccion,
    'foto_resolucion', p.foto_resolucion,
    'categoria', jsonb_build_object('nombre', c.nombre, 'color', c.color),
    'historial', v_historial
  )
  into resultado
  from public.reportes_publicos p
  left join public.categorias c on c.id = p.categoria_id
  where p.id = v_id;

  return resultado;
end;
$$;

commit;

notify pgrst, 'reload schema';
