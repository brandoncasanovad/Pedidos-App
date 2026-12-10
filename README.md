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

1. **Supabase:** abre SQL Editor → New query, pega `supabase/01_estructura.sql` y pulsa **Run**. Los datos que ya existían pasan al restaurante con código `PRINCIPAL`.
2. **Conexión:** rellena `web/config.js` con la URL del proyecto y la clave *anon*.
3. **Web:** en GitHub → Settings → Pages → Source: **GitHub Actions**.
4. **Apps:** en GitHub → Actions → **Compilar apps** → Run workflow. Tarda unos 20 minutos; al terminar, las descargas están en **Releases**.

## Cómo funciona

- **Código de restaurante:** la primera vez, cada dispositivo escribe el código de su restaurante. También se pueden dar de alta restaurantes nuevos desde esa pantalla; se crean con la estructura estándar (áreas Cocina, Sala, Barra y Limpieza y un punto de venta).
- **Desde dónde se pide:** cada dispositivo indica si pide desde Sala, Cocina, etc. El almacén ve cada pedido con su origen y puede filtrarlos.
- **Almacén:** cada artículo se marca por separado en el servidor, así que varias personas pueden trabajar a la vez sin pisarse.
- **Albaranes:** la base de datos asigna el número, de modo que nunca se repite, y un pedido no puede generar dos albaranes.
- **Catálogo:** sin límite práctico de productos (se cargan por tandas de 1.000).
- **Avisos:** el dispositivo del almacén recibe una notificación y un pitido cuando entra un pedido. Se activan o desactivan por dispositivo en ⚙️.
- **PIN:** la personalización puede protegerse con un PIN de restaurante.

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
