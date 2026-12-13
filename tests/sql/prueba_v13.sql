-- v13: el almacén registra mermas, hace inventarios y traspasa entre restaurantes
begin;
\i tests/sql/_datos.sql
-- Áreas del surtido y un artículo con ID SAP en los dos restaurantes
update productos set area = 'Fruta' where nombre ilike 'limones%';
update productos set area = 'Panadería' where nombre = 'Pan';
create temp table al as select articulo_de('Limones') id, articulo_de('Pan') pan;
update articulos set id_sap = '100200' where id = (select id from al);
select pg_temp.espera((select count(distinct articulo_id) from productos where nombre ilike 'limones%') = 1, 'los limones de los dos restaurantes son el mismo artículo');

-- ===== Permisos =====
select pg_temp.como('00000000-0000-0000-0000-00000000000b');   -- AlmacenAero
select pg_temp.espera(permiso('11111111-0000-0000-0000-000000000001', 'mermas'), 'el almacén puede mermas en sus restaurantes');
select pg_temp.espera(permiso('11111111-0000-0000-0000-000000000001', 'inventarios'), 'el almacén puede inventarios');
select pg_temp.espera(permiso('11111111-0000-0000-0000-000000000002', 'traspasos'), 'el almacén puede traspasos');
select pg_temp.espera(not permiso('11111111-0000-0000-0000-000000000001', 'catalogo'), 'el almacén sigue sin catálogo');
select pg_temp.como('00000000-0000-0000-0000-00000000000c');   -- barra1 (restaurante)
select pg_temp.espera(not permiso('11111111-0000-0000-0000-000000000001', 'traspasos'), 'un usuario de restaurante no hace traspasos');
select pg_temp.como('00000000-0000-0000-0000-00000000000d');   -- sala2, solo pedidos
select pg_temp.espera(not permiso('11111111-0000-0000-0000-000000000001', 'mermas'), 'solo pedidos: sin mermas');

-- ===== Mermas: la libreta del almacén va aparte de la del restaurante =====
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
select merma_registrar(jsonb_build_object('restaurante_id','11111111-0000-0000-0000-000000000001','nombre','Limones','cantidad',2,'formato','Caja','motivo','01','zona','SALA','persona','Laura'));
select pg_temp.falla($$select jornada_actual('11111111-0000-0000-0000-000000000001', true)$$, 'el restaurante no abre la libreta del almacén');
select pg_temp.falla($$select merma_registrar(jsonb_build_object('restaurante_id','11111111-0000-0000-0000-000000000001','nombre','Pan','cantidad',1,'motivo','02','almacen',true))$$, 'el restaurante no anota como almacén');
select pg_temp.como('00000000-0000-0000-0000-00000000000b');
create temp table m1 as select merma_registrar(jsonb_build_object('restaurante_id','11111111-0000-0000-0000-000000000001','nombre','Limones','cantidad',3,'formato','Caja','motivo','01','almacen',true)) j;
select merma_registrar(jsonb_build_object('restaurante_id','11111111-0000-0000-0000-000000000001','nombre','Limones','cantidad',1,'formato','Caja','motivo','01','almacen',true));
select pg_temp.espera((select count(*) from mermas_jornadas where restaurante_id = '11111111-0000-0000-0000-000000000001' and estado = 'abierta') = 2, 'dos libretas abiertas: la del restaurante y la del almacén');
select pg_temp.espera((jornada_actual('11111111-0000-0000-0000-000000000001', true)->>'del_almacen')::boolean, 'jornada_actual del almacén');
select pg_temp.espera(not (jornada_actual('11111111-0000-0000-0000-000000000001')->>'del_almacen')::boolean, 'jornada_actual normal sigue siendo la del restaurante');
select pg_temp.espera((select cantidad from mermas where id = ((select j from m1)->>'id')::uuid) = 4, 'en la libreta del almacén lo mismo se suma');
select pg_temp.espera((select area from mermas where id = ((select j from m1)->>'id')::uuid) = 'Fruta', 'la merma del almacén lleva el área del surtido');
select pg_temp.espera((select cantidad from mermas m join mermas_jornadas j on j.id = m.jornada_id where not j.del_almacen and m.restaurante_id = '11111111-0000-0000-0000-000000000001') = 2, 'la libreta del restaurante no cambia');
select pg_temp.espera((select count(*) from mermas_jornadas where del_almacen and restaurante_id = '11111111-0000-0000-0000-000000000002') = 0, 'cada restaurante tiene su libreta del almacén');
-- Cerrar la del almacén no cierra la del restaurante
select jornada_cerrar((jornada_actual('11111111-0000-0000-0000-000000000001', true)->>'id')::uuid, null);
select pg_temp.espera((select count(*) from mermas_jornadas where restaurante_id = '11111111-0000-0000-0000-000000000001' and estado = 'abierta' and not del_almacen) = 1, 'la del restaurante sigue abierta');
select pg_temp.espera(jornada_enviada((jornada_actual('11111111-0000-0000-0000-000000000001', true)->>'id')::uuid) = 1, 'la del almacén se envía');

