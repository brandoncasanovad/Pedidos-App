-- v14: traspasos desde los restaurantes (enlace automático por almacén, recepción)
begin;
\i tests/sql/_datos.sql
-- Almacén con enlaces aceptados a Bar Uno y Bar Dos; Bar Tres fuera
insert into almacenes(id,nombre) values ('aaaaaaaa-0000-0000-0000-000000000001','Almacén Central');
insert into restaurantes(id,nombre) values ('11111111-0000-0000-0000-000000000003','Bar Tres');
insert into enlaces(restaurante_id,tipo,almacen_id,estado) values
 ('11111111-0000-0000-0000-000000000001','almacen','aaaaaaaa-0000-0000-0000-000000000001','aceptado'),
 ('11111111-0000-0000-0000-000000000002','almacen','aaaaaaaa-0000-0000-0000-000000000001','aceptado');
create temp table al as select articulo_de('Limones') id, articulo_de('Pan') pan;
update articulos set id_sap = '100200' where id = (select id from al);
-- barra1 (c) con traspasos; sala2 (d) solo pedidos (en Bar Uno)
update accesos set permisos = permisos || '{"traspasos":true}' where user_id = '00000000-0000-0000-0000-00000000000c';
-- e = usuario de Bar Dos que recibe (pedidos)
insert into auth.users(id,email,raw_user_meta_data) values ('00000000-0000-0000-0000-00000000000e','dos@x','{"usuario":"bardos"}');
update auth.users set raw_app_meta_data = raw_user_meta_data where raw_app_meta_data is null;
insert into accesos(user_id,restaurante_id,tipo,permisos) values ('00000000-0000-0000-0000-00000000000e','11111111-0000-0000-0000-000000000002','restaurante','{"pedidos":true}');

select pg_temp.como('00000000-0000-0000-0000-00000000000c');
select pg_temp.espera(permiso('11111111-0000-0000-0000-000000000001','traspasos'), 'barra1 tiene traspasos');
select pg_temp.espera((select json_array_length(traspaso_destinos('11111111-0000-0000-0000-000000000001'))) = 1, 'destinos: solo Bar Dos (comparte almacén); Bar Tres no');
select pg_temp.espera((traspaso_destinos('11111111-0000-0000-0000-000000000001')->0->>'nombre') = 'Bar Dos', 'el destino es Bar Dos');
select pg_temp.falla($$select traspaso_crear(jsonb_build_object('desde','restaurante','origen','11111111-0000-0000-0000-000000000001','destino','11111111-0000-0000-0000-000000000003','lineas',jsonb_build_array(jsonb_build_object('articulo_id',(select id from al),'cantidad',1))))$$, 'a otro almacén no');
select pg_temp.falla($$select traspaso_crear(jsonb_build_object('desde','restaurante','origen','11111111-0000-0000-0000-000000000002','destino','11111111-0000-0000-0000-000000000001','lineas',jsonb_build_array(jsonb_build_object('articulo_id',(select id from al),'cantidad',1))))$$, 'no puede enviar lo de otro restaurante');
select pg_temp.falla($$select traspaso_crear(jsonb_build_object('origen','11111111-0000-0000-0000-000000000001','destino','11111111-0000-0000-0000-000000000002','lineas',jsonb_build_array(jsonb_build_object('articulo_id',(select id from al),'cantidad',1))))$$, 'el restaurante no usa el modo almacén');
create temp table t1 as select traspaso_crear(jsonb_build_object('desde','restaurante','origen','11111111-0000-0000-0000-000000000001','destino','11111111-0000-0000-0000-000000000002','persona','Laura',
  'lineas',jsonb_build_array(jsonb_build_object('articulo_id',(select id from al),'cantidad',3,'formato','Caja')))) j;
