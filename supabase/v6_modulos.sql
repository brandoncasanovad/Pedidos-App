-- ============================================================
-- v6 · Plataforma con tres módulos: Pedidos, Mermas e Inventarios
--   1. Permisos por módulo (mermas, inventarios) para usuarios de restaurante
--   2. Catálogo maestro único (articulos) enlazado desde productos
--   3. Inventarios: ubicaciones físicas, recuento en directo, estados y exportación
--   4. Mermas: registro con motivo, foto opcional, anulación y exportación
-- Principio: nada se borra; se anula y queda quién y cuándo.
-- ============================================================

-- =====================================================================
-- 1. Permisos por módulo
-- =====================================================================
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
             'caducidades',  coalesce((p_permisos->>'caducidades')::boolean, false),
             'informes',     coalesce((p_permisos->>'informes')::boolean, false),
             'mermas',       coalesce((p_permisos->>'mermas')::boolean, false),
             'inventarios',  coalesce((p_permisos->>'inventarios')::boolean, false))
         else '{}'::jsonb end
    from unnest(p_restaurantes) r;
  update auth.users set raw_user_meta_data = coalesce(raw_user_meta_data, '{}'::jsonb) || jsonb_build_object('tipo', p_tipo, 'maestro', false)
   where id = uid;
end $$;
revoke execute on function public.admin_guardar_accesos(uuid, text, uuid[], jsonb) from public, anon, authenticated;

-- ¿La cuenta pertenece a la plataforma? (maestro, usuario con acceso o dueño de un restaurante)
create or replace function public.es_de_la_plataforma()
returns boolean language sql security definer set search_path = public stable as $$
  select es_superadmin()
      or exists (select 1 from accesos where user_id = auth.uid())
      or exists (select 1 from restaurantes where owner_id = auth.uid());
$$;

