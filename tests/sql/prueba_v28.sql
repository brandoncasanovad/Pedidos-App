-- v28 · Seguridad: sesiones, nombre y tipo que el usuario no puede cambiar, altas y contenido de los pedidos
begin;
\i tests/sql/_datos.sql
create or replace function pg_temp.sesion(u text, s text) returns void language sql as $$ select set_config('test.uid',u,true), set_config('test.jwt',jsonb_build_object('session_id',s)::text,true) $$;
update accesos set permisos = permisos || '{"catalogo":true,"personalizar":true}' where user_id='00000000-0000-0000-0000-00000000000c';
update auth.users set email = email_de_usuario('barra1') where id='00000000-0000-0000-0000-00000000000c';
insert into auth.sessions(id,user_id) values
 ('aaaaaaaa-0000-0000-0000-000000000001','00000000-0000-0000-0000-00000000000a'),('aaaaaaaa-0000-0000-0000-000000000002','00000000-0000-0000-0000-00000000000a'),
 ('cccccccc-0000-0000-0000-000000000001','00000000-0000-0000-0000-00000000000c'),('cccccccc-0000-0000-0000-000000000002','00000000-0000-0000-0000-00000000000c');
insert into push_suscripciones(endpoint,user_id,p256dh,auth) values ('https://web.push.apple.com/1','00000000-0000-0000-0000-00000000000c','a','b');

-- 3. Cambiar el perfil propio no cambia ni la firma ni el tipo
select pg_temp.sesion('00000000-0000-0000-0000-00000000000c','cccccccc-0000-0000-0000-000000000001');
update auth.users set raw_user_meta_data = '{"usuario":"Otra Persona","tipo":"supervisor"}' where id='00000000-0000-0000-0000-00000000000c';
select pg_temp.espera(nombre_usuario() = 'barra1', 'la firma no cambia con el perfil');
select pg_temp.espera(tipo_de('00000000-0000-0000-0000-00000000000c') = 'restaurante', 'el tipo no cambia con el perfil');
select pg_temp.falla($$select enlace_solicitar('ABCD-EFGH')$$, 'un usuario de restaurante no pide enlaces');

-- 1. Contenido de los pedidos, con los permisos reales de la API
set local role authenticated;
insert into pedidos(id,restaurante_id,items,estado,preparado_por_nombre,creado_por_nombre) values
 ('33333333-0000-0000-0000-000000000001','11111111-0000-0000-0000-000000000001','[{"producto_id":"22222222-0000-0000-0000-000000000001","nombre":"Limones","cantidad":1.5,"formato":"Caja","color":null}]','completado','Otro','Otro');
select pg_temp.espera((select estado='pendiente' and preparado_por_nombre is null and creado_por_nombre='barra1' from pedidos where id='33333333-0000-0000-0000-000000000001'), 'el pedido empieza pendiente y lo firma quien lo envía');
select pg_temp.falla($$insert into pedidos(restaurante_id,items) values ('11111111-0000-0000-0000-000000000001','[{"nombre":"a","cantidad":"<img src=x onerror=alert(1)>"}]')$$, 'cantidad con código');
select pg_temp.falla($$insert into pedidos(restaurante_id,items) values ('11111111-0000-0000-0000-000000000001','[{"nombre":"a","cantidad":1,"color":"\"><img>"}]')$$, 'color con código');
select pg_temp.falla($$insert into pedidos(restaurante_id,items) values ('11111111-0000-0000-0000-000000000001','[{"nombre":"a","cantidad":1,"producto_id":"x'')"}]')$$, 'producto con código');
select pg_temp.falla($$insert into pedidos(restaurante_id,items) values ('11111111-0000-0000-0000-000000000001','[{"nombre":{"a":1},"cantidad":1}]')$$, 'nombre que no es texto');
select pg_temp.falla($$insert into pedidos(restaurante_id,items) values ('11111111-0000-0000-0000-000000000001','{"a":1}')$$, 'items que no es lista');
select pg_temp.falla($$select editar_pedido('33333333-0000-0000-0000-000000000001','[{"nombre":"a","cantidad":"<b>"}]','')$$, 'corregir con código');
select pg_temp.falla($$insert into plantillas(restaurante_id,nombre,items) values ('11111111-0000-0000-0000-000000000001','h','[{"cantidad":"<b>"}]')$$, 'habitual con código');
insert into plantillas(restaurante_id,nombre,items) values ('11111111-0000-0000-0000-000000000001','h','[{"producto_id":"22222222-0000-0000-0000-000000000001","cantidad":2,"formato":"Caja","nota":null}]');
select pg_temp.falla($$select crear_mi_restaurante('Mio')$$, 'nadie crea un restaurante sin aprobación');
reset role;
select pg_temp.falla($$insert into bitacora_notas(restaurante_id,fecha,turno,tipo,texto,foto_url) values ('11111111-0000-0000-0000-000000000001',current_date,'cierre','otro','x','javascript:alert(1)')$$, 'foto que no es https');

