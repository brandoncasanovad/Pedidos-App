# Prueba de los enlaces por código: restaurante (código y solicitudes), supervisor y almacén sin restaurantes, y alta en Administración.
# Uso: python3 tests/web/prueba_enlaces.py   (CAPTURAS=/ruta guarda las capturas; por defecto /tmp)
import pathlib, os, json
from playwright.sync_api import sync_playwright
RAIZ=pathlib.Path(__file__).resolve().parents[2]; WEB=RAIZ/'web'; MOCK=str(RAIZ/'tests/web/mock_supabase.js'); OUT=pathlib.Path(os.environ.get('CAPTURAS','/tmp'))
fallos=[]
def espera(c,msg):
  print(('OK    ' if c else 'FALLA ')+msg)
  if not c: fallos.append(msg)
ENL={'entrantes':[
  {'id':'e1','restaurante_id':'r1','restaurante':'Bar Uno','tipo':'almacen','estado':'pendiente','quien':'Almacén Central','solicitado_por':'almacen1','solicitado_at':'2026-12-13T08:00:00Z'},
  {'id':'e2','restaurante_id':'r1','restaurante':'Bar Uno','tipo':'supervisor','estado':'aceptado','quien':'area1','solicitado_por':'area1','solicitado_at':'2026-12-10T08:00:00Z','resuelto_at':'2026-12-10T09:00:00Z'}],
 'mios':[]}
def pagina(b,init,ancho=390,alto=900):
  pg=b.new_page(viewport={'width':ancho,'height':alto});errs=[];pg.on('pageerror',lambda e:errs.append(str(e)))
  pg.route('**/vendor/supabase.js',lambda r:r.fulfill(path=MOCK,content_type='text/javascript'))
  pg.route('**/sw.js',lambda r:r.fulfill(body='',content_type='text/javascript'))
  pg.add_init_script(init)
  pg.goto('file://'+str(WEB/'index.html'));pg.wait_for_timeout(1300)
  return pg,errs
