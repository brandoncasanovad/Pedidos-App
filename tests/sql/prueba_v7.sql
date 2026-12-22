-- v7: importación segura del catálogo maestro (vista previa, solo vacíos, Baja, Excel antiguo, historial)
--     y gestión de usuarios (registro de administración y bloqueo)
begin;
\i tests/sql/_datos.sql
select pg_temp.como('00000000-0000-0000-0000-00000000000a');   -- maestro

-- Punto de partida: un artículo con ID SAP y formatos sin equivalencia, otro sin ID SAP
insert into articulos (id, nombre, id_sap, unidad, formatos) values
 ('33333333-0000-0000-0000-000000000001', 'Tónica 200 ml', '555', 'ud', '[{"nombre":"Caja","factor":null}]'),
 ('33333333-0000-0000-0000-000000000002', 'Ginebra', null, 'botella', '[]');
select pg_temp.espera((select count(*) from articulos_historial where articulo_id = '33333333-0000-0000-0000-000000000001' and accion = 'alta') = 1, 'el alta queda en el historial');

-- 1. Vista previa: no cambia nada
create temp table r as select articulos_importar_v2($$[
  {"fila":2,"nombre":"Tónica 200 ml","id_sap":"555","formatos":[{"nombre":"Caja","factor":24}],"unidad":"Botella"},
  {"fila":3,"nombre":"Ginebra","id_sap":"300","categoria":"Destilados"},
  {"fila":4,"nombre":"Vasos pinta","id_sap":"700"},
  {"fila":5,"nombre":"vasos pinta","id_sap":"701"},
  {"fila":6,"nombre":"Producto que no existe","baja":"Sí"},
  {"fila":7,"nombre":"Ginebra","id_sap":"999"}
]$$::jsonb, false, false, null) j;
select pg_temp.espera((select jsonb_array_length(j->'crear') from r) = 1, 'vista previa: 1 alta (Vasos pinta)');
select pg_temp.espera((select jsonb_array_length(j->'cambiar') from r) = 2, 'vista previa: 2 cambios (Tónica y Ginebra)');
select pg_temp.espera((select j->'rechazos' from r)::text like '%Nombre repetido en el Excel%', 'rechaza el nombre repetido en el propio Excel');
select pg_temp.espera((select j->'rechazos' from r)::text like '%no está en el catálogo%', 'rechaza dar de baja lo que no existe');
select pg_temp.espera((select j->'rechazos' from r)::text like '%Nombre repetido%' and (select jsonb_array_length(j->'rechazos') from r) = 3, '3 rechazos (incluido Ginebra repetida)');
select pg_temp.espera((select count(*) from articulos where nombre = 'Vasos pinta') = 0, 'la vista previa no escribe nada');
select pg_temp.espera((select formatos from articulos where id_sap = '555') = '[{"nombre":"Caja","factor":null}]'::jsonb, 'la vista previa no cambia formatos');

-- 2. Aplicar en modo «solo rellenar vacíos»
select articulos_importar_v2($$[
  {"fila":2,"nombre":"Tónica 200 ml","id_sap":"555","formatos":[{"nombre":"Caja","factor":24}],"unidad":"Botella"},
  {"fila":3,"nombre":"Ginebra","id_sap":"300","categoria":"Destilados","unidad":"Litro"},
  {"fila":4,"nombre":"Vasos pinta","id_sap":"700"}
]$$::jsonb, true, false, null);
select pg_temp.espera((select formatos->0->>'factor' from articulos where id_sap = '555') = '24', 'rellena la equivalencia que faltaba');
select pg_temp.espera((select unidad from articulos where id_sap = '555') = 'Botella', 'rellena la unidad «ud»');
select pg_temp.espera((select id_sap from articulos where nombre = 'Ginebra') = '300', 'rellena el ID SAP vacío');
select pg_temp.espera((select unidad from articulos where nombre = 'Ginebra') = 'botella', 'NO sobrescribe la unidad que ya tenía');
select pg_temp.espera((select count(*) from articulos where nombre = 'Vasos pinta' and id_sap = '700') = 1, 'crea el artículo nuevo');
select pg_temp.espera((select count(*) from articulos_historial where origen = 'excel') >= 3, 'el historial marca origen Excel');
select pg_temp.espera((select cambios->'formatos'->'antes' from articulos_historial where articulo_id = '33333333-0000-0000-0000-000000000001' and accion = 'cambio' order by id desc limit 1) = '[{"nombre":"Caja","factor":null}]'::jsonb, 'el historial guarda el antes');

