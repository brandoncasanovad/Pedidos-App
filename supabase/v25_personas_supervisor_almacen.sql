-- =====================================================================
--  v25 · Personas del local y supervisor con almacén (22/12/2026). Idempotente.
--  · personas: los nombres de «¿Quién eres?» van con el restaurante, no con el dispositivo; los pone y quita el gerente.
--  · supervisor_almacen: un supervisor puede llevar también un almacén (vista Almacén y su bitácora).
--  · El maestro pone los restaurantes de un supervisor directamente (p_permisos.sync), sin códigos.
-- =====================================================================
-- Supervisor que además lleva un almacén: entra también en la vista Almacén y gestiona su bitácora
create table if not exists public.supervisor_almacen (
  user_id uuid primary key references auth.users(id) on delete cascade,
  almacen_id uuid not null references public.almacenes(id) on delete cascade
);
alter table public.supervisor_almacen enable row level security;
revoke all on public.supervisor_almacen from anon, authenticated;
create or replace function public.almacen_extra(p_restaurante uuid)
returns boolean language sql security definer stable set search_path = public as $$
  select exists (select 1 from supervisor_almacen s join almacenes a on a.id = s.almacen_id and a.activo
                   join enlaces e on e.almacen_id = s.almacen_id and e.tipo = 'almacen' and e.estado = 'aceptado'
                   join restaurantes r on r.id = e.restaurante_id and r.activo
                  where s.user_id = auth.uid() and e.restaurante_id = p_restaurante)
$$;
revoke execute on function public.almacen_extra(uuid) from public, anon, authenticated;

-- Personas del local: la lista de «¿Quién eres?», igual en todos los dispositivos. La lleva el gerente
create table if not exists public.personas (
  id uuid primary key default gen_random_uuid(),
  restaurante_id uuid not null references public.restaurantes(id) on delete cascade,
  nombre text not null check (length(trim(nombre)) between 1 and 40),
  activo boolean not null default true,
  creado timestamptz not null default now(), creado_por text default public.nombre_usuario()
);
create unique index if not exists personas_uq on public.personas (restaurante_id, lower(trim(nombre))) where activo;
alter table public.personas enable row level security;
revoke all on public.personas from anon, authenticated;
grant select, insert, update on public.personas to authenticated;
drop policy if exists "leer" on public.personas;
create policy "leer" on public.personas for select to authenticated using (public.permiso(restaurante_id, 'ver'));
drop policy if exists "crear" on public.personas;
create policy "crear" on public.personas for insert to authenticated with check (public.permiso(restaurante_id, 'bitacora_gestion'));
drop policy if exists "modificar" on public.personas;
create policy "modificar" on public.personas for update to authenticated using (public.permiso(restaurante_id, 'bitacora_gestion')) with check (public.permiso(restaurante_id, 'bitacora_gestion'));

-- Las mismas funciones de antes, contando con el supervisor que lleva almacén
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
  update auth.users set raw_user_meta_data = coalesce(raw_user_meta_data, '{}'::jsonb) || jsonb_build_object('tipo', p_tipo, 'maestro', false)
   where id = uid;
  perform recalcular_accesos(uid);
end $$;

create or replace function public.permiso(p_restaurante uuid, p_clave text)
returns boolean
language sql security definer set search_path = public stable as $$
  select es_superadmin()
      or (p_clave in ('ver', 'almacen', 'traspasos', 'albaranes', 'caducidades', 'mermas', 'inventarios') and almacen_extra(p_restaurante))
      or exists (select 1 from restaurantes r where r.id = p_restaurante and r.owner_id = auth.uid() and r.activo)
      or exists (select 1 from accesos a join restaurantes r on r.id = a.restaurante_id
                  where a.user_id = auth.uid() and a.restaurante_id = p_restaurante and r.activo
                    and case p_clave
                          when 'ver'          then true
                          when 'almacen'      then a.tipo = 'almacen'
                          when 'traspasos'    then a.tipo in ('almacen', 'supervisor') or (a.tipo = 'restaurante' and coalesce((a.permisos->>'traspasos')::boolean, false))
                          when 'albaranes'    then a.tipo in ('almacen', 'supervisor') or coalesce((a.permisos->>'albaranes')::boolean, false)
                          when 'caducidades'  then a.tipo in ('almacen', 'supervisor') or coalesce((a.permisos->>'caducidades')::boolean, false)
                          when 'mermas'       then a.tipo in ('almacen', 'supervisor') or (a.tipo = 'restaurante' and coalesce((a.permisos->>'mermas')::boolean, false))
                          when 'inventarios'  then a.tipo in ('almacen', 'supervisor') or (a.tipo = 'restaurante' and coalesce((a.permisos->>'inventarios')::boolean, false))
                          else a.tipo = 'supervisor' or (a.tipo = 'restaurante' and coalesce((a.permisos->>p_clave)::boolean, false))
                        end);
