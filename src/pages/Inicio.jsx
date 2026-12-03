import { useEffect, useState } from "react";
import { ChevronLeft, ChevronRight, Plus } from "lucide-react";
import Mapa from "../components/Mapa";
import PanelLateral from "../components/PanelLateral";
import { cargarCategorias } from "../lib/reportes";

// Aquí viven los datos que comparten el mapa y el panel lateral
export default function Inicio() {
  const [categorias, setCategorias] = useState([]);
  const [cargandoCategorias, setCargandoCategorias] = useState(true);
  const [errorCategorias, setErrorCategorias] = useState(false);
  // id de la categoría filtrada, o null para ver todas
  const [filtro, setFiltro] = useState(null);
  const [formAbierto, setFormAbierto] = useState(false);
  // En escritorio el panel de la izquierda se puede esconder para ver más mapa
  const [panelOculto, setPanelOculto] = useState(false);

  useEffect(() => {
    let cancelado = false;

    cargarCategorias().then(({ data, error }) => {
      if (cancelado) return;
      if (error) {
        console.error(error);
        setErrorCategorias(true);
      } else {
        setCategorias(data);
      }
      setCargandoCategorias(false);
    });

    return () => {
      cancelado = true;
    };
  }, []);

  // En celular y tablet el panel va arriba (columna); en escritorio va a la izquierda (fila)
  return (
    <div className="relative flex h-full flex-col lg:flex-row">
      <PanelLateral
        categorias={categorias}
        filtro={filtro}
        onCambiarFiltro={setFiltro}
        formAbierto={formAbierto}
        onReportar={() => setFormAbierto(true)}
        oculto={panelOculto}
      />

      {/* Pestaña para esconder/mostrar el panel (solo en escritorio).
          Va pegada al borde derecho del panel (left-80 = lo que mide el panel)
          o al borde izquierdo de la pantalla si el panel está escondido.
          Con el formulario abierto no se muestra para que no lo tape. */}
      {!formAbierto && (
        <button
          type="button"
          onClick={() => setPanelOculto(!panelOculto)}
          title={panelOculto ? "Mostrar panel" : "Ocultar panel"}
          aria-label={panelOculto ? "Mostrar panel" : "Ocultar panel"}
          className={`absolute top-1/2 z-[1001] hidden h-14 w-6 -translate-y-1/2 items-center justify-center rounded-r-lg border border-l-0 border-slate-200 bg-white text-slate-600 shadow-md hover:bg-slate-100 hover:text-slate-900 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-marca-500 lg:flex ${
            panelOculto ? "left-0" : "left-80"
          }`}
        >
          {panelOculto ? (
            <ChevronRight className="h-4 w-4" />
          ) : (
            <ChevronLeft className="h-4 w-4" />
          )}
        </button>
      )}

      {/* Con el panel escondido también se esconde su botón "Reportar",
          así que en escritorio se pone uno flotando sobre el mapa */}
      {panelOculto && !formAbierto && (
        <button
          type="button"
          onClick={() => setFormAbierto(true)}
          className="absolute bottom-8 left-6 z-[1000] hidden h-14 items-center justify-center gap-2.5 rounded-2xl bg-marca-600 px-6 font-semibold text-white shadow-lg shadow-marca-600/35 transition hover:bg-marca-700 focus-visible:outline-none focus-visible:ring-2 focus-visible:ring-marca-500 focus-visible:ring-offset-2 lg:flex"
        >
          <Plus className="h-5 w-5" />
          Reportar un problema
        </button>
      )}

      {/* min-h-0 deja que el mapa se encoja y no se salga de la pantalla */}
      <div className="relative min-h-0 flex-1">
        <Mapa
          categorias={categorias}
          cargandoCategorias={cargandoCategorias}
          errorCategorias={errorCategorias}
          filtro={filtro}
          onCambiarFiltro={setFiltro}
          formAbierto={formAbierto}
          onCambiarFormAbierto={setFormAbierto}
          panelOculto={panelOculto}
        />
      </div>
    </div>
  );
}
