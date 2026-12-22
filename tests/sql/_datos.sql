-- Datos de prueba comunes. Cada prueba los carga dentro de una transacción que acaba en ROLLBACK.
-- Usuarios: a = maestro · b = AlmacenAero (almacén de r1 y r2) · c = barra1 (restaurante r1, pedidos+mermas+inventarios)
--           d = sala2 (restaurante r1, solo pedidos)
\set ON_ERROR_STOP 1
insert into auth.users(id,email,raw_user_meta_data) values
 ('00000000-0000-0000-0000-00000000000a','maestro@x','{}'),
 ('00000000-0000-0000-0000-00000000000b','alm@x','{"usuario":"AlmacenAero"}'),
 ('00000000-0000-0000-0000-00000000000c','bc@x','{"usuario":"barra1"}'),
 ('00000000-0000-0000-0000-00000000000d','sa@x','{"usuario":"sala2"}');
update auth.users set raw_app_meta_data = raw_user_meta_data where raw_app_meta_data is null;
insert into superadmins values ('00000000-0000-0000-0000-00000000000a');
insert into restaurantes(id,nombre,centro_sap) values ('11111111-0000-0000-0000-000000000001','Bar Uno','C100'),('11111111-0000-0000-0000-000000000002','Bar Dos',null);
insert into accesos(user_id,restaurante_id,tipo,permisos) values
 ('00000000-0000-0000-0000-00000000000b','11111111-0000-0000-0000-000000000001','almacen','{}'),
 ('00000000-0000-0000-0000-00000000000b','11111111-0000-0000-0000-000000000002','almacen','{}'),
 ('00000000-0000-0000-0000-00000000000c','11111111-0000-0000-0000-000000000001','restaurante','{"pedidos":true,"mermas":true,"inventarios":true}'),
 ('00000000-0000-0000-0000-00000000000d','11111111-0000-0000-0000-000000000001','restaurante','{"pedidos":true}');
insert into productos(id,restaurante_id,nombre,zona,activo,formatos) values
 ('22222222-0000-0000-0000-000000000001','11111111-0000-0000-0000-000000000001','Limones','SALA',true,'["Caja","Unidad"]'),
 ('22222222-0000-0000-0000-000000000002','11111111-0000-0000-0000-000000000002','limones ','COCINA',true,null),
 ('22222222-0000-0000-0000-000000000003','11111111-0000-0000-0000-000000000001','Pan','COCINA',true,null);
create or replace function pg_temp.como(u text) returns void language sql as $$ select set_config('test.uid', u, true) $$;
create or replace function pg_temp.espera(cond boolean, msg text) returns void language plpgsql as $$
begin if not coalesce(cond,false) then raise exception 'FALLO: %', msg; end if; end $$;
create or replace function pg_temp.falla(sql text, msg text) returns void language plpgsql as $$
begin execute sql; raise exception 'FALLO (debía dar error): %', msg; exception when others then if sqlerrm like 'FALLO%' then raise; end if; end $$;
