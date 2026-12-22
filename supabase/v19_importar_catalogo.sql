-- =====================================================================
--  v19 · Importar el Excel oficial del catálogo desde la app e inventarios por área (22/12/2026)
--  Idempotente: se puede ejecutar varias veces.
--
--  Inventarios: un artículo puede contarse en varias áreas de la misma ubicación (Barra y Seco):
--   el surtido de la ubicación y las líneas del recuento van por artículo + área.
--   ubicacion_articulos.formato: en qué se cuenta ahí («Caja», «Unidad, Caja»; el primero sale elegido).
--
--  catalogo_importar(...): hojas «Articulos», «Surtido» e «Inventario» del Excel oficial.
--   · Maestro (p_restaurante null): todas las hojas, todos los restaurantes.
--   · Restaurante (permiso «catalogo») o maestro dentro de uno: solo su Surtido y su Inventario.
--   · p_aplicar = false → vista previa: hace el trabajo de verdad y lo deshace, así lo que
--     se enseña es exactamente lo que pasaría.
--   · Con algún error no se aplica nada.
--   · p_reemplazar = false → solo toca los productos del Excel (en la zona de cada fila).
--     p_reemplazar = true  → además quita del surtido lo que no está en el Excel, solo en los
--     restaurantes que salen en él. Quitar = desactivar, nunca borrar.
--  AREA_PEDIDOS / AREA_MERMAS → productos.uso: misma área → 'pedidos'; si no, 'solo_pedidos' y 'mermas'.
-- =====================================================================

-- Texto para comparar: sin mayúsculas, tildes ni espacios de más
create or replace function public.txt_norm(p text)
returns text language sql immutable set search_path = public as $$
  select nullif(regexp_replace(trim(translate(lower(p), 'áàäâéèëêíìïîóòöôúùüûñç', 'aaaaeeeeiiiioooouuuunc')), '\s+', ' ', 'g'), '')
$$;

-- ---------- Inventario por área ----------
alter table public.ubicacion_articulos add column if not exists formato text;
alter table public.ubicacion_articulos drop constraint if exists ubicacion_articulos_ubicacion_id_articulo_id_key;
create unique index if not exists ubicacion_articulos_area_uq on public.ubicacion_articulos (ubicacion_id, articulo_id, area);
update public.inventario_lineas set area = 'Sin área' where area is null;
alter table public.inventario_lineas alter column area set default 'Sin área', alter column area set not null;
alter table public.inventario_lineas drop constraint if exists inventario_lineas_inventario_id_articulo_id_key;
create unique index if not exists inventario_lineas_area_uq on public.inventario_lineas (inventario_id, articulo_id, area);

-- p_area: en qué área se ha contado. Sin ella (apps antiguas) usa la primera del artículo en la ubicación.
drop function if exists public.inventario_contar(uuid, uuid, numeric, text, numeric, boolean, text);
create or replace function public.inventario_contar(p_inventario uuid, p_articulo uuid, p_cantidad numeric, p_formato text default null,
  p_factor numeric default null, p_sin_stock boolean default false, p_persona text default null, p_area text default null)
