-- =====================================================================
--  Pedidos · estructura completa (multi-restaurante con inicio de sesión)
--  Ejecutar en Supabase → SQL Editor → New query → Run.
--  Es seguro volver a ejecutarlo: no borra datos de restaurantes.
--
--  - Cada restaurante es una cuenta (email + contraseña) de Supabase Auth.
--  - La base de datos solo deja a cada cuenta ver y cambiar lo suyo.
--  - Usuarios maestros: acceso completo a los restaurantes que les asigne
--    el administrador. Administrador: ve y gestiona todos.
--    Para hacerte administrador, al final del archivo hay una línea a
--    la que solo tienes que poner tu email.
--  - Sin iniciar sesión no se puede leer ni escribir nada.
--  - Estructura: Restaurante → Zona (Cocina, Sala…) → Sección → Productos.
--  - Los pedidos guardan desde qué zona se piden.
--  - Marcar artículos y generar albaranes no se pisa entre dispositivos.
-- =====================================================================

create extension if not exists pgcrypto;

-- Funciones que cambiaron de forma entre versiones (se recrean más abajo)
drop function if exists public.admin_restaurantes();
drop function if exists public.admin_usuarios();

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
alter table public.restaurantes add column if not exists activo boolean not null default true;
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


create index if not exists pedidos_estado_idx   on public.pedidos (restaurante_id, estado, creado);
create index if not exists albaranes_creado_idx on public.albaranes (restaurante_id, creado desc);

-- ---------- Zonas (Cocina, Sala…) y sus secciones -------------------
-- Restaurante → Zona → Sección (tabla "areas") → Productos
create table if not exists public.zonas (
  id             uuid primary key default gen_random_uuid(),
  restaurante_id uuid not null references public.restaurantes(id) on delete cascade,
  nombre         text not null,
  orden          integer not null default 0,
  creado         timestamptz not null default now()
);
create index if not exists zonas_restaurante_idx on public.zonas (restaurante_id);
alter table public.areas     add column if not exists zona_id uuid references public.zonas(id) on delete cascade;
alter table public.productos add column if not exists zona text;
create index if not exists areas_zona_idx on public.areas (zona_id);

-- Estructura estándar de zonas y secciones
create or replace function public.sembrar_estructura(p_restaurante uuid)
returns void
language plpgsql security definer set search_path = public as $$
declare zc uuid; zs uuid;
begin
  insert into zonas (restaurante_id, nombre, orden) values (p_restaurante, 'Cocina', 1) returning id into zc;
  insert into zonas (restaurante_id, nombre, orden) values (p_restaurante, 'Sala', 2)   returning id into zs;
  insert into areas (restaurante_id, zona_id, nombre)
  select p_restaurante, zc, a from unnest(array['Cámara','Congelados','Secos','Limpieza']) a;
  insert into areas (restaurante_id, zona_id, nombre)
  select p_restaurante, zs, a from unnest(array['Barra','Cafetería','Menaje','Limpieza']) a;
end $$;

-- Solo la usan otras funciones internas; nadie puede llamarla desde la app
revoke execute on function public.sembrar_estructura(uuid) from public, anon, authenticated;

-- Migración: secciones antiguas sin zona
do $$
declare r record; zc uuid; zs uuid;
begin
  for r in select id from public.restaurantes loop
    -- Restaurante sin ninguna zona ni sección: estructura estándar
    if not exists (select 1 from public.zonas where restaurante_id = r.id)
       and not exists (select 1 from public.areas where restaurante_id = r.id) then
      perform public.sembrar_estructura(r.id);
      continue;
    end if;
    if not exists (select 1 from public.areas where restaurante_id = r.id and zona_id is null) then continue; end if;
    if not exists (select 1 from public.productos where restaurante_id = r.id) then
      -- Sin catálogo: se sustituye por la estructura estándar
      delete from public.areas where restaurante_id = r.id and zona_id is null;
      if not exists (select 1 from public.zonas where restaurante_id = r.id) then
        perform public.sembrar_estructura(r.id);
      end if;
    else
      -- Con catálogo: se conservan las secciones y se cuelgan de Cocina o Sala por su nombre
      select id into zc from public.zonas where restaurante_id = r.id and lower(nombre) = 'cocina';
      if zc is null then insert into public.zonas (restaurante_id, nombre, orden) values (r.id, 'Cocina', 1) returning id into zc; end if;
      select id into zs from public.zonas where restaurante_id = r.id and lower(nombre) = 'sala';
      if zs is null then insert into public.zonas (restaurante_id, nombre, orden) values (r.id, 'Sala', 2) returning id into zs; end if;
      update public.areas
         set zona_id = case when lower(nombre) ~ '(barra|sala|cafeter|menaje)' then zs else zc end
       where restaurante_id = r.id and zona_id is null;
    end if;
  end loop;
  -- Cada producto toma la zona de su sección
  update public.productos p set zona = z.nombre
    from public.areas a join public.zonas z on z.id = a.zona_id
   where p.zona is null and a.restaurante_id = p.restaurante_id and a.nombre = p.area;
end $$;

-- ---------- Restaurante de la cuenta que ha iniciado sesión ----------
create or replace function public.mi_restaurante()
returns uuid
language sql security definer set search_path = public stable as $$
  select id from restaurantes where owner_id = auth.uid();
$$;

-- ---------- Roles: administrador de la plataforma y maestros ---------
-- Administrador: ve y gestiona todos los restaurantes.
create table if not exists public.superadmins (
  user_id uuid primary key references auth.users(id) on delete cascade,
  creado  timestamptz not null default now()
);
-- Maestro: cuenta con acceso completo a los restaurantes que le asigne el administrador.
create table if not exists public.maestro_restaurantes (
  user_id        uuid not null references auth.users(id) on delete cascade,
  restaurante_id uuid not null references public.restaurantes(id) on delete cascade,
  creado         timestamptz not null default now(),
  primary key (user_id, restaurante_id)
);
alter table public.superadmins          enable row level security;  -- sin políticas: solo vía funciones
alter table public.maestro_restaurantes enable row level security;
revoke all on public.superadmins, public.maestro_restaurantes from anon, authenticated;

create or replace function public.es_superadmin()
returns boolean
language sql security definer set search_path = public stable as $$
  select exists (select 1 from superadmins where user_id = auth.uid());
$$;

-- Acceso de maestro (o administrador) a un restaurante: todo y sin PIN
create or replace function public.es_maestro_de(p_restaurante uuid)
returns boolean
language sql security definer set search_path = public stable as $$
  select es_superadmin()
      or exists (select 1 from maestro_restaurantes where user_id = auth.uid() and restaurante_id = p_restaurante);
$$;

