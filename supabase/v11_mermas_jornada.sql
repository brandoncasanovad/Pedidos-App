-- =====================================================================
--  v11 · Mermas con jornada (libreta del día), motivos 01–11 y correo por restaurante
--  Idempotente: se puede ejecutar varias veces.
--
--  · MOTIVOS: códigos fijos 01–11 (los de SAP). La descripción es opcional y la edita el maestro.
--  · JORNADA: una libreta abierta por restaurante, en la que escriben varias personas a la vez.
--  · LÍNEAS: dentro de la misma zona, el mismo artículo con el mismo motivo (y formato) SE SUMA a la
--    línea que ya hay; otro motivo es otra línea. Cada zona lleva sus propias líneas.
--    La suma la hace la base de una en una (nunca se pierde una suma aunque dos personas anoten a la vez)
--    y cada aportación queda guardada aparte (quién, cuánto, cuándo, nota y foto) en mermas_aportes.
--    Si nadie la cierra, se cierra sola la primera vez que alguien usa Mermas otro día.
--  · SIN DUPLICADOS: cada apunte lleva un id del dispositivo (cliente_id); si se reenvía
--    al volver la red, no se repite.
--  · PERSONA: el nombre de «¿Quién eres?» queda en cada apunte.
-- =====================================================================

-- ---------- Motivos 01–11 ----------
create table if not exists public.mermas_motivos (
  codigo          text primary key check (codigo ~ '^(0[1-9]|1[01])$'),
  descripcion     text,
  actualizado     timestamptz not null default now(),
  actualizado_por text
);
insert into public.mermas_motivos (codigo)
select lpad(n::text, 2, '0') from generate_series(1, 11) n on conflict do nothing;
alter table public.mermas_motivos enable row level security;
revoke all on public.mermas_motivos from anon, authenticated;
grant select on public.mermas_motivos to authenticated;
drop policy if exists "leer" on public.mermas_motivos;
create policy "leer" on public.mermas_motivos for select to authenticated using (true);

create or replace function public.motivo_merma_guardar(p_codigo text, p_descripcion text)
returns void language plpgsql security definer set search_path = public as $$
begin
  if not es_superadmin() then raise exception 'Solo el maestro cambia los motivos'; end if;
  update mermas_motivos set descripcion = nullif(trim(coalesce(p_descripcion, '')), ''), actualizado = now(), actualizado_por = nombre_usuario()
   where codigo = p_codigo;
  if not found then raise exception 'Código de motivo no válido'; end if;
end $$;

-- ---------- Correo de mermas por restaurante ----------
alter table public.restaurantes add column if not exists correo_mermas text;
create or replace function public.restaurante_correo_mermas(p_restaurante uuid, p_correo text)
returns void language plpgsql security definer set search_path = public as $$
declare c text := lower(nullif(trim(coalesce(p_correo, '')), ''));
begin
  if not permiso(p_restaurante, 'personalizar') then raise exception 'Sin permiso'; end if;
  if c is not null and c !~ '^[^@\s]+@[^@\s]+\.[a-z]{2,}(\s*[,;]\s*[^@\s]+@[^@\s]+\.[a-z]{2,})*$' then raise exception 'Correo no válido'; end if;
  update restaurantes set correo_mermas = c where id = p_restaurante;
end $$;

-- ---------- Jornadas ----------
create table if not exists public.mermas_jornadas (
  id             uuid primary key default gen_random_uuid(),
  restaurante_id uuid not null references public.restaurantes(id) on delete cascade,
  fecha          date not null,
  estado         text not null default 'abierta' check (estado in ('abierta', 'cerrada')),
  abierta_at     timestamptz not null default now(),
  cerrada_at     timestamptz,
  cerrada_por    text,
  automatico     boolean not null default false,
  enviada_at     timestamptz,
  enviada_por    text
);
-- Una sola jornada abierta por restaurante (aunque dos zonas empiecen a la vez)
create unique index if not exists mermas_jornada_abierta_idx on public.mermas_jornadas (restaurante_id) where estado = 'abierta';
create index if not exists mermas_jornadas_rest_idx on public.mermas_jornadas (restaurante_id, fecha desc);
alter table public.mermas_jornadas enable row level security;
revoke all on public.mermas_jornadas from anon, authenticated;
grant select on public.mermas_jornadas to authenticated;
drop policy if exists "leer" on public.mermas_jornadas;
create policy "leer" on public.mermas_jornadas for select to authenticated using (public.permiso(restaurante_id, 'mermas'));

