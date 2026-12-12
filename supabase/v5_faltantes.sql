-- ============================================================
-- v5 · Lista 86 (faltantes)
--   · Una lista por restaurante. Cada entrada lleva su origen:
--       restaurante  → la apunta el personal del restaurante
--       almacen      → la apunta el almacén (no hay para servir)
--       albaran      → automática: el almacén marcó el artículo en rojo
--   · Sale de la lista a mano («Repuesto») o sola cuando un albarán
--     posterior sirve ese producto en verde.
--   · Se puede apuntar un producto del catálogo o un texto libre.
--   · productos.sin_stock pasa a ser «está en el 86» y lo mantiene un
--     trigger, así los avisos que ya existían (al pedir, en el almacén y
--     en el Resumen) siguen funcionando.
--   · Nada se borra: las entradas resueltas quedan como historial.
-- ============================================================

create table if not exists public.faltantes (
  id             uuid primary key default gen_random_uuid(),
  restaurante_id uuid not null references public.restaurantes(id) on delete cascade,
  producto_id    uuid references public.productos(id) on delete set null,
  nombre         text not null,
  zona           text,
  nota           text,
  origen         text not null default 'restaurante' check (origen in ('restaurante', 'almacen', 'albaran')),
  albaran_id     uuid references public.albaranes(id) on delete set null,
  albaran_numero text,
  creado         timestamptz not null default now(),
  creado_por     text,
  resuelto_at    timestamptz,
  resuelto_por   text,
  resuelto_como  text check (resuelto_como in ('manual', 'albaran'))
);
create unique index if not exists faltantes_activo_uq on public.faltantes (restaurante_id, lower(trim(nombre))) where resuelto_at is null;
create index if not exists faltantes_rest_idx on public.faltantes (restaurante_id, resuelto_at, creado desc);
create index if not exists faltantes_prod_idx on public.faltantes (producto_id) where resuelto_at is null;

-- Al apuntar: busca el producto del catálogo por nombre y completa autor y zona
create or replace function public.faltante_antes()
returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    new.nombre := trim(new.nombre);
    if new.nombre = '' then raise exception 'Escribe qué falta'; end if;
    if new.producto_id is null then
      select id into new.producto_id from productos
       where restaurante_id = new.restaurante_id and activo and lower(trim(nombre)) = lower(new.nombre)
       order by id limit 1;
    end if;
    if new.producto_id is not null then
      select nombre, coalesce(new.zona, zona) into new.nombre, new.zona from productos where id = new.producto_id;
    end if;
    new.creado_por := coalesce(new.creado_por, nombre_usuario());
    new.creado := now();
  end if;
  return new;
end $$;
drop trigger if exists faltante_antes on public.faltantes;
create trigger faltante_antes before insert on public.faltantes for each row execute function public.faltante_antes();

-- Mantiene productos.sin_stock = el producto tiene una entrada activa en el 86
create or replace function public.faltante_sync_producto()
returns trigger
language plpgsql security definer set search_path = public as $$
declare pid uuid; f faltantes;
begin
  foreach pid in array array[case when tg_op <> 'INSERT' then old.producto_id end, case when tg_op <> 'DELETE' then new.producto_id end] loop
    continue when pid is null;
    f := null;
    select * into f from faltantes where producto_id = pid and resuelto_at is null order by creado limit 1;
    update productos set sin_stock = f.id is not null, sin_stock_at = f.creado, sin_stock_por = f.creado_por
     where id = pid;
  end loop;
  return null;
end $$;
drop trigger if exists faltante_sync on public.faltantes;
create trigger faltante_sync after insert or update or delete on public.faltantes for each row execute function public.faltante_sync_producto();

-- ---------- Permisos ----------
-- Cualquiera con acceso al restaurante (su personal y el almacén) la ve y apunta.
alter table public.faltantes enable row level security;
revoke all on public.faltantes from anon;
grant select on public.faltantes to authenticated;
do $$
declare pol text;
begin
  for pol in select policyname from pg_policies where schemaname = 'public' and tablename = 'faltantes' loop
    execute format('drop policy if exists %I on public.faltantes', pol);
  end loop;
  create policy "leer" on public.faltantes for select to authenticated using (public.permiso(restaurante_id, 'ver'));
