-- =====================================================================
--  v29 · Seguridad (fase 2): cuentas, avisos y copias
--  Idempotente: se puede ejecutar varias veces.
--
--  1. Verificación en dos pasos: quien la activa necesita el código para ver o tocar cualquier dato.
--  2. Contraseñas: 10 caracteres o más y nada obvio, en todas las altas y cambios desde la app.
--  3. Avisos: un dispositivo que cambia de cuenta pasa a la cuenta nueva (antes se rechazaba).
--  4. Rol «copias»: solo lectura, para la copia diaria. Nace sin contraseña, así que nadie entra con él
--     hasta que Brandon se la ponga.
-- =====================================================================

-- ---------- 1. Verificación en dos pasos -----------------------------
-- La cuenta que llama, solo si su sesión sigue abierta (v28) y ha puesto el código si lo tiene activado
create or replace function public.yo()
returns uuid language plpgsql stable security definer set search_path = public, auth as $$
declare u uuid := auth.uid(); j jsonb; s text;
begin
  if u is null then return null; end if;
  j := auth.jwt(); s := j->>'session_id';
  if s is not null and s <> '' and not exists (select 1 from auth.sessions x where x.id = s::uuid and x.user_id = u) then return null; end if;
  if coalesce(j->>'aal', 'aal1') <> 'aal2'
     and exists (select 1 from auth.mfa_factors f where f.user_id = u and f.status::text = 'verified') then return null; end if;
  return u;
end $$;

-- Para Administración: qué cuentas la tienen activada
create or replace function public.admin_dos_pasos()
returns table (usuario text) language plpgsql stable security definer set search_path = public, auth as $$
begin
  if not es_superadmin() then raise exception 'Solo para el maestro'; end if;
  return query select coalesce(u.raw_app_meta_data->>'usuario', u.email::text) from auth.users u
    where exists (select 1 from auth.mfa_factors f where f.user_id = u.id and f.status::text = 'verified') order by 1;
end $$;

-- Móvil perdido: otro maestro la quita. La propia se quita desde «Mi cuenta», con el código.
create or replace function public.admin_quitar_dos_pasos(p_usuario text)
returns void language plpgsql security definer set search_path = public, auth as $$
declare uid uuid;
begin
  if not es_superadmin() then raise exception 'Solo para el maestro'; end if;
  select id into uid from auth.users where lower(email) = email_de_usuario(p_usuario);
  if uid is null then raise exception 'No existe el usuario %', p_usuario; end if;
  if uid = auth.uid() then raise exception 'La tuya se quita desde Mi cuenta'; end if;
  delete from auth.mfa_factors f where f.user_id = uid;
  perform cerrar_sesiones(uid);
  perform registrar_admin('quitar dos pasos', p_usuario);
end $$;

-- ---------- 2. Contraseñas -------------------------------------------
create or replace function public.clave_segura(p_clave text, p_usuario text default null)
returns void language plpgsql immutable set search_path = public as $$
declare c text := lower(coalesce(p_clave, '')); u text := lower(split_part(trim(coalesce(p_usuario, '')), '@', 1)); base text;
begin
  if length(c) < 10 then raise exception 'La contraseña debe tener al menos 10 caracteres'; end if;
  if length(c) > 72 then raise exception 'La contraseña es demasiado larga (máximo 72)'; end if;
  if length(u) >= 4 and position(u in c) > 0 then raise exception 'La contraseña no puede llevar el nombre de usuario'; end if;
  base := regexp_replace(c, '[^a-zñáéíóú]', '', 'g');
  if (select count(distinct x) from regexp_split_to_table(c, '') x) < 5
     or position(regexp_replace(c, '\D', '', 'g') in '01234567890123456789') > 0 and base = ''
     or position(regexp_replace(c, '\D', '', 'g') in '98765432109876543210') > 0 and base = ''
     or base in ('contraseña', 'contrasena', 'password', 'qwerty', 'qwertyuiop', 'clave', 'usuario', 'admin', 'maestro', 'supervisor',
                 'restaurante', 'almacen', 'almacenaero', 'aeropuerto', 'palma', 'mallorca', 'lagardere', 'lagardère', 'wareorders', 'pedidos',
                 'beercode', 'natoo', 'reservaiberica', 'reserva', 'bienvenido', 'hola') then
    raise exception 'Esa contraseña es muy fácil de adivinar: usa la sugerida o varias palabras seguidas';
  end if;
