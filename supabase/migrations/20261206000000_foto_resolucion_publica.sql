-- =====================================================================
-- Mostrar al ciudadano la foto de cómo quedó su reporte resuelto
--
-- Cómo aplicarlo: copia todo este archivo en Supabase > SQL Editor y
-- ejecútalo una sola vez (después de 20261205000000). Se puede volver a
-- ejecutar sin romper nada. Aplícalo ANTES de publicar la versión nueva
-- de la app: la app nueva pide la columna foto_resolucion.
--
-- Idea:
--   * Cuando el admin aprueba una solicitud de cierre, la foto de
--     evidencia se guarda en reportes.foto_resolucion.
--   * La vista pública y la consulta por folio la muestran solo si el
--     reporte está "resuelto".
--   * El bucket "evidencias" sigue siendo privado. Una política nueva deja
--     que cualquiera pida una URL firmada SOLO de las fotos que son la
--     foto de resolución de un reporte resuelto. Las evidencias
--     pendientes o rechazadas siguen sin verse.
-- =====================================================================

begin;

-- ---------------------------------------------------------------------
-- 1. Columna nueva y relleno con los cierres que ya se aprobaron
-- ---------------------------------------------------------------------
alter table public.reportes
  add column if not exists foto_resolucion text check (foto_resolucion like 'evidencias/%');

-- Para cada reporte se toma la foto del último cierre aprobado.
-- "distinct on" se queda con el primer renglón de cada reporte según el
-- order by (o sea, el más reciente). Se apaga el trigger para no cambiar
-- el updated_at de esos reportes.
alter table public.reportes disable trigger proteger_campos_reporte;

update public.reportes r
set foto_resolucion = s.foto_path
from (
  select distinct on (reporte_id) reporte_id, foto_path
  from public.solicitudes
  where tipo = 'cierre' and estado = 'aprobada' and foto_path is not null
  order by reporte_id, revisado_at desc
) s
where s.reporte_id = r.id
  and r.foto_resolucion is null;

alter table public.reportes enable trigger proteger_campos_reporte;


-- ---------------------------------------------------------------------
-- 2. Un reporte nuevo nunca trae foto de resolución
-- ---------------------------------------------------------------------
-- Es la misma función de 20261204000000, con una línea nueva en el insert
-- (para que nadie cree un reporte apuntando a una evidencia ajena).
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
    new.departamento_id := (
      select departamento_id from public.categorias where id = new.categoria_id
    );
    new.foto_resolucion := null;  -- nuevo
  else
    new.usuario_id := old.usuario_id;
    new.created_at := old.created_at;
    new.folio := old.folio;
    if pg_trigger_depth() = 1 then
      new.estado := old.estado;
    end if;
  end if;
  new.updated_at := now();
  return new;
end;
$$;


-- ---------------------------------------------------------------------
-- 3. Al aprobar un cierre, su foto pasa a ser la foto de resolución
-- ---------------------------------------------------------------------
-- Es la misma función de 20261204000000, con un update nuevo marcado abajo.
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
    -- Nuevo: la foto de la evidencia queda como foto de resolución
    update public.reportes set foto_resolucion = s.foto_path where id = s.reporte_id;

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


-- ---------------------------------------------------------------------
-- 4. La vista pública trae la foto de resolución (solo si está resuelto)
-- ---------------------------------------------------------------------
-- Es la misma vista de la migración del folio. "create or replace" solo
-- deja agregar columnas al final, por eso va hasta abajo.
create or replace view public.reportes_publicos as
select
  id,
  titulo,
  descripcion,
  estado,
  categoria_id,
  created_at,
  round(lat::numeric, 3)::double precision as lat,
  round(lng::numeric, 3)::double precision as lng,
  case when estado in ('en_revision', 'en_proceso', 'resuelto') then foto_path end as foto_path,
  case when estado in ('en_revision', 'en_proceso', 'resuelto') then direccion end as direccion,
  folio,
  case when estado = 'resuelto' then foto_resolucion end as foto_resolucion
from public.reportes
where estado <> 'rechazado';

grant select on public.reportes_publicos to anon, authenticated;


-- ---------------------------------------------------------------------
-- 5. La consulta por folio también la devuelve
-- ---------------------------------------------------------------------
-- Es la misma función de la migración del folio, con 'foto_resolucion'
-- agregado en el resultado de los reportes normales (los rechazados no
-- cambian).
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
  resultado jsonb;
begin
  select id, estado, folio, created_at
  into v_id, v_estado, v_folio, v_creado
  from public.reportes
  where folio = upper(trim(p_folio));

  if v_id is null then
    return null;
  end if;

  if v_estado = 'rechazado' then
    return jsonb_build_object(
      'folio', v_folio,
      'estado', v_estado,
      'created_at', v_creado,
      'historial', coalesce((
        select jsonb_agg(
          jsonb_build_object('id', a.id, 'estado', a.estado, 'comentario', null, 'created_at', a.created_at)
          order by a.created_at
        )
        from public.actualizaciones a
        where a.reporte_id = v_id
      ), '[]'::jsonb)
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
    'historial', coalesce((
      select jsonb_agg(
        jsonb_build_object('id', a.id, 'estado', a.estado, 'comentario', a.comentario, 'created_at', a.created_at)
        order by a.created_at
      )
      from public.actualizaciones a
      where a.reporte_id = v_id
    ), '[]'::jsonb)
  )
  into resultado
  from public.reportes_publicos p
  left join public.categorias c on c.id = p.categoria_id
  where p.id = v_id;

  return resultado;
end;
$$;


-- ---------------------------------------------------------------------
-- 6. Storage: cualquiera puede ver la foto de resolución de un reporte resuelto
-- ---------------------------------------------------------------------
-- "security definer" porque los anónimos no pueden leer la tabla reportes
-- y la política necesita revisarla.
create or replace function public.es_foto_resolucion_publica(p_ruta text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.reportes
    where foto_resolucion = p_ruta and estado = 'resuelto'
  );
$$;

drop policy if exists "Fotos de resolución visibles para todos" on storage.objects;
create policy "Fotos de resolución visibles para todos"
  on storage.objects for select to anon, authenticated
  using (
    bucket_id = 'evidencias'
    and public.es_foto_resolucion_publica(name)
  );

commit;

notify pgrst, 'reload schema';
