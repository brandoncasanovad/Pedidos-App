begin;
\i tests/sql/_datos.sql
set local role authenticated;
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
select pg_temp.espera(faltante_anadir(array['11111111-0000-0000-0000-000000000001']::uuid[],'limones ','se acabaron')=1,'restaurante apunta');
select pg_temp.espera(faltante_anadir(array['11111111-0000-0000-0000-000000000001']::uuid[],'Limones')=0,'no duplica');
select pg_temp.falla($$select faltante_anadir(array['11111111-0000-0000-0000-000000000002']::uuid[],'X')$$,'no apunta en otro restaurante');
select pg_temp.falla($$insert into faltantes(restaurante_id,nombre) values ('11111111-0000-0000-0000-000000000001','x')$$,'insert directo bloqueado');
select pg_temp.como('00000000-0000-0000-0000-00000000000b');
select pg_temp.espera(faltante_anadir(array['11111111-0000-0000-0000-000000000001','11111111-0000-0000-0000-000000000002']::uuid[],'Servilletas',null,'almacen')=2,'almacén en dos restaurantes');
reset role;
select pg_temp.espera((select nombre from faltantes where producto_id='22222222-0000-0000-0000-000000000001')='Limones','usa el nombre del catálogo');
select pg_temp.espera((select sin_stock from productos where id='22222222-0000-0000-0000-000000000001'),'sincroniza sin_stock');
-- Albarán: rojo entra, verde sale
insert into pedidos(id,restaurante_id,estado,items) values
 ('33333333-0000-0000-0000-000000000001','11111111-0000-0000-0000-000000000002','pendiente','[{"producto_id":"22222222-0000-0000-0000-000000000002","nombre":"limones ","cantidad":3,"color":"red"},{"nombre":"Hielo","cantidad":1,"color":"red"}]'),
 ('33333333-0000-0000-0000-000000000002','11111111-0000-0000-0000-000000000001','pendiente','[{"producto_id":"22222222-0000-0000-0000-000000000001","nombre":"Limones","cantidad":3,"color":"green"}]');
truncate log_push;
set local role authenticated;
select generar_albaran('33333333-0000-0000-0000-000000000001');
select generar_albaran('33333333-0000-0000-0000-000000000002');
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
select pg_temp.espera(faltante_estado(array(select id from faltantes where resuelto_at is null),'por_pedir')=1,'estado solo en su restaurante');
reset role;
select pg_temp.espera((select count(*) from faltantes where restaurante_id='11111111-0000-0000-0000-000000000002' and origen='albaran' and resuelto_at is null)=2,'rojos entran');
select pg_temp.espera((select resuelto_como from faltantes where producto_id='22222222-0000-0000-0000-000000000001')='albaran','verde sale');
select pg_temp.espera((select count(*) from log_push where t like 'Lista 86%' and c like 'Falta: Hielo, limones%')=1,'una sola notificación por albarán');
rollback;