-- El almacén prepara como siempre, firma él y no toca los albaranes a mano
select set_config('test.jwt','',true);
select pg_temp.como('00000000-0000-0000-0000-00000000000b');
set local role authenticated;
select pg_temp.espera(marcar_item('33333333-0000-0000-0000-000000000001',0,'green')->0->>'color' = 'green', 'marcar un artículo');
select pg_temp.espera((select preparado_por_nombre from pedidos where id='33333333-0000-0000-0000-000000000001') = 'AlmacenAero', 'firma quien prepara');
select pg_temp.espera(marcar_todo('33333333-0000-0000-0000-000000000001','green') is not null, 'marcar todo');
select pg_temp.falla($$update pedidos set creado_por_nombre='Otro'$$, 'no se cambia quién pidió');
select pg_temp.espera((generar_albaran('33333333-0000-0000-0000-000000000001')->>'numero') is not null, 'generar albarán');
select pg_temp.falla($$update albaranes set recibido_por_nombre='Otro'$$, 'no se cambia un albarán a mano');
reset role;

-- 5. Contraseña nueva: las sesiones de esa cuenta dejan de valer al momento
select pg_temp.sesion('00000000-0000-0000-0000-00000000000c','cccccccc-0000-0000-0000-000000000001');
select pg_temp.espera(sesion_vigente() and permiso('11111111-0000-0000-0000-000000000001','pedidos'), 'la sesión abierta vale');
select pg_temp.sesion('00000000-0000-0000-0000-00000000000a','aaaaaaaa-0000-0000-0000-000000000001');
select admin_cambiar_clave('barra1','nueva-clave-1');
select pg_temp.espera((select count(*) from auth.sessions where user_id='00000000-0000-0000-0000-00000000000c')=0 and not exists (select 1 from push_suscripciones where user_id='00000000-0000-0000-0000-00000000000c'), 'se cierran sus sesiones y sus avisos');
select pg_temp.sesion('00000000-0000-0000-0000-00000000000c','cccccccc-0000-0000-0000-000000000001');
select pg_temp.espera(not sesion_vigente() and not permiso('11111111-0000-0000-0000-000000000001','ver') and not es_de_la_plataforma(), 'el pase antiguo ya no abre nada');
set local role authenticated;
select pg_temp.espera((select count(*) from productos)=0 and (select count(*) from pedidos)=0 and (select count(*) from restaurantes)=0 and (select count(*) from articulos)=0 and (select count(*) from mermas_motivos)=0, 'no lee ninguna tabla');
select pg_temp.falla($$insert into pedidos(restaurante_id,items) values ('11111111-0000-0000-0000-000000000001','[{"cantidad":1}]')$$, 'no escribe');
reset role;
-- Un maestro con la sesión cerrada tampoco administra; el que cambia su propia clave sigue dentro
select pg_temp.sesion('00000000-0000-0000-0000-00000000000a','aaaaaaaa-0000-0000-0000-000000000001');
select admin_cambiar_clave('maestro@x','nueva-clave-2');
select pg_temp.espera(es_superadmin(), 'quien cambia su propia clave sigue dentro');
select pg_temp.sesion('00000000-0000-0000-0000-00000000000a','aaaaaaaa-0000-0000-0000-000000000002');
select pg_temp.espera(not es_superadmin(), 'el otro dispositivo del maestro queda fuera');
select pg_temp.falla($$select admin_usuarios()$$, 'sesión cerrada no administra');
-- Bloquear corta al momento
insert into auth.sessions(id,user_id) values ('cccccccc-0000-0000-0000-000000000003','00000000-0000-0000-0000-00000000000c');
select pg_temp.sesion('00000000-0000-0000-0000-00000000000a','aaaaaaaa-0000-0000-0000-000000000001');
select admin_bloquear_usuario('barra1',true);
select pg_temp.sesion('00000000-0000-0000-0000-00000000000c','cccccccc-0000-0000-0000-000000000003');
select pg_temp.espera(not permiso('11111111-0000-0000-0000-000000000001','ver'), 'bloquear corta al momento');
-- Las cuentas nuevas nacen con nombre y tipo protegidos
select pg_temp.sesion('00000000-0000-0000-0000-00000000000a','aaaaaaaa-0000-0000-0000-000000000001');
select admin_crear_usuario('area9','clave-larga','supervisor',array['11111111-0000-0000-0000-000000000001']::uuid[],'{"sync":true}');
select pg_temp.espera((select raw_app_meta_data->>'usuario'='area9' and raw_app_meta_data->>'tipo'='supervisor' and raw_app_meta_data ? 'provider' from auth.users where email=email_de_usuario('area9')), 'cuenta nueva con datos protegidos');
rollback;
