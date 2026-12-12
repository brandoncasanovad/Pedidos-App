# Guía de traspaso · Pedidos PDV

Documento para continuar el proyecto en un chat nuevo. Última actualización: 12/12/2026 (noche).

## 1. Qué es

App de pedidos internos entre restaurantes y un almacén central:

- Los restaurantes (puntos de venta) hacen pedidos al almacén.
- El almacén los prepara y genera albaranes.
- El restaurante confirma la recepción.

Desde la v6 es una **plataforma con tres módulos**: **Pedidos**, **Mermas** e **Inventarios**, con un **catálogo maestro único**. Al entrar, cada usuario elige la función (si solo tiene una, entra directo).

Dueño: **Brandon Casanova**, Area Manager de Lagardère en el aeropuerto de Palma (PMI). Hay 3 restaurantes (**Beercode**, **Reserva Ibérica** y **Natoo**) y un almacén común (**AlmacenAero**).

- Web / PWA (iPhone, iPad y cualquier navegador): **https://app.wareorders.com/** (dominio propio desde el 12/12/2026; la dirección antigua https://brandoncasanovad.github.io/Pedidos-App/ redirige sola).
- Dominios: `wareorders.com` y `wareorders.es`, comprados en **DonDominio**. DNS: CNAME `app` → `brandoncasanovad.github.io` y TXT `_github-pages-challenge-brandoncasanovad` (verificación de GitHub; no borrarlo). Se quitó el comodín `*` de parking. En GitHub: dominio verificado en la cuenta y *Custom domain* + *Enforce HTTPS* en el repositorio. `web/config.js` → `WEB_URL` apunta al dominio.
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
| Frontend | HTML y CSS en `web/index.html` (sin framework); el JS está en `web/js/`, cargado en este orden: `modulos.js` (pantalla de inicio, catálogo maestro, ubicaciones, Excel), `inventarios.js`, `mermas.js`, `nucleo.js` (estado, utilidades, diálogos, push, sesión, carga de datos, tiempo real, navegación), `pedidos.js` (pantalla de pedidos, frecuentes, sin conexión, Mis pedidos), `faltantes.js` (lista 86), `almacen.js` (almacén, preparación por ubicación, albaranes), `caducidades.js`, `ajustes.js` (Ajustes y Administración), `escaner.js` y `resumen.js`. Al final, un `<script>` corto de arranque en `index.html` llama a `iniciar()`. Todo son scripts clásicos que comparten funciones y variables globales: **no repetir nombres de función entre archivos** (el último que carga pisa al anterior). Librerías en `web/vendor/`: supabase.js, xlsx (SheetJS) y zxing-browser (escáner, se carga solo cuando se necesita). |
| PWA | `web/manifest.webmanifest` y `web/sw.js` (network-first). **Hay que subir el nombre de caché en cada publicación**: ahora es `pedidos-v33`. Si se añade un archivo JS, añadirlo también a la lista `BASE` de `sw.js`. |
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
  - `v6_modulos.sql`: permisos por módulo, catálogo maestro (`articulos`), inventarios, mermas, centro SAP. Aplicado en la base real.
  - `v7_seguridad.sql`: importación segura del catálogo (`articulos_importar_v2` con vista previa, Baja, «solo vacíos» o sobrescribir, aviso de Excel antiguo), `articulos_historial` (trigger) y gestión de usuarios (`admin_registro`, `admin_bloquear_usuario`, `admin_usuarios` con `bloqueado`). Va después de v6.
  - `v5_faltantes.sql`: lista 86 (faltantes), automático con albaranes y sus notificaciones. **v5, v6 y v7 no están dentro de `01_estructura.sql`**: para montar desde cero, ejecutar 01, después v5, v6 y v7.
- Todo esto **ya está aplicado** en la base de datos real.

## 4. Modelo de datos y permisos

**Catálogo maestro (v6)**: `articulos` (nombre, `id_sap`, código, código de barras, unidad base, `formatos` con equivalencia `[{"nombre":"Caja","factor":12}]`, categoría). Un artículo por nombre (y por ID SAP). Cada `productos` (surtido de pedidos por restaurante) tiene `articulo_id`, que pone solo un trigger (`articulo_de()` busca por ID SAP o nombre y, si no existe, lo crea). Solo el maestro edita el maestro (`articulo_guardar`, `articulos_importar`, desde Administración). Si en un Excel llega un nombre que ya tiene otro ID SAP, se rechaza en vez de sobrescribir.

**Inventarios (v6)**: `ubicaciones` (Barra, Almacén…; con `centro_sap` opcional) → `ubicacion_articulos` (artículo + área) → `inventarios` (un abierto por ubicación; estados abierto → revision → cerrado, o anulado; quién y cuándo de cada paso) → `inventario_lineas` (cantidad, formato, factor, sin stock). Todo se escribe con RPC: `inventario_abrir`, `inventario_contar`, `inventario_estado`, `inventario_exportado`, `ubicacion_importar`, `ubicacion_anadir`. Reabrir o anular un cerrado: solo con permiso `catalogo` o maestro.

