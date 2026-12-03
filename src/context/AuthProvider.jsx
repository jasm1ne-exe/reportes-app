import { useEffect, useState } from "react";

import { supabase } from "../lib/supabaseClient";
import { AuthContext } from "./authContext";

export default function AuthProvider({ children }) {
  const [session, setSession] = useState(null);
  const [perfil, setPerfil] = useState(null);
  const [cargando, setCargando] = useState(true);

  const user = session?.user ?? null;
  const userId = user?.id;

  // 1) Escuchar la sesión
  useEffect(() => {
    const { data } = supabase.auth.onAuthStateChange((_evento, nuevaSesion) => {
      setSession(nuevaSesion);
      setCargando(false);
    });

    return () => data.subscription.unsubscribe();
  }, []);

  // 2) Cargar el perfil (nombre, rol y departamento) cuando cambia el usuario
  useEffect(() => {
    if (!userId) return;

    let cancelado = false;

    supabase
      .from("perfiles")
      .select("id, nombre, rol, departamento_id, departamento:departamentos (nombre)")
      .eq("id", userId)
      .single()
      .then(({ data, error }) => {
        if (cancelado) return;
        setPerfil(error || !data ? {id: userId, nombre: null, rol: null} : data);
      });

    return () => {
      cancelado = true;
    };
  }, [userId]);

  // Solo usamos el perfil si corresponde al usuario actual
  const perfilActual = user && perfil?.id === user.id ? perfil : null;
  const cargandoPerfil = !! user && perfilActual === null;
  const valor = {
    cargandoPerfil,
    cargando,
    user,
    perfil: perfilActual,
    esAdmin: perfilActual?.rol === "admin",
    // Funcionario de un departamento del ayuntamiento (perfil.departamento_id)
    esFuncionario: perfilActual?.rol === "funcionario",
    cerrarSesion: () => supabase.auth.signOut(),
  };

  return <AuthContext.Provider value={valor}>{children}</AuthContext.Provider>;
}

