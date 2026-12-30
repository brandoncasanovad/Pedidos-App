# v26 · Pantalla de inicio: el turno de la Bitácora es lo principal y las demás funciones van debajo.
# Uso: python3 tests/web/prueba_inicio.py
import pathlib, os
from playwright.sync_api import sync_playwright
RAIZ=pathlib.Path(__file__).resolve().parents[2]; WEB=RAIZ/'web'; MOCK=str(RAIZ/'tests/web/mock_supabase.js'); OUT=pathlib.Path(os.environ.get('CAPTURAS','/tmp'))
fallos=[]
def espera(c,msg):
  print(('OK    ' if c else 'FALLA ')+msg)
  if not c: fallos.append(msg)
# Seis tareas en el turno de ahora, relevo del día anterior sin leer, una avería y un evento con dos tareas
DATOS="""()=>{const h=hoyBit(),a=sumaDias(h,-1),tu=turnoAhoraBit({}),ev=sumaDias(h,3);
 __T.bitacora_tareas=['Temperaturas de neveras','Encender hornos','Revisar caducidades','Contar el cambio','Limpiar la plancha','Montar la barra'].map((x,i)=>({id:'t'+i,restaurante_id:'r1',fecha:h,turno:tu,texto:x,prioridad:i===5,quitada:false,creado_por:'jefa'}));
 __T.bitacora_tareas.push({id:'e1',restaurante_id:'r1',fecha:ev,turno:'apertura',texto:'Etiquetas',evento_id:'ev1',quitada:false,hecha_at:h},{id:'e2',restaurante_id:'r1',fecha:ev,turno:'apertura',texto:'Extintores',evento_id:'ev1',quitada:false});
 __T.bitacora_eventos=[{id:'ev1',restaurante_id:'r1',titulo:'Auditoría de higiene',tipo:'auditoria',fecha:ev,hora:null}];
 __T.bitacora_notas=[{id:'n1',restaurante_id:'r1',fecha:a,turno:'cierre',tipo:'averia',texto:'La nevera 2 marca 6 grados',persona:'Marc',creado:new Date().toISOString()}];
 __T.bitacora_relevos=[{id:'v1',restaurante_id:'r1',fecha:a,turno:'cierre',nota:'El técnico viene a las 11',cerrado_at:new Date().toISOString(),cerrado_por:'Marc'}];}"""