**Mermas (v6)**: `mermas` (artículo, cantidad, formato, factor, motivo de lista cerrada, zona, nota, foto en bucket `mermas`, `caducidad_id`, anulada_*, exportada_*). RPC `merma_registrar`, `merma_anular` (una exportada solo la anula un responsable), `mermas_exportadas`.

**Centro SAP**: `restaurantes.centro_sap` (Ajustes, RPC `restaurante_centro`); una ubicación puede tener el suyo.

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
  - `pedidos`, `albaranes`, `catalogo`, `personalizar`, `caducidades`, `informes`, `mermas`, `inventarios`.
  - Módulos que ve: Pedidos (pedidos, albaranes, informes o catálogo), Mermas (mermas o caducidades), Inventarios (inventarios). El dueño y el maestro, todos. La cuenta de almacén, solo Pedidos.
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
| 8 | Mermas (Registrar / Historial y exportar) | permiso `mermas` |
| 9 | Inventario (Recuento / Histórico) | permiso `inventarios` |

Cada pestaña pertenece a un módulo (`enModulo()` en `js/modulos.js`): Pedidos = 6, 0, 7, 1, 2; Mermas = 8, 5 (Caducidades); Inventarios = 9. Ajustes (3) y Administración (4) son comunes; en Ajustes, Mermas e Inventarios solo muestran centro SAP y ubicaciones. `UI.modulo` guarda el módulo abierto; `pestanaVisible = pestanaPermitida && enModulo`.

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
- **Pantalla de inicio** con las tres funciones; botón de cuadrícula arriba y opción en el menú de la cuenta para cambiar.
- **Inventarios**: ubicaciones y áreas; inventario completo o parcial (por áreas); recuento en directo entre dispositivos y sin conexión (cola en el dispositivo); formatos con equivalencia; «Sin stock»; búsqueda por nombre, ID SAP, código o escáner (lector que escribe + Enter); revisión con lo que falta por contar y cambios de más del 30 % frente al último cerrado; al cerrar descarga el **Excel SAP** (mismas columnas que la app antigua de Inventarios + Equivalencia y Cantidad en unidad base); histórico con ver, Excel, reabrir y anular.
- **Mermas**: registro en tres toques (artículo con búsqueda o código de barras, cantidad, formato, motivo, zona, nota, foto opcional); sin conexión se guarda y se envía sola; historial por periodo, estado (pendientes de exportar, exportadas, anuladas) y motivo; **exportar a Excel** para el ERP y marcar como exportadas; anular con motivo. Desde Caducidades, al resolver una con acción «Merma» (o caducada) ofrece registrarla como merma.
- **Importación segura del catálogo (v7):** al subir el Excel sale una vista previa (nuevos, cambian con antes → después, de baja, rechazados con motivo, sin cambios) y no se toca nada hasta pulsar «Aplicar». Por defecto solo rellena datos vacíos (unidad «ud» y formatos sin equivalencia cuentan como vacíos); el botón «Sobrescribir» recalcula cambiando también lo que ya tiene valor. Columna **Baja** («Sí» da de baja). El Excel descargado lleva una hoja **Info** con la fecha de descarga: si alguien cambió un artículo después, avisa antes de pisarlo. Busca primero por ID SAP (así se puede renombrar) y luego por nombre; nunca pisa un ID SAP distinto. **Historial de cambios** del catálogo (quién, cuándo, antes → después, manual o Excel).
- **Usuarios (v7):** bloquear o desbloquear (quita el acceso sin borrar; la sesión abierta caduca en menos de una hora), último acceso o «Nunca ha entrado», **historial** de altas, permisos (antes → después), contraseñas (nunca se guardan), bloqueos y bajas. Al borrar se recomienda bloquear. En «Mi cuenta», **Cambiar mi contraseña** para cualquier usuario. Recuperar la contraseña por correo no está hecho: el correo de Supabase de serie solo envía al equipo del proyecto; haría falta un servicio de envío propio (SMTP).
- **Catálogo maestro** en Administración: importar y descargar Excel (Producto, ID_SAP, Codigo, Codigo_barras, Unidad, Formatos «Caja=12, Botella=1», Categoria), buscar, editar y dar de baja.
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
- **Aspecto v7 (12/12/2026):** `web/css/aspecto.css` se carga después de los estilos de `index.html` y solo cambia el aspecto. Misma paleta de siempre (fondo claro, tarjetas blancas, verde/ámbar/rojo de estado) y el color de cada restaurante como principal, con su logo arriba. Tipografía Inter y Space Grotesk (títulos), incluidas en `web/vendor/fuentes/` (licencia OFL) para que funcionen sin conexión. Controles de 44 px o más y campos con letra de 16 px (el iPhone no hace zoom). Muestras de diseño de referencia: lienzo «Wareorders · Nuevo aspecto» en Claude.
- **Móvil (hasta 560 px):** las pestañas van abajo, fijas, con icono y nombre; arriba solo el logo, el botón de función y la cuenta. Tablet (561–860 px): pestañas en una segunda fila arriba. Escritorio: una fila.
- **Pedidos → Inicio** (sub-pestaña nueva, `subPedidos('inicio')`, `pintarInicio()` en `js/pedidos.js`): saludo, buscador (lleva a Nuevo pedido con la búsqueda), botón grande «Nuevo pedido», Repetir último, Habituales, estado del último pedido y aviso del 86. Al abrir Pedidos sale Inicio salvo que haya algo en el carrito (`subPedidoInicial()`). En Nuevo pedido, la fila con cantidad se resalta y «Enviar pedido» queda siempre a la vista.
- Barra superior: en pantallas de hasta 860 px va en dos filas (nombre del restaurante, botón de función y cuenta arriba; pestañas debajo). En escritorio, una fila.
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
  - Desde la v6 las pruebas **están en el repositorio**: `tests/sql/ejecutar.sh` (incluye `prueba_v7.sql`), `tests/web/prueba_modulos.py`, `tests/web/prueba_pedidos.py` y `tests/web/prueba_seguridad.py` (ver `tests/README.md`). Los datos de prueba son genéricos (no usar nombres ni correos reales).
