import { supabase } from "./supabaseClient";

// Funciones para departamentos, solicitudes de los funcionarios y usuarios.
// Casi todo llama a funciones de la base de datos (rpc) que revisan permisos.
// Si algo no se permite, el error trae un mensaje en español (error.message)
// que se puede mostrar tal cual en pantalla.

// Nombres que se muestran para cada tipo de solicitud
export const TEXTO_TIPO = {
  cierre: "Solicitud de cierre",
  rechazo: "Propuesta de rechazo",
  devolucion: "No es de su departamento",
};

// Columnas de una solicitud que se usan en pantalla
export const COLUMNAS_SOLICITUD =
  "id, tipo, comentario, foto_path, folio_interno, estado, respuesta_admin, created_at";

export function cargarDepartamentos() {
  return supabase
    .from("departamentos")
    .select("id, nombre")
    .eq("activo", true)
    .order("nombre");
}

// ----- Funcionario -----

// El reporte pasa a "en proceso" con un comentario para el ciudadano
export function publicarAvance(reporteId, comentario) {
  return supabase.rpc("publicar_avance", {
    p_reporte: reporteId,
    p_comentario: comentario,
  });
}

// tipo: "cierre", "rechazo" o "devolucion"
export function crearSolicitud(reporteId, tipo, comentario, fotoPath, folioInterno) {
  return supabase.rpc("crear_solicitud", {
    p_reporte: reporteId,
    p_tipo: tipo,
    p_comentario: comentario,
    p_foto_path: fotoPath || null,
    p_folio_interno: folioInterno || null,
  });
}

// ----- Admin -----

// Solicitudes que esperan respuesta, las más viejas primero
export function cargarSolicitudesPendientes() {
  return supabase
    .from("solicitudes")
    .select(`${COLUMNAS_SOLICITUD}, reporte:reportes (id, folio, titulo, departamento:departamentos (nombre))`)
    .eq("estado", "pendiente")
    .order("created_at");
}

// aprobar: true o false. departamentoId solo se usa al aprobar una devolución.
export function resolverSolicitud(id, aprobar, respuesta, departamentoId) {
  return supabase.rpc("resolver_solicitud", {
    p_id: id,
    p_aprobar: aprobar,
    p_respuesta: respuesta || null,
    p_departamento: departamentoId ? Number(departamentoId) : null,
  });
}

// El bucket de evidencias es privado: se pide una URL que dura 1 hora
export async function urlEvidencia(fotoPath) {
  if (!fotoPath) return null;
  const { data, error } = await supabase.storage
    .from("evidencias")
    .createSignedUrl(fotoPath, 60 * 60);
  if (error) {
    console.error(error);
    return null;
  }
  return data.signedUrl;
}

// El admin cambia el departamento de un reporte directamente
export function cambiarDepartamento(reporteId, departamentoId) {
  return supabase
    .from("reportes")
    .update({ departamento_id: departamentoId ? Number(departamentoId) : null })
    .eq("id", reporteId);
}

export function listarUsuarios() {
  return supabase.rpc("listar_usuarios");
}

export function cambiarRol(usuarioId, rol, departamentoId) {
  return supabase.rpc("cambiar_rol", {
    p_usuario: usuarioId,
    p_rol: rol,
    p_departamento: departamentoId ? Number(departamentoId) : null,
  });
}
