import { useEffect, useState } from "react";
import { CircleCheck } from "lucide-react";

import { urlEvidencia } from "../lib/funcionarios";

// Foto de cómo quedó el problema, la que mandó el funcionario al pedir el
// cierre y que el admin aprobó. La usan DetalleReporte y Seguimiento.
// Solo se muestra si el reporte está resuelto.
export default function FotoResolucion({ reporte }) {
  const ruta = reporte.estado === "resuelto" ? reporte.foto_resolucion : null;
  const [url, setUrl] = useState(null);

  // La foto está en el bucket privado de evidencias: se pide una URL firmada.
  // La base de datos solo la da si es la foto de un reporte resuelto.
  useEffect(() => {
    if (!ruta) return;
    let cancelado = false;
    urlEvidencia(ruta).then((u) => {
      if (!cancelado) setUrl(u);
    });
    return () => {
      cancelado = true;
    };
  }, [ruta]);

  if (!ruta || !url) return null;

  return (
    <section className="space-y-2 border-t border-slate-200 pt-4">
      <h2 className="flex items-center gap-1.5 text-sm font-semibold text-green-800">
        <CircleCheck className="h-4 w-4" />
        Así quedó
      </h2>
      <img
        src={url}
        alt="Foto del problema ya resuelto"
        className="max-h-80 w-full rounded-lg object-cover"
      />
    </section>
  );
}
