# Pedidos

App de pedidos de puntos de venta al almacén, con albaranes. La estructura es estándar y cada restaurante la personaliza (nombre, logo, color, áreas y módulos) desde ⚙️ Ajustes.

| Dispositivo | Cómo se instala |
|---|---|
| Windows | `.msi` o `-setup.exe` en **Releases** |
| Mac | `.dmg` en **Releases** (la primera vez: clic derecho → Abrir) |
| Android | `.apk` en **Releases** |
| iPhone / iPad | Versión web → Compartir → **Añadir a pantalla de inicio** |

Todas las versiones usan la misma base de datos de Supabase y se ven en tiempo real.

## Puesta en marcha (una sola vez)

1. **Supabase → SQL Editor:** pega `supabase/01_estructura.sql` y pulsa **Run**. Se puede volver a ejecutar sin perder datos.
2. **Supabase → Authentication → URL Configuration:** en *Site URL* pon `https://brandoncasanovad.github.io/Pedidos-App/` y añádela también en *Redirect URLs*. Así los enlaces de confirmación y de nueva contraseña abren la app.
3. **Conexión:** `web/config.js` lleva la URL del proyecto y la clave *anon*.
4. **Web:** GitHub → Settings → Pages → Source: **GitHub Actions**.
5. **Apps:** GitHub → Actions → **Compilar apps** → Run workflow. Las descargas aparecen en **Releases**.

## Cómo funciona

- **Una cuenta por restaurante:** email y contraseña, compartidos por todos los dispositivos del restaurante. Cualquiera puede registrar un restaurante desde la app; se crea con la estructura estándar (áreas Cocina, Sala, Barra y Limpieza y un punto de venta).
- **Aislamiento:** la base de datos (seguridad por filas de Supabase) solo deja a cada cuenta ver y cambiar los datos de su restaurante. Sin iniciar sesión no se puede leer nada.
- **Personalización:** nombre, logo, color, áreas y módulos en ⚙️, para quien tenga el permiso.
- **Estructura:** Restaurante → Zona (Cocina, Sala…) → Sección → Productos. Cada dispositivo elige su zona y solo ve las secciones y productos de esa zona. Zonas y secciones se gestionan en ⚙️ (se pueden mover secciones de zona).
- **Excel:** columnas `Producto`, `Zona`, `Sección` (o `Área`/`Subzona`), `Formatos`, y opcionales `Unidad` y `Color`. Si solo hay una columna, se toma como sección y se coloca en su zona.
- **Almacén:** cada artículo se marca por separado en el servidor, así que varias personas pueden trabajar a la vez sin pisarse.
- **Albaranes:** la base de datos asigna el número, de modo que nunca se repite, y un pedido no puede generar dos albaranes.
- **Catálogo:** sin límite práctico de productos (se cargan por tandas de 1.000).
- **Avisos:** notificación y pitido en el almacén al entrar un pedido; se activan por dispositivo en ⚙️.

## Usuarios

Se crean desde el panel 🛡️ → **Usuarios**, con nombre de usuario y contraseña (sin email):

| Tipo | Qué ve | Restaurantes |
|---|---|---|
| **Maestro** | Todo, en todos los restaurantes, más el panel 🛡️ | Todos |
| **Restaurante** | Según permisos: hacer pedidos, ver sus albaranes, gestionar catálogo y zonas, personalizar el restaurante | Uno |
| **Almacén** | Solo Almacén y Albaranes, con los pedidos de todos sus restaurantes juntos y avisos | Varios |

Los permisos los comprueba también la base de datos (seguridad por filas), no solo la interfaz. Sin email no hay recuperación automática de contraseña: el maestro la cambia desde el panel.

## Tareas de administración (SQL Editor)

Ver los restaurantes registrados:
```sql
select r.nombre, u.email, r.creado from restaurantes r join auth.users u on u.id = r.owner_id order by r.creado;
```
Dar de baja un restaurante y todos sus datos: Authentication → Users → borrar su usuario.

## Nueva versión

Cambia `version` en `src-tauri/tauri.conf.json` y en `package.json` y vuelve a lanzar **Compilar apps**.

## Firma de Android

Configurada desde el 26/12/2026 con los secretos `ANDROID_KEYSTORE_BASE64`, `ANDROID_KEYSTORE_PASSWORD` y `ANDROID_KEY_ALIAS` (`wareorders`), en GitHub → Settings → Secrets → Actions. «Compilar apps» los usa solo.

La clave es `wareorders-firma.p12`. Guarda una copia en lugar seguro, nunca en el repositorio, y no la vuelvas a crear: con otra clave habría que desinstalar la app para actualizarla. Si faltan los secretos, la compilación de Android se detiene.

## Probar en local

```
npm install
npm run dev        # abre la app de escritorio
```

## Notificaciones con la app cerrada (web / PWA)

- Cada usuario las activa en su dispositivo desde el menú de cuenta → «Activar notificaciones con la app cerrada».
- El almacén recibe una notificación con cada pedido nuevo; quien hizo el pedido recibe otra cuando se sirve.
- En iPhone/iPad hace falta tener la web añadida a la pantalla de inicio (iOS 16.4 o posterior).
- Funcionamiento: triggers en `pedidos` → `avisar_push()` (pg_net) → Edge Function `enviar-push` (`supabase/functions/enviar-push`).
  Las claves VAPID privadas y el secreto compartido están en Supabase Vault (`push_vapid_privada`, `push_secreto`); en `web/config.js` solo va la clave pública.
- Bitácora (v41): cada turno se cierra solo 10 minutos después de su hora (pg_cron) si nadie lo ha cerrado.
- Caducidades (v38): resumen cada mañana a las 8:00 (pg_cron) y aviso al resolver una.
- Las apps de escritorio/Android usan sus propios avisos mientras están abiertas.

## Operativa diaria (v4)

**Quien pide**
- *Frecuentes*: primera sección con lo que más pide esa zona (últimos 60 días) y cuánto suele pedir.
- *Repetir último*: carga el último pedido de la zona en el carrito.
- *Sin stock*: lo que el almacén marca sin stock aparece avisado al pedir.
- *Fotos* de producto (Ajustes → catálogo → icono de cámara, o columna `Foto` con un enlace en el Excel).
- *Sin cobertura*: el pedido se guarda en el dispositivo y se envía solo al volver la red; el catálogo se guarda para poder pedir sin conexión.

**Almacén**
- *Por ubicación*: todo lo pendiente junto, agrupado por ubicación (pasillo/estantería); marcar un producto lo marca en todos los pedidos.
- *Escanear*: cámara (o lector USB/Bluetooth) para marcar como completo; los códigos se asignan desde el propio escáner o en el catálogo (columna `Código` del Excel).
- *Vista grande* (menú de cuenta) para tablets.
- *Inusual*: aviso cuando una línea es mucho mayor de lo habitual para ese restaurante y zona.

**Responsable** (maestro o permiso «Resumen e informes»)
- Pestaña *Resumen*: avisos (incidencias en recepción, pedidos sin empezar > 2 h, servidos sin confirmar > 24 h, caducados, pedidos inusuales), indicadores por restaurante, sin stock.
- *Consumo* por periodo con exportación a Excel.
- Notificación push al responsable cuando una recepción llega con incidencias.

SQL: `supabase/v4_operativa.sql` (ya incluido en `01_estructura.sql`).