-- ¿Puede la cuenta actual ver y cambiar este restaurante?
create or replace function public.puede_acceder(p_restaurante uuid)
returns boolean
language sql security definer set search_path = public stable as $$
  select exists (select 1 from restaurantes r
                  where r.id = p_restaurante
                    and ((r.owner_id = auth.uid() and r.activo) or es_maestro_de(r.id)));
$$;

-- ---------- Permisos: nada para anónimos, solo lo propio -------------
revoke all on public.zonas from anon;
revoke all on public.restaurantes, public.restaurante_privado,
              public.puntos_venta, public.areas, public.productos,
              public.pedidos, public.albaranes
  from anon;
revoke all on public.restaurante_privado from authenticated;

grant usage on schema public to authenticated;
grant select on public.restaurantes to authenticated;
grant select, insert, update, delete
  on public.puntos_venta, public.areas, public.productos, public.pedidos, public.albaranes, public.zonas
  to authenticated;

alter table public.restaurantes        enable row level security;
alter table public.restaurante_privado enable row level security;  -- sin políticas: nadie la lee

drop policy if exists "leer restaurantes" on public.restaurantes;
drop policy if exists "mi restaurante"    on public.restaurantes;
create policy "mi restaurante" on public.restaurantes
  for select to authenticated using (public.puede_acceder(id));

