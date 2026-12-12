# Prueba del módulo Pedidos tras dividir index.html en web/js/*.js, y de la barra superior en móvil.
# Recorre todas las pestañas (maestro, vista Almacén y Mermas/Inventarios) y falla si hay errores de JavaScript.
# Uso: python3 tests/web/prueba_pedidos.py   (CAPTURAS=/ruta guarda las capturas; por defecto /tmp)
import pathlib, os, sys
from playwright.sync_api import sync_playwright
RAIZ=pathlib.Path(__file__).resolve().parents[2]; WEB=RAIZ/'web'; MOCK=str(RAIZ/'tests/web/mock_supabase.js'); OUT=pathlib.Path(os.environ.get('CAPTURAS','/tmp'))
fallos=[]
def espera(c,msg):
  print(('OK    ' if c else 'FALLA ')+msg)
  if not c: fallos.append(msg)
def pagina(b,ancho=400,rol=None):
  pg=b.new_page(viewport={'width':ancho,'height':860});errs=[];pg.on('pageerror',lambda e:errs.append(str(e)))
  pg.route('**/vendor/supabase.js',lambda r:r.fulfill(path=MOCK,content_type='text/javascript'))
  pg.route('**/sw.js',lambda r:r.fulfill(body='',content_type='text/javascript'))
  if rol: pg.add_init_script('window.__ROL='+rol)
  pg.goto('file://'+str(WEB/'index.html'));pg.wait_for_timeout(1200)
  return pg,errs
