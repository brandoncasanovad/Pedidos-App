# Prueba del alta de restaurante (con colores del logo), del aviso de alta pendiente al entrar,
# de las solicitudes en Administración y de los usuarios que gestiona el supervisor en Ajustes.
# Uso: python3 tests/web/prueba_altas.py   (CAPTURAS=/ruta guarda las capturas; por defecto /tmp)
import pathlib, os, json, tempfile
from playwright.sync_api import sync_playwright
from PIL import Image, ImageDraw
RAIZ=pathlib.Path(__file__).resolve().parents[2]; WEB=RAIZ/'web'; MOCK=str(RAIZ/'tests/web/mock_supabase.js'); OUT=pathlib.Path(os.environ.get('CAPTURAS','/tmp'))
fallos=[]
def espera(c,msg):
  print(('OK    ' if c else 'FALLA ')+msg)
  if not c: fallos.append(msg)
# Logo genérico: un cuadrado rojo y una barra azul sobre fondo transparente
LOGO=os.path.join(tempfile.mkdtemp(),'logo.png')
im=Image.new('RGBA',(300,120),(255,255,255,0));d=ImageDraw.Draw(im)
d.rounded_rectangle((10,10,110,110),20,fill=(214,64,40,255));d.rectangle((130,40,290,80),fill=(30,60,120,255));im.save(LOGO)
def pagina(b,init,ancho=390,alto=1200):
  pg=b.new_page(viewport={'width':ancho,'height':alto});errs=[];pg.on('pageerror',lambda e:errs.append(str(e)))
  pg.route('**/vendor/supabase.js',lambda r:r.fulfill(path=MOCK,content_type='text/javascript'))
  pg.route('**/sw.js',lambda r:r.fulfill(body='',content_type='text/javascript'))
  pg.add_init_script(init)
  pg.goto('file://'+str(WEB/'index.html'));pg.wait_for_timeout(1300)
  return pg,errs