$$;

create or replace function public.mi_rol()
returns json
language sql security definer set search_path = public stable as $$
  select json_build_object(
    'superadmin', es_superadmin(),
    'tipo', tipo_de(auth.uid()),
    'almacen', (select json_build_object('id', a.id, 'nombre', a.nombre)
                  from almacen_usuarios m join almacenes a on a.id = m.almacen_id where m.user_id = auth.uid()),
    'almacen_extra', (select a.nombre from supervisor_almacen m join almacenes a on a.id = m.almacen_id where m.user_id = auth.uid() and a.activo),
    'accesos', coalesce((select json_agg(json_build_object('restaurante_id', a.restaurante_id, 'tipo', a.tipo, 'permisos', a.permisos))
                           from accesos a where a.user_id = auth.uid()), '[]'::json),
    'maestro_de', '[]'::json,
    'enlaces_pendientes', (select count(*) from enlaces e where e.estado = 'pendiente' and permiso(e.restaurante_id, 'personalizar')),
    'propio', (select json_build_object('id', id, 'activo', activo) from restaurantes where owner_id = auth.uid()));
$$;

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
         (select al.nombre from (select * from almacen_usuarios union all select * from supervisor_almacen) m join almacenes al on al.id = m.almacen_id where m.user_id = u.id limit 1)
    from auth.users u
   order by 3, 1;
end $$;

create or replace function public.accesos_resumen(uid uuid)
returns jsonb language sql stable security definer set search_path = public as $$
  select jsonb_strip_nulls(jsonb_build_object(
           'tipo', tipo_de(uid),
           'almacen', (select a.nombre from (select * from almacen_usuarios union all select * from supervisor_almacen) m join almacenes a on a.id = m.almacen_id where m.user_id = uid limit 1),
           'restaurantes', (select jsonb_agg(r.nombre order by r.nombre) from accesos a join restaurantes r on r.id = a.restaurante_id where a.user_id = uid),
           'permisos', (select a2.permisos from accesos a2 where a2.user_id = uid and a2.tipo = 'restaurante' limit 1)))
$$;

create or replace function public.bitacora_permiso(p_local uuid, p_clave text)
returns boolean language sql security definer stable set search_path = public as $$
  select permiso(p_local, p_clave)
      or (p_clave = 'bitacora' and exists (select 1 from almacen_usuarios m join almacenes a on a.id = m.almacen_id where m.user_id = auth.uid() and a.id = p_local and a.activo))
      or (p_clave in ('bitacora', 'bitacora_gestion') and exists (select 1 from supervisor_almacen m join almacenes a on a.id = m.almacen_id where m.user_id = auth.uid() and a.id = p_local and a.activo))
$$;

create or replace function public.bitacora_gente(p_restaurante uuid, p_gestion boolean)
returns uuid[] language sql security definer stable set search_path = public as $$
  select array_agg(distinct u) from (
    select a.user_id u from accesos a where a.restaurante_id = p_restaurante
       and case when p_gestion then a.tipo = 'supervisor' or (a.tipo = 'restaurante' and coalesce((a.permisos->>'bitacora_gestion')::boolean, false))
                else a.tipo = 'restaurante' and coalesce((a.permisos->>'bitacora')::boolean, false) end
    union select user_id from almacen_usuarios where almacen_id = p_restaurante and not p_gestion
    union select user_id from supervisor_almacen where almacen_id = p_restaurante and p_gestion
    union select user_id from superadmins where p_gestion) s
   where u is distinct from auth.uid()
$$;
revoke execute on function public.admin_guardar_accesos(uuid, text, uuid[], jsonb, text) from public, anon, authenticated;
revoke execute on function public.accesos_resumen(uuid) from public, anon, authenticated;
revoke execute on function public.bitacora_gente(uuid, boolean) from public, anon, authenticated;
