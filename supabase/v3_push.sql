-- ============================================================
-- v3 · Notificaciones push (web / PWA) con la app cerrada
--   Las claves VAPID y el secreto compartido viven en Supabase Vault:
--     push_vapid_publica, push_vapid_privada, push_secreto
--   (se crean una vez con vault.create_secret; nunca van en la app).
-- ============================================================
create extension if not exists pg_net with schema extensions;

create table if not exists public.push_suscripciones (
  endpoint  text primary key,
  user_id   uuid not null references auth.users(id) on delete cascade,
  p256dh    text not null,
  auth      text not null,
  creado    timestamptz not null default now()
);
create index if not exists push_suscripciones_user_idx on public.push_suscripciones (user_id);
alter table public.push_suscripciones enable row level security;
drop policy if exists push_propias on public.push_suscripciones;
create policy push_propias on public.push_suscripciones for all to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
revoke all on public.push_suscripciones from anon;
grant select, insert, update, delete on public.push_suscripciones to authenticated;

-- Configuración para la Edge Function (solo service_role)
create or replace function public.push_config()
returns json language sql security definer set search_path = public, vault stable as $$
  select json_build_object(
    'publica', (select decrypted_secret from vault.decrypted_secrets where name = 'push_vapid_publica'),
    'privada', (select decrypted_secret from vault.decrypted_secrets where name = 'push_vapid_privada'),
    'secreto', (select decrypted_secret from vault.decrypted_secrets where name = 'push_secreto'));
$$;
revoke all on function public.push_config() from public, anon, authenticated;
grant execute on function public.push_config() to service_role;

-- Envía un aviso a una lista de usuarios (asíncrono vía pg_net; nunca bloquea el pedido)
create or replace function public.avisar_push(p_usuarios uuid[], p_titulo text, p_cuerpo text, p_tag text default null)
returns void language plpgsql security definer set search_path = public, vault, extensions as $$
declare subs json; sec text;
begin
  select json_agg(json_build_object('endpoint', s.endpoint, 'keys', json_build_object('p256dh', s.p256dh, 'auth', s.auth)))
    into subs from push_suscripciones s where s.user_id = any(p_usuarios);
  if subs is null then return; end if;
  select decrypted_secret into sec from vault.decrypted_secrets where name = 'push_secreto';
  if sec is null then return; end if;
  perform net.http_post(
    url := 'https://ugdarmnwhfpwoawxdqca.supabase.co/functions/v1/enviar-push',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secreto', sec),
    body := jsonb_build_object('subs', subs, 'titulo', p_titulo, 'cuerpo', p_cuerpo, 'tag', p_tag));
exception when others then
  raise warning 'avisar_push: %', sqlerrm;   -- un fallo de avisos nunca impide guardar el pedido
end $$;
revoke all on function public.avisar_push(uuid[], text, text, text) from public, anon, authenticated;

-- Pedido nuevo → usuarios de almacén de ese restaurante
create or replace function public.push_pedido_nuevo()
returns trigger language plpgsql security definer set search_path = public as $$
declare dest uuid[]; rnom text;
begin
  select array_agg(a.user_id) into dest from accesos a where a.restaurante_id = new.restaurante_id and a.tipo = 'almacen';
  if dest is null then return new; end if;
  select nombre into rnom from restaurantes where id = new.restaurante_id;
  perform avisar_push(dest, 'Nuevo pedido · ' || coalesce(rnom, ''),
    coalesce(new.pv_nombre, '') || ' · ' || jsonb_array_length(coalesce(new.items, '[]'::jsonb)) || ' artículos'
      || coalesce(' · ' || nullif(new.creado_por_nombre, ''), '')
      || coalesce(E'\nNota: ' || nullif(new.nota, ''), ''),
    'pedido-' || new.id);
  return new;
end $$;
drop trigger if exists push_pedido_nuevo on public.pedidos;
create trigger push_pedido_nuevo after insert on public.pedidos for each row execute function public.push_pedido_nuevo();

-- Pedido servido → quien lo hizo (o, si no consta, los usuarios del restaurante)
create or replace function public.push_pedido_servido()
returns trigger language plpgsql security definer set search_path = public as $$
declare dest uuid[];
begin
  if new.estado = 'completado' and old.estado is distinct from 'completado' then
    if new.creado_por is not null then dest := array[new.creado_por];
    else select array_agg(a.user_id) into dest from accesos a where a.restaurante_id = new.restaurante_id and a.tipo = 'restaurante';
    end if;
    if dest is not null then
      perform avisar_push(dest, 'Pedido servido',
        coalesce(new.pv_nombre, '') || ' · confirma la recepción cuando llegue', 'servido-' || new.id);
    end if;
  end if;
  return new;
end $$;
drop trigger if exists push_pedido_servido on public.pedidos;
create trigger push_pedido_servido after update of estado on public.pedidos for each row execute function public.push_pedido_servido();
