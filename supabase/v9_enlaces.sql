-- =====================================================================
--  v9 · Enlaces por código: almacenes y supervisores
--  Idempotente: se puede ejecutar varias veces.
--
--  · Cada restaurante tiene un CÓDIGO DE ENLACE secreto (restaurante_privado.codigo_enlace).
--    Lo ven solo el maestro y quien tenga «personalizar» en ese restaurante; se puede regenerar.
--  · El ALMACÉN pasa a ser una ficha propia (almacenes); sus usuarios cuelgan de ella.
--  · El SUPERVISOR (managers, area managers) es un usuario que ve y gestiona sus restaurantes.
--  · Almacén y supervisor piden el enlace escribiendo el código; el restaurante lo acepta o lo rechaza.
--  · Las filas de «accesos» de almacén y supervisor salen de los enlaces aceptados (no se escriben a mano).
-- =====================================================================

-- ---------- 1. Código de enlace del restaurante ----------------------
create or replace function public.gen_codigo_enlace()
returns text language plpgsql volatile set search_path = public, extensions as $$
declare
  abc constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';   -- sin 0/O ni 1/I/L
  b bytea; s text; i int;
begin
  loop
    b := gen_random_bytes(8); s := '';
    for i in 0..7 loop
      s := s || substr(abc, 1 + (get_byte(b, i) % length(abc)), 1);
      if i = 3 then s := s || '-'; end if;
    end loop;
    exit when not exists (select 1 from restaurante_privado where codigo_enlace = s);
  end loop;
  return s;
end $$;
revoke execute on function public.gen_codigo_enlace() from public, anon, authenticated;

alter table public.restaurante_privado add column if not exists codigo_enlace text;
alter table public.restaurante_privado alter column codigo_enlace set default public.gen_codigo_enlace();
create unique index if not exists restaurante_privado_codigo_idx on public.restaurante_privado (codigo_enlace);
-- Todos los restaurantes tienen su fila privada y su código
insert into public.restaurante_privado (restaurante_id) select id from public.restaurantes on conflict do nothing;
update public.restaurante_privado set codigo_enlace = public.gen_codigo_enlace() where codigo_enlace is null;

-- Al crear un restaurante se crea su fila privada con el código (sin chocar con quien la cree después)
create or replace function public.restaurante_privado_alta()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into restaurante_privado (restaurante_id) values (new.id) on conflict do nothing;
  return new;
end $$;
revoke execute on function public.restaurante_privado_alta() from public, anon, authenticated;
drop trigger if exists restaurante_privado_alta on public.restaurantes;
create trigger restaurante_privado_alta after insert on public.restaurantes
  for each row execute function public.restaurante_privado_alta();

-- crear_mi_restaurante insertaba la fila privada a mano: ahora la pone el trigger (se evita el choque)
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
  insert into restaurante_privado (restaurante_id) values (r.id) on conflict do nothing;

  -- Estructura estándar de partida (luego cada restaurante la cambia)
  insert into puntos_venta (restaurante_id, nombre) values (r.id, r.nombre);
  perform sembrar_estructura(r.id);
  return r;
end $$;

-- ---------- 2. Almacenes y enlaces -----------------------------------
create table if not exists public.almacenes (
  id      uuid primary key default gen_random_uuid(),
  nombre  text not null,
  activo  boolean not null default true,
  creado  timestamptz not null default now()
);
create unique index if not exists almacenes_nombre_idx on public.almacenes (lower(nombre));

create table if not exists public.almacen_usuarios (
  user_id    uuid primary key references auth.users(id) on delete cascade,   -- un usuario, un almacén
  almacen_id uuid not null references public.almacenes(id) on delete cascade
);
create index if not exists almacen_usuarios_alm_idx on public.almacen_usuarios (almacen_id);

