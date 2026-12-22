-- =====================================================================
--  v23 · Bitácora (22/12/2026). Idempotente.
--  Turnos: apertura y cierre. El día de trabajo cambia a las 05:00 (un cierre de madrugada es del día anterior).
--  · bitacora_plantillas: tareas predeterminadas de cada turno; las pone el gerente y salen solas cada día.
--  · bitacora_tareas: las del día (de plantilla, sueltas o de un evento), con quién las hizo.
--  · bitacora_eventos: calendario del mes (auditoría, inventario…). Las tareas de un evento las crea el gerente.
--    Un evento de inventario se marca solo al cerrar el inventario de esa ubicación y área.
--  · bitacora_notas: lo que pasa en el turno; las averías quedan abiertas hasta que se resuelven.
--  · bitacora_relevos: cierre de turno y «Leído» del turno que entra.
--  Permisos: «bitacora» (usarla) y «bitacora_gestion» (gerente: plantillas, tareas y eventos). El supervisor tiene los dos.
-- =====================================================================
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
  end if;
  update auth.users set raw_user_meta_data = coalesce(raw_user_meta_data, '{}'::jsonb) || jsonb_build_object('tipo', p_tipo, 'maestro', false)
   where id = uid;
  perform recalcular_accesos(uid);
end $$;
revoke execute on function public.admin_guardar_accesos(uuid, text, uuid[], jsonb, text) from public, anon, authenticated;

create or replace function public.bitacora_hoy()
returns date language sql stable set search_path = public as $$ select ((now() at time zone 'Europe/Madrid') - interval '5 hours')::date $$;

create table if not exists public.bitacora_plantillas (
  id uuid primary key default gen_random_uuid(),
  restaurante_id uuid not null references public.restaurantes(id) on delete cascade,
  turno text not null check (turno in ('apertura', 'cierre')),
  texto text not null check (length(trim(texto)) between 1 and 200),
  dias int[] check (dias is null or (dias <@ array[1,2,3,4,5,6,7] and array_length(dias, 1) > 0)),   -- 1 = lunes; null = todos
  orden int not null default 0,
  activo boolean not null default true,
  creado timestamptz not null default now(),
  unique (id, restaurante_id)
);
create table if not exists public.bitacora_eventos (
  id uuid primary key default gen_random_uuid(),
  restaurante_id uuid not null references public.restaurantes(id) on delete cascade,
  fecha date not null, hora time,
  tipo text not null default 'otro' check (tipo in ('inventario', 'auditoria', 'mantenimiento', 'formacion', 'otro')),
  titulo text not null check (length(trim(titulo)) between 1 and 200),
  nota text, serie uuid,
  ubicacion_id uuid references public.ubicaciones(id) on delete set null, area text,   -- inventario que lo marca solo
  hecha_at timestamptz, hecha_por text,
  inventario_id uuid references public.inventarios(id) on delete set null,
  creado timestamptz not null default now(), creado_por text default public.nombre_usuario(),
  unique (id, restaurante_id)
);
create index if not exists bitacora_eventos_idx on public.bitacora_eventos (restaurante_id, fecha);
create table if not exists public.bitacora_tareas (
  id uuid primary key default gen_random_uuid(),
  restaurante_id uuid not null references public.restaurantes(id) on delete cascade,
  fecha date not null,
  turno text not null check (turno in ('apertura', 'cierre')),
  texto text not null check (length(trim(texto)) between 1 and 200),
  persona text, prioridad boolean not null default false, orden int not null default 1000,
  plantilla_id uuid, evento_id uuid,
  hecha_at timestamptz, hecha_por text,
  quitada boolean not null default false,
  creado timestamptz not null default now(), creado_por text default public.nombre_usuario(),
  unique (plantilla_id, fecha),
  foreign key (plantilla_id, restaurante_id) references public.bitacora_plantillas (id, restaurante_id) on delete cascade,
  foreign key (evento_id, restaurante_id) references public.bitacora_eventos (id, restaurante_id) on delete cascade
);
create index if not exists bitacora_tareas_idx on public.bitacora_tareas (restaurante_id, fecha);
create index if not exists bitacora_tareas_evento_idx on public.bitacora_tareas (evento_id);
create table if not exists public.bitacora_notas (
  id uuid primary key default gen_random_uuid(),
  restaurante_id uuid not null references public.restaurantes(id) on delete cascade,
  fecha date not null default public.bitacora_hoy(),
  turno text not null check (turno in ('apertura', 'cierre')),
  tipo text not null default 'otro' check (tipo in ('averia', 'personal', 'proveedor', 'cliente', 'limpieza', 'otro')),
  texto text not null check (length(trim(texto)) between 1 and 2000),
  foto_url text, persona text, cita date,
  resuelta_at timestamptz, resuelta_por text, resuelta_nota text,
  creado timestamptz not null default now(), creado_por text default public.nombre_usuario()
);
create index if not exists bitacora_notas_idx on public.bitacora_notas (restaurante_id, fecha);
create index if not exists bitacora_averias_idx on public.bitacora_notas (restaurante_id) where tipo = 'averia' and resuelta_at is null;
create table if not exists public.bitacora_relevos (
  id uuid primary key default gen_random_uuid(),
  restaurante_id uuid not null references public.restaurantes(id) on delete cascade,
  fecha date not null, turno text not null check (turno in ('apertura', 'cierre')),
  nota text, cerrado_at timestamptz not null default now(), cerrado_por text,
  leido_at timestamptz, leido_por text,
  unique (restaurante_id, fecha, turno)
);

