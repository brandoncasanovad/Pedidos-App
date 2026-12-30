# Guía de traspaso · Wareorders

Documento para continuar el proyecto en un chat nuevo: adjúntalo al empezar. Última actualización: 30/12/2026 (web v41, base v41, caché `pedidos-v76`, apps 1.2.0).

**Wareorders** es la evolución de «Pedidos PDV». Mismo repositorio, misma base de datos y nueva marca y dominio desde el 12/12/2026.

---

## Árbol de pendientes

> **Para Claude: al abrir esta guía en un chat nuevo, lo primero es enseñar este árbol en visual** (`show_widget`, formato del Anexo A), sin que Brandon lo pida. Después, una frase con lo más urgente y la pregunta de por dónde seguir. Antes de pintarlo, si hay acceso a la base, se comprueban los datos que cambian solos (cuentas con dos pasos, tareas, centro SAP…). Esta tabla y la sección 9 se actualizan a la vez.

| | Tarea | Quién | Detalle |
|---|---|---|---|
| | **SEGURIDAD** | | |
| 1a | Comprobar que una copia se abre con la clave | 🟠 Brandon | La copia diaria funciona desde el 23/12. Después, ensayar una restauración completa con Claude |
| 1b | Código del móvil en las cuentas de responsables | 🟠 Maestros y supervisores | Mi cuenta → Verificación en dos pasos |
| 1c | Instalar la app 1.2.0 y ver que entra | 🟠 Brandon | Windows, Mac o Android. En Android, desinstalar antes la anterior (última vez) |
| 1d | Revisar la política de contraseñas en Supabase | 🟠 Brandon | Authentication → Sign In / Providers → Email |
| 1e | Renovar las contraseñas de las cuentas | 🟠 Brandon | |
| 1f | Probar la web nueva en iPhone, tablet y app instalada | 🟠 Brandon | Entrar, pedido, albarán, merma y guardar ajustes |
| 1g | Revisar la actualización de GitHub que queda | 🔵 Claude | `deploy-pages`, con la próxima publicación de la web |
| 1h | Cierre por inactividad en dispositivos compartidos | ⚪ Sin decidir | |
| 1i | Mover la web a un alojamiento con cabeceras propias | ⚪ Aplazado por Brandon (28/12) | Cloudflare Pages, gratis. `web/_headers` ya está listo |
| 1j | Borrar o no lo antiguo de Supabase | 🟠 Brandon | Copias del catálogo del 14/12 y el proyecto sin uso `pedidos-pdv`. Es permanente |
| | **SIGUIENTE** | | |
| 2 | Completar el catálogo maestro | 🟠 Brandon | Unidades por caja, 57 dudas del v4 y 230 artículos sin ID SAP |
| 3 | Plantilla de SAP para traspasos | 🟠 Brandon | Un ejemplo o captura |
| | **PARA EMPEZAR A USARLO** | | |
| 4a | Cuentas de equipo de Beercode y Natoo | 🟠 Brandon | |
| 4b | Tareas de apertura y cierre | 🟠 Supervisor | Reserva Ibérica ya tiene 5 predeterminadas. Faltan Beercode, Natoo y el almacén |
| 4c | Nombres del equipo | 🟠 Supervisor | 1 de 3 locales (Reserva Ibérica, 5) |
| 4d | Activar los avisos en cada dispositivo | 🟠 Equipo | Hay 7, de supervisores y maestros. Ninguno del equipo |
| 5a | Centro SAP de cada restaurante | 🟠 Brandon | 0 de 3 |
| 5b | Correo de mermas | 🟠 Brandon | 0 de 3 |
| 5c | Natoo: mermas por zonas o todo junto | 🟠 Brandon | |
| 5e | Comprobar que SAP suma el motivo 09 | 🟠 Brandon | Se exporta en positivo. Todavía no se ha usado |
| 6 | Prueba real completa | 🟠 Brandon | Incluye el inventario con dos dispositivos a la vez |
| | **MEJORAS** | | |
| 7 | Inventario de Natoo | 🟠 Brandon | Excel |
| 8 | Correo real para altas y contraseñas | 🟠 Brandon | |
| 9 | Retocar los iconos de las apps | ⚪ Opcional | Con la próxima compilación: la W queda pegada al borde en los Android de iconos redondos |
| 10a | Traspasos activado en las altas nuevas | 🔵 Claude | Cuando lo pida |
| 10b | Elegir si un producto sale en pedidos o mermas | 🔵 Claude | Cuando lo pida |
| 11 | Ideas valoradas | ⚪ Sin decidir | Pedido sugerido, precio de coste, hora de corte, aprobar inusuales, lotes |
| | **AL FINAL** | | |
| 12 | Redirigir wareorders.com y wareorders.es | ⚪ Opcional | |
| 13 | Dudas del Excel maestro v5 | 🟠 Brandon | 3 preguntas, 35 productos nuevos, los que no se cuentan y el código «ABC123» |

🟠 necesita a una persona · 🔵 lo hace Claude solo · ⚪ sin decidir u opcional

---

## 0. Empieza por aquí

**Cómo está hoy**
- Todo lo pedido está hecho: web **v41** (caché `pedidos-v76`) y base de datos **v41** publicadas, y apps **1.2.0** compiladas. No hay nada a medias.
- **Avisos de caducidades (v38, 30/12):** notificación cada mañana a las 8:00 y al resolver una, y la fecha y hora de resolución a la vista. Solo llegan a los dispositivos con las notificaciones activadas: el 30/12, 7 de supervisores y maestros y **ninguno del equipo** (pendiente 4d).
- **Cierre automático de turnos (v41, 30/12):** a las 14:10 y a las 22:10 se cierra solo el turno que nadie haya cerrado. Hasta el 30/12 nadie había cerrado ninguno a mano.
- **Bitácora (v39 y v40, 30/12):** tarjeta «Briefing del turno», el minibriefing del turno.
- **Motivos de merma (v36, 29/12):** los 12 de SAP con su descripción. El 09 (Corrección Merma) es el único que suma en SAP; la app guarda y exporta siempre la cantidad en positivo.
- **Lo último (26/12):**
  - **Bitácora (v31, v32 y v34):** tareas próximas y calendario en «Mes», y cumplimiento general y personal en «Gerente». Para que cuente el personal, cada tarea debe llevar relleno «Para quién»: en Reserva Ibérica, 40 de las 47 no lo llevan (30/12).
  - **Logo definitivo (v33)** en la web y en las apps.
  - **Apps 1.2.0** de Windows, Mac y Android, con firma fija de Android. Los archivos están comprobados, pero **falta abrirlas en dispositivos reales** (pendiente 1c).
- **Seguridad (v35, 28/12):** los botones ya no llevan código en el HTML (`js/acciones.js`), los ajustes dependen solo del permiso «personalizar» (sin PIN), se avisa si una contraseña sale en filtraciones conocidas y hay una prueba de separación entre dos restaurantes que recorre todas las tablas.
- **Seguridad (v28, v29 y v30, 22/12):** fases 1, 2 y 3 aplicadas y publicadas. Faltan los pasos de Brandon (punto 1 de la sección 9). Protocolos: https://claude.ai/artifact/C7HX1oXW1H2Hvaqa4ePqgo (privado). La lista de riesgos está en el chat de seguridad del 22/12, **no aquí: el repositorio es público** y no se describen fallos sin cerrar.
- **Contar áreas distintas a la vez** en Inventarios (v27): **falta probarlo con dos dispositivos reales**. Todos los dispositivos tienen que cerrar y abrir la app.
- **Pantalla de inicio** nueva (propuesta A, 22/12), con la Bitácora como lo principal. Si Brandon quiere volver a la anterior: revertir `e8359bc` y subir la caché; no toca datos.
- **Copia diaria cifrada** desde el 23/12, en el repositorio privado `Wareorders-copias` (cada madrugada; se guardan 90 días).
- **Uso real:** Reserva Ibérica usa la Bitácora (5 tareas predeterminadas, 47 tareas y 41 hechas) y las mermas a diario. Beercode apenas ha empezado (1 tarea y un inventario abierto) y Natoo todavía no.

**Preguntas hechas a Brandon, sin respuesta todavía** (la 1, 2 y 3, al final de todo: no volver a preguntarlas hasta entonces, 23/12)
1. El ID SAP **514488**, ¿es de SALCHICHON IB LONCH 100GR (lo tiene puesto) o de QUESO CUÑA CORTADA SEMICURADO 500 GR (sin ID)?
2. ¿«Manzanilla (381880)», sin surtido, y «MANZANILLA», en Natoo y sin ID, son el mismo?
3. ¿«CROISSANT SEMILLADO (249834)», sin surtido, y «Croissant semillado» (240246), en Beercode, son el mismo? ¿Qué ID vale?
4. **Centro SAP** de cada restaurante.
5. **Correo de mermas** de cada restaurante.
6. ¿En **Natoo** las mermas se anotan por zonas o todo junto?
8. Captura o ejemplo de la **plantilla de SAP para traspasos**.

**Lo que tiene que hacer Brandon**
- Descargar una copia y comprobar que se abre con la clave (`COPIA_CLAVE`).
- Instalar la app 1.2.0 y ver que entra. En Android, desinstalar antes la anterior.
- Activar el código del móvil (Mi cuenta → Verificación en dos pasos), empezando por los maestros.
- No aceptar por su cuenta las propuestas «Bump…» de GitHub.
- Que el supervisor ponga las tareas de cada turno en Beercode y el almacén, y los nombres del equipo.
- Hacer una prueba rápida de inventario con dos dispositivos y dos áreas, y anularlos después.

**Qué puede hacer Claude según conteste**
- 1–3: corregir el ID o unir los artículos (el surtido pasa al que tiene ID SAP y el otro queda de baja, como con Cola Cao y Menta-poleo).
- 4–6: ponerlos en Ajustes o en la base. 7: cambiar la hora y publicar. 8: ajustar las columnas de traspasos.
- Sin esperar respuesta: el punto 10 de la sección 9, cuando él lo pida.

---

## 1. Qué es

Plataforma de **gestión de producto** para restaurantes con un almacén central. Tiene cinco funciones sobre un **catálogo maestro único**:

- **Pedidos:**
  - Los restaurantes piden al almacén.
  - El almacén prepara el pedido y genera el albarán.
  - El restaurante confirma la recepción.
  - La lista 86 avisa de lo que falta.
- **Mermas:** se registran mermas y caducidades y se exportan al ERP.
- **Inventarios:** recuento por ubicación y exportación a SAP.
- **Traspasos:** mercancía de un restaurante a otro del mismo almacén.
- **Bitácora:** tareas de apertura y cierre, relevo entre turnos, averías, notas y calendario. Es lo principal de la pantalla de inicio.

Dueño: **Brandon Casanova**, Area Manager de Lagardère en el aeropuerto de Palma (PMI).
- Restaurantes: **Beercode**, **Reserva Ibérica** y **Natoo**.
- Almacén común: **AlmacenAero**.

## 2. Reglas que hay que respetar

1. **No compilar las apps** (ni el workflow «Compilar apps» ni tags `v*`) hasta que Brandon dé el OK expreso.
2. **Publicar la web y aplicar migraciones en la base real:**
   - Se puede cuando Brandon lo ha pedido.
   - Si no lo ha pedido, primero se le enseña qué cambia y se espera su «sí».
   - El modo automático de Claude bloquea estas acciones si no hay confirmación clara.
3. **Nunca** poner la clave `service_role` en la app. La clave `anon` es pública y está en `web/config.js`.
4. No pedir ni escribir contraseñas en el chat. Los usuarios los crea el maestro desde Administración.
5. Cualquier **borrado permanente** de datos necesita confirmación explícita de Brandon.
6. No tocar las tareas programadas existentes si no lo pide.
7. **Responder en español.** A Brandon le importa sobre todo el uso real del día a día. Suele estar con varias cosas a la vez: conviene avanzar solo lo que no necesita su atención y agrupar las preguntas.
8. Datos de prueba siempre genéricos: no usar nombres ni correos reales en pruebas.
9. **La lista de pendientes (sección 9) solo tiene lo que falta, por orden de prioridad.** Cada vez que una tarea se hace o se descarta, **se borra de la sección 9** y se anota en «Cambios» (sección 10); si aparece una tarea nueva, se mete en su sitio según la prioridad y se renumera. La tabla «Árbol de pendientes» del principio se actualiza a la vez. Todo en el mismo commit que el trabajo.
10. **Al abrir esta guía en un chat nuevo, y siempre que Brandon pida los pendientes («el árbol», «qué falta»), se le enseñan en visual**, con el formato del Anexo A (árbol con tarjetas por bloque, número, tarea y pastilla de quién la hace). Nunca en texto plano ni con un árbol de caracteres.

## 3. Enlaces y servicios

