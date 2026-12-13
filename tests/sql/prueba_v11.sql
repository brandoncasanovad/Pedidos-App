-- v11: libreta compartida. En la misma zona, mismo artículo + motivo + formato se suma; otro motivo u otra zona, otra línea.
begin;
\i tests/sql/_datos.sql
select pg_temp.como('00000000-0000-0000-0000-00000000000c');   -- barra1 (mermas en Bar Uno)
select pg_temp.espera((select count(*) from mermas_motivos) = 11, 'hay 11 motivos (01–11)');
select pg_temp.espera(jornada_actual('11111111-0000-0000-0000-000000000001') is null, 'sin apuntes no se abre jornada');
select pg_temp.falla($$select merma_registrar('{"restaurante_id":"11111111-0000-0000-0000-000000000001","nombre":"Pan","cantidad":1,"motivo":"12"}')$$, 'motivo fuera de 01–11');
create or replace function pg_temp.anota(zona text, persona text, cant numeric, motivo text, cid text, formato text default 'kg') returns json language sql as $$
  select merma_registrar(jsonb_build_object('restaurante_id','11111111-0000-0000-0000-000000000001','nombre','Limones','cantidad',cant,
         'formato',formato,'motivo',motivo,'zona',zona,'persona',persona,'cliente_id',cid)) $$;

-- Sala: Laura y Marcos anotan limones con el motivo 01 → una sola línea con 3
create temp table r1 as select pg_temp.anota('SALA','Laura',2,'01','aaaaaaaa-0000-0000-0000-000000000001') j;
create temp table r2 as select pg_temp.anota('SALA','Marcos',1,'01','aaaaaaaa-0000-0000-0000-000000000002') j;
select pg_temp.espera((select j->>'id' from r1) = (select j->>'id' from r2), 'mismo artículo y motivo en Sala: la misma línea');
select pg_temp.espera((select (j->>'cantidad')::numeric from r2) = 3 and (select (j->>'sumado')::boolean from r2), 'se suma: 2 + 1 = 3');
select pg_temp.espera((select count(*) from mermas_aportes where merma_id = (select (j->>'id')::uuid from r1)) = 2, 'cada aportación queda guardada (quién y cuánto)');
-- Sala, otro motivo → otra línea
select pg_temp.anota('SALA','Laura',1,'02','aaaaaaaa-0000-0000-0000-000000000003');
-- Cocina, mismo artículo y motivo → su propia línea (no se mezcla con Sala)
select pg_temp.anota('COCINA','Ana',4,'01','aaaaaaaa-0000-0000-0000-000000000004');
-- Sala, mismo motivo pero en otro formato → otra línea
select pg_temp.anota('SALA','Marcos',1,'01','aaaaaaaa-0000-0000-0000-000000000005','Caja');
select pg_temp.espera((select string_agg(zona||'/'||motivo||'/'||formato||'='||cantidad, ', ' order by zona, motivo, formato) from mermas where anulada_at is null)
                      = 'COCINA/01/kg=4, SALA/01/Caja=1, SALA/01/kg=3, SALA/02/kg=1', 'líneas: por zona, motivo y formato');
select pg_temp.espera((select count(distinct jornada_id) from mermas) = 1, 'todo en la misma libreta (jornada) del restaurante');
-- Reenvío de la misma aportación (vuelve la red): no suma otra vez
select pg_temp.anota('SALA','Marcos',1,'01','aaaaaaaa-0000-0000-0000-000000000002');
select pg_temp.espera((select cantidad from mermas where zona = 'SALA' and motivo = '01' and formato = 'kg') = 3, 'un reenvío no suma dos veces');

-- Quitar la aportación de Marcos: la línea baja a 2
select aporte_quitar((select id from mermas_aportes where cliente_id = 'aaaaaaaa-0000-0000-0000-000000000002'), 'me equivoqué');
select pg_temp.espera((select cantidad from mermas where zona = 'SALA' and motivo = '01' and formato = 'kg' and anulada_at is null) = 2, 'quitar una aportación resta de la línea');
-- Quitar la última aportación de una línea: la línea queda anulada, y anotar otra vez abre línea nueva
select aporte_quitar((select id from mermas_aportes where cliente_id = 'aaaaaaaa-0000-0000-0000-000000000003'));
select pg_temp.espera((select anulada_at is not null from mermas where zona = 'SALA' and motivo = '02'), 'sin aportaciones la línea queda anulada');
select pg_temp.anota('SALA','Laura',1,'02','aaaaaaaa-0000-0000-0000-000000000006');
select pg_temp.espera((select count(*) from mermas where zona = 'SALA' and motivo = '02') = 2 and (select count(*) from mermas where zona = 'SALA' and motivo = '02' and anulada_at is null) = 1, 'tras anular, la siguiente abre línea nueva');

-- Cerrar la jornada (dos personas a la vez, sin error); después, nada se suma a lo cerrado
create temp table j as select (jornada_actual('11111111-0000-0000-0000-000000000001')->>'id')::uuid id;
select jornada_cerrar((select id from j), 'Laura');
select jornada_cerrar((select id from j), 'Ana');
select pg_temp.espera((select estado||cerrada_por from mermas_jornadas) = 'cerradaLaura', 'cerrada por quien la cerró primero');
select pg_temp.falla($$select aporte_quitar((select id from mermas_aportes where cliente_id = 'aaaaaaaa-0000-0000-0000-000000000001'))$$, 'cerrada: solo un responsable la cambia');
create temp table r9 as select pg_temp.anota('SALA','Laura',1,'01','aaaaaaaa-0000-0000-0000-000000000009') j;
select pg_temp.espera((select (j->>'cantidad')::numeric from r9) = 1 and (select count(*) from mermas_jornadas) = 2, 'después de cerrar, línea nueva en una jornada nueva');
select pg_temp.espera(jornada_enviada((select id from j)) = 4, 'enviar marca exportadas las 4 líneas válidas');

-- Cierre automático de una jornada de ayer
update mermas_jornadas set fecha = hoy_madrid() - 1 where estado = 'abierta';
select pg_temp.espera(jornada_actual('11111111-0000-0000-0000-000000000001')->>'estado' = 'cerrada', 'la de ayer se cierra sola al entrar hoy');
select pg_temp.espera((select automatico and cerrada_por = 'Cierre automático' from mermas_jornadas where fecha = hoy_madrid() - 1), 'queda marcada como cierre automático');

-- Motivos y correo
select pg_temp.falla($$select motivo_merma_guardar('01', 'Caducidad')$$, 'un restaurante no cambia motivos');
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select motivo_merma_guardar('01', 'Caducidad');
select pg_temp.espera((select descripcion from mermas_motivos where codigo = '01') = 'Caducidad', 'el maestro describe el motivo 01');
select restaurante_correo_mermas('11111111-0000-0000-0000-000000000001', 'Mermas@Ejemplo.test');
select pg_temp.espera((select correo_mermas from restaurantes where id = '11111111-0000-0000-0000-000000000001') = 'mermas@ejemplo.test', 'correo de mermas guardado');
select pg_temp.falla($$select restaurante_correo_mermas('11111111-0000-0000-0000-000000000001', 'no-es-correo')$$, 'correo no válido');
rollback;
