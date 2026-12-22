-- v24: bitácora del almacén y varios locales
begin;
\i tests/sql/_datos.sql
insert into almacenes(id,nombre) values ('c0000000-0000-0000-0000-000000000001','AlmacenAero');
insert into almacen_usuarios(user_id,almacen_id) values ('00000000-0000-0000-0000-00000000000b','c0000000-0000-0000-0000-000000000001');
select pg_temp.espera((select count(*)=3 from bitacora_locales), 'restaurantes y almacén son locales');
update accesos set permisos = permisos || '{"bitacora":true}' where user_id = '00000000-0000-0000-0000-00000000000c';
-- El maestro la crea en todos a la vez
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
set local role authenticated;
select pg_temp.espera((select json_array_length(bitacora_locales_ver())=3), 'el maestro ve los tres');
insert into bitacora_plantillas(restaurante_id,turno,texto,grupo) select (x->>'id')::uuid,'apertura','Extintores','d0000000-0000-0000-0000-000000000001' from json_array_elements(bitacora_locales_ver()) x;
insert into bitacora_eventos(restaurante_id,fecha,tipo,titulo,grupo) select (x->>'id')::uuid,bitacora_hoy(),'auditoria','General','d0000000-0000-0000-0000-000000000002' from json_array_elements(bitacora_locales_ver()) x;
reset role;
-- El almacén: ve y marca la suya, no la gestiona ni ve las de los restaurantes
select pg_temp.como('00000000-0000-0000-0000-00000000000b');
set local role authenticated;
select pg_temp.espera((select bitacora_locales_ver()->0->>'nombre'='AlmacenAero' and not (bitacora_locales_ver()->0->>'gestion')::boolean and json_array_length(bitacora_locales_ver())=1), 'el almacén solo ve la suya');
select pg_temp.espera(bitacora_dia('c0000000-0000-0000-0000-000000000001')::jsonb->'tareas'->0->>'texto'='Extintores', 'le salen sus tareas');
select pg_temp.espera(bitacora_marcar('tarea',(select id from bitacora_tareas),true)->>'hecha_por'='AlmacenAero', 'las marca');
insert into bitacora_notas(restaurante_id,turno,tipo,texto) values ('c0000000-0000-0000-0000-000000000001','cierre','averia','Transpaleta');
select pg_temp.falla($$select bitacora_dia('11111111-0000-0000-0000-000000000001')$$, 'no la de un restaurante');
select pg_temp.falla($$insert into bitacora_tareas(restaurante_id,fecha,turno,texto) values ('c0000000-0000-0000-0000-000000000001',bitacora_hoy(),'cierre','x')$$, 'no pone tareas');
select pg_temp.espera((bitacora_cerrar_turno('c0000000-0000-0000-0000-000000000001',bitacora_hoy(),'cierre')->>'sin_hacer')::int=0, 'cierra su turno');
reset role;
select pg_temp.espera((select count(*)=1 from log_push where t='Avería · AlmacenAero'), 'la avería del almacén avisa');
-- El restaurante no ve la del almacén
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
set local role authenticated;
select pg_temp.espera((select json_array_length(bitacora_locales_ver())=1) and (select count(*)=1 from bitacora_eventos), 'el restaurante solo ve lo suyo');
select pg_temp.falla($$select bitacora_dia('c0000000-0000-0000-0000-000000000001')$$, 'ni la del almacén');
reset role;
-- Un gerente no puede tocar otros locales aunque sea del mismo grupo
update accesos set permisos = permisos || '{"bitacora_gestion":true}' where user_id = '00000000-0000-0000-0000-00000000000c';
set local role authenticated;
update bitacora_eventos set titulo='Cambiado' where grupo='d0000000-0000-0000-0000-000000000002';
select pg_temp.falla($$insert into bitacora_eventos(restaurante_id,fecha,titulo) values ('11111111-0000-0000-0000-000000000002',bitacora_hoy(),'x')$$, 'no crea en otro local');
reset role;
select pg_temp.espera((select count(*)=1 from bitacora_eventos where titulo='Cambiado'), 'solo cambia el suyo');
-- El maestro lo borra en todos
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
delete from bitacora_eventos where grupo='d0000000-0000-0000-0000-000000000002';
select pg_temp.espera((select count(*)=0 from bitacora_eventos), 'borrar en todos');
-- Inventario del almacén: marca el evento de su bitácora
select pg_temp.como('00000000-0000-0000-0000-00000000000b');
create temp table u as select almacen_ubicacion('11111111-0000-0000-0000-000000000001') id;
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
insert into bitacora_eventos(restaurante_id,fecha,tipo,titulo,ubicacion_id) select 'c0000000-0000-0000-0000-000000000001',bitacora_hoy(),'inventario','Almacén de Bar Uno',id from u;
select pg_temp.como('00000000-0000-0000-0000-00000000000b');
create temp table iv as select inventario_abrir((select id from u)) i;
select inventario_contar((select i from iv), articulo_de('Pan'), 2);
select inventario_estado((select i from iv),'cerrado');
select pg_temp.espera((select hecha_at is not null from bitacora_eventos), 'el inventario del almacén marca su evento');
delete from almacenes where id='c0000000-0000-0000-0000-000000000001';
select pg_temp.espera((select count(*)=0 from bitacora_eventos), 'sin almacén, sin bitácora');
rollback;
