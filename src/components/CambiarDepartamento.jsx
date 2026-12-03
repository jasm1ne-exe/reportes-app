import { useState } from "react";

import { cambiarDepartamento } from "../lib/funcionarios";
import Boton from "./ui/Boton";
import { claseControl } from "./ui/clases";

// El admin reasigna el reporte a otro departamento
// onCambiado: el padre vuelve a cargar el reporte
export default function CambiarDepartamento({ reporte, departamentos, onCambiado }) {
  const [elegido, setElegido] = useState(reporte.departamento_id ? String(reporte.departamento_id) : "");
  const [guardando, setGuardando] = useState(false);
  const [error, setError] = useState(null);

  const sinCambios = elegido === (reporte.departamento_id ? String(reporte.departamento_id) : "");

  async function guardar() {
    setGuardando(true);
    setError(null);
    const { error } = await cambiarDepartamento(reporte.id, elegido);
    setGuardando(false);
    if (error) {
      console.error(error);
      return setError("No se pudo cambiar el departamento.");
    }
    onCambiado();
  }

  return (
    <section className="space-y-2 border-t border-slate-200 pt-4">
      <h2 className="text-sm font-semibold">Departamento asignado</h2>
      <div className="flex gap-2">
        <select value={elegido} onChange={(e) => setElegido(e.target.value)} className={claseControl}>
          <option value="">Sin departamento</option>
          {departamentos.map((d) => (
            <option key={d.id} value={d.id}>{d.nombre}</option>
          ))}
        </select>
        <Boton variante="secundario" className="w-auto! shrink-0 px-4" cargando={guardando} disabled={sinCambios} onClick={guardar}>
          Guardar
        </Boton>
      </div>
      {error && <p className="text-sm text-red-600">{error}</p>}
    </section>
  );
}