do $$
declare t text;
begin
  foreach t in array array['puntos_venta','areas','productos','pedidos','albaranes','zonas'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "app acceso" on public.%I', t);
    execute format('drop policy if exists "solo mi restaurante" on public.%I', t);
    execute format('create policy "solo mi restaurante" on public.%I for all to authenticated
                      using (public.puede_acceder(restaurante_id))
                      with check (public.puede_acceder(restaurante_id))', t);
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
  if found then
    if not r.activo then raise exception 'Tu restaurante está desactivado. Contacta con el administrador.'; end if;
    return r;
  end if;
  if trim(coalesce(p_nombre, '')) = '' then raise exception 'Falta el nombre del restaurante'; end if;

  insert into restaurantes (nombre, owner_id) values (trim(p_nombre), auth.uid()) returning * into r;
  insert into restaurante_privado (restaurante_id) values (r.id);

  -- Estructura estándar de partida (luego cada restaurante la cambia)
  insert into puntos_venta (restaurante_id, nombre) values (r.id, r.nombre);
  perform sembrar_estructura(r.id);
  return r;
end $$;

-- ---------- PIN y personalización (solo del restaurante propio) ------
create or replace function public.comprobar_pin(p_restaurante uuid, p_pin text)
returns boolean
language sql security definer set search_path = public stable as $$
  select puede_acceder(p_restaurante)
     and (es_maestro_de(p_restaurante)
          or coalesce((select nullif(pin_admin, '') from restaurante_privado where restaurante_id = p_restaurante), '')
             in ('', coalesce(p_pin, '')));
$$;

create or replace function public.tiene_pin(p_restaurante uuid)
returns boolean
language sql security definer set search_path = public stable as $$
  select puede_acceder(p_restaurante)
     and not es_maestro_de(p_restaurante)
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
   where id = p_pedido and estado = 'pendiente' and puede_acceder(restaurante_id)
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

-- ---------- Administración de la plataforma -------------------------
create or replace function public.mi_rol()
returns json
language sql security definer set search_path = public stable as $$
  select json_build_object(
    'superadmin', es_superadmin(),
    'maestro_de', coalesce((select json_agg(restaurante_id) from maestro_restaurantes where user_id = auth.uid()), '[]'::json),
    'propio',     (select json_build_object('id', id, 'activo', activo) from restaurantes where owner_id = auth.uid()));
$$;

create or replace function public.admin_restaurantes()
returns table (id uuid, nombre text, color text, logo_url text, activo boolean, creado timestamptz,
               email_dueno text, productos bigint, pendientes bigint, albaranes bigint, maestros text[])
language plpgsql security definer set search_path = public, auth stable as $$
begin
  if not es_superadmin() then raise exception 'Solo para el administrador'; end if;
  return query
  select r.id, r.nombre, r.color, r.logo_url, r.activo, r.creado,
         u.email::text,
         (select count(*) from productos p where p.restaurante_id = r.id and p.activo),
         (select count(*) from pedidos p where p.restaurante_id = r.id and p.estado = 'pendiente'),
         (select count(*) from albaranes a where a.restaurante_id = r.id),
         coalesce((select array_agg(mu.email::text order by mu.email)
                     from maestro_restaurantes m join auth.users mu on mu.id = m.user_id
                    where m.restaurante_id = r.id), '{}')
    from restaurantes r left join auth.users u on u.id = r.owner_id
   order by r.nombre;
end $$;

create or replace function public.admin_activar(p_restaurante uuid, p_activo boolean)
returns void
language plpgsql security definer set search_path = public as $$
begin
  if not es_superadmin() then raise exception 'Solo para el administrador'; end if;
  update restaurantes set activo = p_activo where id = p_restaurante;
end $$;

create or replace function public.admin_asignar_maestro(p_email text, p_restaurante uuid)
returns void
language plpgsql security definer set search_path = public, auth as $$
declare uid uuid;
begin
  if not es_superadmin() then raise exception 'Solo para el administrador'; end if;
  select id into uid from auth.users where lower(email) = lower(trim(p_email));
  if uid is null then
    raise exception 'No hay ninguna cuenta con el email %. Pídele que se registre primero como usuario maestro.', trim(p_email);
  end if;
  insert into maestro_restaurantes (user_id, restaurante_id) values (uid, p_restaurante)
  on conflict do nothing;
end $$;

create or replace function public.admin_quitar_maestro(p_email text, p_restaurante uuid)
returns void
language plpgsql security definer set search_path = public, auth as $$
begin
  if not es_superadmin() then raise exception 'Solo para el administrador'; end if;
  delete from maestro_restaurantes m
   using auth.users u
   where u.id = m.user_id and lower(u.email) = lower(trim(p_email)) and m.restaurante_id = p_restaurante;
end $$;

-- Asigna la cuenta (email + contraseña) con la que entra el personal del restaurante.
-- Una cuenta solo puede ser dueña de un restaurante.
create or replace function public.admin_asignar_dueno(p_email text, p_restaurante uuid)
returns void
language plpgsql security definer set search_path = public, auth as $$
declare uid uuid;
begin
  if not es_superadmin() then raise exception 'Solo para el administrador'; end if;
  if coalesce(trim(p_email), '') = '' then
    update restaurantes set owner_id = null where id = p_restaurante;
    return;
  end if;
  select id into uid from auth.users where lower(email) = lower(trim(p_email));
  if uid is null then
    raise exception 'No hay ninguna cuenta con el email %. Créala en Supabase (Authentication → Users → Add user) o que se registre como usuario maestro.', trim(p_email);
  end if;
  if exists (select 1 from restaurantes where owner_id = uid and id <> p_restaurante) then
    raise exception 'Esa cuenta ya es la de otro restaurante.';
  end if;
  update restaurantes set owner_id = uid where id = p_restaurante;
end $$;

-- ---------- Usuarios con nombre de usuario (sin email real) ----------
-- El usuario "almacen.aeropuerto" se guarda como almacen.aeropuerto@usuarios.pedidos.local
create or replace function public.email_de_usuario(p text)
returns text
language sql immutable as $$
  select case when position('@' in trim(coalesce(p, ''))) > 0 then lower(trim(p))
              else lower(regexp_replace(trim(coalesce(p, '')), '\s+', '.', 'g')) || '@usuarios.pedidos.local' end;
$$;

-- Si se borra la cuenta de un restaurante, el restaurante y sus datos se conservan
alter table public.restaurantes drop constraint if exists restaurantes_owner_id_fkey;
alter table public.restaurantes add constraint restaurantes_owner_id_fkey
  foreign key (owner_id) references auth.users(id) on delete set null;

create or replace function public.admin_crear_usuario(p_usuario text, p_clave text, p_tipo text, p_restaurantes uuid[])
returns uuid
language plpgsql security definer set search_path = public, auth, extensions as $$
declare
  uid uuid := gen_random_uuid();
  em  text := email_de_usuario(p_usuario);
begin
  if not es_superadmin() then raise exception 'Solo para el administrador'; end if;
  if trim(coalesce(p_usuario, '')) = '' then raise exception 'Falta el nombre de usuario'; end if;
  if length(coalesce(p_clave, '')) < 6 then raise exception 'La contraseña debe tener al menos 6 caracteres'; end if;
  if p_tipo not in ('restaurante', 'maestro') then raise exception 'Tipo de usuario no válido'; end if;
  if exists (select 1 from auth.users where lower(email) = em) then raise exception 'Ya existe el usuario %', trim(p_usuario); end if;
  if p_tipo = 'restaurante' then
    if coalesce(array_length(p_restaurantes, 1), 0) <> 1 then raise exception 'Elige un restaurante'; end if;
    if exists (select 1 from restaurantes where id = p_restaurantes[1] and owner_id is not null) then
      raise exception 'Ese restaurante ya tiene cuenta. Bórrala o cámbiala primero.';
    end if;
  elsif coalesce(array_length(p_restaurantes, 1), 0) = 0 then
    raise exception 'Elige al menos un restaurante';
  end if;

  insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
                          confirmation_token, recovery_token, email_change_token_new, email_change)
  values ('00000000-0000-0000-0000-000000000000', uid, 'authenticated', 'authenticated', em,
          crypt(p_clave, gen_salt('bf')), now(),
          '{"provider":"email","providers":["email"]}'::jsonb,
          jsonb_build_object('usuario', trim(p_usuario), 'maestro', p_tipo = 'maestro'),
          now(), now(), '', '', '', '');
  insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
  values (gen_random_uuid(), uid, uid::text,
          jsonb_build_object('sub', uid::text, 'email', em, 'email_verified', true, 'phone_verified', false),
          'email', now(), now(), now());

  if p_tipo = 'restaurante' then
    update restaurantes set owner_id = uid where id = p_restaurantes[1];
  else
    insert into maestro_restaurantes (user_id, restaurante_id)
    select uid, r from unnest(p_restaurantes) r on conflict do nothing;
  end if;
  return uid;
end $$;

create or replace function public.admin_cambiar_clave(p_usuario text, p_clave text)
returns void
language plpgsql security definer set search_path = public, auth, extensions as $$
begin
  if not es_superadmin() then raise exception 'Solo para el administrador'; end if;
  if length(coalesce(p_clave, '')) < 6 then raise exception 'La contraseña debe tener al menos 6 caracteres'; end if;
  update auth.users set encrypted_password = crypt(p_clave, gen_salt('bf')), updated_at = now()
   where lower(email) = email_de_usuario(p_usuario);
  if not found then raise exception 'No existe el usuario %', p_usuario; end if;
end $$;

create or replace function public.admin_borrar_usuario(p_usuario text)
returns void
language plpgsql security definer set search_path = public, auth as $$
declare uid uuid;
begin
  if not es_superadmin() then raise exception 'Solo para el administrador'; end if;
  select id into uid from auth.users where lower(email) = email_de_usuario(p_usuario);
  if uid is null then raise exception 'No existe el usuario %', p_usuario; end if;
  if uid = auth.uid() then raise exception 'No puedes borrar tu propia cuenta'; end if;
  if exists (select 1 from superadmins where user_id = uid) then raise exception 'No se puede borrar a un administrador'; end if;
  delete from auth.users where id = uid;   -- el restaurante se conserva (queda sin cuenta)
end $$;

create or replace function public.admin_usuarios()
returns table (usuario text, email text, tipo text, restaurantes text[], creado timestamptz, ultimo_acceso timestamptz)
language plpgsql security definer set search_path = public, auth stable as $$
begin
  if not es_superadmin() then raise exception 'Solo para el administrador'; end if;
  return query
  select coalesce(u.raw_user_meta_data->>'usuario', u.email::text),
         u.email::text,
         case when exists (select 1 from superadmins s where s.user_id = u.id) then 'administrador'
              when exists (select 1 from restaurantes r where r.owner_id = u.id) then 'restaurante'
              when exists (select 1 from maestro_restaurantes m where m.user_id = u.id)
                or coalesce((u.raw_user_meta_data->>'maestro')::boolean, false) then 'maestro'
              else 'sin acceso' end,
         coalesce(array(select r.nombre from restaurantes r where r.owner_id = u.id
                        union
                        select r.nombre from maestro_restaurantes m join restaurantes r on r.id = m.restaurante_id where m.user_id = u.id
                        order by 1), '{}'),
         u.created_at, u.last_sign_in_at
    from auth.users u
   order by 3, 1;
end $$;

-- Asignar cuentas y maestros acepta usuario o email
create or replace function public.admin_asignar_dueno(p_email text, p_restaurante uuid)
returns void
language plpgsql security definer set search_path = public, auth as $$
declare uid uuid;
begin
  if not es_superadmin() then raise exception 'Solo para el administrador'; end if;
  if coalesce(trim(p_email), '') = '' then
    update restaurantes set owner_id = null where id = p_restaurante;
    return;
  end if;
  select id into uid from auth.users where lower(email) = email_de_usuario(p_email);
  if uid is null then raise exception 'No existe el usuario %. Créalo en la sección Usuarios.', trim(p_email); end if;
  if exists (select 1 from restaurantes where owner_id = uid and id <> p_restaurante) then
    raise exception 'Ese usuario ya es la cuenta de otro restaurante.';
  end if;
  update restaurantes set owner_id = uid where id = p_restaurante;
end $$;

create or replace function public.admin_asignar_maestro(p_email text, p_restaurante uuid)
returns void
language plpgsql security definer set search_path = public, auth as $$
declare uid uuid;
begin
  if not es_superadmin() then raise exception 'Solo para el administrador'; end if;
  select id into uid from auth.users where lower(email) = email_de_usuario(p_email);
  if uid is null then raise exception 'No existe el usuario %. Créalo en la sección Usuarios.', trim(p_email); end if;
  insert into maestro_restaurantes (user_id, restaurante_id) values (uid, p_restaurante) on conflict do nothing;
end $$;

create or replace function public.admin_quitar_maestro(p_email text, p_restaurante uuid)
returns void
language plpgsql security definer set search_path = public, auth as $$
begin
  if not es_superadmin() then raise exception 'Solo para el administrador'; end if;
  delete from maestro_restaurantes m using auth.users u
   where u.id = m.user_id and lower(u.email) = email_de_usuario(p_email) and m.restaurante_id = p_restaurante;
end $$;

-- admin_restaurantes muestra el nombre de usuario en lugar del email interno
create or replace function public.admin_restaurantes()
returns table (id uuid, nombre text, color text, logo_url text, activo boolean, creado timestamptz,
               email_dueno text, productos bigint, pendientes bigint, albaranes bigint, maestros text[])
language plpgsql security definer set search_path = public, auth stable as $$
begin
  if not es_superadmin() then raise exception 'Solo para el administrador'; end if;
  return query
  select r.id, r.nombre, r.color, r.logo_url, r.activo, r.creado,
         coalesce(u.raw_user_meta_data->>'usuario', u.email::text),
         (select count(*) from productos p where p.restaurante_id = r.id and p.activo),
         (select count(*) from pedidos p where p.restaurante_id = r.id and p.estado = 'pendiente'),
         (select count(*) from albaranes a where a.restaurante_id = r.id),
         coalesce((select array_agg(coalesce(mu.raw_user_meta_data->>'usuario', mu.email::text) order by coalesce(mu.raw_user_meta_data->>'usuario', mu.email::text))
                     from maestro_restaurantes m join auth.users mu on mu.id = m.user_id
                    where m.restaurante_id = r.id), '{}')
    from restaurantes r left join auth.users u on u.id = r.owner_id
   order by r.nombre;
end $$;

revoke execute on function public.email_de_usuario(text) from public, anon;
do $$
declare f text;
begin
  foreach f in array array[
    'public.admin_crear_usuario(text, text, text, uuid[])',
    'public.admin_cambiar_clave(text, text)',
    'public.admin_borrar_usuario(text)',
    'public.admin_usuarios()',
    'public.admin_asignar_dueno(text, uuid)',
    'public.admin_asignar_maestro(text, uuid)',
    'public.admin_quitar_maestro(text, uuid)',
    'public.admin_restaurantes()'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;


-- ---------- Tipos de usuario y permisos ------------------------------
--  Maestro (superadmins): todo.
--  Restaurante: un restaurante; permisos pedidos / albaranes / catalogo / personalizar.
--  Almacén: varios restaurantes; recibe y prepara sus pedidos y ve sus albaranes.
create table if not exists public.accesos (
  user_id        uuid not null references auth.users(id) on delete cascade,
  restaurante_id uuid not null references public.restaurantes(id) on delete cascade,
  tipo           text not null check (tipo in ('restaurante', 'almacen')),
  permisos       jsonb not null default '{}'::jsonb,
  creado         timestamptz not null default now(),
  primary key (user_id, restaurante_id)
);
create index if not exists accesos_restaurante_idx on public.accesos (restaurante_id);
alter table public.accesos enable row level security;   -- solo vía funciones
revoke all on public.accesos from anon, authenticated;

-- Los antiguos "maestros" con restaurantes asignados pasan a ser usuarios de almacén
insert into public.accesos (user_id, restaurante_id, tipo)
select user_id, restaurante_id, 'almacen' from public.maestro_restaurantes
on conflict do nothing;
delete from public.maestro_restaurantes;

-- ¿Tiene la cuenta actual este permiso en este restaurante?
--   ver · pedidos · albaranes · catalogo · personalizar · almacen
create or replace function public.permiso(p_restaurante uuid, p_clave text)
returns boolean
language sql security definer set search_path = public stable as $$
  select es_superadmin()
      -- cuenta única del restaurante (registro antiguo desde la app): todo en su restaurante
      or exists (select 1 from restaurantes r where r.id = p_restaurante and r.owner_id = auth.uid() and r.activo)
      or exists (select 1 from accesos a join restaurantes r on r.id = a.restaurante_id
                  where a.user_id = auth.uid() and a.restaurante_id = p_restaurante and r.activo
                    and case p_clave
                          when 'ver'       then true
                          when 'almacen'   then a.tipo = 'almacen'
                          when 'albaranes' then a.tipo = 'almacen' or coalesce((a.permisos->>'albaranes')::boolean, false)
                          else a.tipo = 'restaurante' and coalesce((a.permisos->>p_clave)::boolean, false)
                        end);
$$;

create or replace function public.puede_acceder(p_restaurante uuid)
returns boolean
language sql security definer set search_path = public stable as $$
  select permiso(p_restaurante, 'ver');
$$;

-- El PIN solo aplica a la cuenta única de restaurante; con permiso explícito no hace falta
create or replace function public.es_maestro_de(p_restaurante uuid)
returns boolean
language sql security definer set search_path = public stable as $$
  select es_superadmin()
      or exists (select 1 from accesos a where a.user_id = auth.uid() and a.restaurante_id = p_restaurante
                   and coalesce((a.permisos->>'personalizar')::boolean, false));
$$;

create or replace function public.comprobar_pin(p_restaurante uuid, p_pin text)
returns boolean
language sql security definer set search_path = public stable as $$
  select permiso(p_restaurante, 'personalizar')
     and (es_maestro_de(p_restaurante)
          or coalesce((select nullif(pin_admin, '') from restaurante_privado where restaurante_id = p_restaurante), '')
             in ('', coalesce(p_pin, '')));
$$;

-- ---------- Políticas: leer con acceso, escribir con permiso ----------
drop policy if exists "mi restaurante" on public.restaurantes;
create policy "mi restaurante" on public.restaurantes for select to authenticated using (public.puede_acceder(id));

do $$
declare t text; pol text;
begin
  -- Catálogo y estructura: leen todos los del restaurante, modifica quien tenga "catalogo"
  foreach t in array array['productos','zonas','areas','puntos_venta'] loop
    foreach pol in array array['app acceso','solo mi restaurante','leer','insertar','modificar','borrar'] loop
      execute format('drop policy if exists %I on public.%I', pol, t);
    end loop;
    execute format('create policy "leer" on public.%I for select to authenticated using (public.puede_acceder(restaurante_id))', t);
    execute format('create policy "insertar" on public.%I for insert to authenticated with check (public.permiso(restaurante_id, ''catalogo''))', t);
    execute format('create policy "modificar" on public.%I for update to authenticated using (public.permiso(restaurante_id, ''catalogo'')) with check (public.permiso(restaurante_id, ''catalogo''))', t);
    execute format('create policy "borrar" on public.%I for delete to authenticated using (public.permiso(restaurante_id, ''catalogo''))', t);
  end loop;

  -- Pedidos: los hace quien tenga "pedidos"; los prepara el almacén
  foreach pol in array array['app acceso','solo mi restaurante','leer','insertar','modificar','borrar'] loop
    execute format('drop policy if exists %I on public.pedidos', pol);
    execute format('drop policy if exists %I on public.albaranes', pol);
  end loop;
  create policy "leer"      on public.pedidos for select to authenticated using (public.puede_acceder(restaurante_id));
  create policy "insertar"  on public.pedidos for insert to authenticated with check (public.permiso(restaurante_id, 'pedidos'));
  create policy "modificar" on public.pedidos for update to authenticated using (public.permiso(restaurante_id, 'almacen')) with check (public.permiso(restaurante_id, 'almacen'));
  create policy "borrar"    on public.pedidos for delete to authenticated using (public.permiso(restaurante_id, 'almacen'));

  -- Albaranes: los ven el almacén y quien tenga "albaranes"; se crean con generar_albaran
  create policy "leer"      on public.albaranes for select to authenticated using (public.permiso(restaurante_id, 'albaranes'));
  create policy "modificar" on public.albaranes for update to authenticated using (public.permiso(restaurante_id, 'almacen')) with check (public.permiso(restaurante_id, 'almacen'));
end $$;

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
   where id = p_pedido and estado = 'pendiente' and permiso(restaurante_id, 'almacen')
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

-- ---------- Rol de la cuenta (lo usa la app para su interfaz) ---------
create or replace function public.mi_rol()
returns json
language sql security definer set search_path = public stable as $$
  select json_build_object(
    'superadmin', es_superadmin(),
    'accesos', coalesce((select json_agg(json_build_object('restaurante_id', a.restaurante_id, 'tipo', a.tipo, 'permisos', a.permisos))
                           from accesos a where a.user_id = auth.uid()), '[]'::json),
    'maestro_de', '[]'::json,
    'propio', (select json_build_object('id', id, 'activo', activo) from restaurantes where owner_id = auth.uid()));
$$;

-- ---------- Gestión de usuarios (solo maestro) ------------------------
drop function if exists public.admin_crear_usuario(text, text, text, uuid[]);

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
             'personalizar', coalesce((p_permisos->>'personalizar')::boolean, false))
         else '{}'::jsonb end
    from unnest(p_restaurantes) r;
  update auth.users set raw_user_meta_data = coalesce(raw_user_meta_data, '{}'::jsonb) || jsonb_build_object('tipo', p_tipo, 'maestro', false)
   where id = uid;
end $$;
revoke execute on function public.admin_guardar_accesos(uuid, text, uuid[], jsonb) from public, anon, authenticated;

create or replace function public.admin_crear_usuario(p_usuario text, p_clave text, p_tipo text, p_restaurantes uuid[], p_permisos jsonb default '{}'::jsonb)
returns uuid
language plpgsql security definer set search_path = public, auth, extensions as $$
declare
  uid uuid := gen_random_uuid();
  em  text := email_de_usuario(p_usuario);
begin
  if not es_superadmin() then raise exception 'Solo para el maestro'; end if;
  if trim(coalesce(p_usuario, '')) = '' then raise exception 'Falta el nombre de usuario'; end if;
  if length(coalesce(p_clave, '')) < 6 then raise exception 'La contraseña debe tener al menos 6 caracteres'; end if;
  if exists (select 1 from auth.users where lower(email) = em) then raise exception 'Ya existe el usuario %', trim(p_usuario); end if;
  if p_tipo not in ('restaurante', 'almacen') then raise exception 'Tipo de usuario no válido'; end if;
  if coalesce(array_length(p_restaurantes, 1), 0) = 0 then raise exception 'Elige al menos un restaurante'; end if;

  insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
                          confirmation_token, recovery_token, email_change_token_new, email_change)
  values ('00000000-0000-0000-0000-000000000000', uid, 'authenticated', 'authenticated', em,
          crypt(p_clave, gen_salt('bf')), now(),
          '{"provider":"email","providers":["email"]}'::jsonb,
          jsonb_build_object('usuario', trim(p_usuario)),
          now(), now(), '', '', '', '');
  insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
  values (gen_random_uuid(), uid, uid::text,
          jsonb_build_object('sub', uid::text, 'email', em, 'email_verified', true, 'phone_verified', false),
          'email', now(), now(), now());
  perform admin_guardar_accesos(uid, p_tipo, p_restaurantes, p_permisos);
  return uid;
