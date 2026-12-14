-- =====================================================================
--  v17 · Mermas por zona o todo junto, por restaurante (14/12/2026)
--  Idempotente. Pedido por Brandon: Beercode anota por zonas (encargados por área);
--  Reserva Ibérica no (un mismo equipo). null = sin decidir (la app lo pregunta).
-- =====================================================================
alter table public.restaurantes add column if not exists mermas_por_zona boolean;

create or replace function public.restaurante_mermas_zona(p_restaurante uuid, p_por_zona boolean)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not permiso(p_restaurante, 'personalizar') then raise exception 'Sin permiso'; end if;
  update restaurantes set mermas_por_zona = p_por_zona where id = p_restaurante;
end $$;
revoke execute on function public.restaurante_mermas_zona(uuid, boolean) from public, anon;
grant execute on function public.restaurante_mermas_zona(uuid, boolean) to authenticated;
