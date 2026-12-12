-- =====================================================================
--  v7 · Importación segura del catálogo maestro y gestión de usuarios
--  · articulos_historial: quién cambió qué en el catálogo (antes → después)
--  · articulos_importar_v2: vista previa antes de aplicar, columna Baja,
--    «solo rellenar vacíos» salvo que se pida sobrescribir, aviso de
--    Excel antiguo (artículos cambiados después de descargarlo)
--  · admin_registro: historial de la administración de usuarios
--  · admin_bloquear_usuario: quitar el acceso sin borrar (reversible)
--  Se puede ejecutar varias veces. Va después de 01, v5 y v6.
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Historial del catálogo maestro
-- ---------------------------------------------------------------------
create table if not exists public.articulos_historial (
  id          bigint generated always as identity primary key,
  articulo_id uuid not null references public.articulos(id) on delete cascade,
  accion      text not null,                         -- alta, cambio, baja, reactivado
  cambios     jsonb not null default '{}'::jsonb,    -- {"campo": {"antes": …, "despues": …}}
  origen      text not null default 'manual',        -- manual, excel
  por         text,
  at          timestamptz not null default now()
);
create index if not exists articulos_historial_art_idx on public.articulos_historial (articulo_id, at desc);
create index if not exists articulos_historial_at_idx  on public.articulos_historial (at desc);
alter table public.articulos_historial enable row level security;
drop policy if exists "historial catalogo: maestro" on public.articulos_historial;
create policy "historial catalogo: maestro" on public.articulos_historial for select to authenticated using (es_superadmin());
grant select on public.articulos_historial to authenticated;

create or replace function public.articulos_historial_trg()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  c   jsonb := '{}'::jsonb;
  k   text;
  o   jsonb;
  n   jsonb;
  acc text;
  ori text := coalesce(nullif(current_setting('app.origen', true), ''), 'manual');
  por text := coalesce(nombre_usuario(), new.actualizado_por);
begin
  if tg_op = 'INSERT' then
    insert into articulos_historial (articulo_id, accion, cambios, origen, por)
    values (new.id, 'alta', jsonb_strip_nulls(jsonb_build_object(
              'nombre', jsonb_build_object('despues', new.nombre),
              'id_sap', case when new.id_sap is not null then jsonb_build_object('despues', new.id_sap) end)), ori, por);
    return new;
  end if;
  o := to_jsonb(old); n := to_jsonb(new);
  foreach k in array array['nombre', 'id_sap', 'codigo', 'codigo_barras', 'unidad', 'formatos', 'categoria'] loop
    if (o->k) is distinct from (n->k) then
      c := c || jsonb_build_object(k, jsonb_build_object('antes', o->k, 'despues', n->k));
    end if;
  end loop;
  acc := case when old.activo and not new.activo then 'baja'
              when not old.activo and new.activo then 'reactivado'
              else 'cambio' end;
  if c = '{}'::jsonb and acc = 'cambio' then return new; end if;
  insert into articulos_historial (articulo_id, accion, cambios, origen, por) values (new.id, acc, c, ori, por);
  return new;
end $$;
drop trigger if exists articulos_historial on public.articulos;
create trigger articulos_historial after insert or update on public.articulos
  for each row execute function public.articulos_historial_trg();

