-- v21: añadir áreas a un inventario parcial
begin;
\i tests/sql/_datos.sql
insert into ubicaciones(id,restaurante_id,nombre) values ('55555555-0000-0000-0000-000000000001','11111111-0000-0000-0000-000000000001','Restaurant');
insert into ubicacion_articulos(ubicacion_id,articulo_id,area) select '55555555-0000-0000-0000-000000000001', articulo_de('Pan'), a from unnest(array['Seco','Barra','Neveras']) a;
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
create temp table iv as select inventario_abrir('55555555-0000-0000-0000-000000000001', 'parcial', array['Seco']) i;
select inventario_contar((select i from iv), articulo_de('Pan'), 2, 'Unidad', 1, false, null, 'Seco');
select inventario_anadir_areas((select i from iv), array['Barra','Seco']);
select pg_temp.espera((select tipo = 'parcial' and areas = array['Barra','Seco'] from inventarios where id = (select i from iv)), 'añade sin repetir');
select pg_temp.falla($$select inventario_anadir_areas((select i from iv), array['Otra'])$$, 'un área que no existe no');
select pg_temp.como('00000000-0000-0000-0000-00000000000d');
select pg_temp.falla($$select inventario_anadir_areas((select i from iv), array['Neveras'])$$, 'sin permiso no');
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
select inventario_anadir_areas((select i from iv), array['Neveras']);
select pg_temp.espera((select tipo = 'completo' and areas is null from inventarios where id = (select i from iv)), 'con todas, completo');
select pg_temp.espera((select cantidad from inventario_lineas where inventario_id = (select i from iv)) = 2, 'lo contado no cambia');
select inventario_estado((select i from iv), 'cerrado');
select pg_temp.falla($$select inventario_anadir_areas((select i from iv), array['Barra'])$$, 'cerrado no se cambia');
rollback;
