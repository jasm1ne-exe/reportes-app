# SeñalaMX
### Sistema web de gestión y monitoreo de reportes ciudadanos

Aplicación web para que los habitantes de un municipio reporten problemas de la vía pública (baches, alumbrado, basura, fugas de agua, etc.) marcando el punto exacto en un mapa. Cada reporte se asigna al departamento del ayuntamiento que le corresponde; los funcionarios de ese departamento le dan seguimiento y, para cerrarlo, mandan evidencia que un administrador aprueba.

El proyecto está pensado inicialmente para **Magdalena, Jalisco (México)**, aunque puede usarse en cualquier municipio.

> Estado: en desarrollo. Ya se pueden crear reportes desde el mapa, consultarlos con su folio, gestionar cuentas, atender reportes por departamento y administrarlo todo desde el panel admin.

## Demo

- Sitio en vivo: _https://senalamx.cnpype.workers.dev/_


## Funcionalidades

**Disponibles**

- Mapa interactivo (Leaflet) con tres mapas base a elegir: **Claro** y **Calles** (OpenFreeMap) y **Satélite** (Esri, el que sale al abrir), centrado en la ubicación del dispositivo, con un punto predeterminado si no se concede el permiso, y botón **GPS** para volver a buscar la ubicación.
- Marcador que se puede arrastrar (o tocar el mapa) para ajustar la ubicación exacta del problema.
- Formulario de reporte con categoría, título, descripción y **foto opcional**.
- Cada reporte recibe un **folio de seguimiento** (por ejemplo `MGD-0007`) que se puede copiar al enviarlo.
- Página pública `/seguimiento` donde cualquiera, con o sin cuenta, consulta el estado y el historial de su reporte usando el folio.
- Marcadores con el **ícono y color de su categoría** y un indicador de estado (punto oscuro = en revisión o en proceso, palomita verde = resuelto), con leyenda en la versión de escritorio.
- Filtro de reportes por categoría en el mapa.
- Página de detalle de cada reporte con su **historial** de cambios. El historial dice quién hizo cada paso, sin mostrar nombres de personas: a qué departamento se asignó (o reasignó), los avances de ese departamento, los mensajes de la administración y, al final, que el departamento envió la evidencia y la administración aprobó el cierre.
- Registro con confirmación por correo, inicio y cierre de sesión, y recuperación de contraseña.
- Los reportes se pueden enviar **con o sin cuenta**; si hay sesión, el reporte queda asociado al usuario.
- **Departamentos del ayuntamiento** (Obras Públicas, Alumbrado Público, Limpia, Agua Potable, Vialidad, Parques y Jardines): cada categoría tiene un departamento y el reporte se asigna solo al crearse. Los de la categoría *Otro* los asigna el admin.
- **Panel del funcionario** (`/funcionario`): lista de los reportes de su departamento, con filtro por estado y aviso de los que esperan aprobación. Desde el detalle del reporte puede:
  - **Publicar un avance**: el reporte pasa a *en proceso* y el ciudadano ve el comentario.
  - **Solicitar el cierre** con una **foto** del trabajo terminado como evidencia (obligatoria). Si el admin la aprueba, esa foto se muestra al público como **"Así quedó"** en el detalle del reporte y en `/seguimiento`.
  - **Proponer el rechazo** (duplicado, no procede…) o indicar que **no es de su departamento**.
  - El funcionario nunca cierra un reporte por su cuenta: todo eso queda como solicitud hasta que un admin la aprueba. Si la rechaza, el funcionario ve el motivo y puede mandar otra.
- **Panel administrativo** (`/admin`) con tres pestañas:
  - **Reportes**: lista con filtros por estado y por departamento. En el detalle se reasigna el departamento y se modera el reporte (marcarlo *en revisión* o rechazarlo). Si el reporte no tiene departamento, el admin lo atiende completo: cambia cualquier estado y publica respuestas.
  - **Solicitudes**: bandeja de lo que mandaron los funcionarios, con la foto de evidencia, para aprobar o rechazar.
  - **Usuarios**: buscar cuentas y cambiarles el rol (ciudadano, funcionario o admin) y el departamento.
- Medidas de seguridad y privacidad: en el mapa público se muestran ubicaciones redondeadas a 3 decimales (100 m aprox.); la foto y la dirección solo se muestran cuando el reporte pasa a *en revisión*, *en proceso* o *resuelto*, y los reportes rechazados no aparecen en el mapa. Además, las imágenes se comprimen al subirse para eliminar los metadatos con información sensible (como el GPS). Las fotos de evidencia de los funcionarios van en un bucket privado y solo las ven admins y funcionarios; la única que se vuelve pública es la del cierre aprobado de un reporte resuelto.

## Roles

