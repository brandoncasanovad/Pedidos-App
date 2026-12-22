-- v19: importar el Excel oficial (Articulos + Surtido)
begin;
\i tests/sql/_datos.sql
insert into zonas(restaurante_id,nombre,orden) select r.id, z, 1 from restaurantes r, (values ('Sala'),('Cocina')) v(z)
 where not exists (select 1 from zonas y where y.restaurante_id=r.id and lower(y.nombre)=lower(z));
update productos set zona = initcap(zona), area = 'Fruta';
insert into areas(restaurante_id,zona_id,nombre) select p.restaurante_id, z.id, 'Fruta' from productos p join zonas z on z.restaurante_id=p.restaurante_id and lower(z.nombre)=lower(p.zona)
 where not exists (select 1 from areas a where a.zona_id=z.id and a.nombre='Fruta');
update accesos set permisos = permisos || '{"catalogo":true}' where user_id='00000000-0000-0000-0000-00000000000c';
update productos set foto_url='https://x.test/f.jpg', formatos='["Caja","Media caja"]' where id='22222222-0000-0000-0000-000000000001';
create temp table r(k text primary key, j jsonb);
create function pg_temp.imp(a jsonb, s jsonb, rid uuid, apl boolean, sob boolean default false, ree boolean default false) returns jsonb language sql as
 $$ select catalogo_importar(a,s,rid,apl,sob,ree) $$;
select pg_temp.como('00000000-0000-0000-0000-00000000000a');

-- Vista previa: no cambia nada
create temp table antes as select (select md5(string_agg(p::text,'|' order by id)) from productos p) p, (select count(*) from articulos) a, (select count(*) from areas) ar, (select count(*) from articulos_historial) h;
insert into r select 'prev', pg_temp.imp('[{"fila":3,"nombre":"Croissant","id_sap":"498395","unidad":"Unidad","formatos":[{"nombre":"Caja","factor":24}],"no_traspasable":true},{"fila":4,"nombre":"Limones","id_sap":"100"}]',
 '[{"fila":3,"id_sap":"498395","restaurante":"bar UNO","zona":"cocina","area_pedidos":"Cámaras"},{"fila":4,"nombre":"Croissant","restaurante":"Bar Uno","zona":"Sala","area_mermas":"Bollería"},
   {"fila":5,"nombre":"Limones","area_pedidos":"Citricos","area_mermas":"cítricos","stock":"2,5"}]', null, false);
select pg_temp.espera((select j->'errores'='[]' and not (j->>'aplicado')::boolean from r where k='prev'), 'vista previa sin errores y sin aplicar');
select pg_temp.espera((select p=(select md5(string_agg(q::text,'|' order by id)) from productos q) and a=(select count(*) from articulos) and ar=(select count(*) from areas) and h=(select count(*) from articulos_historial) from antes), 'la vista previa no cambia nada');
select pg_temp.espera((select (j->'surtido'->>'n_nuevos')::int=4 and (j->'surtido'->>'n_cambian')::int=2 and (j->'surtido'->>'n_quitan')::int=0 from r where k='prev'), 'cuenta: 2 croissants + 2 limones nuevos, 2 limones se mueven '||(select j->'surtido' from r where k='prev')::text);

-- Aplicar lo mismo
insert into r select 'apl', pg_temp.imp('[{"fila":3,"nombre":"Croissant","id_sap":"498395","unidad":"Unidad","formatos":[{"nombre":"Caja","factor":24}],"no_traspasable":true},{"fila":4,"nombre":"Limones","id_sap":"100"}]',
 '[{"fila":3,"id_sap":"498395","restaurante":"bar UNO","zona":"cocina","area_pedidos":"Cámaras"},{"fila":4,"nombre":"Croissant","restaurante":"Bar Uno","zona":"Sala","area_mermas":"Bollería"},
   {"fila":5,"nombre":"Limones","area_pedidos":"Citricos","area_mermas":"cítricos","stock":"2,5"}]', null, true);
select pg_temp.espera((select (j->>'aplicado')::boolean and (j->'surtido')=(select j->'surtido' from r where k='prev') from r where k='apl'), 'aplica exactamente lo de la vista previa');
select pg_temp.espera((select no_traspasable from articulos where nombre='Croissant'), 'lee No_traspasable');
select pg_temp.espera((select uso='solo_pedidos' and formatos='["Caja"]' from productos where nombre='Croissant' and zona='Cocina' and activo), 'AREA_PEDIDOS sola → solo_pedidos');
select pg_temp.espera((select uso='mermas' from productos where nombre='Croissant' and zona='Sala' and activo), 'AREA_MERMAS sola → mermas');
select pg_temp.espera((select count(*)=4 and bool_and(uso='pedidos' and stock_objetivo=2.5) and count(distinct area)=1 from productos where nombre='Limones' and activo), 'sin restaurante ni zona → todos, Sala y Cocina; áreas iguales salvo tildes = una');
select pg_temp.espera((select foto_url is not null and formatos @> '["Media caja"]' and txt_norm(area)='citricos' from productos where id='22222222-0000-0000-0000-000000000001'), 'al cambiar de área conserva foto y formatos propios');
select pg_temp.espera((select count(*)=1 from admin_registro where accion='importar_catalogo'), 'queda en el historial de administración');
select pg_temp.espera((select count(*)=1 from productos where nombre='Pan' and activo), 'lo que no está en el Excel sigue');
-- Repetir: todo igual
insert into r select 'rep', pg_temp.imp('[]','[{"nombre":"Limones","area_pedidos":"Citricos","area_mermas":"Cítricos"}]', null, false);
select pg_temp.espera((select (j->'surtido'->>'iguales')::int=4 and (j->'surtido'->>'n_cambian')::int=0 and (j->'surtido'->>'n_nuevos')::int=0 from r where k='rep'), 'repetir no cambia nada');

