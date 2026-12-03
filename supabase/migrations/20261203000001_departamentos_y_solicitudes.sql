-- =====================================================================
-- Departamentos, funcionarios y solicitudes con evidencia
--
-- Cómo aplicarlo: copia todo este archivo en Supabase > SQL Editor y
-- ejecútalo una sola vez, DESPUÉS de 20261203000000_rol_funcionario.sql.
-- Se puede volver a ejecutar sin romper nada.
--
-- Idea general:
--   * Cada reporte pertenece a un departamento del ayuntamiento. Se asigna
--     solo según la categoría y el admin lo puede cambiar.
--   * Un funcionario (perfiles.rol = 'funcionario') pertenece a un
--     departamento y solo ve los reportes de ese departamento.
--   * El funcionario puede publicar avances (pasa el reporte a
--     "en_proceso"), pero NO puede cerrarlo. Para cerrarlo, rechazarlo o
--     devolverlo manda una "solicitud" y un admin la aprueba o la rechaza.
--   * Para pedir el cierre tiene que mandar evidencia: foto o folio
--     interno (número de orden de trabajo del departamento).
--   * Todo lo que hace el funcionario pasa por funciones (RPC) que revisan
--     los permisos. No tiene permiso de escribir directo en las tablas.
-- =====================================================================

begin;

-- ---------------------------------------------------------------------
-- 1. Departamentos
-- ---------------------------------------------------------------------
create table if not exists public.departamentos (
  id smallint generated always as identity primary key,
  nombre text not null unique check (char_length(trim(nombre)) between 3 and 80),
  activo boolean not null default true
);

insert into public.departamentos (nombre) values
  ('Obras Públicas'),
  ('Alumbrado Público'),
  ('Limpia'),
  ('Agua Potable'),
  ('Vialidad'),
  ('Parques y Jardines')
on conflict (nombre) do nothing;

alter table public.departamentos enable row level security;
revoke all on public.departamentos from anon, authenticated;
grant select on public.departamentos to anon, authenticated;
grant insert, update, delete on public.departamentos to authenticated;

drop policy if exists "Departamentos visibles para todos" on public.departamentos;
create policy "Departamentos visibles para todos"
  on public.departamentos for select to anon, authenticated
  using (true);

drop policy if exists "Admins gestionan departamentos" on public.departamentos;
create policy "Admins gestionan departamentos"
  on public.departamentos for all to authenticated
  using (public.es_admin()) with check (public.es_admin());


-- ---------------------------------------------------------------------
-- 2. Columnas nuevas: departamento en categorías, perfiles y reportes
-- ---------------------------------------------------------------------
alter table public.categorias
  add column if not exists departamento_id smallint references public.departamentos (id) on delete set null;

alter table public.perfiles
  add column if not exists departamento_id smallint references public.departamentos (id) on delete set null;

alter table public.reportes
  add column if not exists departamento_id smallint references public.departamentos (id) on delete set null;

create index if not exists reportes_departamento_idx on public.reportes (departamento_id);

-- Departamento por defecto de cada categoría. "otro" queda sin
-- departamento: esos reportes los asigna el admin a mano.
update public.categorias c
set departamento_id = d.id
from public.departamentos d
where c.departamento_id is null
  and (
       (c.slug = 'baches'       and d.nombre = 'Obras Públicas')
    or (c.slug = 'mobiliario'   and d.nombre = 'Obras Públicas')
    or (c.slug = 'alumbrado'    and d.nombre = 'Alumbrado Público')
    or (c.slug = 'basura'       and d.nombre = 'Limpia')
    or (c.slug = 'agua'         and d.nombre = 'Agua Potable')
    or (c.slug = 'senalizacion' and d.nombre = 'Vialidad')
    or (c.slug = 'zonas-verdes' and d.nombre = 'Parques y Jardines')
  );

-- Los reportes que ya existían toman el departamento de su categoría.
-- Se apaga el trigger un momento para no cambiar su updated_at.
alter table public.reportes disable trigger proteger_campos_reporte;

update public.reportes r
set departamento_id = c.departamento_id
from public.categorias c
where c.id = r.categoria_id
  and r.departamento_id is null;

alter table public.reportes enable trigger proteger_campos_reporte;


-- ---------------------------------------------------------------------
-- 3. El trigger que protege campos ahora también pone el departamento
-- ---------------------------------------------------------------------
-- Es la misma función de la migración del folio, con un "select" nuevo
-- al insertar. Así el cliente no puede elegir el departamento.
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
  end if;
  new.updated_at := now();
  return new;
