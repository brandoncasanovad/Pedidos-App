-- v23: bitácora
begin;
\i tests/sql/_datos.sql
\set r1 '11111111-0000-0000-0000-000000000001'
\set r2 '11111111-0000-0000-0000-000000000002'
update accesos set permisos = permisos || '{"bitacora":true}' where user_id = '00000000-0000-0000-0000-00000000000c';
insert into auth.users(id,email,raw_user_meta_data) values ('00000000-0000-0000-0000-00000000000e','g@x','{"usuario":"gerente1"}');
update auth.users set raw_app_meta_data = raw_user_meta_data where raw_app_meta_data is null;
insert into accesos(user_id,restaurante_id,tipo,permisos) values ('00000000-0000-0000-0000-00000000000e',:'r1','restaurante','{"bitacora":true,"bitacora_gestion":true}');
grant usage on schema public to authenticated;
-- El gerente pone las predeterminadas
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
set local role authenticated;
insert into bitacora_plantillas(id,restaurante_id,turno,texto) values ('a0000000-0000-0000-0000-000000000001',:'r1','apertura','Temperaturas');
insert into bitacora_plantillas(id,restaurante_id,turno,texto,dias) values ('a0000000-0000-0000-0000-000000000002',:'r1','cierre','Otro día',array[1 + (extract(isodow from bitacora_hoy())::int % 7)]);
select pg_temp.falla($$insert into bitacora_plantillas(restaurante_id,turno,texto) values ('11111111-0000-0000-0000-000000000002','cierre','x')$$, 'no en otro restaurante');
reset role;
-- El equipo: no toca las predeterminadas, pero ve y marca
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
set local role authenticated;
select pg_temp.falla($$insert into bitacora_plantillas(restaurante_id,turno,texto) values ('11111111-0000-0000-0000-000000000001','cierre','x')$$, 'el equipo no pone predeterminadas');
select pg_temp.falla($$insert into bitacora_tareas(restaurante_id,fecha,turno,texto) values ('11111111-0000-0000-0000-000000000001',bitacora_hoy(),'cierre','x')$$, 'el equipo no pone tareas');
create temp table d as select bitacora_dia(:'r1')::jsonb j;
select bitacora_dia(:'r1') is not null;
select pg_temp.espera((select jsonb_array_length(j->'tareas')=1 and j->'tareas'->0->>'texto'='Temperaturas' from d), 'sale sola la de hoy y no la de otro día');
select pg_temp.espera((select count(*)=1 from bitacora_tareas where fecha=bitacora_hoy()), 'abrir dos veces no la repite');
select pg_temp.espera(bitacora_marcar('tarea',(select id from bitacora_tareas where fecha=bitacora_hoy()),true,'Ana')->>'hecha_por'='Ana', 'se marca con quién');
insert into bitacora_notas(restaurante_id,turno,tipo,texto,persona) values (:'r1','apertura','averia','Nevera 2 a 6 grados','Ana');
select pg_temp.falla($$insert into bitacora_notas(restaurante_id,turno,texto) values ('11111111-0000-0000-0000-000000000002','cierre','x')$$, 'no anota en otro restaurante');
reset role;
select pg_temp.espera((select count(*)=1 from log_push where t like 'Avería%'), 'la avería avisa al gerente');
-- Relevo
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
insert into bitacora_tareas(restaurante_id,fecha,turno,texto) values (:'r1',bitacora_hoy(),'apertura','Suelta');
select pg_temp.espera((select count(*)=1 from log_push where t like 'Tarea nueva%'), 'la tarea suelta avisa');
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
select pg_temp.espera((bitacora_cerrar_turno(:'r1',bitacora_hoy(),'apertura','Ana','Ojo con la nevera')->>'sin_hacer')::int=1, 'cerrar dice lo que falta');
select pg_temp.falla($$select bitacora_cerrar_turno('11111111-0000-0000-0000-000000000001',bitacora_hoy(),'apertura')$$, 'no se cierra dos veces');
select pg_temp.espera((select count(*)=1 from log_push where t like 'Turno cerrado con 1 tarea%'), 'avisa al gerente de lo que falta');
truncate d; insert into d select bitacora_dia(:'r1')::jsonb;
select pg_temp.espera((select j->'pendiente'->>'nota'='Ojo con la nevera' and jsonb_array_length(j->'pendiente'->'notas')=1 and j->'pendiente'->'sin_hacer'->>0='Suelta' from d), 'el siguiente ve el relevo');
select bitacora_leer((select id from bitacora_relevos),'Leo');
select pg_temp.espera((bitacora_dia(:'r1')->>'pendiente') is null and (select leido_por='Leo' from bitacora_relevos), 'leído');
select pg_temp.espera(jsonb_array_length(bitacora_dia(:'r1')::jsonb->'averias')=1, 'avería abierta');
select bitacora_averia((select id from bitacora_notas),true,'Leo','Cambiado el motor');
select pg_temp.espera(jsonb_array_length(bitacora_dia(:'r1')::jsonb->'averias')=0, 'avería resuelta');
-- Cambiar y quitar predeterminadas
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
insert into bitacora_plantillas(id,restaurante_id,turno,texto) values ('a0000000-0000-0000-0000-000000000003',:'r1','cierre','Basura');
select bitacora_dia(:'r1') is not null;
update bitacora_plantillas set texto='Sacar la basura' where id='a0000000-0000-0000-0000-000000000003';
select pg_temp.espera((select texto='Sacar la basura' from bitacora_tareas where plantilla_id='a0000000-0000-0000-0000-000000000003'), 'la de hoy se pone al día');
update bitacora_plantillas set activo=false where id in ('a0000000-0000-0000-0000-000000000003','a0000000-0000-0000-0000-000000000001');
select bitacora_dia(:'r1') is not null;
select pg_temp.espera((select count(*)=0 from bitacora_tareas where plantilla_id='a0000000-0000-0000-0000-000000000003') and (select count(*)=1 from bitacora_tareas where plantilla_id='a0000000-0000-0000-0000-000000000001'), 'al quitarla se va lo pendiente y queda lo hecho');
-- Días que nadie abrió la app
insert into bitacora_plantillas(restaurante_id,turno,texto,creado) values (:'r1','cierre','Diaria',now()-interval '30 days');
truncate d; insert into d select bitacora_dia(:'r1')::jsonb;
select pg_temp.espera((select jsonb_array_length(j->'sin_hacer')=7 from d), 'los 7 días sin abrir salen sin hacer');
-- Eventos: sus tareas las pone el gerente; el inventario cerrado marca el suyo
insert into ubicaciones(id,restaurante_id,nombre) values ('55555555-0000-0000-0000-000000000001',:'r1','Restaurant');
insert into ubicacion_articulos(ubicacion_id,articulo_id,area) select '55555555-0000-0000-0000-000000000001', articulo_id, a from productos, unnest(array['Barra','Seco']) a where nombre='Pan';
insert into bitacora_eventos(id,restaurante_id,fecha,tipo,titulo,ubicacion_id,area) values
 ('b0000000-0000-0000-0000-000000000001',:'r1',bitacora_hoy()+1,'inventario','Barra','55555555-0000-0000-0000-000000000001','Barra'),
 ('b0000000-0000-0000-0000-000000000002',:'r1',bitacora_hoy()+3,'inventario','Barra otra semana','55555555-0000-0000-0000-000000000001','Barra'),
 ('b0000000-0000-0000-0000-000000000003',:'r1',bitacora_hoy(),'inventario','Todo','55555555-0000-0000-0000-000000000001',null),
 ('b0000000-0000-0000-0000-000000000004',:'r1',bitacora_hoy(),'auditoria','Higiene',null,null);
