-- =====================================================================
--  v14 · Traspasos también desde los restaurantes
--  Idempotente: se puede ejecutar varias veces.
--
--  Decidido con Brandon (13/12/2026):
--  · ENLACE AUTOMÁTICO: dos restaurantes pueden traspasarse si están enlazados (aceptados) con el
--    mismo almacén. Sin códigos nuevos: si se quita el enlace con el almacén, deja de poder.
--  · El restaurante SOLO ENVÍA lo suyo (De = su restaurante). La mercancía va directa entre locales.
--  · El que recibe CONFIRMA LA RECEPCIÓN (qué llegó), como en los pedidos.
--  · Cada restaurante descarga el Excel SAP de los traspasos que envía.
--  · Permiso nuevo «traspasos» para los usuarios de restaurante (el almacén y el supervisor lo tienen).
--  · Los traspasos que hace el almacén siguen igual (sin recepción).
-- =====================================================================

-- ---------- Permiso «traspasos» ----------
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
                          when 'traspasos'    then a.tipo in ('almacen', 'supervisor') or (a.tipo = 'restaurante' and coalesce((a.permisos->>'traspasos')::boolean, false))
                          when 'albaranes'    then a.tipo in ('almacen', 'supervisor') or coalesce((a.permisos->>'albaranes')::boolean, false)
                          when 'caducidades'  then a.tipo in ('almacen', 'supervisor') or coalesce((a.permisos->>'caducidades')::boolean, false)
                          when 'mermas'       then a.tipo in ('almacen', 'supervisor') or (a.tipo = 'restaurante' and coalesce((a.permisos->>'mermas')::boolean, false))
                          when 'inventarios'  then a.tipo in ('almacen', 'supervisor') or (a.tipo = 'restaurante' and coalesce((a.permisos->>'inventarios')::boolean, false))
                          else a.tipo = 'supervisor' or (a.tipo = 'restaurante' and coalesce((a.permisos->>p_clave)::boolean, false))
                        end);
$$;

-- Guardar accesos: ahora también con el permiso «traspasos»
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
             'traspasos',    coalesce((p_permisos->>'traspasos')::boolean, false))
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

-- ¿Comparten almacén? (los dos enlazados y aceptados con el mismo almacén)
create or replace function public.mismo_almacen(a uuid, b uuid)
returns boolean language sql security definer set search_path = public stable as $$
  select a <> b and exists (select 1 from enlaces e1 join enlaces e2 on e2.almacen_id = e1.almacen_id
                             where e1.restaurante_id = a and e2.restaurante_id = b
                               and e1.tipo = 'almacen' and e2.tipo = 'almacen' and e1.estado = 'aceptado' and e2.estado = 'aceptado')
$$;
revoke execute on function public.mismo_almacen(uuid, uuid) from public, anon, authenticated;

-- ---------- Traspasos: quién lo inicia y recepción ----------
alter table public.traspasos add column if not exists iniciado_por text not null default 'almacen';
alter table public.traspasos drop constraint if exists traspasos_iniciado_check;
alter table public.traspasos add constraint traspasos_iniciado_check check (iniciado_por in ('almacen', 'restaurante'));
alter table public.traspasos add column if not exists estado text;   -- null en los del almacén; enviado → recibido / incidencias
alter table public.traspasos drop constraint if exists traspasos_estado_check;
alter table public.traspasos add constraint traspasos_estado_check check (estado is null or estado in ('enviado', 'recibido', 'incidencias'));
alter table public.traspasos add column if not exists recibido_at timestamptz;
alter table public.traspasos add column if not exists recibido_por text;
alter table public.traspasos add column if not exists nota_recepcion text;
alter table public.traspaso_lineas add column if not exists recibido numeric check (recibido is null or recibido >= 0);
create index if not exists traspasos_pendientes_idx on public.traspasos (destino_id) where estado = 'enviado';

