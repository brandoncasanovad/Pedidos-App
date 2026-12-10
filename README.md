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

Desde el panel 🛡️ → **Usuarios** el administrador crea usuarios con nombre y contraseña (sin email): la **cuenta de un restaurante** (la usa su personal) o un **maestro** (ve varios restaurantes, como el almacén). Se entra escribiendo el usuario, por ejemplo `almacen.aeropuerto`. Sin email no hay recuperación automática: el administrador cambia la contraseña desde el panel.

## Usuarios maestros y administrador

- **Administrador de la plataforma:** ve todos los restaurantes en la pestaña 🛡️, entra en cualquiera, los desactiva o reactiva y decide qué maestro ve cada restaurante.
  Para hacerte administrador: crea tu cuenta en la app marcando *Soy usuario maestro*, pon tu email en la última línea de `supabase/01_estructura.sql` y ejecútalo.
- **Maestro:** cuenta que gestiona los restaurantes que le asigna el administrador, con acceso completo y sin PIN. Se registra en la app marcando *Soy usuario maestro*; luego el administrador escribe su email en el restaurante correspondiente.
- **Vista conjunta:** una cuenta con varios restaurantes (por ejemplo el almacén) ve en Almacén y Albaranes los pedidos de todos juntos, con el logo de cada restaurante, y recibe los avisos de todos.
- **Desactivar** un restaurante bloquea su cuenta sin borrar datos.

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
