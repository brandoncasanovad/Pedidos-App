# Copias de seguridad de Wareorders

Este repositorio tiene que ser **privado**. Cada madrugada GitHub saca una copia de la base, la comprueba, la cifra y la guarda 90 días.

**Qué lleva:** toda la app (tablas, datos, permisos y funciones) y las cuentas con sus contraseñas cifradas.
**Qué no lleva:** las fotos, la configuración de Supabase (Authentication) y las claves de los avisos.

## Secretos (Settings → Secrets and variables → Actions)
| Nombre | Qué es |
|---|---|
| `COPIA_BASE` | Contraseña del usuario `copias` de la base. Solo puede leer. |
| `COPIA_CLAVE` | Clave que abre los archivos, de 16 caracteres o más. **Sin ella las copias no se pueden abrir**: guárdala también en tu gestor de contraseñas. |

## Descargar una copia
Actions → Copia diaria de Wareorders → la última en verde → Artifacts. Dentro hay un `.7z`, que se abre con 7-Zip (Windows) o Keka (Mac) y la clave.

## Restaurar
1. Crear un proyecto nuevo y vacío en Supabase. Nunca restaurar sobre el que está en uso.
2. Activar las extensiones `pg_net` y `pg_cron`, y volver a crear la tarea `caducidades-aviso-diario` (final de `supabase/v38_avisos_caducidades.sql`).
3. `PGHOST=… PGUSER=… PGPASSWORD=… COPIA_CLAVE=… bash restaurar.sh archivo.7z`. Al final compara las filas con las de la copia.
4. Volver a crear los buckets y sus permisos, las claves de los avisos (Vault) y la función `enviar-push`.
5. Cambiar la dirección y la clave pública en `web/config.js`, y la dirección en `avisar_push()`.

## Si falla
GitHub avisa por correo. En Actions se ve el motivo. Conviene mirar una vez al mes que la última copia está en verde.