returns void language plpgsql security definer set search_path = public as $$
declare i inventarios; a articulos; ar text := nullif(trim(coalesce(p_area, '')), '');
begin
  select * into i from inventarios where id = p_inventario;
  if not found or not permiso(i.restaurante_id, 'inventarios') then raise exception 'Sin permiso'; end if;
  if i.estado not in ('abierto', 'revision') then raise exception 'Este inventario está %: ya no se puede cambiar', i.estado; end if;
  if ar is null then
    select area into ar from ubicacion_articulos where ubicacion_id = i.ubicacion_id and articulo_id = p_articulo order by orden, area limit 1;
    ar := coalesce(ar, 'Sin área');
  end if;
  if p_cantidad is null and not coalesce(p_sin_stock, false) then
    delete from inventario_lineas where inventario_id = p_inventario and articulo_id = p_articulo and area = ar;
    return;
  end if;
  if p_area is not null and not exists (select 1 from ubicacion_articulos where ubicacion_id = i.ubicacion_id and articulo_id = p_articulo and area = ar) then
    raise exception 'Ese artículo ya no se cuenta en %: vuelve a abrir el inventario', ar;
  end if;
  select * into a from articulos where id = p_articulo;
  insert into inventario_lineas (inventario_id, articulo_id, nombre, id_sap, codigo, area, unidad, cantidad, formato, factor, sin_stock, actualizado, actualizado_por, persona)
  values (p_inventario, p_articulo, a.nombre, a.id_sap, a.codigo, ar, a.unidad,
          case when coalesce(p_sin_stock, false) then 0 else greatest(coalesce(p_cantidad, 0), 0) end,
          coalesce(nullif(trim(coalesce(p_formato, '')), ''), a.unidad), p_factor, coalesce(p_sin_stock, false), now(), nombre_usuario(),
          nullif(trim(coalesce(p_persona, '')), ''))
  on conflict (inventario_id, articulo_id, area) do update set
    cantidad = excluded.cantidad, formato = excluded.formato, factor = excluded.factor, sin_stock = excluded.sin_stock,
    nombre = excluded.nombre, id_sap = excluded.id_sap, codigo = excluded.codigo, unidad = excluded.unidad,
    actualizado = now(), actualizado_por = excluded.actualizado_por, persona = excluded.persona;
end $$;
revoke execute on function public.inventario_contar(uuid, uuid, numeric, text, numeric, boolean, text, text) from public, anon;
grant execute on function public.inventario_contar(uuid, uuid, numeric, text, numeric, boolean, text, text) to authenticated;

-- Excel de una ubicación (Producto, Area): el mismo artículo puede venir en varias áreas
create or replace function public.ubicacion_importar(p_ubicacion uuid, p_filas jsonb, p_reemplazar boolean default false)
returns integer language plpgsql security definer set search_path = public as $$
declare u ubicaciones; f jsonb; aid uuid; uaid uuid; n int := 0; ids uuid[] := '{}'; ord int := 0;
begin
  select * into u from ubicaciones where id = p_ubicacion and activo;
  if not found or not permiso(u.restaurante_id, 'catalogo') then raise exception 'Sin permiso para esta ubicación'; end if;
  for f in select * from jsonb_array_elements(p_filas) loop
    aid := articulo_de(f->>'nombre', f->>'unidad', f->>'id_sap', f->>'codigo', nullif(f->'formatos', '[]'::jsonb));
    continue when aid is null;
    ord := ord + 1;
    insert into ubicacion_articulos (ubicacion_id, articulo_id, area, orden)
    values (p_ubicacion, aid, coalesce(nullif(trim(f->>'area'), ''), 'General'), ord)
    on conflict (ubicacion_id, articulo_id, area) do update set orden = excluded.orden returning id into uaid;
    ids := ids || uaid; n := n + 1;
  end loop;
  if p_reemplazar then
    delete from ubicacion_articulos where ubicacion_id = p_ubicacion and not (id = any(ids));
  end if;
  return n;
end $$;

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
  on conflict (ubicacion_id, articulo_id, area) do nothing;
  return aid;
end $$;

-- Inventario del almacén central: sigue siendo un artículo una vez, con su área de pedidos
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
  perform 1 from ubicaciones where id = uid for update;
  drop table if exists pg_temp.alm_s;
  create temp table alm_s on commit drop as
    select distinct on (pr.articulo_id) pr.articulo_id, coalesce(nullif(trim(pr.area), ''), 'General') area
      from productos pr join articulos a on a.id = pr.articulo_id
     where pr.restaurante_id = p_restaurante and pr.activo and a.activo and pr.uso <> 'mermas'
     order by pr.articulo_id, pr.area nulls last;
  -- Si una sección cambia de nombre, lo ya contado en el inventario abierto pasa a la nueva
  update inventario_lineas l set area = s.area from alm_s s, inventarios i
   where i.ubicacion_id = uid and i.estado in ('abierto', 'revision') and l.inventario_id = i.id and l.articulo_id = s.articulo_id and l.area <> s.area;
  delete from ubicacion_articulos ua where ua.ubicacion_id = uid
     and not exists (select 1 from alm_s s where s.articulo_id = ua.articulo_id and s.area = ua.area);
  insert into ubicacion_articulos (ubicacion_id, articulo_id, area, orden) select uid, articulo_id, area, 0 from alm_s
  on conflict (ubicacion_id, articulo_id, area) do nothing;
  return uid;
