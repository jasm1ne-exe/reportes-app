import { useEffect, useState } from "react";
import { CircleCheck, CircleX, ImagePlus, MessageSquarePlus, Undo2, X } from "lucide-react";

import { crearSolicitud, publicarAvance } from "../lib/funcionarios";
import { subirFoto, validarFoto } from "../lib/fotos";
import TarjetaSolicitud from "./TarjetaSolicitud";
import Boton from "./ui/Boton";
import Campo from "./ui/Campo";
import { claseControl } from "./ui/clases";

// Lo que puede hacer el funcionario con un reporte de su departamento.
// "avance" se publica de inmediato; las otras tres son solicitudes que
// el admin tiene que aprobar.
const ACCIONES = [
  {
    id: "avance",
    texto: "Publicar avance",
    icono: MessageSquarePlus,
    ayuda: "El reporte pasa a \"En proceso\" y el ciudadano ve tu comentario.",
    placeholder: "Ej: Ya se programó la reparación para el lunes",
  },
  {
    id: "cierre",
    texto: "Solicitar cierre",
    icono: CircleCheck,
    ayuda: "Manda evidencia del trabajo terminado: una foto, un folio interno o los dos. El admin la revisa antes de cerrar el reporte.",
    placeholder: "Ej: Se reemplazó la luminaria",
  },
  {
    id: "rechazo",
    texto: "Proponer rechazo",
    icono: CircleX,
    ayuda: "Si el reporte no procede (duplicado, falso, fuera del municipio…). El admin decide.",
    placeholder: "Ej: Es el mismo problema que el folio MGD-0012",
  },
  {
    id: "devolucion",
    texto: "No es de mi departamento",
    icono: Undo2,
    ayuda: "El admin lo pasará al departamento que corresponda.",
    placeholder: "Ej: Es una fuga de agua, le toca a Agua Potable",
  },
];