-- ===== Inventario del almacén =====
create temp table u as select almacen_ubicacion('11111111-0000-0000-0000-000000000001') id;
select pg_temp.espera((select del_almacen from ubicaciones where id = (select id from u)), 'ubicación del almacén');
select pg_temp.espera((select string_agg(area, ',' order by area) from ubicacion_articulos where ubicacion_id = (select id from u)) = 'Fruta,Panadería', 'artículos y áreas del surtido de pedidos');
select pg_temp.espera(almacen_ubicacion('11111111-0000-0000-0000-000000000001') = (select id from u), 'siempre la misma ubicación');
update productos set activo = false where nombre = 'Pan';
select almacen_ubicacion('11111111-0000-0000-0000-000000000001');
select pg_temp.espera((select count(*) from ubicacion_articulos where ubicacion_id = (select id from u)) = 1, 'si sale del surtido, sale del inventario del almacén');
update productos set activo = true where nombre = 'Pan';
create temp table iv as select inventario_abrir((select id from u), 'completo', null) i;
select inventario_contar((select i from iv), articulo_de('Limones'), 5, 'Caja', 10, false, null);
select pg_temp.espera((select area from inventario_lineas where inventario_id = (select i from iv)) = 'Fruta', 'el recuento lleva el área');
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
select pg_temp.falla($$select almacen_ubicacion('11111111-0000-0000-0000-000000000001')$$, 'el restaurante no crea la ubicación del almacén');

-- ===== Traspasos =====
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
select pg_temp.falla($$select traspaso_crear(jsonb_build_object('origen','11111111-0000-0000-0000-000000000001','destino','11111111-0000-0000-0000-000000000002','lineas',jsonb_build_array(jsonb_build_object('articulo_id',articulo_de('Limones'),'cantidad',1))))$$, 'el restaurante no hace traspasos');
select pg_temp.como('00000000-0000-0000-0000-00000000000b');
select pg_temp.falla($$select traspaso_crear(jsonb_build_object('origen','11111111-0000-0000-0000-000000000001','destino','11111111-0000-0000-0000-000000000001','lineas',jsonb_build_array(jsonb_build_object('articulo_id',articulo_de('Limones'),'cantidad',1))))$$, 'De y A no pueden ser el mismo');
select pg_temp.falla($$select traspaso_crear(jsonb_build_object('origen','11111111-0000-0000-0000-000000000001','destino','11111111-0000-0000-0000-000000000002','lineas',jsonb_build_array(jsonb_build_object('articulo_id',articulo_de('Pan'),'cantidad',1))))$$, 'sin ID SAP no se traspasa');
create temp table t1 as select traspaso_crear(jsonb_build_object('origen','11111111-0000-0000-0000-000000000001','destino','11111111-0000-0000-0000-000000000002',
  'cliente_id','99999999-0000-0000-0000-000000000001','nota','Para el fin de semana',
  'lineas',jsonb_build_array(jsonb_build_object('articulo_id',articulo_de('Limones'),'cantidad',2,'formato','Caja','factor',10,'formato_sap','CJ')))) j;
select pg_temp.espera(((select j from t1)->>'lineas')::int = 1 and ((select j from t1)->>'fuera_de_surtido')::int = 0, 'traspaso creado; el destino tiene los limones');
select pg_temp.espera((select origen_nombre||'→'||destino_nombre||' '||coalesce(centro_origen,'') from traspasos) = 'Bar Uno→Bar Dos C100', 'guarda De → A y el centro SAP');
select pg_temp.espera((select id_sap||' '||area||' '||formato_sap||' '||cantidad from traspaso_lineas) = '100200 Fruta CJ 2', 'línea con ID SAP, área y formato SAP');
select pg_temp.espera(((traspaso_crear(jsonb_build_object('origen','11111111-0000-0000-0000-000000000001','destino','11111111-0000-0000-0000-000000000002','cliente_id','99999999-0000-0000-0000-000000000001','lineas','[]'::jsonb)))->>'repetido')::boolean, 'un reenvío no crea otro traspaso');
-- Artículo que el destino no tiene: avisa (no bloquea)
update articulos set id_sap = '100300' where id = (select pan from al);
create temp table t2 as select traspaso_crear(jsonb_build_object('origen','11111111-0000-0000-0000-000000000001','destino','11111111-0000-0000-0000-000000000002','lineas',jsonb_build_array(jsonb_build_object('articulo_id',articulo_de('Pan'),'cantidad',3)))) j;
select pg_temp.espera(((select j from t2)->>'fuera_de_surtido')::int = 1, 'avisa de lo que el destino no tiene');
-- No traspasable
select pg_temp.falla($$select articulo_traspasable(articulo_de('Pan'), false)$$, 'solo el maestro marca no traspasable');
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select articulo_traspasable(articulo_de('Pan'), false);
select pg_temp.como('00000000-0000-0000-0000-00000000000b');
select pg_temp.falla($$select traspaso_crear(jsonb_build_object('origen','11111111-0000-0000-0000-000000000001','destino','11111111-0000-0000-0000-000000000002','lineas',jsonb_build_array(jsonb_build_object('articulo_id',articulo_de('Pan'),'cantidad',1))))$$, 'no traspasable se bloquea');
-- Anular y exportar
select traspaso_exportado(((select j from t1)->>'id')::uuid);
select traspaso_anular(((select j from t2)->>'id')::uuid, 'Error');
select pg_temp.espera((select count(*) from traspasos where exportado_at is not null) = 1 and (select count(*) from traspasos where anulado_at is not null) = 1, 'exportar y anular');
-- Quién los ve: el almacén sí; un usuario solo de pedidos no
select pg_temp.como('00000000-0000-0000-0000-00000000000d');
set local role authenticated;
select pg_temp.espera((select count(*) from traspasos) = 0, 'un usuario solo de pedidos no ve traspasos');
reset role;
rollback;