end $$;

create or replace function public.admin_editar_usuario(p_usuario text, p_tipo text, p_restaurantes uuid[], p_permisos jsonb)
returns void
language plpgsql security definer set search_path = public, auth as $$
declare uid uuid;
begin
  if not es_superadmin() then raise exception 'Solo para el maestro'; end if;
  select id into uid from auth.users where lower(email) = email_de_usuario(p_usuario);
  if uid is null then raise exception 'No existe el usuario %', p_usuario; end if;
  if exists (select 1 from superadmins where user_id = uid) then raise exception 'El maestro ya tiene acceso a todo'; end if;
  perform admin_guardar_accesos(uid, p_tipo, p_restaurantes, p_permisos);
end $$;

drop function if exists public.admin_usuarios();
create or replace function public.admin_usuarios()
returns table (usuario text, email text, tipo text, restaurantes text[], restaurante_ids uuid[], permisos jsonb,
               creado timestamptz, ultimo_acceso timestamptz)
language plpgsql security definer set search_path = public, auth stable as $$
begin
  if not es_superadmin() then raise exception 'Solo para el maestro'; end if;
  return query
  select coalesce(u.raw_user_meta_data->>'usuario', u.email::text),
         u.email::text,
         case when exists (select 1 from superadmins s where s.user_id = u.id) then 'maestro'
              when exists (select 1 from accesos a where a.user_id = u.id and a.tipo = 'almacen') then 'almacen'
              when exists (select 1 from accesos a where a.user_id = u.id)
                or exists (select 1 from restaurantes r where r.owner_id = u.id) then 'restaurante'
              else 'sin acceso' end,
         coalesce(array(select r.nombre from restaurantes r
                         where r.id in (select a.restaurante_id from accesos a where a.user_id = u.id)
                            or r.owner_id = u.id
                         order by 1), '{}'),
         coalesce(array(select a.restaurante_id from accesos a where a.user_id = u.id), '{}'),
         coalesce((select a.permisos from accesos a where a.user_id = u.id and a.tipo = 'restaurante' limit 1),
                  case when exists (select 1 from restaurantes r where r.owner_id = u.id)
                       then '{"pedidos":true,"albaranes":true,"catalogo":true,"personalizar":true}'::jsonb
                       else '{}'::jsonb end),
         u.created_at, u.last_sign_in_at
    from auth.users u
   order by 3, 1;
