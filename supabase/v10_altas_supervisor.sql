-- =====================================================================
--  v10 · Alta de restaurantes con aprobación y gestión de usuarios por el supervisor
--  Idempotente: se puede ejecutar varias veces.
--
--  1. ALTA ABIERTA CON APROBACIÓN: cualquiera rellena nombre, correo, contraseña, logo y color.
--     Se guarda como SOLICITUD (sin crear cuenta). El maestro la aprueba o la rechaza;
--     al aprobarla se crean la cuenta (entra con su correo), el restaurante y su código de enlace.
--     La contraseña solo se guarda cifrada (bcrypt) y se borra al resolver la solicitud.
--  2. SUPERVISOR: crea usuarios de restaurante en sus restaurantes, cambia sus permisos,
--     su contraseña y los bloquea. Nunca toca usuarios de otros restaurantes ni de otro tipo.
-- =====================================================================

-- ---------- Cuenta de Auth (uso interno) -----------------------------
create or replace function public.crear_cuenta(p_email text, p_hash text, p_usuario text)
returns uuid
language plpgsql security definer set search_path = public, auth, extensions as $$
declare uid uuid := gen_random_uuid();
begin
  if exists (select 1 from auth.users where lower(email) = lower(p_email)) then raise exception 'Ya existe una cuenta con %', p_email; end if;
  insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
                          confirmation_token, recovery_token, email_change_token_new, email_change)
  values ('00000000-0000-0000-0000-000000000000', uid, 'authenticated', 'authenticated', lower(p_email),
          p_hash, now(), '{"provider":"email","providers":["email"]}'::jsonb,
          jsonb_build_object('usuario', p_usuario), now(), now(), '', '', '', '');
  insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
  values (gen_random_uuid(), uid, uid::text,
          jsonb_build_object('sub', uid::text, 'email', lower(p_email), 'email_verified', true, 'phone_verified', false),
          'email', now(), now(), now());
  return uid;
end $$;
revoke execute on function public.crear_cuenta(text, text, text) from public, anon, authenticated;

-- ---------- 1. Solicitudes de alta -----------------------------------
create table if not exists public.altas_restaurante (
  id             uuid primary key default gen_random_uuid(),
  nombre         text not null,
  correo         text not null,
  clave_hash     text,                 -- bcrypt; se borra al resolver
  logo           text,                 -- imagen pequeña (data:image/…)
  color          text,
  estado         text not null default 'pendiente' check (estado in ('pendiente', 'aprobada', 'rechazada')),
  motivo         text,
  creado         timestamptz not null default now(),
  resuelto_por   text,
  resuelto_at    timestamptz,
  restaurante_id uuid references public.restaurantes(id) on delete set null
);
create unique index if not exists altas_pendiente_correo_idx on public.altas_restaurante (lower(correo)) where estado = 'pendiente';
alter table public.altas_restaurante enable row level security;
revoke all on public.altas_restaurante from anon, authenticated;

create or replace function public.alta_solicitar(p_nombre text, p_correo text, p_clave text, p_logo text default null, p_color text default null)
returns json
language plpgsql security definer set search_path = public, auth, extensions as $$
declare
  nom text := trim(coalesce(p_nombre, ''));
  cor text := lower(trim(coalesce(p_correo, '')));
  a   altas_restaurante;
  dest uuid[];
begin
  if length(nom) < 2 or length(nom) > 80 then raise exception 'Escribe el nombre del restaurante'; end if;
  if cor !~ '^[^@\s]+@[^@\s]+\.[a-z]{2,}$' or length(cor) > 120 then raise exception 'El correo no es válido'; end if;
  if cor like '%@usuarios.pedidos.local' then raise exception 'El correo no es válido'; end if;
  if length(coalesce(p_clave, '')) < 8 then raise exception 'La contraseña debe tener al menos 8 caracteres'; end if;
  if p_logo is not null and (p_logo !~ '^data:image/(png|jpeg|webp);base64,' or length(p_logo) > 200000) then
    raise exception 'El logo no es válido o es demasiado grande';
  end if;
  if p_color is not null and p_color !~ '^#[0-9A-Fa-f]{6}$' then raise exception 'Color no válido'; end if;
  if exists (select 1 from auth.users where lower(email) = cor) then raise exception 'Ya existe una cuenta con ese correo. Inicia sesión'; end if;
  if exists (select 1 from altas_restaurante where lower(correo) = cor and estado = 'pendiente') then
    raise exception 'Ya hay una solicitud de alta con ese correo pendiente de aprobar';
  end if;
  -- Freno contra envíos masivos
  if (select count(*) from altas_restaurante where estado = 'pendiente') >= 30
     or (select count(*) from altas_restaurante where creado > now() - interval '1 hour') >= 15 then
    raise exception 'Ahora mismo no se pueden recibir más solicitudes. Inténtalo más tarde';
  end if;
  insert into altas_restaurante (nombre, correo, clave_hash, logo, color)
  values (nom, cor, crypt(p_clave, gen_salt('bf')), p_logo, coalesce(p_color, '#185FA5'))
  returning * into a;
  select array_agg(user_id) into dest from superadmins;
  perform avisar_push(coalesce(dest, '{}'), 'Nueva solicitud de alta', nom || ' (' || cor || ') quiere darse de alta en Wareorders. Apruébala o recházala en Administración.', 'alta');
  return json_build_object('id', a.id, 'estado', a.estado);
