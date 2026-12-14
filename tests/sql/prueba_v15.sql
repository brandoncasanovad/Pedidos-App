-- v15: productos.uso ('pedidos' / 'mermas') y stock_objetivo
begin;
\i tests/sql/_datos.sql
update productos set area = 'Fruta' where nombre ilike 'limones%';
update productos set area = 'Panadería' where nombre = 'Pan';
select pg_temp.espera((select bool_and(uso = 'pedidos') from productos), 'por defecto todo es de pedidos');
select pg_temp.falla($$update productos set uso = 'otro' where nombre = 'Pan'$$, 'solo pedidos o mermas');
update productos set uso = 'mermas', stock_objetivo = 4 where nombre = 'Pan';
select pg_temp.espera((select stock_objetivo from productos where nombre = 'Pan' limit 1) = 4, 'guarda el stock objetivo');
-- El inventario del almacén no lleva los productos solo de mermas
select pg_temp.como('00000000-0000-0000-0000-00000000000b');
create temp table u as select almacen_ubicacion('11111111-0000-0000-0000-000000000001') id;
select pg_temp.espera((select string_agg(area, ',' order by area) from ubicacion_articulos where ubicacion_id = (select id from u)) = 'Fruta', 'solo mermas: fuera del inventario del almacén');
select pg_temp.como(null);
update productos set uso = 'pedidos' where nombre = 'Pan';
select pg_temp.como('00000000-0000-0000-0000-00000000000b');
select almacen_ubicacion('11111111-0000-0000-0000-000000000001');
select pg_temp.espera((select count(*) from ubicacion_articulos where ubicacion_id = (select id from u)) = 2, 'vuelve a pedidos: vuelve al inventario');
rollback;
