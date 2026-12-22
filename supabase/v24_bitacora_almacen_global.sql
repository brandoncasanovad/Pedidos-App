-- =====================================================================
--  v24 · Bitácora del almacén y tareas o eventos para varios locales (22/12/2026). Idempotente.
--  · El almacén tiene su propia bitácora (turnos, tareas, averías y calendario), aparte de las de los restaurantes.
--  · «grupo»: une lo que se crea a la vez en varios locales.
-- =====================================================================
-- «Local» de la bitácora: un restaurante o un almacén, con su mismo id. En las tablas la columna se sigue llamando restaurante_id.
create table if not exists public.bitacora_locales (
  id uuid primary key,
  restaurante_id uuid unique references public.restaurantes(id) on delete cascade,
  almacen_id uuid unique references public.almacenes(id) on delete cascade,
  check (id = coalesce(restaurante_id, almacen_id) and (restaurante_id is null) <> (almacen_id is null))
);
alter table public.bitacora_locales enable row level security;
revoke all on public.bitacora_locales from anon, authenticated;
create or replace function public.bitacora_local_nuevo()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_table_name = 'restaurantes' then insert into bitacora_locales (id, restaurante_id) values (new.id, new.id) on conflict do nothing;
  else insert into bitacora_locales (id, almacen_id) values (new.id, new.id) on conflict do nothing; end if;
  return new;
end $$;
revoke execute on function public.bitacora_local_nuevo() from public, anon, authenticated;
drop trigger if exists bitacora_local_nuevo on public.restaurantes;
create trigger bitacora_local_nuevo after insert on public.restaurantes for each row execute function public.bitacora_local_nuevo();
drop trigger if exists bitacora_local_nuevo on public.almacenes;
create trigger bitacora_local_nuevo after insert on public.almacenes for each row execute function public.bitacora_local_nuevo();
insert into public.bitacora_locales (id, restaurante_id) select id, id from public.restaurantes on conflict do nothing;
insert into public.bitacora_locales (id, almacen_id) select id, id from public.almacenes on conflict do nothing;

create or replace function public.bitacora_local(p_local uuid)
returns text language sql security definer stable set search_path = public as $$
  select coalesce((select nombre from restaurantes where id = p_local), (select nombre from almacenes where id = p_local))
$$;
revoke execute on function public.bitacora_local(uuid) from public, anon, authenticated;

-- El almacén usa su bitácora; la gestiona el maestro
create or replace function public.bitacora_permiso(p_local uuid, p_clave text)
returns boolean language sql security definer stable set search_path = public as $$
  select permiso(p_local, p_clave)
      or (p_clave = 'bitacora' and exists (select 1 from almacen_usuarios m join almacenes a on a.id = m.almacen_id where m.user_id = auth.uid() and a.id = p_local and a.activo))
$$;
revoke execute on function public.bitacora_permiso(uuid, text) from public, anon;
grant execute on function public.bitacora_permiso(uuid, text) to authenticated;

-- Locales cuya bitácora puede ver la cuenta, y si la gestiona
create or replace function public.bitacora_locales_ver()
returns json language sql security definer stable set search_path = public as $$
  select coalesce(json_agg(json_build_object('id', x.id, 'nombre', x.nombre, 'tipo', x.tipo, 'gestion', bitacora_permiso(x.id, 'bitacora_gestion')) order by x.tipo desc, x.nombre), '[]')
    from (select l.id, coalesce(r.nombre, a.nombre) nombre, case when r.id is null then 'almacen' else 'restaurante' end tipo
            from bitacora_locales l left join restaurantes r on r.id = l.restaurante_id left join almacenes a on a.id = l.almacen_id
           where coalesce(r.activo, a.activo)) x
   where bitacora_permiso(x.id, 'bitacora')
$$;
revoke execute on function public.bitacora_locales_ver() from public, anon;
grant execute on function public.bitacora_locales_ver() to authenticated;