end $$;

-- Tras un inicio de sesión fallido: ¿hay una solicitud con ese correo y esa contraseña?
create or replace function public.alta_estado(p_correo text, p_clave text)
returns json
language sql stable security definer set search_path = public, extensions as $$
  select json_build_object('estado', a.estado, 'nombre', a.nombre, 'motivo', a.motivo)
    from altas_restaurante a
   where lower(a.correo) = lower(trim(coalesce(p_correo, '')))
     and a.estado in ('pendiente', 'rechazada')
     and a.clave_hash is not null and a.clave_hash = crypt(coalesce(p_clave, ''), a.clave_hash)
   order by a.creado desc limit 1
$$;

create or replace function public.admin_altas()
returns table (id uuid, nombre text, correo text, logo text, color text, estado text, motivo text,
               creado timestamptz, resuelto_por text, resuelto_at timestamptz)
language plpgsql security definer set search_path = public stable as $$
begin
  if not es_superadmin() then raise exception 'Solo para el maestro'; end if;
  return query
  select a.id, a.nombre, a.correo, a.logo, a.color, a.estado, a.motivo, a.creado, a.resuelto_por, a.resuelto_at
    from altas_restaurante a
   where a.estado = 'pendiente' or a.resuelto_at > now() - interval '30 days'
   order by (a.estado = 'pendiente') desc, a.creado desc;
end $$;

create or replace function public.admin_alta_resolver(p_id uuid, p_aprobar boolean, p_motivo text default null)
returns uuid
language plpgsql security definer set search_path = public, auth, extensions as $$
declare a altas_restaurante; uid uuid; r restaurantes;
begin
  if not es_superadmin() then raise exception 'Solo para el maestro'; end if;
  select * into a from altas_restaurante where id = p_id for update;
  if a.id is null then raise exception 'No existe la solicitud'; end if;
  if a.estado <> 'pendiente' then raise exception 'Esta solicitud ya está resuelta'; end if;
  if not p_aprobar then
    update altas_restaurante set estado = 'rechazada', motivo = nullif(trim(coalesce(p_motivo, '')), ''),
           resuelto_por = nombre_usuario(), resuelto_at = now() where id = p_id;
    perform registrar_admin('alta rechazada', a.correo, jsonb_build_object('restaurante', a.nombre, 'motivo', p_motivo));
    return null;
  end if;
  uid := crear_cuenta(a.correo, a.clave_hash, a.correo);
  insert into restaurantes (nombre, color, logo_url) values (a.nombre, coalesce(a.color, '#185FA5'), a.logo) returning * into r;
  insert into restaurante_privado (restaurante_id) values (r.id) on conflict do nothing;
  insert into puntos_venta (restaurante_id, nombre) values (r.id, r.nombre);
  perform sembrar_estructura(r.id);
  -- La cuenta del restaurante es su responsable: todos los permisos
  perform admin_guardar_accesos(uid, 'restaurante', array[r.id],
    '{"pedidos":true,"albaranes":true,"catalogo":true,"personalizar":true,"caducidades":true,"informes":true,"mermas":true,"inventarios":true}'::jsonb, null);
  update altas_restaurante set estado = 'aprobada', clave_hash = null, restaurante_id = r.id,
         resuelto_por = nombre_usuario(), resuelto_at = now() where id = p_id;
  perform registrar_admin('alta aprobada', a.correo, jsonb_build_object('restaurante', a.nombre));
  return r.id;
end $$;

-- La contraseña cifrada de las solicitudes rechazadas se borra a los 30 días
create or replace function public.altas_limpiar()
returns void language sql security definer set search_path = public as $$
  update altas_restaurante set clave_hash = null where estado = 'rechazada' and resuelto_at < now() - interval '30 days' and clave_hash is not null
$$;
revoke execute on function public.altas_limpiar() from public, anon, authenticated;

