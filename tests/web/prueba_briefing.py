# v39 · Bitácora, tarjeta «Briefing del turno»: relevo, caducidades, lista 86, averías y lo ya resuelto.
# Uso: python3 tests/web/prueba_briefing.py
import pathlib, os, datetime
from playwright.sync_api import sync_playwright
RAIZ=pathlib.Path(__file__).resolve().parents[2]; WEB=RAIZ/'web'; MOCK=str(RAIZ/'tests/web/mock_supabase.js'); OUT=pathlib.Path(os.environ.get('CAPTURAS','/tmp'))
fallos=[]
def espera(c,msg):
  print(('OK    ' if c else 'FALLA ')+msg)
  if not c: fallos.append(msg)
DATOS="""()=>{const T=__T,h='2026-12-30',ho=(t,d)=>(d||h)+'T'+t+':00+01:00',c=(id,p,f,x)=>({id,restaurante_id:'r1',producto:p,fecha:f,estado:'pendiente',accion:'usar',creado:ho('10:00','2026-12-20'),...x});
T.bitacora_tareas=[['Contar la caja','cierre'],['Limpiar la plancha','cierre'],['Encender hornos','apertura']].map((x,i)=>({id:'t'+i,restaurante_id:'r1',fecha:h,turno:x[1],texto:x[0],quitada:false,creado_por:'gerente',hecha_at:x[1]==='apertura'?ho('09:10'):null,hecha_por:'Ana'}));
T.bitacora_notas=[{id:'n1',restaurante_id:'r1',fecha:h,turno:'apertura',tipo:'averia',texto:'La nevera 2 no baja de 6 grados',persona:'Ana',creado:ho('11:20'),cita:'2026-12-31'}];
T.bitacora_relevos=[{id:'r',restaurante_id:'r1',fecha:h,turno:'apertura',nota:'Mesa de 12 a las 21:00, ya está montada.',cerrado_at:ho('16:05'),cerrado_por:'Ana'}];
T.caducidades=[c('c1','Salmón ahumado','2026-12-29'),c('c2','Nata para cocinar','2026-12-30'),c('c3','Queso fresco','2027-01-01'),c('c4','Yogur lejano','2027-01-02'),
  c('c5','Mozzarella','2026-12-30',{estado:'resuelto',resuelto_at:ho('10:32'),resuelto_por_nombre:'Ana'}),c('c6','Otro local','2026-12-30',{restaurante_id:'r2'}),c('c7','Resuelto ayer','2026-12-29',{estado:'resuelto',resuelto_at:ho('20:00','2026-12-29'),resuelto_por_nombre:'Luis'})];
T.faltantes=[{id:'f1',restaurante_id:'r1',nombre:'Limones',estado:'en_camino',origen:'restaurante',creado:ho('12:40')},{id:'f2',restaurante_id:'r1',nombre:'Pan <b>de</b> hamburguesa',estado:'pendiente',origen:'restaurante',creado:ho('13:00')},
  {id:'f3',restaurante_id:'r1',nombre:'Tomate',estado:'pendiente',origen:'restaurante',creado:ho('09:00'),resuelto_at:ho('11:05'),resuelto_como:'albaran'}]}"""
