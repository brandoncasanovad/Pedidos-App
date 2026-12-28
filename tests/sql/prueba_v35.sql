-- v35 · Funciones cerradas y ajustes sin PIN
begin;
\i tests/sql/_datos.sql
select pg_temp.espera(not exists (
  select 1 from pg_proc p where p.pronamespace='public'::regnamespace
     and p.proname in ('admin_asignar_dueno','admin_asignar_maestro','admin_quitar_maestro','articulos_importar','mermas_exportadas','mi_restaurante','almacen_de','es_almacen_de','es_maestro_de','comprobar_pin','tiene_pin')
     and (has_function_privilege('authenticated',p.oid,'execute') or has_function_privilege('anon',p.oid,'execute'))), 'las funciones que la web no llama están cerradas');
select pg_temp.espera((select bool_and(has_function_privilege('authenticated',p.oid,'execute')) from pg_proc p where p.pronamespace='public'::regnamespace
     and p.proname in ('permiso','puede_acceder','bitacora_permiso','es_superadmin','es_de_la_plataforma','ve_traspaso','puede_foto','puede_foto_merma','yo','nombre_usuario','guardar_ajustes')), 'las que usan las reglas siguen abiertas');
select pg_temp.espera(not exists (select 1 from information_schema.role_table_grants where table_schema='public' and grantee in ('anon','authenticated') and privilege_type in ('TRUNCATE','REFERENCES','TRIGGER')), 'nadie puede vaciar tablas');

update accesos set permisos = permisos || '{"personalizar":true}' where user_id='00000000-0000-0000-0000-00000000000c';
insert into restaurante_privado(restaurante_id,pin_admin) values ('11111111-0000-0000-0000-000000000001',null) on conflict (restaurante_id) do update set pin_admin=null;
set local role authenticated;
-- Con permiso, guarda su restaurante y no el de otro
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
select pg_temp.espera((guardar_ajustes('11111111-0000-0000-0000-000000000001','','Bar Uno Nuevo','#111111',null,'{"almacen":true}','1234')).nombre='Bar Uno Nuevo','con permiso guarda');
select pg_temp.falla($$select guardar_ajustes('11111111-0000-0000-0000-000000000002','','Ajeno',null,null,null)$$,'no guarda el de otro restaurante');
-- Sin permiso, ni con sesión ni sin ella
select pg_temp.como('00000000-0000-0000-0000-00000000000d');
select pg_temp.falla($$select guardar_ajustes('11111111-0000-0000-0000-000000000001','1234','X',null,null,null)$$,'sin permiso no guarda');
select pg_temp.como('');
select pg_temp.falla($$select guardar_ajustes('11111111-0000-0000-0000-000000000001','','X',null,null,null)$$,'sin sesión no guarda');
-- El maestro sí
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select pg_temp.espera((guardar_ajustes('11111111-0000-0000-0000-000000000002','','Bar Dos Nuevo',null,null,null)).nombre='Bar Dos Nuevo','el maestro guarda');
reset role;
select pg_temp.espera((select pin_admin is null from restaurante_privado where restaurante_id='11111111-0000-0000-0000-000000000001'),'no se guarda ningún PIN');
rollback;
