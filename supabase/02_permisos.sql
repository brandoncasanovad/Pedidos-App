-- =====================================================================
--  Pedidos · permisos para la app
--  Los proyectos de Supabase recientes no permiten por defecto que la
--  app (rol "anon") lea o escriba las tablas. Este script lo permite.
--  Ejecutar en Supabase → SQL Editor → New query → Run.
--  Es seguro volver a ejecutarlo.
-- =====================================================================

grant usage on schema public to anon, authenticated;

grant select, insert, update, delete
  on public.puntos_venta, public.areas, public.productos, public.pedidos, public.albaranes
  to anon, authenticated;

grant select on public.restaurantes to anon, authenticated;

-- Seguridad a nivel de fila: activada, con acceso para la app.
do $$
declare t text;
begin
  foreach t in array array['puntos_venta','areas','productos','pedidos','albaranes'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('drop policy if exists "app acceso" on public.%I', t);
    execute format('create policy "app acceso" on public.%I for all to anon, authenticated using (true) with check (true)', t);
  end loop;
end $$;

notify pgrst, 'reload schema';
