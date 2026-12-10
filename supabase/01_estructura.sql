-- =====================================================================
--  Pedidos · estructura estándar multi-restaurante
--  Ejecutar UNA vez en Supabase → SQL Editor → New query → Run.
--  Es seguro volver a ejecutarlo: no borra datos.
--
--  Qué hace:
--   1. Crea la tabla de restaurantes (nombre, color, logo, módulos).
--   2. Añade restaurante_id a todas las tablas y pasa los datos que ya
--      existen al restaurante 'PRINCIPAL' (cámbiale el nombre después
--      desde la app, en ⚙️ Ajustes).
--   3. Añade "origen" a los pedidos (Sala, Cocina…) para que no se
--      confundan los pedidos hechos a la vez desde distintos sitios.
--   4. Crea funciones para marcar artículos sin pisarse y para generar
--      albaranes con número único.
--   5. Activa el tiempo real en pedidos y albaranes.
-- =====================================================================

create extension if not exists pgcrypto;

-- ---------- 1. Restaurantes ------------------------------------------
create table if not exists public.restaurantes (
  id               uuid primary key default gen_random_uuid(),
  codigo           text not null unique,
  nombre           text not null,
  color            text not null default '#185FA5',
  logo_url         text,
  modulos          jsonb not null default '{"almacen":true,"albaranes":true}'::jsonb,
  contador_albaran integer not null default 1000,
  creado           timestamptz not null default now()
);

-- PIN de ajustes: tabla aparte que la app no puede leer directamente.
create table if not exists public.restaurante_privado (
  restaurante_id uuid primary key references public.restaurantes(id) on delete cascade,
  pin_admin      text
);

-- ---------- Tablas existentes (se crean si es una instalación nueva) --
create table if not exists public.puntos_venta (
  id uuid primary key default gen_random_uuid(),
  nombre text not null,
  activo boolean not null default true,
  creado timestamptz not null default now()
);
create table if not exists public.areas (
  id uuid primary key default gen_random_uuid(),
  nombre text not null,
  creado timestamptz not null default now()
);
create table if not exists public.productos (
  id uuid primary key default gen_random_uuid(),
  nombre text not null,
  unidad text default 'ud',
  area text,
  formatos jsonb,
  color text,
  activo boolean not null default true,
  creado timestamptz not null default now()
);
create table if not exists public.pedidos (
  id uuid primary key default gen_random_uuid(),
  pv_id uuid,
  pv_nombre text,
  items jsonb not null default '[]'::jsonb,
  estado text not null default 'pendiente',
  creado timestamptz not null default now()
);
create table if not exists public.albaranes (
  id uuid primary key default gen_random_uuid(),
  numero text,
  pv_id uuid,
  pv_nombre text,
  items jsonb not null default '[]'::jsonb,
  estado text,
  creado timestamptz not null default now()
);

-- Campos nuevos
alter table public.pedidos   add column if not exists origen text;
alter table public.pedidos   add column if not exists persona text;
alter table public.albaranes add column if not exists origen text;
alter table public.albaranes add column if not exists persona text;

-- ---------- 2. restaurante_id en todas las tablas + migración --------
do $$
declare
  rid uuid;
  t text;
begin
  insert into public.restaurantes (codigo, nombre)
  values ('PRINCIPAL', 'Mi restaurante')
  on conflict (codigo) do nothing;
  select id into rid from public.restaurantes where codigo = 'PRINCIPAL';

  foreach t in array array['puntos_venta','areas','productos','pedidos','albaranes'] loop
    execute format('alter table public.%I add column if not exists restaurante_id uuid references public.restaurantes(id) on delete cascade', t);
    execute format('update public.%I set restaurante_id = $1 where restaurante_id is null', t) using rid;
    execute format('alter table public.%I alter column restaurante_id set not null', t);
    execute format('create index if not exists %I on public.%I (restaurante_id)', t || '_restaurante_idx', t);
  end loop;

  -- Si los nombres eran únicos en toda la base, ahora solo deben serlo
  -- dentro de cada restaurante (dos restaurantes pueden tener "Cocina").
  alter table public.areas        drop constraint if exists areas_nombre_key;
  alter table public.puntos_venta drop constraint if exists puntos_venta_nombre_key;

  -- El contador de albaranes sigue desde el último número existente.
  update public.restaurantes r
     set contador_albaran = greatest(r.contador_albaran, coalesce((
           select max(nullif(regexp_replace(a.numero, '\D', '', 'g'), '')::int)
             from public.albaranes a where a.restaurante_id = r.id), 1000));
end $$;

create index if not exists pedidos_estado_idx on public.pedidos (restaurante_id, estado, creado);
create index if not exists albaranes_creado_idx on public.albaranes (restaurante_id, creado desc);

-- ---------- Permisos (RLS) -------------------------------------------
-- La app usa la clave anon. Los restaurantes se pueden leer, pero solo
-- se crean y modifican a través de las funciones de abajo.
alter table public.restaurantes        enable row level security;
alter table public.restaurante_privado enable row level security;  -- sin políticas: nadie la lee

drop policy if exists "leer restaurantes" on public.restaurantes;
create policy "leer restaurantes" on public.restaurantes
  for select to anon, authenticated using (true);

-- ---------- 3. Crear un restaurante nuevo con la estructura estándar --
create or replace function public.crear_restaurante(p_codigo text, p_nombre text, p_pin text default null)
returns public.restaurantes
language plpgsql security definer set search_path = public as $$
declare
  r public.restaurantes;
  cod text := upper(regexp_replace(trim(p_codigo), '\s+', '-', 'g'));