create or replace function public.hoy_madrid()
returns date language sql stable set search_path = public as $$ select (now() at time zone 'Europe/Madrid')::date $$;

-- Cierra las jornadas de días anteriores que nadie cerró
create or replace function public.mermas_cierre_automatico(p_restaurante uuid)
returns void language sql security definer set search_path = public as $$
  update mermas_jornadas set estado = 'cerrada', cerrada_at = now(), cerrada_por = 'Cierre automático', automatico = true
   where restaurante_id = p_restaurante and estado = 'abierta' and fecha < hoy_madrid()
$$;
revoke execute on function public.mermas_cierre_automatico(uuid) from public, anon, authenticated;

-- La jornada de hoy (cierra las atrasadas; no crea ninguna si no hay que anotar)
create or replace function public.jornada_actual(p_restaurante uuid)
returns json language plpgsql security definer set search_path = public as $$
declare j mermas_jornadas;
begin
  if not permiso(p_restaurante, 'mermas') then raise exception 'No tienes permiso de mermas'; end if;
  perform mermas_cierre_automatico(p_restaurante);
  select * into j from mermas_jornadas where restaurante_id = p_restaurante and estado = 'abierta';
  if j.id is null then
    select * into j from mermas_jornadas where restaurante_id = p_restaurante and fecha = hoy_madrid() order by abierta_at desc limit 1;
  end if;
  return case when j.id is null then null else row_to_json(j) end;
end $$;

-- Para anotar: la abierta, o se abre una nueva
create or replace function public.jornada_para_anotar(p_restaurante uuid)
returns uuid language plpgsql security definer set search_path = public as $$
declare jid uuid;
begin
  perform mermas_cierre_automatico(p_restaurante);
  select id into jid from mermas_jornadas where restaurante_id = p_restaurante and estado = 'abierta';
  if jid is null then
    insert into mermas_jornadas (restaurante_id, fecha) values (p_restaurante, hoy_madrid())
      on conflict (restaurante_id) where estado = 'abierta' do nothing;
    select id into jid from mermas_jornadas where restaurante_id = p_restaurante and estado = 'abierta';
  end if;
  return jid;
end $$;
revoke execute on function public.jornada_para_anotar(uuid) from public, anon, authenticated;

create or replace function public.jornada_cerrar(p_jornada uuid, p_persona text default null)
returns json language plpgsql security definer set search_path = public as $$
declare j mermas_jornadas;
begin
  select * into j from mermas_jornadas where id = p_jornada for update;
  if j.id is null or not permiso(j.restaurante_id, 'mermas') then raise exception 'Sin permiso'; end if;
  if j.estado = 'cerrada' then return row_to_json(j); end if;   -- otra zona la cerró a la vez: no pasa nada
  update mermas_jornadas set estado = 'cerrada', cerrada_at = now(),
         cerrada_por = coalesce(nullif(trim(coalesce(p_persona, '')), ''), nombre_usuario())
   where id = p_jornada returning * into j;
  return row_to_json(j);
end $$;

-- Excel descargado o enviado por correo: la jornada queda enviada y sus mermas exportadas
create or replace function public.jornada_enviada(p_jornada uuid)
returns integer language plpgsql security definer set search_path = public as $$
declare j mermas_jornadas; n integer;
begin
  select * into j from mermas_jornadas where id = p_jornada;
  if j.id is null or not permiso(j.restaurante_id, 'mermas') then raise exception 'Sin permiso'; end if;
  if j.estado <> 'cerrada' then raise exception 'Cierra la jornada antes de enviarla'; end if;
  update mermas_jornadas set enviada_at = coalesce(enviada_at, now()), enviada_por = coalesce(enviada_por, nombre_usuario()) where id = p_jornada;
  update mermas set exportada_at = now(), exportada_por = nombre_usuario()
   where jornada_id = p_jornada and anulada_at is null and exportada_at is null;
  get diagnostics n = row_count;
  return n;
end $$;

-- ---------- Líneas de merma y aportaciones ----------
alter table public.mermas add column if not exists jornada_id uuid references public.mermas_jornadas(id);
alter table public.mermas add column if not exists persona text;
alter table public.mermas add column if not exists cliente_id uuid;
create unique index if not exists mermas_cliente_idx on public.mermas (cliente_id) where cliente_id is not null;
create index if not exists mermas_jornada_idx on public.mermas (jornada_id);
-- Una línea viva por jornada + zona + artículo + motivo + formato: lo que coincide se suma
create unique index if not exists mermas_linea_idx on public.mermas
  (jornada_id, (coalesce(zona, '')), articulo_id, motivo, (lower(coalesce(formato, ''))))
  where anulada_at is null and jornada_id is not null;