| Qué | Dónde |
|---|---|
| App web / PWA | **https://app.wareorders.com/** (la antigua `brandoncasanovad.github.io/Pedidos-App/` redirige sola) |
| Repositorio | https://github.com/brandoncasanovad/Pedidos-App (rama `main`) |
| Supabase | proyecto `ugdarmnwhfpwoawxdqca` (https://ugdarmnwhfpwoawxdqca.supabase.co) |
| Dominios | `wareorders.com` y `wareorders.es`, comprados en **DonDominio** |
| Muestras de diseño | Lienzos en Claude (privados de Brandon): «Nuevo aspecto» https://claude.ai/artifact/R7aEGoKdy1Mz7kVwsZezX7 · «Bitácora» https://claude.ai/artifact/CqBELn5HmxUrShzhWgw7rt · «Pantalla de inicio» https://claude.ai/artifact/QJFopJGi74aYW52PMfifmc |
| Apps compiladas (1.2.0, se actualizan solas) | https://github.com/brandoncasanovad/Pedidos-App/releases/tag/v1.2.0 |
| Proyecto de Claude | «WAREORDERS», creado por Brandon el 23/12 con sus instrucciones, esta guía, el Excel maestro y este repositorio |
| Manual del equipo | https://claude.ai/artifact/SntHQSj1z9fxbkMqWfdN9n (privado de Brandon). Si cambia una pantalla, se actualiza también |
| Versión antigua (sustituida) | https://brandoncasanovad.github.io/Pedidos/ |

**Configuración del dominio (no tocar sin motivo):**
- **DNS en DonDominio** (`wareorders.com`):
  - CNAME `app` → `brandoncasanovad.github.io`
  - TXT `_github-pages-challenge-brandoncasanovad`: es la verificación de GitHub, no se borra.
  - Se quitó el comodín `*` de parking.
- **GitHub:**
  - Dominio verificado en la cuenta.
  - En el repositorio: *Custom domain* `app.wareorders.com` y *Enforce HTTPS*.
- **Supabase** → Authentication → URL Configuration:
  - Site URL `https://app.wareorders.com/`
  - Redirect URL `https://app.wareorders.com/**`
- **App:** `web/config.js` → `WEB_URL = https://app.wareorders.com/`.
- **Logos:** los de los restaurantes en la base apuntan a `https://app.wareorders.com/logos/…`.

## 4. Arquitectura

| Parte | Detalle |
|---|---|
| Frontend | HTML en `web/index.html` (sin framework) y estilos base dentro del propio `index.html`. **`web/css/aspecto.css`** se carga después y define el aspecto actual. El JS está en `web/js/` (ver la lista de abajo). |
| Fuentes | Inter (texto) y Space Grotesk (títulos), en `web/vendor/fuentes/` con licencia OFL. Van incluidas para que funcionen sin conexión. |
| Librerías | En `web/vendor/`: `supabase.js`, `xlsx` (SheetJS) y `zxing-browser` (escáner, se carga solo cuando hace falta). |
| PWA | `web/manifest.webmanifest` (nombre «Wareorders») y `web/sw.js` (network-first, con `cache:'no-cache'` para no servir versiones antiguas que el navegador guarda hasta 10 min; la instalación baja los archivos con `cache:'reload'`). **Hay que subir el nombre de caché en cada publicación** (ahora `pedidos-v68`). Si se añade un archivo, se añade también a la lista `BASE` de `sw.js`. |
| Apps | Tauri 2 en `src-tauri/` (Windows, Mac y Android), versión **1.2.0** (logo nuevo, compilada el 26/12 con OK de Brandon). **Desde la 1.1.0 cargan `https://app.wareorders.com/`** (`app.windows[0].url`; `capabilities/default.json` → `remote.urls`), así que se actualizan solas al publicar la web: solo hay que recompilar si cambia la propia app (icono, nombre, permisos). Necesitan conexión la primera vez; luego el `sw.js` sirve la caché sin red. El `identifier` no se toca. |
| Backend | Supabase: Postgres, Auth, RLS, Realtime, Storage (buckets `productos` y `mermas`), Edge Function `enviar-push` y Vault. |
| Publicar web | Workflow `.github/workflows/web.yml`. Se lanza con cada push a `main` que toque `web/**` y tarda unos 20 s. |
| Compilar apps | Workflow `.github/workflows/compilar-apps.yml`, a mano o con tags `v*`. **No lanzar sin OK.** Antes se sube la versión en `package.json`, `src-tauri/tauri.conf.json` y `src-tauri/Cargo.toml`. Si faltan los secretos de la firma, Android se detiene. |

**Orden de los archivos JS.** Son scripts clásicos que comparten funciones y variables globales: **no se pueden repetir nombres de función entre archivos**, porque el último que carga pisa al anterior.

| Archivo | Contenido |
|---|---|
| `marco.js` | Se carga el primero: la app no se usa dentro de otra página. Apunta lo que trae el navegador (`DE_SERIE`), que los botones no pueden llamar. |
| `acciones.js` | Botones y campos: lee `data-click`, `data-change`, `data-input`, `data-submit` y `data-enter`, y llama a la función. También las acciones pequeñas de cada pantalla. |
| `arranque.js` | Se carga el último: llama a `iniciar()`. |
| `modulos.js` | Entrada: «¿Quién eres?» y pantalla de inicio. «Cargado en SAP» y unidades SAP. Catálogo maestro con importación segura e historial. Ubicaciones. Utilidades de Excel. |
| `inventarios.js` | Inventarios. |
| `mermas.js` | Mermas. |
| `nucleo.js` | Estado, utilidades, diálogos, menú de cuenta (panel inferior), push, sesión, carga de datos, tiempo real y navegación. |
| `pedidos.js` | Inicio de Pedidos, Nuevo pedido, frecuentes, pedidos sin conexión y Mis pedidos. |
| `faltantes.js` | Lista 86. |
| `almacen.js` | Almacén, preparación por ubicación y albaranes. |
| `caducidades.js` | Caducidades. |
| `ajustes.js` | Ajustes y Administración, incluidos usuarios con bloqueo e historial. |
| `escaner.js` | Escáner. |
| `resumen.js` | Resumen. |
| `altas.js` | Alta de restaurante, colores sacados del logo (también en Ajustes), solicitudes en Administración y usuarios del supervisor. |
| `enlaces.js` | Enlaces por código: código y solicitudes del restaurante, «Restaurantes enlazados» y pantalla «Enlaza tu primer restaurante». |
| `traspasos.js` | Traspasos del almacén (De → A), su Excel SAP e histórico. |
| `bitacora.js` | Bitácora: turno, calendario del mes y pestaña del gerente. También el panel del turno de la pantalla de inicio. |
| `catalogo.js` | Excel oficial del catálogo (Articulos + Surtido + Inventario): importar con vista previa, descargar en el mismo formato y plantilla vacía. |
| `dospasos.js` | Verificación en dos pasos: activar, pedir el código al entrar, quitar y móvil perdido. |

**No se escribe código en el HTML** (ni `onclick` ni `<script>` con contenido): la política de la web lo bloquea. `web/_headers` tiene las cabeceras de seguridad para un alojamiento que las admita; GitHub Pages lo ignora.

**SQL** (`supabase/`). **Todo está aplicado en la base real (v38 el 30/12; la v26, de la v31 a la v34, la v37, la v39 y la v40 son solo web).** Para montar desde cero: **01 → v5 → v6 → v7 → v8 → v9 → v10 → v11 → v12 → v13 → v14 → v15 → v16 → v17 → v18 → v19 → v20 → v21 → v22 → v23 → v24 → v25 → v27 → v28 → v29 → v30 → v35 → v36 → v38**. Cargas de datos puntuales en `supabase/datos/` (no forman parte del montaje).

| Archivo | Contenido |
|---|---|
| `01_estructura.sql` | Script maestro, idempotente. Incluye v2 (seguimiento, recepción, notas, plantillas, caducidades), v3 (push) y v4 (stock, fotos, informes). |
| `v5_faltantes.sql` | Lista 86, automática con los albaranes, con sus notificaciones. |
| `v6_modulos.sql` | Permisos por módulo, catálogo maestro (`articulos`), inventarios, mermas y centro SAP. |
| `v7_seguridad.sql` | Importación segura del catálogo (`articulos_importar_v2`), historial del catálogo (`articulos_historial`, por trigger) y gestión de usuarios (`admin_registro`, `admin_bloquear_usuario`; `admin_usuarios` devuelve `bloqueado`). |
| `v8_limpieza_seguridad.sql` | Limpieza de avisos de Supabase: `search_path` fijo en `email_de_usuario`, `marcar_item` y `marcar_todo`; funciones de trigger fuera de la API; `puede_foto` solo para usuarios con sesión. |
| `v9_enlaces.sql` | Enlaces por código: `restaurante_privado.codigo_enlace` (XXXX-XXXX, regenerable), `almacenes` y `almacen_usuarios`, `enlaces` (pendiente → aceptado/rechazado/quitado) y `enlace_intentos` (máx. 10 fallos por hora). Tipo de acceso `supervisor`. RPC `enlace_codigo`, `enlace_regenerar`, `enlace_solicitar`, `enlace_responder`, `enlace_quitar`, `enlaces_ver`, `admin_almacenes`. Los accesos de almacén y supervisor salen de los enlaces aceptados (`recalcular_accesos`). |
| `v10_altas_supervisor.sql` | Alta abierta con aprobación (`altas_restaurante`; `alta_solicitar` y `alta_estado` también sin sesión; `admin_altas`, `admin_alta_resolver`). Supervisor gestiona usuarios de sus restaurantes (`sup_usuarios`, `sup_crear_usuario`, `sup_editar_permisos`, `sup_cambiar_clave`, `sup_bloquear`). `crear_cuenta` interna. |
| `v11_mermas_jornada.sql` | Mermas con jornada: `mermas_motivos` (01–11, descripción opcional que edita el maestro), `mermas_jornadas` (una abierta por restaurante; cierre automático al usar Mermas otro día), `mermas` = líneas (índice único jornada+zona+artículo+motivo+formato), `mermas_aportes` (cada aportación, `cliente_id` único: un reenvío no suma dos veces); RPC `aporte_quitar`, `restaurantes.correo_mermas`. RPC `jornada_actual`, `jornada_cerrar`, `jornada_enviada`, `motivo_merma_guardar`, `restaurante_correo_mermas`. |
| `v13_almacen_traspasos.sql` | Almacén con mermas, inventarios y traspasos. `permiso()`: el almacén tiene `mermas`, `inventarios` y `traspasos` en sus restaurantes. `es_almacen_de`, `almacen_de`. Mermas: `mermas_jornadas.del_almacen` (libreta del almacén aparte; índice único abierta por restaurante + del_almacen), `mermas.area`, `jornada_actual(…, p_almacen)`, `merma_registrar` con `almacen` y `area`. Inventario: `ubicaciones.del_almacen` y `almacen_ubicacion(restaurante)` (crea/pone al día la ubicación del almacén con el surtido y áreas de pedidos). Traspasos: `traspasos`, `traspaso_lineas`, `traspaso_crear`, `traspaso_anular`, `traspaso_exportado`. Catálogo: `articulos.no_traspasable` y `articulo_traspasable`. |
| `v14_traspasos_restaurantes.sql` | Traspasos desde los restaurantes. Permiso `traspasos` (restaurante con el permiso, almacén y supervisor; `admin_guardar_accesos` lo guarda). `mismo_almacen(a,b)`: enlace automático si los dos están aceptados en el mismo almacén. `traspasos.iniciado_por` (almacen/restaurante), `estado` (enviado → recibido / incidencias), `recibido_at/por`, `nota_recepcion`; `traspaso_lineas.recibido`. RPC `traspaso_destinos`, `traspaso_crear` (modo `desde: 'restaurante'`, push al destino), `traspaso_recibir`, `traspaso_anular`, `traspaso_exportado`; RLS con `ve_traspaso`. |
| `v15_catalogo_uso.sql` | `productos.uso` ('pedidos' = Pedidos y mermas / 'mermas' = solo mermas: productos de venta como cafés, copas, bocadillos y platos) y `productos.stock_objetivo` (del Excel de Natoo; la app aún no lo usa). `almacen_ubicacion` deja fuera los de solo mermas. En la web, los de solo mermas no salen en Nuevo pedido (ni sus secciones si solo tienen esos), 86 ni traspasos; sí en Mermas; en Ajustes llevan la etiqueta «solo mermas». |
| `v16_uso_solo_pedidos.sql` | `productos.uso` admite 'solo_pedidos' (sale en Pedidos, no al anotar Mermas ni en su búsqueda). Etiqueta «solo pedidos» en Ajustes. |
| `v17_mermas_por_zona.sql` | `restaurantes.mermas_por_zona` (true = cada zona anota lo suyo, con botones Todas/Sala/Cocina; false = todo junto, salen todos los artículos de merma y la libreta se agrupa por área; null = sin decidir: la app lo pregunta a quien tiene «personalizar» al abrir Mermas). RPC `restaurante_mermas_zona`. Se cambia en Ajustes con Mermas abierta. Beercode = por zonas, Reserva Ibérica = todo junto (14/12); Natoo sin decidir. |
| `v18_historico_borrar.sql` | RPC `historico_borrar(tipo, id)` solo maestro: 'merma' (jornada y sus líneas), 'pedido' (con su albarán), 'inventario', 'traspaso'. Queda en `admin_registro` como `borrar_historico`. |
| `v19_importar_catalogo.sql` | (1) Inventario por área: `ubicacion_articulos` e `inventario_lineas` únicos por artículo + **área**, `ubicacion_articulos.formato`, `inventario_contar(…, p_area)`. (2) RPC `catalogo_importar(articulos, surtido, restaurante, aplicar, sobrescribir, reemplazar, descargado, inventario)`: valida y aplica todo o nada; la vista previa hace el trabajo y lo deshace. Maestro (restaurante null) = todas las hojas; restaurante con permiso `catalogo` = su Surtido y su Inventario. Quitar del surtido = `activo=false`. `txt_norm()` compara sin mayúsculas ni tildes. |
| `v20_inventario_almacen.sql` | «Almacen» del Excel es la ubicación del almacén: `del_almacen` = true (trigger `ubicacion_es_almacen` al crearla). `ubicaciones.del_surtido` = la automática con las áreas de pedidos, solo donde no hay «Almacen»; al crear «Almacen» se da de baja sola. `inventario_contar` sin área usa la del inventario parcial. |
| `v21_inventario_anadir_areas.sql` | `inventario_anadir_areas(inventario, areas)`: suma áreas a un parcial abierto; con todas, pasa a completo. |
| `v22_cargado_sap.sql` | «Cargado en SAP»: `sap_at` y `sap_por` en `mermas_jornadas`, `inventarios`, `traspasos` y `albaranes`; RPC `sap_marcar(tipo, id, cargado, persona)`. Reabrir un inventario quita la marca. |
| `v23_bitacora.sql` | Bitácora: `bitacora_plantillas`, `bitacora_tareas`, `bitacora_eventos`, `bitacora_notas`, `bitacora_relevos`. Permisos `bitacora` y `bitacora_gestion` (gerente). RPC `bitacora_dia` (genera las tareas del día), `bitacora_marcar`, `bitacora_averia`, `bitacora_leer`, `bitacora_cerrar_turno`. Al cerrar un inventario se marca su evento. |
| `v24_bitacora_almacen_global.sql` | Bitácora propia del almacén y creación en varios locales. `bitacora_locales` (un restaurante o un almacén, con su mismo id; en las tablas de la bitácora la columna `restaurante_id` es ese local), `bitacora_permiso`, `bitacora_locales_ver`, columna `grupo`. |
| `v25_personas_supervisor_almacen.sql` | `personas` (nombres de «¿Quién eres?» por restaurante; los cambia quien tiene `bitacora_gestion`). `supervisor_almacen`: un supervisor puede llevar además un almacén (vista Almacén y su bitácora). El maestro pone los restaurantes de un supervisor sin códigos (`p_permisos.sync`). |
| `v27_inventarios_a_la_vez.sql` | Varios inventarios parciales abiertos en la misma ubicación, sin compartir área. Quita el índice `inventarios_abierto_uq`; rehace `inventario_abrir` e `inventario_estado`. (La v26 es solo web.) |
| `v28_seguridad_sesiones.sql` | Seguridad, fase 1. `yo()` = la cuenta que llama solo si su sesión sigue abierta: **las comprobaciones de permisos usan `yo()`, no `auth.uid()`**. `sesion_vigente()`, `cerrar_sesiones()` (al cambiar la contraseña o bloquear). Nombre y tipo de la cuenta en `raw_app_meta_data`. `items_validos()` revisa los artículos de pedidos, albaranes y habituales. `crear_mi_restaurante` ya no se puede llamar desde la app. `permiso()` en plpgsql, con las mismas reglas. |
| `v29_cuentas.sql` | Seguridad, fase 2. Verificación en dos pasos: `yo()` pide el código a quien la tiene activada; `admin_dos_pasos`, `admin_quitar_dos_pasos`. `clave_segura()`: 10 caracteres o más, sin el usuario ni palabras fáciles. `push_guardar()`: un dispositivo pasa a la cuenta que entra. Rol `copias`: solo lectura, sin acceso hasta que Brandon le ponga contraseña. |
| `v30_publico.sql` | Seguridad, fase 3. `demasiados_intentos()` y límite por conexión en el alta; `alta_solicitar` contesta igual tenga o no cuenta ese correo. Bucket `mermas` privado: las fotos se ven con enlaces que caducan. |
| `v35_cierres.sql` | Cierra a la API las funciones que la web no llama (la base las sigue usando por dentro) y los permisos de tabla de serie que no se usan. `guardar_ajustes` pide solo el permiso «personalizar»: los parámetros del PIN siguen por compatibilidad, pero no hacen nada. **No quitar el permiso** a `permiso`, `puede_acceder`, `bitacora_permiso`, `es_superadmin`, `es_de_la_plataforma`, `ve_traspaso`, `puede_foto`, `puede_foto_merma`, `yo` ni `nombre_usuario`: las usan las reglas de acceso. |
| `v36_motivos_merma.sql` | Motivos de merma 01–12 con la descripción de SAP. `merma_registrar` admite el 12. No cambia mermas anotadas ni pisa las descripciones que ponga el maestro. |
| `v38_avisos_caducidades.sql` | Avisos push de caducidades: `push_caducidad_resuelta` (trigger al resolver) y `caducidades_aviso_diario()` (resumen de la mañana), con `caducidades_gente(restaurante)` para los destinatarios. Tarea de **pg_cron** `caducidades-aviso-diario`, a las 6:00 y 7:00 UTC: la función solo sigue si en Palma son las 8. Para quitarla: `select cron.unschedule('caducidades-aviso-diario');`. |
| `v41_cierre_automatico.sql` | `bitacora_cierre_automatico()`: cierra el turno que nadie haya cerrado, 10 minutos después de su hora. Tarea de **pg_cron** `bitacora-cierre-automatico`, a las 12:10, 13:10, 20:10 y 21:10 UTC: la función solo sigue si en Palma son las 14:10 o las 22:10. Para quitarla: `select cron.unschedule('bitacora-cierre-automatico');`. |
| `datos/2026-12-14b_surtido_v4.sql` | Surtido del «Catalogo maestro Wareorders v4» (formato nuevo con AREA_PEDIDOS y AREA_MERMAS). Copia previa en `respaldo.*_20261214b`. |
| `datos/2026-12-14_catalogo_maestro.sql` | Carga del catálogo maestro (borrador 3) del 14/12. Copia lo anterior en el esquema `respaldo` (tablas `*_20261214`), borra el catálogo viejo y carga 655 artículos y 1.299 productos. |
| `v12_inventario_persona.sql` | `inventario_lineas.persona` y `inventario_contar(…, p_persona)`: cada recuento guarda quién lo contó («¿Quién eres?»); sale en la fila y en el Excel («Contado por»). |

## 5. Modelo de datos y permisos

**Jerarquía:** Restaurante → Zona (Cocina o Sala) → Sección (`areas`) → Productos. Cada dispositivo elige su zona y solo ve los productos de esa zona.

**Tablas principales**
- `restaurantes` (incluye `color`, `logo_url` y `centro_sap`), `zonas`, `areas`, `productos` y `puntos_venta`.
- `pedidos`:
  - Los artículos van en `items` (jsonb), cada uno con un `color` (red, amber o green) que marca el almacén.
  - El pedido guarda `origen` (la zona) y `persona` (quién pide).
- `albaranes`, `plantillas` y `caducidades`.
- `faltantes` (lista 86):
  - Una fila por cada cosa que falta en un restaurante.
  - Guarda `origen` (restaurante, almacen o albaran), autor, nota y `estado`.
  - Al reponerse se rellenan `resuelto_at`, `resuelto_por` y `resuelto_como`.
  - Solo se escribe con las RPC `faltante_anadir`, `faltante_resolver`, `faltante_reabrir` y `faltante_estado`.
- `productos.uso` (v15/v16): 'pedidos' (Pedidos y mermas), 'mermas' (solo al anotar mermas) o 'solo_pedidos'. Cada fila del Excel (AREA_PEDIDOS / AREA_MERMAS) se guarda así: mismas áreas → una fila 'pedidos'; distintas → una 'solo_pedidos' en el área de pedidos y otra 'mermas' en la de mermas. `productos.stock_objetivo`: referencia, sin uso todavía.
- `productos.sin_stock` significa «está en el 86». Lo mantiene un trigger a partir de `faltantes`; no se escribe a mano.
- `accesos` (usuario ↔ restaurante, con tipo y permisos), `superadmins` y `push_suscripciones`.

**Catálogo maestro (v6 y v7)**
- `articulos`:
  - Campos: nombre, `id_sap`, código, código de barras, unidad base, `formatos` con equivalencia (`[{"nombre":"Caja","factor":12}]`), categoría, `activo`, `actualizado` y `actualizado_por`.
  - Un artículo por nombre y por ID SAP.
- Cada fila de `productos` (el surtido de pedidos de cada restaurante) tiene un `articulo_id`. Lo pone un trigger: `articulo_de()` busca por ID SAP o por nombre y, si no existe, crea el artículo.
- Solo el maestro edita el catálogo maestro, con `articulo_guardar` y `articulos_importar_v2`.
- `articulos_historial`:
  - Cada alta, cambio (con antes → después), baja o reactivación.
  - Indica el origen (manual o Excel) y quién lo hizo.
  - Se consulta con `articulos_historial_ver`.

**Inventarios (v6)**
- `ubicaciones` (con `centro_sap` opcional) → `ubicacion_articulos` (artículo + área, con `formato` y `orden`; el mismo artículo puede ir en varias áreas) → `inventarios` → `inventario_lineas`.
- Por ubicación puede haber abierto **un completo, o varios parciales a la vez si no comparten área** (v27, trigger `inventario_sin_choque`). Cada dispositivo recuerda en cuál entró (`inv_elegido_<ubicación>`). Estados: abierto → revisión → cerrado, o anulado.
- Se escribe con las RPC `inventario_abrir`, `inventario_contar` (con `p_persona` desde v12 y `p_area` desde v19), `inventario_estado`, `inventario_exportado`, `ubicacion_importar` y `ubicacion_anadir`.
- `inventario_lineas.persona` (v12): quién contó cada línea según «¿Quién eres?».

**Mermas (v6 + v11)**
- `mermas_motivos`: códigos fijos 01–12 (SAP) con descripción opcional que edita el maestro (`motivo_merma_guardar`).
- `mermas_jornadas`: la libreta; **una abierta por restaurante** (índice único). Se cierra con `jornada_cerrar` o sola al usar Mermas otro día (`mermas_cierre_automatico`). `jornada_enviada` marca la jornada y sus líneas como exportadas.
- `mermas` = **líneas** de la libreta: artículo, cantidad total, formato, factor, motivo (01–12), zona, `jornada_id`, `anulada_*`, `exportada_*`. Índice único jornada + zona + artículo + motivo + formato (solo líneas vivas): `merma_registrar` hace `insert … on conflict do update set cantidad = cantidad + …`, así que **en la misma zona lo mismo se suma** y la base suma de una en una.
- `mermas_aportes`: cada aportación (cantidad, persona, cuenta, fecha, nota, foto, `cliente_id` único para no sumar dos veces un reenvío). `aporte_quitar` resta de su línea; si llega a 0, la línea queda anulada. `merma_anular` anula la línea entera.
- `restaurantes.correo_mermas` (`restaurante_correo_mermas`): destino de «Enviar por correo».
- Las mermas y los inventarios **van siempre ligados a un restaurante** (`restaurante_id`). Las del almacén (v13) se imputan al restaurante elegido y a su área, pero en su **propia libreta** (`del_almacen`) y su **propia ubicación** (`del_almacen`): el restaurante no las ve en su libreta ni en su histórico.

**Traspasos (v13)**
- `traspasos` (De = `origen_id`, A = `destino_id`, nombres y centros SAP guardados, nota, `cliente_id` único, anulado/exportado) → `traspaso_lineas` (artículo, ID SAP obligatorio, área de origen, cantidad, formato, `formato_sap`, `en_destino`).
- Solo el almacén de los dos restaurantes (o el maestro) los crea (`traspaso_crear`). Se bloquea sin ID SAP o con `no_traspasable`; si el destino no tiene el artículo en su surtido se guarda `en_destino = false` (aviso, no bloqueo).
- Formatos del catálogo: cada uno puede llevar su abreviatura SAP (`{"nombre":"Caja","factor":12,"sap":"CJ"}`); en el Excel y en el editor se escribe «Caja=12 (CJ)».

**Usuarios**
- Se entra con **nombre de usuario**, que internamente se convierte en `usuario@usuarios.pedidos.local`.
- `admin_registro` (v7) guarda el historial de administración: alta, cambio de permisos (antes → después), contraseña (sin guardarla nunca), bloqueo, desbloqueo y borrado.
- El bloqueo usa `auth.users.banned_until`.
- **Tipos de cuenta:**
  - **Maestro** (tabla `superadmins`): lo ve todo. **No sale en `accesos`**: para saber qué puede hacer una cuenta hay que mirar las dos tablas.
  - **Restaurante:** pertenece a un solo restaurante. Sus permisos se activan uno a uno: `pedidos`, `albaranes`, `catalogo`, `personalizar`, `caducidades`, `informes`, `mermas`, `inventarios`, `traspasos` (v14), `bitacora` y `bitacora_gestion` (gerente, v23).
  - **Almacén:** pertenece a una ficha de almacén (`almacenes`, p. ej. «AlmacenAero»); todos sus usuarios comparten restaurantes. Tiene Pedidos (Almacén, Albaranes y Caducidades), Mermas, Inventarios, Traspasos y su propia Bitácora.
  - **Supervisor** (managers y Area Managers): ve y gestiona sus restaurantes (todo menos preparar pedidos). No ve Administración. Puede llevar además un almacén (v25).
  - **Enlaces por código (v9):** almacén y supervisor no eligen restaurantes; escriben el código del restaurante y el restaurante acepta o rechaza (maestro, supervisor o quien tenga «personalizar»). El código se ve y se regenera en el menú de cuenta → «Código y enlaces».
- **Nombre y tipo** de la cuenta: `raw_app_meta_data` (v28). `raw_user_meta_data` lo puede cambiar el propio usuario: no usarlo nunca para permisos ni firmas.
- La función clave es `permiso(restaurante, clave)`: todas las RLS y RPC se apoyan en ella.

**Datos guardados en cada dispositivo** (no en la base)

| Clave | Contenido |
|---|---|
| `dev_<restaurante>` | Zona (`origen`), persona y avisos. |
| `personas_<restaurante>` | Nombres de «¿Quién eres?» de ese dispositivo; solo se usan mientras el gerente no haya puesto la lista del local (tabla `personas`, v25). |
| `quien_<restaurante>` | En `sessionStorage`: indica que ya se respondió «¿Quién eres?» en esta apertura de la app. |

**Pestañas:**

| Nº | Pestaña | Quién la ve | Función |
|---|---|---|---|
| 0 | Pedidos (Inicio · Nuevo pedido · Mis pedidos) | permiso `pedidos` | Pedidos |
| 1 | Almacén | cuentas de almacén y maestro | Pedidos |
| 2 | Albaranes | permiso `albaranes` o almacén | Pedidos |
| 3 | Ajustes | permiso `catalogo` o `personalizar` | común |
| 4 | Administración | maestro | común |
| 5 | Caducidades | permiso `caducidades` o almacén | **todas las funciones** (14/12) |
| 6 | Resumen | permiso `informes` (el maestro empieza aquí) | Pedidos |
| 7 | 86 | quien tenga pedidos, almacén, informes o catálogo | Pedidos |
| 8 | Mermas | permiso `mermas` | Mermas |
| 9 | Inventario | permiso `inventarios` | Inventarios |
| 11 | Bitácora | permiso `bitacora` (restaurante y supervisor); el almacén tiene la suya | Bitácora |
| 10 | Traspasos | permiso `traspasos` (almacén, supervisor o usuario de restaurante con el permiso) | Traspasos |

- Qué pestañas se ven depende de `pestanaVisible = pestanaPermitida && enModulo`.
- El módulo abierto se guarda en `UI.modulo`.
- La vista Almacén del maestro se abre con `abrirAlmacen()` (bandera `UI.enAlmacen`, comprobación con `vistaAlmacen()`).

## 6. Qué hace la app hoy

**Entrada**
- **Marca Wareorders:**
  - **Logo definitivo (26/12, del boceto de Brandon):** «Wareorders» en letra redonda inclinada. La W hace de horquillas de una transpaleta y de ella sale el timón ámbar, con la rueda en el codo y el asa triangular. En el icono va solo la W con el timón.
  - Archivos en `marca/` (SVG y PNG para fondo oscuro, fondo claro y una tinta). Se generan todos con `herramientas/marca/generar.py`; no se retocan a mano. En la web es el símbolo `#ware-logo` de `index.html` (`--simbolo` lo escribe) y se pinta con `marcaWare()`.
  - Ámbar del logo `#FFB23E` (`#E08A00` sobre blanco). Propuestas: https://claude.ai/artifact/DhcyFnAoAVzpT4Wn4krKtb (elegida la 4A).
  - Color de marca: tinta `#1C2733`.
- **Inicio de sesión:**
  - Franja oscura con rejilla y el texto «Gestión de producto · Pedidos, mermas e inventarios», sin nombres de restaurantes.
  - Debajo: «¿No puedes entrar? Pide a tu responsable que te cambie la contraseña».
- **«¿Quién eres?»:**
  - Solo en cuentas de restaurante, que son los dispositivos compartidos.
  - Se pregunta una vez cada vez que se abre la app.
  - Muestra el logo del local y la zona del dispositivo, y los nombres del equipo.
  - **Los nombres van con el restaurante** (tabla `personas`, v25) y son los mismos en todos los dispositivos. Solo los añade o quita el gerente, aquí o en Bitácora → Gerente → Personas. Mientras no ponga el primero, cada dispositivo usa los suyos, con «Otra persona».
  - Permite cambiar la zona del dispositivo.
  - El nombre elegido va en los pedidos.
- **Pantalla de inicio (v26, `pintarFunciones` en `modulos.js` y `…InicioBit` en `bitacora.js`):**
  - Arriba, el logo y el nombre del local en grande (cambia de restaurante), el saludo, la fecha, «No soy Laura» y la inicial, que abre «Mi cuenta».
  - Lo principal es el **turno de ahora** de la Bitácora: progreso, relevo sin leer, averías abiertas, hasta 4 tareas que se marcan ahí mismo (primero lo pendiente y prioritario), «Abrir bitácora» y «Anotar». Siempre es de hoy y se actualiza sola.
  - Debajo, el próximo evento y las demás funciones en botones pequeños: lo pendiente o «Al día».
  - Sin permiso de Bitácora salen solo las funciones. Con una sola función, entra directo. El almacén ve lo mismo con su bitácora.
  - Propuestas A–D: https://claude.ai/artifact/QJFopJGi74aYW52PMfifmc (elegida la A).
- El maestro y el almacén no pasan por «¿Quién eres?».
- **Menú de cuenta:**
  - Panel que sube desde abajo, con tres secciones: «Dónde estás» (persona, restaurante, función y zona), «Este dispositivo» (interruptores de avisos, notificaciones y vista grande) y «Cuenta» (cambiar mi contraseña y panel de administración).
  - «Cerrar sesión» va abajo, aparte. Cierra solo ese dispositivo (v28).

**Aspecto general**
- Misma paleta de siempre: fondo gris claro, tarjetas blancas y verde, ámbar y rojo para los estados.
- El color de cada restaurante es el principal (Beercode `#B5122A`, Natoo `#3A2338`, Reserva Ibérica `#1F1B16`), y su logo va arriba.
- Controles de 44 px o más y campos con letra de 16 px, para que el iPhone no haga zoom.
- **Según el tamaño de pantalla:**
  - **Móvil:** pestañas fijas abajo, con icono y nombre.
  - **Tablet:** pestañas en una segunda fila arriba.
  - **Escritorio:** todo en una fila.
- Iconos SVG lineales (sprite `<symbol id="i-…">` y helper `I('nombre')`). No se usan emojis.
- Diálogos propios (`dialogo`, `confirmar`, `pedirTexto`), porque los nativos fallan en Tauri y Android.

**Pedidos**
- **Inicio:** saludo, buscador (lleva a Nuevo pedido ya filtrado), botón grande «Nuevo pedido», «Repetir último», «Habituales», estado del último pedido y aviso del 86.
- **Nuevo pedido:**
  - Organizado por secciones, con Frecuentes y notas por pedido y por artículo.
  - Avisa si un producto está en el 86 y muestra fotos de producto.
  - La fila con cantidad se resalta y «Enviar pedido» queda siempre a la vista.
  - **Sin conexión:** los pedidos se guardan en el dispositivo y se envían solos al volver la red, sin duplicarse.
- **Mis pedidos:**
  - Cada pedido en curso muestra una línea de estados vertical con la hora de cada paso. Si está servido, «Confirmar recepción» va destacado en la tarjeta. Los recibidos y cancelados salen compactos y se despliegan al tocarlos.
  - Estados: Enviado → En preparación → Servido → Recibido (o Recibido con incidencias), o Cancelado.
  - Se puede corregir o cancelar mientras el almacén no haya empezado.
  - La recepción se confirma indicando qué no llegó.
- **Almacén:**
  - Marca por colores y genera el albarán.
  - Desde 820 px (tablet o escritorio), «Por pedido» se ve en dos columnas: pedidos a la izquierda y detalle a la derecha, con botones grandes ✓ / − / ✕ y un pie fijo con el progreso, «Todo surtido» y «Generar albarán». En el móvil siguen las tarjetas desplegables.
  - Vista por ubicación que junta los pedidos de todos los restaurantes.
  - Escáner por cámara o con lector USB o Bluetooth.
  - Lista de productos sin stock y vista grande para tablet.
  - Aviso de pedidos inusuales.
- **Lista 86:**
  - Se apunta desde el restaurante o desde el almacén.
  - Es automática con los albaranes: rojo → entra en el 86; verde → sale.
  - Cada faltante tiene estado: Sin gestionar, Pendiente de pedir, Pedido realizado, En camino, Sin stock proveedor o Descatalogado.
  - Tiene historial de 7 días y notificaciones push agrupadas.
- **Albaranes:** impresión o PDF, con quién pidió, quién preparó y quién recibió.
- **Resumen:**
  - Avisos de incidencias, pedidos atascados, caducados e inusuales.
  - Indicadores por restaurante.
  - Consumo por periodo, exportable a Excel.

**Mermas y Caducidades**
- **Mermas** (rediseñado el 13/12/2026 a partir de la app antigua de mermas):
  - **Anotar (como Nuevo pedido):** artículos de la zona del dispositivo por secciones (empieza en Frecuentes), búsqueda por nombre/ID SAP/código y escáner (cada lectura suma 1). Cada fila con −/+ y su formato (se cambia tocándolo); al poner cantidad aparecen los **12 motivos en cuadrícula, con número y nombre** (elegido por Brandon el 29/12); al elegir uno se recogen en una línea con «Cambiar» (códigos y descripciones de SAP; el maestro puede cambiar la descripción en Ajustes). Barra fija abajo: «Anotar N mermas» (solo con todos los motivos elegidos) y «Nota o foto» por artículo. Un mismo artículo con dos motivos se anota en dos tandas.
  - **Por zonas o todo junto** (v17, por restaurante): **Beercode por zonas** (cada zona anota lo suyo; botones Todas · Sala · Cocina para anotar en otra zona); **Reserva Ibérica todo junto** (salen todos los artículos de merma, sin zonas; libreta agrupada por área); **Natoo sin decidir** (la app lo pregunta al abrir Mermas a quien tiene «personalizar»). Se cambia en Ajustes con Mermas abierta.
  - **Qué sale:** solo los productos con AREA_MERMAS (uso 'pedidos' o 'mermas'); los «solo pedidos» (limpieza, menaje) no salen ni al buscar.
  - **Libreta de hoy:** una jornada por restaurante, compartida por todas las personas y zonas. **Dentro de la misma zona, el mismo artículo con el mismo motivo y formato se suma a su línea** (la base suma de una en una con `on conflict … do update`, nunca se pierde una suma); otro motivo u otra zona es otra línea. Cada aportación (quién, cuánto, cuándo, nota, foto) queda en `mermas_aportes` y se puede quitar (resta de la línea; si llega a 0, la línea queda anulada). La libreta se ve agrupada por zona, la del dispositivo primero. «Cerrar jornada» la pasa al histórico; si nadie la cierra, se cierra sola la primera vez que alguien usa Mermas otro día.
  - **Excel SAP y correo:** columnas de la app antigua (ID SAP, Código Producto, Producto, Área, Cantidad, Formato, Código Motivo, Motivo) + unidad base, centro SAP, fecha, hora y persona. «Enviar por correo» descarga el Excel y abre el correo al `correo_mermas` del restaurante (Ajustes). Al descargar, la jornada queda enviada y sus mermas exportadas.
  - **Histórico:** una tarjeta por jornada con totales por motivo.
  - Sin conexión: el apunte queda en el dispositivo con su id y se envía solo sin duplicarse.
- **Caducidades:** la pestaña sale en **todas las funciones** (Pedidos, Mermas, Inventarios y Traspasos) desde el 14/12.
  - Calendario y lista.
  - Acciones: usar primero, merma, devolver o revisar.
  - Al resolver una como merma, ofrece registrarla.
  - Con «Ver resueltos», cada una dice quién la resolvió, el día y la hora (v38). Si se reabre o se borra, ese dato se pierde.
  - **Avisos (v38):** a las 8:00, un resumen con lo caducado sin resolver y lo que caduca hoy, mañana o pasado (lo mismo que cuenta el número de la pestaña); si no hay nada, no se envía. Quien lleva varios locales recibe uno solo. Al resolver una, aviso a los demás, no a la cuenta que la resuelve. Los reciben el equipo con el permiso, el supervisor y los maestros; la cuenta de almacén, no.

**Almacén: Mermas, Inventario y Traspasos** (v13, publicado el 13/12)
- Al abrir la app, el almacén ve la misma pantalla de inicio que los restaurantes: su Bitácora y, debajo, Pedidos, Mermas, Inventarios y Traspasos; Pedidos lleva a preparar pedidos. Pedido por Brandon el 13/12: entrar directo escondía las funciones.
- **Mermas e Inventario:** fila de chips de restaurante arriba y, debajo, las áreas (secciones de pedidos). Sin zona ni «¿Quién eres?». Libreta e inventario del almacén aparte de los del restaurante.
- **Excel: uno por área.** Nombre `Mermas|Inventario_<Restaurante>_<Área>_<DD-MM-AAAA>.xlsx`; arriba restaurante, área, fecha, quién y centro SAP; columnas Código SAP · Nombre · Cantidad · Formato (abreviatura SAP si la hay) y, en mermas, código y descripción del motivo.
- **Traspasos, por pasos** (pedido por Brandon el 13/12): 1) De dónde sale · 2) A dónde va (cada restaurante con cuántos artículos comparte; se puede volver al paso 1) · 3) Artículos. El «De → A» va arriba en grande (logo y color) y **en el paso 3 la dirección queda fija**: no se puede cambiar ni invertir; solo «Cancelar este traspaso» y empezar otro. Al guardar vuelve al paso 1. Por defecto lo que tienen los dos y con «Ver todos» el resto con el aviso «X no lo tiene»; sin ID SAP o no traspasable no se puede elegir; escáner; resumen antes de guardar con nota; Excel `Traspaso_<De>_a_<A>_<fecha>.xlsx` (columnas **provisionales**: Código SAP · Nombre · Cantidad · Formato · Área origen); histórico con anular.

