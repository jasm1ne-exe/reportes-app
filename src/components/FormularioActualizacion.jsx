import { useState } from "react";

import { infoEstado, LISTA_ESTADOS, publicarActualizacion } from "../lib/reportes";
import Boton from "./ui/Boton";
import { claseControl } from "./ui/clases";

// Estados que el admin puede poner a un reporte.
// - Sin departamento: todos (el admin lo atiende él mismo).
// - Con departamento: solo moderar. Marcarlo revisado si sigue pendiente,
//   o rechazarlo. El avance y el cierre los hace el funcionario.
// La base de datos aplica la misma regla (política de actualizaciones).
function estadosPermitidos(reporte) {
  if (!reporte.departamento_id) return LISTA_ESTADOS;
  if (reporte.estado === "resuelto" || reporte.estado === "rechazado") return [];
  if (reporte.estado === "pendiente") return ["en_revision", "rechazado"];
  return ["rechazado"];
}

// onPublicado: el padre vuelve a cargar el reporte para ver el nuevo paso
export default function FormularioActualizacion({ reporte, onPublicado }) {
  const permitidos = estadosPermitidos(reporte);
  // Sin departamento empieza en el estado actual; con departamento, en la primera opción
  const [estado, setEstado] = useState(reporte.departamento_id ? permitidos[0] : reporte.estado);
  const [comentario, setComentario] = useState("");
  const [enviando, setEnviando] = useState(false);
  const [error, setError] = useState(null);

  // Reporte con departamento ya cerrado: no hay nada que moderar
  if (permitidos.length === 0) return null;

  async function enviar(e) {
    e.preventDefault();
    setEnviando(true);
    setError(null);
    const { error } = await publicarActualizacion(reporte.id, estado, comentario);
    setEnviando(false);
    if (error) return setError("No se pudo guardar la actualización.");
    setComentario("");
    onPublicado();
  }

  return (
    <form onSubmit={enviar} className="space-y-3 border-t border-slate-200 pt-4">
      <h2 className="text-sm font-semibold">
        {reporte.departamento_id ? "Moderar reporte" : "Actualizar reporte"}
      </h2>
      {reporte.departamento_id && (
        <p className="text-xs text-slate-600">
          Este reporte lo atiende {reporte.departamento?.nombre ?? "su departamento"}. El avance y el
          cierre los hace el funcionario; tú apruebas su evidencia.
        </p>
      )}
      <select value={estado} onChange={(e) => setEstado(e.target.value)} className={claseControl}>
        {permitidos.map((e) => (
          <option key={e} value={e}>{infoEstado(e).texto}</option>
        ))}
      </select>
      <textarea
        value={comentario}
        onChange={(e) => setComentario(e.target.value)}
        maxLength={1000}
        rows={3}
        placeholder="Comentario para el ciudadano (opcional)"
        className={claseControl}
      />
      {error && <p className="text-sm text-red-600">{error}</p>}
      <Boton type="submit" cargando={enviando}>
        {enviando ? "Guardando…" : "Publicar"}
      </Boton>
    </form>
  );
}
