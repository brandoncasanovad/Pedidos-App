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
- **Personalización:** nombre, logo, color, áreas y módulos en ⚙️, protegidos con un PIN opcional.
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

## Firma de Android (recomendado)

Sin firma propia, cada compilación usa una clave temporal y para actualizar hay que desinstalar la app anterior. Para evitarlo, crea una clave una vez:

```
keytool -genkeypair -keystore pedidos.jks -alias pedidos -keyalg RSA -keysize 2048 -validity 10000
base64 -w0 pedidos.jks
```

Después añade en GitHub → Settings → Secrets → Actions: `ANDROID_KEYSTORE_BASE64` (el texto en base64), `ANDROID_KEYSTORE_PASSWORD` y `ANDROID_KEY_ALIAS` (`pedidos`). Guarda `pedidos.jks` en lugar seguro y no lo subas al repositorio.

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
- Las apps de escritorio/Android usan sus propios avisos mientras están abiertas.
