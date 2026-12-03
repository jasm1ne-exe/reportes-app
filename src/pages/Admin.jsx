import { useEffect, useState } from "react";
import { Link } from "react-router";

import BandejaSolicitudes from "../components/BandejaSolicitudes";
import EtiquetaEstado from "../components/EtiquetaEstado";
import GestionUsuarios from "../components/GestionUsuarios";
import VolverAlMapa from "../components/ui/VolverAlMapa";
import { cargarReportesAdmin, infoEstado, LISTA_ESTADOS } from "../lib/reportes";
import { cargarDepartamentos } from "../lib/funcionarios";

const PESTANAS = [
  { id: "reportes", texto: "Reportes" },
  { id: "solicitudes", texto: "Solicitudes" },
  { id: "usuarios", texto: "Usuarios" },
];

// Pestaña "Reportes": la lista de siempre, ahora también con filtro por departamento
function ListaReportes() {
  const [filtro, setFiltro] = useState(""); // "" = todos
  const [filtroDepto, setFiltroDepto] = useState(""); // "" = todos, "sin" = sin departamento
  const [departamentos, setDepartamentos] = useState([]);
  const [reportes, setReportes] = useState([]);
  const [cargando, setCargando] = useState(true);

  useEffect(() => {
    cargarDepartamentos().then(({ data }) => setDepartamentos(data ?? []));
  }, []);

  useEffect(() => {
    let cancelado = false;
    cargarReportesAdmin(filtro, filtroDepto).then(({ data, error }) => {
      if (cancelado) return;
      if (error) console.error(error);
      setReportes(data ?? []);
      setCargando(false);
    });
    return () => {
      cancelado = true;
    };
  }, [filtro, filtroDepto]);

  const claseSelect = "rounded-lg border border-slate-300 px-2 py-1 text-base sm:text-sm";

  return (
    <div className="space-y-3">
      <div className="flex flex-wrap justify-end gap-2">
        <select
          value={filtroDepto}
          onChange={(e) => {
            setFiltroDepto(e.target.value);
            setCargando(true);
          }}
          className={claseSelect}
        >
          <option value="">Todos los departamentos</option>
          <option value="sin">Sin departamento</option>
          {departamentos.map((d) => (
            <option key={d.id} value={d.id}>{d.nombre}</option>
          ))}
        </select>
        <select
          value={filtro}
          onChange={(e) => {
            setFiltro(e.target.value);
            setCargando(true);
          }}
          className={claseSelect}
        >
          <option value="">Todos los estados</option>
          <option value="abiertos">Abiertos</option>
          {LISTA_ESTADOS.map((e) => (
            <option key={e} value={e}>{infoEstado(e).texto}</option>
          ))}
        </select>
      </div>

      {/* TODO: contadores por estado, buscador por título, paginación... */}

      {cargando ? (
        <p className="text-sm text-slate-500">Cargando…</p>
      ) : (
        <ul className="divide-y divide-slate-200 rounded-2xl bg-white shadow-sm ring-1 ring-slate-200">
          {reportes.map((r) => (
            <li key={r.id} className="flex items-center justify-between gap-3 p-4">
              <div className="min-w-0">
                <p className="truncate font-medium">{r.titulo}</p>
                <p className="text-xs text-slate-500">
                  {r.categoria?.nombre} ·{" "}
                  {r.departamento ? r.departamento.nombre : <span className="text-amber-700">Sin departamento</span>}
                </p>
              </div>
              <div className="flex shrink-0 items-center gap-3">
                <EtiquetaEstado estado={r.estado} />
                <Link to={`/reporte/${r.id}`} className="text-sm font-medium text-marca-600 hover:underline">
                  Gestionar
                </Link>
              </div>
            </li>
          ))}
          {reportes.length === 0 && <li className="p-4 text-sm text-slate-500">No hay reportes con este filtro.</li>}
        </ul>
      )}
    </div>
  );
}

export default function Admin() {
  const [pestana, setPestana] = useState("reportes");

  return (
    <div className="px-4 py-6">
      <div className="mx-auto max-w-5xl space-y-4">
        <VolverAlMapa />

        <h1 className="text-xl font-bold">Panel de administración</h1>

        <div className="flex gap-1 border-b border-slate-200">
          {PESTANAS.map((p) => (
            <button
              key={p.id}
              type="button"
              onClick={() => setPestana(p.id)}
              className={`-mb-px border-b-2 px-3 py-2 text-sm font-medium ${
                pestana === p.id
                  ? "border-marca-600 text-marca-700"
                  : "border-transparent text-slate-600 hover:text-slate-900"
              }`}
            >
              {p.texto}
            </button>
          ))}
        </div>

        {pestana === "reportes" && <ListaReportes />}
        {pestana === "solicitudes" && <BandejaSolicitudes />}
        {pestana === "usuarios" && <GestionUsuarios />}
      </div>
    </div>
  );
}