end;
$$;


-- ---------------------------------------------------------------------
-- 4. Funciones de ayuda para las políticas
-- ---------------------------------------------------------------------
-- Igual que es_admin(): "security definer" para leer perfiles sin
-- recursión en la RLS.
create or replace function public.es_funcionario()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.perfiles
    where id = (select auth.uid()) and rol = 'funcionario'
  );
$$;

-- Departamento del funcionario que tiene la sesión abierta.
-- Devuelve null si no es funcionario (así un ciudadano o admin con
-- departamento_id puesto por error no ve nada de más).
create or replace function public.mi_departamento()
returns smallint
language sql
stable
security definer
set search_path = ''
as $$
  select departamento_id from public.perfiles
  where id = (select auth.uid()) and rol = 'funcionario';
$$;


-- ---------------------------------------------------------------------
-- 5. RLS: el funcionario lee los reportes de su departamento
-- ---------------------------------------------------------------------
-- Solo lectura. No le damos permiso de update: todo cambio pasa por las
-- funciones de abajo.
drop policy if exists "Funcionarios ven los reportes de su departamento" on public.reportes;
create policy "Funcionarios ven los reportes de su departamento"
  on public.reportes for select to authenticated
  using (departamento_id = public.mi_departamento());


-- ---------------------------------------------------------------------
-- 6. El trigger de actualizaciones pasa a "security definer"
-- ---------------------------------------------------------------------
-- Antes corría con los permisos de quien insertaba. Si alguien sin
-- permiso de UPDATE en reportes insertaba una actualización, el estado
-- no cambiaba y no salía ningún error. Ahora el cambio de estado siempre
-- se aplica. (Quién puede insertar lo sigue controlando la RLS de
-- actualizaciones: solo admins, o las funciones de abajo.)
create or replace function public.aplicar_actualizacion()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  update public.reportes set estado = new.estado where id = new.reporte_id;
  return new;
end;
$$;

revoke execute on function public.aplicar_actualizacion() from public, anon, authenticated;


-- ---------------------------------------------------------------------
-- 7. Solicitudes del funcionario (cierre, rechazo, devolución)
-- ---------------------------------------------------------------------
do $$
begin
  if not exists (select 1 from pg_type where typname = 'tipo_solicitud') then
    create type public.tipo_solicitud as enum ('cierre', 'rechazo', 'devolucion');
  end if;
  if not exists (select 1 from pg_type where typname = 'estado_solicitud') then
    create type public.estado_solicitud as enum ('pendiente', 'aprobada', 'rechazada');
  end if;
end;
$$;

create table if not exists public.solicitudes (
  id bigint generated always as identity primary key,
  reporte_id uuid not null references public.reportes (id) on delete cascade,
  funcionario_id uuid references auth.users (id) on delete set null,
  tipo public.tipo_solicitud not null,
  comentario text not null check (char_length(trim(comentario)) between 3 and 1000),
  foto_path text check (foto_path like 'evidencias/%'),
  folio_interno text check (char_length(folio_interno) <= 50),
  estado public.estado_solicitud not null default 'pendiente',
  respuesta_admin text check (char_length(respuesta_admin) <= 1000),
  revisado_por uuid references auth.users (id) on delete set null,
  revisado_at timestamptz,
  created_at timestamptz not null default now(),

  -- Para pedir el cierre hace falta evidencia: foto o folio interno
  constraint cierre_con_evidencia check (
    tipo <> 'cierre' or foto_path is not null or folio_interno is not null
  )
);

create index if not exists solicitudes_reporte_idx on public.solicitudes (reporte_id, created_at);
create index if not exists solicitudes_estado_idx on public.solicitudes (estado);

-- Solo puede haber UNA solicitud pendiente por reporte
create unique index if not exists solicitudes_una_pendiente
  on public.solicitudes (reporte_id) where estado = 'pendiente';

alter table public.solicitudes enable row level security;
revoke all on public.solicitudes from anon, authenticated;
-- Solo lectura desde la app. Crear y resolver se hace con las funciones.
grant select on public.solicitudes to authenticated;

drop policy if exists "Admins ven todas las solicitudes" on public.solicitudes;
create policy "Admins ven todas las solicitudes"
  on public.solicitudes for select to authenticated
  using (public.es_admin());

