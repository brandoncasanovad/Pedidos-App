-- =====================================================================
--  v12 · Persona («¿Quién eres?») en los recuentos de inventario
--  Idempotente. Cada línea guarda quién la contó por última vez (además de la cuenta).
-- =====================================================================
alter table public.inventario_lineas add column if not exists persona text;

drop function if exists public.inventario_contar(uuid, uuid, numeric, text, numeric, boolean);
create or replace function public.inventario_contar(p_inventario uuid, p_articulo uuid, p_cantidad numeric, p_formato text default null,
                                                    p_factor numeric default null, p_sin_stock boolean default false, p_persona text default null)
returns void language plpgsql security definer set search_path = public as $$
declare i inventarios; a articulos; ar text;
begin
  select * into i from inventarios where id = p_inventario;
  if not found or not permiso(i.restaurante_id, 'inventarios') then raise exception 'Sin permiso'; end if;
  if i.estado not in ('abierto', 'revision') then raise exception 'Este inventario está %: ya no se puede cambiar', i.estado; end if;
  if p_cantidad is null and not coalesce(p_sin_stock, false) then
    delete from inventario_lineas where inventario_id = p_inventario and articulo_id = p_articulo;
    return;
  end if;
  select * into a from articulos where id = p_articulo;
  select area into ar from ubicacion_articulos where ubicacion_id = i.ubicacion_id and articulo_id = p_articulo;
  insert into inventario_lineas (inventario_id, articulo_id, nombre, id_sap, codigo, area, unidad, cantidad, formato, factor, sin_stock, actualizado, actualizado_por, persona)
  values (p_inventario, p_articulo, a.nombre, a.id_sap, a.codigo, coalesce(ar, 'Sin área'), a.unidad,
          case when coalesce(p_sin_stock, false) then 0 else greatest(coalesce(p_cantidad, 0), 0) end,
          coalesce(nullif(trim(coalesce(p_formato, '')), ''), a.unidad), p_factor, coalesce(p_sin_stock, false), now(), nombre_usuario(),
          nullif(trim(coalesce(p_persona, '')), ''))
  on conflict (inventario_id, articulo_id) do update set
    cantidad = excluded.cantidad, formato = excluded.formato, factor = excluded.factor, sin_stock = excluded.sin_stock,
    nombre = excluded.nombre, id_sap = excluded.id_sap, codigo = excluded.codigo, area = excluded.area, unidad = excluded.unidad,
    actualizado = now(), actualizado_por = excluded.actualizado_por, persona = excluded.persona;
end $$;
revoke execute on function public.inventario_contar(uuid, uuid, numeric, text, numeric, boolean, text) from public, anon;
grant execute on function public.inventario_contar(uuid, uuid, numeric, text, numeric, boolean, text) to authenticated;
