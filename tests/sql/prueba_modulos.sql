begin;
\i tests/sql/_datos.sql
-- Catálogo maestro: los productos quedan enlazados a un único artículo
select pg_temp.espera((select count(distinct articulo_id) from productos where lower(trim(nombre))='limones')=1,'Limones de dos restaurantes = un artículo');
select pg_temp.espera((select formatos->0->>'nombre' from articulos where lower(nombre)='limones')='Caja','formatos de pedidos pasan al maestro');
-- Cerradas desde la v35 para la web; aquí se abren solo durante la prueba
grant execute on function articulos_importar(jsonb), mermas_exportadas(uuid[]) to authenticated;
set local role authenticated;
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
select pg_temp.falla($$select articulo_guardar('{"nombre":"X"}')$$,'solo maestro edita maestro');
select pg_temp.espera((select count(*) from articulos)>=2,'restaurante lee el maestro');
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select articulos_importar('[{"nombre":"Limones","id_sap":"100200","formatos":[{"nombre":"Caja","factor":12}]},{"nombre":"Ginebra","id_sap":"300","unidad":"botella"}]');
select pg_temp.espera((select id_sap from articulos where nombre='Limones')='100200','importar actualiza por nombre');
select pg_temp.espera((select count(*) from articulos where nombre='Ginebra')=1,'importar crea');
select articulos_importar('[{"nombre":"Ginebra London","id_sap":"300"}]');
select pg_temp.espera((select nombre from articulos where id_sap='300')='Ginebra London','el ID SAP manda: renombra');
select pg_temp.falla($$select articulos_importar('[{"nombre":"Ginebra London","id_sap":"301"}]')$$,'mismo nombre con otro ID SAP');
select articulos_importar('[{"nombre":"Ginebra","id_sap":"300"}]');
-- Inventarios
insert into ubicaciones(id,restaurante_id,nombre) values ('44444444-0000-0000-0000-000000000001','11111111-0000-0000-0000-000000000001','Barra');
select pg_temp.espera(ubicacion_importar('44444444-0000-0000-0000-000000000001','[{"nombre":"Limones","area":"Fruta"},{"nombre":"Tónica","id_sap":"555","area":"Refrescos"}]')=2,'importa surtido');
select pg_temp.como('00000000-0000-0000-0000-00000000000d');
select pg_temp.falla($$select inventario_abrir('44444444-0000-0000-0000-000000000001')$$,'sin permiso inventarios');
select pg_temp.espera((select count(*) from ubicaciones)=0,'sin permiso no ve ubicaciones');
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
create temp table v(i uuid) on commit drop; grant all on v to authenticated;
insert into v select inventario_abrir('44444444-0000-0000-0000-000000000001');
select pg_temp.espera(inventario_abrir('44444444-0000-0000-0000-000000000001')=(select i from v),'continúa el abierto');
select inventario_contar((select i from v),(select id from articulos where nombre='Limones'),3,'Caja',12);
select inventario_contar((select i from v),(select id from articulos where nombre='Limones'),4,'Caja',12);
select inventario_contar((select i from v),(select id from articulos where nombre='Tónica'),null,null,null,true);
select pg_temp.espera((select count(*) from inventario_lineas)=2,'líneas sin duplicar');
select pg_temp.espera((select cantidad::int||area||id_sap from inventario_lineas where nombre='Limones')='4Fruta100200','línea con área e ID SAP');
select inventario_estado((select i from v),'revision');
select inventario_estado((select i from v),'cerrado');
select pg_temp.falla($$select inventario_contar((select i from v),(select id from articulos where nombre='Limones'),9)$$,'cerrado bloquea');
select pg_temp.falla($$select inventario_estado((select i from v),'abierto')$$,'reabrir solo responsable');
select pg_temp.espera((select centro_sap from inventarios)='C100','centro SAP del restaurante');
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select inventario_estado((select i from v),'abierto');
select pg_temp.espera((select reabierto_por from inventarios)='maestro@x','reapertura queda registrada');
-- Mermas
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
create temp table m(i uuid) on commit drop; grant all on m to authenticated;
insert into m select (merma_registrar('{"restaurante_id":"11111111-0000-0000-0000-000000000001","nombre":"limones","cantidad":2,"formato":"Unidad","motivo":"02","zona":"SALA"}')->>'id')::uuid;
select pg_temp.espera((select nombre||id_sap||creado_por from mermas)='Limones100200barra1','merma enlazada al maestro');
select pg_temp.falla($$select merma_registrar('{"restaurante_id":"11111111-0000-0000-0000-000000000001","nombre":"x","cantidad":0,"motivo":"02"}')$$,'cantidad 0');
select pg_temp.falla($$select merma_registrar('{"restaurante_id":"11111111-0000-0000-0000-000000000001","nombre":"x","cantidad":1,"motivo":"inventado"}')$$,'motivo fuera de lista');
select pg_temp.espera(mermas_exportadas(array(select i from m))=1,'marcar exportada');
select pg_temp.falla($$select merma_anular((select i from m))$$,'exportada solo la anula un responsable');
select pg_temp.como('00000000-0000-0000-0000-00000000000d');
select pg_temp.espera((select count(*) from mermas)=0,'sin permiso no ve mermas');
select pg_temp.falla($$select merma_registrar('{"restaurante_id":"11111111-0000-0000-0000-000000000001","nombre":"x","cantidad":1,"motivo":"02"}')$$,'sin permiso no registra');
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select merma_anular((select i from m),'error');
select pg_temp.espera((select anulada_motivo from mermas)='error','anulada con motivo');
reset role;
-- Permisos nuevos se guardan
select admin_guardar_accesos('00000000-0000-0000-0000-00000000000d','restaurante',array['11111111-0000-0000-0000-000000000001']::uuid[],'{"pedidos":true,"mermas":true}');
select pg_temp.espera((select (permisos->>'mermas')::boolean and not (permisos->>'inventarios')::boolean from accesos where user_id='00000000-0000-0000-0000-00000000000d'),'permisos de módulo');
rollback;