| Rol | Qué puede hacer |
| --- | --- |
| Ciudadano sin cuenta | Ver el mapa, enviar reportes y consultar su folio |
| Ciudadano con cuenta | Lo anterior, y sus reportes quedan ligados a su cuenta |
| Funcionario | Ver los reportes de su departamento en `/funcionario`, publicar avances y mandar solicitudes de cierre (con evidencia), rechazo o devolución |
| Administrador | Entrar al panel `/admin`, reasignar departamentos, aprobar o rechazar las solicitudes de los funcionarios y asignar roles. En los reportes **con departamento** solo modera: marcarlos *en revisión* o rechazarlos; el avance y el cierre son del funcionario. Los reportes **sin departamento** los atiende completos |

Los permisos no dependen solo de la interfaz: la base de datos los revisa con Row Level Security y con funciones de Postgres (`publicar_avance`, `crear_solicitud`, `resolver_solicitud`, `cambiar_rol`...). Por ejemplo, un funcionario no puede marcar un reporte como resuelto ni siquiera desde la consola del navegador.

## Tecnologías

- [React 19](https://react.dev/) + [Vite](https://vite.dev/)
- [Tailwind CSS 4](https://tailwindcss.com/)
- [Leaflet](https://leafletjs.com/) y React-Leaflet, con mapas vectoriales de [OpenFreeMap](https://openfreemap.org/) (dibujados con [MapLibre](https://maplibre.org/)) y fotos satelitales de Esri
- [Supabase](https://supabase.com/) (autenticación, base de datos y almacenamiento de imágenes)
- React Router
- browser-image-compression
- Despliegue en [Cloudflare Workers](https://developers.cloudflare.com/workers/static-assets/) con Wrangler

## Cómo correrlo localmente

1. Clona el repositorio e instala las dependencias:

   ```bash
   git clone <url-del-repositorio>
   cd reportes-app
   npm install
   ```

2. Crea un archivo `.env.local` en la raíz con tus datos de Supabase:

   ```env
   VITE_SUPABASE_URL=https://tu-proyecto.supabase.co
   VITE_SUPABASE_PUBLISHABLE_KEY=tu-clave-publica
   ```

3. Prepara la base de datos: en Supabase › SQL Editor ejecuta, **uno por uno y en orden**, los archivos de `supabase/migrations/` (el nombre empieza con la fecha). `20261203000000_rol_funcionario.sql` tiene que ir solo, antes de `20261203000001_departamentos_y_solicitudes.sql`, porque Postgres no deja usar un valor nuevo de un enum en la misma ejecución en que se crea.

4. Crea el primer admin: regístrate en la app y luego ejecuta en el SQL Editor:

   ```sql
   update public.perfiles set rol = 'admin' where id = '<uuid del usuario>';
   ```

   Los demás roles (admins y funcionarios) ya se pueden asignar desde la pestaña **Usuarios** del panel.

5. Inicia el servidor de desarrollo:

   ```bash
   npm run dev
   ```

Otros comandos: `npm run build` (genera la versión final en `dist/`), `npm run preview` y `npm run lint`.

## Estructura del proyecto

```
src/
├── pages/        # Pantallas: Inicio (mapa), Login, Registro, Admin, PanelFuncionario, DetalleReporte, Seguimiento...
├── components/   # Mapa, formularios, marcadores, filtro, historial, solicitudes, usuarios y componentes de UI
├── context/      # Manejo de la sesión del usuario (AuthProvider)
└── lib/          # Cliente de Supabase y funciones para reportes, fotos y funcionarios
public/           # Archivos que se copian tal cual (favicon)
supabase/
└── migrations/   # Esquema de la base de datos: tablas, vistas, permisos y funciones
```

## Despliegue

El proyecto se publica en Cloudflare (Workers con archivos estáticos, configurado en `wrangler.jsonc`):

```bash
npm run deploy   # = vite build && wrangler deploy
```

La primera vez pide iniciar sesión en Cloudflare con `npx wrangler login`. Las variables de Supabase se toman del `.env.local` al compilar, porque Vite las mete en el código final.

**Importante:** si un cambio trae migraciones nuevas, aplícalas en Supabase **antes** de publicar. La app nueva puede pedir columnas o funciones que todavía no existen.

## Próximos pasos

- Panel admin: contadores por estado, buscador por título y paginación.
- Notificaciones al ciudadano cuando su reporte cambia de estado, al funcionario cuando le llega un reporte o le responden una solicitud, y al admin cuando hay solicitudes pendientes.
- Mostrar al ciudadano la foto de evidencia cuando su reporte se resuelve.
- Estadísticas de reportes por categoría, colonia y departamento (por ejemplo, tiempo promedio de atención).

## Autor 

Hecho por Jasmine.

## Licencia

Este proyecto usa la licencia [MIT](LICENSE).
