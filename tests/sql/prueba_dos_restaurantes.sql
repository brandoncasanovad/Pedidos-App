-- Separación entre dos restaurantes: una fila del Bar Dos en cada tabla y nadie del Bar Uno la ve, la cambia, la borra ni la crea.
-- Recorre todas las tablas con restaurante_id, así que las que se añadan en el futuro entran solas.
begin;
\i tests/sql/_datos.sql
update accesos set permisos='{"pedidos":true,"mermas":true,"inventarios":true,"catalogo":true,"personalizar":true,"albaranes":true,"caducidades":true,"traspasos":true,"bitacora":true,"almacen":true}' where user_id='00000000-0000-0000-0000-00000000000c';
insert into auth.users(id,email,raw_user_meta_data,raw_app_meta_data) values ('00000000-0000-0000-0000-00000000000e','su@x','{}','{"usuario":"super1","tipo":"supervisor"}');
insert into accesos(user_id,restaurante_id,tipo,permisos) values ('00000000-0000-0000-0000-00000000000e','11111111-0000-0000-0000-000000000001','supervisor','{}');
create temp table t_filas(tabla text, id uuid, error text) on commit drop;

-- Una fila inventada del Bar Dos por tabla. Sin disparadores ni claves ajenas: solo se prueban las reglas de acceso.
set local session_replication_role = replica;
do $$
declare t record; c record; cols text; vals text; v text; chk text;
begin
  for t in select k.relname from pg_class k join pg_attribute a on a.attrelid=k.oid and a.attname='restaurante_id' and not a.attisdropped
            where k.relnamespace='public'::regnamespace and k.relkind='r' and k.relname not in ('accesos','restaurante_privado','enlaces','bitacora_locales') loop
    cols := ''; vals := '';
    for c in select * from information_schema.columns where table_schema='public' and table_name=t.relname and is_generated='NEVER' and is_identity='NO'
              and (column_name='restaurante_id' or (is_nullable='NO' and column_default is null)) loop
      -- Si la columna solo admite unos valores, se usa el primero
      select (regexp_match(pg_get_constraintdef(k.oid), '\(' || c.column_name || '\)?(?:::text)? = ANY \(+(?:ARRAY\[)?''([^'']+)'''))[1] into chk
        from pg_constraint k where k.conrelid=('public.'||t.relname)::regclass and k.contype='c' and pg_get_constraintdef(k.oid) ~ ('\(' || c.column_name || '\)?(::text)? = ANY') limit 1;
      v := case when c.column_name='restaurante_id' then quote_literal('11111111-0000-0000-0000-000000000002')
                when t.relname='mermas' and c.column_name='motivo' then '''01'''
                when chk is not null then quote_literal(chk)
                when c.data_type='uuid' then 'gen_random_uuid()'
                when c.data_type in ('integer','numeric','bigint','smallint') then '1'
                when c.data_type='boolean' then 'false'
                when c.data_type='date' then 'current_date'
                when c.data_type like 'timestamp%' then 'now()'
                when c.data_type in ('json','jsonb') then '''[]'''
                when c.data_type='ARRAY' then '''{}'''
                else quote_literal('x') end;
      cols := cols || ',' || quote_ident(c.column_name); vals := vals || ',' || v;
    end loop;
    begin
      execute format('insert into public.%I(%s) values (%s)', t.relname, substr(cols,2), substr(vals,2));
      insert into t_filas(tabla) values (t.relname);
    exception when others then insert into t_filas(tabla,error) values (t.relname, sqlerrm); end;
  end loop;
end $$;
-- Estas dos piden combinaciones concretas; bitacora_locales ya tiene la suya al crear el restaurante
insert into enlaces(restaurante_id,tipo,user_id) values ('11111111-0000-0000-0000-000000000002','supervisor','00000000-0000-0000-0000-00000000000b');
insert into t_filas(tabla) values ('enlaces'),('bitacora_locales');
set local session_replication_role = origin;
select pg_temp.espera(not exists (select 1 from t_filas where error is not null), 'hay una fila en cada tabla: '||coalesce((select string_agg(tabla||': '||error,' / ') from t_filas where error is not null),''));
select pg_temp.espera((select count(*) from t_filas)>=20, 'se prueban al menos 20 tablas');
grant select on t_filas to authenticated, anon;

