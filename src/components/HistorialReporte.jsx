import { CircleCheck, Building2 } from "lucide-react";

import EtiquetaEstado from "./EtiquetaEstado";
import { formatearFecha } from "../lib/reportes";

// Quién escribió un paso del historial. Nunca se muestra el nombre de la
// persona, solo su departamento o "Administración".
// (Los pasos viejos que no tienen origen salen como "Municipio".)
function quien(paso) {
  if (paso.origen === "funcionario") return paso.departamento?.nombre ?? "Departamento";
  if (paso.origen === "admin") return "Administración";
  return "Municipio";
}

// Un paso del tipo "asignación": el reporte pasó a un departamento
function PasoAsignacion({ paso }) {
  // Al crearse el reporte se asigna solo ("sistema"); después lo reasigna el admin
  const texto = paso.origen === "sistema" ? "Asignado a" : "Reasignado a";
  return (
    <>
      <div className="flex flex-wrap items-center gap-2 text-xs text-slate-500">
        <span className="flex items-center gap-1 rounded-full bg-slate-100 px-2 py-0.5 font-medium text-slate-700">
          <Building2 className="h-3 w-3" />
          Asignación
        </span>
        {formatearFecha(paso.created_at)}
      </div>
      <p className="mt-1 text-sm text-slate-700">
        {texto} <span className="font-medium">{paso.departamento?.nombre ?? "un departamento"}</span>
      </p>
    </>
  );
}

// Un cambio de estado normal (con su comentario)
function PasoEstado({ paso }) {
  const departamento = paso.departamento?.nombre ?? "El departamento";
  // ¿Salió de aprobar una solicitud del funcionario?
  const aprobado = Boolean(paso.solicitud_id);

  return (
    <>
      <div className="flex flex-wrap items-center gap-2 text-xs text-slate-500">
        <EtiquetaEstado estado={paso.estado} />
        {formatearFecha(paso.created_at)}
      </div>

      {aprobado && (
        <p className="mt-1 flex items-start gap-1 text-sm text-green-800">
          <CircleCheck className="mt-0.5 h-4 w-4 shrink-0" />
          <span>
            {paso.estado === "resuelto"
              ? `${departamento} envió la evidencia y la administración aprobó el cierre.`
              : `${departamento} propuso rechazarlo y la administración lo aprobó.`}
          </span>
        </p>
      )}

      {paso.comentario && (
        <p className="mt-1 text-sm text-slate-700">
          {/* En los aprobados el comentario es del departamento (o la respuesta del admin) */}
          {!aprobado && <span className="font-medium">{quien(paso)}: </span>}
          {paso.comentario}
        </p>
      )}

      {/* Sin comentario igual se dice quién lo hizo */}
      {!paso.comentario && !aprobado && paso.origen && (
        <p className="mt-1 text-xs text-slate-500">Por {quien(paso)}</p>
      )}
    </>
  );
}

// Línea de tiempo con los pasos del reporte. La usan DetalleReporte y Seguimiento.
// reporte: para la fecha de creación | pasos: las actualizaciones guardadas
// titulo: texto de arriba | Encabezado: "h2" o "h3" según la página
export default function HistorialReporte({ reporte, pasos, titulo, Encabezado = "h2" }) {
  return (
    <section className="border-t border-slate-200 pt-4">
      <Encabezado className="mb-3 text-sm font-semibold">{titulo}</Encabezado>
      <ol className="space-y-4 border-l-2 border-slate-200 pl-4">
        {/* El primer paso no existe en la base de datos: es la creación del reporte */}
        <li className="relative">
          <span className="absolute -left-[23px] top-1 h-3 w-3 rounded-full border-2 border-white bg-slate-400" />
          <div className="flex flex-wrap items-center gap-2 text-xs text-slate-500">
            <EtiquetaEstado estado="pendiente" />
            {formatearFecha(reporte.created_at)}
          </div>
          <p className="mt-1 text-sm text-slate-700">Reporte recibido</p>
        </li>

        {pasos.map((paso) => (
          <li key={paso.id} className="relative">
            <span className="absolute -left-[23px] top-1 h-3 w-3 rounded-full border-2 border-white bg-slate-400" />
            {paso.tipo === "asignacion" ? <PasoAsignacion paso={paso} /> : <PasoEstado paso={paso} />}
          </li>
        ))}
      </ol>
    </section>
  );
}