-- El funcionario ve las solicitudes de los reportes de su departamento
-- (incluidas las de un compañero del mismo departamento).
drop policy if exists "Funcionarios ven las solicitudes de su departamento" on public.solicitudes;
create policy "Funcionarios ven las solicitudes de su departamento"
  on public.solicitudes for select to authenticated
  using (
    exists (
      select 1 from public.reportes r
      where r.id = reporte_id
        and r.departamento_id = public.mi_departamento()
    )
  );


-- ---------------------------------------------------------------------
-- 8. Funciones (RPC) del funcionario
-- ---------------------------------------------------------------------
-- Todas son "security definer": corren con permisos de dueño, así que
-- ellas mismas revisan quién llama. Los mensajes de error (raise) son
-- los que ve el usuario en pantalla.

-- Publicar un avance: el reporte pasa a "en_proceso" con un comentario
-- que ve el ciudadano en el historial.
create or replace function public.publicar_avance(p_reporte uuid, p_comentario text)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_estado public.estado_reporte;
  v_depto smallint;
begin
  if not public.es_funcionario() then
    raise exception 'Solo los funcionarios pueden publicar avances';
  end if;

  select estado, departamento_id into v_estado, v_depto
  from public.reportes where id = p_reporte;

  if v_depto is null or v_depto <> public.mi_departamento() then
    raise exception 'Este reporte no es de tu departamento';
  end if;
  if v_estado in ('resuelto', 'rechazado') then
    raise exception 'El reporte ya está cerrado';
  end if;
  if char_length(trim(coalesce(p_comentario, ''))) < 3 then
    raise exception 'Escribe un comentario del avance';
  end if;

  insert into public.actualizaciones (reporte_id, estado, comentario, autor_id)
  values (p_reporte, 'en_proceso', left(trim(p_comentario), 1000), auth.uid());
end;
$$;

-- Mandar una solicitud de cierre, rechazo o devolución.
-- Devuelve el id de la solicitud nueva.
create or replace function public.crear_solicitud(
  p_reporte uuid,
  p_tipo public.tipo_solicitud,
  p_comentario text,
  p_foto_path text default null,
  p_folio_interno text default null
)
returns bigint
language plpgsql
security definer
set search_path = ''
as $$
declare
  v_estado public.estado_reporte;
  v_depto smallint;
  v_foto text;
  v_folio text;
  v_id bigint;
begin
  if not public.es_funcionario() then
    raise exception 'Solo los funcionarios pueden mandar solicitudes';
  end if;

  select estado, departamento_id into v_estado, v_depto
  from public.reportes where id = p_reporte;

  if v_depto is null or v_depto <> public.mi_departamento() then
    raise exception 'Este reporte no es de tu departamento';
  end if;
  if v_estado in ('resuelto', 'rechazado') then
    raise exception 'El reporte ya está cerrado';
  end if;
  if exists (select 1 from public.solicitudes where reporte_id = p_reporte and estado = 'pendiente') then
    raise exception 'Ya hay una solicitud esperando la aprobación del admin';
  end if;
  if char_length(trim(coalesce(p_comentario, ''))) < 3 then
    raise exception 'Escribe un comentario';
  end if;

  -- Textos vacíos cuentan como "no mandó nada"
  v_foto := nullif(trim(coalesce(p_foto_path, '')), '');
  v_folio := nullif(trim(coalesce(p_folio_interno, '')), '');

  if v_foto is not null and v_foto not like 'evidencias/%' then
    raise exception 'La foto de evidencia no es válida';
  end if;
  if p_tipo = 'cierre' and v_foto is null and v_folio is null then
    raise exception 'Para pedir el cierre necesitas una foto o un folio interno';
  end if;

  insert into public.solicitudes (reporte_id, funcionario_id, tipo, comentario, foto_path, folio_interno)
  values (p_reporte, auth.uid(), p_tipo, left(trim(p_comentario), 1000), v_foto, left(v_folio, 50))
  returning id into v_id;

  return v_id;
end;
$$;


-- ---------------------------------------------------------------------
-- 9. Funciones (RPC) del admin
-- ---------------------------------------------------------------------

-- Aprobar o rechazar una solicitud.
--   * cierre aprobado     -> el reporte queda "resuelto"
--   * rechazo aprobado    -> el reporte queda "rechazado"
--   * devolución aprobada -> el reporte pasa a p_departamento
-- Si se rechaza la solicitud, el reporte no cambia y el funcionario ve
-- la respuesta del admin.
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

  -- "for update" bloquea la fila por si dos admins la resuelven a la vez
  select * into s from public.solicitudes where id = p_id for update;

  if s.id is null then
    raise exception 'La solicitud no existe';
  end if;
  if s.estado <> 'pendiente' then
    raise exception 'Esta solicitud ya fue resuelta';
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

  -- Primero se marca la solicitud como aprobada y después se cambia el reporte
  update public.solicitudes
  set estado = 'aprobada', respuesta_admin = left(v_respuesta, 1000),
      revisado_por = auth.uid(), revisado_at = now()
  where id = p_id;

  if s.tipo = 'cierre' then
    -- El ciudadano ve el comentario del funcionario (o el del admin si escribió uno)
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

