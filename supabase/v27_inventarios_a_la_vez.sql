-- =====================================================================
--  v27 · Varios inventarios parciales a la vez en la misma ubicación, uno por área (22/12/2026). Idempotente.
--  Antes solo podía haber uno abierto por ubicación: quien entraba después veía el del otro y no podía contar su área.
--  Regla: dos abiertos no comparten área; un completo las ocupa todas.
-- =====================================================================
drop index if exists public.inventarios_abierto_uq;
create index if not exists inventarios_abiertos_idx on public.inventarios (ubicacion_id) where estado in ('abierto', 'revision');

create or replace function public.inventario_sin_choque()
returns trigger language plpgsql security definer set search_path = public as $$
declare o inventarios;
begin
  if new.estado not in ('abierto', 'revision') then return new; end if;
  perform 1 from ubicaciones where id = new.ubicacion_id for update;   -- de uno en uno por ubicación
  select * into o from inventarios i
   where i.ubicacion_id = new.ubicacion_id and i.id <> new.id and i.estado in ('abierto', 'revision')
     and (i.areas is null or new.areas is null or i.areas && new.areas)
   order by i.creado limit 1;
  if found then
    if o.areas is null then raise exception 'Ya hay un inventario completo abierto en esta ubicación';
    elsif new.areas is null then raise exception 'Ya se está contando % por separado. Cierra ese inventario o elige solo las áreas que faltan', array_to_string(o.areas, ', ');
    else raise exception '% ya se está contando en otro inventario abierto', array_to_string(array(select unnest(o.areas) intersect select unnest(new.areas) order by 1), ', ');
    end if;
  end if;
  return new;
end $$;
revoke execute on function public.inventario_sin_choque() from public, anon, authenticated;
drop trigger if exists inventario_sin_choque on public.inventarios;
create trigger inventario_sin_choque before insert or update of estado, tipo, areas, ubicacion_id on public.inventarios
  for each row execute function public.inventario_sin_choque();

create or replace function public.inventario_abrir(p_ubicacion uuid, p_tipo text default 'completo', p_areas text[] default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare u ubicaciones; iid uuid; par boolean := p_tipo = 'parcial';
begin
  select * into u from ubicaciones where id = p_ubicacion and activo for update;
  if not found then raise exception 'Ubicación no encontrada'; end if;
  if not permiso(u.restaurante_id, 'inventarios') then raise exception 'No tienes permiso de inventarios'; end if;
  if par and coalesce(cardinality(p_areas), 0) = 0 then raise exception 'Elige al menos un área'; end if;
  -- Si ya hay uno abierto con todo lo que se pide, se entra en ese
  select id into iid from inventarios
   where ubicacion_id = p_ubicacion and estado in ('abierto', 'revision') and (areas is null or (par and p_areas <@ areas)) limit 1;
  if iid is not null then return iid; end if;
  insert into inventarios (restaurante_id, ubicacion_id, ubicacion_nombre, centro_sap, tipo, areas, creado_por)
  select u.restaurante_id, u.id, u.nombre, coalesce(u.centro_sap, r.centro_sap),
         case when par then 'parcial' else 'completo' end, case when par then p_areas end, nombre_usuario()
    from restaurantes r where r.id = u.restaurante_id
  returning id into iid;
  return iid;
end $$;

create or replace function public.inventario_estado(p_inventario uuid, p_estado text)
returns void language plpgsql security definer set search_path = public as $$
declare i inventarios; quien text := nombre_usuario();
begin
  select * into i from inventarios where id = p_inventario for update;
  if not found or not permiso(i.restaurante_id, 'inventarios') then raise exception 'Sin permiso'; end if;
  if p_estado = 'revision' and i.estado = 'abierto' then
    update inventarios set estado = 'revision', revision_at = now(), revision_por = quien where id = p_inventario;
  elsif p_estado = 'abierto' and i.estado = 'revision' then
    update inventarios set estado = 'abierto' where id = p_inventario;
  elsif p_estado = 'cerrado' and i.estado in ('abierto', 'revision') then
    if not exists (select 1 from inventario_lineas where inventario_id = p_inventario) then raise exception 'No hay nada contado'; end if;
    update inventarios set estado = 'cerrado', cerrado_at = now(), cerrado_por = quien where id = p_inventario;
  elsif p_estado = 'abierto' and i.estado = 'cerrado' then
    if not (permiso(i.restaurante_id, 'catalogo') or es_superadmin()) then raise exception 'Solo un responsable puede reabrir un inventario cerrado'; end if;
    -- Que no choque con otro abierto lo comprueba inventario_sin_choque
    update inventarios set estado = 'abierto', reabierto_at = now(), reabierto_por = quien, cerrado_at = null, cerrado_por = null where id = p_inventario;
  elsif p_estado = 'anulado' and i.estado <> 'anulado' then
    if i.estado = 'cerrado' and not (permiso(i.restaurante_id, 'catalogo') or es_superadmin()) then
      raise exception 'Solo un responsable puede anular un inventario cerrado';
    end if;
    update inventarios set estado = 'anulado', anulado_at = now(), anulado_por = quien where id = p_inventario;
  else
    raise exception 'No se puede pasar de % a %', i.estado, p_estado;
  end if;
end $$;