**Traspasos desde el restaurante** (v14, publicado el 13/12)
- Decidido el 13/12: **enlace automático** con los restaurantes enlazados al mismo almacén (sin códigos nuevos); el restaurante **solo envía lo suyo**; la mercancía **va directa** entre locales; el que recibe **confirma la recepción**; **cada restaurante descarga el Excel** de lo que envía.
- Pantalla: dos pasos (A dónde va · Artículos), el «De» es siempre su restaurante y la dirección queda fija.
- **En el restaurante solo salen los productos que tienen los dos** (sin «Ver todos»); **al buscar por nombre salen todos**, con el aviso «X no lo tiene» (decidido el 13/12). El almacén mantiene «Ver todos».
- Artículos (restaurante y almacén): **zonas** (Todas · Sala · Cocina; en el restaurante empieza en la zona del dispositivo), **Frecuentes** (lo más traspasado desde ese restaurante en 60 días, seleccionado al empezar si hay) y secciones. La lista se pinta aparte del resto y de 80 en 80 («Ver más»); el buscador espera 140 ms a que se deje de teclear (antes repintaba toda la pantalla en cada tecla: ~13 veces más lento con Beercode).
- El que recibe: aviso push, «N por recibir» en la pantalla de inicio, punto en la pestaña y bloque «Por recibir» con «Confirmar recepción» (corrige lo que no llegó y añade nota; queda «Recibido» o «Recibido con incidencias»).
- El que envía puede anularlo mientras no se haya recibido. El almacén ve también estos traspasos (sin Excel, que es del restaurante).