-- Errores: no se aplica nada aunque haya filas buenas
insert into r select 'err', pg_temp.imp('[{"fila":3,"nombre":"Uno","id_sap":"1"},{"fila":4,"nombre":"Dos","id_sap":"1"},{"fila":5,"nombre":"Nada","baja":"Sí"}]',
 '[{"fila":3,"nombre":"Uno","area_pedidos":"X","restaurante":"Bar Tres"},{"fila":4,"nombre":"Uno","area_pedidos":"X","zona":"Terraza"},{"fila":5,"nombre":"Fantasma","area_pedidos":"X"},{"fila":6,"nombre":"Uno"},
   {"fila":7,"nombre":"Uno","id_sap":"498395","area_pedidos":"X"},{"fila":8,"nombre":"Uno","id_sap":"77","area_pedidos":"X"},{"fila":9,"nombre":"Uno","area_pedidos":"X","stock":"poco"},{"fila":10,"nombre":"Uno","area_pedidos":"X"}]', null, true);
select pg_temp.espera((select jsonb_array_length(j->'errores')=8 and not (j->>'aplicado')::boolean from r where k='err'), 'un error por fila mala: '||(select j->'errores' from r where k='err')::text);
select pg_temp.espera((select jsonb_array_length(j->'avisos')=1 from r where k='err'), 'baja de algo que no está: aviso, no error');
select pg_temp.espera(not exists (select 1 from articulos where nombre='Uno'), 'con errores no se aplica nada');

-- Restaurante: solo lo suyo
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
select pg_temp.falla($$select catalogo_importar('[]','[]',null,false)$$, 'un restaurante no importa el maestro');
select pg_temp.falla($$select catalogo_importar('[]','[]','11111111-0000-0000-0000-000000000002',false)$$, 'ni el surtido de otro');
select pg_temp.falla($$select catalogo_importar('[{"nombre":"Z"}]','[]','11111111-0000-0000-0000-000000000001',true)$$, 'ni la hoja Articulos');
insert into r select 'rest', pg_temp.imp('[]','[{"nombre":"Limones","zona":"Sala","area_pedidos":"Fruta"},{"nombre":"Limones","restaurante":"Bar Dos","zona":"Sala","area_pedidos":"Otra"}]','11111111-0000-0000-0000-000000000001', true, false, true);
select pg_temp.espera((select (j->>'aplicado')::boolean and (j->>'ajenas')::int=1 from r where k='rest'), 'ignora las filas de otros');
select pg_temp.espera((select count(*)=1 and min(area)='Fruta' from productos where restaurante_id='11111111-0000-0000-0000-000000000001' and activo), 'sustituir: solo queda lo del Excel');
select pg_temp.espera((select count(*)=2 from productos where restaurante_id='11111111-0000-0000-0000-000000000002' and activo), 'el otro restaurante no cambia');
select pg_temp.espera((select count(*)>=4 from productos where restaurante_id='11111111-0000-0000-0000-000000000001' and not activo), 'quitar = desactivar, no borrar');
-- Recuperar lo quitado
select pg_temp.imp('[]','[{"nombre":"Pan","zona":"Cocina","area_pedidos":"Fruta","area_mermas":"Fruta"}]','11111111-0000-0000-0000-000000000001', true) is not null;
select pg_temp.espera((select activo from productos where id='22222222-0000-0000-0000-000000000003') and (select count(*)=1 from productos where nombre='Pan'), 'vuelve a poner el mismo producto, no uno nuevo');
select pg_temp.como('00000000-0000-0000-0000-00000000000d');
select pg_temp.falla($$select catalogo_importar('[]','[]','11111111-0000-0000-0000-000000000001',false)$$, 'sin permiso de catálogo no');
-- Baja: también sale de los surtidos
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select pg_temp.imp('[{"nombre":"Limones","baja":"Sí"}]','[]',null,true) is not null;
select pg_temp.espera(not exists (select 1 from productos where nombre='Limones' and activo), 'dar de baja lo quita de los surtidos');
rollback;
