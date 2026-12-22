-- v22: marcar «Cargado en SAP»
begin;
\i tests/sql/_datos.sql
insert into ubicaciones(id,restaurante_id,nombre) values ('55555555-0000-0000-0000-000000000001','11111111-0000-0000-0000-000000000001','Restaurant');
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
create temp table iv as select inventario_abrir('55555555-0000-0000-0000-000000000001') i;
select inventario_contar((select i from iv), articulo_de('Pan'), 2);
select pg_temp.falla($$select sap_marcar('inventario',(select i from iv))$$, 'abierto no');
select inventario_estado((select i from iv), 'cerrado');
select sap_marcar('inventario',(select i from iv),true,'Laura');
select pg_temp.espera((select sap_por='Laura' and sap_at is not null from inventarios where id=(select i from iv)), 'inventario cargado, con quién');
select sap_marcar('inventario',(select i from iv),true,'Otra');
select pg_temp.espera((select sap_por='Laura' from inventarios where id=(select i from iv)), 'marcar dos veces respeta al primero');
select pg_temp.como('00000000-0000-0000-0000-00000000000d');
select pg_temp.falla($$select sap_marcar('inventario',(select i from iv),false)$$, 'sin permiso no');
select pg_temp.como('00000000-0000-0000-0000-00000000000a');
select inventario_estado((select i from iv), 'abierto');
select pg_temp.espera((select sap_at is null and sap_por is null from inventarios where id=(select i from iv)), 'al reabrir deja de estar cargado');
-- Mermas
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
select merma_registrar(jsonb_build_object('restaurante_id','11111111-0000-0000-0000-000000000001','nombre','Limones','cantidad',2,'motivo','01','zona','SALA'));
create temp table j as select id from mermas_jornadas;
select pg_temp.falla($$select sap_marcar('merma',(select id from j))$$, 'jornada abierta no');
select jornada_cerrar((select id from j), null);
select sap_marcar('merma',(select id from j));
select pg_temp.espera((select sap_at is not null from mermas_jornadas), 'jornada cargada');
select sap_marcar('merma',(select id from j),false);
select pg_temp.espera((select sap_at is null and sap_por is null from mermas_jornadas), 'se puede quitar');
-- Traspaso: quien envía, no quien recibe
select pg_temp.como(null);
insert into traspasos(id,origen_id,destino_id) values ('66666666-0000-0000-0000-000000000001','11111111-0000-0000-0000-000000000001','11111111-0000-0000-0000-000000000002');
select pg_temp.como('00000000-0000-0000-0000-00000000000c');
select pg_temp.falla($$select sap_marcar('traspaso','66666666-0000-0000-0000-000000000001')$$, 'sin permiso de traspasos no');
select pg_temp.como('00000000-0000-0000-0000-00000000000b');
select sap_marcar('traspaso','66666666-0000-0000-0000-000000000001');
select pg_temp.espera((select sap_at is not null from traspasos), 'traspaso cargado por el almacén');
select pg_temp.falla($$select sap_marcar('otro','66666666-0000-0000-0000-000000000001')$$, 'tipo no válido');
rollback;
