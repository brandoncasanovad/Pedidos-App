-- ============================================================
-- v4 · Operativa diaria
--   · Productos: foto, código de barras, ubicación en almacén y "sin stock"
--   · Almacén puede marcar sin stock / ubicación / código (se aplica al mismo
--     producto en todos los restaurantes que sirve)
--   · Estadísticas: pedidos habituales, consumo, resumen y avisos
--   · Permiso nuevo "informes" para usuarios de restaurante
-- ============================================================

alter table public.productos
  add column if not exists foto_url       text,
  add column if not exists codigo_barras  text,
  add column if not exists ubicacion      text,
  add column if not exists sin_stock      boolean not null default false,
  add column if not exists sin_stock_at   timestamptz,
  add column if not exists sin_stock_por  text;
create index if not exists productos_codigo_idx on public.productos (restaurante_id, codigo_barras) where codigo_barras is not null;

-- ---------- Permiso "informes" ----------
create or replace function public.permiso(p_restaurante uuid, p_clave text)
returns boolean
language sql security definer set search_path = public stable as $$
  select es_superadmin()
      or exists (select 1 from restaurantes r where r.id = p_restaurante and r.owner_id = auth.uid() and r.activo)
      or exists (select 1 from accesos a join restaurantes r on r.id = a.restaurante_id
                  where a.user_id = auth.uid() and a.restaurante_id = p_restaurante and r.activo
                    and case p_clave
                          when 'ver'          then true
                          when 'almacen'      then a.tipo = 'almacen'
                          when 'albaranes'    then a.tipo = 'almacen' or coalesce((a.permisos->>'albaranes')::boolean, false)
                          when 'caducidades'  then a.tipo = 'almacen' or coalesce((a.permisos->>'caducidades')::boolean, false)
                          else a.tipo = 'restaurante' and coalesce((a.permisos->>p_clave)::boolean, false)
                        end);
$$;

create or replace function public.admin_guardar_accesos(uid uuid, p_tipo text, p_restaurantes uuid[], p_permisos jsonb)
returns void
language plpgsql security definer set search_path = public as $$
begin
  if p_tipo not in ('restaurante', 'almacen') then raise exception 'Tipo de usuario no válido'; end if;
  if coalesce(array_length(p_restaurantes, 1), 0) = 0 then raise exception 'Elige al menos un restaurante'; end if;
  if p_tipo = 'restaurante' and array_length(p_restaurantes, 1) <> 1 then
    raise exception 'Un usuario de restaurante pertenece a un solo restaurante';
  end if;
  delete from accesos where user_id = uid;
  insert into accesos (user_id, restaurante_id, tipo, permisos)
  select uid, r, p_tipo,
         case when p_tipo = 'restaurante' then
           jsonb_build_object(
             'pedidos',      coalesce((p_permisos->>'pedidos')::boolean, true),
             'albaranes',    coalesce((p_permisos->>'albaranes')::boolean, false),
             'catalogo',     coalesce((p_permisos->>'catalogo')::boolean, false),
             'personalizar', coalesce((p_permisos->>'personalizar')::boolean, false),
             'caducidades',  coalesce((p_permisos->>'caducidades')::boolean, false),
             'informes',     coalesce((p_permisos->>'informes')::boolean, false))
         else '{}'::jsonb end
    from unnest(p_restaurantes) r;
  update auth.users set raw_user_meta_data = coalesce(raw_user_meta_data, '{}'::jsonb) || jsonb_build_object('tipo', p_tipo, 'maestro', false)
   where id = uid;
end $$;
revoke execute on function public.admin_guardar_accesos(uuid, text, uuid[], jsonb) from public, anon, authenticated;