-- Restaurantes a los que puede enviar (mismo almacén) y los artículos de su surtido (para avisar)
create or replace function public.traspaso_destinos(p_restaurante uuid)
returns json language plpgsql security definer set search_path = public stable as $$
begin
  if not permiso(p_restaurante, 'traspasos') then raise exception 'No tienes permiso de traspasos'; end if;
  return coalesce((
    select json_agg(json_build_object('id', r.id, 'nombre', r.nombre, 'color', r.color, 'logo_url', r.logo_url,
             'articulos', coalesce((select json_agg(distinct p.articulo_id) from productos p where p.restaurante_id = r.id and p.activo and p.articulo_id is not null), '[]'::json))
             order by r.nombre)
      from restaurantes r where r.activo and mismo_almacen(p_restaurante, r.id)), '[]'::json);
end $$;

create or replace function public.traspaso_crear(p jsonb)
returns json language plpgsql security definer set search_path = public as $$
declare
  o uuid := (p->>'origen')::uuid; d uuid := (p->>'destino')::uuid;
  cid uuid := nullif(p->>'cliente_id', '')::uuid;
  rest boolean := coalesce(p->>'desde', '') = 'restaurante';
  t traspasos; l jsonb; a articulos; q numeric; n int := 0; fuera int := 0; en_d boolean; ar text; dest uuid[];
begin
  if o is null or d is null then raise exception 'Elige de qué restaurante sale y a cuál va'; end if;
  if o = d then raise exception 'El restaurante de origen y el de destino no pueden ser el mismo'; end if;
  if rest then
    if not permiso(o, 'traspasos') then raise exception 'No tienes permiso de traspasos en este restaurante'; end if;
    if not mismo_almacen(o, d) then raise exception 'Solo se puede traspasar a restaurantes del mismo almacén'; end if;
  elsif not (es_almacen_de(o) and es_almacen_de(d)) then
    raise exception 'Solo el almacén de los dos restaurantes puede hacer este traspaso';
  end if;
  if cid is not null then
    select * into t from traspasos where cliente_id = cid;
    if t.id is not null then return json_build_object('id', t.id, 'repetido', true); end if;
  end if;
  if jsonb_array_length(coalesce(p->'lineas', '[]'::jsonb)) = 0 then raise exception 'No hay artículos en el traspaso'; end if;
  insert into traspasos (origen_id, destino_id, almacen_id, origen_nombre, destino_nombre, centro_origen, centro_destino, creado_por, nota, cliente_id,
                         iniciado_por, estado)
  select o, d, almacen_de(o), ro.nombre, rd.nombre, ro.centro_sap, rd.centro_sap,
         coalesce(nullif(trim(p->>'persona'), ''), nombre_usuario()), nullif(trim(p->>'nota'), ''), cid,
         case when rest then 'restaurante' else 'almacen' end, case when rest then 'enviado' end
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
  -- Aviso al restaurante que recibe
  if rest then
    select array_agg(distinct u) into dest from (
      select a2.user_id u from accesos a2 where a2.restaurante_id = d
         and (a2.tipo = 'supervisor' or (a2.tipo = 'restaurante' and (coalesce((a2.permisos->>'traspasos')::boolean, false) or coalesce((a2.permisos->>'pedidos')::boolean, false))))
      union select owner_id from restaurantes where id = d and owner_id is not null) s;
    if dest is not null then
      perform avisar_push(dest, 'Traspaso de ' || t.origen_nombre, n || ' artículo(s) en camino a ' || t.destino_nombre || '. Confirma la recepción al llegar.', 'traspaso-' || t.id);
    end if;
  end if;
  return json_build_object('id', t.id, 'lineas', n, 'fuera_de_surtido', fuera, 'repetido', false);
end $$;