with sync_playwright() as p:
  exe=next((x for x in ['/usr/bin/google-chrome','/usr/bin/chromium'] if os.path.exists(x)),None)
  b=p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()

  # 1. Responsable de restaurante: punto rojo, código y solicitudes
  rol={'superadmin':False,'tipo':'restaurante','enlaces_pendientes':1,'accesos':[{'restaurante_id':'r1','tipo':'restaurante','permisos':{'pedidos':True,'personalizar':True}}]}
  pg,errs=pagina(b,f"window.__ROL={json.dumps(rol)};window.__ENL={json.dumps(ENL)};")
  if pg.locator('#selector-lista .sel-rest').count(): pg.click('#selector-lista .sel-rest >> nth=0');pg.wait_for_timeout(700)
  if pg.locator('.lz-card:has-text("Pedidos")').count(): pg.click('.lz-card:has-text("Pedidos")');pg.wait_for_timeout(500)
  if pg.locator('#overlay-origen.show').count(): pg.evaluate("$('overlay-origen').classList.remove('show')")
  espera(pg.locator('#btn-cuenta .dot-cuenta').count()==1,'responsable: punto rojo con la solicitud pendiente')
  pg.evaluate("menuCuenta()");pg.wait_for_timeout(400)
  espera(pg.locator('.hoja >> text=Código y enlaces de Bar Uno').count()==1,'menú de cuenta: «Código y enlaces»')
  pg.evaluate("accionCuenta('enlaces')");pg.wait_for_timeout(500)
  espera(pg.inner_text('#enl-cod')=='K7QM-4XPA','se ve el código del restaurante')
  espera(pg.locator('.hoja >> text=Almacén Central').count()==1 and pg.locator('.hoja >> text=Aceptar').count()==1,'se ve la solicitud del almacén con «Aceptar»')
  espera(pg.locator('.hoja >> text=area1').count()==1,'se ve el supervisor ya enlazado')
  pg.screenshot(path=str(OUT/'enl_restaurante.png'))
  pg.evaluate('window.__rpc=[]')
  pg.locator('.hoja button:has-text("Aceptar")').click();pg.wait_for_timeout(400)
  espera(pg.evaluate("(window.__rpc||[]).some(r=>r[0]==='enlace_responder'&&r[1].p_id==='e1'&&r[1].p_aceptar===true)"),'«Aceptar» llama a enlace_responder')
  espera(not errs,'responsable: sin errores de JavaScript '+str(errs))

  # 2. Supervisor sin restaurantes: pantalla para enlazar el primero
  rol={'superadmin':False,'tipo':'supervisor','enlaces_pendientes':0,'accesos':[]}
  pg,errs=pagina(b,f"window.__ROL={json.dumps(rol)};window.__SINREST=true;")
  espera(pg.locator('#v-enlazar').is_visible(),'supervisor sin restaurantes: pantalla «Enlaza tu primer restaurante»')
  pg.fill('#e-cod','zzzz9999');pg.click('#e-cod-b');pg.wait_for_timeout(400)
  espera('no corresponde' in pg.inner_text('#toast'),'código incorrecto: aviso claro')
  pg.fill('#e-cod','k7qm4xpa');pg.wait_for_timeout(100)
  espera(pg.input_value('#e-cod')=='K7QM-4XPA','el código se escribe solo en mayúsculas y con guion')
  pg.click('#e-cod-b');pg.wait_for_timeout(500)
  espera('Solicitud enviada a Bar Uno' in pg.inner_text('#toast'),'código bueno: solicitud enviada')
  pg.screenshot(path=str(OUT/'enl_supervisor_vacio.png'))
  espera(not errs,'supervisor vacío: sin errores de JavaScript '+str(errs))

  # 3. Supervisor con dos restaurantes: empieza en Resumen, sin Administración, gestiona pero no prepara
  rol={'superadmin':False,'tipo':'supervisor','enlaces_pendientes':0,'accesos':[{'restaurante_id':'r1','tipo':'supervisor','permisos':{}},{'restaurante_id':'r2','tipo':'supervisor','permisos':{}}]}
  pg,errs=pagina(b,f"window.__ROL={json.dumps(rol)};",1194,834)
  if pg.locator('#selector-lista .sel-rest').count():
    espera(pg.locator('#selector-lista >> text=Supervisor').count()==2,'selector: los restaurantes salen como «Supervisor»')
    pg.click('#selector-lista .sel-rest >> nth=0');pg.wait_for_timeout(700)
  if pg.locator('.lz-card:has-text("Pedidos")').count(): pg.click('.lz-card:has-text("Pedidos")');pg.wait_for_timeout(600)
  P=pg.evaluate("UI.P")
  espera(P.get('informes') and P.get('catalogo') and P.get('mermas') and not P.get('almacen'),'supervisor: gestiona todo menos preparar pedidos')
  espera(pg.evaluate("UI.tab")==6,'supervisor: empieza en Resumen')
  espera(pg.evaluate("document.getElementById('tab-admin').classList.contains('oculto')"),'supervisor: sin Administración')
  pg.evaluate("menuCuenta()");pg.wait_for_timeout(400)
  espera(pg.locator('.hoja >> text=Restaurantes enlazados').count()==1,'supervisor: «Restaurantes enlazados» en el menú')
  espera(not errs,'supervisor: sin errores de JavaScript '+str(errs))

  # 4. Administración: alta de supervisor y de almacén
  pg,errs=pagina(b,"",1280,1000)
  pg.evaluate("$('overlay-rest').classList.remove('show');goTab(4)");pg.wait_for_timeout(700)
  espera('Almacén Central' in pg.inner_text('#almacenes-lista'),'Administración: lista de almacenes con sus restaurantes')
  pg.select_option('#nu-tipo','almacen');pg.wait_for_timeout(200)
  espera(pg.locator('#nu-alm').count()==1 and pg.locator('input[name="nu-r"]').count()==0,'alta de almacén: se elige el almacén, no los restaurantes')
  pg.fill('#nu-usuario','almacen.prueba');pg.fill('#nu-clave','clave-prueba');pg.fill('#nu-alm','Almacén Central')
  pg.evaluate('window.__rpc=[]');pg.click('#s4 button:has-text("Crear usuario")');pg.wait_for_timeout(400)
  espera(pg.evaluate("(window.__rpc||[]).some(r=>r[0]==='admin_crear_usuario'&&r[1].p_tipo==='almacen'&&r[1].p_almacen==='Almacén Central')"),'crea el usuario de almacén con su almacén')
  pg.wait_for_timeout(300)
  if pg.locator('#dlg-botones button:has-text("Entendido")').count(): pg.click('#dlg-botones button:has-text("Entendido")');pg.wait_for_timeout(300)
  pg.select_option('#nu-tipo','supervisor');pg.wait_for_timeout(200)
  pg.fill('#nu-usuario','area.prueba');pg.fill('#nu-clave','clave-prueba')
  pg.evaluate('window.__rpc=[]');pg.click('#s4 button:has-text("Crear usuario")');pg.wait_for_timeout(400)
  espera(pg.evaluate("(window.__rpc||[]).some(r=>r[0]==='admin_crear_usuario'&&r[1].p_tipo==='supervisor')"),'crea el supervisor sin restaurantes')
  pg.screenshot(path=str(OUT/'enl_admin.png'),full_page=True)
  espera(not errs,'Administración: sin errores de JavaScript '+str(errs))
  b.close()
print('Todo correcto' if not fallos else f'{len(fallos)} fallo(s)')
exit(1 if fallos else 0)
