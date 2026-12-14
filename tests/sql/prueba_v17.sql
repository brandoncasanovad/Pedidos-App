-- v17: mermas por zona por restaurante
begin;
\i tests/sql/_datos.sql
select pg_temp.espera((select mermas_por_zona from restaurantes where id = '11111111-0000-0000-0000-000000000001') is null, 'sin decidir al principio');
select pg_temp.como('00000000-0000-0000-0000-00000000000d');   -- sala2, solo pedidos
select pg_temp.falla($$select restaurante_mermas_zona('11111111-0000-0000-0000-000000000001', false)$$, 'sin «personalizar» no se cambia');
select pg_temp.como(null);
select pg_temp.como((select user_id::text from superadmins limit 1));
select restaurante_mermas_zona('11111111-0000-0000-0000-000000000001', false);
select pg_temp.espera((select mermas_por_zona from restaurantes where id = '11111111-0000-0000-0000-000000000001') = false, 'el maestro lo guarda');
rollback;
