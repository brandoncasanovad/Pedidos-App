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

