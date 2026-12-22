-- =====================================================================
--  v28 · Seguridad (fase 1)
--  Idempotente: se puede ejecutar varias veces.
--
--  1. Pedidos, albaranes y habituales: la base comprueba el contenido de los artículos.
--  2. Nadie crea un restaurante por su cuenta: solo con el alta aprobada por el maestro.
--  3. El nombre y el tipo de cada cuenta pasan a raw_app_meta_data, que el usuario no puede cambiar.
--  4. Cambiar una contraseña o bloquear cierra las sesiones de esa cuenta al momento.
--  Las funciones de la segunda mitad son las que ya había, con esos cambios.
-- =====================================================================

-- ---------- Sesión en vigor ------------------------------------------
-- El pase (JWT) dura hasta una hora aunque la sesión se haya cerrado: aquí se comprueba que siga abierta.
create or replace function public.sesion_vigente()
returns boolean language sql stable security definer set search_path = public, auth as $$
  select case when nullif(auth.jwt()->>'session_id', '') is null then true
              else exists (select 1 from auth.sessions s where s.id = (auth.jwt()->>'session_id')::uuid and s.user_id = auth.uid()) end
$$;
revoke execute on function public.sesion_vigente() from public, anon;
grant execute on function public.sesion_vigente() to authenticated;

-- La cuenta que llama, solo si su sesión sigue abierta. Las comprobaciones de permisos usan yo(), no auth.uid().
create or replace function public.yo()
returns uuid language plpgsql stable security definer set search_path = public, auth as $$
declare u uuid := auth.uid(); s text;
begin
  if u is null then return null; end if;
  s := auth.jwt()->>'session_id';
  if s is null or s = '' or exists (select 1 from auth.sessions x where x.id = s::uuid and x.user_id = u) then return u; end if;
  return null;
end $$;
revoke execute on function public.yo() from public, anon;
grant execute on function public.yo() to authenticated;

-- Cierra las sesiones de una cuenta (menos la que llama) y sus avisos en los dispositivos
create or replace function public.cerrar_sesiones(uid uuid)
returns void language plpgsql security definer set search_path = public, auth as $$
begin
  delete from auth.sessions s where s.user_id = uid and s.id is distinct from nullif(auth.jwt()->>'session_id', '')::uuid;
  if uid is distinct from auth.uid() then delete from push_suscripciones p where p.user_id = uid; end if;
end $$;
revoke execute on function public.cerrar_sesiones(uuid) from public, anon, authenticated;

-- ---------- Nombre y tipo de la cuenta -------------------------------
-- Se copian una sola vez desde donde estaban. El nombre sale del usuario con el que se entra, que no se puede falsear.
update auth.users u set raw_app_meta_data = coalesce(u.raw_app_meta_data, '{}'::jsonb)
     || jsonb_build_object('usuario', case when public.email_de_usuario(u.raw_user_meta_data->>'usuario') = lower(u.email)
                                           then u.raw_user_meta_data->>'usuario' else split_part(u.email, '@usuarios.pedidos.local', 1) end)
 where u.raw_app_meta_data->>'usuario' is null and u.raw_user_meta_data->>'usuario' is not null;
-- Quien tiene un acceso de restaurante y dice ser supervisor se lo ha puesto a mano: no se copia
update auth.users u set raw_app_meta_data = coalesce(u.raw_app_meta_data, '{}'::jsonb) || jsonb_build_object('tipo', u.raw_user_meta_data->>'tipo')
 where u.raw_app_meta_data->>'tipo' is null and u.raw_user_meta_data->>'tipo' is not null
   and (u.raw_user_meta_data->>'tipo' <> 'supervisor'
        or not exists (select 1 from public.accesos a where a.user_id = u.id and a.tipo = 'restaurante'));

create or replace function public.nombre_usuario()
returns text language sql stable security definer set search_path = public, auth as $$
  select coalesce(raw_app_meta_data->>'usuario', split_part(email::text, '@usuarios.pedidos.local', 1)) from auth.users where id = auth.uid()
$$;

