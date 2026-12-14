-- v16: uso 'solo_pedidos'
begin;
\i tests/sql/_datos.sql
update productos set uso = 'solo_pedidos' where nombre = 'Pan';
select pg_temp.espera((select uso from productos where nombre = 'Pan' limit 1) = 'solo_pedidos', 'acepta solo_pedidos');
select pg_temp.falla($$update productos set uso = 'otro' where nombre = 'Pan'$$, 'sigue sin aceptar otros valores');
-- El inventario del almacén sí lleva los de solo pedidos
update productos set area = 'Panadería' where nombre = 'Pan';
select pg_temp.como('00000000-0000-0000-0000-00000000000b');
create temp table u as select almacen_ubicacion('11111111-0000-0000-0000-000000000001') id;
select pg_temp.espera((select count(*) from ubicacion_articulos ua join articulos a on a.id = ua.articulo_id where ua.ubicacion_id = (select id from u) and a.nombre = 'Pan') = 1, 'solo pedidos: sigue en el inventario del almacén');
rollback;