end $$;
-- Escribir solo a través de las funciones de abajo

-- Apuntar en el 86. Si el producto ya está, no se duplica.
-- p_restaurantes: el almacén puede apuntarlo en varios restaurantes a la vez
-- (en los que tienen un producto con ese nombre, o en todos si es texto libre).
create or replace function public.faltante_anadir(p_restaurantes uuid[], p_nombre text, p_nota text default null, p_origen text default 'restaurante')
returns integer
language plpgsql security definer set search_path = public as $$
declare n integer; con_producto boolean; clave text := case when p_origen = 'almacen' then 'almacen' else 'ver' end;
begin
  if p_origen not in ('restaurante', 'almacen') then raise exception 'Origen no válido'; end if;
  if coalesce(trim(p_nombre), '') = '' then raise exception 'Escribe qué falta'; end if;
  if array_length(p_restaurantes, 1) = 1 and not permiso(p_restaurantes[1], clave) then
    raise exception 'No tienes permiso en este restaurante';
  end if;
  -- ¿Existe en el catálogo de alguno? Entonces (si son varios) solo se apunta donde existe
  select exists (select 1 from productos where restaurante_id = any(p_restaurantes) and activo and lower(trim(nombre)) = lower(trim(p_nombre)))
    into con_producto;
  insert into faltantes (restaurante_id, nombre, nota, origen)
  select r, trim(p_nombre), nullif(trim(coalesce(p_nota, '')), ''), p_origen
    from unnest(p_restaurantes) r
   where permiso(r, clave)
     and (not con_producto or array_length(p_restaurantes, 1) = 1
          or exists (select 1 from productos where restaurante_id = r and activo and lower(trim(nombre)) = lower(trim(p_nombre))))
  on conflict (restaurante_id, lower(trim(nombre))) where resuelto_at is null do nothing;
  get diagnostics n = row_count;
  return n;
end $$;

-- Quitar del 86 («Repuesto»). Queda en el historial.
create or replace function public.faltante_resolver(p_ids uuid[])
returns integer
language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  update faltantes set resuelto_at = now(), resuelto_por = nombre_usuario(), resuelto_como = 'manual'
   where id = any(p_ids) and resuelto_at is null and permiso(restaurante_id, 'ver');
  get diagnostics n = row_count;
  return n;
end $$;

-- Volver a poner en el 86 una entrada que se quitó por error
create or replace function public.faltante_reabrir(p_id uuid)
returns void
language plpgsql security definer set search_path = public as $$
declare f faltantes;
begin
  select * into f from faltantes where id = p_id and permiso(restaurante_id, 'ver');
  if not found then raise exception 'No encontrado'; end if;
  if exists (select 1 from faltantes where restaurante_id = f.restaurante_id and resuelto_at is null and lower(trim(nombre)) = lower(trim(f.nombre))) then
    raise exception 'Ya está en el 86';
  end if;
  update faltantes set resuelto_at = null, resuelto_por = null, resuelto_como = null where id = p_id;
end $$;

-- ---------- Automático con los albaranes ----------
-- Rojo  → entra en el 86 del restaurante (origen «albaran»)
-- Verde → si estaba en el 86, sale (resuelto_como «albaran»)
-- Ámbar → no cambia la lista (ya queda avisado en el albarán)
create or replace function public.faltantes_desde_albaran()
returns trigger
language plpgsql security definer set search_path = public as $$
declare quien text := coalesce(new.preparado_por_nombre, nombre_usuario());
begin
  insert into faltantes (restaurante_id, producto_id, nombre, zona, origen, albaran_id, albaran_numero, creado_por)
  select distinct on (lower(trim(e->>'nombre')))
         new.restaurante_id, case when e->>'producto_id' ~ '^[0-9a-f-]{36}$' then (e->>'producto_id')::uuid end,
         e->>'nombre', nullif(e->>'zona', ''), 'albaran', new.id, new.numero, quien
    from jsonb_array_elements(coalesce(new.items::jsonb, '[]'::jsonb)) e
   where e->>'color' = 'red' and coalesce(trim(e->>'nombre'), '') <> ''
  on conflict (restaurante_id, lower(trim(nombre))) where resuelto_at is null do nothing;
  update faltantes f set resuelto_at = now(), resuelto_por = quien, resuelto_como = 'albaran'
   where f.restaurante_id = new.restaurante_id and f.resuelto_at is null
     and exists (select 1 from jsonb_array_elements(coalesce(new.items::jsonb, '[]'::jsonb)) e
                  where e->>'color' = 'green'
                    and (f.producto_id::text = e->>'producto_id' or lower(trim(f.nombre)) = lower(trim(e->>'nombre'))));
  return null;
