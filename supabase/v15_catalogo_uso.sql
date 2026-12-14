-- =====================================================================
--  v15 · Catálogo maestro con USO por producto (14/12/2026)
--  Idempotente: se puede ejecutar varias veces.
--
--  · productos.uso: 'pedidos' (Pedidos y mermas, lo normal) o 'mermas' (productos de venta:
--    cafés, copas, bocadillos, platos… Solo salen al anotar mermas; no en Nuevo pedido,
--    lista 86, traspasos ni en el inventario del almacén).
--  · productos.stock_objetivo: stock de referencia (viene del Excel de Natoo). La app aún no lo usa.
-- =====================================================================

alter table public.productos add column if not exists uso text not null default 'pedidos';
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'productos_uso_chk') then
    alter table public.productos add constraint productos_uso_chk check (uso in ('pedidos', 'mermas'));
  end if;
end $$;
alter table public.productos add column if not exists stock_objetivo numeric;

-- Inventario del almacén: el surtido sin los productos solo de mermas
create or replace function public.almacen_ubicacion(p_restaurante uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare uid uuid; nom text;
begin
  if not (es_almacen_de(p_restaurante) and permiso(p_restaurante, 'inventarios')) then raise exception 'Solo el almacén'; end if;
  select id into uid from ubicaciones where restaurante_id = p_restaurante and del_almacen and activo;
  if uid is null then
    nom := coalesce((select nombre from almacenes where id = almacen_de(p_restaurante)), 'Almacén');
    insert into ubicaciones (restaurante_id, nombre, del_almacen, orden)
    values (p_restaurante, nom || ' (almacén)', true, 999)
    on conflict (restaurante_id) where del_almacen and activo do nothing;
    select id into uid from ubicaciones where restaurante_id = p_restaurante and del_almacen and activo;
  end if;
  -- Surtido: un artículo una vez, con el área (sección) de pedidos
  insert into ubicacion_articulos (ubicacion_id, articulo_id, area, orden)
  select uid, s.articulo_id, s.area, 0 from (
    select distinct on (pr.articulo_id) pr.articulo_id, coalesce(nullif(trim(pr.area), ''), 'General') area
      from productos pr join articulos a on a.id = pr.articulo_id
     where pr.restaurante_id = p_restaurante and pr.activo and a.activo and pr.uso <> 'mermas'
     order by pr.articulo_id, pr.area nulls last) s
  on conflict (ubicacion_id, articulo_id) do update set area = excluded.area;
  delete from ubicacion_articulos ua where ua.ubicacion_id = uid
     and not exists (select 1 from productos pr where pr.restaurante_id = p_restaurante and pr.activo and pr.uso <> 'mermas' and pr.articulo_id = ua.articulo_id);
  return uid;
end $$;