do $$ declare t text; begin
  foreach t in array array['bitacora_plantillas', 'bitacora_eventos', 'bitacora_tareas', 'bitacora_notas', 'bitacora_relevos'] loop
    execute format('alter table public.%I drop constraint if exists %I', t, t || '_restaurante_id_fkey');
    execute format('alter table public.%I drop constraint if exists %I', t, t || '_local_fkey');
    execute format('alter table public.%I add constraint %I foreign key (restaurante_id) references public.bitacora_locales(id) on delete cascade', t, t || '_local_fkey');
    execute format('drop policy if exists "leer" on public.%I', t);
    execute format('create policy "leer" on public.%I for select to authenticated using (public.bitacora_permiso(restaurante_id, ''bitacora''))', t);
  end loop;
  -- grupo: lo mismo creado a la vez en varios locales (para cambiarlo o borrarlo en todos)
  foreach t in array array['bitacora_plantillas', 'bitacora_eventos', 'bitacora_tareas'] loop
    execute format('alter table public.%I add column if not exists grupo uuid', t);
    execute format('create index if not exists %I on public.%I (grupo) where grupo is not null', t || '_grupo_idx', t);
  end loop;
end $$;
drop policy if exists "crear" on public.bitacora_notas;
create policy "crear" on public.bitacora_notas for insert to authenticated with check (public.bitacora_permiso(restaurante_id, 'bitacora') and creado_por = public.nombre_usuario() and resuelta_at is null);
drop policy if exists "quitar" on public.bitacora_notas;
create policy "quitar" on public.bitacora_notas for delete to authenticated
  using (public.bitacora_permiso(restaurante_id, 'bitacora_gestion') or (public.bitacora_permiso(restaurante_id, 'bitacora') and creado_por = public.nombre_usuario() and fecha = public.bitacora_hoy()));

-- Igual que en v23, con bitacora_permiso (restaurante o almacén)
create or replace function public.bitacora_dia(p_restaurante uuid, p_fecha date default null)
returns json language plpgsql security definer set search_path = public as $$
declare f date := coalesce(p_fecha, bitacora_hoy());
begin
  if not bitacora_permiso(p_restaurante, 'bitacora') then raise exception 'No tienes permiso de bitácora'; end if;
  perform bitacora_generar(p_restaurante);
  return json_build_object('fecha', f, 'hoy', bitacora_hoy(),
    'tareas', coalesce((select json_agg(to_jsonb(t) || jsonb_build_object('evento', e.titulo) order by t.prioridad desc, t.orden, t.creado, t.id) from bitacora_tareas t left join bitacora_eventos e on e.id = t.evento_id
                         where t.restaurante_id = p_restaurante and t.fecha = f and not t.quitada), '[]'),
    'sin_hacer', coalesce((select json_agg(t order by t.fecha desc, t.turno, t.orden) from bitacora_tareas t
                            where t.restaurante_id = p_restaurante and t.fecha between bitacora_hoy() - 7 and bitacora_hoy() - 1 and t.hecha_at is null and not t.quitada), '[]'),
    'notas', coalesce((select json_agg(n order by n.creado desc) from bitacora_notas n where n.restaurante_id = p_restaurante and n.fecha = f), '[]'),
    'averias', coalesce((select json_agg(n order by n.creado) from bitacora_notas n where n.restaurante_id = p_restaurante and n.tipo = 'averia' and n.resuelta_at is null), '[]'),
    'eventos', coalesce((select json_agg(e order by e.hora nulls first, e.creado) from bitacora_eventos e where e.restaurante_id = p_restaurante and e.fecha = f), '[]'),
    'relevos', coalesce((select json_agg(r order by r.turno) from bitacora_relevos r where r.restaurante_id = p_restaurante and r.fecha = f), '[]'),
    -- El último turno cerrado que nadie ha leído, con sus notas y lo que dejó sin hacer
    'pendiente', (select to_jsonb(r) || jsonb_build_object(
        'notas', coalesce((select jsonb_agg(n order by n.creado) from bitacora_notas n where n.restaurante_id = r.restaurante_id and n.fecha = r.fecha and n.turno = r.turno), '[]'),
        'sin_hacer', coalesce((select jsonb_agg(t.texto order by t.orden) from bitacora_tareas t where t.restaurante_id = r.restaurante_id and t.fecha = r.fecha and t.turno = r.turno and t.hecha_at is null and not t.quitada), '[]'))
      from (select * from bitacora_relevos x where x.restaurante_id = p_restaurante order by x.fecha desc, x.cerrado_at desc limit 1) r where r.leido_at is null));
