# Prueba del Almacén en tablet (lista + detalle) y de Mis pedidos (línea de estados vertical).
# Uso: python3 tests/web/prueba_almacen_mis.py   (CAPTURAS=/ruta guarda las capturas; por defecto /tmp)
import pathlib, os
from playwright.sync_api import sync_playwright
RAIZ=pathlib.Path(__file__).resolve().parents[2]; WEB=RAIZ/'web'; MOCK=str(RAIZ/'tests/web/mock_supabase.js'); OUT=pathlib.Path(os.environ.get('CAPTURAS','/tmp'))
fallos=[]
def espera(c,msg):
  print(('OK    ' if c else 'FALLA ')+msg)
  if not c: fallos.append(msg)
# Datos genéricos: tres pedidos pendientes para el almacén y cuatro pedidos propios en distintos estados
INIT="""
const ahora=Date.now(),hace=m=>new Date(ahora-m*60000).toISOString();
window.__PED=[
 {id:'q1',restaurante_id:'r1',estado:'pendiente',creado:hace(8),origen:'SALA',creado_por_nombre:'Persona A',preparando_at:hace(3),nota:'Urgente para el turno de tarde',
  items:[{nombre:'Cerveza rubia barril 30 L',cantidad:2,formato:'barril',color:'green'},{nombre:'Tónica 200 ml',cantidad:1,formato:'Caja',color:'green'},
         {nombre:'Limones',cantidad:1,formato:'Caja',color:'red'},{nombre:'Servilletas cóctel',cantidad:3,formato:'paquete'},
         {nombre:'Vasos pinta',cantidad:2,formato:'Caja',color:'amber',nota:'Los de 50 cl'},{nombre:'Hielo en cubitos',cantidad:2,formato:'saco'},{nombre:'Ginebra 70 cl',cantidad:6,formato:'botella'}]},
 {id:'q2',restaurante_id:'r2',estado:'pendiente',creado:hace(15),origen:'COCINA',creado_por_nombre:'Persona B',items:[{nombre:'Aceite de oliva 5 L',cantidad:2,formato:'garrafa'},{nombre:'Sal gruesa',cantidad:1,formato:'paquete'}]},
 {id:'q3',restaurante_id:'r1',estado:'pendiente',creado:hace(62),origen:'COCINA',items:[{nombre:'Harina',cantidad:4,formato:'saco'}]}];
window.__MIS=[
 {id:'m1',restaurante_id:'r1',estado:'pendiente',creado:hace(20),origen:'SALA',creado_por_nombre:'Persona A',preparando_at:hace(5),preparado_por_nombre:'Almacén 1',items:[{nombre:'Tónica 200 ml',cantidad:1,formato:'Caja'},{nombre:'Limones',cantidad:2,formato:'kg'}]},
 {id:'m2',restaurante_id:'r1',estado:'completado',creado:hace(900),origen:'SALA',creado_por_nombre:'Persona B',preparando_at:hace(860),preparado_por_nombre:'Almacén 1',
  albaran:{id:'a2',numero:'ALB-1004',creado:hace(840),items:[{nombre:'Ginebra 70 cl',cantidad:6,formato:'botella',color:'green'},{nombre:'Limones',cantidad:1,formato:'Caja',color:'red'}]},items:[{nombre:'Ginebra 70 cl',cantidad:6},{nombre:'Limones',cantidad:1}]},
 {id:'m3',restaurante_id:'r1',estado:'pendiente',creado:hace(2),origen:'SALA',creado_por_nombre:'Persona C',items:[{nombre:'Servilletas cóctel',cantidad:3,formato:'paquete'}]},
 {id:'m4',restaurante_id:'r1',estado:'completado',creado:hace(1500),origen:'COCINA',creado_por_nombre:'Persona A',
  albaran:{id:'a1',numero:'ALB-1001',creado:hace(1450),recibido_at:hace(1400),recibido_por_nombre:'Persona A',recepcion:[{idx:0,ok:false,nota:'No llegó'}],items:[{nombre:'Harina',cantidad:4,formato:'saco',color:'green'}]},items:[{nombre:'Harina',cantidad:4}]}];
"""
def pagina(b,ancho,alto=860):
  pg=b.new_page(viewport={'width':ancho,'height':alto});errs=[];pg.on('pageerror',lambda e:errs.append(str(e)))
  pg.route('**/vendor/supabase.js',lambda r:r.fulfill(path=MOCK,content_type='text/javascript'))
  pg.route('**/sw.js',lambda r:r.fulfill(body='',content_type='text/javascript'))
  pg.add_init_script(INIT)
  pg.goto('file://'+str(WEB/'index.html'));pg.wait_for_timeout(1200)
  return pg,errs
def almacen(pg):
  pg.evaluate('abrirAlmacen()');pg.wait_for_timeout(700)
  pg.evaluate("elegirModulo('pedidos');goTab(1)");pg.wait_for_timeout(500)