**Avisos en la pantalla de inicio (22/12)**
- El nombre grande de arriba es el botón para cambiar de restaurante.
- «N por cargar» cuenta lo terminado sin marcar «Cargado en SAP» (`porCargarSap` en `modulos.js`), también en el almacén. Sustituye a «sin exportar».
- Tarjeta para activar las notificaciones si el dispositivo no las tiene; «Ahora no» la esconde 7 días.

**Históricos (14/12, v18)** — mermas, albaranes (pedidos), inventarios y traspasos
- **Ver tabla:** lo guardado como una hoja (mismas columnas que el Excel SAP), con «Copiar» en cada columna (un valor por línea, para pegar en SAP) y «Copiar todo» (con títulos, para Excel). Decimales con coma. `verTabla()` en `modulos.js`.
- **Cargado en SAP (22/12, v22):** botón en cada operación terminada; la tarjeta queda en verde con quién y cuándo, y se puede quitar. Filtros Todos · Por cargar · Cargados. En traspasos lo marca quien envía (`pieSap`, `marcarSap` en `modulos.js`).
- **Borrar:** solo el maestro, con confirmación; queda en el historial de administración («Borrado del histórico»). No se borran jornadas ni inventarios abiertos.

**Inventarios**
- Ubicaciones y áreas, e inventario completo o parcial. **Varias personas pueden contar áreas distintas a la vez**, cada una en su parcial, que se cierra y exporta aparte. Al entrar se ve quién cuenta qué y qué áreas quedan libres. Un completo lo comparten todos. Un evento de inventario de la ubicación completa no se marca solo si se cuenta por parciales.
- **Un artículo puede estar en varias áreas** de la misma ubicación (Barra y Seco): se cuenta aparte en cada una y sale en una línea por área en el Excel. Cada área empieza con su formato (Caja o Unidad) (v19, 22/12).
- Las áreas salen en el orden de la columna ORDEN del Excel.
- Recuento en directo entre dispositivos y sin conexión.
- Formatos con equivalencia y búsqueda por nombre, ID SAP, código o escáner.
- Revisión: muestra lo que falta por contar y los cambios de más del 30 %.
- Inventario parcial: aviso con las áreas que entran y botón «Añadir áreas» (v21).
- Al cerrar se descarga el **Excel SAP**. **Lo que está sin stock o a 0 no sale** ni en el Excel ni en el histórico (Ver y Tabla): su SAP no admite cantidades a 0. En la base se sigue guardando.
- **Unidades SAP** en tablas y Excel de inventarios, mermas y traspasos: UN, CJ, KG, L (`UNIDADES_SAP` en `modulos.js`); la abreviatura del catálogo manda si la tiene.
- Histórico con reabrir y anular.

