-- =====================================================================
--  v22 · «Cargado en SAP» en los históricos (22/12/2026). Idempotente.
--  Mermas (jornada), inventarios, traspasos y albaranes. Guarda quién y cuándo; se puede quitar.
--  Si un inventario se reabre, deja de estar cargado: hay que volver a llevarlo a SAP.
-- =====================================================================
do $$ declare t text; begin
  foreach t in array array['mermas_jornadas', 'inventarios', 'traspasos', 'albaranes'] loop
    execute format('alter table public.%I add column if not exists sap_at timestamptz, add column if not exists sap_por text', t);
  end loop;
end $$;

create or replace function public.sap_marcar(p_tipo text, p_id uuid, p_cargado boolean default true, p_persona text default null)
returns json language plpgsql security definer set search_path = public as $$
declare quien text := coalesce(nullif(trim(coalesce(p_persona, '')), ''), nombre_usuario()); rid uuid; listo boolean; cuando timestamptz;
begin
  if p_tipo = 'merma' then
    select restaurante_id, estado = 'cerrada' into rid, listo from mermas_jornadas where id = p_id;
  elsif p_tipo = 'inventario' then
    select restaurante_id, estado = 'cerrado' into rid, listo from inventarios where id = p_id;
  elsif p_tipo = 'traspaso' then
    select origen_id, anulado_at is null into rid, listo from traspasos where id = p_id;   -- lo carga quien envía
  elsif p_tipo = 'albaran' then
    select restaurante_id, true into rid, listo from albaranes where id = p_id;
  else raise exception 'Tipo no válido'; end if;
  if rid is null or not permiso(rid, case p_tipo when 'merma' then 'mermas' when 'inventario' then 'inventarios' when 'traspaso' then 'traspasos' else 'albaranes' end) then
    raise exception 'Sin permiso';
  end if;
  if p_cargado and not listo then raise exception 'Solo se marca como cargado lo que está cerrado y sin anular'; end if;
  cuando := case when p_cargado then now() end; quien := case when p_cargado then quien end;
  execute format('update %I set sap_at = $1, sap_por = $2 where id = $3 and (sap_at is null) = $4',
    case p_tipo when 'merma' then 'mermas_jornadas' when 'inventario' then 'inventarios' when 'traspaso' then 'traspasos' else 'albaranes' end)
    using cuando, quien, p_id, p_cargado;   -- si ya estaba así, se respeta quién lo marcó primero
  if p_tipo = 'merma' then select sap_at, sap_por into cuando, quien from mermas_jornadas where id = p_id;
  elsif p_tipo = 'inventario' then select sap_at, sap_por into cuando, quien from inventarios where id = p_id;
  elsif p_tipo = 'traspaso' then select sap_at, sap_por into cuando, quien from traspasos where id = p_id;
  else select sap_at, sap_por into cuando, quien from albaranes where id = p_id; end if;
  return json_build_object('sap_at', cuando, 'sap_por', quien);
end $$;
revoke execute on function public.sap_marcar(text, uuid, boolean, text) from public, anon;
grant execute on function public.sap_marcar(text, uuid, boolean, text) to authenticated;

create or replace function public.inventario_sap_reabrir()
returns trigger language plpgsql set search_path = public as $$
begin
  if old.estado = 'cerrado' and new.estado <> 'cerrado' then new.sap_at := null; new.sap_por := null; end if;
  return new;
end $$;
revoke execute on function public.inventario_sap_reabrir() from public, anon, authenticated;
drop trigger if exists inventario_sap_reabrir on public.inventarios;
create trigger inventario_sap_reabrir before update of estado on public.inventarios for each row execute function public.inventario_sap_reabrir();
