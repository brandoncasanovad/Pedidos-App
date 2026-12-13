-- v11: mermas con jornada, motivos 01–11, apuntes independientes por zona y sin duplicados
begin;
\i tests/sql/_datos.sql
select pg_temp.como('00000000-0000-0000-0000-00000000000c');   -- barra1 (mermas en Bar Uno)
select pg_temp.espera((select count(*) from mermas_motivos) = 11, 'hay 11 motivos (01–11)');
select pg_temp.espera(jornada_actual('11111111-0000-0000-0000-000000000001') is null, 'sin apuntes no se abre jornada');
select pg_temp.falla($$select merma_registrar('{"restaurante_id":"11111111-0000-0000-0000-000000000001","nombre":"Pan","cantidad":1,"motivo":"12"}')$$, 'motivo fuera de 01–11');

-- Sala y Cocina anotan lo mismo a la vez: dos apuntes, misma jornada
create temp table a1 as select merma_registrar('{"restaurante_id":"11111111-0000-0000-0000-000000000001","nombre":"Limones","cantidad":2,"formato":"kg","motivo":"01","zona":"SALA","persona":"Laura","cliente_id":"aaaaaaaa-0000-0000-0000-000000000001"}') i;
create temp table a2 as select merma_registrar('{"restaurante_id":"11111111-0000-0000-0000-000000000001","nombre":"Limones","cantidad":1,"formato":"kg","motivo":"01","zona":"COCINA","persona":"Ana","cliente_id":"aaaaaaaa-0000-0000-0000-000000000002"}') i;
select pg_temp.espera((select i from a1) <> (select i from a2), 'dos apuntes distintos aunque sea el mismo artículo');
select pg_temp.espera((select count(distinct jornada_id) from mermas) = 1 and (select count(*) from mermas_jornadas) = 1, 'los dos en la misma jornada del restaurante');
select pg_temp.espera((select string_agg(zona||':'||persona||':'||cantidad, ',' order by zona) from mermas) = 'COCINA:Ana:1,SALA:Laura:2', 'cada apunte conserva su zona, persona y cantidad');
-- Reenvío del mismo apunte (vuelve la red): no se duplica
select merma_registrar('{"restaurante_id":"11111111-0000-0000-0000-000000000001","nombre":"Limones","cantidad":2,"formato":"kg","motivo":"01","zona":"SALA","persona":"Laura","cliente_id":"aaaaaaaa-0000-0000-0000-000000000001"}');
select pg_temp.espera((select count(*) from mermas) = 2, 'reenviar el mismo apunte no lo duplica');

-- Anular en jornada abierta: cualquiera con mermas
select merma_anular((select i from a2), 'me equivoqué');
select pg_temp.espera((select anulada_at is not null from mermas where id = (select i from a2)), 'se anula mientras la jornada está abierta');

-- Cerrar jornada; la otra zona cierra a la vez sin error
create temp table j as select (jornada_actual('11111111-0000-0000-0000-000000000001')->>'id')::uuid id;
select jornada_cerrar((select id from j), 'Laura');
select jornada_cerrar((select id from j), 'Ana');
select pg_temp.espera((select estado||cerrada_por from mermas_jornadas) = 'cerradaLaura', 'cerrada por quien la cerró primero');
select pg_temp.falla($$select merma_anular((select i from a1))$$, 'con la jornada cerrada solo la anula un responsable');
-- Anotar después de cerrar abre una jornada nueva
select merma_registrar('{"restaurante_id":"11111111-0000-0000-0000-000000000001","nombre":"Pan","cantidad":1,"motivo":"05","zona":"COCINA"}');
select pg_temp.espera((select count(*) from mermas_jornadas) = 2 and (select count(*) from mermas_jornadas where estado = 'abierta') = 1, 'después de cerrar se abre otra jornada');
-- Enviar: marca la jornada y sus mermas (no anuladas) como exportadas
select pg_temp.espera(jornada_enviada((select id from j)) = 1, 'enviar marca exportada la merma válida');
select pg_temp.falla($$select jornada_enviada((select id from mermas_jornadas where estado = 'abierta'))$$, 'no se envía una jornada abierta');

-- Cierre automático: una jornada de ayer que nadie cerró
update mermas_jornadas set fecha = hoy_madrid() - 1 where estado = 'abierta';
select pg_temp.espera(jornada_actual('11111111-0000-0000-0000-000000000001')->>'estado' = 'cerrada', 'la de ayer se cierra sola al entrar hoy');
select pg_temp.espera((select automatico and cerrada_por = 'Cierre automático' from mermas_jornadas where fecha = hoy_madrid() - 1), 'queda marcada como cierre automático');

-- Motivos: solo el maestro los describe
select pg_temp.falla($$select motivo_merma_guardar('01', 'Caducidad')$$, 'un restaurante no cambia motivos');
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select motivo_merma_guardar('01', 'Caducidad');
select pg_temp.espera((select descripcion from mermas_motivos where codigo = '01') = 'Caducidad', 'el maestro describe el motivo 01');
-- Correo de mermas del restaurante
select restaurante_correo_mermas('11111111-0000-0000-0000-000000000001', 'Mermas@Ejemplo.test');
select pg_temp.espera((select correo_mermas from restaurantes where id = '11111111-0000-0000-0000-000000000001') = 'mermas@ejemplo.test', 'correo de mermas guardado');
select pg_temp.falla($$select restaurante_correo_mermas('11111111-0000-0000-0000-000000000001', 'no-es-correo')$$, 'correo no válido');
rollback;