create or replace function pg_temp.probar(quien text) returns void language plpgsql as $$
declare t record; n int; b constant text := '11111111-0000-0000-0000-000000000002'; col text;
begin
  for t in select tabla from t_filas loop
    begin execute format('select count(*) from public.%I where restaurante_id=%L', t.tabla, b) into n; exception when insufficient_privilege then n := 0; end;
    if n>0 then raise exception 'FALLO: % ve % fila(s) ajena(s) en %', quien, n, t.tabla; end if;
    begin execute format('update public.%I set restaurante_id=restaurante_id where restaurante_id=%L', t.tabla, b); get diagnostics n = row_count; exception when others then n := 0; end;
    if n>0 then raise exception 'FALLO: % cambia %', quien, t.tabla; end if;
    begin execute format('delete from public.%I where restaurante_id=%L', t.tabla, b); get diagnostics n = row_count; exception when others then n := 0; end;
    if n>0 then raise exception 'FALLO: % borra en %', quien, t.tabla; end if;
    -- Pasar una fila propia al otro restaurante
    begin execute format('update public.%I set restaurante_id=%L', t.tabla, b); get diagnostics n = row_count; exception when others then n := 0; end;
    if n>0 then raise exception 'FALLO: % pasa filas suyas al otro en %', quien, t.tabla; end if;
  end loop;
  begin select count(*) into n from restaurantes where id=b::uuid; exception when insufficient_privilege then n := 0; end;
  if n>0 then raise exception 'FALLO: % ve la ficha del otro restaurante', quien; end if;
end $$;

set local role authenticated;
select pg_temp.como('00000000-0000-0000-0000-00000000000c'); select pg_temp.probar('usuario con todos los permisos');
select pg_temp.espera((select count(*) from productos)=2,'y sí ve lo suyo');
select pg_temp.falla($$insert into productos(restaurante_id,nombre,zona) values ('11111111-0000-0000-0000-000000000002','Colado','SALA')$$,'crear un producto en el otro');
select pg_temp.falla($$insert into pedidos(restaurante_id,items) values ('11111111-0000-0000-0000-000000000002','[{"nombre":"a","cantidad":1}]')$$,'crear un pedido en el otro');
select pg_temp.como('00000000-0000-0000-0000-00000000000e'); select pg_temp.probar('supervisor del otro');
reset role; set local role anon;
select pg_temp.como(''); select pg_temp.probar('sin sesión');
reset role;

-- Funciones: ninguna que reciba un restaurante contesta con datos del otro
create or replace function pg_temp.funciones(quien text) returns void language plpgsql as $$
declare f record; args text; ok boolean; r text;
begin
  for f in select p.oid, p.proname, p.pronargs, p.pronargdefaults, p.proargtypes, p.proargnames from pg_proc p
            where p.pronamespace='public'::regnamespace and has_function_privilege('authenticated',p.oid,'execute')
              and p.prorettype<>'trigger'::regtype and p.proargnames is not null and exists (select 1 from unnest(p.proargnames[1:p.pronargs]) a where a ~ '^p_(restaurante|restaurantes|local|rest)$') loop
    select string_agg(case when f.proargnames[i+1] ~ '^p_(restaurante|local|rest)$' and f.proargtypes[i]='uuid'::regtype then quote_literal('11111111-0000-0000-0000-000000000002')||'::uuid'
                           when f.proargnames[i+1] ~ '^p_(restaurantes|restaurante)$' and f.proargtypes[i]='uuid[]'::regtype then 'array['||quote_literal('11111111-0000-0000-0000-000000000002')||'::uuid]'
                           else 'null::'||format_type(f.proargtypes[i],null) end, ',' order by i) into args from generate_series(0,f.pronargs-1) i;
    ok := true;
    begin execute format('select string_agg(x::text,'','') from public.%I(%s) x', f.proname, args) into r; exception when others then ok := false; end;
    -- Vale el error, nada, falso, cero o una lista vacía
    if ok and coalesce(r,'') !~ '^(\(?[,f0]*\)?|\[\]|\{\}|false|null)$' then insert into pg_temp.t_resp values (quien, f.proname, left(r,200)); end if;
  end loop;
end $$;
create temp table t_resp(quien text, funcion text, respuesta text) on commit drop;
grant insert, select on t_resp to authenticated;
set local role authenticated;
select pg_temp.como('00000000-0000-0000-0000-00000000000c'); select pg_temp.funciones('usuario');
select pg_temp.como('00000000-0000-0000-0000-00000000000e'); select pg_temp.funciones('supervisor');
reset role;
select pg_temp.espera(not exists (select 1 from t_resp), 'funciones que contestan sobre el otro restaurante: '||coalesce((select string_agg(distinct funcion||' → '||respuesta,' / ') from t_resp),''));
rollback;