create table if not exists public.enlaces (
  id             uuid primary key default gen_random_uuid(),
  restaurante_id uuid not null references public.restaurantes(id) on delete cascade,
  tipo           text not null check (tipo in ('almacen', 'supervisor')),
  almacen_id     uuid references public.almacenes(id) on delete cascade,
  user_id        uuid references auth.users(id) on delete cascade,
  estado         text not null default 'pendiente' check (estado in ('pendiente', 'aceptado', 'rechazado', 'quitado')),
  solicitado_por text,
  solicitado_at  timestamptz not null default now(),
  resuelto_por   text,
  resuelto_at    timestamptz,
  check ((tipo = 'almacen' and almacen_id is not null and user_id is null)
      or (tipo = 'supervisor' and user_id is not null and almacen_id is null))
);
-- Solo un enlace vivo (pendiente o aceptado) por pareja
create unique index if not exists enlaces_vivo_alm_idx on public.enlaces (restaurante_id, almacen_id) where estado in ('pendiente', 'aceptado') and almacen_id is not null;
create unique index if not exists enlaces_vivo_sup_idx on public.enlaces (restaurante_id, user_id) where estado in ('pendiente', 'aceptado') and user_id is not null;
create index if not exists enlaces_rest_idx on public.enlaces (restaurante_id, estado);

-- Intentos de código (para frenar a quien pruebe códigos al azar)
create table if not exists public.enlace_intentos (
  user_id uuid not null,
  at      timestamptz not null default now(),
  ok      boolean not null
);
create index if not exists enlace_intentos_idx on public.enlace_intentos (user_id, at desc);

alter table public.almacenes        enable row level security;
alter table public.almacen_usuarios enable row level security;
alter table public.enlaces          enable row level security;
alter table public.enlace_intentos  enable row level security;
revoke all on public.almacenes, public.almacen_usuarios, public.enlaces, public.enlace_intentos from anon, authenticated;

-- ---------- 3. Accesos: nuevo tipo «supervisor» ----------------------
alter table public.accesos drop constraint if exists accesos_tipo_check;
alter table public.accesos add constraint accesos_tipo_check check (tipo in ('restaurante', 'almacen', 'supervisor'));

-- Supervisor: todo en sus restaurantes menos preparar pedidos (eso es del almacén)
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
                          when 'albaranes'    then a.tipo in ('almacen', 'supervisor') or coalesce((a.permisos->>'albaranes')::boolean, false)
                          when 'caducidades'  then a.tipo in ('almacen', 'supervisor') or coalesce((a.permisos->>'caducidades')::boolean, false)
                          else a.tipo = 'supervisor' or (a.tipo = 'restaurante' and coalesce((a.permisos->>p_clave)::boolean, false))
                        end);
$$;

create or replace function public.es_maestro_de(p_restaurante uuid)
returns boolean
language sql security definer set search_path = public stable as $$
  select es_superadmin()
      or exists (select 1 from accesos a where a.user_id = auth.uid() and a.restaurante_id = p_restaurante
                   and (a.tipo = 'supervisor' or coalesce((a.permisos->>'personalizar')::boolean, false)));
$$;