with sync_playwright() as p:
  exe=next((x for x in ['/usr/bin/google-chrome','/usr/bin/chromium'] if os.path.exists(x)),None)
  b=p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()
  w=lambda pg,t=450:pg.wait_for_timeout(t)
  def abrir(rol=None,datos=DATOS):
    pg=b.new_page(viewport={'width':390,'height':1700},device_scale_factor=2,timezone_id='Europe/Madrid',locale='es-ES');pg.errs=[];pg.on('pageerror',lambda e:pg.errs.append(str(e)))
    pg.clock.set_fixed_time(datetime.datetime(2026,12,30,16,10,tzinfo=datetime.timezone.utc))
    pg.route('**/vendor/supabase.js',lambda r:r.fulfill(path=MOCK,content_type='text/javascript'));pg.route('**/sw.js',lambda r:r.fulfill(body='',content_type='text/javascript'))
    if rol: pg.add_init_script('window.__ROL='+rol)
    pg.goto('file://'+str(WEB/'index.html'));w(pg,1200)
    if datos: pg.evaluate(datos)
    pg.evaluate("localStorage.setItem('dev_r1',JSON.stringify({origen:'SALA',persona:'Ana',avisos:true}));sessionStorage.setItem('quien_r1','1');abrirRestaurante(UI.restaurantes.find(r=>r.id==='r1'))");w(pg,900)
    pg.evaluate("elegirModulo('bitacora')");w(pg,700);pg.evaluate("document.querySelectorAll('[id^=overlay].show').forEach(o=>o.classList.remove('show'))");return pg
  pg=abrir();t=pg.inner_text('.bi-previo')
  espera('Briefing del turno' in t and 'Mesa de 12 a las 21:00' in t and 'Relevo de Ana' in t,'relevo arriba')
  espera('1 caducado y 2 que caducan pronto' in t and 'Salmón ahumado (ayer), Nata para cocinar (hoy), Queso fresco (en 2 días)' in t,'caducados y de 0 a 2 días, por fecha')
  espera('Yogur' not in t and 'Otro local' not in t,'ni los de 3 días o más ni los de otro restaurante')
  espera('Faltan 2 productos' in t and 'Limones (en camino)' in t and 'Pan <b>de</b> hamburguesa (sin gestionar)' in t,'lista 86 con su estado y sin HTML del nombre')
  espera('Mozzarella: caducidad resuelta por Ana, 10:32' in t and 'Tomate: servido en albarán, 11:05' in t and 'Resuelto ayer' not in t,'lo resuelto en este día')
  espera('1 avería abierta' in t and pg.locator('text=Marcar resuelta').count()==0,'averías en una línea')
  pg.screenshot(path=str(OUT/'v39_antes_de_empezar.png'))
  pg.click('.bi-previa:has-text("avería abierta")');w(pg,150);espera(pg.locator('text=Marcar resuelta').count()==1 and pg.locator('text=Fecha del técnico').count()==1,'al tocarla salen sus botones')
  pg.click('#bi-turno .chip:has-text("Apertura")');w(pg,150);t=pg.inner_text('.bi-previo');espera('Briefing del turno' in t and 'Resuelto ayer' in t and pg.locator('.bi-previo button:has-text("Leído")').count()==0,'en apertura cuenta lo resuelto desde la tarde anterior, sin su propio relevo')
  pg.click('#bi-turno .chip:has-text("Cierre")');w(pg,150);pg.click('.bi-previo button:has-text("Leído")');w(pg)
  t=pg.inner_text('.bi-previo');espera('Mesa de 12' not in t and 'Salmón' in t and 'Limones' in t,'leído el relevo, sigue lo pendiente')
  pg.evaluate("__T.caducidades.find(c=>c.id==='c1').estado='resuelto';__T.faltantes[0].resuelto_at=new Date().toISOString();__canal.filter(([f])=>f.table==='caducidades'&&!f.filter).forEach(([,cb])=>cb({}))");w(pg,900)
  t=pg.inner_text('.bi-previo');espera('2 caducan pronto' in t and 'Falta 1 producto' in t,'se actualiza sola al llegar un cambio')
  # Horarios: apertura de 06 a 14 y cierre de 14 a 22; la pantalla abierta cambia sola
  hora=lambda h,m=0,d=30:pg.clock.set_fixed_time(datetime.datetime(2026,12,d,h-1,m,tzinfo=datetime.timezone.utc))
  for h,m,t in((6,0,'apertura'),(13,59,'apertura'),(14,0,'cierre'),(21,59,'cierre'),(23,0,'cierre')):
    hora(h,m);espera(pg.evaluate("turnoPorHoraBit()")==t,f'a las {h}:{m:02d} toca {t}')
  hora(13,59);pg.evaluate("__T.bitacora_relevos=[];BIT.turno='apertura';BIT.ahora='';cargarBitacora()");w(pg)
  hora(14,0);pg.evaluate("repasarBit()");w(pg);espera(pg.evaluate("BIT.turno")=='cierre','a las 14:00 pasa sola al cierre')
  pg.click('#bi-turno .chip:has-text("Apertura")');pg.evaluate("repasarBit()");w(pg);espera(pg.evaluate("BIT.turno")=='apertura','si se elige otro turno a mano, se respeta')
  pg.evaluate("__T.faltantes.push({id:'f9',restaurante_id:'r1',nombre:'Hielo',estado:'pendiente',origen:'restaurante',creado:new Date().toISOString()});document.dispatchEvent(new Event('visibilitychange'))");w(pg);espera('Hielo' in pg.inner_text('.bi-previo'),'al volver a la app se pone al día')
  pg.focus('#bi-texto');pg.keyboard.type('a medias');pg.evaluate("repasarBit()");w(pg);espera(pg.input_value('#bi-texto')=='a medias' and pg.evaluate("document.activeElement.id")=='bi-texto','no interrumpe a quien escribe')
  pg.fill('#bi-texto','');pg.evaluate("document.activeElement.blur();__T.faltantes=__T.faltantes.filter(f=>f.id!=='f9');clearTimeout(BIT.espera);cargarBitacora()");w(pg);hora(17,10)
  pg.click('.bi-previa:has-text("caducan pronto")');w(pg);espera(pg.evaluate("UI.tab")==5,'tocar caducidades abre Caducidades')
  pg.evaluate("elegirModulo('bitacora')");w(pg,600);pg.click('.bi-previa:has-text("Falta 1")');w(pg);espera(pg.evaluate("UI.tab===7&&UI.modulo==='pedidos'"),'tocar lo que falta abre la lista 86')
  pg.evaluate("elegirModulo('bitacora')");w(pg,600);pg.click('button[aria-label="Día anterior"]');w(pg);espera(pg.locator('.bi-previo').count()==0,'en días pasados no sale')
  espera(not pg.errs,'sin errores '+str(pg.errs[:2]));pg.close()
  # Cierre automático
  pg=abrir(datos="()=>{const h=hoyBit();__T.bitacora_relevos=[{id:'ra',restaurante_id:'r1',fecha:h,turno:'apertura',cerrado_at:'2026-12-30T13:10:00Z',cerrado_por:'Cierre automático'}]}")
  espera('Cierre automático · apertura del miércoles 30, 14:10' in pg.inner_text('.bi-previo'),'el relevo automático sale en el briefing')
  espera('Si nadie lo cierra, se cierra solo a las 22:10' in pg.inner_text('#bi-turno'),'avisa de la hora del cierre automático')
  pg.click('#bi-turno .chip:has-text("Apertura")');w(pg,150);espera('Turno de apertura cerrado automáticamente · 14:10' in pg.inner_text('.bi-cerrado') and pg.locator('.bi-cerrar').count()==0,'el turno sale cerrado automáticamente')
  pg.screenshot(path=str(OUT/'v41_cierre_automatico.png'),full_page=True);pg.close()
  # Muchos, y nada
  pg=abrir(datos="()=>{__T.faltantes=[];__T.caducidades=Array.from({length:9},(_,i)=>({id:'x'+i,restaurante_id:'r1',producto:'P'+i,fecha:'2026-12-30',estado:'pendiente',accion:'usar'}))}")
  t=pg.inner_text('.bi-previo');espera('9 caducan pronto' in t and 'y 3 más' in t,'la lista larga se recorta')
  pg.evaluate("__T.caducidades=[];cargarBitacora()");w(pg);espera('Nada caduca pronto ni falta producto' in pg.inner_text('.bi-previo'),'sin nada, lo dice')
  pg.evaluate("window.cargarTodasLasFilas=async()=>{throw new Error('x')};cargarBitacora()");w(pg);t=pg.inner_text('.bi-previo');espera('No se han podido cargar las caducidades' in t and 'No se ha podido cargar la lista 86' in t and 'Nada caduca' not in t,'si falla la carga no dice que no hay nada');pg.close()
  # Equipo sin permiso de Caducidades ni de Pedidos
  pg=abrir("{superadmin:false,tipo:'restaurante',accesos:[{restaurante_id:'r1',tipo:'restaurante',permisos:{pedidos:false,bitacora:true}}]}")
  t=pg.inner_text('.bi-previo');espera('Salmón' not in t and 'Mozzarella' not in t and 'Faltan 2' in t and pg.locator('button.bi-previa:has-text("Faltan 2")').count()==0,'sin permiso no salen las caducidades, y la lista 86 no se abre')
  espera(not pg.errs,'sin errores con cuenta de equipo '+str(pg.errs[:2]));pg.close()
  # Almacén: todos los restaurantes, con su nombre
  pg=abrir("{superadmin:false,tipo:'almacen',accesos:[{restaurante_id:'r1',tipo:'almacen',permisos:{}},{restaurante_id:'r2',tipo:'almacen',permisos:{}}]}")
  t=pg.inner_text('.bi-previo');espera('Otro local (hoy · Bar Dos)' in t and 'Limones (en camino · Bar Uno)' in t,'el almacén ve los dos, con su nombre '+repr(t[:300]))
  espera(not pg.errs,'sin errores con almacén '+str(pg.errs[:2]));pg.close();b.close()
print('\n'+('Todo correcto' if not fallos else f'{len(fallos)} fallos'));raise SystemExit(bool(fallos))