**Bitácora** (v23, 22/12)
- Turnos (horarios dados por Brandon el 30/12): **Apertura, de 06:00 a 14:00**, y **Cierre, de 14:00 a 22:00**. El cambio está en `HORA_CIERRE_BIT`; también pasa a cierre si se cierra antes la apertura. El día de trabajo cambia a las 05:00.
- **Cierre automático** (v41, pedido por Brandon el 30/12): a las **14:10** y a las **22:10**, hora de Palma, si nadie lo ha cerrado antes. Sale como «Cierre automático» y el siguiente turno lo lee igual.
  - Solo en los locales con alguna tarea o nota en ese turno: donde no se usa la Bitácora no se cierra ni se avisa.
  - Si quedan tareas sin hacer, avisa a gerente, supervisor y maestro: un solo aviso por persona aunque lleve varios locales. Las tareas se pueden seguir marcando después.
  - Si cambian los horarios: `HORA_CIERRE_BIT` y `HORA_AUTO_BIT` en `bitacora.js`, y las horas de `v41_cierre_automatico.sql`.
- **Briefing del turno** (v39; en la v40 dejó de llamarse «Antes de empezar» a petición de Brandon; elegido por Brandon el 30/12; `cargarPrevioBit` y `htmlPrevioBit`): una tarjeta arriba de Turno, solo en el día de hoy, como minibriefing. Reúne el relevo con «Leído», las caducidades, la lista 86, las averías y lo ya resuelto.
  - Las caducidades y la lista 86 **se leen en vivo**, no se copian en las notas: lo que se resuelve desaparece solo. Leído el relevo, sigue lo pendiente.
  - Caducidades: las caducadas sin resolver y las de 0 a 2 días, el mismo criterio que el número rojo de la pestaña. Solo las ve quien tiene ese permiso. Tocar la línea abre Caducidades o la lista 86.
  - «Ya resuelto»: en el cierre, desde las 05:00 de hoy; en la apertura, desde las 14:00 de ayer.
  - **Tiempo real:** se actualiza sola con cualquier cambio en caducidades, lista 86 o Bitácora, sin recargar. De respaldo, cada minuto y al volver a la app (`repasarBit`). A las 14:00 pasa sola al cierre. Si alguien está escribiendo, espera a que termine.
  - Cada lista enseña 6 como mucho («y 3 más»). El almacén ve las de todos sus restaurantes, con el nombre.
- **Turno:** averías abiertas hasta resolverlas (al tocar su línea salen «Marcar resuelta» y «Fecha del técnico», con la foto), eventos del día, tareas con check, notas y cierre de turno con mensaje.
- **Mes:** calendario de eventos (inventario, auditoría, mantenimiento, formación, otro), con repetición semanal o mensual. **Crear un evento no crea tareas**: las pone el gerente desde la ficha del evento (decidido por Brandon). Un evento de inventario se marca solo al cerrar ese inventario (3 días antes o después).
- **Gerente** (permiso «Bitácora: gerente», supervisor y maestro): tareas predeterminadas por turno y días, que salen solas; tareas sueltas; lo que quedó sin hacer; cumplimiento del mes.
- **Seguimiento** (v31, solo web, sin cambios en la base; estado en `BIT.seg`). Brandon eligió ponerlo dentro de Mes y Gerente, sin pestaña nueva:
  - **Mes → calendario** (v32): un número dice cuántas tareas hay puestas ese día (verde si están todas hechas) y un punto de color, cada evento; en ordenador, el día tocado sale a la derecha del calendario y no debajo (v34: Brandon veía saturado el calendario con los nombres dentro); las predeterminadas no se marcan porque salen casi todos los días. Al tocar un día, pasado o futuro, salen sus eventos, tareas programadas y predeterminadas (`htmlDiaMesBit`). Hasta hoy son las que salieron, con quién las hizo y lo que quedó sin hacer; después, las que saldrán. «Añadir una tarea» usa el día tocado.
  - **Mes → Tareas próximas** (todo el equipo): desde mañana, por días, con filtro por persona. Los 7 días siguientes enseñan además las predeterminadas que saldrán; más allá, solo lo puesto a mano o desde un evento.
  - **Gerente → Cumplimiento:** 7 días, este mes, mes pasado o 3 meses. General, por turno, por local («Todos mis locales»), por persona y lo que más se queda sin hacer. Lo de hoy sin marcar no cuenta hasta que acaba el día.
  - **Personal:** el % sale solo de las tareas con nombre en «Para quién» (hechas las marque quien las marque); aparte, cuántas ha marcado cada persona. Las predeterminadas son de todo el turno y no tienen nombre.
  - El equipo no ve el cumplimiento: la pestaña Gerente es de quien gestiona.
- **Varios locales (v24):** quien gestiona más de uno (maestro, supervisor) elige en «Para qué locales» si crea el evento, la tarea o la predeterminada en uno, varios o todos; empieza en el local abierto. Al cambiar o borrar pregunta si solo ahí o en todos.
- **Almacén (v24):** bitácora propia; la usa la cuenta del almacén y la gestionan el maestro y el supervisor que lleve ese almacén.
- Avisos push: tarea nueva (al equipo), avería y turno cerrado con tareas sin hacer (al gerente, supervisor y maestro).

**Catálogo maestro (Administración)**
- **Importación segura:**
  - Al subir el Excel sale una **vista previa**: nuevos, cambian (antes → después), de baja, rechazados con su motivo y sin cambios.
  - No se toca nada hasta pulsar «Aplicar».
  - Por defecto **solo rellena lo vacío**. La unidad «ud» y los formatos sin equivalencia cuentan como vacíos. «Sobrescribir» recalcula cambiando también lo que ya tiene valor.
  - Columna **Baja**: con «Sí» se da de baja el artículo.
  - El Excel descargado lleva una hoja **Info** con la fecha de descarga. Si alguien cambió un artículo después, avisa antes de pisarlo.
  - Busca primero por ID SAP (así se puede renombrar) y luego por nombre. Nunca pisa un ID SAP distinto.
- **Excel oficial (v19, publicado el 22/12):** «Descargar catálogo» saca Articulos + Surtido + Inventario + Info. **Inventario:** ID_SAP · Producto · RESTAURANTE · UBICACION · AREA_INVENTARIO · FORMATO · ORDEN, una fila por cada sitio donde se cuenta (el mismo producto puede ir en varias áreas); «Plantilla vacía» baja `web/plantilla-catalogo.xlsx` (se genera con `herramientas/plantilla_catalogo.py`). En Ajustes, cada restaurante descarga y sube solo su Surtido y su Inventario. Con algún error no se aplica nada. Por defecto solo toca los productos del Excel, en la zona de cada fila; la casilla «Quitar lo que no está en este Excel» lo sustituye entero (surtido y ubicaciones de inventario), solo en los restaurantes que salen en él. Los Excel antiguos de una hoja se siguen pudiendo importar.
- **Historial de cambios** del catálogo.
- Buscar, editar y dar de baja artículos.

**Usuarios (Administración)**
- Las contraseñas **no se pueden ver** (van cifradas). El botón es «Cambiar contraseña»: avisa de que la anterior deja de valer y al terminar enseña la nueva para apuntarla (14/12).
- Crear, editar permisos y cambiar la contraseña.
- **Bloquear y desbloquear** sin borrar. La sesión abierta deja de valer al momento (v28), igual que al cambiarle la contraseña.
- Último acceso de cada usuario, o «Nunca ha entrado».
- **Historial** de administración.
- **Crear otro igual** (22/12): copia tipo, restaurantes, almacén y permisos; solo pide usuario y contraseña.
- Un supervisor puede llevar también un almacén (22/12): se elige al crearlo o editarlo.
- Al borrar, la app recomienda bloquear en su lugar.
- Cualquier usuario puede **cambiar su propia contraseña** desde el menú de cuenta.

