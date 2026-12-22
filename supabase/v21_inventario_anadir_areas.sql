-- =====================================================================
--  v21 · Añadir áreas a un inventario parcial abierto (22/12/2026). Idempotente.
--  Solo añade; si quedan todas, pasa a completo. Lo contado no cambia.
-- =====================================================================
create or replace function public.inventario_anadir_areas(p_inventario uuid, p_areas text[])
returns void language plpgsql security definer set search_path = public as $$
declare i inventarios; nuevas text[];
begin
  select * into i from inventarios where id = p_inventario for update;
  if not found or not permiso(i.restaurante_id, 'inventarios') then raise exception 'Sin permiso'; end if;
  if i.estado not in ('abierto', 'revision') then raise exception 'Este inventario está %: ya no se puede cambiar', i.estado; end if;
  if i.tipo <> 'parcial' then return; end if;
  if exists (select 1 from unnest(p_areas) a where not exists (select 1 from ubicacion_articulos ua where ua.ubicacion_id = i.ubicacion_id and ua.area = a)) then
    raise exception 'Esa área no existe en esta ubicación';
  end if;
  select array_agg(distinct a) into nuevas from unnest(coalesce(i.areas, '{}') || coalesce(p_areas, '{}')) a;
  if not exists (select 1 from ubicacion_articulos where ubicacion_id = i.ubicacion_id and area <> all(nuevas)) then
    update inventarios set tipo = 'completo', areas = null where id = p_inventario;
  else
    update inventarios set areas = nuevas where id = p_inventario;
  end if;
end $$;
revoke execute on function public.inventario_anadir_areas(uuid, text[]) from public, anon;
grant execute on function public.inventario_anadir_areas(uuid, text[]) to authenticated;
