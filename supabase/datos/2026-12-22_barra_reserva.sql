-- Inventario parcial de Barra (Reserva Ibérica · Restaurant): 72 de 86 líneas se guardaron en otra área.
-- Solo si sigue abierto; no pisa nada ya contado en Barra.
update inventario_lineas l set area = 'Barra' from inventarios i
 where i.id = l.inventario_id and i.id = 'f0bfbf3e-0493-46ec-a745-46b1380cda27' and i.estado in ('abierto', 'revision') and l.area <> 'Barra'
   and not exists (select 1 from inventario_lineas b where b.inventario_id = l.inventario_id and b.articulo_id = l.articulo_id and b.area = 'Barra');