end $$;

drop function if exists public.admin_restaurantes();
create or replace function public.admin_restaurantes()
returns table (id uuid, nombre text, color text, logo_url text, activo boolean, creado timestamptz,
               productos bigint, pendientes bigint, albaranes bigint, usuarios text[])
language plpgsql security definer set search_path = public, auth stable as $$
begin
  if not es_superadmin() then raise exception 'Solo para el maestro'; end if;
  return query
  select r.id, r.nombre, r.color, r.logo_url, r.activo, r.creado,
         (select count(*) from productos p where p.restaurante_id = r.id and p.activo),
         (select count(*) from pedidos p where p.restaurante_id = r.id and p.estado = 'pendiente'),
         (select count(*) from albaranes a where a.restaurante_id = r.id),
         coalesce(array(
           select coalesce(u.raw_user_meta_data->>'usuario', u.email::text) || case when a.tipo = 'almacen' then ' (almacén)' else '' end
             from accesos a join auth.users u on u.id = a.user_id where a.restaurante_id = r.id
           union
           select coalesce(u.raw_user_meta_data->>'usuario', u.email::text) from auth.users u where u.id = r.owner_id
           order by 1), '{}')
    from restaurantes r
   order by r.nombre;
end $$;

do $$
declare f text;
begin
  foreach f in array array[
    'public.permiso(uuid, text)',
    'public.mi_rol()',
    'public.admin_crear_usuario(text, text, text, uuid[], jsonb)',
    'public.admin_editar_usuario(text, text, uuid[], jsonb)',
    'public.admin_usuarios()',
    'public.admin_restaurantes()'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;

-- ---------- Circuito del pedido, plantillas y caducidades -------------
-- Estados de un pedido:  pendiente (enviado) → en preparación (preparando_at)
--                        → completado (servido, con albarán) → recibido (recibido_at en el albarán)
--                        o cancelado.

-- Nombre visible de la cuenta actual (usuario o email)
create or replace function public.nombre_usuario()
returns text
language sql security definer set search_path = public, auth stable as $$
  select coalesce(raw_user_meta_data->>'usuario', email::text) from auth.users where id = auth.uid();
$$;

alter table public.pedidos
  add column if not exists nota                 text,
  add column if not exists creado_por           uuid,
  add column if not exists creado_por_nombre    text,
  add column if not exists preparando_at        timestamptz,
  add column if not exists preparado_por_nombre text,
  add column if not exists editado_at           timestamptz,
  add column if not exists cancelado_at         timestamptz,
  add column if not exists cancelado_por_nombre text;

alter table public.albaranes
  add column if not exists pedido_id            uuid,
  add column if not exists nota                 text,
  add column if not exists pedido_creado        timestamptz,
  add column if not exists pedido_por_nombre    text,
  add column if not exists preparado_por_nombre text,
  add column if not exists recibido_at          timestamptz,
  add column if not exists recibido_por_nombre  text,
  add column if not exists recepcion            jsonb,
  add column if not exists recepcion_nota       text;
create index if not exists albaranes_pedido_idx on public.albaranes (pedido_id);
create index if not exists pedidos_creado_idx on public.pedidos (restaurante_id, creado desc);

-- Quién hace cada pedido: lo pone la base de datos, no la app
create or replace function public.pedido_autor()
returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null then
    new.creado_por := auth.uid();
    new.creado_por_nombre := nombre_usuario();
  end if;
  return new;
end $$;
drop trigger if exists pedido_autor on public.pedidos;
create trigger pedido_autor before insert on public.pedidos for each row execute function public.pedido_autor();

-- Almacén: al marcar el primer artículo, el pedido pasa a "en preparación"
create or replace function public.marcar_item(p_pedido uuid, p_idx integer, p_color text)
returns jsonb
language sql as $$
  update public.pedidos
     set items = jsonb_set(items::jsonb, array[p_idx::text, 'color'],
                           coalesce(to_jsonb(nullif(p_color, '')), 'null'::jsonb)),
         preparando_at = coalesce(preparando_at, now()),
         preparado_por_nombre = coalesce(preparado_por_nombre, public.nombre_usuario())
   where id = p_pedido and estado = 'pendiente'
  returning items::jsonb;
$$;

create or replace function public.marcar_todo(p_pedido uuid, p_color text)
returns jsonb
language sql as $$
  update public.pedidos
     set items = (select coalesce(jsonb_agg(e || jsonb_build_object('color', p_color) order by n), '[]'::jsonb)
                    from jsonb_array_elements(items::jsonb) with ordinality as t(e, n)),
         preparando_at = coalesce(preparando_at, now()),
         preparado_por_nombre = coalesce(preparado_por_nombre, public.nombre_usuario())
   where id = p_pedido and estado = 'pendiente'
  returning items::jsonb;
$$;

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
   where id = p_pedido and estado = 'pendiente' and permiso(restaurante_id, 'almacen')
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
  insert into albaranes (restaurante_id, numero, pv_id, pv_nombre, items, estado, origen, persona,
                         pedido_id, nota, pedido_creado, pedido_por_nombre, preparado_por_nombre)
  values (p.restaurante_id, 'ALB-' || lpad(n::text, 4, '0'), p.pv_id, p.pv_nombre, p.items, est, p.origen, p.persona,
          p.id, p.nota, p.creado, p.creado_por_nombre, coalesce(p.preparado_por_nombre, nombre_usuario()))
  returning * into res;
  update pedidos set estado = 'completado', preparando_at = coalesce(preparando_at, now()) where id = p_pedido;
  return row_to_json(res);
end $$;

-- Restaurante: corregir o cancelar mientras el almacén no haya empezado
create or replace function public.editar_pedido(p_pedido uuid, p_items jsonb, p_nota text)
returns void
language plpgsql security definer set search_path = public as $$
declare p pedidos;
begin
  select * into p from pedidos where id = p_pedido for update;
  if not found or not permiso(p.restaurante_id, 'pedidos') then raise exception 'No tienes permiso para este pedido'; end if;
  if p.estado <> 'pendiente' or p.preparando_at is not null then
    raise exception 'El almacén ya ha empezado a preparar este pedido: ya no se puede cambiar';
  end if;
  if jsonb_array_length(coalesce(p_items, '[]'::jsonb)) = 0 then raise exception 'El pedido no puede quedar vacío'; end if;
  update pedidos set items = p_items, nota = nullif(trim(coalesce(p_nota, '')), ''), editado_at = now() where id = p_pedido;
end $$;

create or replace function public.cancelar_pedido(p_pedido uuid)
returns void
language plpgsql security definer set search_path = public as $$
declare p pedidos;
begin
  select * into p from pedidos where id = p_pedido for update;
  if not found or not permiso(p.restaurante_id, 'pedidos') then raise exception 'No tienes permiso para este pedido'; end if;
  if p.estado <> 'pendiente' or p.preparando_at is not null then
    raise exception 'El almacén ya ha empezado a preparar este pedido: ya no se puede cancelar';
  end if;
  update pedidos set estado = 'cancelado', cancelado_at = now(), cancelado_por_nombre = nombre_usuario() where id = p_pedido;
end $$;

-- Restaurante: confirmar lo que ha llegado. p_recepcion = [{idx, ok, nota}]
create or replace function public.confirmar_recepcion(p_albaran uuid, p_recepcion jsonb, p_nota text)
returns void
language plpgsql security definer set search_path = public as $$
declare a albaranes;
begin
  select * into a from albaranes where id = p_albaran for update;
  if not found or not (permiso(a.restaurante_id, 'pedidos') or permiso(a.restaurante_id, 'albaranes')) then
    raise exception 'No tienes permiso para este albarán';
  end if;
  if a.recibido_at is not null then raise exception 'Este pedido ya se marcó como recibido'; end if;
  update albaranes set recibido_at = now(), recibido_por_nombre = nombre_usuario(),
         recepcion = coalesce(p_recepcion, '[]'::jsonb), recepcion_nota = nullif(trim(coalesce(p_nota, '')), '')
   where id = p_albaran;
end $$;

-- "Mis pedidos" del restaurante, con su albarán (aunque no tenga permiso de albaranes)
create or replace function public.mis_pedidos(p_restaurante uuid, p_limite integer default 60)
returns json
language plpgsql security definer set search_path = public stable as $$
begin
  if not permiso(p_restaurante, 'pedidos') then raise exception 'No tienes permiso para ver los pedidos'; end if;
  return coalesce((
    select json_agg(x order by x.creado desc) from (
      select p.id, p.creado, p.estado, p.items, p.nota, p.origen, p.persona, p.creado_por_nombre,
             p.preparando_at, p.preparado_por_nombre, p.editado_at, p.cancelado_at, p.cancelado_por_nombre,
             (select row_to_json(a) from (
                select al.id, al.numero, al.estado, al.items, al.creado, al.preparado_por_nombre,
                       al.recibido_at, al.recibido_por_nombre, al.recepcion, al.recepcion_nota
                  from albaranes al where al.pedido_id = p.id limit 1) a) as albaran
        from pedidos p
       where p.restaurante_id = p_restaurante
       order by p.creado desc
       limit greatest(1, least(coalesce(p_limite, 60), 300))) x), '[]'::json);
end $$;

-- ---------- Pedidos habituales (plantillas) ----------------------------
create table if not exists public.plantillas (
  id                uuid primary key default gen_random_uuid(),
  restaurante_id    uuid not null references public.restaurantes(id) on delete cascade,
  nombre            text not null,
  zona              text,
  items             jsonb not null default '[]'::jsonb,
  creado_por_nombre text,
  creado            timestamptz not null default now()
);
create index if not exists plantillas_restaurante_idx on public.plantillas (restaurante_id);

-- ---------- Caducidades ------------------------------------------------
create table if not exists public.caducidades (
  id                 uuid primary key default gen_random_uuid(),
  restaurante_id     uuid not null references public.restaurantes(id) on delete cascade,
  producto_id        uuid,
  producto           text not null,
  cantidad           numeric,
  unidad             text,
  lote               text,
  ubicacion          text,
  fecha              date not null,
  accion             text not null default 'usar' check (accion in ('usar', 'merma', 'devolver', 'revisar')),
  estado             text not null default 'pendiente' check (estado in ('pendiente', 'resuelto')),
  nota               text,
  creado_por_nombre  text,
  resuelto_por_nombre text,
  resuelto_at        timestamptz,
  creado             timestamptz not null default now()
);
create index if not exists caducidades_fecha_idx on public.caducidades (restaurante_id, fecha);

create or replace function public.caducidad_autor()
returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if tg_op = 'INSERT' and auth.uid() is not null then new.creado_por_nombre := nombre_usuario(); end if;
  if tg_op = 'UPDATE' and new.estado = 'resuelto' and old.estado <> 'resuelto' then
    new.resuelto_at := now(); new.resuelto_por_nombre := nombre_usuario();
  end if;
  if tg_op = 'UPDATE' and new.estado = 'pendiente' then new.resuelto_at := null; new.resuelto_por_nombre := null; end if;
  return new;
end $$;
drop trigger if exists caducidad_autor on public.caducidades;
create trigger caducidad_autor before insert or update on public.caducidades for each row execute function public.caducidad_autor();

-- Permiso nuevo "caducidades": el almacén lo tiene siempre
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
             'caducidades',  coalesce((p_permisos->>'caducidades')::boolean, false))
         else '{}'::jsonb end
    from unnest(p_restaurantes) r;
  update auth.users set raw_user_meta_data = coalesce(raw_user_meta_data, '{}'::jsonb) || jsonb_build_object('tipo', p_tipo, 'maestro', false)
   where id = uid;