-- Centro SAP del restaurante (se exporta en mermas e inventarios)
alter table public.restaurantes add column if not exists centro_sap text;
create or replace function public.restaurante_centro(p_restaurante uuid, p_centro text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not (permiso(p_restaurante, 'personalizar') or permiso(p_restaurante, 'catalogo')) then raise exception 'Sin permiso'; end if;
  update restaurantes set centro_sap = nullif(trim(coalesce(p_centro, '')), '') where id = p_restaurante;
end $$;

-- =====================================================================
-- 2. Catálogo maestro único
-- =====================================================================
create table if not exists public.articulos (
  id             uuid primary key default gen_random_uuid(),
  nombre         text not null,
  id_sap         text,
  codigo         text,
  codigo_barras  text,
  unidad         text not null default 'ud',
  -- formatos con equivalencia en la unidad base: [{"nombre":"Caja","factor":12}]
  formatos       jsonb not null default '[]'::jsonb,
  categoria      text,
  activo         boolean not null default true,
  creado         timestamptz not null default now(),
  actualizado    timestamptz,
  actualizado_por text
);
create unique index if not exists articulos_nombre_uq on public.articulos (lower(trim(nombre))) where activo;
create unique index if not exists articulos_sap_uq on public.articulos (id_sap) where id_sap is not null and activo;
create index if not exists articulos_barras_idx on public.articulos (codigo_barras) where codigo_barras is not null;

alter table public.productos add column if not exists articulo_id uuid references public.articulos(id) on delete set null;
create index if not exists productos_articulo_idx on public.productos (articulo_id);

-- Busca el artículo por ID SAP o por nombre; si no existe, lo crea.
-- Completa los datos vacíos del artículo con los que lleguen.
create or replace function public.articulo_de(p_nombre text, p_unidad text default null, p_id_sap text default null, p_codigo text default null, p_formatos jsonb default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare aid uuid; nom text := trim(coalesce(p_nombre, '')); sap text := nullif(trim(coalesce(p_id_sap, '')), '');
begin
  if nom = '' and sap is null then return null; end if;
  if sap is not null then select id into aid from articulos where activo and id_sap = sap; end if;
  if aid is null and nom <> '' then select id into aid from articulos where activo and lower(trim(nombre)) = lower(nom); end if;
  if aid is null then
    insert into articulos (nombre, unidad, id_sap, codigo, formatos)
    values (coalesce(nullif(nom, ''), sap), coalesce(nullif(trim(coalesce(p_unidad, '')), ''), 'ud'), sap,
            nullif(trim(coalesce(p_codigo, '')), ''), coalesce(p_formatos, '[]'::jsonb))
    returning id into aid;
  else
    update articulos set
      id_sap  = coalesce(id_sap, sap),
      codigo  = coalesce(codigo, nullif(trim(coalesce(p_codigo, '')), '')),
      formatos = case when formatos = '[]'::jsonb and p_formatos is not null then p_formatos else formatos end
     where id = aid;
  end if;
  return aid;
end $$;
revoke execute on function public.articulo_de(text, text, text, text, jsonb) from public, anon, authenticated;

-- Formatos de pedidos (["Caja","Unidad"]) → formatos del maestro sin equivalencia todavía
create or replace function public.formatos_a_maestro(p jsonb)
returns jsonb language sql immutable as $$
  select coalesce(jsonb_agg(jsonb_build_object('nombre', f, 'factor', null)), '[]'::jsonb)
    from jsonb_array_elements_text(case when jsonb_typeof(p) = 'array' then p else '[]'::jsonb end) f;
$$;

-- Cada producto de pedidos queda enlazado a su artículo del maestro
create or replace function public.producto_articulo()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.articulo_id is null or (tg_op = 'UPDATE' and lower(trim(new.nombre)) <> lower(trim(old.nombre))) then
    new.articulo_id := articulo_de(new.nombre, new.unidad, null, null, formatos_a_maestro(to_jsonb(new.formatos)));
  end if;
  return new;
end $$;
drop trigger if exists producto_articulo on public.productos;
create trigger producto_articulo before insert or update of nombre, articulo_id on public.productos
  for each row execute function public.producto_articulo();

-- Enlazar lo que ya existe
update public.productos set articulo_id = public.articulo_de(nombre, unidad, null, null, public.formatos_a_maestro(to_jsonb(formatos)))
 where articulo_id is null;

alter table public.articulos enable row level security;
revoke all on public.articulos from anon;
grant select on public.articulos to authenticated;
drop policy if exists "leer" on public.articulos;
create policy "leer" on public.articulos for select to authenticated using (public.es_de_la_plataforma());

-- Guardar un artículo (solo maestro)
create or replace function public.articulo_guardar(p jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare aid uuid := nullif(p->>'id', '')::uuid;
begin
  if not es_superadmin() then raise exception 'Solo el maestro edita el catálogo maestro'; end if;
  if coalesce(trim(p->>'nombre'), '') = '' then raise exception 'El artículo necesita nombre'; end if;
  if aid is null then
    insert into articulos (nombre, id_sap, codigo, codigo_barras, unidad, formatos, categoria, actualizado, actualizado_por)
    values (trim(p->>'nombre'), nullif(trim(p->>'id_sap'), ''), nullif(trim(p->>'codigo'), ''), nullif(trim(p->>'codigo_barras'), ''),
            coalesce(nullif(trim(p->>'unidad'), ''), 'ud'), coalesce(p->'formatos', '[]'::jsonb), nullif(trim(p->>'categoria'), ''), now(), nombre_usuario())
    returning id into aid;
  else
    update articulos set
      nombre = trim(p->>'nombre'), id_sap = nullif(trim(p->>'id_sap'), ''), codigo = nullif(trim(p->>'codigo'), ''),
      codigo_barras = nullif(trim(p->>'codigo_barras'), ''), unidad = coalesce(nullif(trim(p->>'unidad'), ''), 'ud'),
      formatos = coalesce(p->'formatos', formatos), categoria = nullif(trim(p->>'categoria'), ''),
      activo = coalesce((p->>'activo')::boolean, activo), actualizado = now(), actualizado_por = nombre_usuario()
     where id = aid;
  end if;
  return aid;
exception when unique_violation then
  raise exception 'Ya existe otro artículo con ese nombre o ese ID SAP';
end $$;

-- Importar el catálogo maestro desde Excel (solo maestro).
-- Cada fila: {nombre, id_sap, codigo, codigo_barras, unidad, formatos:[{nombre,factor}], categoria}
-- Si el artículo existe (por ID SAP o nombre) se actualiza con lo que venga relleno.
create or replace function public.articulos_importar(p_filas jsonb)
returns json language plpgsql security definer set search_path = public as $$
declare f jsonb; aid uuid; sap_actual text; nuevos int := 0; act int := 0;
begin
  if not es_superadmin() then raise exception 'Solo el maestro importa el catálogo maestro'; end if;
  for f in select * from jsonb_array_elements(p_filas) loop
    continue when coalesce(trim(f->>'nombre'), '') = '' and coalesce(trim(f->>'id_sap'), '') = '';
    aid := null; sap_actual := null;
    if nullif(trim(f->>'id_sap'), '') is not null then select id into aid from articulos where activo and id_sap = trim(f->>'id_sap'); end if;
    if aid is null and nullif(trim(f->>'nombre'), '') is not null then
      select id, id_sap into aid, sap_actual from articulos where activo and lower(trim(nombre)) = lower(trim(f->>'nombre'));
      if sap_actual is not null and nullif(trim(f->>'id_sap'), '') is not null and sap_actual <> trim(f->>'id_sap') then
        raise exception 'El artículo «%» ya tiene el ID SAP % y en el Excel viene %', trim(f->>'nombre'), sap_actual, trim(f->>'id_sap');
      end if;
    end if;
    if aid is null then
      insert into articulos (nombre, id_sap, codigo, codigo_barras, unidad, formatos, categoria, actualizado, actualizado_por)
      values (coalesce(nullif(trim(f->>'nombre'), ''), trim(f->>'id_sap')), nullif(trim(f->>'id_sap'), ''), nullif(trim(f->>'codigo'), ''),
              nullif(trim(f->>'codigo_barras'), ''), coalesce(nullif(trim(f->>'unidad'), ''), 'ud'),
              coalesce(f->'formatos', '[]'::jsonb), nullif(trim(f->>'categoria'), ''), now(), nombre_usuario());
      nuevos := nuevos + 1;
    else
      update articulos set
        nombre        = coalesce(nullif(trim(f->>'nombre'), ''), nombre),
        id_sap        = coalesce(nullif(trim(f->>'id_sap'), ''), id_sap),
        codigo        = coalesce(nullif(trim(f->>'codigo'), ''), codigo),
        codigo_barras = coalesce(nullif(trim(f->>'codigo_barras'), ''), codigo_barras),
        unidad        = coalesce(nullif(trim(f->>'unidad'), ''), unidad),
        formatos      = case when jsonb_array_length(coalesce(f->'formatos', '[]'::jsonb)) > 0 then f->'formatos' else formatos end,
        categoria     = coalesce(nullif(trim(f->>'categoria'), ''), categoria),
        actualizado = now(), actualizado_por = nombre_usuario()
       where id = aid;
      act := act + 1;
    end if;
  end loop;
  return json_build_object('nuevos', nuevos, 'actualizados', act);
exception when unique_violation then
  raise exception 'Hay nombres o ID SAP repetidos en el Excel o que chocan con otro artículo';
end $$;

-- =====================================================================
-- 3. Inventarios
-- =====================================================================
-- Ubicaciones físicas donde se cuenta (Almacén, Barra, Cámara…) y su surtido
create table if not exists public.ubicaciones (
  id             uuid primary key default gen_random_uuid(),
  restaurante_id uuid not null references public.restaurantes(id) on delete cascade,
  nombre         text not null,
  centro_sap     text,
  orden          integer not null default 0,
  activo         boolean not null default true,
  creado         timestamptz not null default now()
);
create unique index if not exists ubicaciones_nombre_uq on public.ubicaciones (restaurante_id, lower(trim(nombre))) where activo;

create table if not exists public.ubicacion_articulos (
  id          uuid primary key default gen_random_uuid(),
  ubicacion_id uuid not null references public.ubicaciones(id) on delete cascade,
  articulo_id  uuid not null references public.articulos(id) on delete cascade,
  area         text not null default 'General',
  orden        integer not null default 0,
  unique (ubicacion_id, articulo_id)
);

create table if not exists public.inventarios (
  id               uuid primary key default gen_random_uuid(),
  restaurante_id   uuid not null references public.restaurantes(id) on delete cascade,
  ubicacion_id     uuid not null references public.ubicaciones(id),
  ubicacion_nombre text,
  centro_sap       text,
  fecha            date not null default (now() at time zone 'Europe/Madrid')::date,
  tipo             text not null default 'completo' check (tipo in ('completo', 'parcial')),
  areas            text[],
  estado           text not null default 'abierto' check (estado in ('abierto', 'revision', 'cerrado', 'anulado')),
  nota             text,
  creado           timestamptz not null default now(),
  creado_por       text,
  revision_at      timestamptz, revision_por text,
  cerrado_at       timestamptz, cerrado_por  text,
  reabierto_at     timestamptz, reabierto_por text,
  anulado_at       timestamptz, anulado_por  text,
  exportado_at     timestamptz, exportado_por text
);
create unique index if not exists inventarios_abierto_uq on public.inventarios (ubicacion_id) where estado in ('abierto', 'revision');
create index if not exists inventarios_rest_idx on public.inventarios (restaurante_id, fecha desc);

create table if not exists public.inventario_lineas (
  id            uuid primary key default gen_random_uuid(),
  inventario_id uuid not null references public.inventarios(id) on delete cascade,
  articulo_id   uuid not null references public.articulos(id),
  nombre        text not null,
  id_sap        text,
  codigo        text,
  area          text,
  unidad        text,
  cantidad      numeric not null default 0 check (cantidad >= 0),
  formato       text,
  factor        numeric,
  sin_stock     boolean not null default false,
  actualizado   timestamptz not null default now(),
  actualizado_por text,
  unique (inventario_id, articulo_id)
);

-- Abrir (o continuar) el inventario de una ubicación
create or replace function public.inventario_abrir(p_ubicacion uuid, p_tipo text default 'completo', p_areas text[] default null)
returns uuid language plpgsql security definer set search_path = public as $$
declare u ubicaciones; iid uuid;
begin
  select * into u from ubicaciones where id = p_ubicacion and activo;
  if not found then raise exception 'Ubicación no encontrada'; end if;
  if not permiso(u.restaurante_id, 'inventarios') then raise exception 'No tienes permiso de inventarios'; end if;
  select id into iid from inventarios where ubicacion_id = p_ubicacion and estado in ('abierto', 'revision');
  if iid is not null then return iid; end if;
  insert into inventarios (restaurante_id, ubicacion_id, ubicacion_nombre, centro_sap, tipo, areas, creado_por)
  select u.restaurante_id, u.id, u.nombre, coalesce(u.centro_sap, r.centro_sap),
         case when p_tipo = 'parcial' then 'parcial' else 'completo' end,
         case when p_tipo = 'parcial' then p_areas end, nombre_usuario()
    from restaurantes r where r.id = u.restaurante_id
  returning id into iid;
  return iid;
end $$;

-- Apuntar el recuento de un artículo (null = quitarlo del recuento)
drop function if exists public.inventario_contar(uuid, uuid, numeric, text, numeric, boolean, text);   -- v12 añade p_persona
create or replace function public.inventario_contar(p_inventario uuid, p_articulo uuid, p_cantidad numeric, p_formato text default null, p_factor numeric default null, p_sin_stock boolean default false)
returns void language plpgsql security definer set search_path = public as $$
declare i inventarios; a articulos; ar text;
begin
  select * into i from inventarios where id = p_inventario;
  if not found or not permiso(i.restaurante_id, 'inventarios') then raise exception 'Sin permiso'; end if;
  if i.estado not in ('abierto', 'revision') then raise exception 'Este inventario está %: ya no se puede cambiar', i.estado; end if;
  if p_cantidad is null and not coalesce(p_sin_stock, false) then
    delete from inventario_lineas where inventario_id = p_inventario and articulo_id = p_articulo;
    return;
  end if;
  select * into a from articulos where id = p_articulo;
  select area into ar from ubicacion_articulos where ubicacion_id = i.ubicacion_id and articulo_id = p_articulo;
  insert into inventario_lineas (inventario_id, articulo_id, nombre, id_sap, codigo, area, unidad, cantidad, formato, factor, sin_stock, actualizado, actualizado_por)
  values (p_inventario, p_articulo, a.nombre, a.id_sap, a.codigo, coalesce(ar, 'Sin área'), a.unidad,
          case when coalesce(p_sin_stock, false) then 0 else greatest(coalesce(p_cantidad, 0), 0) end,
          coalesce(nullif(trim(coalesce(p_formato, '')), ''), a.unidad), p_factor, coalesce(p_sin_stock, false), now(), nombre_usuario())
  on conflict (inventario_id, articulo_id) do update set
    cantidad = excluded.cantidad, formato = excluded.formato, factor = excluded.factor, sin_stock = excluded.sin_stock,
    nombre = excluded.nombre, id_sap = excluded.id_sap, codigo = excluded.codigo, area = excluded.area, unidad = excluded.unidad,
    actualizado = now(), actualizado_por = excluded.actualizado_por;
end $$;

-- Cambiar de estado: abierto ⇄ revision → cerrado · reabrir · anular
create or replace function public.inventario_estado(p_inventario uuid, p_estado text)
returns void language plpgsql security definer set search_path = public as $$
declare i inventarios; quien text := nombre_usuario();
begin
  select * into i from inventarios where id = p_inventario for update;
  if not found or not permiso(i.restaurante_id, 'inventarios') then raise exception 'Sin permiso'; end if;
  if p_estado = 'revision' and i.estado = 'abierto' then
    update inventarios set estado = 'revision', revision_at = now(), revision_por = quien where id = p_inventario;
  elsif p_estado = 'abierto' and i.estado = 'revision' then
    update inventarios set estado = 'abierto' where id = p_inventario;
  elsif p_estado = 'cerrado' and i.estado in ('abierto', 'revision') then
    if not exists (select 1 from inventario_lineas where inventario_id = p_inventario) then raise exception 'No hay nada contado'; end if;
    update inventarios set estado = 'cerrado', cerrado_at = now(), cerrado_por = quien where id = p_inventario;
  elsif p_estado = 'abierto' and i.estado = 'cerrado' then
    if not (permiso(i.restaurante_id, 'catalogo') or es_superadmin()) then raise exception 'Solo un responsable puede reabrir un inventario cerrado'; end if;
    if exists (select 1 from inventarios where ubicacion_id = i.ubicacion_id and estado in ('abierto', 'revision')) then
      raise exception 'Ya hay otro inventario abierto en esta ubicación';
    end if;
    update inventarios set estado = 'abierto', reabierto_at = now(), reabierto_por = quien, cerrado_at = null, cerrado_por = null where id = p_inventario;
  elsif p_estado = 'anulado' and i.estado <> 'anulado' then
    if i.estado = 'cerrado' and not (permiso(i.restaurante_id, 'catalogo') or es_superadmin()) then
      raise exception 'Solo un responsable puede anular un inventario cerrado';
    end if;
    update inventarios set estado = 'anulado', anulado_at = now(), anulado_por = quien where id = p_inventario;
  else
    raise exception 'No se puede pasar de % a %', i.estado, p_estado;
  end if;
end $$;

create or replace function public.inventario_exportado(p_inventario uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  update inventarios set exportado_at = now(), exportado_por = nombre_usuario()
   where id = p_inventario and permiso(restaurante_id, 'inventarios');
end $$;

-- Importar el surtido de una ubicación desde Excel.
-- Cada fila: {nombre, area, id_sap, codigo, unidad, formatos:[{nombre,factor}]}
create or replace function public.ubicacion_importar(p_ubicacion uuid, p_filas jsonb, p_reemplazar boolean default false)
returns integer language plpgsql security definer set search_path = public as $$
declare u ubicaciones; f jsonb; aid uuid; n int := 0; ids uuid[] := '{}'; ord int := 0;
begin
  select * into u from ubicaciones where id = p_ubicacion and activo;
  if not found or not permiso(u.restaurante_id, 'catalogo') then raise exception 'Sin permiso para esta ubicación'; end if;
  for f in select * from jsonb_array_elements(p_filas) loop
    aid := articulo_de(f->>'nombre', f->>'unidad', f->>'id_sap', f->>'codigo', nullif(f->'formatos', '[]'::jsonb));
    continue when aid is null;
    ord := ord + 1;
    insert into ubicacion_articulos (ubicacion_id, articulo_id, area, orden)
    values (p_ubicacion, aid, coalesce(nullif(trim(f->>'area'), ''), 'General'), ord)
    on conflict (ubicacion_id, articulo_id) do update set area = excluded.area, orden = excluded.orden;
    ids := ids || aid; n := n + 1;
  end loop;
  if p_reemplazar then
    delete from ubicacion_articulos where ubicacion_id = p_ubicacion and not (articulo_id = any(ids));
  end if;
  return n;
end $$;

-- Añadir un artículo a una ubicación a mano
create or replace function public.ubicacion_anadir(p_ubicacion uuid, p_nombre text, p_area text)
returns uuid language plpgsql security definer set search_path = public as $$
declare u ubicaciones; aid uuid;
begin
  select * into u from ubicaciones where id = p_ubicacion and activo;
  if not found or not permiso(u.restaurante_id, 'catalogo') then raise exception 'Sin permiso para esta ubicación'; end if;
  aid := articulo_de(p_nombre);
  if aid is null then raise exception 'Escribe el artículo'; end if;
  insert into ubicacion_articulos (ubicacion_id, articulo_id, area, orden)
  values (p_ubicacion, aid, coalesce(nullif(trim(p_area), ''), 'General'),
          coalesce((select max(orden) + 1 from ubicacion_articulos where ubicacion_id = p_ubicacion), 1))
  on conflict (ubicacion_id, articulo_id) do update set area = excluded.area;
  return aid;
end $$;

-- Permisos de Inventarios
alter table public.ubicaciones enable row level security;
alter table public.ubicacion_articulos enable row level security;
alter table public.inventarios enable row level security;
alter table public.inventario_lineas enable row level security;
revoke all on public.ubicaciones, public.ubicacion_articulos, public.inventarios, public.inventario_lineas from anon;
grant select, insert, update on public.ubicaciones to authenticated;
grant select, update, delete on public.ubicacion_articulos to authenticated;
grant select on public.inventarios, public.inventario_lineas to authenticated;
do $$
declare t text; pol text;
begin
  foreach t in array array['ubicaciones', 'ubicacion_articulos', 'inventarios', 'inventario_lineas'] loop
    for pol in select policyname from pg_policies where schemaname = 'public' and tablename = t loop
      execute format('drop policy if exists %I on public.%I', pol, t);
    end loop;
  end loop;
  create policy "leer" on public.ubicaciones for select to authenticated
    using (public.permiso(restaurante_id, 'inventarios') or public.permiso(restaurante_id, 'catalogo'));
  create policy "crear" on public.ubicaciones for insert to authenticated with check (public.permiso(restaurante_id, 'catalogo'));
  create policy "modificar" on public.ubicaciones for update to authenticated
    using (public.permiso(restaurante_id, 'catalogo')) with check (public.permiso(restaurante_id, 'catalogo'));
  create policy "leer" on public.ubicacion_articulos for select to authenticated
    using (exists (select 1 from public.ubicaciones u where u.id = ubicacion_id and (public.permiso(u.restaurante_id, 'inventarios') or public.permiso(u.restaurante_id, 'catalogo'))));
  create policy "modificar" on public.ubicacion_articulos for update to authenticated
    using (exists (select 1 from public.ubicaciones u where u.id = ubicacion_id and public.permiso(u.restaurante_id, 'catalogo')));
  create policy "quitar" on public.ubicacion_articulos for delete to authenticated
    using (exists (select 1 from public.ubicaciones u where u.id = ubicacion_id and public.permiso(u.restaurante_id, 'catalogo')));
  create policy "leer" on public.inventarios for select to authenticated using (public.permiso(restaurante_id, 'inventarios'));
  create policy "leer" on public.inventario_lineas for select to authenticated
    using (exists (select 1 from public.inventarios i where i.id = inventario_id and public.permiso(i.restaurante_id, 'inventarios')));
end $$;

-- =====================================================================
-- 4. Mermas
-- =====================================================================
create table if not exists public.mermas (
  id             uuid primary key default gen_random_uuid(),
  restaurante_id uuid not null references public.restaurantes(id) on delete cascade,
  articulo_id    uuid references public.articulos(id),
  nombre         text not null,
  id_sap         text,
  codigo         text,
  unidad         text,
  cantidad       numeric not null check (cantidad > 0),
  formato        text,
  factor         numeric,
  motivo         text not null check (motivo in ('caducado', 'roto', 'elaboracion', 'devolucion', 'invitacion', 'personal', 'perdida', 'otro')),
  zona           text,
  nota           text,
  foto_url       text,
  caducidad_id   uuid references public.caducidades(id) on delete set null,
  fecha          timestamptz not null default now(),
  creado_por     text,
  creado_por_id  uuid default auth.uid(),
  anulada_at     timestamptz, anulada_por text, anulada_motivo text,
  exportada_at   timestamptz, exportada_por text
);
create index if not exists mermas_rest_idx on public.mermas (restaurante_id, fecha desc);

drop function if exists public.merma_registrar(jsonb);   -- v11 la cambia para devolver json
create or replace function public.merma_registrar(p jsonb)
returns uuid language plpgsql security definer set search_path = public as $$
declare r uuid := (p->>'restaurante_id')::uuid; aid uuid; a articulos; mid uuid;
begin
  if not permiso(r, 'mermas') then raise exception 'No tienes permiso de mermas'; end if;
  if coalesce((p->>'cantidad')::numeric, 0) <= 0 then raise exception 'Indica la cantidad'; end if;
  aid := coalesce(nullif(p->>'articulo_id', '')::uuid, articulo_de(p->>'nombre'));
  select * into a from articulos where id = aid;
  insert into mermas (restaurante_id, articulo_id, nombre, id_sap, codigo, unidad, cantidad, formato, factor, motivo, zona, nota, foto_url, caducidad_id, creado_por)
  values (r, aid, coalesce(a.nombre, trim(p->>'nombre')), a.id_sap, a.codigo, coalesce(a.unidad, 'ud'), (p->>'cantidad')::numeric,
          coalesce(nullif(trim(p->>'formato'), ''), a.unidad, 'ud'), nullif(p->>'factor', '')::numeric, p->>'motivo',
          nullif(trim(p->>'zona'), ''), nullif(trim(p->>'nota'), ''), nullif(p->>'foto_url', ''), nullif(p->>'caducidad_id', '')::uuid, nombre_usuario())
  returning id into mid;
  return mid;
end $$;

create or replace function public.merma_anular(p_id uuid, p_motivo text default null)
returns void language plpgsql security definer set search_path = public as $$
declare m mermas;
begin
  select * into m from mermas where id = p_id;
  if not found or not permiso(m.restaurante_id, 'mermas') then raise exception 'Sin permiso'; end if;
  if m.anulada_at is not null then raise exception 'Ya estaba anulada'; end if;
  if m.exportada_at is not null and not (permiso(m.restaurante_id, 'catalogo') or es_superadmin()) then
    raise exception 'Ya se exportó al ERP: solo un responsable puede anularla';
  end if;
  update mermas set anulada_at = now(), anulada_por = nombre_usuario(), anulada_motivo = nullif(trim(coalesce(p_motivo, '')), '') where id = p_id;
end $$;

create or replace function public.mermas_exportadas(p_ids uuid[])
returns integer language plpgsql security definer set search_path = public as $$
declare n integer;
begin
  update mermas set exportada_at = now(), exportada_por = nombre_usuario()
   where id = any(p_ids) and anulada_at is null and permiso(restaurante_id, 'mermas');
  get diagnostics n = row_count;
  return n;
end $$;

alter table public.mermas enable row level security;
revoke all on public.mermas from anon;
grant select on public.mermas to authenticated;
drop policy if exists "leer" on public.mermas;
create policy "leer" on public.mermas for select to authenticated using (public.permiso(restaurante_id, 'mermas'));

-- Fotos de mermas: bucket "mermas", ruta <restaurante_id>/<marca>.jpg
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('mermas', 'mermas', true, 1048576, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update set public = true, file_size_limit = 1048576, allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp'];
create or replace function public.puede_foto_merma(p_nombre text)
returns boolean language plpgsql security definer set search_path = public stable as $$
declare r uuid;
begin
  begin r := split_part(p_nombre, '/', 1)::uuid; exception when others then return false; end;
  return permiso(r, 'mermas');
end $$;
grant execute on function public.puede_foto_merma(text) to authenticated;
drop policy if exists mermas_fotos_subir on storage.objects;
create policy mermas_fotos_subir on storage.objects for insert to authenticated
  with check (bucket_id = 'mermas' and public.puede_foto_merma(name));

-- =====================================================================
-- Ejecución y tiempo real
-- =====================================================================
do $$
declare f text;
begin
  foreach f in array array[
    'public.es_de_la_plataforma()',
    'public.restaurante_centro(uuid, text)',
    'public.articulo_guardar(jsonb)',
    'public.articulos_importar(jsonb)',
    'public.inventario_abrir(uuid, text, text[])',
    'public.inventario_contar(uuid, uuid, numeric, text, numeric, boolean)',
    'public.inventario_estado(uuid, text)',
    'public.inventario_exportado(uuid)',
    'public.ubicacion_importar(uuid, jsonb, boolean)',
    'public.ubicacion_anadir(uuid, text, text)',
    'public.merma_registrar(jsonb)',
    'public.merma_anular(uuid, text)',
    'public.mermas_exportadas(uuid[])'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
  begin alter publication supabase_realtime add table public.inventario_lineas; exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.inventarios;       exception when duplicate_object then null; end;
  begin alter publication supabase_realtime add table public.mermas;            exception when duplicate_object then null; end;
end $$;

notify pgrst, 'reload schema';

-- Endurecer: las funciones de trigger no se exponen por la API
alter function public.formatos_a_maestro(jsonb) set search_path = public;
revoke execute on function public.producto_articulo() from public, anon, authenticated;
revoke execute on function public.faltante_antes() from public, anon, authenticated;
revoke execute on function public.faltante_sync_producto() from public, anon, authenticated;
revoke execute on function public.faltantes_desde_albaran() from public, anon, authenticated;
revoke execute on function public.push_faltantes() from public, anon, authenticated;
revoke execute on function public.puede_foto_merma(text) from public, anon;
grant execute on function public.puede_foto_merma(text) to authenticated;
