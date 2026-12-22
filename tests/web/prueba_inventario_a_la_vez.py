# v27 · Dos dispositivos cuentan áreas distintas de la misma ubicación a la vez, cada uno en su inventario.
# Uso: python3 tests/web/prueba_inventario_a_la_vez.py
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
  pg.goto('file://'+str(WEB/'index.html'));w=lambda t=600:pg.wait_for_timeout(t);w(1200)
  pg.click('#selector-lista .sel-rest >> nth=0');w();pg.click('.lz-card:has-text("Inventarios")');w(700)
  pg.evaluate("document.querySelectorAll('[id^=overlay].show').forEach(o=>o.classList.remove('show'))")
  # Otro dispositivo está contando Fruta
  pg.evaluate("""()=>{__T.inventarios.push({id:'otro',restaurante_id:'r1',ubicacion_id:INV.ubic,ubicacion_nombre:'Barra',fecha:'2026-12-22',tipo:'parcial',areas:['Fruta'],estado:'abierto',creado:new Date().toISOString(),creado_por:'barra1'});
    __T.inventario_lineas.push({id:'o1',inventario_id:'otro',articulo_id:'a1',nombre:'Limones',area:'Fruta',cantidad:4,formato:'Caja',persona:'Ana'});cargarUbicacionInv()}""");w()
  t=pg.inner_text('#iv-recuento')
  espera('Fruta' in t and 'Ana' in t and '1 línea contada' in t and pg.locator('.iv-fila').count()==0,'no se abre el del otro: dice quién cuenta qué')
  pg.screenshot(path=str(OUT/'v27_elegir.png'))
  pg.click('button:has-text("Contar otra área")');w(300)
  A=pg.eval_on_selector_all('.iv-ar','L=>L.map(x=>x.value)');espera('Fruta' not in A and 'Refrescos' in A,'solo deja elegir las libres '+str(A))
  pg.check('.iv-ar[value="Refrescos"]');pg.click('#dlg-botones button:has-text("Empezar")');w(800)
  espera(pg.evaluate("INV.inv.id!=='otro'&&INV.inv.areas.join()==='Refrescos'") and 'Limones' not in pg.inner_text('#iv-lista'),'cuenta lo suyo, sin lo del otro')
  pg.screenshot(path=str(OUT/'v27_contar.png'))
  pg.click('.iv-qty button >> nth=1');w(900)
  espera(pg.evaluate("__T.inventario_lineas.filter(l=>l.inventario_id===INV.inv.id).length===1&&__T.inventario_lineas.filter(l=>l.inventario_id==='otro').length===1"),'cada recuento va a su inventario')
  pg.evaluate("cargarUbicacionInv()");w();espera(pg.evaluate("INV.inv.areas.join()")=='Refrescos','al volver a entrar sigue en el suyo')
  pg.click('.iv-otras button:has-text("Contar otra área")');w();espera(pg.locator('.bi-fila').count()==2,'puede salir y ver los dos')
  pg.click('.bi-fila:has-text("Fruta") button');w();espera(pg.evaluate("INV.inv.id")=='otro' and 'Limones' in pg.inner_text('#iv-lista'),'y entrar en el otro si quiere ayudar')
  mio=pg.evaluate("__T.inventarios.find(i=>i.estado==='abierto'&&i.id!=='otro').id")
  pg.evaluate("id=>{entrarInv(id)}",mio);w()
  pg.evaluate("()=>{descargarExcel=(n)=>{window.__x=n;return true};void cerrarInventario()}");w(400);pg.click('#dlg-botones button:has-text("Cerrar y exportar")');w(900)
  espera(pg.evaluate("__T.inventarios.find(i=>i.id==='otro').estado")=='abierto' and 'Refrescos' in pg.evaluate("window.__x"),'cerrar el suyo no cierra el del otro; el Excel lleva el área en el nombre '+str(pg.evaluate("window.__x")))
  # Completo: es de todos y se entra solo
  pg.evaluate("()=>{__T.inventarios.forEach(i=>{if(i.estado==='abierto')i.estado='anulado'});cargarUbicacionInv()}");w();pg.click('text=Empezar inventario completo');w(700)
  pg.evaluate("()=>{localStorage.removeItem('inv_elegido_'+INV.ubic);cargarUbicacionInv()}");w();espera(pg.evaluate("INV.inv&&INV.inv.tipo")=='completo','un completo se comparte como siempre')
  espera(not errs,'sin errores de JavaScript '+str(errs[:2]));b.close()
print('\n'+('Todo correcto' if not fallos else f'{len(fallos)} fallos'));raise SystemExit(bool(fallos))
