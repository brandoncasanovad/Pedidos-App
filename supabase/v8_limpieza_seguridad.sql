-- v8 · Limpieza de seguridad (avisos del revisor de Supabase)
-- Idempotente: se puede ejecutar varias veces.
-- No cambia el comportamiento de la app:
--   * Fija search_path en tres funciones que no lo tenían.
--   * Las funciones de trigger no las tiene que llamar nadie por la API:
--     los triggers se ejecutan igual sin permiso EXECUTE.
--   * puede_foto solo la usan las políticas de Storage de usuarios con sesión.

-- 1. search_path fijo
alter function public.email_de_usuario(text) set search_path = public;
alter function public.marcar_item(uuid, integer, text) set search_path = public;
alter function public.marcar_todo(uuid, text) set search_path = public;

-- 2. Funciones de trigger: fuera de la API para todos
revoke execute on function public.caducidad_autor()     from public, anon, authenticated;
revoke execute on function public.pedido_autor()        from public, anon, authenticated;
revoke execute on function public.push_incidencia()     from public, anon, authenticated;
revoke execute on function public.push_pedido_nuevo()   from public, anon, authenticated;
revoke execute on function public.push_pedido_servido() from public, anon, authenticated;

-- 3. puede_foto: solo usuarios con sesión (lo usan las políticas de Storage)
revoke execute on function public.puede_foto(text) from public, anon;
grant  execute on function public.puede_foto(text) to authenticated;