end $$;
drop trigger if exists faltantes_albaran on public.albaranes;
create trigger faltantes_albaran after insert on public.albaranes for each row execute function public.faltantes_desde_albaran();

-- ---------- El «sin stock» del almacén pasa por el 86 ----------
-- Misma firma que en v4: ubicación y código se guardan igual; sin stock
-- ahora apunta o quita el producto del 86 de cada restaurante.
create or replace function public.almacen_producto(p_producto uuid, p_cambios jsonb)
returns integer
language plpgsql security definer set search_path = public as $$
declare r uuid; nom text; n integer; ss boolean; ids uuid[];
begin
  select restaurante_id, lower(trim(nombre)) into r, nom from productos where id = p_producto;
  if r is null then raise exception 'Producto no encontrado'; end if;
  if not (permiso(r, 'almacen') or permiso(r, 'catalogo')) then raise exception 'Sin permiso para este producto'; end if;
  select array_agg(p.id) into ids from productos p
   where p.activo and lower(trim(p.nombre)) = nom
     and (p.id = p_producto or permiso(p.restaurante_id, 'almacen') or permiso(p.restaurante_id, 'catalogo'));
  update productos p set
    ubicacion     = case when p_cambios ? 'ubicacion' then nullif(trim(p_cambios->>'ubicacion'), '') else p.ubicacion end,
    codigo_barras = case when p_cambios ? 'codigo_barras' then nullif(trim(p_cambios->>'codigo_barras'), '') else p.codigo_barras end
  where p.id = any(ids);
  n := coalesce(array_length(ids, 1), 0);
  if p_cambios ? 'sin_stock' then
    ss := (p_cambios->>'sin_stock')::boolean;
    if ss then
      insert into faltantes (restaurante_id, producto_id, nombre, origen)
      select p.restaurante_id, p.id, p.nombre, case when permiso(p.restaurante_id, 'almacen') then 'almacen' else 'restaurante' end
        from productos p where p.id = any(ids)
      on conflict (restaurante_id, lower(trim(nombre))) where resuelto_at is null do nothing;
    else
      update faltantes set resuelto_at = now(), resuelto_por = nombre_usuario(), resuelto_como = 'manual'
       where resuelto_at is null and producto_id = any(ids);
    end if;
  end if;
  return n;
end $$;

-- Lo que ya estaba marcado sin stock entra en el 86 como «almacen»
insert into public.faltantes (restaurante_id, producto_id, nombre, zona, origen, creado_por)
select p.restaurante_id, p.id, p.nombre, p.zona, 'almacen', p.sin_stock_por
  from public.productos p
 where p.sin_stock and p.activo
   and not exists (select 1 from public.faltantes f where f.producto_id = p.id and f.resuelto_at is null)
on conflict do nothing;

