-- v36: los 12 motivos de SAP con su descripción
begin;
\i tests/sql/_datos.sql
select pg_temp.espera((select string_agg(codigo||' '||descripcion, ', ' order by codigo) from mermas_motivos)
  = '01 Robo, 02 Rotura, 03 Caducidad, 04 Degustación, 05 Siniestros, 06 Regalo, 07 Merma, 08 Desperdicio, 09 Corrección Merma, 10 Consumo aceite, 11 Consumibles mesa, 12 Traspaso ECI (-)', 'los 12 motivos de SAP');
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
select merma_registrar('{"restaurante_id":"11111111-0000-0000-0000-000000000001","nombre":"Pan","cantidad":2,"motivo":"12"}');
select merma_registrar('{"restaurante_id":"11111111-0000-0000-0000-000000000001","nombre":"Pan","cantidad":1,"motivo":"09"}');
select pg_temp.espera((select string_agg(motivo||'='||cantidad, ', ' order by motivo) from mermas) = '09=1, 12=2', 'admite el 12, y el 09 se guarda en positivo');
select pg_temp.falla($$select merma_registrar('{"restaurante_id":"11111111-0000-0000-0000-000000000001","nombre":"Pan","cantidad":1,"motivo":"13"}')$$, 'el 13 no existe');
select pg_temp.falla($$select merma_registrar('{"restaurante_id":"11111111-0000-0000-0000-000000000001","nombre":"Pan","cantidad":1,"motivo":"00"}')$$, 'el 00 no existe');
rollback;