-- ---------- Quién ve y quién cambia ----------
do $$ declare t text; p text; begin
  foreach t in array array['bitacora_plantillas', 'bitacora_eventos', 'bitacora_tareas', 'bitacora_notas', 'bitacora_relevos'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
    execute format('grant select on public.%I to authenticated', t);
    foreach p in array array['leer', 'crear', 'modificar', 'quitar'] loop execute format('drop policy if exists %I on public.%I', p, t); end loop;
    execute format('create policy "leer" on public.%I for select to authenticated using (public.permiso(restaurante_id, ''bitacora''))', t);
  end loop;
  foreach t in array array['bitacora_plantillas', 'bitacora_eventos', 'bitacora_tareas'] loop
    execute format('grant insert, update on public.%I to authenticated', t);
    execute format('create policy "crear" on public.%I for insert to authenticated with check (public.permiso(restaurante_id, ''bitacora_gestion''))', t);
    execute format('create policy "modificar" on public.%I for update to authenticated using (public.permiso(restaurante_id, ''bitacora_gestion'')) with check (public.permiso(restaurante_id, ''bitacora_gestion''))', t);
  end loop;
end $$;
grant delete on public.bitacora_eventos, public.bitacora_notas to authenticated;
grant insert on public.bitacora_notas to authenticated;
create policy "quitar" on public.bitacora_eventos for delete to authenticated using (public.permiso(restaurante_id, 'bitacora_gestion'));
create policy "crear" on public.bitacora_notas for insert to authenticated with check (public.permiso(restaurante_id, 'bitacora') and creado_por = public.nombre_usuario() and resuelta_at is null);
-- Una nota la quita el gerente, o quien la escribió ese mismo día
create policy "quitar" on public.bitacora_notas for delete to authenticated
  using (public.permiso(restaurante_id, 'bitacora_gestion') or (public.permiso(restaurante_id, 'bitacora') and creado_por = public.nombre_usuario() and fecha = public.bitacora_hoy()));

-- ---------- Tareas que salen solas ----------
create or replace function public.bitacora_generar(p_restaurante uuid)
returns void language sql security definer set search_path = public as $$
  -- También los días en que nadie abrió la app (hasta 7), para que se vea lo que quedó sin hacer
  insert into bitacora_tareas (restaurante_id, fecha, turno, texto, orden, plantilla_id, creado_por)
  select p.restaurante_id, d::date, p.turno, p.texto, p.orden, p.id, 'Automático'
    from bitacora_plantillas p,
         generate_series(greatest(bitacora_hoy() - 7, ((p.creado at time zone 'Europe/Madrid') - interval '5 hours')::date), bitacora_hoy(), interval '1 day') d
   where p.restaurante_id = p_restaurante and p.activo and (p.dias is null or extract(isodow from d)::int = any(p.dias))
  on conflict (plantilla_id, fecha) do nothing
$$;
revoke execute on function public.bitacora_generar(uuid) from public, anon, authenticated;

-- Al cambiar una predeterminada, lo de hoy que no está hecho se pone al día
create or replace function public.bitacora_plantilla_cambia()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  delete from bitacora_tareas where plantilla_id = new.id and fecha = bitacora_hoy() and hecha_at is null and not quitada
     and (not new.activo or not (new.dias is null or extract(isodow from bitacora_hoy())::int = any(new.dias)));
  update bitacora_tareas set texto = new.texto, turno = new.turno, orden = new.orden where plantilla_id = new.id and fecha = bitacora_hoy() and hecha_at is null;
  return new;
end $$;
revoke execute on function public.bitacora_plantilla_cambia() from public, anon, authenticated;
drop trigger if exists bitacora_plantilla_cambia on public.bitacora_plantillas;
create trigger bitacora_plantilla_cambia after update on public.bitacora_plantillas for each row execute function public.bitacora_plantilla_cambia();

-- Todo lo que enseña la pantalla Turno
create or replace function public.bitacora_dia(p_restaurante uuid, p_fecha date default null)
returns json language plpgsql security definer set search_path = public as $$
declare f date := coalesce(p_fecha, bitacora_hoy());
begin
  if not permiso(p_restaurante, 'bitacora') then raise exception 'No tienes permiso de bitácora'; end if;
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
  if rid is null or not permiso(rid, 'bitacora') then raise exception 'Ya no existe o no tienes permiso'; end if;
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
  if n.id is null or not permiso(n.restaurante_id, 'bitacora') then raise exception 'Sin permiso'; end if;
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
  if rid is null or not permiso(rid, 'bitacora') then raise exception 'Sin permiso'; end if;
  update bitacora_relevos set leido_at = now(), leido_por = coalesce(nullif(trim(coalesce(p_persona, '')), ''), nombre_usuario()) where id = p_relevo and leido_at is null;
end $$;

-- ---------- Avisos ----------
create or replace function public.bitacora_gente(p_restaurante uuid, p_gestion boolean)
returns uuid[] language sql security definer stable set search_path = public as $$
  select array_agg(distinct u) from (
    select a.user_id u from accesos a where a.restaurante_id = p_restaurante
       and case when p_gestion then a.tipo = 'supervisor' or (a.tipo = 'restaurante' and coalesce((a.permisos->>'bitacora_gestion')::boolean, false))
                else a.tipo = 'restaurante' and coalesce((a.permisos->>'bitacora')::boolean, false) end
    union select user_id from superadmins where p_gestion) s
   where u is distinct from auth.uid()
$$;
revoke execute on function public.bitacora_gente(uuid, boolean) from public, anon, authenticated;

create or replace function public.bitacora_avisos()
returns trigger language plpgsql security definer set search_path = public as $$
declare rn text := (select nombre from restaurantes where id = new.restaurante_id); dest uuid[];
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
revoke execute on function public.bitacora_avisos() from public, anon, authenticated;
drop trigger if exists bitacora_avisos on public.bitacora_tareas;
create trigger bitacora_avisos after insert on public.bitacora_tareas for each row execute function public.bitacora_avisos();
drop trigger if exists bitacora_avisos on public.bitacora_notas;
create trigger bitacora_avisos after insert on public.bitacora_notas for each row execute function public.bitacora_avisos();

-- Cerrar el turno: queda para que lo lea el siguiente; si hay tareas sin hacer, avisa al gerente
create or replace function public.bitacora_cerrar_turno(p_restaurante uuid, p_fecha date, p_turno text, p_persona text default null, p_nota text default null)
returns json language plpgsql security definer set search_path = public as $$
declare n int; dest uuid[]; quien text := coalesce(nullif(trim(coalesce(p_persona, '')), ''), nombre_usuario()); r bitacora_relevos;
begin
  if not permiso(p_restaurante, 'bitacora') then raise exception 'No tienes permiso de bitácora'; end if;
  if p_fecha not between bitacora_hoy() - 1 and bitacora_hoy() then raise exception 'Solo se cierra el turno de hoy o de ayer'; end if;
  insert into bitacora_relevos (restaurante_id, fecha, turno, nota, cerrado_por) values (p_restaurante, p_fecha, p_turno, nullif(trim(coalesce(p_nota, '')), ''), quien)
  on conflict (restaurante_id, fecha, turno) do nothing returning * into r;
  if r.id is null then raise exception 'Este turno ya está cerrado'; end if;
  select count(*) into n from bitacora_tareas where restaurante_id = p_restaurante and fecha = p_fecha and turno = p_turno and hecha_at is null and not quitada;
  if n > 0 then
    dest := bitacora_gente(p_restaurante, true);
    if dest is not null then perform avisar_push(dest, 'Turno cerrado con ' || n || case when n = 1 then ' tarea' else ' tareas' end || ' sin hacer',
      (select nombre from restaurantes where id = p_restaurante) || ' · ' || case p_turno when 'apertura' then 'Apertura' else 'Cierre' end || ' · ' || quien, 'relevo-' || r.id); end if;
  end if;
  return json_build_object('id', r.id, 'sin_hacer', n);
end $$;

-- ---------- El inventario cerrado marca su evento ----------
create or replace function public.bitacora_inventario()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if old.estado = 'cerrado' and new.estado <> 'cerrado' then
    update bitacora_eventos set hecha_at = null, hecha_por = null, inventario_id = null where inventario_id = new.id;
  elsif new.estado = 'cerrado' and old.estado <> 'cerrado' then
    -- El más cercano (3 días antes o después) por cada área que se ha contado; sin área = la ubicación completa
    update bitacora_eventos e set hecha_at = now(), hecha_por = coalesce(new.cerrado_por, '') || ' (inventario cerrado)', inventario_id = new.id
      from (select distinct on (coalesce(area, '')) id from bitacora_eventos
             where restaurante_id = new.restaurante_id and tipo = 'inventario' and ubicacion_id = new.ubicacion_id and hecha_at is null
               and fecha between new.fecha - 3 and new.fecha + 3 and (new.tipo = 'completo' or area = any(coalesce(new.areas, '{}')))
             order by coalesce(area, ''), abs(fecha - new.fecha), fecha) c
     where e.id = c.id;
  end if;
  return new;
end $$;
revoke execute on function public.bitacora_inventario() from public, anon, authenticated;
drop trigger if exists bitacora_inventario on public.inventarios;
create trigger bitacora_inventario after update of estado on public.inventarios for each row execute function public.bitacora_inventario();

-- Fotos: las de la bitácora van al mismo sitio que las de mermas
create or replace function public.puede_foto_merma(p_nombre text)
returns boolean language plpgsql security definer set search_path = public stable as $$
declare r uuid := split_part(p_nombre, '/', 1)::uuid;
begin return permiso(r, 'mermas') or permiso(r, 'bitacora');
exception when others then return false; end $$;
revoke execute on function public.puede_foto_merma(text) from public, anon;
grant execute on function public.puede_foto_merma(text) to authenticated;

do $$ declare f text; t text; begin
  foreach f in array array['bitacora_dia(uuid, date)', 'bitacora_marcar(text, uuid, boolean, text)', 'bitacora_averia(uuid, boolean, text, text, date)', 'bitacora_leer(uuid, text)',
    'bitacora_cerrar_turno(uuid, date, text, text, text)', 'bitacora_hoy()'] loop
    execute format('revoke execute on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
  foreach t in array array['bitacora_tareas', 'bitacora_notas', 'bitacora_eventos', 'bitacora_relevos'] loop
    begin execute format('alter publication supabase_realtime add table public.%I', t); exception when duplicate_object or undefined_object then null; end;
  end loop;
end $$;
