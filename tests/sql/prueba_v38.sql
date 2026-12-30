-- v38: avisos de caducidades (al resolver y cada mañana)
begin;
\i tests/sql/_datos.sql
insert into auth.users(id,email) values ('00000000-0000-0000-0000-00000000000e','sup@x');
insert into accesos(user_id,restaurante_id,tipo,permisos) values
 ('00000000-0000-0000-0000-00000000000e','11111111-0000-0000-0000-000000000001','supervisor','{}'),
 ('00000000-0000-0000-0000-00000000000e','11111111-0000-0000-0000-000000000002','supervisor','{}');
update accesos set permisos = permisos || '{"caducidades":true}' where user_id = '00000000-0000-0000-0000-00000000000c';
insert into caducidades(id,restaurante_id,producto,cantidad,unidad,fecha) values
 ('33333333-0000-0000-0000-000000000001','11111111-0000-0000-0000-000000000001','Queso',1.50,'kg','2026-07-08'),
 ('33333333-0000-0000-0000-000000000002','11111111-0000-0000-0000-000000000001','Leche',null,null,'2026-07-10'),
 ('33333333-0000-0000-0000-000000000003','11111111-0000-0000-0000-000000000001','Nata',2,'ud','2026-07-11'),
 ('33333333-0000-0000-0000-000000000004','11111111-0000-0000-0000-000000000001','Yogur',2,'ud','2026-07-12'),
 ('33333333-0000-0000-0000-000000000005','11111111-0000-0000-0000-000000000001','Lejano',2,'ud','2026-07-13');
delete from log_push;
-- Hora: 8 de Palma es 6 UTC en verano y 7 UTC en invierno
select pg_temp.espera(caducidades_aviso_diario('2026-07-10 07:00+00') = 0, 'en verano no avisa a las 9');
select pg_temp.espera(caducidades_aviso_diario('2026-01-10 06:00+00') = 0, 'en invierno no avisa a las 7');
select pg_temp.espera(caducidades_aviso_diario('2026-01-10 07:00+00') = 0, 'sin nada pendiente cerca no se envía nada');
select pg_temp.espera((select count(*) from log_push) = 0, 'ningún aviso todavía');
select pg_temp.espera(caducidades_aviso_diario('2026-07-10 06:00+00') = 1, 'en verano avisa a las 8, un texto igual para todos');
select pg_temp.espera((select t from log_push) = 'Caducidades · Bar Uno', 'título con el restaurante');
select pg_temp.espera((select c from log_push) = E'1 caducado sin resolver · 1 para hoy · 1 para mañana · 1 para pasado mañana\nQueso, Leche, Nata y 1 más', 'texto del aviso: ' || (select c from log_push));
select pg_temp.espera((select array(select unnest(u) order by 1) from log_push) = array['00000000-0000-0000-0000-00000000000a','00000000-0000-0000-0000-00000000000c','00000000-0000-0000-0000-00000000000e']::uuid[],
  'maestro, equipo con permiso y supervisor; ni almacén ni quien no tiene el permiso');
-- Con dos locales, quien lleva los dos recibe un solo aviso
delete from log_push;
insert into caducidades(restaurante_id,producto,fecha) values ('11111111-0000-0000-0000-000000000002','Vino','2026-07-01'),('11111111-0000-0000-0000-000000000002','Ron','2026-07-02');
select pg_temp.espera(caducidades_aviso_diario('2026-07-10 06:00+00') = 2, 'dos textos');
select pg_temp.espera((select c from log_push where t = 'Caducidades · 2 locales' and cardinality(u) = 2) = E'Bar Dos: 2 caducados sin resolver\nBar Uno: 1 caducado sin resolver · 1 para hoy · 1 para mañana · 1 para pasado mañana', 'maestro y supervisor, juntos');
select pg_temp.espera((select u from log_push where t = 'Caducidades · Bar Uno') = array['00000000-0000-0000-0000-00000000000c']::uuid[], 'el equipo solo ve lo suyo');
-- Al resolver
delete from log_push;
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
update caducidades set nota = 'x' where id = '33333333-0000-0000-0000-000000000001';
select pg_temp.espera((select count(*) from log_push) = 0, 'editar no avisa');
update caducidades set estado = 'resuelto' where id = '33333333-0000-0000-0000-000000000001';
select pg_temp.espera((select t || '|' || c from log_push) = E'Caducidad resuelta · Bar Uno|Queso · 1,5 kg · caducidad 08/07/2026\nResuelta por barra1', 'texto al resolver: ' || (select c from log_push));
select pg_temp.espera((select array(select unnest(u) order by 1) from log_push) = array['00000000-0000-0000-0000-00000000000a','00000000-0000-0000-0000-00000000000e']::uuid[], 'a todos menos a quien resuelve');
select pg_temp.espera((select resuelto_at is not null from caducidades where id = '33333333-0000-0000-0000-000000000001'), 'queda la fecha y la hora');
update caducidades set estado = 'resuelto', nota = 'y' where id = '33333333-0000-0000-0000-000000000001';
update caducidades set estado = 'pendiente' where id = '33333333-0000-0000-0000-000000000001';
select pg_temp.espera((select count(*) from log_push) = 1, 'ni repetir ni reabrir avisan');
update caducidades set estado = 'resuelto' where id = '33333333-0000-0000-0000-000000000002';
select pg_temp.espera(exists(select 1 from log_push where c like 'Leche · caducidad 10/07/2026%'), 'sin cantidad también');
-- Fuera de la API
select pg_temp.espera(not has_function_privilege('authenticated', 'public.caducidades_aviso_diario(timestamptz)', 'execute')
  and not has_function_privilege('authenticated', 'public.caducidades_gente(uuid)', 'execute')
  and not has_function_privilege('anon', 'public.caducidades_aviso_diario(timestamptz)', 'execute'), 'no se pueden llamar desde la app');
rollback;
