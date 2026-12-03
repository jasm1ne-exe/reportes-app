import { useEffect, useState } from "react";
import { Link } from "react-router";
import { Clock } from "lucide-react";

import EtiquetaEstado from "../components/EtiquetaEstado";
import VolverAlMapa from "../components/ui/VolverAlMapa";
import { useAuth } from "../context/useAuth";
import { cargarReportesDepartamento, formatearFecha, infoEstado, LISTA_ESTADOS } from "../lib/reportes";

// Lista de los reportes asignados al departamento del funcionario
export default function PanelFuncionario() {
  const { perfil } = useAuth();
  const departamentoId = perfil?.departamento_id;
  const [filtro, setFiltro] = useState("abiertos");
  const [reportes, setReportes] = useState([]);
  const [cargando, setCargando] = useState(true);

  useEffect(() => {
    if (!departamentoId) return;
    let cancelado = false;
    cargarReportesDepartamento(departamentoId, filtro).then(({ data, error }) => {
      if (cancelado) return;
      if (error) console.error(error);
      setReportes(data ?? []);
      setCargando(false);
    });
    return () => {
      cancelado = true;
    };
  }, [departamentoId, filtro]);

  // Un funcionario sin departamento no puede ver nada (no debería pasar,
  // la base de datos no deja crear funcionarios sin departamento)
  if (!departamentoId) {
    return (
      <p className="px-4 py-16 text-center text-sm text-slate-600">
        Tu cuenta no tiene departamento asignado. Pide al administrador que te asigne uno.
      </p>
    );
  }

  return (
    <div className="px-4 py-6">
      <div className="mx-auto max-w-5xl space-y-4">
        <VolverAlMapa />

        <div className="flex flex-wrap items-center justify-between gap-3">
          <div>
            <h1 className="text-xl font-bold">Reportes asignados</h1>
            <p className="text-sm text-slate-600">{perfil.departamento?.nombre}</p>
          </div>
          <select
            value={filtro}
            onChange={(e) => {
              setFiltro(e.target.value);
              setCargando(true);
            }}
            className="rounded-lg border border-slate-300 px-2 py-1 text-base sm:text-sm"
          >
            <option value="abiertos">Abiertos</option>
            <option value="">Todos</option>
            {LISTA_ESTADOS.map((e) => (
              <option key={e} value={e}>{infoEstado(e).texto}</option>
            ))}
          </select>
        </div>

        {cargando ? (
          <p className="text-sm text-slate-500">Cargando…</p>
        ) : reportes.length === 0 ? (
          <p className="rounded-2xl bg-white p-6 text-center text-sm text-slate-500 shadow-sm ring-1 ring-slate-200">
            No hay reportes con este filtro.
          </p>
        ) : (
          <ul className="divide-y divide-slate-200 rounded-2xl bg-white shadow-sm ring-1 ring-slate-200">
            {reportes.map((r) => {
              // ¿Tiene una solicitud esperando la aprobación del admin?
              const esperando = r.solicitudes?.some((s) => s.estado === "pendiente");
              return (
                <li key={r.id} className="flex items-center justify-between gap-3 p-4">
                  <div className="min-w-0">
                    <p className="truncate font-medium">{r.titulo}</p>
                    <p className="text-xs text-slate-500">
                      <span className="font-mono">{r.folio}</span> · {r.categoria?.nombre} · {formatearFecha(r.created_at)}
                    </p>
                    {r.direccion && <p className="truncate text-xs text-slate-500">{r.direccion}</p>}
                  </div>
                  <div className="flex shrink-0 flex-wrap items-center justify-end gap-2 sm:gap-3">
                    {esperando && (
                      <span className="flex items-center gap-1 rounded-full bg-amber-50 px-2 py-0.5 text-xs font-medium text-amber-800">
                        <Clock className="h-3 w-3" />
                        Esperando aprobación
                      </span>
                    )}
                    <EtiquetaEstado estado={r.estado} />
                    <Link to={`/reporte/${r.id}`} className="text-sm font-medium text-marca-600 hover:underline">
                      Atender
                    </Link>
                  </div>
                </li>
              );
            })}
          </ul>
        )}
      </div>
    </div>
  );
}
