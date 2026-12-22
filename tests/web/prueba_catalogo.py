# v19 · Excel oficial del catálogo (Articulos + Surtido): leer, vista previa, errores, aplicar y descargar en el mismo formato.
# Uso: python3 tests/web/prueba_catalogo.py   (necesita playwright y openpyxl)
import pathlib, os, json, tempfile
from openpyxl import load_workbook
from playwright.sync_api import sync_playwright
RAIZ=pathlib.Path(__file__).resolve().parents[2]; WEB=RAIZ/'web'; MOCK=str(RAIZ/'tests/web/mock_supabase.js'); OUT=pathlib.Path(os.environ.get('CAPTURAS','/tmp'))
fallos=[]
def espera(c,msg):
  print(('OK    ' if c else 'FALLA ')+msg)
  if not c: fallos.append(msg)
TMP=pathlib.Path(tempfile.mkdtemp())
def excel(nombre,arts,surt,inv=None):
  wb=load_workbook(WEB/'plantilla-catalogo.xlsx')
  for h,F in (('Articulos',arts),('Surtido',surt),('Inventario',inv)):
    if F is None: del wb[h]; continue
    for i,f in enumerate(F,3):
      for j,v in enumerate(f,1): wb[h].cell(i,j,v)
  wb.save(TMP/nombre); return str(TMP/nombre)
bueno=excel('bueno.xlsx',[[498395,'Croissant','Unidad','Caja=24 (CJ), Bolsa=?','','','Sí',''],['','Servilletas','','','','','','Sí']],
  [[498395,None,'Bar Uno','Sala',None,'Bollería',2.5],['','Limones','','','Cítricos','Cítricos','']],
  [[498395,None,'Bar Uno','Restaurant','Seco','Caja',1],[498395,None,'Bar Uno','Restaurant','Barra','Unidad, Caja','']])
