-- v9: enlaces por código entre restaurantes, almacenes y supervisores
begin;
\i tests/sql/_datos.sql
-- e = supervisor sin restaurantes · f = otro usuario de almacén · g = responsable de r1 (personalizar)
insert into auth.users(id,email,raw_user_meta_data) values
 ('00000000-0000-0000-0000-00000000000e','sup@x','{"usuario":"area1"}'),
 ('00000000-0000-0000-0000-00000000000f','alm2@x','{"usuario":"almacen.norte"}'),
 ('00000000-0000-0000-0000-000000000010','resp@x','{"usuario":"resp1"}');
update auth.users set raw_app_meta_data = raw_user_meta_data where raw_app_meta_data is null;
select pg_temp.como('00000000-0000-0000-0000-00000000000a');   -- maestro
select admin_guardar_accesos('00000000-0000-0000-0000-00000000000e', 'supervisor', '{}', '{}', null);
select admin_guardar_accesos('00000000-0000-0000-0000-00000000000f', 'almacen', '{}', '{}', 'Almacén Norte');
select admin_guardar_accesos('00000000-0000-0000-0000-000000000010', 'restaurante', array['11111111-0000-0000-0000-000000000001'::uuid], '{"pedidos":true,"personalizar":true}', null);

-- Todos los restaurantes tienen código, con formato XXXX-XXXX
select pg_temp.espera((select count(*) from restaurante_privado where codigo_enlace ~ '^[A-Z2-9]{4}-[A-Z2-9]{4}$') = 2, 'cada restaurante tiene su código');
insert into restaurantes(id,nombre) values ('11111111-0000-0000-0000-000000000003','Bar Tres');
select pg_temp.espera((select codigo_enlace from restaurante_privado where restaurante_id = '11111111-0000-0000-0000-000000000003') is not null, 'un restaurante nuevo nace con código');

-- Quién ve el código: el responsable sí; un usuario solo de pedidos, el almacén y el supervisor sin enlace, no
select pg_temp.como('00000000-0000-0000-0000-000000000010');
create temp table cod as select enlace_codigo('11111111-0000-0000-0000-000000000001') c;
select pg_temp.espera((select c from cod) is not null, 'el responsable ve el código');
select pg_temp.como('00000000-0000-0000-0000-00000000000d');
select pg_temp.falla($$select enlace_codigo('11111111-0000-0000-0000-000000000001')$$, 'un usuario solo de pedidos no ve el código');
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
select pg_temp.falla($$select enlace_codigo('11111111-0000-0000-0000-000000000001')$$, 'el supervisor sin enlace no ve el código');
select pg_temp.espera(not permiso('11111111-0000-0000-0000-000000000001', 'ver'), 'el supervisor sin enlace no ve el restaurante');
select pg_temp.espera((mi_rol()->>'tipo') = 'supervisor', 'mi_rol dice supervisor');

-- Un restaurante no puede pedir enlace
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
select pg_temp.falla($$select enlace_solicitar((select c from cod))$$, 'un usuario de restaurante no puede enlazar');

-- Supervisor: código mal → error; código bien (con minúsculas y sin guion) → pendiente, sin acceso todavía
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
select pg_temp.espera((enlace_solicitar('ZZZZ-ZZZZ')->>'error') is not null, 'código incorrecto');
create temp table sol as select enlace_solicitar(lower(replace((select c from cod), '-', ''))) j;
select pg_temp.espera((select j->>'estado' from sol) = 'pendiente' and (select j->>'restaurante' from sol) = 'Bar Uno', 'la solicitud queda pendiente');
select pg_temp.espera(not permiso('11111111-0000-0000-0000-000000000001', 'ver'), 'pendiente: aún no ve nada');
select pg_temp.espera((select (enlace_solicitar((select c from cod)))->>'repetido') = 'true', 'pedirlo otra vez no duplica');
select pg_temp.espera(json_array_length(enlaces_ver()->'mios') = 1, 'el supervisor ve su solicitud');

-- El restaurante la ve y la acepta; un usuario sin «personalizar» no puede
select pg_temp.como('00000000-0000-0000-0000-000000000010');
select pg_temp.espera((mi_rol()->>'enlaces_pendientes')::int = 1, 'el responsable ve 1 solicitud pendiente');
select pg_temp.espera(json_array_length(enlaces_ver()->'entrantes') = 1, 'el responsable la ve en entrantes');
select pg_temp.como('00000000-0000-0000-0000-00000000000d');
select pg_temp.falla($$select enlace_responder((select (j->>'id')::uuid from sol), true)$$, 'sin «personalizar» no se acepta');
select pg_temp.como('00000000-0000-0000-0000-000000000010');
select enlace_responder((select (j->>'id')::uuid from sol), true);

