-- v12: el recuento guarda la persona de «¿Quién eres?»
begin;
\i tests/sql/_datos.sql
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
insert into ubicaciones(id,restaurante_id,nombre) values ('55555555-0000-0000-0000-000000000001','11111111-0000-0000-0000-000000000001','Barra');
insert into ubicacion_articulos(ubicacion_id,articulo_id,area) select '55555555-0000-0000-0000-000000000001', articulo_de('Limones'), 'Fruta';
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
create temp table v as select inventario_abrir('55555555-0000-0000-0000-000000000001','completo',null) i;
select inventario_contar((select i from v), articulo_de('Limones'), 3, 'Caja', 10, false, 'Laura');
select pg_temp.espera((select persona||'/'||actualizado_por from inventario_lineas) = 'Laura/barra1', 'guarda persona y cuenta');
select inventario_contar((select i from v), articulo_de('Limones'), 4, 'Caja', 10, false, 'Marcos');
select pg_temp.espera((select persona||cantidad from inventario_lineas) = 'Marcos4', 'el último recuento cambia la persona');
select inventario_contar((select i from v), articulo_de('Limones'), 5, 'Caja', 10);
select pg_temp.espera((select persona is null and cantidad = 5 from inventario_lineas), 'sin persona también funciona (apps antiguas)');
rollback;
