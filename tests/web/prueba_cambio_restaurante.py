# v20 · Cambiar de restaurante con Inventarios abierto no deja productos del anterior, y «Almacen» solo sale en el almacén.
# Uso: python3 tests/web/prueba_cambio_restaurante.py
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
  pg.evaluate("""()=>{const A=__T.articulos,U=__T.ubicacion_articulos;
    Object.assign(__T.ubicaciones.find(u=>u.id==='u-alm'),{nombre:'Almacen',del_almacen:true});
    __T.ubicaciones.push({id:'u2',restaurante_id:'r2',nombre:'Restaurant',orden:1,activo:true});
    const f=(id,u,a,area,orden)=>U.push({id,ubicacion_id:u,articulo_id:a,area,orden,articulos:A.find(x=>x.id===a)});
    f('q1','u2','a4','Neveras',1);f('k1','u-alm','a2','Seco',1);f('k2','u-alm','a3','Bebidas',2);
    // «Almacen» del Excel: el servidor devuelve esa, sin rellenarla con las áreas de pedidos
    const rpc=sb.rpc.bind(sb);sb.rpc=(n,a)=>n==='almacen_ubicacion'&&a.p_restaurante==='r1'?Promise.resolve({data:'u-alm',error:null}):rpc(n,a)}""")
  pg.click('#selector-lista .sel-rest >> nth=0');pg.wait_for_timeout(600)
  pg.click('.lz-card:has-text("Inventarios")');pg.wait_for_timeout(700)
  pg.evaluate("document.querySelectorAll('[id^=overlay].show').forEach(o=>o.classList.remove('show'))")
  chips=pg.locator('#iv-recuento .chips .chip').all_inner_texts()
  espera(chips==['Barra'],'restaurante: sin la pestaña Almacen '+str(chips))
  pg.click('text=Empezar inventario completo');pg.wait_for_timeout(600)
  viejo=pg.evaluate("INV.inv.id")
  pg.fill('#ivq_a1','6')   # y sin esperar al envío, se cambia de restaurante
  pg.evaluate("abrirRestaurante(UI.restaurantes[1])");pg.wait_for_timeout(1300)
  t=pg.inner_text('#iv-recuento')
  espera('Neveras' in t and 'Fruta' not in t and 'Limones' not in t,'otro restaurante: sus productos, no los del anterior '+repr(t[:120]))
  espera(pg.evaluate("i=>__T.inventario_lineas.some(l=>l.inventario_id===i&&l.articulo_id==='a1'&&l.cantidad===6)",viejo),'lo último contado llega a su inventario')
  # Respuesta lenta del primero que llega después de elegir el segundo
  pg.evaluate("""()=>{const de=sb.from.bind(sb);window.__de=de;sb.from=t=>{const q=de(t);if(t!=='ubicaciones')return q;const eq=q.eq;q.eq=(c,v)=>{const r=eq(c,v);if(v==='r1'){const th=r.then.bind(r);r.then=(a,b)=>new Promise(s=>setTimeout(s,700)).then(()=>th(a,b))}return r};return q}}""")
  pg.evaluate("abrirRestaurante(UI.restaurantes[0]);setTimeout(()=>abrirRestaurante(UI.restaurantes[1]),150)");pg.wait_for_timeout(2000)
  t=pg.inner_text('#iv-recuento');espera(pg.evaluate("R.id")=='r2' and 'Neveras' in t and 'Limones' not in t,'una respuesta que llega tarde no pisa al restaurante elegido')
  pg.evaluate("sb.from=window.__de")
  # Almacén
  pg.evaluate("UI.restAlm='r1';abrirAlmacen()");pg.wait_for_timeout(900)
  if pg.locator('.lz-card:has-text("Inventarios")').is_visible(): pg.click('.lz-card:has-text("Inventarios")')
  pg.wait_for_timeout(900)
  t=pg.inner_text('#iv-recuento');espera('Seco, Bebidas' in t and 'Fruta' not in t,'almacén: áreas del Excel, no las de pedidos '+repr(t[:140]))
  pg.screenshot(path=str(OUT/'v20_almacen.png'))
  espera(not errs,'sin errores de JavaScript '+str(errs[:2]))
  b.close()
print('\n'+('Todo correcto' if not fallos else f'{len(fallos)} fallos'));raise SystemExit(bool(fallos))