select pg_temp.espera((select iniciado_por||'/'||estado||'/'||creado_por from traspasos) = 'restaurante/enviado/Laura', 'queda enviado, iniciado por el restaurante, con la persona');
select pg_temp.espera((select count(*) from log_push where t like 'Traspaso de Bar Uno%') = 1, 'avisa al restaurante que recibe');
-- sala2 sin traspasos: no puede
select pg_temp.como('00000000-0000-0000-0000-00000000000d');
select pg_temp.espera(not permiso('11111111-0000-0000-0000-000000000001','traspasos'), 'solo pedidos: sin traspasos');
-- Bar Dos lo ve y lo recibe con incidencia
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
set local role authenticated;
select pg_temp.espera((select count(*) from traspasos) = 1 and (select count(*) from traspaso_lineas) = 1, 'el que recibe ve el traspaso');
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
create temp table r as select traspaso_recibir(((select j from t1)->>'id')::uuid, jsonb_build_array(jsonb_build_object('id',(select id from traspaso_lineas),'recibido',2)), 'Faltó una caja', 'Marta') j;
select pg_temp.espera((select j->>'estado' from r) = 'incidencias' and (select recibido from traspaso_lineas) = 2, 'recepción con incidencia');
select pg_temp.espera((select recibido_por||'/'||nota_recepcion from traspasos) = 'Marta/Faltó una caja', 'guarda quién y la nota');
select pg_temp.falla($$select traspaso_recibir((select id from traspasos), '[]'::jsonb, null, null)$$, 'no se recibe dos veces');
-- El origen ya no puede anularlo; sí exportarlo
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
select pg_temp.falla($$select traspaso_anular((select id from traspasos), null)$$, 'recibido: no se anula');
select traspaso_exportado((select id from traspasos));
select pg_temp.espera((select exportado_at is not null from traspasos), 'el origen descarga su Excel');
-- Un segundo traspaso sin recibir sí se anula; el destino no lo puede anular
create temp table t2 as select traspaso_crear(jsonb_build_object('desde','restaurante','origen','11111111-0000-0000-0000-000000000001','destino','11111111-0000-0000-0000-000000000002','lineas',jsonb_build_array(jsonb_build_object('articulo_id',(select id from al),'cantidad',1)))) j;
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
select pg_temp.falla($$select traspaso_anular(((select j from t2)->>'id')::uuid, null)$$, 'el que recibe no anula');
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
select traspaso_anular(((select j from t2)->>'id')::uuid, 'Me equivoqué');
-- Sin enlace aceptado, deja de poder
update enlaces set estado = 'quitado' where restaurante_id = '11111111-0000-0000-0000-000000000002';
select pg_temp.espera((select json_array_length(traspaso_destinos('11111111-0000-0000-0000-000000000001'))) = 0, 'sin enlace con el almacén, no hay destinos');
-- El almacén sigue haciendo los suyos (sin recepción)
update enlaces set estado = 'aceptado' where restaurante_id = '11111111-0000-0000-0000-000000000002';
select pg_temp.como('00000000-0000-0000-0000-00000000000b');
create temp table t3 as select traspaso_crear(jsonb_build_object('origen','11111111-0000-0000-0000-000000000001','destino','11111111-0000-0000-0000-000000000002','lineas',jsonb_build_array(jsonb_build_object('articulo_id',(select id from al),'cantidad',1)))) j;
select pg_temp.espera((select iniciado_por||coalesce(estado,'-') from traspasos where id = ((select j from t3)->>'id')::uuid) = 'almacen-', 'los del almacén siguen sin recepción');
-- Permiso «traspasos» al guardar accesos
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select admin_guardar_accesos('00000000-0000-0000-0000-00000000000d','restaurante',array['11111111-0000-0000-0000-000000000001'::uuid],'{"pedidos":true,"traspasos":true}',null);
select pg_temp.espera((select (permisos->>'traspasos')::boolean from accesos where user_id = '00000000-0000-0000-0000-00000000000d'), 'el permiso traspasos se guarda');
rollback;
