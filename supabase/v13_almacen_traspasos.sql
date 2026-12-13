-- =====================================================================
--  v13 · Almacén: mermas, inventarios y traspasos entre restaurantes
--  Idempotente: se puede ejecutar varias veces.
--
--  Decidido con Brandon (13/12/2026):
--  · El almacén registra mermas y hace inventarios de los productos de sus restaurantes enlazados.
--    Se imputan a CADA RESTAURANTE Y ÁREA (las secciones del surtido de pedidos), con su propia
--    libreta y su propia ubicación de inventario («del almacén»), aparte de las del restaurante.
--  · TRASPASOS: los inicia siempre el almacén; la mercancía pasa por el almacén de un restaurante (De)
--    a otro (A). Solo artículos con ID SAP y que no estén marcados «No traspasable» en el catálogo.
--    Lo normal es que estén en el surtido de los dos; si el destino no lo tiene, se avisa (no se bloquea).
--  · Formatos: cada formato del catálogo puede llevar su abreviatura SAP ("sap": "CJ") para los Excel.
-- =====================================================================

-- ---------- Permisos: el almacén puede mermas, inventarios y traspasos en sus restaurantes ----------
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
                          when 'traspasos'    then a.tipo = 'almacen'
                          when 'albaranes'    then a.tipo in ('almacen', 'supervisor') or coalesce((a.permisos->>'albaranes')::boolean, false)
                          when 'caducidades'  then a.tipo in ('almacen', 'supervisor') or coalesce((a.permisos->>'caducidades')::boolean, false)
                          when 'mermas'       then a.tipo in ('almacen', 'supervisor') or (a.tipo = 'restaurante' and coalesce((a.permisos->>'mermas')::boolean, false))
                          when 'inventarios'  then a.tipo in ('almacen', 'supervisor') or (a.tipo = 'restaurante' and coalesce((a.permisos->>'inventarios')::boolean, false))
                          else a.tipo = 'supervisor' or (a.tipo = 'restaurante' and coalesce((a.permisos->>p_clave)::boolean, false))
                        end);
$$;

-- ¿Trabaja esta cuenta como almacén de ese restaurante? (cuenta de almacén enlazada, o el maestro)
create or replace function public.es_almacen_de(p_restaurante uuid)
returns boolean language sql security definer set search_path = public stable as $$
  select es_superadmin() or permiso(p_restaurante, 'almacen')
$$;
-- Ficha de almacén de la cuenta para ese restaurante (informativo; puede ser null en el maestro)
create or replace function public.almacen_de(p_restaurante uuid)
returns uuid language sql security definer set search_path = public stable as $$
  select coalesce(
    (select au.almacen_id from almacen_usuarios au
       join enlaces e on e.almacen_id = au.almacen_id and e.restaurante_id = p_restaurante and e.estado = 'aceptado'
      where au.user_id = auth.uid() limit 1),
    (select e.almacen_id from enlaces e where e.restaurante_id = p_restaurante and e.tipo = 'almacen' and e.estado = 'aceptado'
      order by e.resuelto_at nulls last limit 1))
$$;
revoke execute on function public.es_almacen_de(uuid), public.almacen_de(uuid) from public, anon;
grant execute on function public.es_almacen_de(uuid), public.almacen_de(uuid) to authenticated;