-- Motivo: ahora el código 01–11 (las mermas antiguas, si las hubiera, se respetan)
alter table public.mermas drop constraint if exists mermas_motivo_check;
alter table public.mermas add constraint mermas_motivo_check check (motivo ~ '^(0[1-9]|1[01])$') not valid;

create table if not exists public.mermas_aportes (
  id             uuid primary key default gen_random_uuid(),
  merma_id       uuid not null references public.mermas(id) on delete cascade,
  restaurante_id uuid not null references public.restaurantes(id) on delete cascade,
  cantidad       numeric not null check (cantidad > 0),
  persona        text,
  creado_por     text,
  cliente_id     uuid unique,              -- id del dispositivo: un reenvío no suma dos veces
  fecha          timestamptz not null default now(),
  nota           text,
  foto_url       text,
  caducidad_id   uuid references public.caducidades(id) on delete set null,
  anulado_at     timestamptz, anulado_por text, anulado_motivo text
);
create index if not exists mermas_aportes_merma_idx on public.mermas_aportes (merma_id);
alter table public.mermas_aportes enable row level security;
revoke all on public.mermas_aportes from anon, authenticated;
grant select on public.mermas_aportes to authenticated;
drop policy if exists "leer" on public.mermas_aportes;
create policy "leer" on public.mermas_aportes for select to authenticated using (public.permiso(restaurante_id, 'mermas'));
do $$ begin alter publication supabase_realtime add table public.mermas_aportes; exception when duplicate_object or undefined_object then null; end $$;

drop function if exists public.merma_registrar(jsonb);
create or replace function public.merma_registrar(p jsonb)
returns json language plpgsql security definer set search_path = public as $$
declare
  r   uuid := (p->>'restaurante_id')::uuid;
  cid uuid := nullif(p->>'cliente_id', '')::uuid;
  q   numeric := (p->>'cantidad')::numeric;
  aid uuid; a articulos; m mermas; jid uuid; f timestamptz; previa numeric;
begin
  if not permiso(r, 'mermas') then raise exception 'No tienes permiso de mermas'; end if;
  -- Reenvío de una aportación que ya llegó: no se suma otra vez
  if cid is not null then
    select m2.* into m from mermas_aportes ap join mermas m2 on m2.id = ap.merma_id where ap.cliente_id = cid;
    if m.id is not null then return json_build_object('id', m.id, 'cantidad', m.cantidad, 'sumado', false, 'repetido', true); end if;
  end if;
  if coalesce(q, 0) <= 0 then raise exception 'Indica la cantidad'; end if;
  if coalesce(p->>'motivo', '') !~ '^(0[1-9]|1[01])$' then raise exception 'Elige el motivo (01–11)'; end if;
  aid := coalesce(nullif(p->>'articulo_id', '')::uuid, articulo_de(p->>'nombre'));
  select * into a from articulos where id = aid;
  jid := jornada_para_anotar(r);
  -- Hora en que se anotó en el dispositivo (si llega más tarde por falta de red), nunca en el futuro
  f := least(coalesce(nullif(p->>'fecha', '')::timestamptz, now()), now());
  if f < now() - interval '3 days' then f := now(); end if;
  -- Misma zona + artículo + motivo + formato → se suma (atómico); si no, línea nueva
  insert into mermas (restaurante_id, articulo_id, nombre, id_sap, codigo, unidad, cantidad, formato, factor, motivo, zona, nota,
                      foto_url, caducidad_id, creado_por, persona, jornada_id, fecha)
  values (r, aid, coalesce(a.nombre, trim(p->>'nombre')), a.id_sap, a.codigo, coalesce(a.unidad, 'ud'), q,
          coalesce(nullif(trim(p->>'formato'), ''), a.unidad, 'ud'), nullif(p->>'factor', '')::numeric, p->>'motivo',
          nullif(trim(p->>'zona'), ''), null, null, null, nombre_usuario(), nullif(trim(p->>'persona'), ''), jid, f)
  on conflict (jornada_id, (coalesce(zona, '')), articulo_id, motivo, (lower(coalesce(formato, ''))))
    where anulada_at is null and jornada_id is not null
  do update set cantidad = mermas.cantidad + excluded.cantidad
  returning * into m;
  insert into mermas_aportes (merma_id, restaurante_id, cantidad, persona, creado_por, cliente_id, fecha, nota, foto_url, caducidad_id)
  values (m.id, r, q, nullif(trim(p->>'persona'), ''), nombre_usuario(), cid, f,
          nullif(trim(p->>'nota'), ''), nullif(p->>'foto_url', ''), nullif(p->>'caducidad_id', '')::uuid);
  return json_build_object('id', m.id, 'cantidad', m.cantidad, 'formato', m.formato, 'sumado', m.cantidad > q, 'repetido', false);