malo=excel('malo.xlsx',[],[['','Limones','','','Fruta','',''],['','Fantasma','','','Fruta','','']])
soloart=excel('soloart.xlsx',[['1','Algo']],None)
with sync_playwright() as p:
  exe=next((x for x in ['/usr/bin/google-chrome','/usr/bin/chromium'] if os.path.exists(x)),None)
  b=p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()
  pg=b.new_page(viewport={'width':390,'height':844},accept_downloads=True);errs=[];pg.on('pageerror',lambda e:errs.append(str(e)))
  pg.route('**/vendor/supabase.js',lambda r:r.fulfill(path=MOCK,content_type='text/javascript'))
  pg.route('**/sw.js',lambda r:r.fulfill(body='',content_type='text/javascript'))
  pg.goto('file://'+str(WEB/'index.html'));pg.wait_for_timeout(1200)
  rpc=lambda:json.loads(pg.evaluate('JSON.stringify((window.__rpc||[]).filter(x=>x[0]==="catalogo_importar").map(x=>x[1]))'))
  txt=lambda:pg.inner_text('#dlg-cuerpo')
  pg.click('#selector-lista .sel-rest >> nth=0');pg.wait_for_timeout(600)
  pg.click('.lz-card:has-text("Pedidos")');pg.wait_for_timeout(400)
  pg.evaluate("document.querySelectorAll('[id^=overlay].show').forEach(o=>o.classList.remove('show'));goTab(4)");pg.wait_for_timeout(900)
  # --- Maestro
  pg.set_input_files('#maestro-excel',bueno);pg.wait_for_timeout(700)
  c=rpc();espera(len(c)==1 and c[0]['p_aplicar'] is False and c[0]['p_restaurante'] is None and c[0]['p_reemplazar'] is False,'primero pide la vista previa, sin quitar nada')
  A,S=c[0]['p_articulos'],c[0]['p_surtido']
  espera(len(A)==2 and A[0]['fila']==3 and A[0]['id_sap']=='498395' and A[0]['no_traspasable'] is True and A[1]['baja']=='Sí','lee Articulos y salta la fila de ayuda')
  espera(A[0]['formatos']==[{'nombre':'Caja','factor':24,'sap':'CJ'},{'nombre':'Bolsa','factor':None}],'formatos: equivalencia, abreviatura SAP y «=?»')
  espera(len(S)==2 and S[0]=={'fila':3,'nombre':'','id_sap':'498395','restaurante':'Bar Uno','zona':'Sala','area_pedidos':'','area_mermas':'Bollería','stock':'2.5'},'lee Surtido')
  I=c[0]['p_inventario'];espera(len(I)==2 and I[0]=={'fila':3,'nombre':'','id_sap':'498395','restaurante':'Bar Uno','ubicacion':'Restaurant','area':'Seco','formato':'Caja','orden':'1'} and I[1]['formato']=='Unidad, Caja','lee Inventario: el mismo producto en dos áreas')
  t=txt();espera('Todavía no se ha cambiado nada' in t and 'Croissant' in t and 'solo mermas' in t and 'Cítricos' in t,'enseña qué entra y qué cambia')
  pg.screenshot(path=str(OUT/'c1_previa.png'))
  pg.check('#ci-reem');pg.wait_for_timeout(500)
  c=rpc();espera(len(c)==2 and c[1]['p_reemplazar'] is True and pg.is_checked('#ci-reem') and 'No está en el Excel' in txt(),'«Quitar lo que no está» recalcula la vista previa')
  pg.click('#dlg-botones >> text=Aplicar');pg.wait_for_timeout(300)
  espera('quita 1 producto' in txt() and len(rpc())==2,'antes de quitar pide confirmación')
  pg.click('#dlg-botones >> text=Aplicar y quitar');pg.wait_for_timeout(600)
  c=rpc();espera(len(c)==3 and c[2]['p_aplicar'] is True and c[2]['p_reemplazar'] is True,'aplica con lo elegido')
  # Errores
  pg.set_input_files('#maestro-excel',malo);pg.wait_for_timeout(600)
  espera('1 error' in txt() and 'fila 4' in txt() and pg.locator('#dlg-botones >> text=Aplicar').count()==0,'con errores no deja aplicar y dice la fila')
  pg.screenshot(path=str(OUT/'c2_errores.png'))
  pg.click('#dlg-botones >> text=Cerrar')
  # Descargar y volver a leer
  pg.evaluate("""()=>{const P=__T.productos;P.forEach(p=>p.uso=p.uso||'pedidos');__T.zonas.push({id:'z3',restaurante_id:'r2',nombre:'SALA'},{id:'z4',restaurante_id:'r2',nombre:'COCINA'});
    const n=(id,r,z,a,ar,uso)=>P.push({id,restaurante_id:r,zona:z,articulo_id:a,area:ar,uso,activo:true,nombre:'x'});
    ['r1','r2'].forEach(r=>['SALA','COCINA'].forEach(z=>n('q'+r+z,r,z,'a3','Limpieza','solo_pedidos')));n('w1','r1','COCINA','a2','Cámaras','solo_pedidos');n('w2','r1','COCINA','a2','Barra','mermas')}""")
  with pg.expect_download() as d: pg.click('#admin-maestro >> text=Descargar catálogo')
  d.value.save_as(TMP/'desc.xlsx');wb=load_workbook(TMP/'desc.xlsx')
  espera(wb.sheetnames==['Articulos','Surtido','Inventario','Info'],'descarga con las hojas oficiales')
  F=[tuple(x or '' for x in r) for r in wb['Surtido'].iter_rows(min_row=2,values_only=True)]
  espera(('300','Ginebra','','','Limpieza','','') in F and sum(f[1]=='Ginebra' and f[4]=='Limpieza' for f in F)==1,'igual en todos y en las dos zonas → una fila sin restaurante ni zona')
  espera(('555','Tónica 200 ml','Bar Uno','COCINA','Cámaras','Barra','') in F,'pedidos y mermas en áreas distintas → una fila')
  I=[tuple(x or '' for x in r) for r in wb['Inventario'].iter_rows(min_row=2,values_only=True)]
  espera(('100200','Limones','Bar Uno','Barra','Fruta','',1) in I and len(I)==3,'la hoja Inventario lleva ubicación, área y orden')
  # --- Restaurante: solo su Surtido
  pg.evaluate("document.querySelectorAll('[id^=overlay].show').forEach(o=>o.classList.remove('show'));goTab(3)");pg.wait_for_timeout(500)
  pg.set_input_files('#excel-input',bueno);pg.wait_for_timeout(600)
  c=rpc()[-1];espera(c['p_restaurante']=='r1' and c['p_articulos']==[] and len(c['p_surtido'])==2,'en Ajustes manda solo el Surtido de ese restaurante')
  espera('Articulos es solo de consulta' in txt() and pg.locator('#ci-sobre').count()==0,'avisa de que Articulos no se importa')
  pg.click('#dlg-botones >> text=Cancelar')
  n=len(rpc());pg.set_input_files('#excel-input',soloart);pg.wait_for_timeout(400)
  espera(len(rpc())==n,'sin hoja Surtido no se importa nada en Ajustes')
  with pg.expect_download() as d: pg.click('text=Descargar mi surtido')
  d.value.save_as(TMP/'mio.xlsx');wb=load_workbook(TMP/'mio.xlsx')
  espera(wb.sheetnames==['Surtido','Inventario','Articulos','Info'] and {r[2] for r in wb['Surtido'].iter_rows(min_row=2,values_only=True)}=={'Bar Uno'},'«Descargar mi surtido» lleva solo lo suyo')
  pg.wait_for_timeout(300);pg.locator('#excel-input').evaluate("e=>e.parentElement.scrollIntoView()");pg.screenshot(path=str(OUT/'c3_ajustes.png'))
  espera(not errs,'sin errores de JavaScript '+str(errs[:2]))
  b.close()
print('\n'+('Todo correcto' if not fallos else f'{len(fallos)} fallos'));raise SystemExit(bool(fallos))
