#!/usr/bin/env bash
# Monta un Postgres 16 temporal con un Supabase simulado (auth, storage, realtime),
# aplica todo el esquema y ejecuta las pruebas SQL. Uso: tests/sql/ejecutar.sh
# Necesita PostgreSQL 16 instalado (initdb, pg_ctl, psql).
set -euo pipefail
cd "$(dirname "$0")/../.."
BIN=${PG_BIN:-/usr/lib/postgresql/16/bin}
DIR=$(mktemp -d /tmp/pedidos-pg.XXXX)
PORT=${PG_PORT:-5545}
COMO=""; [ "$(id -u)" = 0 ] && { id postgres >/dev/null 2>&1 || useradd -m postgres; chown postgres "$DIR"; COMO="su postgres -c"; }
run(){ if [ -n "$COMO" ]; then su postgres -c "$*"; else bash -c "$*"; fi; }
run "$BIN/initdb -D $DIR/data -A trust >/dev/null"
run "$BIN/pg_ctl -D $DIR/data -o '-k /tmp -p $PORT' -l $DIR/log -w start >/dev/null"
trap 'run "$BIN/pg_ctl -D $DIR/data -m fast stop >/dev/null"; rm -rf "$DIR"' EXIT
P="psql -h /tmp -p $PORT -U postgres -q -v ON_ERROR_STOP=1 -d postgres"
$P -f tests/sql/00_supabase_simulado.sql >/dev/null 2>&1
# pg_net no existe en local: se sustituye por la función simulada de 00_
grep -v "pg_net" supabase/01_estructura.sql | $P >/dev/null 2>&1
for f in supabase/v5_faltantes.sql supabase/v6_modulos.sql supabase/v7_seguridad.sql supabase/v8_limpieza_seguridad.sql supabase/v9_enlaces.sql supabase/v10_altas_supervisor.sql supabase/v11_mermas_jornada.sql supabase/v12_inventario_persona.sql supabase/v13_almacen_traspasos.sql supabase/v14_traspasos_restaurantes.sql supabase/v15_catalogo_uso.sql supabase/v16_uso_solo_pedidos.sql supabase/v17_mermas_por_zona.sql supabase/v18_historico_borrar.sql supabase/v19_importar_catalogo.sql supabase/v20_inventario_almacen.sql supabase/v21_inventario_anadir_areas.sql supabase/v22_cargado_sap.sql supabase/v23_bitacora.sql supabase/v24_bitacora_almacen_global.sql supabase/v25_personas_supervisor_almacen.sql supabase/v27_inventarios_a_la_vez.sql supabase/v28_seguridad_sesiones.sql supabase/v29_cuentas.sql supabase/v30_publico.sql supabase/v35_cierres.sql supabase/v36_motivos_merma.sql supabase/v38_avisos_caducidades.sql supabase/v41_cierre_automatico.sql; do $P -f "$f" >/dev/null 2>&1 || { echo "FALLA al aplicar $f"; $P -f "$f" 2>&1 | grep -i error | head; exit 1; }; done
# Las migraciones deben poder repetirse
for f in supabase/v5_faltantes.sql supabase/v6_modulos.sql supabase/v7_seguridad.sql supabase/v8_limpieza_seguridad.sql supabase/v9_enlaces.sql supabase/v10_altas_supervisor.sql supabase/v11_mermas_jornada.sql supabase/v12_inventario_persona.sql supabase/v13_almacen_traspasos.sql supabase/v14_traspasos_restaurantes.sql supabase/v15_catalogo_uso.sql supabase/v16_uso_solo_pedidos.sql supabase/v17_mermas_por_zona.sql supabase/v18_historico_borrar.sql supabase/v19_importar_catalogo.sql supabase/v20_inventario_almacen.sql supabase/v21_inventario_anadir_areas.sql supabase/v22_cargado_sap.sql supabase/v23_bitacora.sql supabase/v24_bitacora_almacen_global.sql supabase/v25_personas_supervisor_almacen.sql supabase/v27_inventarios_a_la_vez.sql supabase/v28_seguridad_sesiones.sql supabase/v29_cuentas.sql supabase/v30_publico.sql supabase/v35_cierres.sql supabase/v36_motivos_merma.sql supabase/v38_avisos_caducidades.sql supabase/v41_cierre_automatico.sql; do $P -f "$f" >/dev/null 2>&1 || { echo "FALLA al repetir $f"; exit 1; }; done
# avisar_push simulado: guarda los avisos en una tabla para poder comprobarlos
$P -c "create table if not exists log_push(u uuid[], t text, c text); create or replace function public.avisar_push(p_usuarios uuid[], p_titulo text, p_cuerpo text, p_tag text default null) returns void language sql security definer as \$\$ insert into log_push values (p_usuarios,p_titulo,p_cuerpo) \$\$;" >/dev/null
fallos=0
for t in tests/sql/prueba_*.sql; do
  if out=$($P -f "$t" 2>&1); then echo "OK    $t"; else echo "FALLA $t"; echo "$out" | grep -iE "error|fallo" | head -5; fallos=$((fallos+1)); fi
done
[ $fallos = 0 ] && echo "Todas las pruebas SQL correctas" || { echo "$fallos prueba(s) con fallos"; exit 1; }
