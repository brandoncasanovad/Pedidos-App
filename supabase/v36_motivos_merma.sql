-- =====================================================================
--  v36 · Motivos de merma: los 12 de SAP, con su descripción
--  · Se añade el 12 y se rellenan las descripciones de la lista de SAP.
--  · En SAP todos restan menos el 09 (Corrección Merma), que suma. El signo lo pone SAP según
--    el código: la app sigue guardando y exportando la cantidad en positivo.
--  · No toca ninguna merma anotada. Se puede ejecutar dos veces: solo rellena las descripciones
--    vacías (o iguales salvo mayúsculas), así que respeta las que cambie después el maestro.
-- =====================================================================
alter table public.mermas_motivos drop constraint if exists mermas_motivos_codigo_check;
alter table public.mermas_motivos add constraint mermas_motivos_codigo_check check (codigo ~ '^(0[1-9]|1[0-2])$');
alter table public.mermas drop constraint if exists mermas_motivo_check;
alter table public.mermas add constraint mermas_motivo_check check (motivo ~ '^(0[1-9]|1[0-2])$') not valid;

insert into public.mermas_motivos as m (codigo, descripcion) values
  ('01', 'Robo'), ('02', 'Rotura'), ('03', 'Caducidad'), ('04', 'Degustación'),
  ('05', 'Siniestros'), ('06', 'Regalo'), ('07', 'Merma'), ('08', 'Desperdicio'),
  ('09', 'Corrección Merma'), ('10', 'Consumo aceite'), ('11', 'Consumibles mesa'), ('12', 'Traspaso ECI (-)')
on conflict (codigo) do update set descripcion = excluded.descripcion, actualizado = now()
  where m.descripcion is null or (lower(m.descripcion) = lower(excluded.descripcion) and m.descripcion <> excluded.descripcion);

-- Igual que en la v13, pero admite el motivo 12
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
  if cid is not null then
    select m2.* into m from mermas_aportes ap join mermas m2 on m2.id = ap.merma_id where ap.cliente_id = cid;
    if m.id is not null then return json_build_object('id', m.id, 'cantidad', m.cantidad, 'sumado', false, 'repetido', true); end if;
  end if;
  if coalesce(q, 0) <= 0 then raise exception 'Indica la cantidad'; end if;
  if coalesce(p->>'motivo', '') !~ '^(0[1-9]|1[0-2])$' then raise exception 'Elige el motivo (01–12)'; end if;
  aid := coalesce(nullif(p->>'articulo_id', '')::uuid, articulo_de(p->>'nombre'));
  select * into a from articulos where id = aid;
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
