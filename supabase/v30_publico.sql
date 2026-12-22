-- =====================================================================
--  v30 · Seguridad (fase 3): lo que está abierto al público
--  Idempotente: se puede ejecutar varias veces.
--
--  1. Alta de restaurantes: límite por conexión y respuestas que no dicen si un correo ya tiene cuenta.
--  2. Fotos de mermas y averías privadas: se ven con un enlace que caduca y solo con permiso.
-- =====================================================================
create table if not exists public.intentos_publicos (
  id bigint generated always as identity primary key,
  origen text not null,              -- huella de la conexión, no la dirección
  accion text not null,
  at timestamptz not null default now()
);
create index if not exists intentos_publicos_idx on public.intentos_publicos (accion, origen, at);
alter table public.intentos_publicos enable row level security;
revoke all on public.intentos_publicos from anon, authenticated;

-- Apunta el intento y dice si esta conexión se ha pasado. Los intentos se borran al día.
create or replace function public.demasiados_intentos(p_accion text, p_max integer, p_plazo interval)
returns boolean language plpgsql security definer set search_path = public as $$
declare h json; ip text; o text;
begin
  begin h := nullif(current_setting('request.headers', true), '')::json; exception when others then h := null; end;
  ip := coalesce(h->>'cf-connecting-ip', h->>'x-real-ip', split_part(h->>'x-forwarded-for', ',', 1));
  if coalesce(ip, '') = '' then return false; end if;
  o := md5('wareorders:' || ip);
  delete from intentos_publicos where at < now() - interval '1 day';
  if (select count(*) from intentos_publicos where accion = p_accion and origen = o and at > now() - p_plazo) >= p_max then return true; end if;
  insert into intentos_publicos (origen, accion) values (o, p_accion);
  return false;
end $$;
revoke execute on function public.demasiados_intentos(text, integer, interval) from public, anon, authenticated;

create or replace function public.alta_solicitar(p_nombre text, p_correo text, p_clave text, p_logo text default null, p_color text default null)
returns json
language plpgsql security definer set search_path = public, auth, extensions as $$
declare
  nom text := trim(coalesce(p_nombre, ''));
  cor text := lower(trim(coalesce(p_correo, '')));
  a   altas_restaurante;
  h   text;
  dest uuid[];
begin
  if length(nom) < 2 or length(nom) > 80 then raise exception 'Escribe el nombre del restaurante'; end if;
  if cor !~ '^[^@\s]+@[^@\s]+\.[a-z]{2,}$' or length(cor) > 120 then raise exception 'El correo no es válido'; end if;
  if cor like '%@usuarios.pedidos.local' then raise exception 'El correo no es válido'; end if;
  perform clave_segura(p_clave, cor);
  if p_logo is not null and (p_logo !~ '^data:image/(png|jpeg|webp);base64,[A-Za-z0-9+/=]+$' or length(p_logo) > 200000) then
    raise exception 'El logo no es válido o es demasiado grande';
  end if;
  if p_color is not null and p_color !~ '^#[0-9A-Fa-f]{6}$' then raise exception 'Color no válido'; end if;
  if demasiados_intentos('alta', 5, interval '1 day')
     or (select count(*) from altas_restaurante where creado > now() - interval '1 day') >= 40
     or (select count(*) from altas_restaurante where estado = 'pendiente') >= 200 then
    raise exception 'Ahora mismo no se pueden recibir más solicitudes. Inténtalo más tarde';
  end if;
  h := crypt(p_clave, gen_salt('bf'));
  -- Con cuenta o con otra solicitud pendiente se contesta igual: así nadie averigua qué correos están registrados
  if exists (select 1 from auth.users where lower(email) = cor)
     or exists (select 1 from altas_restaurante where lower(correo) = cor and estado = 'pendiente') then
    return json_build_object('id', gen_random_uuid(), 'estado', 'pendiente');
  end if;
  insert into altas_restaurante (nombre, correo, clave_hash, logo, color)
  values (nom, cor, h, p_logo, coalesce(p_color, '#185FA5'))
  returning * into a;
  select array_agg(user_id) into dest from superadmins;
  perform avisar_push(coalesce(dest, '{}'), 'Nueva solicitud de alta', nom || ' (' || cor || ') quiere darse de alta en Wareorders. Apruébala o recházala en Administración.', 'alta');
  return json_build_object('id', a.id, 'estado', a.estado);
end $$;

create or replace function public.alta_estado(p_correo text, p_clave text)
returns json
language plpgsql security definer set search_path = public, extensions as $$
declare r json;
begin
  if demasiados_intentos('estado', 10, interval '15 minutes') then return null; end if;
  select json_build_object('estado', a.estado, 'nombre', a.nombre, 'motivo', a.motivo) into r
    from altas_restaurante a
   where lower(a.correo) = lower(trim(coalesce(p_correo, '')))
     and a.estado in ('pendiente', 'rechazada')
     and a.clave_hash is not null and a.clave_hash = crypt(coalesce(p_clave, ''), a.clave_hash)
   order by a.creado desc limit 1;
  return r;
end $$;

-- ---------- 2. Fotos de mermas y averías -----------------------------
update storage.buckets set public = false where id = 'mermas';
drop policy if exists mermas_fotos_ver on storage.objects;
create policy mermas_fotos_ver on storage.objects for select to authenticated using (bucket_id = 'mermas' and public.puede_foto_merma(name));