-- ---------- Notificación cuando algo entra en el 86 ----------
-- A todos los que tienen acceso a ese restaurante (personal, almacén y maestros),
-- menos a quien lo apuntó. Lo que entra a la vez (un albarán con varios rojos,
-- o el almacén apuntando en varios restaurantes) va en una sola notificación.
create or replace function public.push_faltantes()
returns trigger language plpgsql security definer set search_path = public as $$
declare m record; yo uuid := auth.uid();
begin
  for m in
    with dest as (
      select n.restaurante_id, n.nombre, n.origen, n.albaran_numero, u.user_id
        from nuevos n
        cross join lateral (
          select a.user_id from accesos a where a.restaurante_id = n.restaurante_id
          union select r.owner_id from restaurantes r where r.id = n.restaurante_id and r.owner_id is not null
          union select s.user_id from superadmins s) u
       where n.resuelto_at is null and u.user_id is distinct from yo),
    por_usuario as (
      select d.user_id,
             case when count(distinct d.restaurante_id) = 1 then 'Lista 86 · ' || min(r.nombre) else 'Lista 86' end as titulo,
             'Falta: ' || string_agg(distinct d.nombre, ', ')
               || case when count(distinct d.restaurante_id) > 1 then ' (' || string_agg(distinct r.nombre, ', ') || ')' else '' end
               || coalesce(' · no servido en ' || max(d.albaran_numero), '') as cuerpo
        from dest d join restaurantes r on r.id = d.restaurante_id
       group by d.user_id)
    select titulo, cuerpo, array_agg(user_id) as usuarios from por_usuario group by titulo, cuerpo
  loop
    perform avisar_push(m.usuarios, m.titulo, m.cuerpo, 'f86-' || md5(m.titulo || m.cuerpo));
  end loop;
  return null;
exception when others then
  raise warning 'push_faltantes: %', sqlerrm;   -- un fallo de avisos nunca impide apuntar
  return null;
end $$;
drop trigger if exists push_faltantes on public.faltantes;
create trigger push_faltantes after insert on public.faltantes referencing new table as nuevos
  for each statement execute function public.push_faltantes();

-- Resumen: el contador «sin stock» pasa a contar las entradas activas del 86
create or replace function public.resumen_panel(p_restaurantes uuid[])
returns json
language plpgsql security definer set search_path = public stable as $$
declare ids uuid[]; hoy timestamptz := date_trunc('day', now() at time zone 'Europe/Madrid') at time zone 'Europe/Madrid';
begin
  select array_agg(x) into ids from unnest(p_restaurantes) x where permiso(x, 'informes');
  if ids is null then raise exception 'No tienes permiso de informes'; end if;
  return json_build_object(
    'restaurantes', (select coalesce(json_agg(t order by t.nombre), '[]') from (
        select r.id, r.nombre, r.logo_url, r.color,
          (select count(*) from pedidos p where p.restaurante_id = r.id and p.creado >= hoy and p.estado <> 'cancelado') as pedidos_hoy,
          (select count(*) from pedidos p where p.restaurante_id = r.id and p.estado = 'pendiente' and p.preparando_at is null) as sin_empezar,
          (select count(*) from pedidos p where p.restaurante_id = r.id and p.estado = 'pendiente' and p.preparando_at is not null) as en_preparacion,
          (select count(*) from albaranes a where a.restaurante_id = r.id and a.pedido_id is not null and a.recibido_at is null) as sin_confirmar,
          (select count(*) from albaranes a where a.restaurante_id = r.id and a.recibido_at > now() - interval '7 days'
              and exists (select 1 from jsonb_array_elements(coalesce(a.recepcion, '[]'::jsonb)) x where x->>'ok' = 'false')) as incidencias_7d,
          (select count(*) from pedidos p, jsonb_array_elements(p.items::jsonb) e where p.restaurante_id = r.id
              and p.creado > now() - interval '7 days' and p.estado <> 'cancelado' and e->>'color' = 'red') as faltas_7d,
          (select count(*) from faltantes fa where fa.restaurante_id = r.id and fa.resuelto_at is null) as sin_stock,
          (select count(*) from caducidades c where c.restaurante_id = r.id and c.estado = 'pendiente' and c.fecha < current_date) as caducados,
          (select count(*) from caducidades c where c.restaurante_id = r.id and c.estado = 'pendiente' and c.fecha between current_date and current_date + 3) as caducan_pronto
        from restaurantes r where r.id = any(ids)) t),
    'avisos', (select coalesce(json_agg(v order by v.prioridad, v.fecha desc), '[]') from (
        select 1 as prioridad, 'incidencia' as tipo, a.restaurante_id, a.recibido_at as fecha, a.id::text as ref,
               'Recepción con incidencias · ' || a.numero || coalesce(' · ' || a.recibido_por_nombre, '') as texto,
               (select string_agg(coalesce(it->>'nombre', '?') || coalesce(': ' || nullif(x->>'nota', ''), ''), ' · ')
                  from jsonb_array_elements(coalesce(a.recepcion, '[]'::jsonb)) x
                  left join lateral (select a.items::jsonb -> ((x->>'idx')::int) as it) i on true
                 where x->>'ok' = 'false') as detalle
          from albaranes a where a.restaurante_id = any(ids) and a.recibido_at > now() - interval '7 days'
           and exists (select 1 from jsonb_array_elements(coalesce(a.recepcion, '[]'::jsonb)) x where x->>'ok' = 'false')
        union all
        select 2, 'sin_empezar', p.restaurante_id, p.creado, p.id::text,
               'Pedido sin empezar desde hace ' || floor(extract(epoch from now() - p.creado) / 3600) || ' h · ' || coalesce(p.origen, p.pv_nombre, ''),
               coalesce(p.creado_por_nombre, '')
          from pedidos p where p.restaurante_id = any(ids) and p.estado = 'pendiente' and p.preparando_at is null
           and p.creado < now() - interval '2 hours'
        union all
        select 2, 'sin_confirmar', a.restaurante_id, a.creado, a.id::text,
               'Servido y sin confirmar la recepción · ' || a.numero, coalesce(a.pv_nombre, '')
          from albaranes a where a.restaurante_id = any(ids) and a.pedido_id is not null and a.recibido_at is null
           and a.creado < now() - interval '24 hours' and a.creado > now() - interval '30 days'
        union all
        select 3, 'caducado', c.restaurante_id, c.fecha::timestamptz, c.id::text,
               'Caducado sin resolver · ' || c.producto, coalesce(c.cantidad::text || ' ' || coalesce(c.unidad, ''), '')
          from caducidades c where c.restaurante_id = any(ids) and c.estado = 'pendiente' and c.fecha < current_date
      ) v)
  );
