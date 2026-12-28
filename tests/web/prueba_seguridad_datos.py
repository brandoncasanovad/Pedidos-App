# Datos con código escondido: nada de lo que escribe un usuario puede ejecutarse en la pantalla de otro.
# También: volver a la entrada cuando el servidor cierra la sesión. Uso: python3 tests/web/prueba_seguridad_datos.py
import pathlib, os, json
from playwright.sync_api import sync_playwright
RAIZ=pathlib.Path(__file__).resolve().parents[2]; WEB=RAIZ/'web'; MOCK=str(RAIZ/'tests/web/mock_supabase.js')
fallos=[]
def espera(c,msg):
  print(('OK    ' if c else 'FALLA ')+msg)
  if not c: fallos.append(msg)
MALO='''x'"><img src=x onerror="window.__pwn=1"> '),window.__pwn=1,(' '''
def pagina(b,ancho=1194):
  pg=b.new_page(viewport={'width':ancho,'height':834});errs=[];pg.on('pageerror',lambda e:errs.append(str(e)))
  pg.route('**/vendor/supabase.js',lambda r:r.fulfill(path=MOCK,content_type='text/javascript'))
  pg.route('**/sw.js',lambda r:r.fulfill(body='',content_type='text/javascript'))
  pg.add_init_script("window.__M="+json.dumps(MALO)+""";const M=window.__M;
window.__PED=[{id:'q1',restaurante_id:'r1',estado:'pendiente',creado:new Date().toISOString(),origen:M,creado_por_nombre:M,persona:M,nota:M,
 items:[{producto_id:M,nombre:M,cantidad:M,formato:M,unidad:M,zona:M,area:M,color:M,nota:M}]}];
window.__MIS=[{id:'m1',restaurante_id:'r1',estado:'pendiente',creado:new Date().toISOString(),origen:M,creado_por_nombre:M,items:[{nombre:M,cantidad:M,formato:M}]},
 {id:'m2',restaurante_id:'r1',estado:'completado',creado:new Date().toISOString(),albaran:{id:'a2',numero:M,creado:new Date().toISOString(),items:[{nombre:M,cantidad:M,color:M}]},items:[{nombre:M,cantidad:M}]}];""")
  pg.goto('file://'+str(WEB/'index.html'));pg.wait_for_timeout(1200);return pg,errs
pwn=lambda pg:pg.evaluate('window.__pwn===1')
with sync_playwright() as p:
  exe=next((x for x in ['/usr/bin/google-chrome','/usr/bin/chromium'] if os.path.exists(x)),None)
  b=p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()
  for w in (390,1194):
    pg,errs=pagina(b,w)
    pg.evaluate('abrirAlmacen()');pg.wait_for_timeout(700);pg.evaluate("elegirModulo('pedidos');goTab(1)");pg.wait_for_timeout(400)
    espera(pg.locator('.irow,.ad-fila').count()>0 and not pwn(pg),f'almacén {w}px: el pedido se ve y no ejecuta nada')
    pg.evaluate("modoAlm('ubicacion')");pg.wait_for_timeout(300)
    if not pg.locator('.pick-row').count(): pg.evaluate("document.body.insertAdjacentHTML('beforeend',htmlPicking(DB.pedidos))")
    pg.evaluate("window.editarUbicacion=x=>{window.__ub=x}");pg.locator('.pick-ubic').last.dispatch_event('click')
    espera(not pwn(pg) and pg.evaluate('window.__ub===window.__M'),f'almacén por ubicación {w}px: el dato llega entero y no se ejecuta')
    espera(not errs,'sin errores: '+'; '.join(errs)[:200])
  pg,errs=pagina(b)
  # Lista 86: cada fila con su botón
  r=pg.evaluate("""()=>{const d=document.createElement('table');document.body.append(d);window.resolverFaltante=(i,n)=>{window.__f=[i,n]};window.cambiarEstado86=i=>{window.__e=i};
    d.innerHTML=fila86([{id:'f1',restaurante_id:'r1',nombre:__M,zona:__M,nota:__M,origen:__M,creado_por:__M,creado:new Date().toISOString()}]);
    d.querySelector('.btn-repuesto').click();d.querySelector('select').dispatchEvent(new Event('change',{bubbles:true}));return [__f[0][0]==='f1',__f[1]===__M,__e[0]==='f1']}""")
  pg.wait_for_timeout(200);espera(r==[True,True,True] and not pwn(pg),'lista 86: «Repuesto» funciona y no ejecuta nada')
  # Código de barras malicioso
  pg.evaluate("""()=>{dialogo({html:'<div id="esc-res"></div>',botones:[{texto:'x',valor:1}]});window.mensajeEscaner=h=>{const d=document.createElement('div');d.id='zz';d.innerHTML=h;document.body.append(d)};window.ESC=window.ESC||{}}""")
  pg.evaluate("void leerCodigo(__M)");pg.wait_for_timeout(200);pg.locator('#zz button').dispatch_event('click')
  espera(not pwn(pg) and pg.evaluate("ESC.asignar===__M.trim()"),'escáner: un código con código escondido no se ejecuta')
  espera(pg.evaluate("urlSegura('javascript:alert(1)')===''&&urlSegura('https://x/y.jpg')==='https://x/y.jpg'"),'fotos: solo se enlazan direcciones https')
  espera(pg.evaluate("!notaBit({id:'n',creado:new Date().toISOString(),tipo:'otro',texto:__M,foto_url:'javascript:window.__pwn=1'}).includes('javascript:')"),'bitácora: una foto con javascript: no sale')
  # Atributo con comillas en todas las formas de uso
  espera(pg.evaluate("""()=>{window.__guarda=v=>{window.__z=v};const d=document.createElement('div');document.body.append(d);for(const q of ['"',"'"]){d.innerHTML='<a data-click='+q+'__guarda('+jsTxt(__M+'\\\\ \\n</script>&#39;')+')'+q+'></a>';d.firstChild.click();if(window.__z!==__M+'\\\\ \\n</script>&#39;')return false}return true}""") and not pwn(pg),'jsTxt: el texto llega igual en los dos tipos de comillas')
  # Mis pedidos
  pg.evaluate("abrirRestaurante(UI.restaurantes[0])");pg.wait_for_timeout(500);pg.evaluate("elegirModulo('pedidos');goTab(0);subPedidos('mis')");pg.wait_for_timeout(600)
  espera(pg.locator('#lista-mis').inner_text()!='' and not pwn(pg),'mis pedidos: no ejecuta nada')
  # Sesión cerrada por el servidor
  pg.evaluate("window.__sale=null;sb.auth.signOut=async o=>{window.__sale=o};void 0")
  espera(pg.evaluate("(async()=>{const r=sb.rpc;sb.rpc=async n=>({data:null,error:{message:'x'}});const a=await sesionSigue();sb.rpc=async n=>({data:true});const c=await sesionSigue();sb.rpc=r;return a&&c&&!window.__sale})()"),'con error o sesión abierta no se echa a nadie')
  espera(pg.evaluate("(async()=>{sb.rpc=async n=>({data:n==='sesion_vigente'?false:null});return (await sesionSigue())===false&&window.__sale.scope==='local'})()"),'sesión cerrada en el servidor: vuelve a la entrada')
  espera(not errs,'sin errores: '+'; '.join(errs)[:200]);b.close()
print('TODO OK' if not fallos else f'{len(fallos)} fallo(s)');raise SystemExit(1 if fallos else 0)
