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
