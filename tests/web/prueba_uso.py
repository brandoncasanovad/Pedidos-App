# v15 · productos «solo mermas» (uso='mermas'): no salen en Nuevo pedido, 86 ni traspasos; sí en Mermas.
# Uso: python3 tests/web/prueba_uso.py
import pathlib, os
from playwright.sync_api import sync_playwright
RAIZ=pathlib.Path(__file__).resolve().parents[2]; WEB=RAIZ/'web'; MOCK=str(RAIZ/'tests/web/mock_supabase.js')
fallos=[]
def espera(c,msg):
  print(('OK    ' if c else 'FALLA ')+msg)
  if not c: fallos.append(msg)
with sync_playwright() as p:
  exe=next((x for x in ['/usr/bin/google-chrome','/usr/bin/chromium'] if os.path.exists(x)),None)
  b=p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()
  pg=b.new_page(viewport={'width':390,'height':900});errs=[];pg.on('pageerror',lambda e:errs.append(str(e)))
  pg.route('**/vendor/supabase.js',lambda r:r.fulfill(path=MOCK,content_type='text/javascript'))
  pg.route('**/sw.js',lambda r:r.fulfill(body='',content_type='text/javascript'))
  pg.add_init_script("localStorage.setItem('dev_r1',JSON.stringify({origen:'SALA',persona:'Persona A',avisos:true}))")
  pg.goto('file://'+str(WEB/'index.html'));pg.wait_for_timeout(1200)
  pg.click('#selector-lista .sel-rest >> nth=0');pg.wait_for_timeout(700)
  pg.click('.lz-card:has-text("Pedidos")');pg.wait_for_timeout(500)
  pg.evaluate("document.querySelectorAll('[id^=overlay].show').forEach(o=>o.classList.remove('show'))")
  r=pg.evaluate("""()=>{
    const pz=DB.productos.filter(p=>mismaZona(p.zona,DEV.origen));
    const a=pz[0].area, enArea=pz.filter(p=>p.area===a);
    if(!DB.areas.some(x=>x.nombre===a))DB.areas.push({id:'ar1',nombre:a,zona:DEV.origen});
    const antes=seccionesZona().some(s=>s.nombre===a), n0=productosZona().length;
    pz[0].uso='mermas';
    const r1={quitado:!productosZona().some(p=>p.id===pz[0].id), n:productosZona().length===n0-1,
      sigue:enArea.length>1?seccionesZona().some(s=>s.nombre===a):true,
      merma:prodsDe(R.id).some(p=>p.id===pz[0].id), tras:!surtidoTr(R.id).some(p=>p.id===pz[0].id)};
    enArea.forEach(p=>p.uso='mermas');
    r1.oculta=antes&&!seccionesZona().some(s=>s.nombre===a);
    enArea.forEach(p=>p.uso='pedidos');
    const q=pz[1]||pz[0];q.uso='solo_pedidos';
    r1.soloPed=productosZona().some(p=>p.id===q.id)&&!articulosZonaMermas().some(x=>x.a.id===q.articulo_id);
    renderPedidoUI();return r1}""")
  espera(r['quitado'] and r['n'],'el producto solo de mermas no sale en Nuevo pedido')
  espera(r['sigue'],'su sección sigue mientras tenga productos de pedidos')
  espera(r['oculta'],'una sección con solo productos de mermas no sale en Nuevo pedido')
  espera(r['merma'],'en Mermas sí sale')
  espera(r['tras'],'no sale en traspasos')
  espera(r['soloPed'],'solo pedidos: sale en Nuevo pedido y no al anotar mermas')
  # Caducidades en todas las funciones
  espera(pg.evaluate("['pedidos','mermas','inventarios','traspasos'].every(m=>{UI.modulo=m;return enModulo(5)})"),'Caducidades sale en todas las funciones')
  # Mermas: se puede elegir la zona
  pg.evaluate("UI.modulo='mermas';document.querySelectorAll('[id^=overlay].show').forEach(o=>o.classList.remove('show'));goTab(8)");pg.wait_for_timeout(800)
  pg.evaluate("DB.productos.forEach(p=>{if(p.uso==='mermas'||p.uso==='solo_pedidos')p.uso='pedidos'});MER.sec='__todo__';pintarAnotar()")
  espera(pg.locator('#me-zonas button').count()>=3,'Mermas: botones de zona (Todas, Sala, Cocina)')
  n1=pg.locator('#me-arts .me-fila').count()
  pg.locator('#me-zonas button',has_text='COCINA').click();pg.wait_for_timeout(200)
  pg.evaluate("MER.sec='__todo__';pintarAnotar()")
  espera(pg.evaluate("zonaMer()")=='COCINA' and 'COCINA' in pg.inner_text('#me-zonas button.on'),'al elegir Cocina se anota en Cocina')
  espera(pg.locator('#me-arts >> text=Servilletas').count()>=1,'salen los artículos de Cocina')
  espera(not errs,'sin errores de JavaScript '+str(errs[:2]))
  b.close()
print('Todo correcto' if not fallos else f'{len(fallos)} fallo(s)'); exit(1 if fallos else 0)
