-- =====================================================================
--  v16 · productos.uso: tercer valor 'solo_pedidos' (14/12/2026)
--  Idempotente. Pedido por Brandon: limpieza y menaje solo van en Pedidos, no en Mermas.
--  Valores: 'pedidos' = Pedidos y mermas (lo normal) · 'mermas' = solo mermas · 'solo_pedidos' = solo pedidos.
-- =====================================================================
alter table public.productos drop constraint if exists productos_uso_chk;
alter table public.productos add constraint productos_uso_chk check (uso in ('pedidos', 'mermas', 'solo_pedidos'));