// reporte: el reporte con sus solicitudes (la más nueva primero)
// onCambio: el padre vuelve a cargar el reporte
export default function AccionesFuncionario({ reporte, onCambio }) {
  const [accion, setAccion] = useState(null); // null = no se ha elegido
  const [comentario, setComentario] = useState("");
  const [folioInterno, setFolioInterno] = useState("");
  const [foto, setFoto] = useState(null); // { archivo, preview } o null
  const [enviando, setEnviando] = useState(false);
  const [error, setError] = useState(null);

  // Libera la URL de la vista previa al cambiar de foto o al desmontar
  useEffect(() => {
    if (!foto) return;
    return () => URL.revokeObjectURL(foto.preview);
  }, [foto]);

  const cerrado = reporte.estado === "resuelto" || reporte.estado === "rechazado";
  const solicitudes = reporte.solicitudes ?? [];
  const pendiente = solicitudes.find((s) => s.estado === "pendiente");
  // Si la última solicitud fue rechazada, se muestra para que vea la respuesta del admin
  const ultimaRechazada = !pendiente && solicitudes[0]?.estado === "rechazada" ? solicitudes[0] : null;

  function elegir(id) {
    setAccion(accion === id ? null : id);
    setError(null);
  }

  function handleFoto(event) {
    const archivo = event.target.files[0];
    event.target.value = "";
    if (!archivo) return;
    const errorFoto = validarFoto(archivo);
    if (errorFoto) return setError(errorFoto);
    setError(null);
    setFoto({ archivo, preview: URL.createObjectURL(archivo) });
  }

  async function enviar(e) {
    e.preventDefault();
    setError(null);

    if (comentario.trim().length < 3) return setError("Escribe un comentario.");
    if (accion === "cierre" && !foto && !folioInterno.trim()) {
      return setError("Para pedir el cierre agrega una foto o un folio interno.");
    }

    setEnviando(true);
    let respuesta;

    if (accion === "avance") {
      respuesta = await publicarAvance(reporte.id, comentario.trim());
    } else {
      // Primero se sube la foto (si hay) y luego se crea la solicitud
      let fotoPath = null;
      if (foto) {
        try {
          fotoPath = await subirFoto(foto.archivo, "evidencias", "evidencias");
        } catch (err) {
          console.error(err);
          setEnviando(false);
          return setError("No se pudo subir la foto. Intenta de nuevo.");
        }
      }
      respuesta = await crearSolicitud(reporte.id, accion, comentario.trim(), fotoPath, folioInterno.trim());
    }

    setEnviando(false);
    if (respuesta.error) {
      console.error(respuesta.error);
      // Los errores de la base de datos ya vienen en español
      return setError(respuesta.error.message || "No se pudo guardar.");
    }

    setAccion(null);
    setComentario("");
    setFolioInterno("");
    setFoto(null);
    onCambio();
  }

  if (cerrado) {
    return (
      <section className="border-t border-slate-200 pt-4 text-sm text-slate-600">
        Este reporte ya está cerrado.
      </section>
    );
  }

  // Con una solicitud pendiente solo se pueden publicar avances
  const disponibles = pendiente ? ACCIONES.filter((a) => a.id === "avance") : ACCIONES;
  const elegida = ACCIONES.find((a) => a.id === accion);

  return (
    <section className="space-y-3 border-t border-slate-200 pt-4">
      <h2 className="text-sm font-semibold">Atender reporte</h2>

      {pendiente && <TarjetaSolicitud solicitud={pendiente} />}
      {ultimaRechazada && <TarjetaSolicitud solicitud={ultimaRechazada} />}

      <div className="grid grid-cols-2 gap-2">
        {disponibles.map((a) => {
          const Icono = a.icono;
          return (
            <button
              key={a.id}
              type="button"
              onClick={() => elegir(a.id)}
              className={`flex items-center gap-2 rounded-lg border p-2.5 text-left text-sm font-medium ${
                accion === a.id
                  ? "border-marca-500 bg-marca-50 text-marca-800"
                  : "border-slate-300 bg-white text-slate-700 hover:bg-slate-50"
              }`}
            >
              <Icono className="h-4 w-4 shrink-0" />
              {a.texto}
            </button>
          );
        })}
      </div>

      {elegida && (
        <form onSubmit={enviar} className="space-y-3">
          <p className="text-xs text-slate-600">{elegida.ayuda}</p>

          <Campo id="comentario-funcionario" etiqueta="Comentario" contador={`${comentario.length}/1000`}>
            <textarea
              id="comentario-funcionario"
              value={comentario}
              onChange={(e) => setComentario(e.target.value)}
              maxLength={1000}
              rows={3}
              placeholder={elegida.placeholder}
              className={claseControl}
            />
          </Campo>

          {accion === "cierre" && (
            <>
              <Campo id="folio-interno" etiqueta="Folio interno u orden de trabajo">
                <input
                  id="folio-interno"
                  type="text"
                  value={folioInterno}
                  onChange={(e) => setFolioInterno(e.target.value)}
                  maxLength={50}
                  placeholder="Ej: OT-2026-0451"
                  className={claseControl}
                />
              </Campo>

              {foto ? (
                <div className="flex items-center gap-3">
                  <img src={foto.preview} alt="Vista previa de la evidencia" className="h-16 w-16 rounded-lg object-cover" />
                  <button
                    type="button"
                    onClick={() => setFoto(null)}
                    disabled={enviando}
                    className="flex items-center gap-1 text-sm text-slate-600 hover:text-red-600 disabled:opacity-60"
                  >
                    <X className="h-4 w-4" />
                    Quitar foto
                  </button>
                </div>
              ) : (
                <label className="flex cursor-pointer items-center justify-center gap-2 rounded-lg border border-dashed border-slate-300 p-3 text-sm text-slate-600 hover:bg-slate-50 focus-within:ring-2 focus-within:ring-marca-500">
                  <ImagePlus className="h-4 w-4" />
                  <span>Agregar foto de evidencia</span>
                  <input type="file" accept="image/*" onChange={handleFoto} disabled={enviando} className="sr-only" />
                </label>
              )}
            </>
          )}

          {error && <p className="text-sm text-red-600">{error}</p>}

          <Boton type="submit" cargando={enviando}>
            {enviando ? "Enviando…" : accion === "avance" ? "Publicar avance" : "Enviar al admin"}
          </Boton>
        </form>
      )}
    </section>
  );
}
