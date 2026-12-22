-- v25: personas del local y supervisor con almacén
begin;
\i tests/sql/_datos.sql
insert into almacenes(id,nombre) values ('c0000000-0000-0000-0000-000000000001','AlmacenAero');
insert into almacen_usuarios(user_id,almacen_id) values ('00000000-0000-0000-0000-00000000000b','c0000000-0000-0000-0000-000000000001');
insert into enlaces(restaurante_id,tipo,almacen_id,estado) values ('11111111-0000-0000-0000-000000000001','almacen','c0000000-0000-0000-0000-000000000001','aceptado'),('11111111-0000-0000-0000-000000000002','almacen','c0000000-0000-0000-0000-000000000001','aceptado');
insert into auth.users(id,email,raw_user_meta_data) values ('00000000-0000-0000-0000-00000000000e',email_de_usuario('jefa'),'{"usuario":"jefa"}');
update auth.users set raw_app_meta_data = raw_user_meta_data where raw_app_meta_data is null;
-- El maestro la hace supervisora de Bar Uno y del almacén, sin códigos
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select admin_editar_usuario('jefa','supervisor',array['11111111-0000-0000-0000-000000000001'::uuid],'{"sync":true}','AlmacenAero');
select pg_temp.espera((select tipo='supervisor' and almacen='AlmacenAero' and restaurantes=array['Bar Uno'] from admin_usuarios() where usuario='jefa'), 'supervisora con almacén');
select pg_temp.falla($$select admin_editar_usuario('jefa','supervisor','{}','{"sync":true}','Nada')$$, 'almacén que no existe');
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
select pg_temp.espera(mi_rol()->>'tipo'='supervisor' and mi_rol()->>'almacen_extra'='AlmacenAero' and json_array_length(mi_rol()->'accesos')=1, 'su rol');
select pg_temp.espera(permiso('11111111-0000-0000-0000-000000000001','catalogo') and permiso('11111111-0000-0000-0000-000000000001','almacen'), 'en su restaurante: todo y almacén');
select pg_temp.espera(permiso('11111111-0000-0000-0000-000000000002','almacen') and not permiso('11111111-0000-0000-0000-000000000002','catalogo') and not permiso('11111111-0000-0000-0000-000000000002','bitacora'), 'en el otro, solo como almacén');
select pg_temp.espera(almacen_ubicacion('11111111-0000-0000-0000-000000000002') is not null, 'cuenta en el almacén');
select pg_temp.espera(bitacora_permiso('c0000000-0000-0000-0000-000000000001','bitacora_gestion'), 'gestiona la bitácora del almacén');
-- Un cambio desde una web antigua (sin sync) no le quita nada
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select admin_editar_usuario('jefa','supervisor');
select pg_temp.espera((select almacen='AlmacenAero' and restaurantes=array['Bar Uno'] from admin_usuarios() where usuario='jefa'), 'web antigua: se queda igual');
-- Cambiar restaurantes y quitar el almacén
select admin_editar_usuario('jefa','supervisor',array['11111111-0000-0000-0000-000000000002'::uuid],'{"sync":true}',null);
select pg_temp.espera((select almacen is null and restaurantes=array['Bar Dos'] from admin_usuarios() where usuario='jefa'), 'cambia restaurantes y quita almacén');
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
select pg_temp.espera(not permiso('11111111-0000-0000-0000-000000000001','ver') and not permiso('11111111-0000-0000-0000-000000000002','almacen'), 'pierde lo que no toca');
-- Otro igual
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select admin_crear_usuario('jefa2','clave-de-prueba','supervisor',array['11111111-0000-0000-0000-000000000001'::uuid,'11111111-0000-0000-0000-000000000002'::uuid],'{"sync":true}','AlmacenAero') is not null;
select pg_temp.espera((select tipo='supervisor' and almacen='AlmacenAero' and restaurantes=array['Bar Dos','Bar Uno'] from admin_usuarios() where usuario='jefa2'), 'crear otro con lo mismo');
select admin_editar_usuario('jefa2','restaurante',array['11111111-0000-0000-0000-000000000001'::uuid],'{"bitacora_gestion":true}');
select pg_temp.espera((select count(*)=0 from supervisor_almacen), 'al cambiar de tipo pierde el almacén');
-- Personas: las pone el gerente, las ve todo el local
select pg_temp.como((select id::text from auth.users where raw_user_meta_data->>'usuario'='jefa2'));
set local role authenticated;
insert into personas(restaurante_id,nombre) values ('11111111-0000-0000-0000-000000000001','Laura'),('11111111-0000-0000-0000-000000000001','Marc');
select pg_temp.falla($$insert into personas(restaurante_id,nombre) values ('11111111-0000-0000-0000-000000000001',' laura')$$, 'sin repetir');
select pg_temp.falla($$insert into personas(restaurante_id,nombre) values ('11111111-0000-0000-0000-000000000002','X')$$, 'no en otro local');
update personas set activo=false where nombre='Marc';
reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
set local role authenticated;
select pg_temp.espera((select count(*)=1 from personas where activo), 'el equipo ve la lista');
select pg_temp.falla($$insert into personas(restaurante_id,nombre) values ('11111111-0000-0000-0000-000000000001','Nuevo')$$, 'el equipo no añade');
update personas set activo=false;
reset role;
select pg_temp.espera((select count(*)=1 from personas where activo), 'ni quita');
rollback;