end $$;
revoke execute on function public.clave_segura(text, text) from public, anon, authenticated;

do $mig$
declare x record; d text; n int;
begin
  for x in select * from (values
    ('admin_crear_usuario', 6, 'p_usuario'), ('sup_crear_usuario', 6, 'p_usuario'), ('admin_cambiar_clave', 6, 'p_usuario'),
    ('sup_cambiar_clave', 6, 'p_usuario'), ('alta_solicitar', 8, 'cor')) v(f, m, u) loop
    select pg_get_functiondef(p.oid) into strict d from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname = x.f;
    if position('clave_segura(' in d) > 0 then continue; end if;
    n := (length(d) - length(regexp_replace(d, '  if length\(coalesce\(p_clave, ''''\)\) < ' || x.m || ' then raise exception ''[^'']*''; end if;', '', 'g')));
    if n = 0 then raise exception 'v29: no encuentro el mínimo de contraseña en %', x.f; end if;
    execute regexp_replace(d, '  if length\(coalesce\(p_clave, ''''\)\) < ' || x.m || ' then raise exception ''[^'']*''; end if;', '  perform clave_segura(p_clave, ' || x.u || ');');
  end loop;
end $mig$;

-- ---------- 3. Avisos en los dispositivos ----------------------------
-- El dispositivo queda a nombre de quien ha entrado. Para pasarlo de una cuenta a otra hay que tener sus claves,
-- que solo conoce ese dispositivo. Solo se admiten los servicios de avisos de los navegadores.
create or replace function public.push_guardar(p_endpoint text, p_p256dh text, p_auth text)
returns void language plpgsql security definer set search_path = public as $$
declare u uuid := yo();
begin
  if u is null then raise exception 'Necesitas iniciar sesión'; end if;
  if coalesce(p_endpoint, '') !~ '^https://([a-z0-9-]+\.)*(push\.apple\.com|googleapis\.com|push\.services\.mozilla\.com|notify\.windows\.com)/'
     or length(p_endpoint) > 1000 or coalesce(p_p256dh, '') = '' or length(p_p256dh) > 200 or coalesce(p_auth, '') = '' or length(p_auth) > 100 then
    raise exception 'Este navegador no admite avisos';
  end if;
  insert into push_suscripciones as s (endpoint, user_id, p256dh, auth) values (p_endpoint, u, p_p256dh, p_auth)
  on conflict (endpoint) do update set user_id = excluded.user_id where s.p256dh = excluded.p256dh and s.auth = excluded.auth;
  if not found then raise exception 'No se han podido activar los avisos: desactívalos y vuelve a activarlos'; end if;
end $$;
alter table public.push_suscripciones drop constraint if exists push_servicio_conocido;
alter table public.push_suscripciones add constraint push_servicio_conocido
  check (endpoint ~ '^https://([a-z0-9-]+\.)*(push\.apple\.com|googleapis\.com|push\.services\.mozilla\.com|notify\.windows\.com)/');

do $$
declare f text;
begin
  foreach f in array array['public.admin_dos_pasos()', 'public.admin_quitar_dos_pasos(text)', 'public.push_guardar(text, text, text)'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;

-- ---------- 4. Copias de seguridad -----------------------------------
do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'copias') then create role copias nologin; end if;
end $$;
alter role copias bypassrls connection limit 3;
alter role copias set default_transaction_read_only = on;
grant pg_read_all_data to copias;