-- ---------- 2. El supervisor gestiona los usuarios de sus restaurantes ----
-- ¿Puede la cuenta actual gestionar a este usuario? (maestro, o supervisor de su restaurante)
create or replace function public.puede_gestionar_usuario(uid uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select uid <> auth.uid() and tipo_de(uid) = 'restaurante' and (
         es_superadmin()
      or exists (select 1 from accesos t join accesos s on s.restaurante_id = t.restaurante_id
                  where t.user_id = uid and t.tipo = 'restaurante'
                    and s.user_id = auth.uid() and s.tipo = 'supervisor'))
$$;
revoke execute on function public.puede_gestionar_usuario(uuid) from public, anon, authenticated;

create or replace function public.es_supervisor_de(p_restaurante uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select es_superadmin() or exists (select 1 from accesos where user_id = auth.uid() and restaurante_id = p_restaurante and tipo = 'supervisor')
$$;
revoke execute on function public.es_supervisor_de(uuid) from public, anon, authenticated;

create or replace function public.sup_usuarios(p_restaurante uuid)
returns table (usuario text, permisos jsonb, ultimo_acceso timestamptz, bloqueado boolean)
language plpgsql security definer set search_path = public, auth stable as $$
begin
  if not es_supervisor_de(p_restaurante) then raise exception 'Solo el supervisor del restaurante'; end if;
  return query
  select coalesce(u.raw_user_meta_data->>'usuario', u.email::text), a.permisos, u.last_sign_in_at, coalesce(u.banned_until > now(), false)
    from accesos a join auth.users u on u.id = a.user_id
   where a.restaurante_id = p_restaurante and a.tipo = 'restaurante'
   order by 1;
end $$;

create or replace function public.uid_de_usuario(p_usuario text)
returns uuid language sql stable security definer set search_path = public, auth as $$
  select id from auth.users where lower(email) = email_de_usuario(p_usuario) limit 1
$$;
revoke execute on function public.uid_de_usuario(text) from public, anon, authenticated;

create or replace function public.sup_crear_usuario(p_restaurante uuid, p_usuario text, p_clave text, p_permisos jsonb)
returns void
language plpgsql security definer set search_path = public, auth, extensions as $$
declare uid uuid; em text := email_de_usuario(p_usuario);
begin
  if not es_supervisor_de(p_restaurante) then raise exception 'Solo el supervisor del restaurante'; end if;
  if trim(coalesce(p_usuario, '')) = '' then raise exception 'Falta el nombre de usuario'; end if;
  if position('@' in p_usuario) > 0 then raise exception 'El usuario no lleva @ (es un nombre, no un email)'; end if;
  if length(coalesce(p_clave, '')) < 6 then raise exception 'La contraseña debe tener al menos 6 caracteres'; end if;
  uid := crear_cuenta(em, crypt(p_clave, gen_salt('bf')), trim(p_usuario));
  perform admin_guardar_accesos(uid, 'restaurante', array[p_restaurante], p_permisos, null);
  perform registrar_admin('crear', trim(p_usuario), accesos_resumen(uid));
end $$;

create or replace function public.sup_editar_permisos(p_usuario text, p_permisos jsonb)
returns void
language plpgsql security definer set search_path = public, auth as $$
declare uid uuid := uid_de_usuario(p_usuario); rid uuid; antes jsonb;
begin
  if uid is null or not puede_gestionar_usuario(uid) then raise exception 'No puedes cambiar este usuario'; end if;
  select restaurante_id into rid from accesos where user_id = uid and tipo = 'restaurante' limit 1;
  antes := accesos_resumen(uid);
  perform admin_guardar_accesos(uid, 'restaurante', array[rid], p_permisos, null);
  perform registrar_admin('editar', p_usuario, jsonb_build_object('antes', antes, 'despues', accesos_resumen(uid)));
end $$;

create or replace function public.sup_cambiar_clave(p_usuario text, p_clave text)
returns void
language plpgsql security definer set search_path = public, auth, extensions as $$
declare uid uuid := uid_de_usuario(p_usuario);
begin
  if uid is null or not puede_gestionar_usuario(uid) then raise exception 'No puedes cambiar este usuario'; end if;
  if length(coalesce(p_clave, '')) < 6 then raise exception 'La contraseña debe tener al menos 6 caracteres'; end if;
  update auth.users set encrypted_password = crypt(p_clave, gen_salt('bf')), updated_at = now() where id = uid;
  perform registrar_admin('contraseña', p_usuario);
end $$;

create or replace function public.sup_bloquear(p_usuario text, p_bloquear boolean)
returns void
language plpgsql security definer set search_path = public, auth as $$
declare uid uuid := uid_de_usuario(p_usuario);
begin
  if uid is null or not puede_gestionar_usuario(uid) then raise exception 'No puedes cambiar este usuario'; end if;
  update auth.users set banned_until = case when p_bloquear then 'infinity'::timestamptz end, updated_at = now() where id = uid;
  perform registrar_admin(case when p_bloquear then 'bloquear' else 'desbloquear' end, p_usuario);
end $$;

-- ---------- Permisos de ejecución ------------------------------------
do $$
declare f text;
begin
  -- Alta: también sin sesión (es el formulario público)
  foreach f in array array['public.alta_solicitar(text, text, text, text, text)', 'public.alta_estado(text, text)'] loop
    execute format('revoke execute on function %s from public', f);
    execute format('grant execute on function %s to anon, authenticated', f);
  end loop;
  foreach f in array array[
    'public.admin_altas()', 'public.admin_alta_resolver(uuid, boolean, text)',
    'public.sup_usuarios(uuid)', 'public.sup_crear_usuario(uuid, text, text, jsonb)', 'public.sup_editar_permisos(text, jsonb)',
    'public.sup_cambiar_clave(text, text)', 'public.sup_bloquear(text, boolean)'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