**Notificaciones push** (solo web/PWA)
- Avisan de: pedido nuevo (al almacén), pedido servido (a quien lo pidió), entradas en el 86 y recepciones con incidencias (al responsable). También: traspaso en camino (al restaurante que lo recibe) y Bitácora: tarea nueva, avería y turno cerrado con tareas sin hacer. Y Caducidades: resumen de cada mañana y caducidad resuelta.
- Funcionamiento: triggers (y pg_cron en el resumen de caducidades y el cierre automático de turnos) → `avisar_push()` con pg_net → Edge Function `enviar-push`.
- Las claves VAPID y el secreto están en Vault. La clave pública está en `config.js`.

## 7. Datos reales (catálogo del 22/12, uso del 30/12/2026)

- **Formato oficial del catálogo:** un Excel con tres hojas. RESTAURANTE vacío = todos; ZONA vacía = Sala y Cocina; área vacía = no sale en esa función. El maestro importa todo; cada restaurante, solo su Surtido y su Inventario.
  - **Articulos:** ID_SAP · Producto · Unidad · Formatos «Caja=12 (CJ)» · Categoria · Codigo_barras · No_traspasable · Baja.
  - **Surtido:** ID_SAP · Producto · RESTAURANTE · ZONA · AREA_PEDIDOS (como el almacén) · AREA_MERMAS (como se vende) · STOCK_OBJETIVO.
  - **Inventario:** ID_SAP · Producto · RESTAURANTE · UBICACION · AREA_INVENTARIO · FORMATO · ORDEN.
- **Catálogo:** 693 artículos (463 con ID SAP) y 1.298 productos en los surtidos (Beercode 512, Natoo 408, Reserva Ibérica 378). Cargado el 22/12 con «Catalogo maestro Wareorders v5.xlsx». El estado al día se saca siempre con Administración → «Descargar catálogo en Excel».
- **Copias en la base:** `respaldo.*_20261214` (catálogo de antes del 14/12), `respaldo.*_20261214b` (surtido del borrador 3) y `respaldo.*_20261214c` (mermas de prueba). De los cambios del 22/12 queda el antes → después en `articulos_historial`.
- **Ubicaciones de inventario:**

  | Restaurante | Ubicación | Productos | Áreas |
  |---|---|---|---|
  | Beercode | Restaurant | 242 | Congelador, Frigorifico, Seco, Barra, Neveras |
  | Beercode | Almacen | 210 | Congelador, Frigorifico, Seco, Bebidas |
  | Reserva Ibérica | Restaurant | 162 | Almacen Seco, Congelador, Frigorifico, Barra, Neveras |
  | Reserva Ibérica | Almacen | 108 | Congelador, Frigorifico, Seco |

  **«Almacen» se cuenta desde la función Almacén** (cuenta de almacén o maestro), con sus áreas del Excel, y no sale en el restaurante (v20). Natoo no tiene ubicaciones en el Excel: en Almacén usa la automática con las áreas de pedidos.
- **Uso real (30/12):**
  - Inventarios: 4 cerrados y 2 abiertos (uno en Beercode y otro en Reserva Ibérica).
  - Mermas: Reserva Ibérica, 15 jornadas cerradas, todas marcadas como «Cargado en SAP». Beercode y Natoo, todavía no.
  - Pedidos: 4. Traspasos: ninguno. Caducidades: 28.
  - Bitácora: Reserva Ibérica, 5 tareas predeterminadas activas y 47 tareas (41 hechas). Beercode, 1 tarea. Natoo, nada.
  - Notificaciones activadas en 7 dispositivos.
  - Personas: Reserva Ibérica tiene 5 (el supervisor debe revisarlas). Beercode y Natoo, ninguna.
- **Usuarios:** dos maestros (Brandon y otra cuenta) · dos supervisores iguales (de Beercode y Reserva Ibérica, y además llevan AlmacenAero) · una cuenta de equipo (Reserva Ibérica, con todos los permisos menos personalizar y gerente de Bitácora) · `AlmacenAero` (almacén, enlazado con los tres restaurantes).
- **Mermas:** Beercode por zonas, Reserva Ibérica todo junto, Natoo sin decidir. Ningún restaurante tiene **correo de mermas**. Los 12 motivos tienen descripción.
- **Apps:** 1.2.0 (26/12), con el logo nuevo y la firma fija de Android; cargan app.wareorders.com. En Android hay que desinstalar la 1.1.0 o anterior una última vez; las siguientes se instalan encima.

## 8. Cómo se trabaja y se prueba

- **Base de datos:**
  - Cada cambio va en un archivo `supabase/vN_*.sql` idempotente, que se pueda ejecutar dos veces.
  - Se prueba con `bash tests/sql/ejecutar.sh`, que monta un Postgres 16 local con un Supabase simulado, aplica 01 y v5 a v41 dos veces y ejecuta cada `tests/sql/prueba_*.sql`. `prueba_dos_restaurantes.sql` pone una fila en cada tabla y comprueba que nadie del otro restaurante la ve ni la toca; las tablas nuevas con `restaurante_id` entran solas.
  - Después se aplica en la base real con el conector de Supabase (`apply_migration`), con el OK de Brandon.
  - Al terminar se revisan los avisos de seguridad (`get_advisors`).
- **Web.** Las pruebas cargan `web/index.html` en Chromium con Playwright y sustituyen `vendor/supabase.js` por `tests/web/mock_supabase.js` (un Supabase en memoria). Son estas:

  | Prueba | Qué comprueba |
  |---|---|
  | `tests/web/prueba_modulos.py` | Inicio, Inventarios, Mermas, catálogo, permisos y «¿Quién eres?» |
  | `tests/web/prueba_pedidos.py` | Todas las pestañas, Inicio de Pedidos y barra en móvil y escritorio |
  | `tests/web/prueba_almacen_mis.py` | Almacén en tablet (lista y detalle, marcar, cambiar de pedido, girar) y Mis pedidos (línea de estados y «Confirmar recepción») |
  | `tests/web/prueba_mermas.py` | Mermas: anotar como en pedidos con motivo 01–12, suma en la misma zona, libreta por zonas, quitar aportaciones, cerrar jornada, Excel SAP, histórico y ajustes |
  | `tests/web/prueba_caducidades.py` | Caducidades: quién resolvió cada una, con el día y la hora |
  | `tests/web/prueba_altas.py` | Alta con colores del logo, aviso de alta pendiente al entrar, aprobar en Administración y usuarios del supervisor en Ajustes |
  | `tests/web/prueba_enlaces.py` | Código y solicitudes del restaurante, supervisor sin restaurantes, supervisor con restaurantes y alta de almacén/supervisor |
  | `tests/web/prueba_almacen_modulos.py` | Almacén: Mermas e Inventario con chips de restaurante y áreas, Excel uno por área, Traspasos De → A (en común, ver todos, avisos, sin ID SAP, Excel e histórico) |
  | `tests/web/prueba_traspasos_restaurante.py` | Traspasos desde el restaurante: dos pasos, destinos del mismo almacén, Excel del que envía, «por recibir», recepción con incidencia y sin permiso no sale |
  | `tests/web/prueba_catalogo.py` | Excel oficial: leer, vista previa, errores, aplicar, quitar con confirmación, descargar en el mismo formato y solo Surtido e Inventario en Ajustes |
  | `tests/web/prueba_inventario_areas.py` | Mismo artículo en dos áreas: se cuenta aparte en cada una, con su formato, también sin conexión |
  | `tests/web/prueba_inventario_a_la_vez.py` | Dos dispositivos cuentan áreas distintas a la vez; un completo se comparte |
  | `tests/web/prueba_cambio_restaurante.py` | Cambiar de restaurante con Inventarios abierto no deja datos del anterior; «Almacen» solo sale en el almacén |
  | `tests/web/prueba_historico_sap.py` | Histórico y Excel sin lo que está a 0, unidades SAP y «Añadir áreas» |
  | `tests/web/prueba_cargado_sap.py` | «Cargado en SAP» en los cuatro históricos y sus filtros |
  | `tests/web/prueba_bitacora.py` | Bitácora completa: predeterminadas, turno, averías, relevo, eventos y permisos |
  | `tests/web/prueba_seguimiento.py` | Bitácora: tareas próximas (Mes), cumplimiento general y personal (Gerente), varios locales y lo que ve el equipo |
  | `tests/web/prueba_briefing.py` | Bitácora, tarjeta «Briefing del turno»: caducidades, lista 86, averías, lo resuelto, permisos y almacén |
  | `tests/web/prueba_personas.py` | Personas del local, cambiar de restaurante desde el nombre, supervisor con almacén y «Crear otro igual» |
  | `tests/web/prueba_inicio.py` | Pantalla de inicio: turno de ahora, marcar tareas, relevo, próximo evento, sin permiso, sin conexión y tamaños |
  | `tests/web/prueba_uso.py` | Productos «solo mermas» y «solo pedidos»: dónde sale cada uno |
  | `tests/web/prueba_seguridad.py` | Importación con un Excel real (necesita `openpyxl`), historial, bloqueo y cambiar mi contraseña |
  | `tests/web/prueba_seguridad_datos.py` | Ningún dato escrito por un usuario se ejecuta en la pantalla de otro; vuelta a la entrada si se cierra la sesión |
  | `tests/web/prueba_dos_pasos.py` | Verificación en dos pasos y registro de los avisos |
  | `tests/web/prueba_acciones.py` | Botones sin código en el HTML, qué se puede llamar desde ellos y contraseñas filtradas |
  | `tests/web/prueba_politica.py` | Política de seguridad de la web por http, incrustación, fotos privadas y Excel |

- **Al escribir pantallas:** todo dato va con `esc()`, también números y colores. Los botones se escriben `data-click="funcion('dato',3,this.value)"`, solo con llamadas y datos sencillos; para algo más, se crea una función en `acciones.js`. Dentro de esos atributos, el texto va con `jsTxt()` (ya pone las comillas), nunca con `'${esc(x)}'`. Las fotos de mermas y averías se pintan con `data-foto` en vez de `src` (son privadas).
- **Servicios externos:** `index.html` lleva una política (CSP) que solo deja cargar código propio y hablar con Supabase y con `api.pwnedpasswords.com` (contraseñas filtradas: gratis, sin clave; solo recibe 5 caracteres de la huella). Si se añade un servicio, hay que ponerlo ahí o no funcionará.
- **Para un chat nuevo:**
  - El repositorio es público: se clona sin permisos. Para subir cambios hay que añadirlo a la sesión con permiso de escritura.
  - Antes de importar datos, ensayarlos en un Postgres local con una copia de los datos reales (así se vieron los 33 nombres cortados del 22/12).
  - Para subir un Excel a la app real se necesita Claude en Chrome con la sesión de maestro abierta por Brandon (él escribe la contraseña). Subirlo en Administración, comparar la vista previa con el ensayo y solo entonces aplicar.
  - Al cambiar una función de la base, pensar en los **dispositivos que siguen con la web anterior abierta**: la llamarán sin los parámetros nuevos (así se guardaron 72 líneas en otra área el 22/12).
  - Al añadir una pestaña que cargue datos por restaurante, incluirla en la lista de `abrirRestaurante` (`nucleo.js`) y vaciar su estado al cambiar.
  - Desde la terminal de Claude no se llega a `app.wareorders.com` (403). Para comprobar una publicación se usa el navegador integrado: bajar todos los archivos con `fetch`, ver que ninguno está vacío, que el total de bytes es igual al del repositorio y que `sw.js` trae la caché nueva.
  - Para cambiar una función ya aplicada en la base: partir de `pg_get_functiondef`, comprobar que el trozo a cambiar sale una sola vez, sustituirlo y comparar después `md5(prosrc)` con el archivo del repositorio.
  - En Playwright, llamar a funciones de la app que abren un diálogo con `void funcion()`; si no, la prueba se queda esperando.
  - El repositorio es público: no poner en la guía nombres del equipo ni el usuario del supervisor.
- **Diseño:**
  - Antes de tocar pantallas importantes, se hacen muestras en el lienzo de diseño para que Brandon elija.
  - Las capturas en 390 px (móvil), 820 px (tablet) y 1280 px (escritorio) se sacan con Playwright.
- **Publicar:**
  1. Subir la caché en `web/sw.js`.
  2. Hacer commit y push a `main`. El workflow publica en unos 20 s.
  3. Comprobar en `app.wareorders.com` que se sirve la versión nueva (`sw.js`).
  4. Comprobar también que **ningún archivo JS llega vacío** (el 13/12 GitHub Pages sirvió `almacen.js` vacío tras un despliegue lento y la app se quedó en «Cargando…»). Si pasa, se relanza el workflow «Publicar web» y se sube la caché.

---

## 9. Pendientes (por orden de prioridad)

Solo lo que falta. Al hacer o descartar algo, **se borra de aquí** y se anota en la sección 10 (regla 9). Para enseñarlo a Brandon, usar el formato visual del **Anexo A** (regla 10).

### Siguiente

