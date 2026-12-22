#!/usr/bin/env bash
# Saca una copia de la base, la comprueba y la cifra. Uso: PGHOST=… PGUSER=… PGPASSWORD=… COPIA_CLAVE=… bash copia.sh
set -euo pipefail
Z=${SIETEZ:-7z}; F=$(TZ=Europe/Madrid date +%Y-%m-%d_%H%M); D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
[ "${#COPIA_CLAVE}" -ge 16 ] || { echo "COPIA_CLAVE debe tener 16 caracteres o más"; exit 1; }
# 1. La app entera: tablas, datos, permisos y funciones
pg_dump --no-owner --schema=public --schema=respaldo -f "$D/1_app.sql"
# 2. Las cuentas (contraseñas cifradas), para que todos entren igual después de restaurar
pg_dump --no-owner --data-only --table=auth.users --table=auth.identities --table=auth.mfa_factors -f "$D/2_cuentas.sql"
# 3. Cuántas filas tiene cada tabla, para comparar al restaurar
psql -XAtq -F ' ' -c "select format('select %L, count(*) from %I.%I;', n.nspname||'.'||c.relname, n.nspname, c.relname) from pg_class c join pg_namespace n on n.oid=c.relnamespace where c.relkind='r' and (n.nspname='public' or n.nspname||'.'||c.relname in ('auth.users','auth.identities')) order by 1" | psql -XAtq -F ' ' > "$D/filas.txt"
# Comprobaciones: si falta algo, la copia falla y GitHub avisa por correo
for t in restaurantes productos articulos pedidos inventarios mermas accesos superadmins; do grep -q "^COPY public.$t " "$D/1_app.sql" || { echo "Falta la tabla $t"; exit 1; }; done
grep -q "^COPY auth.users " "$D/2_cuentas.sql" || { echo "Faltan las cuentas"; exit 1; }
tail -5 "$D/1_app.sql" | grep -q "dump complete" || { echo "La copia está incompleta"; exit 1; }
[ "$(awk '$1=="public.restaurantes"{print $2}' "$D/filas.txt")" -gt 0 ] || { echo "No hay restaurantes: copia vacía"; exit 1; }
mkdir -p salida; O="salida/wareorders_$F.7z"
$Z a -bso0 -t7z -mhe=on -p"$COPIA_CLAVE" "$O" "$D"/*.sql "$D/filas.txt"
$Z t -bso0 -p"$COPIA_CLAVE" "$O"
if $Z t -bso0 -bse0 -p"clave-equivocada" "$O" 2>/dev/null; then echo "La copia no está cifrada"; exit 1; fi
echo "Copia correcta: $O ($(stat -c %s "$O") bytes, $(wc -l < "$D/filas.txt") tablas)"