select pg_temp.espera((select count(*)=0 from bitacora_tareas where evento_id is not null), 'crear un evento no crea tareas');
insert into bitacora_tareas(restaurante_id,fecha,turno,texto,evento_id) values (:'r1',bitacora_hoy(),'cierre','Etiquetas','b0000000-0000-0000-0000-000000000004');
select pg_temp.falla($$insert into bitacora_tareas(restaurante_id,fecha,turno,texto,evento_id) values ('11111111-0000-0000-0000-000000000002',bitacora_hoy(),'cierre','x','b0000000-0000-0000-0000-000000000004')$$, 'evento de otro restaurante no');
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
create temp table iv as select inventario_abrir('55555555-0000-0000-0000-000000000001','parcial',array['Barra']) i;
select inventario_contar((select i from iv), articulo_de('Pan'), 2, 'Unidad', 1, false, null, 'Barra');
select inventario_estado((select i from iv),'cerrado');
select pg_temp.espera((select string_agg(right(id::text,1),',' order by id) from bitacora_eventos where hecha_at is not null)='1', 'marca solo el evento de Barra más cercano');
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select inventario_estado((select i from iv),'abierto');
select pg_temp.espera((select count(*)=0 from bitacora_eventos where hecha_at is not null), 'al reabrir se desmarca');
delete from bitacora_eventos where id='b0000000-0000-0000-0000-000000000004';
select pg_temp.espera((select count(*)=0 from bitacora_tareas where texto='Etiquetas'), 'borrar el evento quita sus tareas');
-- Quien no tiene permiso, y el almacén, no ven nada
select pg_temp.como('00000000-0000-0000-0000-00000000000d');
select pg_temp.falla($$select bitacora_dia('11111111-0000-0000-0000-000000000001')$$, 'sin permiso no');
set local role authenticated;
select pg_temp.espera((select count(*)=0 from bitacora_tareas) and (select count(*)=0 from bitacora_notas), 'sin permiso no ve nada');
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000b');
select pg_temp.espera(not permiso(:'r1','bitacora'), 'el almacén no tiene bitácora');
-- Permisos al guardar el usuario
select admin_guardar_accesos('00000000-0000-0000-0000-00000000000d','restaurante',array[:'r1'::uuid],'{"bitacora_gestion":true}');
select pg_temp.espera((select (permisos->>'bitacora')::boolean and (permisos->>'bitacora_gestion')::boolean from accesos where user_id='00000000-0000-0000-0000-00000000000d'), 'gestionar incluye usarla');
rollback;