-- Confirmar la recepción: p_lineas = [{id, recibido}] (lo que no venga se da por recibido entero)
create or replace function public.traspaso_recibir(p_id uuid, p_lineas jsonb default '[]'::jsonb, p_nota text default null, p_persona text default null)
returns json language plpgsql security definer set search_path = public as $$
declare t traspasos; l jsonb; inc int;
begin
  select * into t from traspasos where id = p_id for update;
  if t.id is null or not (permiso(t.destino_id, 'traspasos') or permiso(t.destino_id, 'pedidos')) then raise exception 'Sin permiso'; end if;
  if t.anulado_at is not null then raise exception 'Este traspaso está anulado'; end if;
  if t.estado is distinct from 'enviado' then raise exception 'Este traspaso ya está recibido'; end if;
  update traspaso_lineas set recibido = cantidad where traspaso_id = p_id;
  for l in select * from jsonb_array_elements(coalesce(p_lineas, '[]'::jsonb)) loop
    update traspaso_lineas set recibido = greatest(coalesce(nullif(l->>'recibido', '')::numeric, cantidad), 0)
     where id = (l->>'id')::uuid and traspaso_id = p_id;
  end loop;
  select count(*) into inc from traspaso_lineas where traspaso_id = p_id and recibido < cantidad;
  update traspasos set estado = case when inc > 0 then 'incidencias' else 'recibido' end, recibido_at = now(),
         recibido_por = coalesce(nullif(trim(coalesce(p_persona, '')), ''), nombre_usuario()), nota_recepcion = nullif(trim(coalesce(p_nota, '')), '')
   where id = p_id returning * into t;
  return json_build_object('estado', t.estado, 'incidencias', inc);
end $$;

create or replace function public.traspaso_anular(p_id uuid, p_motivo text default null)
returns void language plpgsql security definer set search_path = public as $$
declare t traspasos;
begin
  select * into t from traspasos where id = p_id for update;
  if t.id is null then raise exception 'Sin permiso'; end if;
  if t.iniciado_por = 'restaurante' then
    if not (permiso(t.origen_id, 'traspasos') or es_almacen_de(t.origen_id)) then raise exception 'Sin permiso'; end if;
    if t.estado <> 'enviado' then raise exception 'Ya está recibido: no se puede anular'; end if;
  elsif not (es_almacen_de(t.origen_id) and es_almacen_de(t.destino_id)) then raise exception 'Sin permiso';
  end if;
  if t.anulado_at is not null then raise exception 'Ya estaba anulado'; end if;
  update traspasos set anulado_at = now(), anulado_por = nombre_usuario(), anulado_motivo = nullif(trim(coalesce(p_motivo, '')), '') where id = p_id;
end $$;

create or replace function public.traspaso_exportado(p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
begin
  update traspasos set exportado_at = coalesce(exportado_at, now()), exportado_por = coalesce(exportado_por, nombre_usuario())
   where id = p_id and (permiso(origen_id, 'traspasos') or (es_almacen_de(origen_id) and es_almacen_de(destino_id)));
end $$;

-- ---------- Quién los ve: los dos restaurantes (con traspasos o pedidos), el almacén y los responsables ----------
create or replace function public.ve_traspaso(o uuid, d uuid)
returns boolean language sql security definer set search_path = public stable as $$
  select permiso(o, 'traspasos') or permiso(d, 'traspasos') or permiso(d, 'pedidos') or permiso(o, 'informes') or permiso(d, 'informes')
$$;
drop policy if exists "leer" on public.traspasos;
create policy "leer" on public.traspasos for select to authenticated using (public.ve_traspaso(origen_id, destino_id));
drop policy if exists "leer" on public.traspaso_lineas;
create policy "leer" on public.traspaso_lineas for select to authenticated
  using (exists (select 1 from public.traspasos t where t.id = traspaso_id and public.ve_traspaso(t.origen_id, t.destino_id)));
do $$ begin alter publication supabase_realtime add table public.traspasos; exception when duplicate_object or undefined_object then null; end $$;

do $$
declare f text;
begin
  foreach f in array array[
    'public.traspaso_destinos(uuid)', 'public.traspaso_crear(jsonb)', 'public.traspaso_recibir(uuid, jsonb, text, text)',
    'public.traspaso_anular(uuid, text)', 'public.traspaso_exportado(uuid)', 'public.ve_traspaso(uuid, uuid)'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
