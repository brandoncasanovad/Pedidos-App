-- =====================================================================
--  v19 · Importar el Excel oficial del catálogo desde la app (22/12/2026)
--  Idempotente: se puede ejecutar varias veces.
--
--  catalogo_importar(...): hojas «Articulos» y «Surtido» del Excel oficial.
--   · Maestro (p_restaurante null): las dos hojas, todos los restaurantes.
--   · Restaurante (permiso «catalogo») o maestro dentro de uno: solo su Surtido.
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

create or replace function public.catalogo_importar(
  p_articulos jsonb default '[]', p_surtido jsonb default '[]', p_restaurante uuid default null,
  p_aplicar boolean default false, p_sobrescribir boolean default false, p_reemplazar boolean default false,
  p_descargado timestamptz default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  art jsonb; errores jsonb := '[]'; avisos jsonb := '[]'; res jsonb; x jsonb; n int; notras int := 0; ajenas int := 0;
  hecho boolean := false; lim constant int := 300;
begin
  p_articulos := coalesce(p_articulos, '[]'); p_surtido := coalesce(p_surtido, '[]');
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

    -- ---------- Hoja Surtido: leer y validar ----------
    drop table if exists pg_temp.ci_f, pg_temp.ci_r, pg_temp.ci_d, pg_temp.ci_e;
    create temp table ci_r on commit drop as
      select id, nombre, txt_norm(nombre) k from restaurantes
       where activo and (p_restaurante is null or id = p_restaurante);
    create temp table ci_f on commit drop as
      select coalesce((e->>'fila')::int, o::int) fila, nullif(trim(e->>'id_sap'), '') sap, nullif(trim(e->>'nombre'), '') nom,
             nullif(trim(e->>'restaurante'), '') rest, nullif(trim(e->>'zona'), '') zona,
             nullif(trim(e->>'area_pedidos'), '') aped, nullif(trim(e->>'area_mermas'), '') amer,
             nullif(replace(trim(e->>'stock'), ',', '.'), '') stock, null::uuid articulo, null::text motivo
        from jsonb_array_elements(p_surtido) with ordinality t(e, o);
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
    update ci_f set motivo = 'Falta el área: rellena AREA_PEDIDOS, AREA_MERMAS o las dos' where motivo is null and aped is null and amer is null;
    update ci_f set motivo = format('STOCK_OBJETIVO no es un número: «%s»', stock) where motivo is null and stock !~ '^\d+(\.\d+)?$';
    update ci_f f set motivo = format('El restaurante «%s» no existe', f.rest)
     where motivo is null and rest is not null and not exists (select 1 from ci_r r where r.k = txt_norm(f.rest));
    update ci_f f set motivo = format('La zona «%s» no existe en %s', f.zona, s.faltan)
      from (select g.fila, string_agg(r.nombre, ', ' order by r.nombre) faltan from ci_f g join ci_r r on g.rest is null or r.k = txt_norm(g.rest)
             where g.zona is not null and not exists (select 1 from zonas z where z.restaurante_id = r.id and txt_norm(z.nombre) = txt_norm(g.zona))
             group by g.fila) s
     where s.fila = f.fila and f.motivo is null;
    update ci_f f set motivo = format('%s no tiene zonas creadas', r.nombre)
      from ci_r r where f.motivo is null and f.zona is null and (f.rest is null or r.k = txt_norm(f.rest)) and not exists (select 1 from zonas z where z.restaurante_id = r.id);
    select errores || coalesce(jsonb_agg(jsonb_build_object('hoja', 'Surtido', 'fila', fila, 'nombre', coalesce(nom, sap), 'motivo', motivo) order by fila), '[]')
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
       where v.area is not null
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

    if not p_aplicar then raise exception using errcode = 'CATPR', message = 'vista previa'; end if;
    perform registrar_admin('importar_catalogo', case when p_restaurante is null then 'Catálogo maestro' else (select nombre from ci_r) end,
      jsonb_build_object('restaurantes', res->'restaurantes', 'nuevos', res->'n_nuevos', 'cambian', res->'n_cambian', 'quitan', res->'n_quitan',
        'articulos_nuevos', coalesce(jsonb_array_length(art->'crear'), 0), 'articulos_cambian', coalesce(jsonb_array_length(art->'cambiar'), 0),
        'articulos_baja', coalesce(jsonb_array_length(art->'bajas'), 0), 'reemplazar', p_reemplazar));
    hecho := true;
  exception when sqlstate 'CATPR' then null;
  end;
  return jsonb_build_object('errores', errores, 'avisos', avisos, 'articulos', art, 'no_traspasables', notras, 'ajenas', ajenas,
                            'surtido', res, 'aplicado', hecho);
end $$;

revoke execute on function public.txt_norm(text) from public, anon;
grant execute on function public.txt_norm(text) to authenticated;
revoke execute on function public.catalogo_importar(jsonb, jsonb, uuid, boolean, boolean, boolean, timestamptz) from public, anon;
grant execute on function public.catalogo_importar(jsonb, jsonb, uuid, boolean, boolean, boolean, timestamptz) to authenticated;