-- Supervisor aceptado: ve y gestiona, pero no prepara pedidos
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
select pg_temp.espera(permiso('11111111-0000-0000-0000-000000000001', 'informes') and permiso('11111111-0000-0000-0000-000000000001', 'catalogo')
                      and permiso('11111111-0000-0000-0000-000000000001', 'mermas') and permiso('11111111-0000-0000-0000-000000000001', 'personalizar'), 'el supervisor gestiona su restaurante');
select pg_temp.espera(not permiso('11111111-0000-0000-0000-000000000001', 'almacen'), 'el supervisor no prepara pedidos');
select pg_temp.espera(not permiso('11111111-0000-0000-0000-000000000002', 'ver'), 'el supervisor no ve restaurantes no enlazados');

-- Almacén: pide, el restaurante rechaza → sin acceso; vuelve a pedir, acepta → acceso para todos sus usuarios
select pg_temp.como('00000000-0000-0000-0000-00000000000f');
create temp table sol2 as select enlace_solicitar((select c from cod)) j;
select pg_temp.como('00000000-0000-0000-0000-000000000010');
select enlace_responder((select (j->>'id')::uuid from sol2), false);
select pg_temp.como('00000000-0000-0000-0000-00000000000f');
select pg_temp.espera(not permiso('11111111-0000-0000-0000-000000000001', 'almacen'), 'rechazado: sin acceso');
drop table sol2; create temp table sol2 as select enlace_solicitar((select c from cod)) j;
select pg_temp.como('00000000-0000-0000-0000-000000000010');
select enlace_responder((select (j->>'id')::uuid from sol2), true);
select pg_temp.como('00000000-0000-0000-0000-00000000000f');
select pg_temp.espera(permiso('11111111-0000-0000-0000-000000000001', 'almacen'), 'aceptado: el almacén prepara los pedidos');
select pg_temp.espera(not permiso('11111111-0000-0000-0000-000000000001', 'informes'), 'el almacén no ve informes');
-- Un usuario nuevo del mismo almacén hereda el enlace
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select admin_crear_usuario('norte2', 'prueba-larga-9', 'almacen', '{}', '{}', 'almacén norte');
select pg_temp.espera((select count(*) from accesos a join auth.users u on u.id = a.user_id where u.raw_user_meta_data->>'usuario' = 'norte2' and a.tipo = 'almacen') = 1, 'el usuario nuevo del almacén hereda sus restaurantes');
select pg_temp.espera((select count(*) from almacenes where lower(nombre) = 'almacén norte') = 1, 'no duplica el almacén por mayúsculas');

-- Regenerar el código: el viejo deja de valer, el enlace aceptado sigue
select pg_temp.como('00000000-0000-0000-0000-000000000010');
create temp table cod2 as select enlace_regenerar('11111111-0000-0000-0000-000000000001') c;
select pg_temp.espera((select c from cod2) <> (select c from cod), 'código nuevo');
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
select pg_temp.espera(permiso('11111111-0000-0000-0000-000000000001', 'ver'), 'el enlace aceptado sigue tras regenerar');

-- Quitar: el supervisor se quita y pierde el acceso
select enlace_quitar((select (j->>'id')::uuid from sol));
select pg_temp.espera(not permiso('11111111-0000-0000-0000-000000000001', 'ver'), 'al quitar el enlace pierde el acceso');

-- Límite de intentos: 10 códigos malos en una hora bloquean
select pg_temp.como('00000000-0000-0000-0000-00000000000e');
do $$ begin for i in 1..9 loop perform enlace_solicitar('AAAA-AAAA'); end loop; end $$;
select pg_temp.falla($$select enlace_solicitar((select c from cod2))$$, 'tras 10 fallos (1 de antes + 9), bloqueado aunque el código sea bueno');

-- El maestro ve los almacenes y el tipo de cada usuario
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select pg_temp.espera((select tipo from admin_usuarios() where usuario = 'area1') = 'supervisor', 'admin_usuarios: supervisor');
select pg_temp.espera((select almacen from admin_usuarios() where usuario = 'almacen.norte') = 'Almacén Norte', 'admin_usuarios: nombre del almacén');
select pg_temp.espera((select restaurantes from admin_almacenes() where nombre = 'Almacén Norte') = array['Bar Uno'], 'admin_almacenes: restaurantes enlazados');
-- El almacén que venía de antes (AlmacenAero, sin ficha) sigue funcionando igual
select pg_temp.como('00000000-0000-0000-0000-00000000000b');
select pg_temp.espera(permiso('11111111-0000-0000-0000-000000000002', 'almacen'), 'el almacén antiguo conserva su acceso');
rollback;
