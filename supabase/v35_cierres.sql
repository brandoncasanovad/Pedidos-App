-- =====================================================================
--  v35 · Seguridad: menos superficie
--  Idempotente: se puede ejecutar varias veces.
--
--  1. Se cierran al público las funciones que la web no llama (otras funciones de la base las siguen usando por dentro).
--  2. Se retira el PIN de ajustes: cambiar los ajustes depende solo del permiso «personalizar».
--  3. Se quitan permisos de tabla que Supabase da de serie y la app no usa (vaciar tablas, disparadores y referencias).
-- =====================================================================

-- ---------- 1. Funciones que la web no llama -------------------------
-- No quitar el permiso a permiso, puede_acceder, bitacora_permiso, es_superadmin, es_de_la_plataforma, ve_traspaso,
-- puede_foto, puede_foto_merma, yo ni nombre_usuario: la web no las llama, pero las reglas de acceso sí.
revoke execute on function
  public.admin_asignar_dueno(text, uuid),
  public.admin_asignar_maestro(text, uuid),
  public.admin_quitar_maestro(text, uuid),
  public.articulos_importar(jsonb),
  public.mermas_exportadas(uuid[]),
  public.mi_restaurante(),
  public.almacen_de(uuid),
  public.es_almacen_de(uuid),
  public.es_maestro_de(uuid)
from public, anon, authenticated;

-- ---------- 2. Ajustes sin PIN ---------------------------------------
-- Se mantienen los parámetros del PIN para no romper las pantallas ya abiertas, pero no se usan ni se guardan.
create or replace function public.guardar_ajustes(
  p_restaurante uuid, p_pin text,
  p_nombre text, p_color text, p_logo text, p_modulos jsonb,
  p_pin_nuevo text default null)
returns public.restaurantes
language plpgsql security definer set search_path = public as $$
declare r public.restaurantes;
begin
  if not coalesce(permiso(p_restaurante, 'personalizar'), false) then
    raise exception 'No tienes permiso para cambiar los ajustes';
  end if;
  update restaurantes
     set nombre   = coalesce(nullif(trim(p_nombre), ''), nombre),
         color    = coalesce(nullif(trim(p_color), ''), color),
         logo_url = p_logo,
         modulos  = coalesce(p_modulos, modulos)
   where id = p_restaurante
  returning * into r;
  return r;
end $$;
revoke execute on function public.guardar_ajustes(uuid, text, text, text, text, jsonb, text) from public, anon;
grant execute on function public.guardar_ajustes(uuid, text, text, text, text, jsonb, text) to authenticated;
revoke execute on function public.comprobar_pin(uuid, text), public.tiene_pin(uuid) from public, anon, authenticated;

-- ---------- 3. Permisos de tabla de serie ----------------------------
revoke truncate, references, trigger on all tables in schema public from anon, authenticated;
alter default privileges in schema public revoke truncate, references, trigger on tables from anon, authenticated;

notify pgrst, 'reload schema';
