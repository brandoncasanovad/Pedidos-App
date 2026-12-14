-- =====================================================================
--  v18 · Borrar del histórico (solo el maestro) · 14/12/2026
--  Idempotente. Pedido por Brandon: poder borrar jornadas de mermas, pedidos (con su albarán),
--  inventarios y traspasos desde los históricos. Queda anotado en el historial de administración.
-- =====================================================================
create or replace function public.historico_borrar(p_tipo text, p_id uuid)
returns void language plpgsql security definer set search_path = public as $$
declare d jsonb;
begin
  if not es_superadmin() then raise exception 'Solo el maestro puede borrar del histórico'; end if;
  if p_tipo = 'merma' then
    select jsonb_build_object('restaurante', r.nombre, 'fecha', j.fecha, 'lineas', (select count(*) from mermas m where m.jornada_id = j.id))
      into d from mermas_jornadas j join restaurantes r on r.id = j.restaurante_id where j.id = p_id;
    if d is null then raise exception 'No existe esa jornada'; end if;
    delete from mermas_aportes where merma_id in (select id from mermas where jornada_id = p_id);
    delete from mermas where jornada_id = p_id;
    delete from mermas_jornadas where id = p_id;
  elsif p_tipo = 'pedido' then
    select jsonb_build_object('restaurante', r.nombre, 'fecha', p.creado, 'albaran', (select string_agg(a.numero, ', ') from albaranes a where a.pedido_id = p.id))
      into d from pedidos p join restaurantes r on r.id = p.restaurante_id where p.id = p_id;
    if d is null then raise exception 'No existe ese pedido'; end if;
    update faltantes set albaran_id = null where albaran_id in (select id from albaranes where pedido_id = p_id);
    delete from albaranes where pedido_id = p_id;
    delete from pedidos where id = p_id;
  elsif p_tipo = 'inventario' then
    select jsonb_build_object('restaurante', r.nombre, 'ubicacion', i.ubicacion_nombre, 'fecha', i.fecha, 'estado', i.estado)
      into d from inventarios i join restaurantes r on r.id = i.restaurante_id where i.id = p_id;
    if d is null then raise exception 'No existe ese inventario'; end if;
    delete from inventarios where id = p_id;   -- las líneas se borran en cascada
  elsif p_tipo = 'traspaso' then
    select jsonb_build_object('de', t.origen_nombre, 'a', t.destino_nombre, 'fecha', t.creado, 'lineas', (select count(*) from traspaso_lineas l where l.traspaso_id = t.id))
      into d from traspasos t where t.id = p_id;
    if d is null then raise exception 'No existe ese traspaso'; end if;
    delete from traspasos where id = p_id;     -- las líneas se borran en cascada
  else
    raise exception 'Tipo no válido';
  end if;
  perform registrar_admin('borrar_historico', p_tipo, d);
end $$;
revoke execute on function public.historico_borrar(text, uuid) from public, anon;
grant execute on function public.historico_borrar(text, uuid) to authenticated;
