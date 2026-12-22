-- v10: alta de restaurantes con aprobación y gestión de usuarios por el supervisor
begin;
\i tests/sql/_datos.sql
-- 1. Alta pública (sin sesión)
select pg_temp.como('');
select pg_temp.falla($$select alta_solicitar('Bar Nuevo', 'no-es-correo', 'clave-larga-1')$$, 'correo no válido');
select pg_temp.falla($$select alta_solicitar('Bar Nuevo', 'nuevo@ejemplo.test', 'corta')$$, 'contraseña corta');
select pg_temp.falla($$select alta_solicitar('Bar Nuevo', 'nuevo@ejemplo.test', 'clave-larga-1', 'javascript:alert(1)')$$, 'logo que no es imagen');
insert into auth.users(id,email) values ('00000000-0000-0000-0000-0000000000ee','existe@ejemplo.test');
select pg_temp.espera((alta_solicitar('Bar Nuevo', 'existe@ejemplo.test', 'clave-larga-1')->>'estado') = 'pendiente' and not exists (select 1 from altas_restaurante), 'correo que ya tiene cuenta: misma respuesta y no se guarda');
create temp table al as select alta_solicitar('Bar Nuevo', 'Nuevo@Ejemplo.test', 'clave-larga-1', 'data:image/png;base64,iVBORw0KGgo=', '#7A3E9D') j;
select pg_temp.espera((select j->>'estado' from al) = 'pendiente', 'la solicitud queda pendiente');
select pg_temp.espera((alta_solicitar('Otro', 'nuevo@ejemplo.test', 'clave-larga-1')->>'estado') = 'pendiente' and (select count(*) from altas_restaurante) = 1, 'no se repite la solicitud con el mismo correo');
select pg_temp.espera((select clave_hash from altas_restaurante limit 1) like '$2%', 'la contraseña se guarda cifrada');
select pg_temp.espera(not exists (select 1 from auth.users where email = 'nuevo@ejemplo.test'), 'no se crea la cuenta hasta aprobar');
select pg_temp.espera((alta_estado('nuevo@ejemplo.test', 'clave-larga-1')->>'estado') = 'pendiente', 'con su contraseña ve que está pendiente');
select pg_temp.espera(alta_estado('nuevo@ejemplo.test', 'otra-clave') is null, 'con otra contraseña no ve nada');

-- 2. Solo el maestro aprueba
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
select pg_temp.falla($$select admin_alta_resolver((select (j->>'id')::uuid from al), true)$$, 'un restaurante no aprueba altas');
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select pg_temp.espera((select count(*) from admin_altas() where estado = 'pendiente') = 1, 'el maestro ve la solicitud');
create temp table rid as select admin_alta_resolver((select (j->>'id')::uuid from al), true) r;
select pg_temp.espera((select color from restaurantes where id = (select r from rid)) = '#7A3E9D', 'el restaurante nace con el color del logo');
select pg_temp.espera((select logo_url from restaurantes where id = (select r from rid)) like 'data:image/png%', 'y con su logo');
select pg_temp.espera((select codigo_enlace from restaurante_privado where restaurante_id = (select r from rid)) is not null, 'y con su código de enlace');
select pg_temp.espera((select count(*) from areas where restaurante_id = (select r from rid)) > 0, 'y con la estructura estándar');
select pg_temp.espera((select encrypted_password like '$2%' from auth.users where email = 'nuevo@ejemplo.test'), 'la cuenta entra con su correo y su contraseña');
select pg_temp.espera((select (a.permisos->>'personalizar')::boolean and (a.permisos->>'mermas')::boolean from accesos a join auth.users u on u.id = a.user_id where u.email = 'nuevo@ejemplo.test'), 'la cuenta del restaurante tiene todos los permisos');
select pg_temp.espera((select clave_hash from altas_restaurante where id = (select (j->>'id')::uuid from al)) is null, 'al aprobar se borra la contraseña cifrada de la solicitud');
-- Rechazo
select pg_temp.como('');
create temp table al2 as select alta_solicitar('Bar Raro', 'raro@ejemplo.test', 'clave-larga-2') j;
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select admin_alta_resolver((select (j->>'id')::uuid from al2), false, 'No es de Lagardère');
select pg_temp.como('');
select pg_temp.espera((alta_estado('raro@ejemplo.test', 'clave-larga-2')->>'motivo') = 'No es de Lagardère', 'el rechazado ve el motivo');

-- 3. Supervisor: gestiona usuarios solo de sus restaurantes
insert into auth.users(id,email,raw_user_meta_data) values ('00000000-0000-0000-0000-00000000000e','sup@x','{"usuario":"area1","tipo":"supervisor"}');
update auth.users set raw_app_meta_data = raw_user_meta_data where raw_app_meta_data is null;
insert into restaurantes(id,nombre) values ('11111111-0000-0000-0000-000000000009','Bar Nueve');
insert into almacenes(id,nombre) values ('44444444-0000-0000-0000-000000000001','A');
insert into enlaces(restaurante_id,tipo,user_id,estado) values ('11111111-0000-0000-0000-000000000001','supervisor','00000000-0000-0000-0000-00000000000e','aceptado');
select recalcular_accesos('00000000-0000-0000-0000-00000000000e');
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
select pg_temp.espera((select count(*) from sup_usuarios('11111111-0000-0000-0000-000000000001')) = 2, 've los 2 usuarios de su restaurante');
select pg_temp.falla($$select * from sup_usuarios('11111111-0000-0000-0000-000000000002')$$, 'no ve usuarios de otro restaurante');
select sup_crear_usuario('11111111-0000-0000-0000-000000000001', 'cocina3', 'prueba-larga-9', '{"pedidos":true}');
select pg_temp.espera((select count(*) from sup_usuarios('11111111-0000-0000-0000-000000000001')) = 3, 'crea un usuario en su restaurante');
select sup_editar_permisos('cocina3', '{"pedidos":true,"informes":true}');
select pg_temp.espera((select (permisos->>'informes')::boolean and not coalesce((permisos->>'mermas')::boolean, false) from sup_usuarios('11111111-0000-0000-0000-000000000001') where usuario = 'cocina3'), 'cambia los permisos de cocina3');
select pg_temp.falla($$select sup_editar_permisos('AlmacenAero', '{"pedidos":true}')$$, 'no toca al almacén');
select pg_temp.falla($$select sup_cambiar_clave('maestro', 'prueba-larga-9')$$, 'no toca al maestro');
select pg_temp.falla($$select sup_crear_usuario('11111111-0000-0000-0000-000000000002', 'otro', 'prueba-larga-9', '{}')$$, 'no crea usuarios en otro restaurante');
select sup_cambiar_clave('cocina3', 'clave-nueva');
select sup_bloquear('cocina3', true);
select pg_temp.espera((select bloqueado from sup_usuarios('11111111-0000-0000-0000-000000000001') where usuario = 'cocina3'), 'bloquea a un usuario de su restaurante');
-- Un usuario de otro restaurante (Bar Dos) no se puede tocar
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select admin_crear_usuario('dos1', 'prueba-larga-9', 'restaurante', array['11111111-0000-0000-0000-000000000002'::uuid], '{"pedidos":true}', null);
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
select pg_temp.falla($$select sup_bloquear('dos1', true)$$, 'no bloquea usuarios de otro restaurante');
select pg_temp.espera((select count(*) from admin_registro where por is not null and accion = 'crear' and usuario = 'cocina3') = 1, 'queda en el historial de administración');
rollback;
