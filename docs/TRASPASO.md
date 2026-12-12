# Guía de traspaso · Pedidos PDV

Documento para continuar el proyecto en un chat nuevo. Última actualización: 12/12/2026 (tarde).

## 1. Qué es

App de pedidos internos entre restaurantes y un almacén central:

- Los restaurantes (puntos de venta) hacen pedidos al almacén.
- El almacén los prepara y genera albaranes.
- El restaurante confirma la recepción.

Dueño: **Brandon Casanova**, Area Manager de Lagardère en el aeropuerto de Palma (PMI). Hay 3 restaurantes (**Beercode**, **Reserva Ibérica** y **Natoo**) y un almacén común (**AlmacenAero**).

- Web / PWA (iPhone, iPad y cualquier navegador): https://brandoncasanovad.github.io/Pedidos-App/
- Repositorio: https://github.com/brandoncasanovad/Pedidos-App (rama `main`)
- Supabase: proyecto `ugdarmnwhfpwoawxdqca` (https://ugdarmnwhfpwoawxdqca.supabase.co)
- Versión antigua, ya sustituida: https://brandoncasanovad.github.io/Pedidos/

## 2. Reglas que hay que respetar

1. **No compilar las apps** (workflow «Compilar apps» ni tags `v*`) hasta que Brandon dé el OK expreso. Publicar la web sí se puede.
2. **Nunca** poner la clave `service_role` en la app. La clave `anon` es pública y está en `web/config.js`.
3. No pedir ni escribir contraseñas de usuarios en el chat. Los usuarios los crea el maestro desde el panel de administración.
4. Cualquier borrado permanente de datos necesita confirmación explícita de Brandon.
5. No tocar las tareas programadas existentes si no lo pide.
6. Responder en español. A Brandon le importa sobre todo el uso real del día a día.

## 3. Arquitectura

| Parte | Detalle |
|---|---|
| Frontend | Un solo archivo `web/index.html` (HTML + CSS + JS, sin framework). Librerías en `web/vendor/`: supabase.js, xlsx (SheetJS) y zxing-browser (escáner, se carga solo cuando se necesita). |
| PWA | `web/manifest.webmanifest` y `web/sw.js` (network-first). **Hay que subir el nombre de caché en cada publicación**: ahora es `pedidos-v26`. |
| Apps | Tauri 2 en `src-tauri/` (Windows, Mac, Android), versión 1.0.10. Cargan la misma carpeta `web/`. |
| Backend | Supabase: Postgres + Auth + RLS + Realtime + Storage (bucket `productos` para fotos) + Edge Function `enviar-push` + Vault. |
| Publicar web | Workflow `.github/workflows/web.yml`. Se lanza con cada push a `main` que toque `web/**`. |
| Compilar apps | Workflow `.github/workflows/compilar-apps.yml`. Se lanza a mano o con tags `v*`. **No lanzar sin OK.** |

**SQL**
- `supabase/01_estructura.sql` es el script maestro. Es idempotente y crea todo desde cero. Ya incluye las secciones v2, v3 y v4.
- Cada bloque también está en su propio archivo:
  - `v2_circuito.sql`: seguimiento, recepción, notas, plantillas, caducidades.
  - `v3_push.sql`: notificaciones push.
  - `v4_operativa.sql`: stock, fotos, informes.
  - `v5_faltantes.sql`: lista 86 (faltantes), automático con albaranes y sus notificaciones. **No está aún dentro de `01_estructura.sql`**: para montar desde cero, ejecutar 01 y después v5.
- Todo esto **ya está aplicado** en la base de datos real.

## 4. Modelo de datos y permisos

- Jerarquía: **Restaurante → Zona** (Cocina o Sala) **→ Sección** (`areas`) **→ Productos**.
- Cada dispositivo elige su zona y solo ve los productos de esa zona.
- Tablas principales:
  - `restaurantes`, `zonas`, `areas`, `productos`, `puntos_venta`.
  - `pedidos` (los artículos van en `items` jsonb, cada uno con un `color` red/amber/green que marca el almacén).
  - `albaranes`, `plantillas`, `caducidades`.
  - `faltantes` (lista 86): una fila por cosa que falta en un restaurante, con `origen` restaurante/almacen/albaran, autor, nota y, al reponerse, `resuelto_at/_por/_como` (manual o albaran). Solo se escribe con las RPC `faltante_anadir`, `faltante_resolver`, `faltante_reabrir` y `faltante_estado` (columnas `estado`, `estado_at`, `estado_por`).
  - `accesos` (usuario ↔ restaurante, tipo y permisos), `superadmins`, `push_suscripciones`.
- Columnas de productos añadidas en v4: `foto_url`, `codigo_barras`, `ubicacion`, `sin_stock` (+ `_at` y `_por`). Desde v5, `sin_stock` significa «está en el 86» y lo mantiene un trigger a partir de `faltantes`; no se escribe a mano.
- Inicio de sesión por **nombre de usuario**: internamente se convierte en `usuario@usuarios.pedidos.local`.

**Tipos de usuario**
- **Maestro** (tabla `superadmins`): ve todo, incluido Almacén, Resumen y Administración.
- **Restaurante**: pertenece a un solo restaurante. Sus permisos se activan uno a uno:
  - `pedidos`, `albaranes`, `catalogo`, `personalizar`, `caducidades`, `informes`.
- **Almacén**: puede tener varios restaurantes. Solo ve Almacén, Albaranes y Caducidades.

La función clave es `permiso(restaurante, clave)`: todas las RLS y RPC se apoyan en ella.

**Pestañas** (`pestanaVisible`):

| Nº | Pestaña | Quién la ve |
|---|---|---|
| 0 | Pedidos | permiso `pedidos` |
| 1 | Almacén | cuentas de almacén y maestro |
| 2 | Albaranes | permiso `albaranes` o almacén |
| 3 | Ajustes | permiso `catalogo` o `personalizar` |
| 4 | Administración | maestro |
| 5 | Caducidades | permiso `caducidades` o almacén |
| 6 | Resumen | permiso `informes`; el maestro empieza aquí |
| 7 | 86 (faltantes) | cualquiera con pedidos, almacén, informes o catálogo |

**Vista Almacén del maestro**: en «Cambiar de restaurante o almacén» hay una opción Almacén (`abrirAlmacen()`, flag `UI.enAlmacen`, `vistaAlmacen()`). Muestra lo mismo que la cuenta de almacén. Dentro de un restaurante el maestro ya no ve la pestaña Almacén. Ojo: `UI.modoAlm` es otra cosa (Por pedido / Por ubicación).

## 5. Funcionalidades hechas

- Estructura estándar personalizable por restaurante: nombre, logo, color, zonas, secciones y módulos.
- Catálogo sin límite de 1000 productos (carga paginada).
- Importación desde Excel. Columnas: Producto, Zona, Sección, Formatos, Unidad, Color, Código, Ubicación y Foto.
- Pedidos separados por zona, de modo que Sala y Cocina ya no se mezclan.
- **Pedidos**:
  - Sección Frecuentes, botón Repetir último y pedidos habituales (plantillas).
  - Notas por pedido y por artículo.
  - Aviso de productos sin stock y fotos de producto.
  - Modo sin conexión: cola local, se envía sola al volver la red y no se duplica.
- **Mis pedidos**:
  - Estados: Enviado → En preparación → Servido → Recibido (o Recibido con incidencias) / Cancelado.
  - Corregir o cancelar mientras el almacén no haya empezado.
  - Confirmar recepción indicando qué no llegó.
- **Almacén**:
  - Marcar por colores y generar albarán.
  - Vista por ubicación, que junta los pedidos de todos los restaurantes.
  - Escáner por cámara o lector USB/Bluetooth.
  - Lista de productos sin stock y vista grande para tablet.
  - Aviso de pedidos inusuales.
- **Lista 86 (faltantes)**, pestaña propia:
  - Se apunta desde el restaurante o desde el almacén (producto del catálogo o texto libre, con nota). El almacén elige para qué restaurantes.
  - Automático: al generar un albarán, rojo → entra en el 86 de ese restaurante; verde → sale si estaba; ámbar → nada.
  - Vista en tabla: Producto · Falta desde · Estado. El estado se cambia en la propia fila (RPC `faltante_estado`): Sin gestionar, Pendiente de pedir, Pedido realizado, En camino, Sin stock proveedor, Descatalogado. Filtros por estado arriba.
  - Sale con «Repuesto» o con un albarán en verde. Historial de 7 días con «Volver al 86».
  - El «sin stock» del almacén (`almacen_producto`) y el contador del Resumen pasan por el 86.
  - Notificación push (y aviso en pantalla) a todos los del restaurante, el almacén y los maestros, menos a quien lo apunta. Lo que entra a la vez va en una sola notificación.
- **Albaranes**: impresión/PDF, con autoría de cada paso (quién pidió, preparó y recibió).
- **Caducidades**: calendario mensual y lista. Acciones: usar primero, merma, devolver o revisar.
- **Resumen** (responsable):
  - Avisos: incidencias, pedidos sin empezar desde hace más de 2 h, servidos sin confirmar desde hace más de 24 h, caducados e inusuales.
  - Indicadores por restaurante y lista de productos sin stock.
  - Consumo por periodo, exportable a Excel.
- **Notificaciones push** (solo web/PWA):
  - Al almacén, cuando llega un pedido nuevo.
  - A quien hizo el pedido, cuando se sirve.
  - Cuando algo entra en la lista 86 (ver arriba).
  - Al responsable, cuando una recepción llega con incidencias.
  - Cómo funciona: triggers → `avisar_push()` con pg_net → Edge Function `enviar-push`. Las claves VAPID y el secreto están en Vault; la clave pública está en `config.js`.
- Diseño: iconos SVG lineales (sprite `<symbol id="i-…">` y helper `I('nombre')`). No se usan emojis.
- Diálogos propios (`dialogo`, `confirmar`, `pedirTexto`), porque los nativos fallan en Tauri/Android.

## 6. Datos reales actuales

- Restaurantes:
  - Beercode: 313 productos, zonas SALA/COCINA.
  - Reserva Ibérica: 170 productos.
  - Natoo: 0 productos, con la estructura estándar.
- Usuarios: `brandoncasanovad@gmail.com` (maestro) y `AlmacenAero` (almacén de los 3 restaurantes).
- Todavía no hay pedidos reales.

## 7. Cómo se ha trabajado y probado

- Cambios de base de datos: probados primero en un Postgres local con un auth simulado y aplicados después con el conector de Supabase (`apply_migration`).
- Frontend:
  - Comprobación de sintaxis con `node` (`new Function` sobre los `<script>`).
  - Pruebas con Playwright + Chromium usando un Supabase simulado en memoria que interceptaba `vendor/supabase.js`.
  - Nada de eso está en el repositorio: en un chat nuevo habría que recrearlo.
- Publicación: subir la caché en `web/sw.js`, commit y push a `main`; el workflow publica la web en unos 20 s.

## 8. Ideas pendientes (no hechas)

- Sugeridas y descartadas por ahora: informes avanzados más allá del consumo, firma fija para Android y copias de seguridad automáticas.
- Idioma inglés.
- Compilar las apps con todo lo nuevo, cuando Brandon dé el OK. La última versión de apps es la 1.0.10.
- Probar el escáner por cámara en los dispositivos reales.
- En móvil la barra superior va justa con muchas pestañas: el nombre del restaurante se corta.
- Visión a futuro si se lanza a más clientes: nivel «Empresa» por encima de restaurantes, usuarios por empresa, alta controlada, RGPD y publicación en tiendas.
