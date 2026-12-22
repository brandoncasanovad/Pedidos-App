-- v29 · Dos pasos, contraseñas, avisos y rol de copias
begin;
\i tests/sql/_datos.sql
create or replace function pg_temp.jwt(u text, aal text) returns void language sql as $$ select set_config('test.uid',u,true), set_config('test.jwt',jsonb_build_object('aal',aal)::text,true) $$;
-- 1. Sin activarla, todo igual; al activarla hace falta el código
select pg_temp.jwt('00000000-0000-0000-0000-00000000000a','aal1');
select pg_temp.espera(es_superadmin(), 'sin activar: entra con la contraseña');
insert into auth.mfa_factors(user_id,status) values ('00000000-0000-0000-0000-00000000000a','unverified');
select pg_temp.espera(es_superadmin(), 'a medio activar no deja fuera a nadie');
update auth.mfa_factors set status='verified';
select pg_temp.espera(not es_superadmin() and not permiso('11111111-0000-0000-0000-000000000001','ver'), 'activada: sin código no ve nada');
select pg_temp.falla($$select admin_usuarios()$$, 'sin código no administra');
set local role authenticated;
select pg_temp.espera((select count(*) from productos)=0 and (select count(*) from restaurantes)=0, 'sin código no lee tablas');
reset role;
select pg_temp.jwt('00000000-0000-0000-0000-00000000000a','aal2');
select pg_temp.espera(es_superadmin(), 'con código entra');
-- Otro maestro la quita; un usuario normal no
insert into auth.users(id,email,raw_app_meta_data) values ('00000000-0000-0000-0000-00000000000f',email_de_usuario('maestro2'),'{"usuario":"maestro2"}');
insert into superadmins values ('00000000-0000-0000-0000-00000000000f');
insert into auth.mfa_factors(user_id,status) values ('00000000-0000-0000-0000-00000000000f','verified');
select pg_temp.espera((select count(*) from admin_dos_pasos())=2, 'se ve quién la tiene');
select pg_temp.falla($$select admin_quitar_dos_pasos('maestro@x')$$, 'la propia no se quita así');
select admin_quitar_dos_pasos('maestro2');
select pg_temp.espera(not exists(select 1 from auth.mfa_factors where user_id='00000000-0000-0000-0000-00000000000f') and exists(select 1 from admin_registro where accion='quitar dos pasos'), 'se quita y queda apuntado');
select pg_temp.jwt('00000000-0000-0000-0000-00000000000c','aal1');
select pg_temp.falla($$select admin_quitar_dos_pasos('maestro2')$$, 'un usuario normal no la quita');
-- 2. Contraseñas
select pg_temp.falla(format('select clave_segura(%L,%L)',c,'barra1'), 'fácil: '||c) from unnest(array['corta-123','1234567890','0987654321','aaaaaaaaaaaa','password2026','Contraseña1','lagardere2026!','Beercode-2026','mibarra1-2026','reserva iberica 1']) c;
select clave_segura(c,'barra1') from unnest(array['x7k2m-9qwpt','tres gatos en la barca','prueba-larga-9','Sal y limon 26']) c;
select pg_temp.jwt('00000000-0000-0000-0000-00000000000a','aal2');
select pg_temp.falla($$select admin_crear_usuario('nuevo9','corta','almacen','{}','{}','A')$$, 'crear con clave corta');
select pg_temp.falla($$select admin_cambiar_clave('maestro2','maestro2-abc')$$, 'clave con el nombre');
select pg_temp.falla($$select alta_solicitar('Bar','a@b.es','password123')$$, 'alta con clave fácil');
-- 3. Avisos: el dispositivo pasa a la cuenta nueva
select pg_temp.jwt('00000000-0000-0000-0000-00000000000c','aal1');
set local role authenticated; select push_guardar('https://fcm.googleapis.com/fcm/send/z','k','a');
reset role; select pg_temp.jwt('00000000-0000-0000-0000-00000000000d','aal1'); set local role authenticated;
select pg_temp.falla($$insert into push_suscripciones values ('https://fcm.googleapis.com/fcm/send/z','00000000-0000-0000-0000-00000000000d','k','a') on conflict (endpoint) do update set user_id=excluded.user_id$$, 'así fallaba antes');
select push_guardar('https://fcm.googleapis.com/fcm/send/z','k','a');
select pg_temp.espera((select count(*) from push_suscripciones)=1, 'ahora es de la cuenta nueva');
select pg_temp.falla($$select push_guardar('https://fcm.googleapis.com/fcm/send/z','otra','clave')$$, 'sin las claves del dispositivo no');
select pg_temp.falla($$select push_guardar('https://malo.test/fcm.googleapis.com/','k','a')$$, 'servicio desconocido');
select pg_temp.falla($$select push_guardar('http://169.254.169.254/','k','a')$$, 'dirección interna');
reset role;
-- 4. El rol de copias lee todo, no escribe y no puede entrar sin contraseña
select pg_temp.espera((select not rolcanlogin and rolbypassrls from pg_roles where rolname='copias'), 'copias nace sin acceso');
set local role copias;
select pg_temp.espera((select count(*) from public.productos)=3 and (select count(*) from auth.users)>0, 'copias lee todo');
select pg_temp.falla($$delete from public.productos$$, 'copias no borra');
select pg_temp.falla($$update public.superadmins set user_id=null$$, 'copias no cambia nada');
reset role;
rollback;
