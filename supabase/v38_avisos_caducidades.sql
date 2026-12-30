-- =====================================================================
--  v38 · Avisos de caducidades
--  · Al marcar una caducidad como resuelta, notificación push a los demás de ese restaurante.
--  · Cada mañana a las 8:00 (hora de Palma), una notificación con lo caducado sin resolver y lo
--    que caduca hoy, mañana o pasado (lo mismo que cuenta el número de la pestaña Caducidades).
--    Si no hay nada, no se envía nada.
--  · Los recibe quien puede ver las caducidades del restaurante (equipo con el permiso y
--    supervisor) y los maestros. La cuenta de almacén, no.
--  · Usa pg_cron para la tarea diaria. Se puede ejecutar dos veces.
-- =====================================================================
create or replace function public.caducidades_gente(p_restaurante uuid)
returns uuid[] language sql security definer stable set search_path = public as $$
  select array_agg(distinct u) from (
    select a.user_id u from accesos a where a.restaurante_id = p_restaurante
       and (a.tipo = 'supervisor' or (a.tipo = 'restaurante' and coalesce((a.permisos->>'caducidades')::boolean, false)))
    union select owner_id from restaurantes where id = p_restaurante and owner_id is not null
    union select user_id from superadmins) s
   where u is distinct from auth.uid()
$$;

-- ---------- Al resolver ----------
create or replace function public.push_caducidad_resuelta()
returns trigger language plpgsql security definer set search_path = public as $$
declare dest uuid[]; rn text;
begin
  dest := caducidades_gente(new.restaurante_id);
  if dest is null then return null; end if;
  select nombre into rn from restaurantes where id = new.restaurante_id;
  perform avisar_push(dest, 'Caducidad resuelta · ' || coalesce(rn, ''),
    left(new.producto, 120)
      || coalesce(' · ' || replace(trim_scale(new.cantidad)::text, '.', ',') || coalesce(' ' || nullif(new.unidad, ''), ''), '')
      || ' · caducidad ' || to_char(new.fecha, 'DD/MM/YYYY')
      || coalesce(E'\nResuelta por ' || nullif(new.resuelto_por_nombre, ''), ''),
    'caducidad-' || new.id);
  return null;
exception when others then
  raise warning 'push_caducidad_resuelta: %', sqlerrm;   -- un fallo de avisos nunca impide resolver
  return null;
end $$;
drop trigger if exists push_caducidad_resuelta on public.caducidades;
create trigger push_caducidad_resuelta after update on public.caducidades for each row
  when (new.estado = 'resuelto' and old.estado is distinct from 'resuelto')
  execute function public.push_caducidad_resuelta();

-- ---------- Cada mañana ----------
-- pg_cron va en hora UTC: la tarea se lanza a las 6:00 y a las 7:00 UTC, y solo sigue la que
-- cae a las 8 en Palma. Así no hay que tocarla con el cambio de hora.
create or replace function public.caducidades_aviso_diario(p_ahora timestamptz default now())
returns integer language plpgsql security definer set search_path = public as $$
declare m record; n integer := 0; hoy date := (p_ahora at time zone 'Europe/Madrid')::date;
begin
  if extract(hour from p_ahora at time zone 'Europe/Madrid') <> 8 then return 0; end if;
  for m in
    with pend as (
      select c.restaurante_id, c.producto, c.fecha - hoy as dias,
             row_number() over (partition by c.restaurante_id order by c.fecha, c.producto) as orden
        from caducidades c join restaurantes r on r.id = c.restaurante_id and r.activo
       where c.estado = 'pendiente' and c.fecha <= hoy + 2),
    por_local as (
      select p.restaurante_id, r.nombre,
             concat_ws(' · ',
               case count(*) filter (where dias < 0) when 0 then null when 1 then '1 caducado sin resolver'
                 else count(*) filter (where dias < 0) || ' caducados sin resolver' end,
               case count(*) filter (where dias = 0) when 0 then null else count(*) filter (where dias = 0) || ' para hoy' end,
               case count(*) filter (where dias = 1) when 0 then null else count(*) filter (where dias = 1) || ' para mañana' end,
               case count(*) filter (where dias = 2) when 0 then null else count(*) filter (where dias = 2) || ' para pasado mañana' end) as cuenta,
             string_agg(left(p.producto, 40), ', ' order by orden) filter (where orden <= 3)
               || case when count(*) > 3 then ' y ' || count(*) - 3 || ' más' else '' end as productos
        from pend p join restaurantes r on r.id = p.restaurante_id
       group by p.restaurante_id, r.nombre),
    por_usuario as (
      select u.user_id,
             case when count(*) = 1 then 'Caducidades · ' || min(l.nombre) else 'Caducidades · ' || count(*) || ' locales' end as titulo,
             case when count(*) = 1 then min(l.cuenta || E'\n' || l.productos)
                  else string_agg(l.nombre || ': ' || l.cuenta, E'\n' order by l.nombre) end as cuerpo
        from por_local l cross join lateral unnest(caducidades_gente(l.restaurante_id)) as u(user_id)
       group by u.user_id)
    select titulo, cuerpo, array_agg(user_id) as usuarios from por_usuario group by titulo, cuerpo
  loop
    perform avisar_push(m.usuarios, m.titulo, m.cuerpo, 'caducidades-dia');
    n := n + 1;
  end loop;
  return n;
end $$;

-- Solo las usa la base
revoke all on function public.caducidades_gente(uuid)                 from public, anon, authenticated;
revoke all on function public.push_caducidad_resuelta()               from public, anon, authenticated;
revoke all on function public.caducidades_aviso_diario(timestamptz)   from public, anon, authenticated;

-- Tarea programada (con el mismo nombre se actualiza, no se duplica). En las pruebas no hay pg_cron.
-- Para quitarla: select cron.unschedule('caducidades-aviso-diario');
do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron with schema pg_catalog;
    perform cron.schedule('caducidades-aviso-diario', '0 6,7 * * *', 'select public.caducidades_aviso_diario()');
  end if;
end $$;
