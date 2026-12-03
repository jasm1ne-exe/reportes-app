import { useEffect, useState } from "react";

import { cargarDepartamentos, cargarSolicitudesPendientes } from "../lib/funcionarios";
import TarjetaSolicitud from "./TarjetaSolicitud";

// Pestaña "Solicitudes" del panel de admin: lo que mandaron los
// funcionarios y espera aprobación
export default function BandejaSolicitudes() {
  const [solicitudes, setSolicitudes] = useState([]);
  const [departamentos, setDepartamentos] = useState([]);
  const [cargando, setCargando] = useState(true);
  // Se incrementa después de resolver una para volver a cargar la lista
  const [version, setVersion] = useState(0);

  useEffect(() => {
    let cancelado = false;
    Promise.all([cargarSolicitudesPendientes(), cargarDepartamentos()]).then(([sol, deps]) => {
      if (cancelado) return;
      if (sol.error) console.error(sol.error);
      if (deps.error) console.error(deps.error);
      setSolicitudes(sol.data ?? []);
      setDepartamentos(deps.data ?? []);
      setCargando(false);
    });
    return () => {
      cancelado = true;
    };
  }, [version]);

  if (cargando) return <p className="text-sm text-slate-500">Cargando…</p>;

  if (solicitudes.length === 0) {
    return (
      <p className="rounded-2xl bg-white p-6 text-center text-sm text-slate-500 shadow-sm ring-1 ring-slate-200">
        No hay solicitudes pendientes.
      </p>
    );
  }

  return (
    <div className="space-y-3">
      {solicitudes.map((s) => (
        <TarjetaSolicitud
          key={s.id}
          solicitud={s}
          reporte={s.reporte}
          puedeResolver
          departamentos={departamentos}
          onResuelto={() => setVersion((v) => v + 1)}
        />
      ))}
    </div>
  );
}