end $$;

do $$
declare f text;
begin
  foreach f in array array[
    'public.faltante_anadir(uuid[], text, text, text)',
    'public.faltante_resolver(uuid[])',
    'public.faltante_reabrir(uuid)',
    'public.almacen_producto(uuid, jsonb)'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
  begin alter publication supabase_realtime add table public.faltantes; exception when duplicate_object then null; end;
end $$;

notify pgrst, 'reload schema';

-- ---------- Estado de gestión de cada faltante ----------
-- pendiente (sin gestionar) · por_pedir (pendiente de pedir) · pedido (pedido realizado) · en_camino
-- proveedor (sin stock en proveedor) · descatalogado
alter table public.faltantes
  add column if not exists estado     text not null default 'pendiente',
  add column if not exists estado_at  timestamptz,
  add column if not exists estado_por text;
alter table public.faltantes drop constraint if exists faltantes_estado_chk;
alter table public.faltantes add constraint faltantes_estado_chk
  check (estado in ('pendiente', 'por_pedir', 'pedido', 'en_camino', 'proveedor', 'descatalogado'));

create or replace function public.faltante_estado(p_ids uuid[], p_estado text)
returns integer
language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  if p_estado not in ('pendiente', 'por_pedir', 'pedido', 'en_camino', 'proveedor', 'descatalogado') then raise exception 'Estado no válido'; end if;
  update faltantes set estado = p_estado, estado_at = now(), estado_por = nombre_usuario()
   where id = any(p_ids) and resuelto_at is null and permiso(restaurante_id, 'ver');
  get diagnostics n = row_count;
  return n;
end $$;
revoke execute on function public.faltante_estado(uuid[], text) from public, anon;
grant execute on function public.faltante_estado(uuid[], text) to authenticated;
notify pgrst, 'reload schema';