end $$;
revoke execute on function public.admin_guardar_accesos(uuid, text, uuid[], jsonb) from public, anon, authenticated;

-- Permisos de las tablas nuevas
alter table public.plantillas  enable row level security;
alter table public.caducidades enable row level security;
revoke all on public.plantillas, public.caducidades from anon;
grant select, insert, update, delete on public.plantillas, public.caducidades to authenticated;
do $$
declare pol text;
begin
  foreach pol in array array['leer','insertar','modificar','borrar'] loop
    execute format('drop policy if exists %I on public.plantillas', pol);
    execute format('drop policy if exists %I on public.caducidades', pol);
  end loop;
  create policy "leer"      on public.plantillas for select to authenticated using (public.permiso(restaurante_id, 'pedidos'));
  create policy "insertar"  on public.plantillas for insert to authenticated with check (public.permiso(restaurante_id, 'pedidos'));
  create policy "modificar" on public.plantillas for update to authenticated using (public.permiso(restaurante_id, 'pedidos')) with check (public.permiso(restaurante_id, 'pedidos'));
  create policy "borrar"    on public.plantillas for delete to authenticated using (public.permiso(restaurante_id, 'pedidos'));
  create policy "leer"      on public.caducidades for select to authenticated using (public.permiso(restaurante_id, 'caducidades'));
  create policy "insertar"  on public.caducidades for insert to authenticated with check (public.permiso(restaurante_id, 'caducidades'));
  create policy "modificar" on public.caducidades for update to authenticated using (public.permiso(restaurante_id, 'caducidades')) with check (public.permiso(restaurante_id, 'caducidades'));
  create policy "borrar"    on public.caducidades for delete to authenticated using (public.permiso(restaurante_id, 'caducidades'));