- Publicación: subir la caché en `web/sw.js`, commit y push a `main`; el workflow publica la web en unos 20 s.

## 8. Ideas pendientes (no hechas)

- Rellenar el catálogo maestro: ID SAP y equivalencias de formatos (hoy los 333 artículos vienen de pedidos, con formatos sin equivalencia y sin ID SAP). Lo más rápido: «Descargar catálogo en Excel», completarlo y volver a importarlo.
- Crear las ubicaciones de inventario de cada restaurante e importar su surtido.
- Dar permisos de Mermas e Inventarios a los usuarios que los necesiten (Administración → Editar).
- Informes de mermas e inventarios descartados por ahora: se usan en Power BI.

- Sugeridas y descartadas por ahora: informes avanzados más allá del consumo, firma fija para Android y copias de seguridad automáticas.
- Idioma inglés.
- Compilar las apps con todo lo nuevo, cuando Brandon dé el OK. La última versión de apps es la 1.0.10.
- Pendiente de rediseño más a fondo (opcional): Almacén en tablet con lista y detalle lado a lado, y Mis pedidos con la línea de estados de las muestras.
- **Logo de Wareorders:** diseñar el logo definitivo de la marca. De momento se usa un símbolo provisional (una «W» en un cuadrado redondeado gris tinta `#1C2733`) y el texto «ware**orders**». Cuando esté, sustituir en la entrada a la app, `icon-192.png`/`icon-512.png` (icono de la PWA) y las apps (`app-icon.png`).
- **Entrada a la app (hecha, 12/12/2026):** marca **Wareorders** (símbolo provisional «W» + «ware**orders**»; nombre de la PWA y del título). Inicio de sesión estilo «tinta» (`#1C2733` con rejilla): «Gestión de producto · Pedidos, mermas e inventarios», sin nombres de restaurantes. En **cuentas de restaurante** (dispositivos compartidos) después de entrar sale **«¿Quién eres?»** (`pintarQuienEres()` en `js/modulos.js`): nombres usados en ese dispositivo (`localStorage personas_<restaurante>`, máx. 12), «Otra persona», quitar de la lista y cambiar la zona. Se pregunta una vez por apertura de la app (`sessionStorage quien_<restaurante>`) y guarda `DEV.persona`, que ya se manda en los pedidos. Después **«¿Qué vas a hacer?»** (`pintarFunciones()`) con estado de cada función (pedidos en curso o productos en el 86, mermas sin exportar, inventarios abiertos). El maestro y el almacén no pasan por «¿Quién eres?». **Menú de cuenta** = panel inferior (`menuCuenta()`/`abrirHoja()` en `js/nucleo.js`) con secciones Dónde estás / Este dispositivo (interruptores) / Cuenta.
- Pendiente: guardar también la persona en **mermas e inventarios** (hoy solo queda en los pedidos; en mermas e inventarios figura la cuenta).
- **Junto con el compilado (al final):** redirigir `wareorders.com` y `wareorders.es` a `https://app.wareorders.com` (desde DonDominio). Revisar que en Supabase → Authentication → URL Configuration estén Site URL `https://app.wareorders.com/` y Redirect URL `https://app.wareorders.com/**`.
- Probar el escáner por cámara en los dispositivos reales.
- Visión a futuro si se lanza a más clientes: nivel «Empresa» por encima de restaurantes, usuarios por empresa, alta controlada, RGPD y publicación en tiendas.