-- ---------- Almacén: sin stock / ubicación / código de barras ----------
-- Se aplica al producto con el mismo nombre en todos los restaurantes donde
-- quien lo cambia tiene acceso de almacén (o de catálogo).
create or replace function public.almacen_producto(p_producto uuid, p_cambios jsonb)
returns integer
language plpgsql security definer set search_path = public as $$
declare r uuid; nom text; n integer; ss boolean;
begin
  select restaurante_id, lower(trim(nombre)) into r, nom from productos where id = p_producto;
  if r is null then raise exception 'Producto no encontrado'; end if;
  if not (permiso(r, 'almacen') or permiso(r, 'catalogo')) then raise exception 'Sin permiso para este producto'; end if;
  ss := (p_cambios->>'sin_stock')::boolean;
  update productos p set
    sin_stock     = case when p_cambios ? 'sin_stock' then ss else p.sin_stock end,
    sin_stock_at  = case when p_cambios ? 'sin_stock' then case when ss then now() end else p.sin_stock_at end,
    sin_stock_por = case when p_cambios ? 'sin_stock' then case when ss then nombre_usuario() end else p.sin_stock_por end,
    ubicacion     = case when p_cambios ? 'ubicacion' then nullif(trim(p_cambios->>'ubicacion'), '') else p.ubicacion end,
    codigo_barras = case when p_cambios ? 'codigo_barras' then nullif(trim(p_cambios->>'codigo_barras'), '') else p.codigo_barras end
  where p.activo and lower(trim(p.nombre)) = nom
    and (p.id = p_producto or permiso(p.restaurante_id, 'almacen') or permiso(p.restaurante_id, 'catalogo'));
  get diagnostics n = row_count;
  return n;
end $$;

-- Productos de varios restaurantes (para el almacén: ubicación, código, foto, sin stock)
create or replace function public.productos_almacen(p_restaurantes uuid[])
returns table (id uuid, restaurante_id uuid, nombre text, zona text, area text, foto_url text,
               codigo_barras text, ubicacion text, sin_stock boolean, sin_stock_at timestamptz, sin_stock_por text)
language sql security definer set search_path = public stable as $$
  select p.id, p.restaurante_id, p.nombre, p.zona, p.area, p.foto_url, p.codigo_barras, p.ubicacion,
         p.sin_stock, p.sin_stock_at, p.sin_stock_por
    from productos p
   where p.activo and p.restaurante_id = any(p_restaurantes) and permiso(p.restaurante_id, 'ver');
$$;

-- ---------- Lo habitual: cuánto suele pedir cada zona de cada producto (60 días) ----------
create or replace function public.habitual(p_restaurantes uuid[])
returns table (restaurante_id uuid, origen text, producto_id uuid, nombre text, veces bigint, media numeric, maximo numeric, ultima timestamptz)
language sql security definer set search_path = public stable as $$
  select p.restaurante_id, coalesce(p.origen, ''), (e->>'producto_id')::uuid, max(e->>'nombre'),
         count(distinct p.id), round(avg((e->>'cantidad')::numeric), 2), max((e->>'cantidad')::numeric), max(p.creado)
    from pedidos p, jsonb_array_elements(p.items::jsonb) e
   where p.restaurante_id = any(p_restaurantes) and permiso(p.restaurante_id, 'ver')
     and p.estado <> 'cancelado' and p.creado > now() - interval '60 days'
     and e->>'producto_id' ~ '^[0-9a-f-]{36}$' and e->>'cantidad' ~ '^[0-9.]+$'
   group by 1, 2, 3;
$$;

-- ---------- Consumo (informes) ----------
create or replace function public.consumo(p_restaurantes uuid[], p_desde timestamptz, p_hasta timestamptz)
returns table (restaurante_id uuid, restaurante text, zona text, area text, producto text, formato text,
               pedidos bigint, cantidad numeric, sin_stock bigint, parcial bigint, servido numeric)