**1. Seguridad** · Brandon y Claude
- **Brandon, pendiente:** código del móvil en las cuentas de responsables (primero los maestros), política de contraseñas en Supabase y renovar las contraseñas de las cuentas. Hecho el 22/12: segundo factor en GitHub, Supabase y DonDominio, y `main` protegida. El registro directo de Supabase ya está desactivado: **no volver a activarlo**.
- **Copia diaria cifrada:** funciona desde el 23/12 en `Wareorders-copias` (secretos `COPIA_BASE` y `COPIA_CLAVE`). Falta que Brandon descargue una y compruebe que se abre con la clave, y ensayar una restauración completa. Si se cambia la clave de la base, hay que cambiarla también en GitHub; Supabase puede tardar unos minutos en aceptarla y el proceso lo reintenta.
- **Instalar la app 1.2.0 y ver que entra** (Windows, Mac o Android): https://github.com/brandoncasanovad/Pedidos-App/releases/tag/v1.2.0. La política de la web (v30) no se ha podido probar en una app instalada.
  - **Android:** desinstalar antes la versión que haya, porque iba con clave temporal. Es la última vez. **Windows y Mac:** sustituye a la anterior.
  - Quien tenga la web en la pantalla de inicio del iPhone tiene que quitarla y volver a añadirla para ver el icono nuevo.
- **Claude:** de las 6 propuestas de Dependabot, 5 van en la 1.2.0 (Tauri 2.13.1, `tauri-build`, `@tauri-apps/cli`, `setup-node` y `tauri-action`). Queda `deploy-pages` 5, que afecta a la publicación de la web: probarla con la próxima publicación (que Brandon no la acepte por su cuenta).
- **Firma fija de Android:** en uso desde la 1.2.0 (secretos `ANDROID_KEYSTORE_*`, alias `wareorders`, certificado `CN=Wareorders`, SHA-256 `06c17f30…7e77e07`). Brandon ya tiene copia de `wareorders-firma.p12` y de su contraseña fuera del Mac (28/12). No se debe volver a crear: con otra clave habría que desinstalar la app para actualizarla.
- **Por decidir (Brandon):** cierre por inactividad en los dispositivos compartidos.
- **Aplazado (Brandon, 28/12):** mover la web a Cloudflare Pages (plan gratuito). Brandon crea la cuenta, se añade allí `app.wareorders.com` y después se cambia el CNAME `app` en DonDominio; no hay que mover el resto del dominio. No empezar hasta que lo pida.
- **Prueba en dispositivos reales de la v35** (iPhone, tablet y app instalada): entrar, hacer un pedido, preparar un albarán, anotar una merma y guardar los ajustes.

- **Por decidir (Brandon):** borrar las copias antiguas del catálogo (`respaldo.*_20261214*`, 11 tablas) y el proyecto de Supabase sin uso `pedidos-pdv`. Es permanente: no hacerlo sin su OK.
- **El estado de cada punto de la revisión de seguridad** está en un documento privado de Brandon, no aquí (el repositorio es público).

**2. Completar el catálogo maestro** · necesita a Brandon
- **Cuántas unidades trae cada caja.** Unos 230 productos se cuentan en caja sin equivalencia: se pueden contar, pero el Excel no calcula la cantidad en unidad base.
- **Hoja Revisar** del v4 (57 dudas): uniones dudosas, productos con dos ID SAP y nombres de Natoo que quizá ya existen.
- ID SAP de los artículos de Natoo, limpieza y menaje (no tienen).
- Se descarga el catálogo de la app, se completa y se vuelve a importar.

**3. Traspasos: plantilla de SAP** · necesita a Brandon
- Un ejemplo (o captura) de la plantilla de SAP para un traspaso entre centros. Con ella se ajustan las columnas del Excel y de «Ver tabla» de traspasos (hoy provisionales).

### Puesta en marcha

**4. Usuarios y puesta en marcha de la Bitácora** · necesita a Brandon y al supervisor
- **Cuentas de equipo de Beercode y Natoo:** Administración → Usuarios → Crear, marcando Mermas, Inventarios, Traspasos y Bitácora si los usan. Natoo no tiene supervisor.
- **Tareas de cada turno:** Reserva Ibérica ya tiene 5 predeterminadas. Faltan Beercode, Natoo y el almacén (inicio → «Poner las tareas de cada turno»). Conviene rellenar «Para quién» para que salga el cumplimiento personal.
- **Nombres del equipo:** revisar los 5 de Reserva Ibérica y poner los de Beercode y Natoo (Bitácora → Gerente → Personas).
- **Notificaciones:** activarlas en cada dispositivo desde la tarjeta del inicio.

**5. Centro SAP, y Mermas: correo y Natoo** · necesita a Brandon
- **Centro SAP:** ningún restaurante lo tiene puesto y sale vacío en los Excel (Ajustes, con Mermas o Inventarios abierto).
- En Ajustes, con Mermas abierta: «Correo al que se envían las mermas». Decidir si **Natoo** anota por zonas o todo junto (la app lo pregunta al abrir Mermas).
- **Motivo 09 (Corrección Merma):** se exporta en positivo. La primera vez que se use, comprobar que SAP lo suma.

**6. Prueba real completa** · necesita a Brandon y dispositivos reales (app 1.2.0 o web instalada)
- **Circuito:** entrar y «¿Quién eres?» → pedido (sin cafés ni platos: son «solo mermas») → prepararlo en el almacén (tablet, colores, albarán) → el rojo entra en el 86 → recepción con incidencia → push con la app cerrada → escáner (cámara y lector) → pedido sin conexión → **mermas en Beercode por zonas y en Reserva Ibérica todo junto** (sin limpieza ni menaje), cerrar jornada, Excel, correo y **Ver tabla / Copiar columna en SAP** → almacén: merma de un restaurante (Excel por área) y un traspaso De → A → traspaso entre restaurantes con recepción con incidencia → buscador de traspasos con Beercode (fluido) → **borrar algo de prueba del histórico** → **Bitácora: un turno completo de apertura y cierre con su relevo** → **inventario con dos dispositivos en áreas distintas** → enlace por código → alta de restaurante y aprobarla → **publicar un cambio y ver que la app 1.2.0 lo recibe sola**.
- Al terminar se anotan los fallos como pendientes nuevos.

### Mejoras

**7. Inventarios: Natoo y almacén central** · necesita a Brandon
- Falta el Excel de inventario de Natoo, si también cuenta (Producto, área y en qué se cuenta). Hoy en Almacén, Natoo sale con las áreas de pedidos.

**8. Correo real** (verificar el correo del alta y recuperar contraseñas) · necesita a Brandon
- Resend (o similar) + registros DNS en DonDominio. El correo de Supabase de serie solo envía a las direcciones del equipo del proyecto.

**9. Retocar los iconos de las apps** · opcional, con la próxima compilación
- En los Android con iconos redondos, la punta de la W queda pegada al borde: reducir un poco el dibujo de `marca/app-icon-frente.png` y `marca/app-icon-mono.png`.
- El archivo instalador `-setup.exe` de Windows lleva el icono genérico; la app instalada, el nuevo. Se cambia con `bundle.windows.nsis.installerIcon`.

**10. Ajustes pequeños** · lo hace Claude (cuando Brandon lo pida)
- Que los restaurantes aprobados por la solicitud de alta (v10) nazcan con el permiso «Traspasos».
- Poder cambiar en Ajustes si un producto sale en pedidos, en mermas o en los dos (hoy solo se ve la etiqueta).

**11. Ideas valoradas** · sin decidir
- Stock mínimo y pedido sugerido (ya se guarda `stock_objetivo` de Natoo) · precio de coste en el catálogo (valorar en euros, también para Power BI) · hora de corte y días de reparto · aprobación de pedidos inusuales · lotes y caducidad al recibir.

### Al final

**12. Redirigir `wareorders.com` y `wareorders.es`** a `https://app.wareorders.com` · opcional
- Con la redirección web de DonDominio.

**13. Resolver la hoja «Revisar» del Excel maestro v5** · necesita a Brandon
- Brandon pidió dejarlo para el final (23/12).
- Las tres primeras dudas están en la sección 0, listas para contestar.
- El **514488** lo comparten SALCHICHON IB LONCH 100GR (lo tiene puesto) y QUESO CUÑA CORTADA SEMICURADO 500 GR (sin ID SAP). ¿De cuál es?
- ¿Manzanilla (381880) = MANZANILLA? ¿CROISSANT SEMILLADO (249834) = Croissant semillado (240246)?
- 35 productos nuevos que solo están en Inventario: ¿se siguen usando?, ¿hay que poder pedirlos?
- Hoja «Sin inventario»: lo que se pide y no se cuenta en ningún sitio (112 de Beercode y 83 de Reserva Ibérica; 68 con ID SAP).
- El artículo 255055 (Medio flautín rústico) tiene el código de prueba «ABC123».

### Descartado por ahora

- Dar de baja los 7 artículos sin uso (22/12: Brandon prefiere dejarlos).
- Idioma inglés · informes avanzados de mermas e inventarios (se hacen en Power BI).
- **Visión a futuro**, si se ofrece a más clientes: nivel «Empresa» por encima de los restaurantes, RGPD y publicación en las tiendas de apps.

---

## 10. Cambios

### 30/12/2026

| Commit | Cambio |
|---|---|
| (este) | **v41:** cierre automático de turnos a las 14:10 y a las 22:10. Segunda tarea de pg_cron. Caché `pedidos-v76`. |
| `d7aeb93` | **v40** (solo web): la tarjeta «Antes de empezar» de la Bitácora pasa a llamarse «Briefing del turno», el cambio de turno es a las 14:00 y el briefing se actualiza solo. Caché `pedidos-v75`. |
| `23e6b7b` | **v38:** avisos de caducidades cada mañana y al resolver, y fecha y hora de resolución a la vista. Primera tarea de pg_cron. Caché `pedidos-v74`. |
| `24151e1` | **v39** (solo web, con el OK de Brandon; sale antes que la v38): tarjeta «Antes de empezar» en la Bitácora con relevo, caducidades, lista 86, averías y lo ya resuelto. Caché `pedidos-v73`. |
| `4822ec1` | Guía: pendientes repasados con los datos reales. Entran en el árbol la prueba en dispositivos (1f), lo antiguo de Supabase (1j) y el motivo 09 en SAP (5e). |

### 29/12/2026

| Commit | Cambio |
|---|---|
| (este) | **v37** (solo web): al anotar mermas, los 12 motivos en cuadrícula con su nombre; el elegido se recoge en una línea con «Cambiar». Caché `pedidos-v71`. |
| `237d9ab` | **v36:** motivos de merma, los 12 de SAP con su descripción (se añade el 12, Traspaso ECI). Caché `pedidos-v70`. |

### 28/12/2026

| Commit | Cambio |
|---|---|
| (este) | **v35:** seguridad. Botones sin código en el HTML y política sin `unsafe-inline` en los scripts, ajustes sin PIN, aviso de contraseñas filtradas, funciones que la web no usa cerradas y prueba de separación entre dos restaurantes. Caché `pedidos-v69`. |
| (este) | Guía: copia de la clave de firma de Android guardada fuera del Mac. |

### 26/12/2026

| Commit | Cambio |
|---|---|
| (este) | **v34:** calendario de la Bitácora más limpio en ordenador: el número de tareas puestas en cada día, un punto por evento y el día tocado al lado. Solo web. Caché `pedidos-v68`. |
| (este) | Guía preparada para la siguiente sesión: pendientes, sección 0 y datos de uso al día. |
| (este) | **Apps 1.2.0** con el logo nuevo, compiladas con OK de Brandon. Firma fija de Android estrenada y obligatoria. Cinco actualizaciones de Dependabot incluidas. |
| (este) | Firma fija de Android lista y comprobada sin compilar. Guía y README al día. |
| (este) | **v33:** logo definitivo en la entrada y en «¿Quién eres?», e iconos nuevos de la web y de las apps (sin compilar). Solo web. Caché `pedidos-v67`. |
| (este) | **v32:** las tareas salen en el calendario de Mes y, al tocar cualquier día, sus eventos, tareas programadas y predeterminadas. Solo web. Caché `pedidos-v66`. |
| (este) | **v31:** Bitácora: tareas próximas en Mes y cumplimiento general y personal en Gerente. «Para quién» sugiere los nombres del local. Solo web. Caché `pedidos-v65`. Publicado con el OK de Brandon (PR 7). |

### 23/12/2026

| Commit | Cambio |
|---|---|
| (este) | Creado el proyecto de Claude «WAREORDERS». Los pendientes se renumeran. |
| `e64ce4a` | Manual del equipo e instrucciones para el proyecto de Claude. |
| `1b645f2` | Copia diaria cifrada en marcha: repositorio privado `Wareorders-copias`, claves puestas por Brandon y primera copia correcta. El proceso reintenta la entrada si Supabase aún no reconoce una clave nueva. Las dudas del Excel maestro v5 pasan al final de los pendientes. |

### 22/12/2026

