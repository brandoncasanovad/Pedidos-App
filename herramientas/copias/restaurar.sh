#!/usr/bin/env bash
# Restaura una copia en un proyecto de Supabase NUEVO y vacío. Nunca sobre el que está en uso.
# Uso: PGHOST=… PGUSER=… PGPASSWORD=… COPIA_CLAVE=… bash restaurar.sh wareorders_AAAA-MM-DD_HHMM.7z
set -euo pipefail
Z=${SIETEZ:-7z}; D=$(mktemp -d); trap 'rm -rf "$D"' EXIT
$Z x -bso0 -p"$COPIA_CLAVE" -o"$D" "$1"
n=$(psql -XAtqc "select count(*) from pg_class where relnamespace='public'::regnamespace and relkind='r'")
[ "$n" = 0 ] || { echo "La base de destino no está vacía ($n tablas): no se toca"; exit 1; }
psql -Xq -v ON_ERROR_STOP=1 -c "create extension if not exists pg_net" 2>/dev/null || echo "Aviso: activa pg_net en Database → Extensions"
sed '/^CREATE SCHEMA public;/d;/^COMMENT ON SCHEMA public /d' "$D/1_app.sql" > "$D/app.sql"
# Primero las cuentas (la app apunta a ellas). Sin disparadores ni comprobaciones mientras se carga.
{ echo "set session_replication_role = replica;"; cat "$D/2_cuentas.sql"; echo "set session_replication_role = replica;"; cat "$D/app.sql"; } > "$D/todo.sql"
psql -Xq --single-transaction -v ON_ERROR_STOP=1 -f "$D/todo.sql" >/dev/null
psql -XAtq -F ' ' -c "select format('select %L, count(*) from %I.%I;', n.nspname||'.'||c.relname, n.nspname, c.relname) from pg_class c join pg_namespace n on n.oid=c.relnamespace where c.relkind='r' and (n.nspname='public' or n.nspname||'.'||c.relname in ('auth.users','auth.identities')) order by 1" | psql -XAtq -F ' ' > "$D/ahora.txt"
diff "$D/filas.txt" "$D/ahora.txt" && echo "Restaurada: todas las tablas tienen las mismas filas que en la copia"