-- ---------------------------------------------------------------------
-- 2. Importación con vista previa
--    p_filas: [{fila, nombre, id_sap, codigo, codigo_barras, unidad, formatos:[{nombre,factor}], categoria, baja}]
--    p_aplicar = false → solo calcula qué pasaría; true → lo aplica.
--    p_sobrescribir = false → solo rellena campos vacíos; true → también cambia los que ya tienen valor.
--    p_descargado: cuándo se descargó el Excel; avisa de artículos cambiados después.
-- ---------------------------------------------------------------------
create or replace function public.articulo_campo_vacio(p_campo text, p_valor jsonb)
returns boolean language sql immutable set search_path = public as $$
  select case
    when p_valor is null or p_valor = 'null'::jsonb then true
    when p_campo = 'formatos' then not exists (select 1 from jsonb_array_elements(p_valor) e
                                               where jsonb_typeof(e) = 'object' and nullif(e->>'factor', '') is not null)
    when p_campo = 'unidad' then lower(trim(p_valor #>> '{}')) in ('', 'ud')
    else trim(p_valor #>> '{}') = ''
  end
$$;

create or replace function public.articulos_importar_v2(p_filas jsonb, p_aplicar boolean default false,
                                                        p_sobrescribir boolean default false, p_descargado timestamptz default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  f jsonb; i int := 0; fila int; aid uuid; a articulos%rowtype;
  nom text; sap text; baja boolean; nuevo jsonb; actual jsonb; cam jsonb; k text;
  crear jsonb := '[]'; cambiar jsonb := '[]'; bajas jsonb := '[]'; rech jsonb := '[]'; recientes jsonb := '[]';
  iguales int := 0; omitidos int := 0;
  vistos_sap text[] := '{}'; vistos_nom text[] := '{}';
begin
  if not es_superadmin() then raise exception 'Solo el maestro importa el catálogo maestro'; end if;
  if p_aplicar then perform set_config('app.origen', 'excel', true); end if;
  for f in select * from jsonb_array_elements(coalesce(p_filas, '[]'::jsonb)) loop
    i := i + 1;
    fila := coalesce(nullif(f->>'fila', '')::int, i);
    nom := nullif(trim(f->>'nombre'), '');
    sap := nullif(trim(f->>'id_sap'), '');
    baja := lower(coalesce(trim(f->>'baja'), '')) in ('si', 'sí', 'x', '1', 'true', 'baja', 'yes');
    continue when nom is null and sap is null;

    -- Repetidos dentro del propio Excel
    if sap is not null and sap = any(vistos_sap) then
      rech := rech || jsonb_build_object('fila', fila, 'nombre', coalesce(nom, sap), 'motivo', 'ID SAP repetido en el Excel'); continue;
    end if;
    if nom is not null and lower(nom) = any(vistos_nom) then
      rech := rech || jsonb_build_object('fila', fila, 'nombre', nom, 'motivo', 'Nombre repetido en el Excel'); continue;
    end if;
    if sap is not null then vistos_sap := vistos_sap || sap; end if;
    if nom is not null then vistos_nom := vistos_nom || lower(nom); end if;

    -- Buscar: primero por ID SAP (así se puede renombrar), luego por nombre
    aid := null;
    if sap is not null then select id into aid from articulos where activo and id_sap = sap; end if;
    if aid is null and nom is not null then select id into aid from articulos where activo and lower(trim(nombre)) = lower(nom); end if;
    if aid is not null then select * into a from articulos where id = aid; end if;

    if baja then
      if aid is null then
        rech := rech || jsonb_build_object('fila', fila, 'nombre', coalesce(nom, sap), 'motivo', 'Marcado de baja pero no está en el catálogo'); continue;
      end if;
      bajas := bajas || jsonb_build_object('fila', fila, 'id', aid, 'nombre', a.nombre, 'id_sap', a.id_sap);
      if p_aplicar then update articulos set activo = false, actualizado = now(), actualizado_por = nombre_usuario() where id = aid; end if;
      continue;
    end if;

    if aid is null then
      if nom is null then
        rech := rech || jsonb_build_object('fila', fila, 'nombre', sap, 'motivo', 'Falta el nombre y ese ID SAP no está en el catálogo'); continue;
      end if;
      crear := crear || jsonb_build_object('fila', fila, 'nombre', nom, 'id_sap', sap);
      if p_aplicar then
        insert into articulos (nombre, id_sap, codigo, codigo_barras, unidad, formatos, categoria, actualizado, actualizado_por)
        values (nom, sap, nullif(trim(f->>'codigo'), ''), nullif(trim(f->>'codigo_barras'), ''),
                coalesce(nullif(trim(f->>'unidad'), ''), 'ud'), coalesce(f->'formatos', '[]'::jsonb),
                nullif(trim(f->>'categoria'), ''), now(), nombre_usuario());
      end if;
      continue;
    end if;

    -- Encontrado por nombre pero con otro ID SAP: no se pisa
    if sap is not null and a.id_sap is not null and a.id_sap <> sap then
      rech := rech || jsonb_build_object('fila', fila, 'nombre', a.nombre,
                'motivo', format('Ya tiene el ID SAP %s y en el Excel viene %s', a.id_sap, sap)); continue;
    end if;

    nuevo := jsonb_build_object(
      'nombre', nom, 'id_sap', sap,
      'codigo', nullif(trim(f->>'codigo'), ''), 'codigo_barras', nullif(trim(f->>'codigo_barras'), ''),
      'unidad', nullif(trim(f->>'unidad'), ''), 'categoria', nullif(trim(f->>'categoria'), ''),
      'formatos', case when jsonb_array_length(coalesce(f->'formatos', '[]'::jsonb)) > 0 then f->'formatos' end);
    actual := to_jsonb(a);
    cam := '{}'::jsonb;
    for k in select jsonb_object_keys(nuevo) loop
      continue when nuevo->k is null or nuevo->k = 'null'::jsonb;
      continue when (actual->k) = (nuevo->k);
      continue when k = 'nombre' and lower(trim(actual->>'nombre')) = lower(nom) and not p_sobrescribir;
      if not p_sobrescribir and not articulo_campo_vacio(k, actual->k) then omitidos := omitidos + 1; continue; end if;
      cam := cam || jsonb_build_object(k, jsonb_build_object('antes', actual->k, 'despues', nuevo->k));
    end loop;

    if cam ? 'nombre' and exists (select 1 from articulos where activo and id <> aid and lower(trim(nombre)) = lower(nom)) then
      rech := rech || jsonb_build_object('fila', fila, 'nombre', a.nombre, 'motivo', format('Ya hay otro artículo llamado «%s»', nom)); continue;
    end if;
    if cam ? 'id_sap' and exists (select 1 from articulos where activo and id <> aid and id_sap = sap) then
      rech := rech || jsonb_build_object('fila', fila, 'nombre', a.nombre, 'motivo', format('El ID SAP %s ya es de otro artículo', sap)); continue;
    end if;
    if cam = '{}'::jsonb then iguales := iguales + 1; continue; end if;

    if p_descargado is not null and a.actualizado is not null and a.actualizado > p_descargado then
      recientes := recientes || jsonb_build_object('fila', fila, 'nombre', a.nombre, 'actualizado', a.actualizado, 'por', a.actualizado_por);
    end if;
    cambiar := cambiar || jsonb_build_object('fila', fila, 'id', aid, 'nombre', a.nombre, 'cambios', cam);
    if p_aplicar then
      update articulos set
        nombre        = coalesce(cam->'nombre'->>'despues', nombre),
        id_sap        = coalesce(cam->'id_sap'->>'despues', id_sap),
        codigo        = coalesce(cam->'codigo'->>'despues', codigo),
        codigo_barras = coalesce(cam->'codigo_barras'->>'despues', codigo_barras),
        unidad        = coalesce(cam->'unidad'->>'despues', unidad),
        categoria     = coalesce(cam->'categoria'->>'despues', categoria),
        formatos      = coalesce(cam->'formatos'->'despues', formatos),
        actualizado = now(), actualizado_por = nombre_usuario()
       where id = aid;
    end if;
  end loop;
  return jsonb_build_object('crear', crear, 'cambiar', cambiar, 'bajas', bajas, 'rechazos', rech, 'recientes', recientes,
                            'iguales', iguales, 'omitidos', omitidos, 'aplicado', p_aplicar);
exception when unique_violation then
  raise exception 'Hay nombres o ID SAP que chocan con otro artículo. No se ha cambiado nada.';
end $$;

create or replace function public.articulos_historial_ver(p_articulo uuid default null, p_limite int default 200)
returns table (at timestamptz, articulo text, accion text, cambios jsonb, origen text, por text)
language sql stable security definer set search_path = public as $$
  select h.at, a.nombre, h.accion, h.cambios, h.origen, h.por
    from articulos_historial h join articulos a on a.id = h.articulo_id
   where es_superadmin() and (p_articulo is null or h.articulo_id = p_articulo)
   order by h.at desc, h.id desc
   limit least(coalesce(p_limite, 200), 1000)
$$;

-- ---------------------------------------------------------------------
-- 3. Usuarios: historial de administración y bloqueo reversible
-- ---------------------------------------------------------------------
create table if not exists public.admin_registro (
  id      bigint generated always as identity primary key,
  at      timestamptz not null default now(),
  por     text,
  accion  text not null,      -- crear, editar, contraseña, bloquear, desbloquear, borrar
  usuario text,
  detalle jsonb not null default '{}'::jsonb
);
create index if not exists admin_registro_at_idx on public.admin_registro (at desc);
alter table public.admin_registro enable row level security;
drop policy if exists "registro admin: maestro" on public.admin_registro;
create policy "registro admin: maestro" on public.admin_registro for select to authenticated using (es_superadmin());
grant select on public.admin_registro to authenticated;

create or replace function public.registrar_admin(p_accion text, p_usuario text, p_detalle jsonb default '{}'::jsonb)
returns void language sql security definer set search_path = public as $$
  insert into admin_registro (por, accion, usuario, detalle) values (nombre_usuario(), p_accion, p_usuario, coalesce(p_detalle, '{}'::jsonb))
$$;
revoke execute on function public.registrar_admin(text, text, jsonb) from public, anon, authenticated;

-- Accesos de un usuario en texto legible (para el historial)
create or replace function public.accesos_resumen(uid uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_build_object(
           'tipo', max(a.tipo),
           'restaurantes', jsonb_agg(r.nombre order by r.nombre),
           'permisos', (select a2.permisos from accesos a2 where a2.user_id = uid and a2.tipo = 'restaurante' limit 1)),
         '{}'::jsonb)
    from accesos a join restaurantes r on r.id = a.restaurante_id
   where a.user_id = uid
$$;
revoke execute on function public.accesos_resumen(uuid) from public, anon, authenticated;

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
  perform registrar_admin('crear', trim(p_usuario), accesos_resumen(uid));
  return uid;
end $$;

create or replace function public.admin_editar_usuario(p_usuario text, p_tipo text, p_restaurantes uuid[], p_permisos jsonb)
returns void
language plpgsql security definer set search_path = public, auth as $$
declare uid uuid; antes jsonb;
begin
  if not es_superadmin() then raise exception 'Solo para el maestro'; end if;
  select id into uid from auth.users where lower(email) = email_de_usuario(p_usuario);
  if uid is null then raise exception 'No existe el usuario %', p_usuario; end if;
  if exists (select 1 from superadmins where user_id = uid) then raise exception 'El maestro ya tiene acceso a todo'; end if;
  antes := accesos_resumen(uid);
  perform admin_guardar_accesos(uid, p_tipo, p_restaurantes, p_permisos);
  perform registrar_admin('editar', p_usuario, jsonb_build_object('antes', antes, 'despues', accesos_resumen(uid)));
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
  perform registrar_admin('contraseña', p_usuario);   -- nunca se guarda la contraseña
end $$;

create or replace function public.admin_borrar_usuario(p_usuario text)
returns void
language plpgsql security definer set search_path = public, auth as $$
declare uid uuid; antes jsonb;
begin
  if not es_superadmin() then raise exception 'Solo para el administrador'; end if;
  select id into uid from auth.users where lower(email) = email_de_usuario(p_usuario);
  if uid is null then raise exception 'No existe el usuario %', p_usuario; end if;
  if uid = auth.uid() then raise exception 'No puedes borrar tu propia cuenta'; end if;
  if exists (select 1 from superadmins where user_id = uid) then raise exception 'No se puede borrar a un administrador'; end if;
  antes := accesos_resumen(uid);
  delete from auth.users where id = uid;
  perform registrar_admin('borrar', p_usuario, antes);
end $$;

-- Quitar o devolver el acceso sin borrar la cuenta (Supabase Auth no deja entrar a un usuario con banned_until en el futuro)
create or replace function public.admin_bloquear_usuario(p_usuario text, p_bloquear boolean)
returns void
language plpgsql security definer set search_path = public, auth as $$
declare uid uuid;
begin
  if not es_superadmin() then raise exception 'Solo para el maestro'; end if;
  select id into uid from auth.users where lower(email) = email_de_usuario(p_usuario);
  if uid is null then raise exception 'No existe el usuario %', p_usuario; end if;
  if uid = auth.uid() then raise exception 'No puedes bloquear tu propia cuenta'; end if;
  if exists (select 1 from superadmins where user_id = uid) then raise exception 'No se puede bloquear al maestro'; end if;
  update auth.users set banned_until = case when p_bloquear then 'infinity'::timestamptz end, updated_at = now() where id = uid;
  perform registrar_admin(case when p_bloquear then 'bloquear' else 'desbloquear' end, p_usuario);
end $$;

drop function if exists public.admin_usuarios();
create or replace function public.admin_usuarios()
returns table (usuario text, email text, tipo text, restaurantes text[], restaurante_ids uuid[], permisos jsonb,
               creado timestamptz, ultimo_acceso timestamptz, bloqueado boolean)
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
         u.created_at, u.last_sign_in_at,
         coalesce(u.banned_until > now(), false)
    from auth.users u
   order by 3, 1;
end $$;

create or replace function public.admin_registro_ver(p_limite int default 200)
returns setof public.admin_registro
language sql stable security definer set search_path = public as $$
  select * from admin_registro where es_superadmin() order by at desc, id desc limit least(coalesce(p_limite, 200), 1000)
$$;

-- Permisos de ejecución: solo usuarios con sesión (cada función comprueba que sea el maestro)
do $$
declare f text;
begin
  foreach f in array array[
    'public.articulos_importar_v2(jsonb, boolean, boolean, timestamptz)',
    'public.articulos_historial_ver(uuid, integer)',
    'public.admin_bloquear_usuario(text, boolean)',
    'public.admin_usuarios()',
    'public.admin_registro_ver(integer)',
    'public.admin_crear_usuario(text, text, text, uuid[], jsonb)',
    'public.admin_editar_usuario(text, text, uuid[], jsonb)',
    'public.admin_cambiar_clave(text, text)',
    'public.admin_borrar_usuario(text)'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
revoke execute on function public.articulos_historial_trg() from public, anon, authenticated;