-- Rehace los accesos de almacén/supervisor de un usuario a partir de sus enlaces aceptados
create or replace function public.recalcular_accesos(uid uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  delete from accesos where user_id = uid and tipo in ('almacen', 'supervisor');
  insert into accesos (user_id, restaurante_id, tipo)
  select uid, e.restaurante_id, 'almacen'
    from enlaces e join almacen_usuarios m on m.almacen_id = e.almacen_id
   where m.user_id = uid and e.tipo = 'almacen' and e.estado = 'aceptado'
  on conflict do nothing;
  insert into accesos (user_id, restaurante_id, tipo)
  select uid, e.restaurante_id, 'supervisor'
    from enlaces e
   where e.user_id = uid and e.tipo = 'supervisor' and e.estado = 'aceptado'
  on conflict do nothing;
end $$;
revoke execute on function public.recalcular_accesos(uuid) from public, anon, authenticated;

create or replace function public.recalcular_enlace(e enlaces)
returns void language plpgsql security definer set search_path = public as $$
declare u uuid;
begin
  if e.tipo = 'supervisor' then perform recalcular_accesos(e.user_id);
  else
    for u in select user_id from almacen_usuarios where almacen_id = e.almacen_id loop perform recalcular_accesos(u); end loop;
  end if;
end $$;
revoke execute on function public.recalcular_enlace(enlaces) from public, anon, authenticated;

-- ---------- 4. Usuarios: tipo restaurante, almacén o supervisor ------
-- Tipo de una cuenta (sin contar al maestro)
create or replace function public.tipo_de(uid uuid)
returns text language sql stable security definer set search_path = public, auth as $$
  select case
    when exists (select 1 from superadmins where user_id = uid) then 'maestro'
    when exists (select 1 from almacen_usuarios where user_id = uid) then 'almacen'
    when (select raw_user_meta_data->>'tipo' from auth.users where id = uid) = 'supervisor' then 'supervisor'
    when exists (select 1 from accesos where user_id = uid and tipo = 'almacen') then 'almacen'
    when exists (select 1 from accesos where user_id = uid)
      or exists (select 1 from restaurantes where owner_id = uid) then 'restaurante'
    else 'sin acceso' end
$$;
revoke execute on function public.tipo_de(uuid) from public, anon, authenticated;

drop function if exists public.admin_guardar_accesos(uuid, text, uuid[], jsonb);
create or replace function public.admin_guardar_accesos(uid uuid, p_tipo text, p_restaurantes uuid[], p_permisos jsonb, p_almacen text default null)
returns void
language plpgsql security definer set search_path = public, auth as $$
declare aid uuid; antes text := tipo_de(uid);
begin
  if p_tipo not in ('restaurante', 'almacen', 'supervisor') then raise exception 'Tipo de usuario no válido'; end if;
  -- Si deja de ser supervisor, sus enlaces dejan de valer
  if antes = 'supervisor' and p_tipo <> 'supervisor' then
    update enlaces set estado = 'quitado', resuelto_por = nombre_usuario(), resuelto_at = now()
     where user_id = uid and estado in ('pendiente', 'aceptado');
  end if;
  delete from almacen_usuarios where user_id = uid;
  delete from accesos where user_id = uid;
  if p_tipo = 'restaurante' then
    if coalesce(array_length(p_restaurantes, 1), 0) <> 1 then raise exception 'Un usuario de restaurante pertenece a un solo restaurante'; end if;
    insert into accesos (user_id, restaurante_id, tipo, permisos)
    select uid, r, 'restaurante', jsonb_build_object(
             'pedidos',      coalesce((p_permisos->>'pedidos')::boolean, true),
             'albaranes',    coalesce((p_permisos->>'albaranes')::boolean, false),
             'catalogo',     coalesce((p_permisos->>'catalogo')::boolean, false),
             'personalizar', coalesce((p_permisos->>'personalizar')::boolean, false),
             'caducidades',  coalesce((p_permisos->>'caducidades')::boolean, false),
             'informes',     coalesce((p_permisos->>'informes')::boolean, false),
             'mermas',       coalesce((p_permisos->>'mermas')::boolean, false),
             'inventarios',  coalesce((p_permisos->>'inventarios')::boolean, false))
      from unnest(p_restaurantes) r;
  elsif p_tipo = 'almacen' then
    if trim(coalesce(p_almacen, '')) = '' then raise exception 'Elige o escribe el almacén'; end if;
    select id into aid from almacenes where lower(nombre) = lower(trim(p_almacen));
    if aid is null then insert into almacenes (nombre) values (trim(p_almacen)) returning id into aid; end if;
    insert into almacen_usuarios (user_id, almacen_id) values (uid, aid);
  end if;
  update auth.users set raw_user_meta_data = coalesce(raw_user_meta_data, '{}'::jsonb) || jsonb_build_object('tipo', p_tipo, 'maestro', false)
   where id = uid;
  perform recalcular_accesos(uid);
end $$;
revoke execute on function public.admin_guardar_accesos(uuid, text, uuid[], jsonb, text) from public, anon, authenticated;

-- Resumen legible para el historial de administración
create or replace function public.accesos_resumen(uid uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_strip_nulls(jsonb_build_object(
           'tipo', tipo_de(uid),
           'almacen', (select a.nombre from almacen_usuarios m join almacenes a on a.id = m.almacen_id where m.user_id = uid),
           'restaurantes', (select jsonb_agg(r.nombre order by r.nombre) from accesos a join restaurantes r on r.id = a.restaurante_id where a.user_id = uid),
           'permisos', (select a2.permisos from accesos a2 where a2.user_id = uid and a2.tipo = 'restaurante' limit 1)))
$$;
revoke execute on function public.accesos_resumen(uuid) from public, anon, authenticated;

drop function if exists public.admin_crear_usuario(text, text, text, uuid[], jsonb);
create or replace function public.admin_crear_usuario(p_usuario text, p_clave text, p_tipo text, p_restaurantes uuid[] default '{}',
                                                      p_permisos jsonb default '{}'::jsonb, p_almacen text default null)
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
  if p_tipo not in ('restaurante', 'almacen', 'supervisor') then raise exception 'Tipo de usuario no válido'; end if;
  if p_tipo = 'restaurante' and coalesce(array_length(p_restaurantes, 1), 0) <> 1 then raise exception 'Elige el restaurante'; end if;
  if p_tipo = 'almacen' and trim(coalesce(p_almacen, '')) = '' then raise exception 'Elige o escribe el almacén'; end if;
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
  perform admin_guardar_accesos(uid, p_tipo, p_restaurantes, p_permisos, p_almacen);
  perform registrar_admin('crear', trim(p_usuario), accesos_resumen(uid));
  return uid;
end $$;

drop function if exists public.admin_editar_usuario(text, text, uuid[], jsonb);
create or replace function public.admin_editar_usuario(p_usuario text, p_tipo text, p_restaurantes uuid[] default '{}',
                                                       p_permisos jsonb default '{}'::jsonb, p_almacen text default null)
returns void
language plpgsql security definer set search_path = public, auth as $$
declare uid uuid; antes jsonb;
begin
  if not es_superadmin() then raise exception 'Solo para el maestro'; end if;
  select id into uid from auth.users where lower(email) = email_de_usuario(p_usuario);
  if uid is null then raise exception 'No existe el usuario %', p_usuario; end if;
  if exists (select 1 from superadmins where user_id = uid) then raise exception 'El maestro ya tiene acceso a todo'; end if;
  antes := accesos_resumen(uid);
  perform admin_guardar_accesos(uid, p_tipo, p_restaurantes, p_permisos, p_almacen);
  perform registrar_admin('editar', p_usuario, jsonb_build_object('antes', antes, 'despues', accesos_resumen(uid)));
end $$;

drop function if exists public.admin_usuarios();
create or replace function public.admin_usuarios()
returns table (usuario text, email text, tipo text, restaurantes text[], restaurante_ids uuid[], permisos jsonb,
               creado timestamptz, ultimo_acceso timestamptz, bloqueado boolean, almacen text)
language plpgsql security definer set search_path = public, auth stable as $$
begin
  if not es_superadmin() then raise exception 'Solo para el maestro'; end if;
  return query
  select coalesce(u.raw_user_meta_data->>'usuario', u.email::text),
         u.email::text,
         tipo_de(u.id),
         coalesce(array(select r.nombre from restaurantes r
                         where r.id in (select a.restaurante_id from accesos a where a.user_id = u.id)
                            or r.owner_id = u.id
                         order by 1), '{}'),
         coalesce(array(select a.restaurante_id from accesos a where a.user_id = u.id), '{}'),
         coalesce((select a.permisos from accesos a where a.user_id = u.id and a.tipo = 'restaurante' limit 1),
                  case when exists (select 1 from restaurantes r where r.owner_id = u.id)
                       then '{"pedidos":true,"albaranes":true,"catalogo":true,"personalizar":true}'::jsonb
                       else '{}'::jsonb end),
         u.created_at, u.last_sign_in_at,
         coalesce(u.banned_until > now(), false),
         (select al.nombre from almacen_usuarios m join almacenes al on al.id = m.almacen_id where m.user_id = u.id)
    from auth.users u
   order by 3, 1;
end $$;

create or replace function public.admin_almacenes()
returns table (id uuid, nombre text, usuarios text[], restaurantes text[])
language plpgsql security definer set search_path = public, auth stable as $$
begin
  if not es_superadmin() then raise exception 'Solo para el maestro'; end if;
  return query
  select a.id, a.nombre,
         coalesce(array(select coalesce(u.raw_user_meta_data->>'usuario', u.email::text)
                          from almacen_usuarios m join auth.users u on u.id = m.user_id where m.almacen_id = a.id order by 1), '{}'),
         coalesce(array(select r.nombre from enlaces e join restaurantes r on r.id = e.restaurante_id
                         where e.almacen_id = a.id and e.estado = 'aceptado' order by 1), '{}')
    from almacenes a order by a.nombre;
end $$;

-- Rol de la cuenta para la app: ahora con su tipo, su almacén y las solicitudes por responder
create or replace function public.mi_rol()
returns json
language sql security definer set search_path = public stable as $$
  select json_build_object(
    'superadmin', es_superadmin(),
    'tipo', tipo_de(auth.uid()),
    'almacen', (select json_build_object('id', a.id, 'nombre', a.nombre)
                  from almacen_usuarios m join almacenes a on a.id = m.almacen_id where m.user_id = auth.uid()),
    'accesos', coalesce((select json_agg(json_build_object('restaurante_id', a.restaurante_id, 'tipo', a.tipo, 'permisos', a.permisos))
                           from accesos a where a.user_id = auth.uid()), '[]'::json),
    'maestro_de', '[]'::json,
    'enlaces_pendientes', (select count(*) from enlaces e where e.estado = 'pendiente' and permiso(e.restaurante_id, 'personalizar')),
    'propio', (select json_build_object('id', id, 'activo', activo) from restaurantes where owner_id = auth.uid()));
$$;

-- ---------- 5. Funciones de enlace -----------------------------------
-- Ver el código del restaurante (maestro, supervisor o quien tenga «personalizar»)
create or replace function public.enlace_codigo(p_restaurante uuid)
returns text language plpgsql security definer set search_path = public as $$
declare c text;
begin
  if not permiso(p_restaurante, 'personalizar') then raise exception 'Sin permiso para ver el código'; end if;
  insert into restaurante_privado (restaurante_id) values (p_restaurante) on conflict do nothing;
  select codigo_enlace into c from restaurante_privado where restaurante_id = p_restaurante;
  if c is null then
    update restaurante_privado set codigo_enlace = gen_codigo_enlace() where restaurante_id = p_restaurante returning codigo_enlace into c;
  end if;
  return c;
end $$;

-- Generar uno nuevo: el anterior deja de valer (los enlaces ya aceptados siguen)
create or replace function public.enlace_regenerar(p_restaurante uuid)
returns text language plpgsql security definer set search_path = public as $$
declare c text;
begin
  if not permiso(p_restaurante, 'personalizar') then raise exception 'Sin permiso para cambiar el código'; end if;
  insert into restaurante_privado (restaurante_id) values (p_restaurante) on conflict do nothing;
  update restaurante_privado set codigo_enlace = gen_codigo_enlace() where restaurante_id = p_restaurante returning codigo_enlace into c;
  return c;
end $$;

-- El almacén o el supervisor escribe el código → queda pendiente hasta que el restaurante acepte
create or replace function public.enlace_solicitar(p_codigo text)
returns json language plpgsql security definer set search_path = public as $$
declare
  t   text := tipo_de(auth.uid());
  aid uuid;
  rid uuid;
  rnom text;
  quien text;
  e   enlaces;
  dest uuid[];
  cod text := upper(regexp_replace(coalesce(p_codigo, ''), '[^A-Za-z0-9]', '', 'g'));
begin
  if auth.uid() is null then raise exception 'Necesitas iniciar sesión'; end if;
  if t not in ('almacen', 'supervisor') then raise exception 'Solo los almacenes y los supervisores enlazan restaurantes'; end if;
  if (select count(*) from enlace_intentos where user_id = auth.uid() and not ok and at > now() - interval '1 hour') >= 10 then
    raise exception 'Demasiados códigos incorrectos. Espera una hora y vuelve a probar';
  end if;
  if length(cod) = 8 then cod := substr(cod, 1, 4) || '-' || substr(cod, 5, 4); end if;
  select p.restaurante_id, r.nombre into rid, rnom
    from restaurante_privado p join restaurantes r on r.id = p.restaurante_id
   where p.codigo_enlace = cod and r.activo;
  insert into enlace_intentos (user_id, ok) values (auth.uid(), rid is not null);
  -- Sin «raise»: así el intento fallido queda guardado y cuenta para el límite
  if rid is null then return json_build_object('error', 'Ese código no corresponde a ningún restaurante'); end if;

  if t = 'almacen' then
    select m.almacen_id, a.nombre into aid, quien from almacen_usuarios m join almacenes a on a.id = m.almacen_id where m.user_id = auth.uid();
    if aid is null then raise exception 'Tu usuario no pertenece a ningún almacén'; end if;
    select * into e from enlaces where restaurante_id = rid and almacen_id = aid and estado in ('pendiente', 'aceptado');
  else
    quien := nombre_usuario();
    select * into e from enlaces where restaurante_id = rid and user_id = auth.uid() and estado in ('pendiente', 'aceptado');
  end if;
  if e.id is not null then
    return json_build_object('id', e.id, 'restaurante', rnom, 'estado', e.estado, 'repetido', true);
  end if;

  insert into enlaces (restaurante_id, tipo, almacen_id, user_id, solicitado_por)
  values (rid, t, aid, case when t = 'supervisor' then auth.uid() end, nombre_usuario())
  returning * into e;

  -- Aviso a quien puede aceptarlo en ese restaurante
  select array_agg(distinct a.user_id) into dest from accesos a
   where a.restaurante_id = rid and (a.tipo = 'supervisor' or (a.tipo = 'restaurante' and coalesce((a.permisos->>'personalizar')::boolean, false)));
  dest := coalesce(dest, '{}') || coalesce((select array_agg(user_id) from superadmins), '{}');
  perform avisar_push(dest, 'Solicitud de enlace · ' || rnom,
    quien || case when t = 'almacen' then ' (almacén)' else ' (supervisor)' end || ' quiere enlazarse con ' || rnom || '. Acéptalo o recházalo desde el menú de cuenta.',
    'enlace-' || rid);
  return json_build_object('id', e.id, 'restaurante', rnom, 'estado', e.estado, 'repetido', false);
end $$;

-- El restaurante acepta o rechaza
create or replace function public.enlace_responder(p_id uuid, p_aceptar boolean)
returns void language plpgsql security definer set search_path = public as $$
declare e enlaces;
begin
  select * into e from enlaces where id = p_id for update;
  if e.id is null or not permiso(e.restaurante_id, 'personalizar') then raise exception 'Sin permiso para responder esta solicitud'; end if;
  if e.estado <> 'pendiente' then raise exception 'Esta solicitud ya está respondida'; end if;
  update enlaces set estado = case when p_aceptar then 'aceptado' else 'rechazado' end,
                     resuelto_por = nombre_usuario(), resuelto_at = now()
   where id = p_id returning * into e;
  perform recalcular_enlace(e);
end $$;

-- Quitar un enlace: desde el restaurante o desde el propio almacén/supervisor
create or replace function public.enlace_quitar(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare e enlaces;
begin
  select * into e from enlaces where id = p_id for update;
  if e.id is null then raise exception 'No existe el enlace'; end if;
  if not (permiso(e.restaurante_id, 'personalizar')
          or e.user_id = auth.uid()
          or exists (select 1 from almacen_usuarios m where m.user_id = auth.uid() and m.almacen_id = e.almacen_id)) then
    raise exception 'Sin permiso para quitar este enlace';
  end if;
  if e.estado not in ('pendiente', 'aceptado') then return; end if;
  update enlaces set estado = 'quitado', resuelto_por = nombre_usuario(), resuelto_at = now() where id = p_id returning * into e;
  perform recalcular_enlace(e);
end $$;

-- Lista para la app: «entrantes» (restaurantes que gestiono) y «mios» (mi almacén o yo como supervisor)
create or replace function public.enlaces_ver()
returns json language sql stable security definer set search_path = public, auth as $$
  select json_build_object(
    'entrantes', coalesce((
      select json_agg(json_build_object(
               'id', e.id, 'restaurante_id', e.restaurante_id, 'restaurante', r.nombre, 'tipo', e.tipo, 'estado', e.estado,
               'quien', coalesce(a.nombre, coalesce(u.raw_user_meta_data->>'usuario', u.email::text)),
               'solicitado_por', e.solicitado_por, 'solicitado_at', e.solicitado_at,
               'resuelto_por', e.resuelto_por, 'resuelto_at', e.resuelto_at)
             order by (e.estado = 'pendiente') desc, e.solicitado_at desc)
        from enlaces e join restaurantes r on r.id = e.restaurante_id
        left join almacenes a on a.id = e.almacen_id
        left join auth.users u on u.id = e.user_id
       where e.estado in ('pendiente', 'aceptado') and permiso(e.restaurante_id, 'personalizar')), '[]'::json),
    'mios', coalesce((
      select json_agg(json_build_object(
               'id', e.id, 'restaurante_id', e.restaurante_id, 'restaurante', r.nombre, 'color', r.color, 'logo_url', r.logo_url,
               'tipo', e.tipo, 'estado', e.estado, 'solicitado_at', e.solicitado_at, 'resuelto_at', e.resuelto_at)
             order by r.nombre)
        from enlaces e join restaurantes r on r.id = e.restaurante_id
       where e.estado in ('pendiente', 'aceptado')
         and (e.user_id = auth.uid()
              or e.almacen_id = (select almacen_id from almacen_usuarios where user_id = auth.uid()))), '[]'::json));
$$;

-- ---------- 6. Paso de lo que ya existe ------------------------------
-- Cada usuario de almacén actual pasa a su propio almacén (con su nombre) y sus restaurantes quedan enlazados y aceptados
do $$
declare u record; aid uuid; nom text;
begin
  for u in select distinct a.user_id from accesos a
            where a.tipo = 'almacen' and not exists (select 1 from almacen_usuarios m where m.user_id = a.user_id) loop
    select coalesce(raw_user_meta_data->>'usuario', split_part(email, '@', 1)) into nom from auth.users where id = u.user_id;
    select id into aid from almacenes where lower(nombre) = lower(nom);
    if aid is null then insert into almacenes (nombre) values (nom) returning id into aid; end if;
    insert into almacen_usuarios (user_id, almacen_id) values (u.user_id, aid) on conflict do nothing;
    insert into enlaces (restaurante_id, tipo, almacen_id, estado, solicitado_por, resuelto_por, resuelto_at)
    select a.restaurante_id, 'almacen', aid, 'aceptado', 'migración v9', 'migración v9', now()
      from accesos a where a.user_id = u.user_id and a.tipo = 'almacen'
       and not exists (select 1 from enlaces e where e.restaurante_id = a.restaurante_id and e.almacen_id = aid and e.estado in ('pendiente', 'aceptado'));
    perform recalcular_accesos(u.user_id);
  end loop;
end $$;

-- ---------- 7. Permisos de ejecución ---------------------------------
do $$
declare f text;
begin
  foreach f in array array[
    'public.permiso(uuid, text)', 'public.es_maestro_de(uuid)', 'public.mi_rol()',
    'public.admin_crear_usuario(text, text, text, uuid[], jsonb, text)',
    'public.admin_editar_usuario(text, text, uuid[], jsonb, text)',
    'public.admin_usuarios()', 'public.admin_almacenes()',
    'public.enlace_codigo(uuid)', 'public.enlace_regenerar(uuid)', 'public.enlace_solicitar(text)',
    'public.enlace_responder(uuid, boolean)', 'public.enlace_quitar(uuid)', 'public.enlaces_ver()',
    'public.crear_mi_restaurante(text)'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