end $$;

-- ---------- Importar el Excel oficial ----------
create or replace function public.catalogo_importar(
  p_articulos jsonb default '[]', p_surtido jsonb default '[]', p_restaurante uuid default null,
  p_aplicar boolean default false, p_sobrescribir boolean default false, p_reemplazar boolean default false,
  p_descargado timestamptz default null, p_inventario jsonb default '[]')
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  art jsonb; errores jsonb := '[]'; avisos jsonb := '[]'; res jsonb; inv jsonb; x jsonb; n int; notras int := 0; ajenas int := 0;
  hecho boolean := false; lim constant int := 300;
begin
  p_articulos := coalesce(p_articulos, '[]'); p_surtido := coalesce(p_surtido, '[]'); p_inventario := coalesce(p_inventario, '[]');
  if p_restaurante is null then
    if not es_superadmin() then raise exception 'Solo el maestro importa el catálogo maestro'; end if;
  else
    if not permiso(p_restaurante, 'catalogo') then raise exception 'No tienes permiso para cambiar el catálogo de este restaurante'; end if;
    if jsonb_array_length(p_articulos) > 0 then raise exception 'La hoja Articulos solo la importa el maestro desde Administración'; end if;
  end if;
  perform pg_advisory_xact_lock(hashtext('catalogo_importar'));

  begin  -- todo lo de dentro se deshace si es vista previa o hay errores
    -- ---------- Hoja Articulos ----------
    if jsonb_array_length(p_articulos) > 0 then
      art := articulos_importar_v2(p_articulos, true, p_sobrescribir, p_descargado);
      for x in select * from jsonb_array_elements(art->'rechazos') loop
        if x->>'motivo' like 'Marcado de baja pero no%' then avisos := avisos || (x || '{"hoja":"Articulos"}');
        else errores := errores || (x || '{"hoja":"Articulos"}'); end if;
      end loop;
      -- No_traspasable: «Sí» lo pone; vacío solo lo quita con «sobrescribir»
      with f as (
        select nullif(trim(e->>'id_sap'), '') sap, lower(trim(e->>'nombre')) nom, (e->>'no_traspasable')::boolean nt
          from jsonb_array_elements(p_articulos) e where e->>'no_traspasable' is not null)
      update articulos a set no_traspasable = f.nt, actualizado = now(), actualizado_por = nombre_usuario()
        from f where a.activo and a.no_traspasable <> f.nt and (f.nt or p_sobrescribir)
         and (a.id_sap = f.sap or (lower(trim(a.nombre)) = f.nom and (f.sap is null or a.id_sap is null)));
      get diagnostics notras = row_count;
    end if;

    -- ---------- Hojas Surtido e Inventario: leer y validar ----------
    drop table if exists pg_temp.ci_f, pg_temp.ci_r, pg_temp.ci_d, pg_temp.ci_e, pg_temp.ci_u, pg_temp.ci_g;
    create temp table ci_r on commit drop as
      select id, nombre, txt_norm(nombre) k from restaurantes
       where activo and (p_restaurante is null or id = p_restaurante);
    create temp table ci_f on commit drop as
      select h.hoja, coalesce((e->>'fila')::int, o::int) fila, nullif(trim(e->>'id_sap'), '') sap, nullif(trim(e->>'nombre'), '') nom,
             nullif(trim(e->>'restaurante'), '') rest, nullif(trim(e->>'zona'), '') zona,
             nullif(trim(e->>'area_pedidos'), '') aped, nullif(trim(e->>'area_mermas'), '') amer,
             nullif(replace(trim(e->>'stock'), ',', '.'), '') stock,
             nullif(trim(e->>'ubicacion'), '') ubic, nullif(trim(e->>'area'), '') area, nullif(trim(e->>'formato'), '') formato, nullif(replace(trim(e->>'orden'), ',', '.'), '') orden,
             null::uuid articulo, null::text motivo
        from (values ('Surtido', p_surtido), ('Inventario', p_inventario)) h(hoja, filas), jsonb_array_elements(h.filas) with ordinality t(e, o);
    delete from ci_f where sap is null and nom is null;
    if p_restaurante is not null then   -- filas de otros restaurantes: ni se miran
      delete from ci_f where rest is not null and txt_norm(rest) <> (select k from ci_r);
      get diagnostics ajenas = row_count;
    end if;
    analyze ci_f;
    update ci_f f set articulo = a.id from articulos a where a.activo and a.id_sap = f.sap;
    update ci_f f set motivo = format('El ID SAP %s es de «%s», pero el nombre es de otro artículo', f.sap, a.nombre)
      from articulos a, articulos b where a.id = f.articulo and b.activo and lower(trim(b.nombre)) = lower(f.nom) and b.id <> a.id;
    update ci_f f set articulo = a.id,
           motivo = case when f.sap is not null and a.id_sap is not null then format('Este producto tiene el ID SAP %s y aquí viene %s', a.id_sap, f.sap) end
      from articulos a where f.articulo is null and a.activo and lower(trim(a.nombre)) = lower(f.nom);
    update ci_f set motivo = case when p_restaurante is null then 'El producto no está en la hoja Articulos ni en el catálogo maestro'
                                  else 'El producto no está en el catálogo maestro. Pide al maestro que lo dé de alta' end where articulo is null;
    update ci_f set motivo = 'Falta el área: rellena AREA_PEDIDOS, AREA_MERMAS o las dos' where hoja = 'Surtido' and motivo is null and aped is null and amer is null;
    update ci_f set motivo = format('STOCK_OBJETIVO no es un número: «%s»', stock) where motivo is null and stock !~ '^\d+(\.\d+)?$';
    update ci_f set motivo = case when rest is null and p_restaurante is null then 'Falta el RESTAURANTE' when ubic is null then 'Falta la UBICACION' else 'Falta el AREA_INVENTARIO' end
     where hoja = 'Inventario' and motivo is null and ((rest is null and p_restaurante is null) or ubic is null or area is null);
    update ci_f set motivo = format('ORDEN no es un número: «%s»', orden) where motivo is null and orden !~ '^\d{1,6}(\.\d+)?$';
    update ci_f f set motivo = format('La ubicación «%s» es la del almacén central y se rellena sola', f.ubic) from ci_r r, ubicaciones u
     where f.motivo is null and f.ubic is not null and (f.rest is null or r.k = txt_norm(f.rest)) and u.restaurante_id = r.id and u.activo and u.del_almacen and txt_norm(u.nombre) = txt_norm(f.ubic);
    update ci_f f set motivo = format('El restaurante «%s» no existe', f.rest)
     where motivo is null and rest is not null and not exists (select 1 from ci_r r where r.k = txt_norm(f.rest));
    update ci_f f set motivo = format('La zona «%s» no existe en %s', f.zona, s.faltan)
      from (select g.hoja, g.fila, string_agg(r.nombre, ', ' order by r.nombre) faltan from ci_f g join ci_r r on g.rest is null or r.k = txt_norm(g.rest)
             where g.hoja = 'Surtido' and g.zona is not null and not exists (select 1 from zonas z where z.restaurante_id = r.id and txt_norm(z.nombre) = txt_norm(g.zona))
             group by g.hoja, g.fila) s
     where s.hoja = f.hoja and s.fila = f.fila and f.motivo is null;
    update ci_f f set motivo = format('%s no tiene zonas creadas', r.nombre)
      from ci_r r where f.hoja = 'Surtido' and f.motivo is null and f.zona is null and (f.rest is null or r.k = txt_norm(f.rest)) and not exists (select 1 from zonas z where z.restaurante_id = r.id);
    select errores || coalesce(jsonb_agg(jsonb_build_object('hoja', hoja, 'fila', fila, 'nombre', coalesce(nom, sap), 'motivo', motivo) order by hoja desc, fila), '[]')
      into errores from ci_f where motivo is not null;

    if jsonb_array_length(errores) > 0 then
      res := '{}'; raise exception using errcode = 'CATPR', message = 'errores';
    end if;

    -- ---------- Lo que tiene que quedar: una línea por restaurante, zona, artículo y área ----------
    create temp table ci_d on commit drop as
      select row_number() over () i, min(f.fila) fila, r.id rid, z.id zid, z.nombre zona, txt_norm(z.nombre) zk, f.articulo, txt_norm(v.area) ak,
             min(v.area) area, case when bool_or(v.ped) and bool_or(v.mer) then 'pedidos' when bool_or(v.ped) then 'solo_pedidos' else 'mermas' end uso,
             max(f.stock::numeric) stock, null::uuid pid, false nuevo
        from ci_f f join ci_r r on f.rest is null or r.k = txt_norm(f.rest)
        join zonas z on z.restaurante_id = r.id and case when f.zona is not null then txt_norm(z.nombre) = txt_norm(f.zona)
             else txt_norm(z.nombre) in ('sala', 'cocina') or not exists (select 1 from zonas y where y.restaurante_id = r.id and txt_norm(y.nombre) in ('sala', 'cocina')) end
        cross join lateral (values (f.aped, true, false), (f.amer, false, true)) v(area, ped, mer)
       where f.hoja = 'Surtido' and v.area is not null
       group by r.id, z.id, z.nombre, f.articulo, txt_norm(v.area);
    -- Una sección se llama igual en toda la zona: manda el nombre que ya existe
    update ci_d d set area = m.area from (select zid, ak, min(area) area from ci_d group by zid, ak) m where m.zid = d.zid and m.ak = d.ak;
    update ci_d d set area = a.nombre from (select distinct on (zona_id, txt_norm(nombre)) zona_id, txt_norm(nombre) k, nombre from areas order by zona_id, txt_norm(nombre), creado) a
     where a.zona_id = d.zid and a.k = d.ak;

    create temp table ci_e on commit drop as
      select p.id, p.restaurante_id rid, txt_norm(p.zona) zk, p.zona, p.articulo_id articulo, txt_norm(p.area) ak, p.area, p.uso, p.stock_objetivo stock, p.nombre, p.creado,
             null::bigint i, null::text quita
        from productos p where p.activo and p.restaurante_id in (select id from ci_r);
    create index on ci_e (rid, articulo); analyze ci_d; analyze ci_e;
    -- 1) mismo sitio
    update ci_d d set pid = e.id from (select distinct on (rid, zk, articulo, ak) * from ci_e order by rid, zk, articulo, ak, creado) e
     where e.rid = d.rid and e.zk = d.zk and e.articulo = d.articulo and e.ak = d.ak;
    -- 2) mismo artículo y zona, otra área: se mueve (conserva foto, código de barras y ubicación)
    with a as (select d.i, d.rid, d.zk, d.articulo, row_number() over (partition by d.rid, d.zk, d.articulo order by d.uso, d.i) k from ci_d d where d.pid is null),
         b as (select e.id, e.rid, e.zk, e.articulo, row_number() over (partition by e.rid, e.zk, e.articulo order by e.uso, e.creado) k from ci_e e
                where not exists (select 1 from ci_d d where d.pid = e.id))
    update ci_d d set pid = b.id from a join b using (rid, zk, articulo, k) where d.i = a.i;
    -- 3) estaba quitado: se recupera
    update ci_d d set pid = p.id, nuevo = true
      from (select distinct on (q.restaurante_id, txt_norm(q.zona), q.articulo_id, txt_norm(q.area)) q.id, q.restaurante_id, txt_norm(q.zona) zk, q.articulo_id, txt_norm(q.area) ak
              from productos q where not q.activo and q.restaurante_id in (select id from ci_r)
             order by q.restaurante_id, txt_norm(q.zona), q.articulo_id, txt_norm(q.area), q.creado desc) p
     where d.pid is null and p.restaurante_id = d.rid and p.zk = d.zk and p.articulo_id = d.articulo and p.ak = d.ak;
    update ci_d set nuevo = true where pid is null;
    -- Lo que sobra
    update ci_e e set quita = 'Cambia de sitio según el Excel' where not exists (select 1 from ci_d d where d.pid = e.id)
       and exists (select 1 from ci_d d where d.rid = e.rid and d.zk = e.zk and d.articulo = e.articulo);
    if p_reemplazar then
      update ci_e e set quita = 'No está en el Excel' where quita is null and not exists (select 1 from ci_d d where d.pid = e.id)
         and e.rid in (select rid from ci_d);
    end if;
    if art is not null then
      update ci_e e set quita = 'Artículo dado de baja' where e.articulo in (select (b->>'id')::uuid from jsonb_array_elements(art->'bajas') b);
    end if;

    -- ---------- Resumen ----------
    with j as (
      select d.*, a.nombre anom, r.nombre rest, p.area area0, p.uso uso0, p.stock_objetivo stock0,
             not d.nuevo and (txt_norm(p.area) is distinct from d.ak or p.uso <> d.uso or (d.stock is not null and p.stock_objetivo is distinct from d.stock)
               or p.nombre <> a.nombre) cambia
        from ci_d d join articulos a on a.id = d.articulo join ci_r r on r.id = d.rid left join productos p on p.id = d.pid)
    select jsonb_build_object(
      'nuevos', coalesce((select jsonb_agg(jsonb_build_object('fila', fila, 'nombre', anom, 'restaurante', rest, 'zona', zona, 'area', area, 'uso', uso) order by rest, zona, area, anom)
                 from (select * from j where nuevo order by rest, zona, area, anom limit lim) s), '[]'),
      'n_nuevos', (select count(*) from j where nuevo),
      'cambian', coalesce((select jsonb_agg(jsonb_build_object('fila', fila, 'nombre', anom, 'restaurante', rest, 'zona', zona, 'area', area, 'uso', uso, 'stock', coalesce(stock, stock0),
                   'area_antes', area0, 'uso_antes', uso0, 'stock_antes', stock0) order by rest, zona, area, anom)
                 from (select * from j where cambia order by rest, zona, area, anom limit lim) s), '[]'),
      'n_cambian', (select count(*) from j where cambia),
      'iguales', (select count(*) from j where not nuevo and not cambia),
      'quitan', coalesce((select jsonb_agg(jsonb_build_object('nombre', nombre, 'restaurante', rest, 'zona', zona, 'area', area, 'motivo', quita) order by rest, zona, area, nombre)
                 from (select e.*, r.nombre rest from ci_e e join restaurantes r on r.id = e.rid where quita is not null order by r.nombre, e.zona, e.area, e.nombre limit lim) s), '[]'),
      'n_quitan', (select count(*) from ci_e where quita is not null),
      'secciones', coalesce((select jsonb_agg(distinct jsonb_build_object('restaurante', j.rest, 'zona', j.zona, 'area', j.area)) from j
                    where not exists (select 1 from areas ar where ar.zona_id = j.zid and txt_norm(ar.nombre) = j.ak)), '[]'),
      'restaurantes', coalesce((select jsonb_agg(distinct rest) from j), '[]')) into res;

    -- ---------- Hacerlo ----------
    update productos p set activo = false from ci_e e where e.id = p.id and e.quita is not null;
    insert into areas (restaurante_id, zona_id, nombre)
      select distinct d.rid, d.zid, d.area from ci_d d where not exists (select 1 from areas ar where ar.zona_id = d.zid and txt_norm(ar.nombre) = d.ak);
    -- Los formatos del maestro que falten se añaden; los que puso el restaurante se quedan
    update productos p set activo = true, area = d.area, zona = d.zona, uso = d.uso, stock_objetivo = coalesce(d.stock, p.stock_objetivo), nombre = a.nombre,
           formatos = coalesce(nullif(case when jsonb_typeof(p.formatos) = 'array' then p.formatos else '[]' end || coalesce(
             (select jsonb_agg(f->>'nombre') from jsonb_array_elements(a.formatos) f where not exists (
                select 1 from jsonb_array_elements_text(case when jsonb_typeof(p.formatos) = 'array' then p.formatos else '[]' end) g where txt_norm(g) = txt_norm(f->>'nombre'))), '[]'), '[]'), p.formatos)
      from ci_d d join articulos a on a.id = d.articulo where d.pid = p.id;
    insert into productos (restaurante_id, nombre, unidad, zona, area, formatos, activo, articulo_id, uso, stock_objetivo)
      select d.rid, a.nombre, a.unidad, d.zona, d.area,
             coalesce((select jsonb_agg(f->>'nombre') from jsonb_array_elements(a.formatos) f), jsonb_build_array(a.unidad)), true, a.id, d.uso, d.stock
        from ci_d d join articulos a on a.id = d.articulo where d.pid is null;

    -- ---------- Inventario ----------
    if exists (select 1 from ci_f where hoja = 'Inventario') then
      create temp table ci_u on commit drop as   -- ubicaciones del Excel (las que no existan se crean)
        select r.id rid, r.nombre rest, txt_norm(f.ubic) k, min(f.ubic) nombre, min(f.fila) fila, null::uuid id, false nueva
          from ci_f f join ci_r r on f.rest is null or r.k = txt_norm(f.rest) where f.hoja = 'Inventario' group by 1, 2, 3;
      update ci_u c set id = u.id, nombre = u.nombre from ubicaciones u where u.restaurante_id = c.rid and u.activo and not u.del_almacen and txt_norm(u.nombre) = c.k;
      update ci_u set nueva = true, id = gen_random_uuid() where id is null;
      insert into ubicaciones (id, restaurante_id, nombre, orden)
        select id, rid, nombre, coalesce((select max(orden) from ubicaciones u where u.restaurante_id = c.rid and not u.del_almacen), 0) + row_number() over (partition by rid order by fila) from ci_u c where nueva;
      create temp table ci_g on commit drop as
        select c.id uid, f.articulo, txt_norm(f.area) ak, min(f.area) area, min(f.fila) fila, (array_agg(f.formato order by f.fila) filter (where f.formato is not null))[1] formato,
               min(coalesce(f.orden::numeric::int, f.fila)) orden, null::uuid pid
          from ci_f f join ci_r r on f.rest is null or r.k = txt_norm(f.rest) join ci_u c on c.rid = r.id and c.k = txt_norm(f.ubic)
         where f.hoja = 'Inventario' group by c.id, f.articulo, txt_norm(f.area);
      update ci_g g set area = m.area from (select uid, ak, (array_agg(area order by fila))[1] area from ci_g group by uid, ak) m where m.uid = g.uid and m.ak = g.ak;
      update ci_g g set pid = ua.id from ubicacion_articulos ua where ua.ubicacion_id = g.uid and ua.articulo_id = g.articulo and txt_norm(ua.area) = g.ak;
      drop table if exists pg_temp.ci_q;
      create temp table ci_q on commit drop as   -- sobra: el artículo está en el Excel pero en otra área, o (reemplazar) no está
        select ua.*, exists (select 1 from ci_g g where g.uid = ua.ubicacion_id and g.articulo = ua.articulo_id) otra from ubicacion_articulos ua
         where ua.ubicacion_id in (select id from ci_u) and not exists (select 1 from ci_g g where g.pid = ua.id)
           and (p_reemplazar or exists (select 1 from ci_g g where g.uid = ua.ubicacion_id and g.articulo = ua.articulo_id));
      with j as (select g.*, a.nombre anom, c.rest, c.nombre ubi, ua.orden orden0, ua.formato formato0,
                        g.pid is not null and (ua.orden <> g.orden or (g.formato is not null and ua.formato is distinct from g.formato)) cambia
                   from ci_g g join articulos a on a.id = g.articulo join ci_u c on c.id = g.uid left join ubicacion_articulos ua on ua.id = g.pid)
      select jsonb_build_object(
        'resumen', (select jsonb_agg(jsonb_build_object('restaurante', c.rest, 'ubicacion', c.nombre, 'nueva', c.nueva, 'articulos', (select count(distinct articulo) from ci_g g where g.uid = c.id),
                      'areas', (select jsonb_agg(x.area || ' (' || x.n || ')' order by x.o) from (select area, count(*) n, min(orden) o from ci_g g where g.uid = c.id group by area) x)) order by c.rest, c.fila) from ci_u c),
        'nuevos', coalesce((select jsonb_agg(jsonb_build_object('nombre', anom, 'restaurante', rest, 'zona', ubi, 'area', area, 'formato', formato)) from (select * from j where pid is null order by rest, ubi, orden limit lim) s), '[]'),
        'n_nuevos', (select count(*) from j where pid is null),
        'n_cambian', (select count(*) from j where cambia),
        'iguales', (select count(*) from j where pid is not null and not cambia),
        'quitan', coalesce((select jsonb_agg(jsonb_build_object('nombre', a.nombre, 'restaurante', c.rest, 'zona', c.nombre, 'area', q.area, 'motivo', case when q.otra then 'Cambia de área según el Excel' else 'No está en el Excel' end))
                    from (select * from ci_q limit lim) q join articulos a on a.id = q.articulo_id join ci_u c on c.id = q.ubicacion_id), '[]'),
        'n_quitan', (select count(*) from ci_q)) into inv;
      -- Lo contado en un inventario abierto sigue al artículo si solo cambia de una área a otra
      update inventario_lineas l set area = g.area from ci_q q, ci_g g, inventarios i
       where i.ubicacion_id = q.ubicacion_id and i.estado in ('abierto', 'revision') and l.inventario_id = i.id and l.articulo_id = q.articulo_id and l.area = q.area
         and g.uid = q.ubicacion_id and g.articulo = q.articulo_id
         and (select count(*) from ci_g y where y.uid = g.uid and y.articulo = g.articulo) = 1 and (select count(*) from ubicacion_articulos y where y.ubicacion_id = q.ubicacion_id and y.articulo_id = q.articulo_id) = 1;
      delete from ubicacion_articulos ua using ci_q q where q.id = ua.id;
      update ubicacion_articulos ua set orden = g.orden, formato = coalesce(g.formato, ua.formato) from ci_g g where g.pid = ua.id;
      insert into ubicacion_articulos (ubicacion_id, articulo_id, area, orden, formato)
        select g.uid, g.articulo, coalesce((select ua.area from ubicacion_articulos ua where ua.ubicacion_id = g.uid and txt_norm(ua.area) = g.ak limit 1), g.area), g.orden, g.formato from ci_g g where g.pid is null;
    end if;

    if not p_aplicar then raise exception using errcode = 'CATPR', message = 'vista previa'; end if;
    perform registrar_admin('importar_catalogo', case when p_restaurante is null then 'Catálogo maestro' else (select nombre from ci_r) end,
      jsonb_build_object('restaurantes', res->'restaurantes', 'nuevos', res->'n_nuevos', 'cambian', res->'n_cambian', 'quitan', res->'n_quitan',
        'inventario', coalesce((inv->>'n_nuevos')::int, 0) + coalesce((inv->>'n_cambian')::int, 0) + coalesce((inv->>'n_quitan')::int, 0),
        'articulos_nuevos', coalesce(jsonb_array_length(art->'crear'), 0), 'articulos_cambian', coalesce(jsonb_array_length(art->'cambiar'), 0),
        'articulos_baja', coalesce(jsonb_array_length(art->'bajas'), 0), 'reemplazar', p_reemplazar));
    hecho := true;
  exception when sqlstate 'CATPR' then null;
  end;
  return jsonb_build_object('errores', errores, 'avisos', avisos, 'articulos', art, 'no_traspasables', notras, 'ajenas', ajenas,
                            'surtido', res, 'inventario', inv, 'aplicado', hecho);
end $$;

revoke execute on function public.txt_norm(text) from public, anon;
grant execute on function public.txt_norm(text) to authenticated;
revoke execute on function public.catalogo_importar(jsonb, jsonb, uuid, boolean, boolean, boolean, timestamptz, jsonb) from public, anon;
grant execute on function public.catalogo_importar(jsonb, jsonb, uuid, boolean, boolean, boolean, timestamptz, jsonb) to authenticated;