-- ---------- Contenido de los pedidos ---------------------------------
create or replace function public.items_validos(p jsonb)
returns boolean language plpgsql immutable set search_path = public as $$
declare i jsonb; k text;
begin
  if p is null then return true; end if;
  if jsonb_typeof(p) <> 'array' or jsonb_array_length(p) > 1000 then return false; end if;
  for i in select * from jsonb_array_elements(p) loop
    if jsonb_typeof(i) <> 'object' or jsonb_typeof(i->'cantidad') is distinct from 'number' then return false; end if;
    if (i->>'cantidad')::numeric not between 0 and 100000 then return false; end if;
    if coalesce(i->>'color', '') not in ('', 'red', 'amber', 'green') then return false; end if;
    if coalesce(i->>'producto_id', '') !~ '^([0-9a-fA-F-]{36})?$' then return false; end if;
    foreach k in array array['nombre', 'unidad', 'zona', 'area', 'formato', 'nota'] loop
      if coalesce(jsonb_typeof(i->k), 'null') not in ('string', 'null') or length(coalesce(i->>k, '')) > 500 then return false; end if;
    end loop;
  end loop;
  return true;
end $$;
revoke execute on function public.items_validos(jsonb) from public, anon;
grant execute on function public.items_validos(jsonb) to authenticated;

create or replace function public.items_comprobar()
returns trigger language plpgsql set search_path = public as $$
begin
  if not items_validos(new.items::jsonb) then raise exception 'El contenido no es válido: revisa las cantidades'; end if;
  return new;
end $$;
revoke execute on function public.items_comprobar() from public, anon, authenticated;
drop trigger if exists items_comprobar on public.pedidos;
create trigger items_comprobar before insert or update of items on public.pedidos for each row execute function public.items_comprobar();
drop trigger if exists items_comprobar on public.albaranes;
create trigger items_comprobar before insert or update of items on public.albaranes for each row execute function public.items_comprobar();
drop trigger if exists items_comprobar on public.plantillas;
create trigger items_comprobar before insert or update of items on public.plantillas for each row execute function public.items_comprobar();

-- Un pedido nuevo empieza siempre pendiente y lo firma quien lo envía
create or replace function public.pedido_autor()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null then
    new.creado_por := auth.uid();
    new.creado_por_nombre := nombre_usuario();
    new.estado := 'pendiente';
    new.preparando_at := null; new.preparado_por_nombre := null;
    new.cancelado_at := null; new.cancelado_por_nombre := null; new.editado_at := null;
  end if;
  return new;
end $$;

-- Desde la API solo se cambia lo que marca el almacén al preparar, y lo firma quien lo hace.
-- Los albaranes solo los escriben las funciones (generar_albaran, confirmar_recepcion, sap_marcar…).
create or replace function public.pedido_preparador()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is not null and new.preparado_por_nombre is distinct from old.preparado_por_nombre and new.preparado_por_nombre is not null then
    new.preparado_por_nombre := nombre_usuario();
  end if;
  return new;
end $$;
revoke execute on function public.pedido_preparador() from public, anon, authenticated;
drop trigger if exists pedido_preparador on public.pedidos;
create trigger pedido_preparador before update of preparado_por_nombre on public.pedidos for each row execute function public.pedido_preparador();
revoke update on public.pedidos from authenticated;
grant update (items, preparando_at, preparado_por_nombre) on public.pedidos to authenticated;
revoke insert, update, delete on public.albaranes from authenticated;

-- Las fotos de la bitácora se abren como enlace: solo direcciones https
alter table public.bitacora_notas drop constraint if exists bitacora_notas_foto_https;
alter table public.bitacora_notas add constraint bitacora_notas_foto_https check (foto_url is null or foto_url ~ '^https://');

-- ---------- Altas y lecturas -----------------------------------------
revoke execute on function public.crear_mi_restaurante(text) from public, anon, authenticated;
drop policy if exists leer on public.mermas_motivos;
create policy leer on public.mermas_motivos for select to authenticated using (es_de_la_plataforma());
drop policy if exists push_propias on public.push_suscripciones;
create policy push_propias on public.push_suscripciones for all to authenticated using (user_id = (select yo())) with check (user_id = (select yo()));

-- ---------- Funciones que ya había, con yo(), app_metadata y cierre de sesiones ----
CREATE OR REPLACE FUNCTION public.es_superadmin()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from superadmins where user_id = yo());
$function$;

CREATE OR REPLACE FUNCTION public.almacen_extra(p_restaurante uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from supervisor_almacen s join almacenes a on a.id = s.almacen_id and a.activo
                   join enlaces e on e.almacen_id = s.almacen_id and e.tipo = 'almacen' and e.estado = 'aceptado'
                   join restaurantes r on r.id = e.restaurante_id and r.activo
                  where s.user_id = yo() and e.restaurante_id = p_restaurante)
