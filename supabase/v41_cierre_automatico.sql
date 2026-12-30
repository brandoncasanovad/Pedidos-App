-- =====================================================================
--  v41 · Cierre automático de turnos (30/12/2026). Idempotente.
--  · Turnos de 06:00 a 14:00 y de 14:00 a 22:00 (hora de Palma). A las 14:10 y a las 22:10 se cierra
--    solo el que nadie haya cerrado a mano. Queda «Cierre automático» en cerrado_por.
--  · Solo donde se usó la Bitácora en ese turno (alguna tarea o nota): si no, no hay relevo que pasar.
--  · Si quedan tareas sin hacer, un aviso por persona (gerente, supervisor y maestro), aunque lleve varios locales.
--  · Usa pg_cron. Si se cambian los horarios, cambiar también HORA_CIERRE_BIT en web/js/bitacora.js.
-- =====================================================================
create or replace function public.bitacora_cierre_automatico(p_ahora timestamptz default now())
returns integer language plpgsql security definer set search_path = public as $$
declare
  palma timestamp := p_ahora at time zone 'Europe/Madrid';
  f date := (palma - interval '5 hours')::date;
  tu text; l record; m record; rid uuid; n int; cerrados int := 0; pend jsonb := '[]';
begin
  tu := case when palma::time >= time '14:10' and palma::time < time '15:00' then 'apertura'
             when palma::time >= time '22:10' and palma::time < time '23:00' then 'cierre' end;
  if tu is null then return 0; end if;
  for l in select b.id from bitacora_locales b left join restaurantes r on r.id = b.restaurante_id left join almacenes a on a.id = b.almacen_id
            where coalesce(r.activo, a.activo) loop
    begin   -- un fallo en un local no impide cerrar los demás
      perform bitacora_generar(l.id);   -- por si nadie abrió la Bitácora ese día
      rid := null;
      insert into bitacora_relevos (restaurante_id, fecha, turno, cerrado_por)
      select l.id, f, tu, 'Cierre automático'
       where exists (select 1 from bitacora_tareas t where t.restaurante_id = l.id and t.fecha = f and t.turno = tu and not t.quitada)
          or exists (select 1 from bitacora_notas x where x.restaurante_id = l.id and x.fecha = f and x.turno = tu)
      on conflict (restaurante_id, fecha, turno) do nothing returning id into rid;
      if rid is not null then
        cerrados := cerrados + 1;
        select count(*) into n from bitacora_tareas where restaurante_id = l.id and fecha = f and turno = tu and hecha_at is null and not quitada;
        if n > 0 then pend := pend || jsonb_build_object('id', l.id, 'nombre', bitacora_local(l.id), 'n', n); end if;
      end if;
    exception when others then raise warning 'bitacora_cierre_automatico %: %', l.id, sqlerrm;
    end;
  end loop;
  begin
    for m in
      with por_usuario as (
        select u.user_id, count(*) locales, sum((p->>'n')::int) total,
               string_agg(p->>'nombre', '') nombre,
               string_agg((p->>'nombre') || ': ' || (p->>'n') || ' sin hacer', E'\n' order by p->>'nombre') detalle
          from jsonb_array_elements(pend) p cross join lateral unnest(bitacora_gente((p->>'id')::uuid, true)) u(user_id)
         group by u.user_id)
      select case when locales = 1 then 'Turno cerrado con ' || total || case when total = 1 then ' tarea' else ' tareas' end || ' sin hacer'
                  else 'Turnos cerrados con tareas sin hacer' end titulo,
             case when locales = 1 then nombre || ' · ' else '' end || initcap(tu) || ' · Cierre automático' || case when locales > 1 then E'\n' || detalle else '' end cuerpo,
             array_agg(user_id) usuarios
        from por_usuario group by 1, 2
    loop
      perform avisar_push(m.usuarios, m.titulo, m.cuerpo, 'cierre-auto-' || f || '-' || tu);
    end loop;
  exception when others then raise warning 'bitacora_cierre_automatico, avisos: %', sqlerrm;   -- los turnos quedan cerrados igual
  end;
  return cerrados;
end $$;
revoke all on function public.bitacora_cierre_automatico(timestamptz) from public, anon, authenticated;

-- pg_cron va en hora UTC: se lanza a las horas de verano y de invierno, y la función solo sigue en la que toca en Palma.
-- Para quitarla: select cron.unschedule('bitacora-cierre-automatico');
do $$
begin
  if exists (select 1 from pg_available_extensions where name = 'pg_cron') then
    create extension if not exists pg_cron with schema pg_catalog;
    perform cron.schedule('bitacora-cierre-automatico', '10 12,13,20,21 * * *', 'select public.bitacora_cierre_automatico()');
  end if;
end $$;