end $$;

-- Quitar una aportación: resta de su línea (si llega a 0, la línea queda anulada)
create or replace function public.aporte_quitar(p_aporte uuid, p_motivo text default null)
returns json language plpgsql security definer set search_path = public as $$
declare ap mermas_aportes; m mermas; abierta boolean;
begin
  select * into ap from mermas_aportes where id = p_aporte;
  if ap.id is null or not permiso(ap.restaurante_id, 'mermas') then raise exception 'Sin permiso'; end if;
  if ap.anulado_at is not null then raise exception 'Ya estaba quitada'; end if;
  select * into m from mermas where id = ap.merma_id for update;   -- de una en una con las sumas
  select estado = 'abierta' into abierta from mermas_jornadas where id = m.jornada_id;
  if (m.exportada_at is not null or not coalesce(abierta, false)) and not (permiso(m.restaurante_id, 'catalogo') or es_superadmin()) then
    raise exception 'La jornada ya está cerrada: solo un responsable puede cambiarla';
  end if;
  update mermas_aportes set anulado_at = now(), anulado_por = nombre_usuario(), anulado_motivo = nullif(trim(coalesce(p_motivo, '')), '') where id = p_aporte;
  if m.cantidad - ap.cantidad <= 0 then
    update mermas set cantidad = ap.cantidad, anulada_at = now(), anulada_por = nombre_usuario(), anulada_motivo = coalesce(nullif(trim(coalesce(p_motivo, '')), ''), 'Sin aportaciones')
     where id = m.id returning * into m;
  else
    update mermas set cantidad = cantidad - ap.cantidad where id = m.id returning * into m;
  end if;
  return json_build_object('id', m.id, 'cantidad', m.cantidad, 'anulada', m.anulada_at is not null);
end $$;

-- Anular la línea entera: en la jornada abierta cualquiera con permiso de mermas; cerrada, solo un responsable
create or replace function public.merma_anular(p_id uuid, p_motivo text default null)
returns void language plpgsql security definer set search_path = public as $$
declare m mermas; abierta boolean;
begin
  select * into m from mermas where id = p_id for update;
  if not found or not permiso(m.restaurante_id, 'mermas') then raise exception 'Sin permiso'; end if;
  if m.anulada_at is not null then raise exception 'Ya estaba anulada'; end if;
  select estado = 'abierta' into abierta from mermas_jornadas where id = m.jornada_id;
  if (m.exportada_at is not null or (m.jornada_id is not null and not coalesce(abierta, false)))
     and not (permiso(m.restaurante_id, 'catalogo') or es_superadmin()) then
    raise exception 'La jornada ya está cerrada: solo un responsable puede anularla';
  end if;
  update mermas set anulada_at = now(), anulada_por = nombre_usuario(), anulada_motivo = nullif(trim(coalesce(p_motivo, '')), '') where id = p_id;
  update mermas_aportes set anulado_at = now(), anulado_por = nombre_usuario(), anulado_motivo = 'Línea anulada' where merma_id = p_id and anulado_at is null;
end $$;

-- ---------- Permisos de ejecución ----------
do $$
declare f text;
begin
  foreach f in array array[
    'public.motivo_merma_guardar(text, text)', 'public.restaurante_correo_mermas(uuid, text)',
    'public.jornada_actual(uuid)', 'public.jornada_cerrar(uuid, text)', 'public.jornada_enviada(uuid)',
    'public.merma_registrar(jsonb)', 'public.merma_anular(uuid, text)', 'public.aporte_quitar(uuid, text)'] loop
    execute format('revoke execute on function %s from public, anon', f);
    execute format('grant execute on function %s to authenticated', f);
  end loop;
end $$;