end $$;

create or replace function public.bitacora_marcar(p_tipo text, p_id uuid, p_hecha boolean, p_persona text default null)
returns json language plpgsql security definer set search_path = public as $$
declare rid uuid; quien text := coalesce(nullif(trim(coalesce(p_persona, '')), ''), nombre_usuario()); r json;
begin
  if p_tipo = 'tarea' then select restaurante_id into rid from bitacora_tareas where id = p_id and not quitada;
  elsif p_tipo = 'evento' then select restaurante_id into rid from bitacora_eventos where id = p_id;
  else raise exception 'Tipo no válido'; end if;
  if rid is null or not bitacora_permiso(rid, 'bitacora') then raise exception 'Ya no existe o no tienes permiso'; end if;
  if p_tipo = 'tarea' then
    update bitacora_tareas set hecha_at = case when p_hecha then now() end, hecha_por = case when p_hecha then quien end where id = p_id and (hecha_at is null) = p_hecha;
    select json_build_object('hecha_at', hecha_at, 'hecha_por', hecha_por) into r from bitacora_tareas where id = p_id;
  else
    update bitacora_eventos set hecha_at = case when p_hecha then now() end, hecha_por = case when p_hecha then quien end, inventario_id = null where id = p_id and (hecha_at is null) = p_hecha;
    select json_build_object('hecha_at', hecha_at, 'hecha_por', hecha_por) into r from bitacora_eventos where id = p_id;
  end if;
  return r;
end $$;

create or replace function public.bitacora_averia(p_id uuid, p_resuelta boolean, p_persona text default null, p_nota text default null, p_cita date default null)
returns void language plpgsql security definer set search_path = public as $$
declare n bitacora_notas;
begin
  select * into n from bitacora_notas where id = p_id and tipo = 'averia';
  if n.id is null or not bitacora_permiso(n.restaurante_id, 'bitacora') then raise exception 'Sin permiso'; end if;
  update bitacora_notas set resuelta_at = case when p_resuelta then now() end,
         resuelta_por = case when p_resuelta then coalesce(nullif(trim(coalesce(p_persona, '')), ''), nombre_usuario()) end,
         resuelta_nota = case when p_resuelta then nullif(trim(coalesce(p_nota, '')), '') end,
         cita = case when p_resuelta then cita else p_cita end
   where id = p_id;
end $$;

create or replace function public.bitacora_leer(p_relevo uuid, p_persona text default null)
returns void language plpgsql security definer set search_path = public as $$
declare rid uuid;
begin
  select restaurante_id into rid from bitacora_relevos where id = p_relevo;
  if rid is null or not bitacora_permiso(rid, 'bitacora') then raise exception 'Sin permiso'; end if;
  update bitacora_relevos set leido_at = now(), leido_por = coalesce(nullif(trim(coalesce(p_persona, '')), ''), nombre_usuario()) where id = p_relevo and leido_at is null;
end $$;