end $$;

do $$
declare f text;
begin
  foreach f in array array[
    'public.nombre_usuario()',
    'public.editar_pedido(uuid, jsonb, text)',
    'public.cancelar_pedido(uuid)',
    'public.confirmar_recepcion(uuid, jsonb, text)',
    'public.mis_pedidos(uuid, integer)',
    'public.permiso(uuid, text)'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;

do $$
begin
  begin alter publication supabase_realtime add table public.caducidades; exception when duplicate_object then null; end;
end $$;

-- ============================================================
-- v3 · Notificaciones push (web / PWA) con la app cerrada
--   Las claves VAPID y el secreto compartido viven en Supabase Vault:
--     push_vapid_publica, push_vapid_privada, push_secreto
--   (se crean una vez con vault.create_secret; nunca van en la app).
-- ============================================================
create extension if not exists pg_net with schema extensions;

create table if not exists public.push_suscripciones (
  endpoint  text primary key,
  user_id   uuid not null references auth.users(id) on delete cascade,
  p256dh    text not null,
  auth      text not null,
  creado    timestamptz not null default now()
);
create index if not exists push_suscripciones_user_idx on public.push_suscripciones (user_id);
alter table public.push_suscripciones enable row level security;
drop policy if exists push_propias on public.push_suscripciones;
create policy push_propias on public.push_suscripciones for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
revoke all on public.push_suscripciones from anon;
grant select, insert, update, delete on public.push_suscripciones to authenticated;

-- Configuración para la Edge Function (solo service_role)
create or replace function public.push_config()
returns json language sql security definer set search_path = public, vault stable as $$
  select json_build_object(
    'publica', (select decrypted_secret from vault.decrypted_secrets where name = 'push_vapid_publica'),
    'privada', (select decrypted_secret from vault.decrypted_secrets where name = 'push_vapid_privada'),
    'secreto', (select decrypted_secret from vault.decrypted_secrets where name = 'push_secreto'));
$$;
revoke all on function public.push_config() from public, anon, authenticated;
grant execute on function public.push_config() to service_role;

-- Envía un aviso a una lista de usuarios (asíncrono vía pg_net; nunca bloquea el pedido)
create or replace function public.avisar_push(p_usuarios uuid[], p_titulo text, p_cuerpo text, p_tag text default null)
returns void language plpgsql security definer set search_path = public, vault, extensions as $$
declare subs json; sec text;
begin
  select json_agg(json_build_object('endpoint', s.endpoint, 'keys', json_build_object('p256dh', s.p256dh, 'auth', s.auth)))
    into subs from push_suscripciones s where s.user_id = any(p_usuarios);
  if subs is null then return; end if;
  select decrypted_secret into sec from vault.decrypted_secrets where name = 'push_secreto';
  if sec is null then return; end if;
  perform net.http_post(
    url := 'https://ugdarmnwhfpwoawxdqca.supabase.co/functions/v1/enviar-push',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secreto', sec),
    body := jsonb_build_object('subs', subs, 'titulo', p_titulo, 'cuerpo', p_cuerpo, 'tag', p_tag));
exception when others then
  raise warning 'avisar_push: %', sqlerrm;   -- un fallo de avisos nunca impide guardar el pedido
end $$;
revoke all on function public.avisar_push(uuid[], text, text, text) from public, anon, authenticated;

-- Pedido nuevo → usuarios de almacén de ese restaurante
create or replace function public.push_pedido_nuevo()
returns trigger language plpgsql security definer set search_path = public as $$
declare dest uuid[]; rnom text;
begin
  select array_agg(a.user_id) into dest from accesos a where a.restaurante_id = new.restaurante_id and a.tipo = 'almacen';
  if dest is null then return new; end if;
  select nombre into rnom from restaurantes where id = new.restaurante_id;
  perform avisar_push(dest, 'Nuevo pedido · ' || coalesce(rnom, ''),
    coalesce(new.pv_nombre, '') || ' · ' || jsonb_array_length(coalesce(new.items, '[]'::jsonb)) || ' artículos'
      || coalesce(' · ' || nullif(new.creado_por_nombre, ''), '')
      || coalesce(E'\nNota: ' || nullif(new.nota, ''), ''),
    'pedido-' || new.id);
  return new;
end $$;
drop trigger if exists push_pedido_nuevo on public.pedidos;
create trigger push_pedido_nuevo after insert on public.pedidos for each row execute function public.push_pedido_nuevo();

-- Pedido servido → quien lo hizo (o, si no consta, los usuarios del restaurante)
create or replace function public.push_pedido_servido()
returns trigger language plpgsql security definer set search_path = public as $$
declare dest uuid[];
begin
  if new.estado = 'completado' and old.estado is distinct from 'completado' then
    if new.creado_por is not null then dest := array[new.creado_por];
    else select array_agg(a.user_id) into dest from accesos a where a.restaurante_id = new.restaurante_id and a.tipo = 'restaurante';
    end if;
    if dest is not null then
      perform avisar_push(dest, 'Pedido servido',
        coalesce(new.pv_nombre, '') || ' · confirma la recepción cuando llegue', 'servido-' || new.id);
    end if;
  end if;
  return new;
end $$;
drop trigger if exists push_pedido_servido on public.pedidos;
create trigger push_pedido_servido after update of estado on public.pedidos for each row execute function public.push_pedido_servido();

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

-- ---------- Funciones: solo para cuentas con sesión ------------------
do $$
declare f text;
begin
  foreach f in array array[
    'public.mi_restaurante()',
    'public.es_superadmin()',
    'public.es_maestro_de(uuid)',
    'public.puede_acceder(uuid)',
    'public.mi_rol()',
    'public.admin_restaurantes()',
    'public.admin_activar(uuid, boolean)',
    'public.admin_asignar_maestro(text, uuid)',
    'public.admin_quitar_maestro(text, uuid)',
    'public.admin_asignar_dueno(text, uuid)',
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

-- ---------- Administrador de la plataforma ---------------------------
-- Cambia el email por el de TU cuenta (regístrate antes en la app como
-- usuario maestro) y ejecuta el script. Se puede repetir sin problema.
insert into public.superadmins (user_id)
select id from auth.users where lower(email) = lower('brandoncasanovad@gmail.com')
on conflict do nothing;