-- Lista de usuarios para la pestaña "Usuarios" del panel.
-- Hace falta una función porque el correo está en auth.users, que la
-- app no puede leer directamente.
create or replace function public.listar_usuarios()
returns table (
  id uuid,
  nombre text,
  email text,
  rol public.rol_usuario,
  departamento_id smallint,
  created_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $$
begin
  if not public.es_admin() then
    raise exception 'Solo los admins pueden ver la lista de usuarios';
  end if;

  return query
  select p.id, p.nombre, u.email::text, p.rol, p.departamento_id, p.created_at
  from public.perfiles p
  join auth.users u on u.id = p.id
  order by p.created_at desc;
end;
$$;

-- Cambiar el rol de un usuario (y su departamento si es funcionario)
create or replace function public.cambiar_rol(
  p_usuario uuid,
  p_rol public.rol_usuario,
  p_departamento smallint default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $$
begin
  if not public.es_admin() then
    raise exception 'Solo los admins pueden cambiar roles';
  end if;
  -- Para que un admin no se quite el rol sin querer y se quede fuera
  if p_usuario = auth.uid() then
    raise exception 'No puedes cambiar tu propio rol';
  end if;
  if p_rol = 'funcionario' and p_departamento is null then
    raise exception 'Un funcionario necesita un departamento';
  end if;
  if p_departamento is not null
     and not exists (select 1 from public.departamentos where id = p_departamento) then
    raise exception 'El departamento no existe';
  end if;

  update public.perfiles
  set rol = p_rol,
      -- Solo los funcionarios tienen departamento
      departamento_id = case when p_rol = 'funcionario' then p_departamento else null end
  where id = p_usuario;

  if not found then
    raise exception 'El usuario no existe';
  end if;
end;
$$;

-- Nadie anónimo puede llamar a estas funciones
revoke execute on function public.publicar_avance(uuid, text) from public, anon;
revoke execute on function public.crear_solicitud(uuid, public.tipo_solicitud, text, text, text) from public, anon;
revoke execute on function public.resolver_solicitud(bigint, boolean, text, smallint) from public, anon;
revoke execute on function public.listar_usuarios() from public, anon;
revoke execute on function public.cambiar_rol(uuid, public.rol_usuario, smallint) from public, anon;

grant execute on function public.publicar_avance(uuid, text) to authenticated;
grant execute on function public.crear_solicitud(uuid, public.tipo_solicitud, text, text, text) to authenticated;
grant execute on function public.resolver_solicitud(bigint, boolean, text, smallint) to authenticated;
grant execute on function public.listar_usuarios() to authenticated;
grant execute on function public.cambiar_rol(uuid, public.rol_usuario, smallint) to authenticated;


-- ---------------------------------------------------------------------
-- 10. Storage: fotos de evidencia (bucket PRIVADO)
-- ---------------------------------------------------------------------
-- Es privado para que una evidencia sin aprobar no se vea con solo tener
-- la URL. Se lee con URLs firmadas que caducan (createSignedUrl).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('evidencias', 'evidencias', false, 5242880,
        array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

drop policy if exists "Funcionarios suben evidencias" on storage.objects;
create policy "Funcionarios suben evidencias"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'evidencias'
    and (storage.foldername(name))[1] = 'evidencias'
    and public.es_funcionario()
  );

-- Para crear la URL firmada hace falta permiso de select
drop policy if exists "Admins y funcionarios ven evidencias" on storage.objects;
create policy "Admins y funcionarios ven evidencias"
  on storage.objects for select to authenticated
  using (
    bucket_id = 'evidencias'
    and (public.es_admin() or public.es_funcionario())
  );

drop policy if exists "Admins borran evidencias" on storage.objects;
create policy "Admins borran evidencias"
  on storage.objects for delete to authenticated
  using (bucket_id = 'evidencias' and public.es_admin());

commit;

-- Para que la API de Supabase vea las tablas y funciones nuevas de inmediato
notify pgrst, 'reload schema';
