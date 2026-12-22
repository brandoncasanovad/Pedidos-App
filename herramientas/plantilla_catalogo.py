# Genera web/plantilla-catalogo.xlsx (plantilla vacía del Excel oficial). Uso: python3 herramientas/plantilla_catalogo.py
import pathlib
from openpyxl import Workbook
from openpyxl.styles import Font, PatternFill, Alignment
from openpyxl.worksheet.datavalidation import DataValidation
SAL=pathlib.Path(__file__).resolve().parents[1]/'web/plantilla-catalogo.xlsx'
CAB=PatternFill('solid',fgColor='1C2733'); AYU=PatternFill('solid',fgColor='EEF1F4')
wb=Workbook(); wi=wb.active; wi.title='Instrucciones'; wi.sheet_view.showGridLines=False
def tabla(ws,f0,cols,filas):
  for j,c in enumerate(cols,1):
    x=ws.cell(f0,j,c); x.font=Font(bold=True,color='FFFFFF'); x.fill=CAB; x.alignment=Alignment(vertical='center')
  for i,f in enumerate(filas,f0+1):
    for j,v in enumerate(f,1): ws.cell(i,j,v).alignment=Alignment(wrap_text=True,vertical='top')
wi['A1']='Catálogo de Wareorders'; wi['A1'].font=Font(bold=True,size=16)
wi['A2']='Rellena las hojas Articulos, Surtido e Inventario desde la fila 3 y súbelo en la app. Verás una vista previa antes de aplicar nada.'
tabla(wi,4,['Hoja','Columna','Qué se pone'],[
 ['Articulos','ID_SAP','Número de material de SAP. Puede quedar vacío. No se repite.'],
 ['Articulos','Producto','Nombre del producto. Una sola fila por producto.'],
 ['Articulos','Unidad','Unidad base: Unidad, Kg, Litro, Botella…'],
 ['Articulos','Formatos','Cómo se pide y cuántas unidades trae: «Caja=12 (CJ), Unidad=1 (UN)». Entre paréntesis, la abreviatura de SAP. Si no sabes las unidades, pon solo «Caja».'],
 ['Articulos','Categoria / Codigo_barras','Opcional.'],
 ['Articulos','No_traspasable','«Sí» si no se puede pasar de un restaurante a otro.'],
 ['Articulos','Baja','«Sí» para darlo de baja: sale también de todos los surtidos.'],
 ['Surtido','ID_SAP / Producto','El mismo de la hoja Articulos. Basta con uno de los dos.'],
 ['Surtido','RESTAURANTE','Vacío = todos los restaurantes.'],
 ['Surtido','ZONA','Sala o Cocina. Vacío = las dos.'],
 ['Surtido','AREA_PEDIDOS','Sección en la que sale al hacer un pedido. Vacío = no se pide.'],
 ['Surtido','AREA_MERMAS','Sección en la que sale al anotar mermas. Vacío = no sale en mermas.'],
 ['Surtido','STOCK_OBJETIVO','Opcional. Un número.'],
 ['Inventario','RESTAURANTE / UBICACION','Dónde se cuenta: Restaurant, Almacen… Si la ubicación no existe, se crea.'],
 ['Inventario','AREA_INVENTARIO','Barra, Neveras, Seco… El mismo producto puede ir en varias áreas: una fila por cada una.'],
 ['Inventario','FORMATO','En qué se cuenta ahí: «Caja», «Unidad» o «Unidad, Caja». Sale elegido el primero.'],
 ['Inventario','ORDEN','Opcional. Un número: el orden de la lista al contar. Vacío = el orden del Excel.']])
wi['A24']='Ejemplos de la hoja Surtido'; wi['A24'].font=Font(bold=True,size=13)
tabla(wi,25,['Producto','ZONA','AREA_PEDIDOS','AREA_MERMAS','Qué pasa'],[
 ['Croissant','Cocina','Cámaras','','Se pide desde Cocina, en Cámaras'],
 ['Croissant','Sala','','Bollería','La merma se anota en Sala, en Bollería'],
 ['Cappuccino','Sala','','Café','Solo sale en mermas'],
 ['Bayetas','','Limpieza','','Se piden desde las dos zonas y no salen en mermas']])
for c,w in zip('ABCDE',[16,26,60,18,50]): wi.column_dimensions[c].width=w
def hoja(nombre,cols,ayuda,anchos):
  ws=wb.create_sheet(nombre); tabla(ws,1,cols,[ayuda]); ws.freeze_panes='A3'
  for j,w in enumerate(anchos,1):
    ws.column_dimensions[ws.cell(1,j).column_letter].width=w; c=ws.cell(2,j); c.fill=AYU; c.font=Font(italic=True,size=9,color='5B6673')
  ws.row_dimensions[1].height=22; ws.row_dimensions[2].height=38
  for r in range(3,2001): ws.cell(r,1).number_format='@'
  return ws
sa=hoja('Articulos',['ID_SAP','Producto','Unidad','Formatos','Categoria','Codigo_barras','No_traspasable','Baja'],
 ['Material de SAP','Nombre, sin repetir','Unidad base','Caja=12 (CJ), Unidad=1 (UN)','Opcional','Opcional','Sí / vacío','Sí = dar de baja'],[12,50,12,32,16,18,16,14])
ss=hoja('Surtido',['ID_SAP','Producto','RESTAURANTE','ZONA','AREA_PEDIDOS','AREA_MERMAS','STOCK_OBJETIVO'],
 ['Del artículo','Igual que en Articulos','Vacío = todos','Sala / Cocina · vacío = las dos','Sección en Nuevo pedido · vacío = no se pide','Sección al anotar mermas · vacío = no','Opcional'],[12,50,20,18,24,24,17])
si2=hoja('Inventario',['ID_SAP','Producto','RESTAURANTE','UBICACION','AREA_INVENTARIO','FORMATO','ORDEN'],
 ['Del artículo','Igual que en Articulos','Obligatorio (en Ajustes puede ir vacío)','Restaurant, Almacen…','Barra, Neveras, Seco…','Caja / Unidad / Unidad, Caja','Opcional'],[12,50,22,18,20,18,10])
for r in range(3,2001): sa.cell(r,6).number_format='@'
si=DataValidation(type='list',formula1='"Sí"',allow_blank=True); sa.add_data_validation(si); si.add('G3:H2000')
zo=DataValidation(type='list',formula1='"Sala,Cocina"',allow_blank=True,showErrorMessage=False); ss.add_data_validation(zo); zo.add('D3:D2000')
wb.save(SAL)