-- ---------- Catálogo: «No traspasable» ----------
alter table public.articulos add column if not exists no_traspasable boolean not null default false;
create or replace function public.articulo_traspasable(p_articulo uuid, p_traspasable boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not es_superadmin() then raise exception 'Solo el maestro edita el catálogo maestro'; end if;
  update articulos set no_traspasable = not coalesce(p_traspasable, true), actualizado = now(), actualizado_por = nombre_usuario()
   where id = p_articulo;
  if not found then raise exception 'Artículo no encontrado'; end if;
end $$;

-- ---------- Mermas del almacén: su propia libreta por restaurante ----------
alter table public.mermas_jornadas add column if not exists del_almacen boolean not null default false;
alter table public.mermas_jornadas add column if not exists almacen_id uuid references public.almacenes(id) on delete set null;
drop index if exists public.mermas_jornada_abierta_idx;
create unique index if not exists mermas_jornada_abierta2_idx on public.mermas_jornadas (restaurante_id, del_almacen) where estado = 'abierta';
alter table public.mermas add column if not exists area text;

drop function if exists public.jornada_actual(uuid);
create or replace function public.jornada_actual(p_restaurante uuid, p_almacen boolean default false)
returns json language plpgsql security definer set search_path = public as $$
declare j mermas_jornadas; alm boolean := coalesce(p_almacen, false);
begin
  if not permiso(p_restaurante, 'mermas') then raise exception 'No tienes permiso de mermas'; end if;
  if alm and not es_almacen_de(p_restaurante) then raise exception 'Solo el almacén'; end if;
  perform mermas_cierre_automatico(p_restaurante);
  select * into j from mermas_jornadas where restaurante_id = p_restaurante and del_almacen = alm and estado = 'abierta';
  if j.id is null then
    select * into j from mermas_jornadas where restaurante_id = p_restaurante and del_almacen = alm and fecha = hoy_madrid() order by abierta_at desc limit 1;
  end if;
  return case when j.id is null then null else row_to_json(j) end;
end $$;

drop function if exists public.jornada_para_anotar(uuid);
create or replace function public.jornada_para_anotar(p_restaurante uuid, p_almacen boolean default false)
returns uuid language plpgsql security definer set search_path = public as $$
declare jid uuid; alm boolean := coalesce(p_almacen, false);
begin
  perform mermas_cierre_automatico(p_restaurante);
  select id into jid from mermas_jornadas where restaurante_id = p_restaurante and del_almacen = alm and estado = 'abierta';
  if jid is null then
    insert into mermas_jornadas (restaurante_id, fecha, del_almacen, almacen_id)
    values (p_restaurante, hoy_madrid(), alm, case when alm then almacen_de(p_restaurante) end)
      on conflict (restaurante_id, del_almacen) where estado = 'abierta' do nothing;
    select id into jid from mermas_jornadas where restaurante_id = p_restaurante and del_almacen = alm and estado = 'abierta';
  end if;
  return jid;
end $$;
revoke execute on function public.jornada_para_anotar(uuid, boolean) from public, anon, authenticated;

create or replace function public.merma_registrar(p jsonb)
returns json language plpgsql security definer set search_path = public as $$
declare
  r   uuid := (p->>'restaurante_id')::uuid;
  cid uuid := nullif(p->>'cliente_id', '')::uuid;
  q   numeric := (p->>'cantidad')::numeric;
  alm boolean := coalesce((p->>'almacen')::boolean, false);
  aid uuid; a articulos; m mermas; jid uuid; f timestamptz; ar text;
begin
  if not permiso(r, 'mermas') then raise exception 'No tienes permiso de mermas'; end if;
  if alm and not es_almacen_de(r) then raise exception 'Solo el almacén'; end if;
  -- Reenvío de una aportación que ya llegó: no se suma otra vez
  if cid is not null then
    select m2.* into m from mermas_aportes ap join mermas m2 on m2.id = ap.merma_id where ap.cliente_id = cid;
    if m.id is not null then return json_build_object('id', m.id, 'cantidad', m.cantidad, 'sumado', false, 'repetido', true); end if;
  end if;
  if coalesce(q, 0) <= 0 then raise exception 'Indica la cantidad'; end if;
  if coalesce(p->>'motivo', '') !~ '^(0[1-9]|1[01])$' then raise exception 'Elige el motivo (01–11)'; end if;
  aid := coalesce(nullif(p->>'articulo_id', '')::uuid, articulo_de(p->>'nombre'));
  select * into a from articulos where id = aid;
  -- Área: la que manda el dispositivo o, si no, la del surtido del restaurante
  ar := coalesce(nullif(trim(p->>'area'), ''),
                 (select pr.area from productos pr where pr.restaurante_id = r and pr.articulo_id = aid and pr.activo order by pr.area nulls last limit 1));
  jid := jornada_para_anotar(r, alm);
  f := least(coalesce(nullif(p->>'fecha', '')::timestamptz, now()), now());
  if f < now() - interval '3 days' then f := now(); end if;
  insert into mermas (restaurante_id, articulo_id, nombre, id_sap, codigo, unidad, cantidad, formato, factor, motivo, zona, area, nota,
                      foto_url, caducidad_id, creado_por, persona, jornada_id, fecha)
  values (r, aid, coalesce(a.nombre, trim(p->>'nombre')), a.id_sap, a.codigo, coalesce(a.unidad, 'ud'), q,
          coalesce(nullif(trim(p->>'formato'), ''), a.unidad, 'ud'), nullif(p->>'factor', '')::numeric, p->>'motivo',
          nullif(trim(p->>'zona'), ''), ar, null, null, null, nombre_usuario(), nullif(trim(p->>'persona'), ''), jid, f)
  on conflict (jornada_id, (coalesce(zona, '')), articulo_id, motivo, (lower(coalesce(formato, ''))))
    where anulada_at is null and jornada_id is not null
  do update set cantidad = mermas.cantidad + excluded.cantidad, area = coalesce(mermas.area, excluded.area)
  returning * into m;
  insert into mermas_aportes (merma_id, restaurante_id, cantidad, persona, creado_por, cliente_id, fecha, nota, foto_url, caducidad_id)
  values (m.id, r, q, nullif(trim(p->>'persona'), ''), nombre_usuario(), cid, f,
          nullif(trim(p->>'nota'), ''), nullif(p->>'foto_url', ''), nullif(p->>'caducidad_id', '')::uuid);
  return json_build_object('id', m.id, 'cantidad', m.cantidad, 'formato', m.formato, 'sumado', m.cantidad > q, 'repetido', false);
end $$;

-- ---------- Inventario del almacén: una ubicación por restaurante con el surtido de pedidos ----------
alter table public.ubicaciones add column if not exists del_almacen boolean not null default false;
create unique index if not exists ubicaciones_almacen_uq on public.ubicaciones (restaurante_id) where del_almacen and activo;

-- Devuelve (y pone al día) la ubicación del almacén de ese restaurante: artículos y áreas = surtido de pedidos
create or replace function public.almacen_ubicacion(p_restaurante uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare uid uuid; nom text;
begin
  if not (es_almacen_de(p_restaurante) and permiso(p_restaurante, 'inventarios')) then raise exception 'Solo el almacén'; end if;
  select id into uid from ubicaciones where restaurante_id = p_restaurante and del_almacen and activo;
  if uid is null then
    nom := coalesce((select nombre from almacenes where id = almacen_de(p_restaurante)), 'Almacén');
    insert into ubicaciones (restaurante_id, nombre, del_almacen, orden)
    values (p_restaurante, nom || ' (almacén)', true, 999)
    on conflict (restaurante_id) where del_almacen and activo do nothing;
    select id into uid from ubicaciones where restaurante_id = p_restaurante and del_almacen and activo;
  end if;
  -- Surtido: un artículo una vez, con el área (sección) de pedidos
  insert into ubicacion_articulos (ubicacion_id, articulo_id, area, orden)
  select uid, s.articulo_id, s.area, 0 from (
    select distinct on (pr.articulo_id) pr.articulo_id, coalesce(nullif(trim(pr.area), ''), 'General') area
      from productos pr join articulos a on a.id = pr.articulo_id
     where pr.restaurante_id = p_restaurante and pr.activo and a.activo
     order by pr.articulo_id, pr.area nulls last) s
  on conflict (ubicacion_id, articulo_id) do update set area = excluded.area;
  delete from ubicacion_articulos ua where ua.ubicacion_id = uid
     and not exists (select 1 from productos pr where pr.restaurante_id = p_restaurante and pr.activo and pr.articulo_id = ua.articulo_id);
  return uid;
end $$;

-- ---------- Traspasos ----------
create table if not exists public.traspasos (
  id            uuid primary key default gen_random_uuid(),
  origen_id     uuid not null references public.restaurantes(id) on delete cascade,
  destino_id    uuid not null references public.restaurantes(id) on delete cascade,
  almacen_id    uuid references public.almacenes(id) on delete set null,
  origen_nombre text, destino_nombre text,
  centro_origen text, centro_destino text,
  fecha         date not null default (now() at time zone 'Europe/Madrid')::date,
  creado        timestamptz not null default now(),
  creado_por    text,
  nota          text,
  cliente_id    uuid unique,                -- id del dispositivo: un reenvío no crea dos traspasos
  anulado_at    timestamptz, anulado_por text, anulado_motivo text,
  exportado_at  timestamptz, exportado_por text,
  check (origen_id <> destino_id)
);
create index if not exists traspasos_origen_idx on public.traspasos (origen_id, creado desc);
create index if not exists traspasos_destino_idx on public.traspasos (destino_id, creado desc);

create table if not exists public.traspaso_lineas (
  id           uuid primary key default gen_random_uuid(),
  traspaso_id  uuid not null references public.traspasos(id) on delete cascade,
  articulo_id  uuid not null references public.articulos(id),
  nombre       text not null,
  id_sap       text not null,
  codigo       text,
  area         text,
  unidad       text,
  cantidad     numeric not null check (cantidad > 0),
  formato      text,
  formato_sap  text,
  factor       numeric,
  en_destino   boolean not null default true,   -- false: el destino no lo tenía en su surtido (se avisó)
  unique (traspaso_id, articulo_id, formato)
);
create index if not exists traspaso_lineas_idx on public.traspaso_lineas (traspaso_id);

alter table public.traspasos enable row level security;
alter table public.traspaso_lineas enable row level security;
revoke all on public.traspasos, public.traspaso_lineas from anon, authenticated;
grant select on public.traspasos, public.traspaso_lineas to authenticated;
drop policy if exists "leer" on public.traspasos;
create policy "leer" on public.traspasos for select to authenticated
  using (public.permiso(origen_id, 'traspasos') or public.permiso(destino_id, 'traspasos')
      or public.permiso(origen_id, 'informes') or public.permiso(destino_id, 'informes'));
drop policy if exists "leer" on public.traspaso_lineas;
create policy "leer" on public.traspaso_lineas for select to authenticated
  using (exists (select 1 from public.traspasos t where t.id = traspaso_id
                  and (public.permiso(t.origen_id, 'traspasos') or public.permiso(t.destino_id, 'traspasos')
                    or public.permiso(t.origen_id, 'informes') or public.permiso(t.destino_id, 'informes'))));

-- Crear un traspaso de una vez: p = {origen, destino, nota, cliente_id, lineas:[{articulo_id, cantidad, formato, factor, formato_sap}]}
create or replace function public.traspaso_crear(p jsonb)
returns json language plpgsql security definer set search_path = public as $$
declare
  o uuid := (p->>'origen')::uuid; d uuid := (p->>'destino')::uuid;
  cid uuid := nullif(p->>'cliente_id', '')::uuid;
  t traspasos; l jsonb; a articulos; q numeric; n int := 0; fuera int := 0; en_d boolean; ar text;
begin
  if o is null or d is null then raise exception 'Elige de qué restaurante sale y a cuál va'; end if;
  if o = d then raise exception 'El restaurante de origen y el de destino no pueden ser el mismo'; end if;
  if not (permiso(o, 'traspasos') and permiso(d, 'traspasos')) then raise exception 'Solo el almacén de los dos restaurantes puede hacer este traspaso'; end if;
  if cid is not null then
    select * into t from traspasos where cliente_id = cid;
    if t.id is not null then return json_build_object('id', t.id, 'repetido', true); end if;
  end if;
  if jsonb_array_length(coalesce(p->'lineas', '[]'::jsonb)) = 0 then raise exception 'No hay artículos en el traspaso'; end if;
  insert into traspasos (origen_id, destino_id, almacen_id, origen_nombre, destino_nombre, centro_origen, centro_destino, creado_por, nota, cliente_id)
  select o, d, almacen_de(o), ro.nombre, rd.nombre, ro.centro_sap, rd.centro_sap, nombre_usuario(), nullif(trim(p->>'nota'), ''), cid
    from restaurantes ro, restaurantes rd where ro.id = o and rd.id = d
  returning * into t;
  for l in select * from jsonb_array_elements(p->'lineas') loop
    q := nullif(l->>'cantidad', '')::numeric;
    if coalesce(q, 0) <= 0 then continue; end if;
    select * into a from articulos where id = (l->>'articulo_id')::uuid;
    if a.id is null then raise exception 'Artículo no encontrado'; end if;
    if a.id_sap is null or trim(a.id_sap) = '' then raise exception '«%» no tiene ID SAP: no se puede traspasar', a.nombre; end if;
    if a.no_traspasable then raise exception '«%» está marcado como no traspasable', a.nombre; end if;
    select pr.area into ar from productos pr where pr.restaurante_id = o and pr.articulo_id = a.id and pr.activo order by pr.area nulls last limit 1;
    en_d := exists (select 1 from productos pr where pr.restaurante_id = d and pr.articulo_id = a.id and pr.activo);
    if not en_d then fuera := fuera + 1; end if;
    insert into traspaso_lineas (traspaso_id, articulo_id, nombre, id_sap, codigo, area, unidad, cantidad, formato, formato_sap, factor, en_destino)
    values (t.id, a.id, a.nombre, a.id_sap, a.codigo, ar, a.unidad, q,
            coalesce(nullif(trim(l->>'formato'), ''), a.unidad, 'ud'), nullif(trim(l->>'formato_sap'), ''), nullif(l->>'factor', '')::numeric, en_d)
    on conflict (traspaso_id, articulo_id, formato) do update set cantidad = traspaso_lineas.cantidad + excluded.cantidad;
    n := n + 1;
  end loop;
  if n = 0 then raise exception 'No hay artículos con cantidad en el traspaso'; end if;
  return json_build_object('id', t.id, 'lineas', n, 'fuera_de_surtido', fuera, 'repetido', false);
end $$;

create or replace function public.traspaso_anular(p_id uuid, p_motivo text default null)
returns void language plpgsql security definer set search_path = public as $$
declare t traspasos;
begin
  select * into t from traspasos where id = p_id for update;
  if t.id is null or not (permiso(t.origen_id, 'traspasos') and permiso(t.destino_id, 'traspasos')) then raise exception 'Sin permiso'; end if;
  if t.anulado_at is not null then raise exception 'Ya estaba anulado'; end if;
  update traspasos set anulado_at = now(), anulado_por = nombre_usuario(), anulado_motivo = nullif(trim(coalesce(p_motivo, '')), '') where id = p_id;
end $$;

create or replace function public.traspaso_exportado(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  update traspasos set exportado_at = coalesce(exportado_at, now()), exportado_por = coalesce(exportado_por, nombre_usuario())
   where id = p_id and permiso(origen_id, 'traspasos') and permiso(destino_id, 'traspasos');
end $$;

-- ---------- Permisos de ejecución ----------
do $$
declare f text;
begin
  foreach f in array array[
    'public.jornada_actual(uuid, boolean)', 'public.merma_registrar(jsonb)', 'public.almacen_ubicacion(uuid)',
    'public.articulo_traspasable(uuid, boolean)', 'public.traspaso_crear(jsonb)', 'public.traspaso_anular(uuid, text)',
    'public.traspaso_exportado(uuid)'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
