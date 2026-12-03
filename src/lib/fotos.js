import imageCompression from "browser-image-compression";
import { supabase } from "./supabaseClient";

// Revisa que el archivo elegido sea una imagen y no pese demasiado.
// Devuelve el mensaje de error, o null si está bien.
export function validarFoto(archivo) {
  if (!archivo.type.startsWith("image/")) return "El archivo debe ser una imagen.";
  if (archivo.size > 15 * 1024 * 1024) return "La imagen es demasiado grande (máximo 15 MB).";
  return null;
}

// Comprime la foto y la sube al bucket, dentro de la carpeta indicada.
// Devuelve la ruta donde quedó guardada (ej: "reportes/abc.webp").
// Se usa para las fotos de los reportes y para las evidencias de los funcionarios.
export async function subirFoto(archivo, bucket, carpeta) {
  // Recomprimir también elimina los metadatos EXIF (incluido el GPS)
  const comprimida = await imageCompression(archivo, {
    maxSizeMB: 1,
    maxWidthOrHeight: 1600,
    fileType: "image/webp",
    useWebWorker: true,
  });

  // Las políticas de cada bucket solo dejan subir dentro de su carpeta
  const ruta = `${carpeta}/${crypto.randomUUID()}.webp`;
  const { error } = await supabase.storage
    .from(bucket)
    .upload(ruta, comprimida, { contentType: "image/webp" });

  if (error) throw error;
  return ruta;
}