create or replace function public.bitacora_cerrar_turno(p_restaurante uuid, p_fecha date, p_turno text, p_persona text default null, p_nota text default null)
returns json language plpgsql security definer set search_path = public as $$
declare n int; dest uuid[]; quien text := coalesce(nullif(trim(coalesce(p_persona, '')), ''), nombre_usuario()); r bitacora_relevos;
begin
  if not bitacora_permiso(p_restaurante, 'bitacora') then raise exception 'No tienes permiso de bitácora'; end if;
  if p_fecha not between bitacora_hoy() - 1 and bitacora_hoy() then raise exception 'Solo se cierra el turno de hoy o de ayer'; end if;
  insert into bitacora_relevos (restaurante_id, fecha, turno, nota, cerrado_por) values (p_restaurante, p_fecha, p_turno, nullif(trim(coalesce(p_nota, '')), ''), quien)
  on conflict (restaurante_id, fecha, turno) do nothing returning * into r;
  if r.id is null then raise exception 'Este turno ya está cerrado'; end if;
  select count(*) into n from bitacora_tareas where restaurante_id = p_restaurante and fecha = p_fecha and turno = p_turno and hecha_at is null and not quitada;
  if n > 0 then
    dest := bitacora_gente(p_restaurante, true);
    if dest is not null then perform avisar_push(dest, 'Turno cerrado con ' || n || case when n = 1 then ' tarea' else ' tareas' end || ' sin hacer',
      bitacora_local(p_restaurante) || ' · ' || case p_turno when 'apertura' then 'Apertura' else 'Cierre' end || ' · ' || quien, 'relevo-' || r.id); end if;
  end if;
  return json_build_object('id', r.id, 'sin_hacer', n);
end $$;

create or replace function public.bitacora_avisos()
returns trigger language plpgsql security definer set search_path = public as $$
declare rn text := bitacora_local(new.restaurante_id); dest uuid[];
begin
  if tg_table_name = 'bitacora_tareas' then
    if new.plantilla_id is not null then return new; end if;
    dest := bitacora_gente(new.restaurante_id, false);
    if dest is not null then perform avisar_push(dest, 'Tarea nueva · ' || rn, new.texto || ' · ' || case new.turno when 'apertura' then 'Apertura' else 'Cierre' end || ' del ' || to_char(new.fecha, 'DD/MM'), 'tarea-' || new.restaurante_id); end if;
  elsif new.tipo = 'averia' then
    dest := bitacora_gente(new.restaurante_id, true);
    if dest is not null then perform avisar_push(dest, 'Avería · ' || rn, left(new.texto, 160), 'averia-' || new.id); end if;
  end if;
  return new;
end $$;

create or replace function public.bitacora_gente(p_restaurante uuid, p_gestion boolean)
returns uuid[] language sql security definer stable set search_path = public as $$
  select array_agg(distinct u) from (
    select a.user_id u from accesos a where a.restaurante_id = p_restaurante
       and case when p_gestion then a.tipo = 'supervisor' or (a.tipo = 'restaurante' and coalesce((a.permisos->>'bitacora_gestion')::boolean, false))
                else a.tipo = 'restaurante' and coalesce((a.permisos->>'bitacora')::boolean, false) end
    union select user_id from almacen_usuarios where almacen_id = p_restaurante and not p_gestion
    union select user_id from superadmins where p_gestion) s
   where u is distinct from auth.uid()
$$;

create or replace function public.bitacora_inventario()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if old.estado = 'cerrado' and new.estado <> 'cerrado' then
    update bitacora_eventos set hecha_at = null, hecha_por = null, inventario_id = null where inventario_id = new.id;
  elsif new.estado = 'cerrado' and old.estado <> 'cerrado' then
    -- El más cercano (3 días antes o después) por cada área que se ha contado; sin área = la ubicación completa
    update bitacora_eventos e set hecha_at = now(), hecha_por = coalesce(new.cerrado_por, '') || ' (inventario cerrado)', inventario_id = new.id
      from (select distinct on (coalesce(area, '')) id from bitacora_eventos
             where tipo = 'inventario' and ubicacion_id = new.ubicacion_id and hecha_at is null
               and fecha between new.fecha - 3 and new.fecha + 3 and (new.tipo = 'completo' or area = any(coalesce(new.areas, '{}')))
             order by coalesce(area, ''), abs(fecha - new.fecha), fecha) c
     where e.id = c.id;
  end if;
  return new;
end $$;

create or replace function public.puede_foto_merma(p_nombre text)
returns boolean language plpgsql security definer set search_path = public stable as $$
declare r uuid := split_part(p_nombre, '/', 1)::uuid;
begin return permiso(r, 'mermas') or bitacora_permiso(r, 'bitacora');
exception when others then return false; end $$;