begin
  if cod = '' or trim(coalesce(p_nombre, '')) = '' then
    raise exception 'Faltan el código o el nombre';
  end if;
  if exists (select 1 from restaurantes where codigo = cod) then
    raise exception 'Ya existe un restaurante con el código %', cod;
  end if;

  insert into restaurantes (codigo, nombre) values (cod, trim(p_nombre)) returning * into r;
  insert into restaurante_privado (restaurante_id, pin_admin) values (r.id, nullif(trim(p_pin), ''));

  -- Estructura estándar de partida (luego cada restaurante la cambia)
  insert into puntos_venta (restaurante_id, nombre) values (r.id, 'Principal');
  insert into areas (restaurante_id, nombre)
  select r.id, a from unnest(array['Cocina','Sala','Barra','Limpieza']) a;

  return r;
end $$;

-- ---------- PIN y personalización ------------------------------------
create or replace function public.comprobar_pin(p_restaurante uuid, p_pin text)
returns boolean
language sql security definer set search_path = public stable as $$
  select coalesce((select nullif(pin_admin, '') from restaurante_privado where restaurante_id = p_restaurante), '')
         in ('', coalesce(p_pin, ''));
$$;

create or replace function public.tiene_pin(p_restaurante uuid)
returns boolean
language sql security definer set search_path = public stable as $$
  select exists (select 1 from restaurante_privado where restaurante_id = p_restaurante and coalesce(pin_admin, '') <> '');
$$;

create or replace function public.guardar_ajustes(
  p_restaurante uuid, p_pin text,
  p_nombre text, p_color text, p_logo text, p_modulos jsonb,
  p_pin_nuevo text default null)
returns public.restaurantes
language plpgsql security definer set search_path = public as $$
declare r public.restaurantes;
begin
  if not comprobar_pin(p_restaurante, p_pin) then
    raise exception 'PIN incorrecto';
  end if;
  update restaurantes
     set nombre   = coalesce(nullif(trim(p_nombre), ''), nombre),
         color    = coalesce(nullif(trim(p_color), ''), color),
         logo_url = p_logo,
         modulos  = coalesce(p_modulos, modulos)
   where id = p_restaurante
  returning * into r;
  if p_pin_nuevo is not null then
    insert into restaurante_privado (restaurante_id, pin_admin)
    values (p_restaurante, nullif(trim(p_pin_nuevo), ''))
    on conflict (restaurante_id) do update set pin_admin = excluded.pin_admin;
  end if;
  return r;
end $$;

-- ---------- 4. Almacén: marcar artículos sin pisarse -----------------
-- Cambia SOLO el artículo indicado, en el servidor, en un paso.
create or replace function public.marcar_item(p_pedido uuid, p_idx integer, p_color text)
returns jsonb
language sql as $$
  update public.pedidos
     set items = jsonb_set(items::jsonb, array[p_idx::text, 'color'],
                           coalesce(to_jsonb(nullif(p_color, '')), 'null'::jsonb))
   where id = p_pedido and estado = 'pendiente'
  returning items::jsonb;
$$;

create or replace function public.marcar_todo(p_pedido uuid, p_color text)
returns jsonb
language sql as $$
  update public.pedidos
     set items = (select coalesce(jsonb_agg(e || jsonb_build_object('color', p_color) order by n), '[]'::jsonb)
                    from jsonb_array_elements(items::jsonb) with ordinality as t(e, n))
   where id = p_pedido and estado = 'pendiente'
  returning items::jsonb;
$$;

-- Albarán con número único por restaurante; un pedido solo genera uno.
create or replace function public.generar_albaran(p_pedido uuid)
returns json
language plpgsql security definer set search_path = public as $$
declare
  p   pedidos;
  n   integer;
  est text;
  res albaranes;
begin
  select * into p from pedidos where id = p_pedido and estado = 'pendiente' for update;
  if not found then
    raise exception 'Este pedido ya se ha procesado en otro dispositivo';
  end if;

  update restaurantes set contador_albaran = contador_albaran + 1
   where id = p.restaurante_id returning contador_albaran into n;

  est := case
    when exists (select 1 from jsonb_array_elements(p.items::jsonb) e where e->>'color' = 'red')   then 'incidencias'
    when exists (select 1 from jsonb_array_elements(p.items::jsonb) e where e->>'color' = 'amber') then 'parcial'
    else 'completo' end;

  insert into albaranes (restaurante_id, numero, pv_id, pv_nombre, items, estado, origen, persona)
  values (p.restaurante_id, 'ALB-' || lpad(n::text, 4, '0'), p.pv_id, p.pv_nombre, p.items, est, p.origen, p.persona)
  returning * into res;

  update pedidos set estado = 'completado' where id = p_pedido;
  return row_to_json(res);
end $$;

grant execute on function public.crear_restaurante(text, text, text)          to anon, authenticated;
grant execute on function public.comprobar_pin(uuid, text)                     to anon, authenticated;
grant execute on function public.tiene_pin(uuid)                               to anon, authenticated;
grant execute on function public.guardar_ajustes(uuid, text, text, text, text, jsonb, text) to anon, authenticated;
grant execute on function public.marcar_item(uuid, integer, text)             to anon, authenticated;
grant execute on function public.marcar_todo(uuid, text)                       to anon, authenticated;
grant execute on function public.generar_albaran(uuid)                         to anon, authenticated;

-- ---------- 5. Tiempo real -------------------------------------------
do $$
begin
  begin alter publication supabase_realtime add table public.pedidos;   exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.albaranes; exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.restaurantes; exception when duplicate_object then null; end;
end $$;

-- Recargar la caché de la API para que vea las columnas y funciones nuevas
notify pgrst, 'reload schema';