$function$;

create or replace function public.permiso(p_restaurante uuid, p_clave text)
returns boolean language plpgsql stable security definer set search_path = public as $function$
declare u uuid := yo();
begin
  -- Mismas reglas que antes (v14 a v25); en plpgsql la cuenta se comprueba una sola vez por llamada
  if u is null then return false; end if;
  if exists (select 1 from superadmins where user_id = u) then return true; end if;
  if exists (select 1 from accesos a join restaurantes r on r.id = a.restaurante_id
              where a.user_id = u and a.restaurante_id = p_restaurante and r.activo
                and case p_clave
                          when 'ver'          then true
                          when 'almacen'      then a.tipo = 'almacen'
                          when 'traspasos'    then a.tipo in ('almacen', 'supervisor') or (a.tipo = 'restaurante' and coalesce((a.permisos->>'traspasos')::boolean, false))
                          when 'albaranes'    then a.tipo in ('almacen', 'supervisor') or coalesce((a.permisos->>'albaranes')::boolean, false)
                          when 'caducidades'  then a.tipo in ('almacen', 'supervisor') or coalesce((a.permisos->>'caducidades')::boolean, false)
                          when 'mermas'       then a.tipo in ('almacen', 'supervisor') or (a.tipo = 'restaurante' and coalesce((a.permisos->>'mermas')::boolean, false))
                          when 'inventarios'  then a.tipo in ('almacen', 'supervisor') or (a.tipo = 'restaurante' and coalesce((a.permisos->>'inventarios')::boolean, false))
                          else a.tipo = 'supervisor' or (a.tipo = 'restaurante' and coalesce((a.permisos->>p_clave)::boolean, false))
                        end) then return true; end if;
  if exists (select 1 from restaurantes r where r.id = p_restaurante and r.owner_id = u and r.activo) then return true; end if;
  return p_clave in ('ver', 'almacen', 'traspasos', 'albaranes', 'caducidades', 'mermas', 'inventarios') and almacen_extra(p_restaurante);
end $function$;

CREATE OR REPLACE FUNCTION public.es_de_la_plataforma()
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select es_superadmin()
      or exists (select 1 from accesos where user_id = yo())
      or exists (select 1 from restaurantes where owner_id = yo());
$function$;

