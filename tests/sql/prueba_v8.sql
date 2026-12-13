-- Prueba v8: permisos y search_path tras la limpieza de seguridad
do $$
declare f text;
begin
  foreach f in array array['public.caducidad_autor()','public.pedido_autor()','public.push_incidencia()',
                           'public.push_pedido_nuevo()','public.push_pedido_servido()'] loop
    if has_function_privilege('anon', f, 'execute') or has_function_privilege('authenticated', f, 'execute') then
      raise exception 'fallo: % sigue ejecutable desde la API', f;
    end if;
  end loop;
  if has_function_privilege('anon', 'public.puede_foto(text)', 'execute') then
    raise exception 'fallo: anon puede ejecutar puede_foto';
  end if;
  if not has_function_privilege('authenticated', 'public.puede_foto(text)', 'execute') then
    raise exception 'fallo: authenticated ya no puede ejecutar puede_foto';
  end if;
  if exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
              where n.nspname = 'public' and p.proname in ('email_de_usuario','marcar_item','marcar_todo')
                and not coalesce(array_to_string(p.proconfig, ',') like '%search_path=%', false)) then
    raise exception 'fallo: falta search_path';
  end if;
  if not has_function_privilege('authenticated', 'public.marcar_item(uuid,integer,text)', 'execute') then
    raise exception 'fallo: authenticated ya no puede marcar_item';
  end if;
end $$;
