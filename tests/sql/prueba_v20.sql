-- v20: «Almacen» se cuenta desde la función Almacén; sin área, un inventario parcial usa la suya
begin;
\i tests/sql/_datos.sql
update productos set area = 'Fruta' where nombre ilike 'limones%';
update productos set area = 'Panadería' where nombre = 'Pan';
-- Sin «Almacen»: la automática, con las áreas de pedidos
select pg_temp.como('00000000-0000-0000-0000-00000000000b');
create temp table u as select almacen_ubicacion('11111111-0000-0000-0000-000000000001') auto, almacen_ubicacion('11111111-0000-0000-0000-000000000002') auto2;
select pg_temp.espera((select del_almacen and del_surtido from ubicaciones where id = (select auto from u)), 'sin Excel: automática');
-- Con un recuento a medias no se cambia; vacío, se anula solo
create temp table iv as select inventario_abrir((select auto from u)) i;
select inventario_contar((select i from iv), articulo_de('Pan'), 1);
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
create function pg_temp.inv(i jsonb, apl boolean) returns jsonb language sql as $$ select catalogo_importar('[]','[]',null,apl,false,true,null,i) $$;
create temp table x as select '[{"fila":2,"nombre":"Pan","restaurante":"Bar Uno","ubicacion":"Almacén","area":"Seco","formato":"Caja"},{"fila":3,"nombre":"Limones","restaurante":"Bar Uno","ubicacion":"Almacén","area":"Frigorifico"},
  {"fila":4,"nombre":"Pan","restaurante":"Bar Uno","ubicacion":"Restaurant","area":"Seco"},{"fila":5,"nombre":"Pan","restaurante":"Bar Uno","ubicacion":"Restaurant","area":"Barra"}]'::jsonb j;
select pg_temp.falla($$select pg_temp.inv((select j from x), true)$$, 'con el inventario del almacén a medias no');
select inventario_contar((select i from iv), articulo_de('Pan'), null);
select pg_temp.inv((select j from x), false);
select pg_temp.espera((select activo from ubicaciones where id = (select auto from u)) and not exists (select 1 from ubicaciones where nombre = 'Almacén'), 'la vista previa no cambia nada');
select pg_temp.espera((pg_temp.inv((select j from x), true)->>'aplicado')::boolean, 'se aplica');
select pg_temp.espera((select not activo from ubicaciones where id = (select auto from u)) and (select estado = 'anulado' from inventarios where id = (select i from iv)), 'la automática se retira');
select pg_temp.espera((select del_almacen and not del_surtido from ubicaciones where nombre = 'Almacén' and activo), '«Almacén» del Excel es la del almacén');
select pg_temp.espera((select not del_almacen from ubicaciones where nombre = 'Restaurant'), '«Restaurant» sigue en el restaurante');
-- El almacén la ve con sus áreas y no se rellena con las de pedidos
select pg_temp.como('00000000-0000-0000-0000-00000000000b');
select pg_temp.espera(almacen_ubicacion('11111111-0000-0000-0000-000000000001') = (select id from ubicaciones where nombre = 'Almacén'), 'el almacén abre la del Excel');
select pg_temp.espera((select string_agg(area, ',' order by area) from ubicacion_articulos ua join ubicaciones b on b.id = ua.ubicacion_id where b.nombre = 'Almacén') = 'Frigorifico,Seco', 'con las áreas del Excel');
select pg_temp.espera(almacen_ubicacion('11111111-0000-0000-0000-000000000002') = (select auto2 from u), 'el otro restaurante sigue con la automática');
-- Importar otra vez no crea otra, tampoco si se le cambió el nombre
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
update ubicaciones set nombre = 'Almacen central' where nombre = 'Almacén';
select pg_temp.espera((pg_temp.inv((select j from x), true)->'inventario'->>'n_nuevos')::int = 0, 'repetir no cambia nada');
select pg_temp.espera((select count(*) from ubicaciones where activo and restaurante_id = '11111111-0000-0000-0000-000000000001') = 2, 'dos ubicaciones, sin duplicados');
select pg_temp.falla($$insert into ubicaciones(restaurante_id,nombre) values ('11111111-0000-0000-0000-000000000001','Almacen')$$, 'no se puede crear un segundo almacén');
-- Web antigua, sin área: en un parcial de Barra, a Barra aunque Seco vaya antes
create temp table ip as select inventario_abrir((select id from ubicaciones where nombre = 'Restaurant'), 'parcial', array['Barra']) i;
select inventario_contar((select i from ip), articulo_de('Pan'), 3, 'Unidad');
select pg_temp.espera((select area from inventario_lineas where inventario_id = (select i from ip)) = 'Barra', 'sin área: la del inventario parcial');
rollback;
