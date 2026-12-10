-- =====================================================================
--  Pedidos · estructura completa (multi-restaurante con inicio de sesión)
--  Ejecutar en Supabase → SQL Editor → New query → Run.
--  Es seguro volver a ejecutarlo: no borra datos de restaurantes.
--
--  - Cada restaurante es una cuenta (email + contraseña) de Supabase Auth.
--  - La base de datos solo deja a cada cuenta ver y cambiar lo suyo.
--  - Sin iniciar sesión no se puede leer ni escribir nada.
--  - Los pedidos guardan desde dónde se piden (Sala, Cocina…).
--  - Marcar artículos y generar albaranes no se pisa entre dispositivos.
-- =====================================================================

create extension if not exists pgcrypto;

-- ---------- Restaurantes ---------------------------------------------
create table if not exists public.restaurantes (
  id               uuid primary key default gen_random_uuid(),
  codigo           text not null unique default upper(substr(md5(random()::text), 1, 8)),
  nombre           text not null,
  color            text not null default '#185FA5',
  logo_url         text,
  modulos          jsonb not null default '{"almacen":true,"albaranes":true}'::jsonb,
  contador_albaran integer not null default 1000,
  owner_id         uuid references auth.users(id) on delete cascade,
  creado           timestamptz not null default now()
);
alter table public.restaurantes add column if not exists owner_id uuid references auth.users(id) on delete cascade;
alter table public.restaurantes alter column codigo set default upper(substr(md5(random()::text), 1, 8));
create unique index if not exists restaurantes_owner_idx on public.restaurantes (owner_id);

-- PIN de ajustes: tabla aparte que la app no puede leer directamente.
create table if not exists public.restaurante_privado (
  restaurante_id uuid primary key references public.restaurantes(id) on delete cascade,
  pin_admin      text
);

-- ---------- Tablas de datos ------------------------------------------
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

alter table public.pedidos   add column if not exists origen text;
alter table public.pedidos   add column if not exists persona text;
alter table public.albaranes add column if not exists origen text;
alter table public.albaranes add column if not exists persona text;

-- restaurante_id en todas las tablas. Si hubiera datos de la versión
-- anterior (sin restaurantes), se guardan en un restaurante 'PRINCIPAL'
-- sin cuenta; se le asigna una con la consulta del README.
do $$
declare
  rid uuid;
  t text;
  hay_antiguos boolean := false;
begin
  foreach t in array array['puntos_venta','areas','productos','pedidos','albaranes'] loop
    execute format('alter table public.%I add column if not exists restaurante_id uuid references public.restaurantes(id) on delete cascade', t);
    execute format('select exists (select 1 from public.%I where restaurante_id is null)', t) into hay_antiguos;
    if hay_antiguos then
      insert into public.restaurantes (codigo, nombre) values ('PRINCIPAL', 'Mi restaurante') on conflict (codigo) do nothing;
      select id into rid from public.restaurantes where codigo = 'PRINCIPAL';
      execute format('update public.%I set restaurante_id = $1 where restaurante_id is null', t) using rid;
    end if;
    execute format('alter table public.%I alter column restaurante_id set not null', t);
    execute format('create index if not exists %I on public.%I (restaurante_id)', t || '_restaurante_idx', t);
  end loop;

  -- Los nombres solo tienen que ser únicos dentro de cada restaurante
  alter table public.areas        drop constraint if exists areas_nombre_key;
  alter table public.puntos_venta drop constraint if exists puntos_venta_nombre_key;

  -- El contador de albaranes sigue desde el último número existente
  update public.restaurantes r
     set contador_albaran = greatest(r.contador_albaran, coalesce((
           select max(nullif(regexp_replace(a.numero, '\D', '', 'g'), '')::int)
             from public.albaranes a where a.restaurante_id = r.id), 1000));
end $$;

-- Restaurantes sin cuenta y sin datos sobran
delete from public.restaurantes r
 where r.owner_id is null
   and not exists (select 1 from public.productos x where x.restaurante_id = r.id)
   and not exists (select 1 from public.pedidos   x where x.restaurante_id = r.id)
   and not exists (select 1 from public.albaranes x where x.restaurante_id = r.id);

create index if not exists pedidos_estado_idx   on public.pedidos (restaurante_id, estado, creado);
create index if not exists albaranes_creado_idx on public.albaranes (restaurante_id, creado desc);