-- 3. Sobrescribir y renombrar por ID SAP
select articulos_importar_v2('[{"nombre":"Ginebra London","id_sap":"300","unidad":"Litro"}]'::jsonb, true, true, null);
select pg_temp.espera((select nombre || '/' || unidad from articulos where id_sap = '300') = 'Ginebra London/Litro', 'con sobrescribir renombra por ID SAP y cambia la unidad');

-- 4. Conflictos: nombre con otro ID SAP, ID SAP de otro, renombrar a un nombre ocupado
create temp table r2 as select articulos_importar_v2($$[
  {"fila":2,"nombre":"Vasos pinta","id_sap":"701"},
  {"fila":3,"nombre":"Vasos pinta","id_sap":"300"},
  {"fila":4,"nombre":"Tónica 200 ml","id_sap":"300"}
]$$::jsonb, false, true, null) j;
select pg_temp.espera((select j->'rechazos' from r2)::text like '%Ya tiene el ID SAP 700%', 'no pisa un ID SAP distinto');
select pg_temp.espera((select jsonb_array_length(j->'rechazos') from r2) = 3, 'tres conflictos rechazados');

-- 5. Excel antiguo: avisa de lo que se cambió después de descargarlo
update articulos set actualizado = now() + interval '1 minute' where id_sap = '700';
create temp table r3 as select articulos_importar_v2('[{"fila":9,"nombre":"Vasos pinta","id_sap":"700","codigo":"VP"}]'::jsonb, false, false, now()) j;
select pg_temp.espera((select jsonb_array_length(j->'recientes') from r3) = 1, 'avisa de un artículo cambiado después de descargar el Excel');

-- 6. Baja desde el Excel
select articulos_importar_v2('[{"nombre":"Vasos pinta","id_sap":"700","baja":"x"}]'::jsonb, true, false, null);
select pg_temp.espera((select activo from articulos where id_sap = '700') = false, 'la columna Baja da de baja');
select pg_temp.espera((select count(*) from articulos_historial h join articulos a on a.id = h.articulo_id where a.id_sap = '700' and h.accion = 'baja') = 1, 'la baja queda en el historial');
select pg_temp.espera((select count(*) from articulos_historial_ver(null, 50)) > 0, 'el maestro ve el historial');

-- 7. Solo el maestro
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
select pg_temp.falla($$select articulos_importar_v2('[]'::jsonb)$$, 'un restaurante no importa el catálogo');
select pg_temp.espera((select count(*) from articulos_historial_ver(null, 50)) = 0, 'un restaurante no ve el historial');
select pg_temp.falla($$select admin_bloquear_usuario('sala2', true)$$, 'un restaurante no bloquea usuarios');

-- 8. Usuarios: bloquear, desbloquear, editar y contraseña quedan registrados
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
create or replace function public.email_de_usuario(p text) returns text language sql as $$
  select lower(email) from auth.users where lower(coalesce(raw_user_meta_data->>'usuario', email)) = lower(trim(p)) or lower(email) = lower(trim(p)) limit 1 $$;
select admin_bloquear_usuario('sala2', true);
select pg_temp.espera((select bloqueado from admin_usuarios() where usuario = 'sala2'), 'sala2 aparece bloqueado');
select admin_bloquear_usuario('sala2', false);
select pg_temp.espera(not (select bloqueado from admin_usuarios() where usuario = 'sala2'), 'sala2 desbloqueado');
select pg_temp.falla($$select admin_bloquear_usuario('maestro@x', true)$$, 'el maestro no se bloquea a sí mismo');
select admin_editar_usuario('sala2', 'restaurante', array['11111111-0000-0000-0000-000000000001']::uuid[], '{"pedidos":true,"mermas":true}'::jsonb);
select admin_cambiar_clave('sala2', 'otra-prueba-9');
select pg_temp.espera((select string_agg(accion, ',' order by id) from admin_registro where usuario = 'sala2') = 'bloquear,desbloquear,editar,contraseña', 'registro de administración completo');
select pg_temp.espera((select detalle->'despues'->'permisos'->>'mermas' from admin_registro where accion = 'editar') = 'true', 'el registro guarda los permisos nuevos');
select pg_temp.espera((select detalle::text from admin_registro where accion = 'contraseña') not like '%nueva123%', 'la contraseña nunca se guarda');
select pg_temp.espera((select count(*) from admin_registro_ver(10)) = 4, 'el maestro ve el registro');
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
select pg_temp.espera((select count(*) from admin_registro_ver(10)) = 0, 'un restaurante no ve el registro');
rollback;