language sql security definer set search_path = public stable as $$
  select p.restaurante_id, r.nombre, coalesce(e->>'zona', ''), coalesce(e->>'area', ''), e->>'nombre',
         coalesce(e->>'formato', e->>'unidad', 'ud'),
         count(distinct p.id),
         sum(case when e->>'cantidad' ~ '^[0-9.]+$' then (e->>'cantidad')::numeric else 0 end),
         count(*) filter (where e->>'color' = 'red'),
         count(*) filter (where e->>'color' = 'amber'),
         sum(case when e->>'color' = 'red' or e->>'cantidad' !~ '^[0-9.]+$' then 0 else (e->>'cantidad')::numeric end)
    from pedidos p join restaurantes r on r.id = p.restaurante_id, jsonb_array_elements(p.items::jsonb) e
   where p.restaurante_id = any(p_restaurantes) and permiso(p.restaurante_id, 'informes')
     and p.estado <> 'cancelado' and p.creado >= p_desde and p.creado < p_hasta
   group by 1, 2, 3, 4, 5, 6;
$$;

-- ---------- Resumen para el responsable ----------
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
          (select count(*) from productos pr where pr.restaurante_id = r.id and pr.activo and pr.sin_stock) as sin_stock,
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

-- ---------- Recepción con incidencias → aviso al responsable ----------
create or replace function public.push_incidencia()
returns trigger language plpgsql security definer set search_path = public as $$
declare dest uuid[]; rnom text; n integer;
begin
  if new.recibido_at is not null and old.recibido_at is null then
    select count(*) into n from jsonb_array_elements(coalesce(new.recepcion, '[]'::jsonb)) x where x->>'ok' = 'false';
    if n > 0 then
      select array_agg(distinct u) into dest from (
        select user_id u from superadmins
        union select a.user_id from accesos a where a.restaurante_id = new.restaurante_id and a.tipo = 'restaurante'
                                              and coalesce((a.permisos->>'informes')::boolean, false)) s;
      select nombre into rnom from restaurantes where id = new.restaurante_id;
      if dest is not null then
        perform avisar_push(dest, 'Incidencia en recepción · ' || coalesce(rnom, ''),
          new.numero || ': ' || n || ' artículo(s) no llegaron bien' || coalesce(' · ' || new.recibido_por_nombre, ''),
          'incidencia-' || new.id);
      end if;
    end if;
  end if;
  return new;
end $$;
drop trigger if exists push_incidencia on public.albaranes;
create trigger push_incidencia after update of recibido_at on public.albaranes for each row execute function public.push_incidencia();

-- ---------- Permisos de ejecución ----------
do $$
declare f text;
begin
  foreach f in array array[
    'public.almacen_producto(uuid, jsonb)',
    'public.productos_almacen(uuid[])',
    'public.habitual(uuid[])',
    'public.consumo(uuid[], timestamptz, timestamptz)',
    'public.resumen_panel(uuid[])'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;

-- Los cambios de catálogo (sin stock) llegan en tiempo real a los restaurantes
do $$
begin
  begin alter publication supabase_realtime add table public.productos; exception when duplicate_object or undefined_object then null; end;
end $$;

notify pgrst, 'reload schema';

-- ---------- Fotos de productos (Supabase Storage, bucket público "productos") ----------
-- Ruta: <restaurante_id>/<producto_id>-<marca>.jpg · solo sube quien gestiona el catálogo
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('productos', 'productos', true, 1048576, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = true, file_size_limit = 1048576, allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp'];

create or replace function public.puede_foto(p_nombre text)
returns boolean language plpgsql security definer set search_path = public stable as $$
declare r uuid;
begin
  begin r := split_part(p_nombre, '/', 1)::uuid; exception when others then return false; end;
  return permiso(r, 'catalogo');
end $$;
grant execute on function public.puede_foto(text) to authenticated;

drop policy if exists productos_fotos_subir on storage.objects;
drop policy if exists productos_fotos_cambiar on storage.objects;
drop policy if exists productos_fotos_borrar on storage.objects;
create policy productos_fotos_subir on storage.objects for insert to authenticated
  with check (bucket_id = 'productos' and public.puede_foto(name));
create policy productos_fotos_cambiar on storage.objects for update to authenticated
  using (bucket_id = 'productos' and public.puede_foto(name));
create policy productos_fotos_borrar on storage.objects for delete to authenticated
  using (bucket_id = 'productos' and public.puede_foto(name));