with sync_playwright() as p:
  exe=next((x for x in ['/usr/bin/google-chrome','/usr/bin/chromium'] if os.path.exists(x)),None)
  b=p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()

  # Almacén en tablet horizontal: lista a la izquierda y detalle a la derecha
  pg,errs=pagina(b,1194,834);almacen(pg)
  espera(pg.locator('.alm-div .ai').count()==3,'tablet: lista con los 3 pedidos')
  espera(pg.locator('.ad-fila').count()==7,'tablet: el detalle muestra las 7 líneas del primer pedido')
  espera('4 de 7 marcados' in pg.inner_text('.ad-pie'),'tablet: barra de progreso «4 de 7 marcados»')
  espera(pg.locator('.ad-pie >> text=Generar albarán').count()==1,'tablet: «Generar albarán» en el pie')
  pg.screenshot(path=str(OUT/'alm_tablet_1194.png'))
  # Marcar una línea con el botón verde llama a marcar_item
  pg.evaluate('window.__rpc=[]')
  pg.locator('.ad-fila').nth(3).locator('.am-v').click();pg.wait_for_timeout(300)
  espera(pg.evaluate("(window.__rpc||[]).some(r=>r[0]==='marcar_item'&&r[1].p_idx===3&&r[1].p_color==='green')"),'tablet: el botón verde marca la línea')
  espera('5 de 7 marcados' in pg.inner_text('.ad-pie'),'tablet: el progreso sube a 5 de 7')
  # Elegir otro pedido de la lista
  pg.locator('.ai').nth(1).click();pg.wait_for_timeout(300)
  espera(pg.locator('.ad-fila').count()==2 and 'COCINA' in pg.inner_text('.ad-cab'),'tablet: al tocar otro pedido se ve su detalle')
  # Por ubicación sigue igual (sin división)
  pg.evaluate("modoAlm('ubic')");pg.wait_for_timeout(300)
  espera(pg.locator('.alm-div').count()==0,'por ubicación no usa la vista dividida')
  pg.evaluate("modoAlm('ped')")
  espera(pg.evaluate("document.documentElement.scrollWidth<=innerWidth"),'tablet: sin desplazamiento horizontal')
  espera(not errs,'tablet: sin errores de JavaScript '+str(errs))

  # Tablet vertical (820) y escritorio (1280)
  for ancho in (820,1280):
    pg,errs=pagina(b,ancho,1100 if ancho==820 else 860);almacen(pg)
    espera(pg.locator('.alm-div').count()==1 and pg.evaluate("document.documentElement.scrollWidth<=innerWidth"),f'{ancho} px: vista dividida sin desplazamiento horizontal')
    pg.screenshot(path=str(OUT/f'alm_{ancho}.png'))
    espera(not errs,f'{ancho} px: sin errores de JavaScript '+str(errs))

  # Móvil: el almacén sigue con las tarjetas desplegables
  pg,errs=pagina(b,390);almacen(pg)
  espera(pg.locator('.alm-div').count()==0 and pg.locator('#lista-pedidos .card').count()==3,'móvil: almacén con tarjetas desplegables')
  # Girar a horizontal cambia a la vista dividida
  pg.set_viewport_size({'width':1194,'height':834});pg.wait_for_timeout(300)
  espera(pg.locator('.alm-div').count()==1,'al girar a horizontal pasa a la vista dividida')
  espera(not errs,'móvil: sin errores de JavaScript '+str(errs))

  # Mis pedidos en móvil
  pg,errs=pagina(b,390,1300)
  pg.click('#selector-lista .sel-rest >> nth=0');pg.wait_for_timeout(700)
  pg.click('.lz-card:has-text("Pedidos")');pg.wait_for_timeout(600)
  pg.evaluate("goTab(0);subPedidos('mis');UI.fMis='todos';cargarMisPedidos()");pg.wait_for_timeout(500)
  espera(pg.locator('.mp').count()==4,'Mis pedidos: 4 tarjetas')
  espera(pg.locator('.mp-prep .mp-pasos li').count()==4 and pg.locator('.mp-prep .mp-pasos li.actual').count()==1,'en preparación: 4 pasos con el actual marcado')
  espera(pg.locator('.mp-servido .mp-recibir').count()==1,'servido: «Confirmar recepción» destacado')
  espera(pg.locator('.mp-enviado >> text=Cancelar').count()==1 and pg.locator('.mp-enviado >> text=Corregir').count()==1,'enviado: Corregir y Cancelar a mano')
  espera(pg.locator('.mp-recibido .mp-pasos').count()==0,'recibido: tarjeta compacta, sin línea de estados')
  pg.screenshot(path=str(OUT/'mis_movil_390.png'))
  pg.locator('.mp-prep .mp-botones button').first.click();pg.wait_for_timeout(300)
  espera(pg.locator('.mp-prep .pbody.open .irow').count()==2,'«Artículos» despliega las líneas')
  pg.locator('.mp-recibido .mp-cab').click();pg.wait_for_timeout(300)
  espera(pg.locator('.mp-recibido .pbody.open').count()==1,'la tarjeta recibida se despliega al tocarla')
  espera(pg.evaluate("document.documentElement.scrollWidth<=innerWidth"),'Mis pedidos: sin desplazamiento horizontal')
  espera(not errs,'Mis pedidos: sin errores de JavaScript '+str(errs))
  pg.set_viewport_size({'width':820,'height':1100});pg.evaluate("UI.misAbiertos=new Set();renderMisPedidos()");pg.wait_for_timeout(300)
  pg.screenshot(path=str(OUT/'mis_820.png'))
  b.close()
print('Todo correcto' if not fallos else f'{len(fallos)} fallo(s)')
exit(1 if fallos else 0)
