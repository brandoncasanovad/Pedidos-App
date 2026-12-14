-- v18: borrar del histórico (solo maestro)
begin;
\i tests/sql/_datos.sql
insert into mermas_jornadas (id, restaurante_id, fecha) values ('99999999-0000-0000-0000-000000000001', '11111111-0000-0000-0000-000000000001', current_date - 3);
insert into traspasos (id, origen_id, destino_id, origen_nombre, destino_nombre) values ('99999999-0000-0000-0000-000000000002', '11111111-0000-0000-0000-000000000001', '11111111-0000-0000-0000-000000000002', 'A', 'B');
select pg_temp.como('00000000-0000-0000-0000-00000000000d');
select pg_temp.falla($$select historico_borrar('merma', '99999999-0000-0000-0000-000000000001')$$, 'un usuario normal no puede borrar');
select pg_temp.como(null);
select pg_temp.como((select user_id::text from superadmins limit 1));
select historico_borrar('merma', '99999999-0000-0000-0000-000000000001');
select historico_borrar('traspaso', '99999999-0000-0000-0000-000000000002');
select pg_temp.como(null);
select pg_temp.espera(not exists (select 1 from mermas_jornadas where id = '99999999-0000-0000-0000-000000000001'), 'el maestro borra una jornada de mermas');
select pg_temp.espera(not exists (select 1 from traspasos where id = '99999999-0000-0000-0000-000000000002'), 'el maestro borra un traspaso');
select pg_temp.espera((select count(*) from admin_registro where accion = 'borrar_historico') = 2, 'queda anotado en el historial');
rollback;
