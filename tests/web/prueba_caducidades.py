# v38 · Caducidades: quién resolvió cada una, con el día y la hora.
# Uso: python3 tests/web/prueba_caducidades.py
import pathlib, os, sys
from playwright.sync_api import sync_playwright
RAIZ=pathlib.Path(__file__).resolve().parents[2]; WEB=RAIZ/'web'; MOCK=str(RAIZ/'tests/web/mock_supabase.js'); OUT=pathlib.Path(os.environ.get('CAPTURAS','/tmp'))
fallos=[]
def espera(c,msg):
  print(('OK    ' if c else 'FALLA ')+msg)
  if not c: fallos.append(msg)
with sync_playwright() as p:
  exe=next((x for x in ['/usr/bin/google-chrome','/usr/bin/chromium'] if os.path.exists(x)),None)
  b=p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()
  pg=b.new_page(viewport={'width':390,'height':844},device_scale_factor=2,timezone_id='Europe/Madrid');errs=[];pg.on('pageerror',lambda e:errs.append(str(e)))
  pg.route('**/vendor/supabase.js',lambda r:r.fulfill(path=MOCK,content_type='text/javascript'))
  pg.route('**/sw.js',lambda r:r.fulfill(body='',content_type='text/javascript'))
  pg.goto('file://'+str(WEB/'index.html'));pg.wait_for_timeout(1200)
  pg.evaluate("""()=>{const f=isoDe(new Date());
    __T.caducidades.push({id:'c1',restaurante_id:'r1',producto:'Queso curado',cantidad:2,unidad:'ud',fecha:f,accion:'usar',estado:'resuelto',creado_por_nombre:'barra1',resuelto_por_nombre:'barra1',resuelto_at:'2026-12-30T08:42:00Z'},
      {id:'c2',restaurante_id:'r1',producto:'Nata',cantidad:3,unidad:'ud',fecha:f,accion:'usar',estado:'pendiente',creado_por_nombre:'barra1'},
      {id:'c3',restaurante_id:'r1',producto:'Leche',cantidad:1,unidad:'ud',fecha:f,accion:'usar',estado:'resuelto',creado_por_nombre:'barra1',resuelto_por_nombre:null,resuelto_at:null})}""")
  pg.click('#selector-lista .sel-rest >> nth=0');pg.wait_for_timeout(700)
  pg.click('.lz-card:has-text("Mermas")');pg.wait_for_timeout(500);pg.evaluate('goTab(5)');pg.wait_for_timeout(500)
  pg.evaluate("document.querySelectorAll('[id^=overlay].show').forEach(o=>o.classList.remove('show'))")
  espera('Resuelto por' not in pg.inner_text('#cad-lista') and 'Nata' in pg.inner_text('#cad-lista'),'de entrada solo lo pendiente')
  pg.evaluate("()=>{$('cad-resueltos').checked=true;renderCaducidades()}")
  t=pg.inner_text('#cad-lista')
  espera('Resuelto por barra1 · 30/12/2026 · 09:42' in t,'sale quién, el día y la hora de Palma')
  espera('Resuelto por —' in t and 'Invalid' not in t,'sin fecha guardada no sale nada raro')
  espera(pg.evaluate('document.documentElement.scrollWidth<=innerWidth'),'cabe en el móvil')
  pg.locator('#cad-lista').screenshot(path=str(OUT/'v38_caducidades.png'))
  espera(not errs,'sin errores de JavaScript '+str(errs[:2]))
  b.close()
print('Todo correcto' if not fallos else f'{len(fallos)} fallo(s)');sys.exit(bool(fallos))
