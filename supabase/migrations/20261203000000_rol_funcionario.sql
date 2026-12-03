-- =====================================================================
-- Rol nuevo: funcionario
--
-- Cómo aplicarlo: copia este archivo en Supabase > SQL Editor y ejecútalo
-- solo, ANTES de 20261203000001_departamentos_y_solicitudes.sql.
--
-- Va en un archivo aparte porque Postgres no deja usar un valor nuevo de
-- un enum dentro de la misma transacción en la que se agregó. Si se
-- ejecutara junto con la otra migración, las funciones que comparan
-- rol = 'funcionario' darían error.
-- =====================================================================

alter type public.rol_usuario add value if not exists 'funcionario';