| Commit | Cambio |
|---|---|
| (este) | Guía: árbol de pendientes al principio, que se enseña al abrirla; pendiente nuevo «proyecto de Wareorders»; proceso de copias guardado en `herramientas/copias/`. |
| `946fa79` | «Publicar web» espera a que GitHub vea el paquete (la v30 falló dos veces por ese retraso). |
| (este) | **v30:** seguridad, fase 3. Límites en el alta, fotos privadas, política de seguridad de la web, SheetJS 0.20.3, «Cerrar mi sesión en los demás dispositivos», versiones fijas en los workflows y avisos de Dependabot. Caché `pedidos-v64`. |
| (este) | **v29:** seguridad, fase 2. Verificación en dos pasos para maestros y supervisores, contraseñas de 10 o más, y arreglado el registro de avisos en dispositivos que cambian de cuenta. Caché `pedidos-v63`. |
| (este) | **v28:** seguridad, fase 1. Sesiones que se cierran al momento, nombre y tipo de cuenta protegidos, contenido de los pedidos comprobado en la base y textos siempre escapados en la web. Se quita «Crear un restaurante propio» (solo con alta aprobada). Leer el catálogo es más rápido. Caché `pedidos-v62`. |
| `ce8ec32` · `b639521` · `79bdacf` | **v19:** importar y descargar el Excel oficial del catálogo (Articulos, Surtido, Inventario) desde Administración y Ajustes; inventarios con el mismo artículo en varias áreas. Se quita el botón «Importar Excel (reemplazar)» de Ajustes: ahora es una casilla en la vista previa. Caché `pedidos-v52`. Aplicada en la base, publicada y comprobado que ningún archivo llega vacío. |
| (datos) | Creado por Brandon el segundo supervisor, con los mismos accesos que el primero (Beercode, Reserva Ibérica y AlmacenAero); comprobado en la base. |
| (datos) | Entre las 06:24 y las 06:25 UTC se importó el Excel del almacén de Reserva Ibérica en el catálogo maestro con «Sobrescribir»: 5 artículos nuevos, 33 nombres cambiados y 101 unidades pasadas a cj / un,cj. |
| (datos) | Cargado el «Catalogo maestro Wareorders v5» desde la app: 695 artículos (35 nuevos, 111 corregidos: recupera los nombres y unidades que estropeó la importación de las 06:24 UTC) y 880 filas de inventario. Ubicaciones Restaurant y Almacen en Beercode (242 y 210 productos) y Reserva Ibérica (162 y 108). El surtido no cambia (1.298). |
| `9465ca5` | **v20:** «Almacen» se cuenta desde Almacén con las áreas del Excel y deja de salir en el restaurante. Arreglado: al cambiar de restaurante con Inventarios, Mermas, Traspasos o Ajustes abierto se quedaban los datos del anterior. Caché `pedidos-v53`. |
| `aba9b93` | **v27:** contar áreas distintas a la vez. Antes solo cabía un inventario abierto por ubicación: quien entraba después veía el parcial del otro y no podía contar su área. Caché `pedidos-v61`. |
| `5f0ed11` | Arreglado: el logo del restaurante no salía en la pantalla de inicio nueva; los logos se guardan también para usar sin conexión. «Panel de administración» en «Elige restaurante» se veía negro y sin texto. Caché `pedidos-v60`. |
| `e8359bc` | **v26:** pantalla de inicio nueva con el turno de la Bitácora como lo principal. Solo web, sin cambios en la base. Caché `pedidos-v59`. |
| `4aad1fb` | **v25:** personas por local, supervisor con almacén, «Crear otro igual» y nombre grande para cambiar de restaurante. Caché `pedidos-v58`. |
| `2bd0412` | **v24:** bitácora del almacén, crear en varios locales, «operaciones por cargar» y recordatorio de notificaciones. Caché `pedidos-v57`. |
| `e119526` | **v23:** función Bitácora. Caché `pedidos-v56`. |
| `97b7188` | **v22:** «Cargado en SAP» en los históricos de inventarios, mermas, traspasos y albaranes. Caché `pedidos-v55`. |
| `54079be` | **v21:** histórico y Excel de inventario sin lo que está a 0; unidades SAP (UN, CJ, KG, L, confirmadas por Brandon); aviso de parcial y «Añadir áreas». Caché `pedidos-v54`. |
| (datos) | Excel maestro v5 (corregido con Cola Cao y Menta-poleo) comparado fila a fila con la base: idénticos (693 artículos, 1.298 de surtido, 880 de inventario). No hizo falta importar. |
| (datos) | Unidos COLACAO → Cola Cao (381888) y POLEO MENTA → Menta-poleo (381879): el surtido de Natoo pasa al que tiene ID SAP y el otro queda de baja. |
| (datos) | Inventario de Barra de Reserva Ibérica: 72 líneas devueltas a Barra (`datos/2026-12-22_barra_reserva.sql`). |

### 15/12/2026

| Commit | Cambio |
|---|---|
| (datos) | 16 caducidades de la lista de Recordatorios apuntadas en Reserva Ibérica (nota «Importado de Recordatorios»). |

### 14/12/2026

| Commit | Cambio |
|---|---|
| (este) | **v18** e históricos: «Ver tabla» (como una hoja, con «Copiar» por columna y «Copiar todo» para pegar en SAP/Excel) en mermas, albaranes, inventarios y traspasos; «Borrar» solo para el maestro con confirmación. Borradas las 2 jornadas de mermas de prueba de Reserva Ibérica (copia en `respaldo.*_20261214c`). Caché `pedidos-v51`. |
| (este) | Usuarios: el botón «Contraseña» pasa a «Cambiar contraseña», avisa de que la actual no se puede ver y que la anterior deja de valer, y al terminar enseña la nueva (antes sugería una aleatoria y parecía la contraseña del usuario). Caché `pedidos-v50`. |
| (este) | Apps **1.1.0** «Wareorders» que cargan app.wareorders.com (se actualizan solas). Compiladas con OK de Brandon (tag `v1.1.0`). Pendiente 11 hecho. |
| (este) | **v17**: mermas por zonas o todo junto por restaurante (pregunta la primera vez; ajuste en Ajustes › Mermas). Caché `pedidos-v49`. Inventarios: se dejan para otro día (ver pendiente nuevo). |
| (este) | Caducidades en todas las funciones. Mermas: botones de zona (Todas · Sala · Cocina) para anotar en otra zona que la del dispositivo (el maestro solo veía Cocina). Caché `pedidos-v48`. |
| (este) | **v16** (uso «solo pedidos»: limpieza y menaje fuera de Mermas). Formato oficial del Excel (AREA_PEDIDOS/AREA_MERMAS). Cargado el v4 de Brandon. Caché `pedidos-v47`. |
| — | GitHub Pages sirvió vacíos 6 JS (ajustes, altas, enlaces, faltantes, inventarios, mermas): relanzado «Publicar web» y comprobados. Usuario maestro `JNUNES`. |
| (este) | **v15** (`productos.uso`, `stock_objetivo`) y web: productos «solo mermas» fuera de Nuevo pedido, 86 y traspasos. **Catálogo maestro cargado** (borrador 3): copia en `respaldo`, borrado del viejo, 655 artículos y 1.299 productos. Caché `pedidos-v46`. Pendiente 1 reescrito. |

### 13/12/2026

| Commit | Cambio |
|---|---|
| `4a28751` | Almacén en tablet (lista + detalle) y Mis pedidos con línea de estados vertical. **v8**: limpieza de seguridad de Supabase. |
| `bf13cb9` | Atún repetido de Beercode: queda el de «Seco»; el de «Frigorifico» dado de baja. |
| `c37950a` · `5982da4` | **v9**: enlaces por código entre restaurantes, almacenes (ficha propia) y supervisores. |
| `1f9b1dc` | **v10**: alta de restaurante abierta con aprobación del maestro y colores sacados del logo; el supervisor gestiona los usuarios de sus restaurantes. |
| `e5876fe` · `c7f6e02` · `bbb3e89` | **v11**: Mermas rediseñado a partir de la app antigua: motivos 01–11, libreta compartida por jornada (en la misma zona lo mismo se suma; aportaciones guardadas y quitables), Excel SAP, correo e histórico. |
| `ae7c0e6` | Mermas · Anotar como Nuevo pedido: −/+ por fila, motivos en la fila y anotar todo de una vez. |
| `6312099` | **v12**: persona de «¿Quién eres?» en los recuentos de inventario. |
| `d733a24` | Guía: pendientes por prioridad, reglas 9 y 10 y Anexo A (formato visual). |
| `81940e8` | Guía: decisiones del almacén y pendiente Traspasos. |
| `d0a7fb9` · `a385bb8` · `de9cba8` | **v13** y web: el almacén registra mermas y hace inventarios por restaurante (chips) y área, Excel uno por área; nueva función **Traspasos** De → A con Excel SAP e histórico; abreviatura SAP en los formatos y «No traspasable» en el catálogo. Caché `pedidos-v40`. Traspasos por pasos con la dirección fija. **v13 aplicada y web publicada** (13/12, 20:55). |
| `5db27c0` · `211d67a` | El almacén ve «¿Qué vas a hacer?» al abrir, con sus cuatro funciones y textos propios. Caché `pedidos-v41`. Publicado. Después, GitHub Pages sirvió `almacen.js` vacío (app en «Cargando…»): republicado con `pedidos-v42` y comprobados todos los archivos. |
| `18eba5d` | **v14** y web: traspasos desde los restaurantes (mismo almacén, solo enviar, recepción con incidencias, Excel del que envía, permiso «Traspasos»). v14 aplicada y web publicada (`pedidos-v43`); comprobado que ningún archivo llega vacío. |
| `8eb6d2b` | Traspasos: zonas, Frecuentes y buscador rápido (solo repinta la lista, con pausa al teclear y de 80 en 80). Buscador de Mermas con la misma pausa. Caché `pedidos-v44`. Publicado y comprobado (ningún archivo vacío). |
| `6ae6a26` | Traspasos en el restaurante: solo productos en común y búsqueda en todos. `sw.js` pregunta siempre al servidor (`no-cache`) para no quedarse hasta 10 min con la versión anterior. Caché `pedidos-v45`. Publicado y comprobado. |

### 12/12/2026

| Commit | Cambio |
|---|---|
| `dcfb73f` | Barra superior en móvil y JS dividido en `web/js/`. Arreglado «Editar» en las ubicaciones de inventario. |
| `3e83d8d` | Dominio propio `app.wareorders.com`. |
| `90381c0` | Nuevo aspecto: colores de siempre, pestañas abajo en móvil e Inicio en Pedidos. |
| `68956d9` · `a610cd7` | v7: importación segura del catálogo, historial y gestión de usuarios. |
| `e9634c1` | Entrada a la app: marca Wareorders, inicio de sesión «tinta», «¿Quién eres?», «¿Qué vas a hacer?» y menú de cuenta en panel. |

---

## Anexo A · Formato visual de los pendientes

Al empezar un chat con esta guía, y cuando Brandon pida los pendientes, se dibujan con la herramienta de visuales (`show_widget`, HTML) con **exactamente este formato**: un árbol con una línea vertical a la izquierda y una tarjeta por bloque (Seguridad / Siguiente / Para empezar a usarlo / Mejoras / Al final), cada fila con **número · tarea · pastilla** de quién la hace. Pastillas: ámbar = necesita a Brandon (`br`), azul = lo hace Claude solo (`cl`), gris = sin decidir u opcional (`ne`), verde = hecho (`ok`, solo si se enseña lo hecho ese día). Debajo, una frase como mucho. Plantilla (rellenar con la tabla «Árbol de pendientes» del principio):

```html
<style>
.g{border:0.5px solid var(--border);border-radius:12px;padding:12px 14px;margin:0 0 10px 18px;position:relative}
.g:before{content:"";position:absolute;left:-18px;top:22px;width:18px;border-top:0.5px solid var(--border-strong)}
.h{display:flex;align-items:center;gap:8px;font-size:15px;font-weight:500;color:var(--text-primary);margin-bottom:6px}
.it{display:flex;align-items:center;gap:10px;padding:6px 0;border-top:0.5px solid var(--border);font-size:14px;color:var(--text-primary)}
.it:first-of-type{border-top:none}
.n{width:24px;color:var(--text-muted);font-size:13px}.t{flex:1}
.p{font-size:12px;padding:2px 9px;border-radius:999px;white-space:nowrap}
.ok{background:var(--bg-success);color:var(--text-success)}.br{background:var(--bg-warning);color:var(--text-warning)}
.cl{background:var(--bg-accent);color:var(--text-accent)}.ne{background:var(--bg-neutral);color:var(--text-secondary)}
.sub{font-size:12px;color:var(--text-secondary);padding:2px 0 4px 34px}
</style>
<h2 class="sr-only">Pendientes de Wareorders por bloque y con quién los hace</h2>
<div style="padding:0.5rem 0;border-left:0.5px solid var(--border-strong);margin-left:8px">
  <div style="display:flex;align-items:center;gap:8px;margin:0 0 12px 10px;font-size:16px;font-weight:500;color:var(--text-primary)"><i class="ti ti-list-tree" aria-hidden="true"></i>Lo que falta · Wareorders · DD/MM/AAAA</div>
  <div class="g"><div class="h"><i class="ti ti-player-play" aria-hidden="true"></i>Para empezar a usarlo</div>
    <div class="it"><span class="n">1</span><span class="t">Tarea</span><span class="p br">Brandon · detalle</span></div>
    <div class="sub">Detalle corto opcional</div>
  </div>
  <div class="g"><div class="h"><i class="ti ti-sparkles" aria-hidden="true"></i>Mejoras</div>…</div>
  <div class="g" style="margin-bottom:0"><div class="h"><i class="ti ti-flag" aria-hidden="true"></i>Al final</div>…</div>
</div>
```
