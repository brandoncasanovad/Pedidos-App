-- v30 · Alta con límite por conexión y fotos privadas
begin;
\i tests/sql/_datos.sql
create or replace function pg_temp.desde(ip text) returns void language sql as $$ select set_config('request.headers', json_build_object('cf-connecting-ip',ip,'x-forwarded-for','9.9.9.9')::text, true) $$;
select pg_temp.como('');
select pg_temp.desde('1.1.1.1');
select alta_solicitar('Bar '||g, 'b'||g||'@ejemplo.test', 'clave-larga-1') from generate_series(1,5) g;
select pg_temp.falla($$select alta_solicitar('Bar 6', 'b6@ejemplo.test', 'clave-larga-1')$$, 'la sexta desde la misma conexión');
select pg_temp.desde('2.2.2.2');
select alta_solicitar('Bar 7', 'b7@ejemplo.test', 'clave-larga-1');
select pg_temp.espera((select count(*) from altas_restaurante)=6, 'otra conexión sí puede');
select pg_temp.espera((alta_estado('b7@ejemplo.test','clave-larga-1')->>'estado')='pendiente', 've su solicitud');
select count(alta_estado('b7@ejemplo.test','mala'||g)) from generate_series(1,9) g;
select pg_temp.espera(alta_estado('b7@ejemplo.test','clave-larga-1') is null, 'tras 10 intentos deja de contestar');
select pg_temp.espera(not exists (select 1 from intentos_publicos where origen like '%.%'), 'no se guarda la dirección');
set local role anon;
select pg_temp.falla($$select * from intentos_publicos$$, 'nadie lee los intentos');
select pg_temp.falla($$select demasiados_intentos('x',1,'1 day')$$, 'la función es interna');
reset role;
-- Fotos: solo quien tiene permiso en ese local
grant usage on schema storage to authenticated; grant select on storage.objects to authenticated;
insert into storage.objects(id,bucket_id,name) values (gen_random_uuid(),'mermas','11111111-0000-0000-0000-000000000001/a.jpg'),(gen_random_uuid(),'mermas','11111111-0000-0000-0000-000000000002/b.jpg');
select pg_temp.espera((select not public from storage.buckets where id='mermas'), 'las fotos dejan de ser públicas');
select pg_temp.como('00000000-0000-0000-0000-00000000000c'); set local role authenticated;
select pg_temp.espera((select count(*) from storage.objects)=1, 've solo las de su local'); reset role;
select pg_temp.como('00000000-0000-0000-0000-00000000000d'); set local role authenticated;
select pg_temp.espera((select count(*) from storage.objects)=0, 'sin permiso de mermas ni bitácora no ve ninguna'); reset role;
rollback;