QUIEN="localStorage.setItem('dev_r1',JSON.stringify({origen:'SALA',persona:'Laura',avisos:true}));sessionStorage.setItem('quien_r1','1');"
def ROL(p): return "window.__ROL={superadmin:false,tipo:'restaurante',accesos:[{restaurante_id:'r1',tipo:'restaurante',permisos:{%s}}]};"%p
with sync_playwright() as p:
  exe=next((x for x in ['/usr/bin/google-chrome','/usr/bin/chromium'] if os.path.exists(x)),None)
  b=p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()
  def abrir(ini='',ancho=390):
    pg=b.new_page(viewport={'width':ancho,'height':844});pg.errs=[];pg.on('pageerror',lambda e:pg.errs.append(str(e)))
    pg.route('**/vendor/supabase.js',lambda r:r.fulfill(path=MOCK,content_type='text/javascript'))
    pg.route('**/sw.js',lambda r:r.fulfill(body='',content_type='text/javascript'))
    if ini: pg.add_init_script(ini)
    pg.goto('file://'+str(WEB/'index.html'));pg.wait_for_timeout(1200);pg.evaluate(DATOS);return pg
  w=lambda pg,t=500:pg.wait_for_timeout(t)
  r1="void abrirRestaurante(UI.restaurantes.find(r=>r.id==='r1'))"
  cabe=lambda pg:pg.evaluate("document.documentElement.scrollWidth<=innerWidth&&[...document.querySelectorAll('#lanzador *')].every(x=>x.getBoundingClientRect().right<=innerWidth+1)")
  # Equipo del local
  pg=abrir(QUIEN+ROL('pedidos:true,mermas:true,inventarios:true,traspasos:true,bitacora:true'));pg.evaluate(r1);w(pg,900)
  t=pg.inner_text('#lanzador')
  espera('Turno de ' in t and 'Quedan 6 tareas' in t and '0/6' in t,'arriba, el turno de ahora con lo que queda')
  espera('El técnico viene a las 11' in t and '1 avería abierta' in t,'relevo sin leer y averías')
  espera(pg.locator('.lz-tarea').count()==4 and 'Montar la barra' in pg.locator('.lz-tarea').first.inner_text() and 'Ver las 6 tareas' in t,'cuatro tareas, la prioritaria primero, y el resto a un toque')
  espera('Auditoría de higiene' in t and '1 de 2 tareas' in t,'próximo evento con sus tareas')
  espera(pg.locator('.lz-card').count()==4 and pg.evaluate("$('lz-bit').getBoundingClientRect().top<document.querySelector('.lz-card').getBoundingClientRect().top"),'las otras cuatro, debajo')
  espera('Hola, Laura' in t and 'No soy Laura' in t,'saluda y deja cambiar de persona');espera(cabe(pg),'cabe en el móvil')
  pg.screenshot(path=str(OUT/'v26_equipo.png'),full_page=True)
  pg.click('.lz-tarea >> nth=0');w(pg)
  espera(pg.locator('.lz-tarea >> nth=0').get_attribute('aria-pressed')=='true' and '1/6' in pg.inner_text('#lz-bit') and pg.evaluate("__T.bitacora_tareas[5].hecha_por")=='Laura','se marca ahí mismo, a su nombre, sin moverse de sitio')
  pg.click('.lz-tarea >> nth=0');w(pg);espera('0/6' in pg.inner_text('#lz-bit'),'y se desmarca')
  for i in range(4): pg.click('.lz-tarea >> nth=%d'%i);w(pg,200)
  espera(pg.locator('.lz-tarea[aria-pressed=false]').count()==2 and '4/6' in pg.inner_text('#lz-bit'),'al acabar las cuatro salen las que faltan')
  pg.evaluate("__T.bitacora_tareas.forEach(t=>t.hecha_at=t.hecha_at||'2026-01-01T10:00:00Z');recargarEnBreve('bitacora')");w(pg,900);espera('Todo hecho' in pg.inner_text('#lz-bit') and '6/6' in pg.inner_text('#lz-bit'),'se pone al día sola con lo que hacen otros')
  pg.click('.lz-bit button:has-text("Anotar")');w(pg,900)
  espera(pg.evaluate("UI.modulo==='bitacora'&&BIT.sub==='turno'&&document.activeElement.id==='bi-texto'"),'Anotar abre la bitácora lista para escribir')
  pg.evaluate("mostrarLanzador()");w(pg);pg.click('.lz-bit button:text-is("Leer")');w(pg,700);espera(pg.locator('.bi-previo button:has-text("Leído")').count()==1,'Leer lleva al relevo')
  pg.evaluate("diaBit(-1)");w(pg);pg.evaluate("mostrarLanzador()");w(pg);espera('6/6' in pg.inner_text('#lz-bit'),'el inicio es siempre de hoy, aunque la bitácora estuviera en otro día')
  pg.click('.lz-prox');w(pg,700);espera(pg.evaluate("BIT.sub==='mes'&&BIT.sel===sumaDias(hoyBit(),3)"),'el evento abre su día en el calendario')
  pg.evaluate("mostrarLanzador()");w(pg);pg.click('.lz-cuenta');w(pg);espera('Cerrar sesión' in pg.inner_text('#hoja'),'la inicial abre Mi cuenta');pg.evaluate('cerrarHoja()')
  pg.click('text=No soy Laura');w(pg);espera('Quién eres' in pg.inner_text('#lanzador'),'No soy Laura vuelve a preguntar')
  espera(not pg.errs,'sin errores '+str(pg.errs[:2]));pg.close()
  # Sin Bitácora: solo las funciones
  pg=abrir(QUIEN+ROL('pedidos:true,mermas:true,inventarios:true'));pg.evaluate(r1);w(pg,900)
  espera(pg.locator('.lz-bit').count()==0 and pg.locator('.lz-card').count()==3,'sin permiso de Bitácora salen solo las funciones');espera(cabe(pg),'cabe');pg.screenshot(path=str(OUT/'v26_sin.png'));espera(not pg.errs,'sin errores '+str(pg.errs[:2]));pg.close()
  # Maestro: cambia de restaurante y no se queda nada del anterior; administración desde el inicio
  pg=abrir();pg.click('#selector-lista .sel-rest >> nth=0');w(pg,900);espera('0/6' in pg.inner_text('#lz-bit'),'el maestro ve el turno del local')
  pg.evaluate("__T.bitacora_relevos=[];__T.bitacora_notas=[];__T.bitacora_eventos=[]")
  pg.click('.lz-local-b');w(pg,300);pg.click('#selector-lista .sel-rest >> nth=1');w(pg,900);t=pg.inner_text('#lanzador')
  espera('Montar la barra' not in t and 'Auditoría' not in t and 'Sin tareas' in t and 'Poner las tareas' in t,'otro restaurante empieza con lo suyo; el gerente puede poner tareas')
  pg.screenshot(path=str(OUT/'v26_vacio.png'));pg.click('text=Poner las tareas');w(pg,700);espera(pg.evaluate("BIT.sub")=='gerente','y lleva a Gerente')
  pg.evaluate("mostrarLanzador()");w(pg);pg.evaluate("accionCuenta('admin')");w(pg);espera(pg.locator('#s4').is_visible(),'Administración se abre desde el inicio')
  # Logo del restaurante (faltaba en la v26)
  pg.evaluate("R.logo_url='logos/reserva.png';mostrarLanzador()");w(pg);espera(pg.evaluate("document.querySelector('.lz-cabeza .lz-logo img').naturalWidth")>0 and cabe(pg),'el logo del restaurante sale en el inicio')
  # Sin conexión: se dice y las funciones siguen
  pg.evaluate("()=>{INI.dia=null;const o=sb.rpc.bind(sb);sb.rpc=(n,a)=>n==='bitacora_dia'?Promise.resolve({data:null,error:{message:'Failed to fetch'}}):o(n,a);mostrarLanzador()}");w(pg,700)
  espera('Sin conexión' in pg.inner_text('#lz-bit') and pg.locator('.lz-card').count()==4,'sin red lo dice y deja usar lo demás')
  espera(not pg.errs,'sin errores '+str(pg.errs[:2]));pg.close()
  # Tablet, y móvil pequeño con textos largos
  pg=abrir(ancho=1024);pg.click('#selector-lista .sel-rest >> nth=0');w(pg,900);pg.screenshot(path=str(OUT/'v26_tablet.png'),full_page=True);pg.close()
  pg=abrir(ancho=320);pg.evaluate("__T.bitacora_tareas[5].texto='Revisar la temperatura de todas las cámaras y apuntarla en la hoja'");pg.click('#selector-lista .sel-rest >> nth=0');w(pg,900);espera(cabe(pg),'cabe en 320 px');pg.screenshot(path=str(OUT/'v26_320.png'),full_page=True);pg.close()
  b.close()
print('\n'+('Todo correcto' if not fallos else f'{len(fallos)} fallos'));raise SystemExit(bool(fallos))
