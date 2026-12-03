import { useEffect, useState } from "react";
import { Link } from "react-router";
import { Check, X } from "lucide-react";

import { formatearFecha } from "../lib/reportes";
import { resolverSolicitud, TEXTO_TIPO, urlEvidencia } from "../lib/funcionarios";
import Boton from "./ui/Boton";
import { claseControl } from "./ui/clases";

const ESTADOS_SOLICITUD = {
  pendiente: { texto: "Esperando aprobación", clases: "bg-amber-100 text-amber-800" },
  aprobada: { texto: "Aprobada", clases: "bg-green-100 text-green-800" },
  rechazada: { texto: "Rechazada", clases: "bg-red-100 text-red-800" },
};

// Una solicitud de un funcionario (cierre, rechazo o devolución) con su evidencia.
// - reporte: si se pasa, muestra el título y un enlace (lo usa la bandeja del admin)
// - puedeResolver: muestra los botones Aprobar / Rechazar (solo admins)
// - departamentos: lista para elegir a dónde reasignar una devolución
// - onResuelto: se llama después de aprobar o rechazar
export default function TarjetaSolicitud({ solicitud, reporte, puedeResolver = false, departamentos = [], onResuelto }) {
  const [fotoUrl, setFotoUrl] = useState(null);
  const [respuesta, setRespuesta] = useState("");
  const [departamento, setDepartamento] = useState("");
  const [enviando, setEnviando] = useState(false);
  const [error, setError] = useState(null);

  // El bucket de evidencias es privado: hay que pedir una URL firmada
  useEffect(() => {
    if (!solicitud.foto_path) return;
    let cancelado = false;
    urlEvidencia(solicitud.foto_path).then((url) => {
      if (!cancelado) setFotoUrl(url);
    });
    return () => {
      cancelado = true;
    };
  }, [solicitud.foto_path]);

  async function resolver(aprobar) {
    setError(null);
    if (!aprobar && !respuesta.trim()) {
      return setError("Escribe por qué rechazas la solicitud, el funcionario lo va a ver.");
    }
    if (aprobar && solicitud.tipo === "devolucion" && !departamento) {
      return setError("Elige a qué departamento pasa el reporte.");
    }
    setEnviando(true);
    const { error } = await resolverSolicitud(solicitud.id, aprobar, respuesta.trim(), departamento);
    setEnviando(false);
    if (error) {
      console.error(error);
      return setError(error.message || "No se pudo guardar.");
    }
    onResuelto?.();
  }

  const estado = ESTADOS_SOLICITUD[solicitud.estado];
  const pendiente = solicitud.estado === "pendiente";

  return (
    <div className="space-y-2 rounded-xl border border-slate-200 bg-slate-50 p-4 text-sm">
      <div className="flex flex-wrap items-center justify-between gap-2">
        <p className="font-semibold">{TEXTO_TIPO[solicitud.tipo]}</p>
        <div className="flex items-center gap-2 text-xs text-slate-500">
          {formatearFecha(solicitud.created_at)}
          <span className={`rounded-full px-2 py-0.5 font-medium ${estado.clases}`}>{estado.texto}</span>
        </div>
      </div>

      {reporte && (
        <p className="text-slate-600">
          <Link to={`/reporte/${reporte.id}`} className="font-medium text-marca-700 hover:underline">
            <span className="font-mono">{reporte.folio}</span> · {reporte.titulo}
          </Link>
          {reporte.departamento && <> · {reporte.departamento.nombre}</>}
        </p>
      )}

      <p className="whitespace-pre-line text-slate-700">{solicitud.comentario}</p>

      {/* Ya no se pide el folio interno; esto solo sale en solicitudes viejas que lo traían */}
      {solicitud.folio_interno && (
        <p className="text-slate-700">
          <span className="font-medium">Folio interno:</span> {solicitud.folio_interno}
        </p>
      )}

      {fotoUrl && (
        // Al tocar la foto se abre completa en otra pestaña
        <a href={fotoUrl} target="_blank" rel="noreferrer">
          <img src={fotoUrl} alt="Evidencia" className="max-h-60 rounded-lg object-cover" />
        </a>
      )}

      {solicitud.respuesta_admin && (
        <p className="rounded-lg bg-white p-2 text-slate-700 ring-1 ring-slate-200">
          <span className="font-medium">Respuesta del admin:</span> {solicitud.respuesta_admin}
        </p>
      )}

      {puedeResolver && pendiente && (
        <div className="space-y-2 border-t border-slate-200 pt-3">
          {/* Al aprobar un cierre la foto se vuelve pública: que el admin lo sepa antes */}
          {solicitud.tipo === "cierre" && solicitud.foto_path && (
            <p className="rounded-lg bg-amber-50 p-2 text-xs text-amber-800">
              Si apruebas, esta foto se mostrará al público como “Así quedó”. Revisa que no se vean
              caras, placas de autos ni datos personales.
            </p>
          )}
          {solicitud.tipo === "devolucion" && (
            <select value={departamento} onChange={(e) => setDepartamento(e.target.value)} className={claseControl}>
              <option value="">Reasignar a…</option>
              {departamentos.map((d) => (
                <option key={d.id} value={d.id}>{d.nombre}</option>
              ))}
            </select>
          )}
          <textarea
            value={respuesta}
            onChange={(e) => setRespuesta(e.target.value)}
            maxLength={1000}
            rows={2}
            placeholder={
              solicitud.tipo === "devolucion"
                ? "Respuesta (obligatoria si rechazas)"
                : "Respuesta (obligatoria si rechazas). Si apruebas, la ve el ciudadano en vez del comentario del funcionario."
            }
            className={claseControl}
          />
          {error && <p className="text-sm text-red-600">{error}</p>}
          <div className="flex gap-2">
            <Boton icono={Check} cargando={enviando} onClick={() => resolver(true)}>
              Aprobar
            </Boton>
            <Boton variante="secundario" icono={X} disabled={enviando} onClick={() => resolver(false)}>
              Rechazar
            </Boton>
          </div>
        </div>
      )}
    </div>
  );
}