with sync_playwright() as p:
  exe=next((x for x in ['/usr/bin/google-chrome','/usr/bin/chromium'] if os.path.exists(x)),None)
  b=p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()

  # 1. Alta de restaurante sin sesión
  pg,errs=pagina(b,"window.__SINSESION=true;")
  espera(pg.locator('#v-entrar button:has-text("Dar de alta un restaurante")').is_visible(),'la entrada ofrece «Dar de alta un restaurante»')
  pg.click('#v-entrar button:has-text("Dar de alta un restaurante")');pg.wait_for_timeout(300)
  pg.fill('#g-nombre','Bar Prueba');pg.fill('#g-email','prueba@ejemplo.test');pg.fill('#g-pass','clave-prueba-1');pg.fill('#g-pass2','clave-prueba-1')
  pg.set_input_files('#v-registro input[type=file]',LOGO);pg.wait_for_timeout(600)
  cols=pg.evaluate("ALTA.colores")
  espera(len(cols)>=2,f'propone colores sacados del logo {cols}')
  rojo=any(int(c[1:3],16)>int(c[5:7],16)+40 for c in cols); azul=any(int(c[5:7],16)>int(c[1:3],16)+40 for c in cols)
  espera(rojo and azul,'entre ellos el rojo y el azul del logo')
  espera(all(pg.evaluate(f"contrasteBlanco('{c}')")>=4.5 for c in cols),'todos se leen bien con texto blanco')
  espera('Bar Prueba' in pg.inner_text('#alta-muestra'),'la muestra enseña cómo quedará')
  pg.screenshot(path=str(OUT/'alta_formulario.png'),full_page=True)
  pg.locator('.alta-color').nth(1).click();pg.wait_for_timeout(150)
  elegido=pg.evaluate("ALTA.color")
  pg.click('#b-registro');pg.wait_for_timeout(500)
  a=pg.evaluate("window.__ALTA")
  espera(a and a['p_correo']=='prueba@ejemplo.test' and a['p_logo'].startswith('data:image/') and a['p_color']==elegido,'envía la solicitud con logo y color elegido')
  espera(pg.locator('#v-aviso').is_visible() and 'Solicitud enviada' in pg.inner_text('#v-aviso'),'confirma que la solicitud se ha enviado')
  espera(not errs,'alta: sin errores de JavaScript '+str(errs))

  # 2. Entrar con una alta pendiente: aviso claro en vez de «contraseña incorrecta»
  pg,errs=pagina(b,"window.__SINSESION=true;window.__ALTAEST={estado:'pendiente',nombre:'Bar Prueba'};")
  pg.fill('#l-email','prueba@ejemplo.test');pg.fill('#l-pass','clave-prueba-1');pg.click('#b-entrar');pg.wait_for_timeout(500)
  espera('pendiente de aprobar' in pg.inner_text('#v-aviso'),'al entrar con un alta pendiente lo dice claro')
  espera(not errs,'entrar: sin errores de JavaScript '+str(errs))

  # 3. Administración: aprobar la solicitud
  pg,errs=pagina(b,"",1280,1000)
  pg.evaluate("$('overlay-rest').classList.remove('show');goTab(4)");pg.wait_for_timeout(700)
  espera('Bar Nuevo' in pg.inner_text('#altas-lista') and pg.locator('#altas-titulo .dot').count()==1,'Administración: solicitud pendiente con contador')
  pg.screenshot(path=str(OUT/'alta_admin.png'),clip={'x':0,'y':0,'width':1280,'height':420})
  pg.evaluate('window.__rpc=[]');pg.click('#altas-lista button:has-text("Aprobar")');pg.wait_for_timeout(300)
  pg.click('#dlg-botones button:has-text("Aprobar")');pg.wait_for_timeout(400)
  espera(pg.evaluate("(window.__rpc||[]).some(r=>r[0]==='admin_alta_resolver'&&r[1].p_aprobar===true)"),'«Aprobar» llama a admin_alta_resolver')
  espera(not errs,'Administración: sin errores de JavaScript '+str(errs))

  # 4. Supervisor: usuarios de su restaurante en Ajustes
  rol={'superadmin':False,'tipo':'supervisor','enlaces_pendientes':0,'accesos':[{'restaurante_id':'r1','tipo':'supervisor','permisos':{}}]}
  pg,errs=pagina(b,f"window.__ROL={json.dumps(rol)};",820,1100)
  if pg.locator('#selector-lista .sel-rest').count(): pg.click('#selector-lista .sel-rest >> nth=0');pg.wait_for_timeout(700)
  if pg.locator('.lz-card:has-text("Pedidos")').count(): pg.click('.lz-card:has-text("Pedidos")');pg.wait_for_timeout(500)
  pg.evaluate("document.querySelectorAll('.show').forEach(o=>{if(o.id&&o.id.startsWith('overlay'))o.classList.remove('show')});goTab(3)");pg.wait_for_timeout(700)
  espera(pg.locator('#ajustes-usuarios').is_visible() and 'barra1' in pg.inner_text('#sup-lista'),'supervisor: ve los usuarios de su restaurante en Ajustes')
  pg.fill('#sup-usuario','cocina.prueba');pg.fill('#sup-clave','clave123')
  pg.evaluate('window.__rpc=[]');pg.click('#ajustes-usuarios button:has-text("Crear usuario")');pg.wait_for_timeout(400)
  espera(pg.evaluate("(window.__rpc||[]).some(r=>r[0]==='sup_crear_usuario'&&r[1].p_restaurante==='r1'&&r[1].p_permisos.pedidos===true)"),'supervisor: crea un usuario en su restaurante')
  if pg.locator('#dlg-botones button:has-text("Entendido")').count(): pg.click('#dlg-botones button:has-text("Entendido")');pg.wait_for_timeout(300)
  pg.click('#sup-lista button:has-text("Permisos")');pg.wait_for_timeout(300)
  pg.locator('input[name="sed-p"][value="informes"]').check();pg.click('#dlg-botones button:has-text("Guardar")');pg.wait_for_timeout(400)
  espera(pg.evaluate("(window.__rpc||[]).some(r=>r[0]==='sup_editar_permisos'&&r[1].p_usuario==='barra1'&&r[1].p_permisos.informes&&r[1].p_permisos.mermas)"),'supervisor: cambia permisos manteniendo los que tenía')
  pg.screenshot(path=str(OUT/'sup_usuarios.png'),full_page=True)
  espera(not errs,'supervisor: sin errores de JavaScript '+str(errs))
  b.close()
print('Todo correcto' if not fallos else f'{len(fallos)} fallo(s)')
exit(1 if fallos else 0)
