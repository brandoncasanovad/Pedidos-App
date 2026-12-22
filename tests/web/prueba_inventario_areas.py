# v19 · Un artículo en varias áreas de la misma ubicación: se cuenta por separado en cada una.
# Uso: python3 tests/web/prueba_inventario_areas.py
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
  pg.add_init_script("localStorage.setItem('dev_r1',JSON.stringify({origen:'SALA',persona:'Ana',avisos:true}))")
  pg.goto('file://'+str(WEB/'index.html'));pg.wait_for_timeout(1200)
  pg.evaluate("""()=>{const A=__T.articulos,U=__T.ubicacion_articulos;const f=(id,a,area,orden,formato)=>U.push({id,ubicacion_id:'u-alm',articulo_id:a,area,orden,formato,articulos:A.find(x=>x.id===a)});
    f('k1','a2','Seco',1,'Caja');f('k2','a2','Barra',2,'Unidad, Caja');f('k3','a3','Barra',3,null)}""")
  pg.click('#selector-lista .sel-rest >> nth=0');pg.wait_for_timeout(600)
  pg.click('.lz-card:has-text("Inventarios")');pg.wait_for_timeout(700)
  pg.evaluate("document.querySelectorAll('[id^=overlay].show').forEach(o=>o.classList.remove('show'));elegirUbicacionInv('u-alm')");pg.wait_for_timeout(500)
  t=pg.inner_text('#iv-recuento');espera('2 artículos en 2 áreas: Seco, Barra' in t,'cuenta artículos distintos y respeta el orden de las áreas')
  pg.click('text=Empezar inventario completo');pg.wait_for_timeout(700)
  espera(pg.locator('.iv-fila').count()==3,'sale una fila por área')
  sel=lambda k:pg.eval_on_selector(f'#ivr_{k} select','e=>e.value')
  espera(sel('k1')=='Caja' and sel('k2')=='Unidad','cada área empieza con su formato')
  pg.fill('#ivq_k1','2');pg.fill('#ivq_k2','7');pg.wait_for_timeout(1200)
  L=json.loads(pg.evaluate("JSON.stringify(__T.inventario_lineas.filter(l=>l.inventario_id===INV.inv.id).map(l=>[l.articulo_id,l.area,l.cantidad,l.formato,l.factor]))"))
  espera(sorted(L)==[['a2','Barra',7,'Unidad',None],['a2','Seco',2,'Caja',24]],'guarda los dos recuentos por separado '+str(L))
  espera('2 de 3' in pg.inner_text('#iv-prog-txt'),'progreso por fila')
  pg.evaluate("escanearInv('8412345')");pg.wait_for_timeout(200)
  espera(pg.locator('.iv-fila').count()==2,'al escanear salen sus dos áreas')
  pg.evaluate("INV.busca='';renderInventario()")
  pg.screenshot(path=str(OUT/'i1_areas.png'))
  pg.evaluate("cargarUbicacionInv()");pg.wait_for_timeout(600)
  espera(pg.input_value('#ivq_k1')=='2' and pg.input_value('#ivq_k2')=='7','al volver a entrar siguen los dos')
  pg.fill('#ivq_k2','');pg.wait_for_timeout(1200)
  espera(pg.evaluate("__T.inventario_lineas.filter(l=>l.inventario_id===INV.inv.id).map(l=>l.area).join()")=='Seco','borrar uno no borra el otro')
  # Sin conexión: la cola guarda el área y se recupera
  pg.evaluate("window.__c=sb.rpc;sb.rpc=async()=>({data:null,error:{message:'Failed to fetch'}})");pg.fill('#ivq_k2','4');pg.wait_for_timeout(1000)
  pg.evaluate("cargarUbicacionInv()");pg.wait_for_timeout(600);espera(pg.input_value('#ivq_k2')=='4' and pg.input_value('#ivq_k1')=='2','sin conexión no se pierde ni se mezcla')
  pg.evaluate("sb.rpc=window.__c;enviarColaInv()");pg.wait_for_timeout(500)
  espera(pg.evaluate("__T.inventario_lineas.filter(l=>l.inventario_id===INV.inv.id&&l.area==='Barra').map(l=>l.cantidad).join()")=='4','al volver la red se envía a su área')
  espera(not errs,'sin errores de JavaScript '+str(errs[:2]))
  b.close()
print('\n'+('Todo correcto' if not fallos else f'{len(fallos)} fallos'));raise SystemExit(bool(fallos))
