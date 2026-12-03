-- =====================================================================
-- Para pedir el cierre de un reporte la evidencia es solo la foto
--
-- Cómo aplicarlo: copia todo este archivo en Supabase > SQL Editor y
-- ejecútalo una sola vez (después de 20261204000000). Se puede volver a
-- ejecutar sin romper nada.
--
-- Antes el funcionario podía mandar una foto o un folio interno (orden de
-- trabajo). Ahora la foto es obligatoria y ya no se pide el folio.
-- La columna solicitudes.folio_interno se queda para no perder lo que ya
-- se había guardado, pero ya no se llena.
-- =====================================================================

begin;

-- ---------------------------------------------------------------------
-- 1. La regla de la tabla: un cierre necesita foto
-- ---------------------------------------------------------------------
-- "not valid" hace que la regla se aplique a las solicitudes nuevas sin
-- revisar las viejas (algunas se mandaron solo con folio y no queremos
-- que falle por ellas).
alter table public.solicitudes drop constraint if exists cierre_con_evidencia;
alter table public.solicitudes drop constraint if exists cierre_con_foto;
alter table public.solicitudes
  add constraint cierre_con_foto check (tipo <> 'cierre' or foto_path is not null) not valid;


-- ---------------------------------------------------------------------
-- 2. crear_solicitud ya no recibe el folio interno
-- ---------------------------------------------------------------------
-- Se borra la versión vieja (con 5 parámetros) y se crea una con 4.
drop function if exists public.crear_solicitud(uuid, public.tipo_solicitud, text, text, text);

create or replace function public.crear_solicitud(
  p_reporte uuid,
  p_tipo public.tipo_solicitud,
  p_comentario text,
  p_foto_path text default null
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

  -- Texto vacío cuenta como "no mandó foto"
  v_foto := nullif(trim(coalesce(p_foto_path, '')), '');

  if v_foto is not null and v_foto not like 'evidencias/%' then
    raise exception 'La foto de evidencia no es válida';
  end if;
  if p_tipo = 'cierre' and v_foto is null then
    raise exception 'Para pedir el cierre necesitas una foto de evidencia';
  end if;

  insert into public.solicitudes (reporte_id, funcionario_id, tipo, comentario, foto_path)
  values (p_reporte, auth.uid(), p_tipo, left(trim(p_comentario), 1000), v_foto)
  returning id into v_id;

  return v_id;
end;
$$;

revoke execute on function public.crear_solicitud(uuid, public.tipo_solicitud, text, text) from public, anon;
grant execute on function public.crear_solicitud(uuid, public.tipo_solicitud, text, text) to authenticated;

commit;

notify pgrst, 'reload schema';
