import { useEffect, useState } from "react";

import { useAuth } from "../context/useAuth";
import { cambiarRol, cargarDepartamentos, listarUsuarios } from "../lib/funcionarios";
import Boton from "./ui/Boton";
import { claseControl } from "./ui/clases";

const ROLES = [
  { id: "ciudadano", texto: "Ciudadano" },
  { id: "funcionario", texto: "Funcionario" },
  { id: "admin", texto: "Admin" },
];

// Un renglón de la lista: el admin cambia el rol y el departamento y guarda
function FilaUsuario({ usuario, departamentos, esYo, onGuardado }) {
  const [rol, setRol] = useState(usuario.rol);
  const [departamento, setDepartamento] = useState(usuario.departamento_id ? String(usuario.departamento_id) : "");
  const [guardando, setGuardando] = useState(false);
  const [error, setError] = useState(null);

  const sinCambios =
    rol === usuario.rol &&
    departamento === (usuario.departamento_id ? String(usuario.departamento_id) : "");

  async function guardar() {
    setError(null);
    if (rol === "funcionario" && !departamento) {
      return setError("Elige el departamento del funcionario.");
    }
    setGuardando(true);
    const respuesta = await cambiarRol(usuario.id, rol, rol === "funcionario" ? departamento : null);
    setGuardando(false);
    if (respuesta.error) {
      console.error(respuesta.error);
      return setError(respuesta.error.message || "No se pudo guardar.");
    }
    // La lista se vuelve a cargar y esta fila se muestra con los datos nuevos
    onGuardado();
  }

  return (
    <li className="flex flex-col gap-2 p-4 sm:flex-row sm:items-center sm:justify-between">
      <div className="min-w-0">
        <p className="truncate font-medium">
          {usuario.nombre || "Sin nombre"} {esYo && <span className="text-xs text-slate-500">(tú)</span>}
        </p>
        <p className="truncate text-xs text-slate-500">{usuario.email}</p>
      </div>

      <div className="flex flex-wrap items-center gap-2 sm:flex-nowrap">
        <select
          value={rol}
          onChange={(e) => setRol(e.target.value)}
          disabled={esYo}
          className={`${claseControl} sm:w-36`}
        >
          {ROLES.map((r) => (
            <option key={r.id} value={r.id}>{r.texto}</option>
          ))}
        </select>

        {/* El departamento solo aplica a los funcionarios */}
        {rol === "funcionario" && (
          <select value={departamento} onChange={(e) => setDepartamento(e.target.value)} className={`${claseControl} sm:w-48`}>
            <option value="">Departamento…</option>
            {departamentos.map((d) => (
              <option key={d.id} value={d.id}>{d.nombre}</option>
            ))}
          </select>
        )}

        {!esYo && (
          <Boton variante="secundario" className="w-auto! shrink-0 px-4" cargando={guardando} disabled={sinCambios} onClick={guardar}>
            Guardar
          </Boton>
        )}
      </div>

      {error && <p className="text-xs text-red-600">{error}</p>}
    </li>
  );
}

// Pestaña "Usuarios" del panel de admin
export default function GestionUsuarios() {
  const { user } = useAuth();
  const [usuarios, setUsuarios] = useState([]);
  const [departamentos, setDepartamentos] = useState([]);
  const [busqueda, setBusqueda] = useState("");
  const [cargando, setCargando] = useState(true);
  const [error, setError] = useState(false);
  const [version, setVersion] = useState(0);

  useEffect(() => {
    let cancelado = false;
    Promise.all([listarUsuarios(), cargarDepartamentos()]).then(([us, deps]) => {
      if (cancelado) return;
      if (us.error) {
        console.error(us.error);
        setError(true);
      }
      setUsuarios(us.data ?? []);
      setDepartamentos(deps.data ?? []);
      setCargando(false);
    });
    return () => {
      cancelado = true;
    };
  }, [version]);

  if (cargando) return <p className="text-sm text-slate-500">Cargando…</p>;
  if (error) return <p className="text-sm text-red-600">No se pudo cargar la lista de usuarios.</p>;

  // Buscar por nombre o correo, sin importar mayúsculas
  const texto = busqueda.trim().toLowerCase();
  const filtrados = usuarios.filter(
    (u) => !texto || (u.nombre ?? "").toLowerCase().includes(texto) || (u.email ?? "").toLowerCase().includes(texto)
  );

  return (
    <div className="space-y-3">
      <p className="text-sm text-slate-600">
        Para dar de alta a un funcionario, pídele que se registre en la app y luego cámbiale aquí el rol y el departamento.
      </p>
      <input
        type="search"
        value={busqueda}
        onChange={(e) => setBusqueda(e.target.value)}
        placeholder="Buscar por nombre o correo"
        className={claseControl}
      />
      <ul className="divide-y divide-slate-200 rounded-2xl bg-white shadow-sm ring-1 ring-slate-200">
        {filtrados.map((u) => (
          <FilaUsuario
            // La key incluye rol y departamento para que la fila se reinicie al recargar
            key={`${u.id}-${u.rol}-${u.departamento_id}`}
            usuario={u}
            departamentos={departamentos}
            esYo={u.id === user?.id}
            onGuardado={() => setVersion((v) => v + 1)}
          />
        ))}
        {filtrados.length === 0 && <li className="p-4 text-sm text-slate-500">Nadie coincide con la búsqueda.</li>}
      </ul>
    </div>
  );
}