-- ---------- Restaurante de la cuenta que ha iniciado sesión ----------
create or replace function public.mi_restaurante()
returns uuid
language sql security definer set search_path = public stable as $$
  select id from restaurantes where owner_id = auth.uid();
$$;

-- ---------- Permisos: nada para anónimos, solo lo propio -------------
revoke all on public.restaurantes, public.restaurante_privado,
              public.puntos_venta, public.areas, public.productos,
              public.pedidos, public.albaranes
  from anon;
revoke all on public.restaurante_privado from authenticated;

grant usage on schema public to authenticated;
grant select on public.restaurantes to authenticated;
grant select, insert, update, delete
  on public.puntos_venta, public.areas, public.productos, public.pedidos, public.albaranes
  to authenticated;

alter table public.restaurantes        enable row level security;
alter table public.restaurante_privado enable row level security;  -- sin políticas: nadie la lee

drop policy if exists "leer restaurantes" on public.restaurantes;
drop policy if exists "mi restaurante"    on public.restaurantes;
create policy "mi restaurante" on public.restaurantes
  for select to authenticated using (owner_id = auth.uid());

do $$
declare t text;
begin
  foreach t in array array['puntos_venta','areas','productos','pedidos','albaranes'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "app acceso" on public.%I', t);
    execute format('drop policy if exists "solo mi restaurante" on public.%I', t);
    execute format('create policy "solo mi restaurante" on public.%I for all to authenticated
                      using (restaurante_id = public.mi_restaurante())
                      with check (restaurante_id = public.mi_restaurante())', t);
  end loop;
end $$;

-- ---------- Alta del restaurante de la cuenta ------------------------
drop function if exists public.crear_restaurante(text, text, text);

create or replace function public.crear_mi_restaurante(p_nombre text)
returns public.restaurantes
language plpgsql security definer set search_path = public as $$
declare r public.restaurantes;
begin
  if auth.uid() is null then raise exception 'Inicia sesión primero'; end if;
  select * into r from restaurantes where owner_id = auth.uid();
  if found then return r; end if;
  if trim(coalesce(p_nombre, '')) = '' then raise exception 'Falta el nombre del restaurante'; end if;

  insert into restaurantes (nombre, owner_id) values (trim(p_nombre), auth.uid()) returning * into r;
  insert into restaurante_privado (restaurante_id) values (r.id);

  -- Estructura estándar de partida (luego cada restaurante la cambia)
  insert into puntos_venta (restaurante_id, nombre) values (r.id, 'Principal');
  insert into areas (restaurante_id, nombre)
  select r.id, a from unnest(array['Cocina','Sala','Barra','Limpieza']) a;
  return r;
end $$;

-- ---------- PIN y personalización (solo del restaurante propio) ------
create or replace function public.comprobar_pin(p_restaurante uuid, p_pin text)
returns boolean
language sql security definer set search_path = public stable as $$
  select p_restaurante = mi_restaurante()
     and coalesce((select nullif(pin_admin, '') from restaurante_privado where restaurante_id = p_restaurante), '')
         in ('', coalesce(p_pin, ''));
$$;

create or replace function public.tiene_pin(p_restaurante uuid)
returns boolean
language sql security definer set search_path = public stable as $$
  select p_restaurante = mi_restaurante()
     and exists (select 1 from restaurante_privado where restaurante_id = p_restaurante and coalesce(pin_admin, '') <> '');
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

-- ---------- Almacén: marcar artículos sin pisarse --------------------
-- Se ejecutan con los permisos de la cuenta: la seguridad por filas
-- impide tocar pedidos de otro restaurante.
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
  select * into p from pedidos
   where id = p_pedido and estado = 'pendiente' and restaurante_id = mi_restaurante()
   for update;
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

-- ---------- Funciones: solo para cuentas con sesión ------------------
do $$
declare f text;
begin
  foreach f in array array[
    'public.mi_restaurante()',
    'public.crear_mi_restaurante(text)',
    'public.comprobar_pin(uuid, text)',
    'public.tiene_pin(uuid)',
    'public.guardar_ajustes(uuid, text, text, text, text, jsonb, text)',
    'public.marcar_item(uuid, integer, text)',
    'public.marcar_todo(uuid, text)',
    'public.generar_albaran(uuid)'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;

-- ---------- Tiempo real ----------------------------------------------
do $$
begin
  begin alter publication supabase_realtime add table public.pedidos;      exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.albaranes;    exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.restaurantes; exception when duplicate_object then null; end;
end $$;

notify pgrst, 'reload schema';
