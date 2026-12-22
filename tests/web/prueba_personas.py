# v25 · Personas del local (no del dispositivo), nombre grande para cambiar de restaurante y supervisor con almacén.
# Uso: python3 tests/web/prueba_personas.py
import pathlib, os
from playwright.sync_api import sync_playwright
RAIZ=pathlib.Path(__file__).resolve().parents[2]; WEB=RAIZ/'web'; MOCK=str(RAIZ/'tests/web/mock_supabase.js'); OUT=pathlib.Path(os.environ.get('CAPTURAS','/tmp'))
fallos=[]
def espera(c,msg):
  print(('OK    ' if c else 'FALLA ')+msg)
  if not c: fallos.append(msg)
PERS="window.__PERS=[{id:'q1',restaurante_id:'r1',nombre:'Laura',activo:true},{id:'q2',restaurante_id:'r1',nombre:'Marc',activo:true},{id:'q3',restaurante_id:'r2',nombre:'De otro',activo:true}];"
REST="window.__ROL={superadmin:false,tipo:'restaurante',accesos:[{restaurante_id:'r1',tipo:'restaurante',permisos:{pedidos:true,bitacora:true,bitacora_gestion:%s}}]};"
with sync_playwright() as p:
  exe=next((x for x in ['/usr/bin/google-chrome','/usr/bin/chromium'] if os.path.exists(x)),None)
  b=p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()
  def abrir(ini,solo_r1=False):
    pg=b.new_page(viewport={'width':390,'height':844});pg.errs=[];pg.on('pageerror',lambda e:pg.errs.append(str(e)))
    pg.route('**/vendor/supabase.js',lambda r:r.fulfill(path=MOCK,content_type='text/javascript'))
    pg.route('**/sw.js',lambda r:r.fulfill(body='',content_type='text/javascript'))
    if ini: pg.add_init_script(ini)
    pg.goto('file://'+str(WEB/'index.html'));pg.wait_for_timeout(1300)
    if solo_r1: pg.evaluate("void abrirRestaurante(UI.restaurantes.find(r=>r.id==='r1'))");pg.wait_for_timeout(900)
    return pg
  # Dispositivo nuevo, equipo: ve la lista del local y no la cambia
  pg=abrir(PERS+REST%'false',True);t=pg.inner_text('#lanzador')
  espera('Laura' in t and 'Marc' in t and 'De otro' not in t,'dispositivo nuevo: los nombres del local')
  espera('Otra persona' not in t and 'Quitar un nombre' not in t and 'Pide a tu gerente' in t,'el equipo no añade ni quita')
  pg.screenshot(path=str(OUT/'v25_quien.png'))
  pg.click('.lz-persona:has-text("Marc")');pg.click('.lz-seguir');pg.wait_for_timeout(400);espera(pg.evaluate("DEV.persona")=='Marc','entra como Marc')
  espera(not pg.errs,'sin errores '+str(pg.errs[:2]));pg.close()
  # Sin lista todavía: como antes, para que nadie se quede fuera
  pg=abrir(REST%'false',True);espera('Otra persona' in pg.inner_text('#lanzador'),'sin lista del gerente, cada dispositivo usa sus nombres');pg.close()
  # Gerente: añade y quita, y queda en el local
  pg=abrir(PERS+REST%'true',True);pg.click('text=Añadir persona');pg.wait_for_timeout(200);pg.fill('#dlg-input','Nuria');pg.click('#dlg-botones button:has-text("Aceptar")');pg.wait_for_timeout(500)
  espera(pg.evaluate("__T.personas.some(p=>p.nombre==='Nuria'&&p.restaurante_id==='r1')") and 'Continuar como Nuria' in pg.inner_text('#lanzador'),'el gerente añade desde «¿Quién eres?»')
  pg.click('.lz-seguir');pg.wait_for_timeout(300);pg.evaluate("elegirModulo('bitacora');subBitacora('gerente')");pg.wait_for_timeout(700)
  espera('Personas de Bar Uno' in pg.inner_text('#bi-gerente') and 'Laura' in pg.inner_text('.bi-personas'),'y las lleva en Bitácora › Gerente')
  pg.click('button[aria-label="Quitar a Laura"]');pg.wait_for_timeout(200);pg.click('#dlg-botones button:has-text("Quitar")');pg.wait_for_timeout(500)
  espera('Laura' not in pg.inner_text('.bi-personas') and pg.evaluate("__T.personas.find(p=>p.nombre==='Laura').activo")==False,'quitar la da de baja, no la borra')
  espera(not pg.errs,'sin errores '+str(pg.errs[:2]));pg.close()
  # Nombre grande = cambiar de restaurante
  pg=abrir('');pg.click('#selector-lista .sel-rest >> nth=0');pg.wait_for_timeout(700)
  espera(pg.inner_text('.lz-local-b').strip()=='Bar Uno' and pg.locator('.lz-cambiar').count()==0,'el restaurante sale en grande y es el botón')
  pg.screenshot(path=str(OUT/'v25_inicio.png'))
  pg.click('.lz-local-b');pg.wait_for_timeout(300);pg.click('#selector-lista .sel-rest >> nth=1');pg.wait_for_timeout(900)
  espera(pg.inner_text('.lz-local-b').strip()=='Bar Dos','cambia de restaurante sin salir del inicio');pg.close()
  # Supervisor de Bar Uno que además lleva el almacén de los dos
  pg=abrir("window.__ROL={superadmin:false,tipo:'supervisor',almacen_extra:'Almacén Central',accesos:[{restaurante_id:'r1',tipo:'supervisor',permisos:{}}]};")
  t=pg.inner_text('#selector-lista');espera('Bar Uno' in t and 'Bar Dos' not in t and 'Almacén' in t,'supervisor con almacén: su restaurante y el almacén '+repr(t))
  pg.click('#selector-lista .sel-rest:has-text("Almacén")');pg.wait_for_timeout(900)
  espera(pg.evaluate("vistaAlmacen()&&UI.restaurantes.length===2&&!!UI.P.almacen&&!UI.P.catalogo"),'en Almacén trabaja con todos los que sirve')
  pg.evaluate("elegirModulo('pedidos')");pg.wait_for_timeout(400);espera(pg.evaluate("UI.tab")==1,'abre la preparación de pedidos')
  pg.evaluate("mostrarSelector()");pg.wait_for_timeout(200);pg.click('#selector-lista .sel-rest:has-text("Bar Uno")');pg.wait_for_timeout(900)
  espera(pg.evaluate("!vistaAlmacen()&&UI.restaurantes.length===1&&!!UI.P.catalogo"),'y al volver, solo el suyo con todo')
  espera(not pg.errs,'sin errores '+str(pg.errs[:2]));pg.close()
  # Administración: crear otro igual
  pg=abrir('');pg.evaluate("""()=>{const o=sb.rpc.bind(sb);sb.rpc=(n,a)=>n==='admin_usuarios'?Promise.resolve({data:[{usuario:'jefa',tipo:'supervisor',restaurantes:['Bar Uno'],restaurante_ids:['r1'],permisos:{},almacen:'Almacén Central'}],error:null}):n==='admin_crear_usuario'?(window.__nu=a,Promise.resolve({data:'x',error:null})):o(n,a);$('overlay-rest').classList.remove('show');goTab(4)}""");pg.wait_for_timeout(800)
  pg.evaluate("void copiarUsuario(0)");pg.wait_for_timeout(200);pg.fill('#cu-usuario','jefa2');pg.click('#dlg-botones button:has-text("Crear usuario")');pg.wait_for_timeout(400)
  espera(pg.evaluate("__nu.p_tipo==='supervisor'&&__nu.p_restaurantes[0]==='r1'&&__nu.p_almacen==='Almacén Central'&&__nu.p_permisos.sync===true"),'crear otro igual copia tipo, restaurantes y almacén')
  espera(not pg.errs,'sin errores '+str(pg.errs[:2]));pg.close();b.close()
print('\n'+('Todo correcto' if not fallos else f'{len(fallos)} fallos'));raise SystemExit(bool(fallos))