def visible(pg,sel): return pg.evaluate(f"(()=>{{const e=document.querySelector({sel!r});if(!e)return false;const r=e.getBoundingClientRect();return r.width>0&&r.height>0}})()")
with sync_playwright() as p:
  exe=next((x for x in ['/usr/bin/google-chrome','/usr/bin/chromium'] if os.path.exists(x)),None)
  b=p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()

  # Todos los archivos del núcleo y de Pedidos cargan y definen sus funciones
  pg,errs=pagina(b)
  faltan=pg.evaluate("['iniciar','goTab','abrirMiRestaurante','guardarDev','enviarCola','cargarFaltantes','renderAlmacen','hoyISO','desbloquear','abrirEscaner','idsInformes','editarUbicacion','editarUbicacionInv','esRed','nuevoId','fmtNum'].filter(f=>typeof window[f]!=='function')")
  espera(not faltan,'funciones globales definidas '+str(faltan))

  # Maestro en Bar Uno → Pedidos: barra superior en móvil
  pg.click('#selector-lista .sel-rest >> nth=0');pg.wait_for_timeout(700)
  pg.click('.lz-card:has-text("Pedidos")');pg.wait_for_timeout(600)
  n=pg.evaluate("(()=>{const e=document.getElementById('brand-nombre');return {w:e.getBoundingClientRect().width,s:e.scrollWidth,t:e.textContent}})()")
  espera(n['w']>=n['s']-1 and n['w']>0,f"móvil: el nombre «{n['t']}» se ve entero ({n['w']:.0f} de {n['s']} px)")
  espera(pg.evaluate("document.documentElement.scrollWidth<=innerWidth"),'móvil: sin desplazamiento horizontal')
  espera(visible(pg,'#btn-modulo') and visible(pg,'#btn-cuenta'),'móvil: botón de función y de cuenta visibles')
  pg.screenshot(path=str(OUT/'p0_barra_movil.png'),clip={'x':0,'y':0,'width':400,'height':110})

  # Inicio de Pedidos: sale al abrir la pestaña con el carrito vacío; el buscador lleva a Nuevo pedido
  pg.evaluate('goTab(0)');pg.wait_for_timeout(500)
  espera(pg.evaluate("UI.subPed")=='inicio' and visible(pg,'.ini-nuevo'),'Pedidos abre en Inicio con «Nuevo pedido»')
  espera('falta' in pg.inner_text('#ini-86'),'Inicio avisa de lo que hay en el 86')
  pg.screenshot(path=str(OUT/'p_inicio.png'))
  pg.fill('#ini-buscar','lim');pg.wait_for_timeout(400)
  espera(pg.evaluate("UI.subPed")=='nuevo' and pg.input_value('#buscar-prod')=='lim','el buscador de Inicio abre Nuevo pedido con la búsqueda')
  espera(pg.evaluate("getComputedStyle(document.querySelector('.tabs')).position")=='fixed','móvil: pestañas abajo')
  espera(pg.evaluate("getComputedStyle(document.getElementById('toast')).opacity")=='0','el aviso oculto no se ve')
  pg.evaluate("subPedidos('inicio')")

  # Cada pestaña del módulo Pedidos se pinta sin errores
  for t,nom in [(6,'Resumen'),(0,'Pedidos'),(7,'86'),(2,'Albaranes'),(3,'Ajustes'),(4,'Administración')]:
    pg.evaluate(f'goTab({t})');pg.wait_for_timeout(500)
    activa=pg.evaluate("(document.querySelector('.screen.active')||{}).id||''")
    espera(bool(activa) and pg.evaluate("(document.querySelector('.screen.active')||{innerText:''}).innerText.trim().length>0"),f'pestaña {nom} con contenido ({activa})')
    pg.screenshot(path=str(OUT/f'p_tab{t}.png'),full_page=True)
  pg.evaluate('goTab(7)');pg.wait_for_timeout(400)
  espera('Limones' in pg.inner_text('.screen.active'),'lista 86 muestra el faltante')

  # Ajustes del módulo Inventarios: «Editar» abre la ficha de la ubicación (antes abría la del almacén)
  pg.click('#btn-modulo');pg.wait_for_timeout(300);pg.click('.lz-card:has-text("Inventarios")');pg.wait_for_timeout(600)
  pg.evaluate('goTab(3)');pg.wait_for_timeout(700)
  ed=pg.locator('button.btn-link:has-text("Editar")')
  espera(ed.count()>=1,'Ajustes de Inventarios lista las ubicaciones')
  if ed.count():
    ed.first.click();pg.wait_for_timeout(400)
    espera(pg.locator('#eu-nom').count()==1,'«Editar» abre la ficha de la ubicación de inventario')
    pg.screenshot(path=str(OUT/'p_editar_ubicacion.png'))
    pg.click('#dlg-botones >> text=Cancelar');pg.wait_for_timeout(200)

  # Caducidades (módulo Mermas)
  pg.click('#btn-modulo');pg.wait_for_timeout(300);pg.click('.lz-card:has-text("Mermas")');pg.wait_for_timeout(600)
  pg.evaluate('goTab(5)');pg.wait_for_timeout(500)
  espera(pg.evaluate("(document.querySelector('.screen.active')||{}).id||''")!='','pestaña Caducidades se abre')
  espera(not errs,'sin errores de JavaScript (maestro) '+str(errs))

  # Vista Almacén del maestro
  pg2,e2=pagina(b,1100)
  pg2.evaluate('abrirAlmacen()');pg2.wait_for_timeout(900)
  espera(pg2.evaluate('vistaAlmacen()'),'vista Almacén abierta')
  pg2.evaluate('goTab(1)');pg2.wait_for_timeout(600)
  espera(pg2.evaluate("(document.querySelector('.screen.active')||{innerText:''}).innerText.trim().length>0"),'pestaña Almacén con contenido')
  pg2.screenshot(path=str(OUT/'p_almacen.png'),full_page=True)
  espera(not e2,'sin errores de JavaScript (almacén) '+str(e2))

  # Escritorio: la barra sigue en una sola fila
  pg3,e3=pagina(b,1100)
  pg3.click('#selector-lista .sel-rest >> nth=0');pg3.wait_for_timeout(700);pg3.click('.lz-card:has-text("Pedidos")');pg3.wait_for_timeout(500)
  h=pg3.evaluate("document.querySelector('.topbar').getBoundingClientRect().height")
  espera(h<70,f'escritorio: barra en una fila ({h:.0f} px)')
  espera(not e3,'sin errores de JavaScript (escritorio) '+str(e3))
  b.close()
print('\n'+('Todas las pruebas de Pedidos correctas' if not fallos else f'{len(fallos)} fallos'));sys.exit(1 if fallos else 0)
