-- v41: cierre automático de turnos a las 14:10 y a las 22:10 de Palma
begin;
\i tests/sql/_datos.sql
insert into auth.users(id,email) values ('00000000-0000-0000-0000-00000000000e','sup@x');
insert into accesos(user_id,restaurante_id,tipo,permisos) values
 ('00000000-0000-0000-0000-00000000000e','11111111-0000-0000-0000-000000000001','supervisor','{}');
create function pg_temp.a(h text) returns timestamptz language sql as $$ select (bitacora_hoy() + h::time) at time zone 'Europe/Madrid' $$;
create function pg_temp.cierres() returns bigint language sql as $$ select count(*) from bitacora_relevos $$;
-- Bar Uno: una predeterminada de apertura (nadie ha abierto la app) y una tarea de cierre. Bar Dos: nada
insert into bitacora_plantillas(restaurante_id,turno,texto) values ('11111111-0000-0000-0000-000000000001','apertura','Encender planchas');
insert into bitacora_tareas(restaurante_id,fecha,turno,texto,hecha_at) values ('11111111-0000-0000-0000-000000000001',bitacora_hoy(),'cierre','Barrer',now());
delete from log_push;
select pg_temp.espera(bitacora_cierre_automatico(pg_temp.a('14:09')) + bitacora_cierre_automatico(pg_temp.a('13:10')) + bitacora_cierre_automatico(pg_temp.a('15:10'))
  + bitacora_cierre_automatico(pg_temp.a('21:10')) + bitacora_cierre_automatico(pg_temp.a('23:10')) = 0 and pg_temp.cierres() = 0, 'fuera de hora no cierra');
select pg_temp.espera(bitacora_cierre_automatico(pg_temp.a('14:10')) = 1, 'a las 14:10 cierra solo donde se usa');
select pg_temp.espera((select restaurante_id::text || turno || cerrado_por from bitacora_relevos) = '11111111-0000-0000-0000-000000000001aperturaCierre automático', 'cierra la apertura');
select pg_temp.espera((select fecha from bitacora_relevos) = bitacora_hoy(), 'del día de hoy');
select pg_temp.espera((select t || '|' || c from log_push) = 'Turno cerrado con 1 tarea sin hacer|Bar Uno · Apertura · Cierre automático', 'aviso: ' || (select t || c from log_push));
select pg_temp.espera((select array(select unnest(u) order by 1) from log_push) = array['00000000-0000-0000-0000-00000000000a','00000000-0000-0000-0000-00000000000e']::uuid[], 'a maestro y supervisor, no al equipo');
select pg_temp.espera(bitacora_cierre_automatico(pg_temp.a('14:10')) = 0 and (select count(*) from log_push) = 1, 'repetirlo no hace nada');
delete from log_push;
select pg_temp.espera(bitacora_cierre_automatico(pg_temp.a('22:10')) = 1 and (select count(*) from log_push) = 0, 'el cierre con todo hecho no avisa');
-- Cerrado a mano: se respeta
delete from bitacora_relevos;
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select bitacora_cerrar_turno('11111111-0000-0000-0000-000000000001', bitacora_hoy(), 'apertura', 'Ana', 'Falta hielo');
select pg_temp.como('');
delete from log_push;
select pg_temp.espera(bitacora_cierre_automatico(pg_temp.a('14:10')) = 0 and (select cerrado_por || nota from bitacora_relevos) = 'AnaFalta hielo' and (select count(*) from log_push) = 0, 'no toca el cerrado a mano');
-- Solo una nota también cuenta; varios locales, un aviso por persona
delete from bitacora_relevos;
insert into bitacora_notas(restaurante_id,turno,texto) values ('11111111-0000-0000-0000-000000000002','apertura','Mesa rota');
insert into bitacora_tareas(restaurante_id,fecha,turno,texto,creado_por) select id, bitacora_hoy(), 'apertura', 'Contar', 'x' from bitacora_locales where restaurante_id = '11111111-0000-0000-0000-000000000002';
delete from log_push;
select pg_temp.espera(bitacora_cierre_automatico(pg_temp.a('14:10')) = 2, 'cierra los dos');
select pg_temp.espera((select c from log_push where t = 'Turnos cerrados con tareas sin hacer' and u = array['00000000-0000-0000-0000-00000000000a']::uuid[]) = E'Apertura · Cierre automático\nBar Dos: 1 sin hacer\nBar Uno: 1 sin hacer', 'el maestro, uno solo con los dos');
select pg_temp.espera((select count(*) from log_push) = 2, 'y el supervisor, solo el suyo');
update bitacora_tareas set quitada = true; delete from bitacora_relevos;
select pg_temp.espera(bitacora_cierre_automatico(pg_temp.a('14:10')) = 1, 'con solo una nota también se cierra; las tareas quitadas no cuentan');
delete from bitacora_relevos; update restaurantes set activo = false where id = '11111111-0000-0000-0000-000000000002';
select pg_temp.espera(bitacora_cierre_automatico(pg_temp.a('14:10')) = 0, 'un local de baja no se cierra');
select pg_temp.espera(not has_function_privilege('authenticated', 'public.bitacora_cierre_automatico(timestamptz)', 'execute')
  and not has_function_privilege('anon', 'public.bitacora_cierre_automatico(timestamptz)', 'execute'), 'no se puede llamar desde la app');
rollback;
