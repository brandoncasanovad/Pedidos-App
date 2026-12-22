# v22 · «Cargado en SAP» en los históricos de inventarios, mermas, traspasos y albaranes.
# Uso: python3 tests/web/prueba_cargado_sap.py
import pathlib, os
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
  pg.evaluate("""()=>{const h=new Date().toISOString();
    __T.inventarios.push({id:'i-an',restaurante_id:'r1',ubicacion_id:'u-barra',ubicacion_nombre:'Barra',fecha:'2026-11-29',tipo:'completo',estado:'anulado',creado:h});
    Object.assign(__T.mermas_jornadas[0],{estado:'cerrada',cerrada_at:h,cerrada_por:'Ana'});
    __T.traspasos.push({id:'t1',origen_id:'r1',destino_id:'r2',origen_nombre:'Bar Uno',destino_nombre:'Bar Dos',creado:h,iniciado_por:'restaurante',estado:'recibido'},{id:'t2',origen_id:'r2',destino_id:'r1',origen_nombre:'Bar Dos',destino_nombre:'Bar Uno',creado:h,iniciado_por:'restaurante',estado:'recibido'});
    __T.albaranes.push({id:'ab1',numero:'ALB-1',restaurante_id:'r1',pv_id:'v',pv_nombre:'Sala',items:[],creado:h,estado:'completo'})}""")
  pg.click('#selector-lista .sel-rest >> nth=0');pg.wait_for_timeout(700)
  def probar(nombre,cont,n_boton):
    m=pg.locator(cont+' button:has-text("Marcar como cargado en SAP")');espera(m.count()==n_boton,f'{nombre}: {n_boton} se puede marcar ({m.count()})')
    pg.evaluate("document.querySelectorAll('[id^=overlay].show').forEach(o=>o.classList.remove('show'))")
    m.first.click();pg.wait_for_timeout(300)
    espera(pg.locator(cont+' .card.sap-ok .btn-verde').count()==1,nombre+': queda en verde')
    pg.screenshot(path=str(OUT/f'v22_{nombre}.png'))
    pg.click(cont+' .chip:has-text("Por cargar")');espera(pg.locator(cont+' .sap-ok').count()==0,nombre+': «Por cargar» lo quita de la lista')
    pg.click(cont+' .chip:has-text("Cargados en SAP")');espera(pg.locator(cont+' .card.sap-ok').count()==1,nombre+': «Cargados» lo enseña')
    pg.click(cont+' .chip:has-text("Todos")')
  ir=lambda mod,js:(pg.evaluate(f"elegirModulo('{mod}')"),pg.wait_for_timeout(500),pg.evaluate(js),pg.wait_for_timeout(500))
  ir('inventarios',"subInventario('historico')");probar('inventarios','#iv-historico',1)
  ir('mermas',"subMermas('historico')");probar('mermas','#me-historico',1)
  ir('traspasos',"subTraspasos('historico')");probar('traspasos','#tr-historico',1)
  ir('pedidos',"goTab(2)");probar('albaranes','#lista-albaranes',1)
  pg.click('#lista-albaranes .btn-verde');pg.wait_for_timeout(200);pg.click('#dlg-botones button:has-text("Quitar la marca")');pg.wait_for_timeout(300)
  espera(pg.locator('#lista-albaranes .sap-ok').count()==0,'se puede quitar la marca')
  espera(not errs,'sin errores de JavaScript '+str(errs[:2]))
  b.close()
print('\n'+('Todo correcto' if not fallos else f'{len(fallos)} fallos'));raise SystemExit(bool(fallos))