CREATE OR REPLACE FUNCTION public.bitacora_permiso(p_local uuid, p_clave text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select permiso(p_local, p_clave)
      or (p_clave = 'bitacora' and exists (select 1 from almacen_usuarios m join almacenes a on a.id = m.almacen_id where m.user_id = yo() and a.id = p_local and a.activo))
      or (p_clave in ('bitacora', 'bitacora_gestion') and exists (select 1 from supervisor_almacen m join almacenes a on a.id = m.almacen_id where m.user_id = yo() and a.id = p_local and a.activo))
$function$;

CREATE OR REPLACE FUNCTION public.es_maestro_de(p_restaurante uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select es_superadmin()
      or exists (select 1 from accesos a where a.user_id = yo() and a.restaurante_id = p_restaurante
                   and (a.tipo = 'supervisor' or coalesce((a.permisos->>'personalizar')::boolean, false)));
$function$;

CREATE OR REPLACE FUNCTION public.es_supervisor_de(p_restaurante uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select es_superadmin() or exists (select 1 from accesos where user_id = yo() and restaurante_id = p_restaurante and tipo = 'supervisor')
$function$;

CREATE OR REPLACE FUNCTION public.almacen_de(p_restaurante uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
    (select au.almacen_id from almacen_usuarios au
       join enlaces e on e.almacen_id = au.almacen_id and e.restaurante_id = p_restaurante and e.estado = 'aceptado'
      where au.user_id = yo() limit 1),
    (select e.almacen_id from enlaces e where e.restaurante_id = p_restaurante and e.tipo = 'almacen' and e.estado = 'aceptado'
      order by e.resuelto_at nulls last limit 1))
$function$;

CREATE OR REPLACE FUNCTION public.mi_restaurante()
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select id from restaurantes where owner_id = yo();
$function$;

CREATE OR REPLACE FUNCTION public.tipo_de(uid uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select case
    when exists (select 1 from superadmins where user_id = uid) then 'maestro'
    when exists (select 1 from almacen_usuarios where user_id = uid) then 'almacen'
    when (select raw_app_meta_data->>'tipo' from auth.users where id = uid) = 'supervisor' then 'supervisor'
    when exists (select 1 from accesos where user_id = uid and tipo = 'almacen') then 'almacen'
    when exists (select 1 from accesos where user_id = uid)
      or exists (select 1 from restaurantes where owner_id = uid) then 'restaurante'
    else 'sin acceso' end
$function$;

CREATE OR REPLACE FUNCTION public.puede_gestionar_usuario(uid uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select uid <> yo() and tipo_de(uid) = 'restaurante' and (
         es_superadmin()
      or exists (select 1 from accesos t join accesos s on s.restaurante_id = t.restaurante_id
                  where t.user_id = uid and t.tipo = 'restaurante'
                    and s.user_id = yo() and s.tipo = 'supervisor'))
$function$;

CREATE OR REPLACE FUNCTION public.enlace_solicitar(p_codigo text)
 RETURNS json
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  t   text := tipo_de(yo());
  aid uuid;
  rid uuid;
  rnom text;
  quien text;
  e   enlaces;
  dest uuid[];
  cod text := upper(regexp_replace(coalesce(p_codigo, ''), '[^A-Za-z0-9]', '', 'g'));
begin
  if yo() is null then raise exception 'Necesitas iniciar sesión'; end if;
  if t not in ('almacen', 'supervisor') then raise exception 'Solo los almacenes y los supervisores enlazan restaurantes'; end if;
  if (select count(*) from enlace_intentos where user_id = yo() and not ok and at > now() - interval '1 hour') >= 10 then
    raise exception 'Demasiados códigos incorrectos. Espera una hora y vuelve a probar';
  end if;
  if length(cod) = 8 then cod := substr(cod, 1, 4) || '-' || substr(cod, 5, 4); end if;
  select p.restaurante_id, r.nombre into rid, rnom
    from restaurante_privado p join restaurantes r on r.id = p.restaurante_id
   where p.codigo_enlace = cod and r.activo;
  insert into enlace_intentos (user_id, ok) values (yo(), rid is not null);
  if rid is null then return json_build_object('error', 'Ese código no corresponde a ningún restaurante'); end if;

  if t = 'almacen' then
    select m.almacen_id, a.nombre into aid, quien from almacen_usuarios m join almacenes a on a.id = m.almacen_id where m.user_id = yo();
    if aid is null then raise exception 'Tu usuario no pertenece a ningún almacén'; end if;
    select * into e from enlaces where restaurante_id = rid and almacen_id = aid and estado in ('pendiente', 'aceptado');
  else
    quien := nombre_usuario();
    select * into e from enlaces where restaurante_id = rid and user_id = yo() and estado in ('pendiente', 'aceptado');
  end if;
  if e.id is not null then
    return json_build_object('id', e.id, 'restaurante', rnom, 'estado', e.estado, 'repetido', true);
  end if;

  insert into enlaces (restaurante_id, tipo, almacen_id, user_id, solicitado_por)
  values (rid, t, aid, case when t = 'supervisor' then yo() end, nombre_usuario())
  returning * into e;

  select array_agg(distinct a.user_id) into dest from accesos a
   where a.restaurante_id = rid and (a.tipo = 'supervisor' or (a.tipo = 'restaurante' and coalesce((a.permisos->>'personalizar')::boolean, false)));
  dest := coalesce(dest, '{}') || coalesce((select array_agg(user_id) from superadmins), '{}');
  perform avisar_push(dest, 'Solicitud de enlace · ' || rnom,
    quien || case when t = 'almacen' then ' (almacén)' else ' (supervisor)' end || ' quiere enlazarse con ' || rnom || '. Acéptalo o recházalo desde el menú de cuenta.',
    'enlace-' || rid);
  return json_build_object('id', e.id, 'restaurante', rnom, 'estado', e.estado, 'repetido', false);
end $function$;

CREATE OR REPLACE FUNCTION public.enlace_quitar(p_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare e enlaces;
begin
  select * into e from enlaces where id = p_id for update;
  if e.id is null then raise exception 'No existe el enlace'; end if;
  if not (permiso(e.restaurante_id, 'personalizar')
          or e.user_id = yo()
          or exists (select 1 from almacen_usuarios m where m.user_id = yo() and m.almacen_id = e.almacen_id)) then
    raise exception 'Sin permiso para quitar este enlace';
  end if;
  if e.estado not in ('pendiente', 'aceptado') then return; end if;
  update enlaces set estado = 'quitado', resuelto_por = nombre_usuario(), resuelto_at = now() where id = p_id returning * into e;
  perform recalcular_enlace(e);
end $function$;

CREATE OR REPLACE FUNCTION public.enlaces_ver()
 RETURNS json
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
  select json_build_object(
    'entrantes', coalesce((
      select json_agg(json_build_object(
               'id', e.id, 'restaurante_id', e.restaurante_id, 'restaurante', r.nombre, 'tipo', e.tipo, 'estado', e.estado,
               'quien', coalesce(a.nombre, coalesce(u.raw_app_meta_data->>'usuario', u.email::text)),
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
         and (e.user_id = yo()
              or e.almacen_id = (select almacen_id from almacen_usuarios where user_id = yo()))), '[]'::json));
$function$;

CREATE OR REPLACE FUNCTION public.admin_almacenes()
 RETURNS TABLE(id uuid, nombre text, usuarios text[], restaurantes text[])
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if not es_superadmin() then raise exception 'Solo para el maestro'; end if;
  return query
  select a.id, a.nombre,
         coalesce(array(select coalesce(u.raw_app_meta_data->>'usuario', u.email::text)
                          from almacen_usuarios m join auth.users u on u.id = m.user_id where m.almacen_id = a.id order by 1), '{}'),
         coalesce(array(select r.nombre from enlaces e join restaurantes r on r.id = e.restaurante_id
                         where e.almacen_id = a.id and e.estado = 'aceptado' order by 1), '{}')
    from almacenes a order by a.nombre;
end $function$;

CREATE OR REPLACE FUNCTION public.admin_restaurantes()
 RETURNS TABLE(id uuid, nombre text, color text, logo_url text, activo boolean, creado timestamp with time zone, productos bigint, pendientes bigint, albaranes bigint, usuarios text[])
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if not es_superadmin() then raise exception 'Solo para el maestro'; end if;
  return query
  select r.id, r.nombre, r.color, r.logo_url, r.activo, r.creado,
         (select count(*) from productos p where p.restaurante_id = r.id and p.activo),
         (select count(*) from pedidos p where p.restaurante_id = r.id and p.estado = 'pendiente'),
         (select count(*) from albaranes a where a.restaurante_id = r.id),
         coalesce(array(
           select coalesce(u.raw_app_meta_data->>'usuario', u.email::text) || case when a.tipo = 'almacen' then ' (almacén)' else '' end
             from accesos a join auth.users u on u.id = a.user_id where a.restaurante_id = r.id
           union
           select coalesce(u.raw_app_meta_data->>'usuario', u.email::text) from auth.users u where u.id = r.owner_id
           order by 1), '{}')
    from restaurantes r
   order by r.nombre;
end $function$;

CREATE OR REPLACE FUNCTION public.admin_usuarios()
 RETURNS TABLE(usuario text, email text, tipo text, restaurantes text[], restaurante_ids uuid[], permisos jsonb, creado timestamp with time zone, ultimo_acceso timestamp with time zone, bloqueado boolean, almacen text)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if not es_superadmin() then raise exception 'Solo para el maestro'; end if;
  return query
  select coalesce(u.raw_app_meta_data->>'usuario', u.email::text),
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
         (select al.nombre from (select * from almacen_usuarios union all select * from supervisor_almacen) m join almacenes al on al.id = m.almacen_id where m.user_id = u.id limit 1)
    from auth.users u
   order by 3, 1;
end $function$;

CREATE OR REPLACE FUNCTION public.sup_usuarios(p_restaurante uuid)
 RETURNS TABLE(usuario text, permisos jsonb, ultimo_acceso timestamp with time zone, bloqueado boolean)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  if not es_supervisor_de(p_restaurante) then raise exception 'Solo el supervisor del restaurante'; end if;
  return query
  select coalesce(u.raw_app_meta_data->>'usuario', u.email::text), a.permisos, u.last_sign_in_at, coalesce(u.banned_until > now(), false)
    from accesos a join auth.users u on u.id = a.user_id
   where a.restaurante_id = p_restaurante and a.tipo = 'restaurante'
   order by 1;
end $function$;

CREATE OR REPLACE FUNCTION public.admin_guardar_accesos(uid uuid, p_tipo text, p_restaurantes uuid[], p_permisos jsonb, p_almacen text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare aid uuid; antes text := tipo_de(uid);
begin
  if p_tipo not in ('restaurante', 'almacen', 'supervisor') then raise exception 'Tipo de usuario no válido'; end if;
  if antes = 'supervisor' and p_tipo <> 'supervisor' then
    update enlaces set estado = 'quitado', resuelto_por = nombre_usuario(), resuelto_at = now()
     where user_id = uid and estado in ('pendiente', 'aceptado');
  end if;
  delete from almacen_usuarios where user_id = uid;
  if p_tipo <> 'supervisor' or coalesce((p_permisos->>'sync')::boolean, false) then delete from supervisor_almacen where user_id = uid; end if;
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
             'inventarios',  coalesce((p_permisos->>'inventarios')::boolean, false),
             'traspasos',    coalesce((p_permisos->>'traspasos')::boolean, false),
             'bitacora',     coalesce((p_permisos->>'bitacora')::boolean, false) or coalesce((p_permisos->>'bitacora_gestion')::boolean, false),
             'bitacora_gestion', coalesce((p_permisos->>'bitacora_gestion')::boolean, false))
      from unnest(p_restaurantes) r;
  elsif p_tipo = 'almacen' then
    if trim(coalesce(p_almacen, '')) = '' then raise exception 'Elige o escribe el almacén'; end if;
    select id into aid from almacenes where lower(nombre) = lower(trim(p_almacen));
    if aid is null then insert into almacenes (nombre) values (trim(p_almacen)) returning id into aid; end if;
    insert into almacen_usuarios (user_id, almacen_id) values (uid, aid);
  elsif coalesce((p_permisos->>'sync')::boolean, false) then   -- supervisor: el maestro pone sus restaurantes y, si toca, el almacén
    update enlaces set estado = 'quitado', resuelto_por = nombre_usuario(), resuelto_at = now()
     where user_id = uid and tipo = 'supervisor' and estado in ('pendiente', 'aceptado') and restaurante_id <> all(coalesce(p_restaurantes, '{}'));
    update enlaces set estado = 'aceptado', resuelto_por = nombre_usuario(), resuelto_at = now()
     where user_id = uid and tipo = 'supervisor' and estado = 'pendiente';
    insert into enlaces (restaurante_id, tipo, user_id, estado, solicitado_por, resuelto_por, resuelto_at)
    select r, 'supervisor', uid, 'aceptado', nombre_usuario(), nombre_usuario(), now() from unnest(p_restaurantes) r
     where not exists (select 1 from enlaces e where e.user_id = uid and e.restaurante_id = r and e.estado = 'aceptado');
    if trim(coalesce(p_almacen, '')) <> '' then
      select id into aid from almacenes where lower(nombre) = lower(trim(p_almacen));
      if aid is null then raise exception 'No existe el almacén %', p_almacen; end if;
      insert into supervisor_almacen (user_id, almacen_id) values (uid, aid);
    end if;
  end if;
  update auth.users set raw_app_meta_data = coalesce(raw_app_meta_data, '{}'::jsonb) || jsonb_build_object('tipo', p_tipo),
         raw_user_meta_data = coalesce(raw_user_meta_data, '{}'::jsonb) || jsonb_build_object('tipo', p_tipo, 'maestro', false)
   where id = uid;
  perform recalcular_accesos(uid);
end $function$;

CREATE OR REPLACE FUNCTION public.crear_cuenta(p_email text, p_hash text, p_usuario text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'extensions'
AS $function$
declare uid uuid := gen_random_uuid();
begin
  if exists (select 1 from auth.users where lower(email) = lower(p_email)) then raise exception 'Ya existe una cuenta con %', p_email; end if;
  insert into auth.users (instance_id, id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
                          confirmation_token, recovery_token, email_change_token_new, email_change)
  values ('00000000-0000-0000-0000-000000000000', uid, 'authenticated', 'authenticated', lower(p_email),
          p_hash, now(), '{"provider":"email","providers":["email"]}'::jsonb || jsonb_build_object('usuario', p_usuario),
          jsonb_build_object('usuario', p_usuario), now(), now(), '', '', '', '');
  insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
  values (gen_random_uuid(), uid, uid::text,
          jsonb_build_object('sub', uid::text, 'email', lower(p_email), 'email_verified', true, 'phone_verified', false),
          'email', now(), now(), now());
  return uid;
end $function$;

CREATE OR REPLACE FUNCTION public.admin_crear_usuario(p_usuario text, p_clave text, p_tipo text, p_restaurantes uuid[] DEFAULT '{}'::uuid[], p_permisos jsonb DEFAULT '{}'::jsonb, p_almacen text DEFAULT NULL::text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'extensions'
AS $function$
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
          '{"provider":"email","providers":["email"]}'::jsonb || jsonb_build_object('usuario', trim(p_usuario)),
          jsonb_build_object('usuario', trim(p_usuario)),
          now(), now(), '', '', '', '');
  insert into auth.identities (id, user_id, provider_id, identity_data, provider, last_sign_in_at, created_at, updated_at)
  values (gen_random_uuid(), uid, uid::text,
          jsonb_build_object('sub', uid::text, 'email', em, 'email_verified', true, 'phone_verified', false),
          'email', now(), now(), now());
  perform admin_guardar_accesos(uid, p_tipo, p_restaurantes, p_permisos, p_almacen);
  perform registrar_admin('crear', trim(p_usuario), accesos_resumen(uid));
  return uid;
end $function$;

CREATE OR REPLACE FUNCTION public.admin_cambiar_clave(p_usuario text, p_clave text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'extensions'
AS $function$
begin
  if not es_superadmin() then raise exception 'Solo para el administrador'; end if;
  if length(coalesce(p_clave, '')) < 6 then raise exception 'La contraseña debe tener al menos 6 caracteres'; end if;
  update auth.users set encrypted_password = crypt(p_clave, gen_salt('bf')), updated_at = now()
   where lower(email) = email_de_usuario(p_usuario);
  if not found then raise exception 'No existe el usuario %', p_usuario; end if;
  perform cerrar_sesiones((select id from auth.users where lower(email) = email_de_usuario(p_usuario)));
  perform registrar_admin('contraseña', p_usuario);
end $function$;

CREATE OR REPLACE FUNCTION public.sup_cambiar_clave(p_usuario text, p_clave text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'extensions'
AS $function$
declare uid uuid := uid_de_usuario(p_usuario);
begin
  if uid is null or not puede_gestionar_usuario(uid) then raise exception 'No puedes cambiar este usuario'; end if;
  if length(coalesce(p_clave, '')) < 6 then raise exception 'La contraseña debe tener al menos 6 caracteres'; end if;
  update auth.users set encrypted_password = crypt(p_clave, gen_salt('bf')), updated_at = now() where id = uid;
  perform cerrar_sesiones(uid);
  perform registrar_admin('contraseña', p_usuario);
end $function$;

CREATE OR REPLACE FUNCTION public.admin_bloquear_usuario(p_usuario text, p_bloquear boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare uid uuid;
begin
  if not es_superadmin() then raise exception 'Solo para el maestro'; end if;
  select id into uid from auth.users where lower(email) = email_de_usuario(p_usuario);
  if uid is null then raise exception 'No existe el usuario %', p_usuario; end if;
  if uid = auth.uid() then raise exception 'No puedes bloquear tu propia cuenta'; end if;
  if exists (select 1 from superadmins where user_id = uid) then raise exception 'No se puede bloquear al maestro'; end if;
  update auth.users set banned_until = case when p_bloquear then 'infinity'::timestamptz end, updated_at = now() where id = uid;
  if p_bloquear then perform cerrar_sesiones(uid); end if;
  perform registrar_admin(case when p_bloquear then 'bloquear' else 'desbloquear' end, p_usuario);
end $function$;

CREATE OR REPLACE FUNCTION public.sup_bloquear(p_usuario text, p_bloquear boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
declare uid uuid := uid_de_usuario(p_usuario);
begin
  if uid is null or not puede_gestionar_usuario(uid) then raise exception 'No puedes cambiar este usuario'; end if;
  update auth.users set banned_until = case when p_bloquear then 'infinity'::timestamptz end, updated_at = now() where id = uid;
  if p_bloquear then perform cerrar_sesiones(uid); end if;
  perform registrar_admin(case when p_bloquear then 'bloquear' else 'desbloquear' end, p_usuario);
end $function$;
