# v21 · Histórico sin lo que está a 0, unidades de SAP y aviso de inventario parcial con «Añadir áreas».
# Uso: python3 tests/web/prueba_historico_sap.py
import pathlib, os, json
from playwright.sync_api import sync_playwright
RAIZ=pathlib.Path(__file__).resolve().parents[2]; WEB=RAIZ/'web'; MOCK=str(RAIZ/'tests/web/mock_supabase.js'); OUT=pathlib.Path(os.environ.get('CAPTURAS','/tmp'))
fallos=[]
def espera(c,msg):
  print(('OK    ' if c else 'FALLA ')+msg)
  if not c: fallos.append(msg)
with sync_playwright() as p:
  exe=next((x for x in ['/usr/bin/google-chrome','/usr/bin/chromium'] if os.path.exists(x)),None)
  b=p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()
  pg=b.new_page(viewport={'width':390,'height':844});errs=[];pg.on('pageerror',lambda e:errs.append(str(e)))
  pg.route('**/vendor/supabase.js',lambda r:r.fulfill(path=MOCK,content_type='text/javascript'))
  pg.route('**/sw.js',lambda r:r.fulfill(body='',content_type='text/javascript'))
  pg.goto('file://'+str(WEB/'index.html'));pg.wait_for_timeout(1200)
  espera(pg.evaluate("['UNIDAD','ud','Unidad','Caja','KG','Litros','Saco',''].map(unidadSap).join('|')")=='UN|UN|UN|CJ|KG|L|Saco|','unidades de SAP')
  pg.click('#selector-lista .sel-rest >> nth=0');pg.wait_for_timeout(600)
  pg.click('.lz-card:has-text("Inventarios")');pg.wait_for_timeout(700)
  pg.evaluate("""()=>{document.querySelectorAll('[id^=overlay].show').forEach(o=>o.classList.remove('show'));
    __T.inventario_lineas.push({id:'c1',inventario_id:'i-old',articulo_id:'a4',nombre:'Servilletas',area:'Seco',cantidad:0,formato:'Unidad',unidad:'Unidad'},{id:'c2',inventario_id:'i-old',articulo_id:'a3',nombre:'Ginebra',area:'Destilados',cantidad:0,sin_stock:true,formato:'botella',unidad:'botella'},{id:'c3',inventario_id:'i-old',articulo_id:'a3',nombre:'Vasos',area:'Seco',cantidad:5,formato:'UNIDAD',unidad:'UNIDAD'});
    window.__tab=null;const v=verTabla;verTabla=(t,cab,cols,filas)=>{window.__tab={cab,filas};return v(t,cab,cols,filas)};
    window.__xls=null;descargarExcel=(n,h,f)=>{window.__xls=f;return true}}""")
  pg.evaluate("subInventario('historico')");pg.wait_for_timeout(500)
  pg.evaluate("verInventario('i-old')");pg.wait_for_timeout(400)
  t=pg.locator('.t86').last.inner_text();todo=pg.inner_text('body')
  espera('Servilletas' not in t and 'Ginebra' not in t and 'Vasos' in t and '2 artículos sin stock o a 0 no se muestran' in todo,'Ver: sin los de 0 y dice cuántos son')
  pg.screenshot(path=str(OUT/'v21_ver.png'))
  pg.click('#dlg-botones button');pg.evaluate("tablaInventario('i-old')");pg.wait_for_timeout(400)
  f=pg.evaluate("__tab.filas");espera([x['Descripción'] for x in f]==['Limones','Tónica 200 ml','Vasos'] ,'Tabla: sin los de 0 '+str([x['Descripción'] for x in f]))
  espera(f[2]['Unidad de medida']=='UN' and f[2]['Formato']=='UN' and f[0]['Formato']=='CJ','Tabla: UN y CJ')
  pg.evaluate("exportarInventario('i-old')");pg.wait_for_timeout(400)
  x=pg.evaluate("__xls");espera([r['Formato'] for r in x]==['CJ','CJ','UN'] and all(r['Cantidad contada']>0 for r in x),'Excel SAP: abreviaturas y sin los de 0 '+str([r['Formato'] for r in x]))
  pg.evaluate("document.querySelectorAll('[id^=overlay].show').forEach(o=>o.classList.remove('show'));document.getElementById('vt').remove();subInventario('recuento')");pg.wait_for_timeout(500)
  pg.evaluate("sb.rpc('inventario_abrir',{p_ubicacion:INV.ubic,p_tipo:'parcial',p_areas:['Fruta']}).then(()=>cargarUbicacionInv())");pg.wait_for_timeout(600)
  espera('Parcial: solo Fruta.' in pg.inner_text('#iv-parcial'),'avisa de que es parcial')
  pg.screenshot(path=str(OUT/'v21_parcial.png'))
  pg.click('text=Añadir áreas');pg.wait_for_timeout(300);pg.check('.iv-ar[value="Refrescos"]');pg.click('#dlg-botones button:has-text("Añadir")');pg.wait_for_timeout(700)
  espera(pg.locator('.iv-fila').count()==2 and 'Fruta, Refrescos' in pg.inner_text('#iv-parcial'),'añade el área y salen sus productos')
  espera(not errs,'sin errores de JavaScript '+str(errs[:2]))
  b.close()
print('\n'+('Todo correcto' if not fallos else f'{len(fallos)} fallos'));raise SystemExit(bool(fallos))
