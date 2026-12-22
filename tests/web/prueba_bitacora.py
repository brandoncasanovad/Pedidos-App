# v23 · Bitácora: predeterminadas, tareas con check, notas, averías, relevo leído, eventos con sus tareas y permisos.
# Uso: python3 tests/web/prueba_bitacora.py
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
  def abrir(rol=None,ancho=390):
    pg=b.new_page(viewport={'width':ancho,'height':900});pg.errs=[];pg.on('pageerror',lambda e:pg.errs.append(str(e)))
    pg.route('**/vendor/supabase.js',lambda r:r.fulfill(path=MOCK,content_type='text/javascript'))
    pg.route('**/sw.js',lambda r:r.fulfill(body='',content_type='text/javascript'))
    if rol: pg.add_init_script('window.__ROL='+rol)
    pg.goto('file://'+str(WEB/'index.html'));pg.wait_for_timeout(1200);return pg
  limpio=lambda pg:pg.evaluate("document.querySelectorAll('[id^=overlay].show').forEach(o=>o.classList.remove('show'))")
  w=lambda pg,t=450:pg.wait_for_timeout(t)
  ok=lambda pg,t:(pg.click(f'#dlg-botones button:has-text("{t}")'),w(pg))
  pg=abrir()
  pg.click('#selector-lista .sel-rest >> nth=0');w(pg,600)
  espera(pg.locator('.lz-card:has-text("Bitácora")').count()==1,'sale la función Bitácora')
  pg.click('.lz-card:has-text("Bitácora")');w(pg,600);limpio(pg)
  # Gerente: predeterminadas
  pg.click('#bi-st-gerente');w(pg)
  for t,k in(('Temperaturas','apertura'),('Encender hornos','apertura'),('Sacar la basura','cierre')):
    pg.click(f'text=Añadir a {k}');w(pg,150);pg.fill('#bp-texto',t);ok(pg,'Guardar')
  t=pg.inner_text('#bi-gerente');espera(all(x in t for x in('Temperaturas','Encender hornos','Sacar la basura','Todos los días')),'el gerente añade predeterminadas a cada turno')
  pg.click('button[aria-label="Bajar Temperaturas"]');w(pg)
  espera(pg.evaluate("__T.bitacora_plantillas.filter(p=>p.turno==='apertura').sort((a,b)=>a.orden-b.orden).map(p=>p.texto).join()")=='Encender hornos,Temperaturas','cambia el orden')
  pg.click('.bi-txt:has-text("Sacar la basura")');w(pg,150);pg.uncheck('.bp-dia[value="7"]',force=True);ok(pg,'Guardar')
  espera('L M X J V S' in pg.inner_text('#bi-gerente'),'elige los días')
  # Tarea suelta
  pg.click('text=Poner una tarea');w(pg,150);pg.fill('#bt-texto','Revisar extintores');pg.select_option('#bt-turno','apertura');pg.check('#bt-prio');ok(pg,'Poner tarea')
  pg.screenshot(path=str(OUT/'v23_gerente.png'),full_page=True)
  # Turno
  pg.click('#bi-st-turno');w(pg);pg.click('#bi-turno .chip:has-text("Apertura")');w(pg,150)
  t=pg.inner_text('#bi-turno');espera('Temperaturas' in t and 'Encender hornos' in t and 'Revisar extintores' in t and 'Sacar la basura' not in t,'salen solas las de apertura, y la suelta')
  pg.click('.bi-check[aria-label="Dar por hecha Temperaturas"]');w(pg)
  espera(pg.locator('.bi-fila.hecha:has-text("Temperaturas")').count()==1 and '1 de 3' in pg.inner_text('#bi-turno'),'se marca en verde y cuenta')
  # Avería con nota
  pg.fill('#bi-texto','Nevera 2 a 6 grados');pg.click('#bi-turno button:text-is("Anotar")');w(pg)
  t=pg.inner_text('#bi-turno');espera('Averías abiertas' in t and t.count('Nevera 2 a 6 grados')==2 and pg.input_value('#bi-texto')=='','la avería queda abierta y en las notas')
  pg.fill('#bi-texto','a medias');pg.click('#bi-turno .chip:has-text("Personal")');w(pg,150);espera(pg.input_value('#bi-texto')=='a medias','cambiar de tipo no borra lo escrito')
  pg.fill('#bi-texto','')
  pg.screenshot(path=str(OUT/'v23_turno.png'),full_page=True)
  # Cerrar turno y relevo
  pg.click('.bi-cerrar');w(pg,200);espera('sin hacer' in pg.inner_text('#dlg-cuerpo') and 'Revisar extintores' in pg.inner_text('#dlg-cuerpo'),'al cerrar enseña lo que falta')
  pg.fill('#bi-relevo-nota','El técnico viene a las 11');ok(pg,'Cerrar turno')
  espera('Apertura cerrada por' in pg.inner_text('#bi-turno') and pg.locator('.bi-relevo').count()==0,'turno cerrado; el propio turno no se lee a sí mismo')
  pg.click('#bi-turno .chip:has-text("Cierre")');w(pg,150)
  t=pg.inner_text('.bi-relevo');espera('El técnico viene a las 11' in t and 'Nevera 2' in t and 'Revisar extintores' in t,'el siguiente turno ve el relevo')
  pg.screenshot(path=str(OUT/'v23_relevo.png'))
  pg.click('.bi-relevo button:has-text("Leído")');w(pg);espera(pg.locator('.bi-relevo').count()==0 and pg.evaluate("!!__T.bitacora_relevos[0].leido_at"),'leído')
  pg.click('#bi-turno button:text-is("Marcar resuelta")');w(pg,200);pg.fill('#dlg-input','Cambiado el motor');ok(pg,'Aceptar')
  espera('Averías abiertas' not in pg.inner_text('#bi-turno') and 'Cambiado el motor' in pg.inner_text('#bi-turno'),'avería resuelta')
  # Mes: crear evento, sin tareas; el gerente las añade
  pg.click('#bi-st-mes');w(pg);pg.click('text=Añadir un evento');w(pg,250);pg.fill('#be-tit','Auditoría de higiene');ok(pg,'Crear evento')
  espera('Auditoría de higiene' in pg.inner_text('#bi-mes') and pg.evaluate("!__T.bitacora_tareas.some(t=>t.evento_id)"),'crear un evento no crea tareas')
  pg.click('#bi-mes .bi-txt:has-text("Auditoría de higiene")');w(pg,300);espera('Crea las que quieras' in pg.inner_text('#hoja'),'la ficha invita a crear sus tareas')
  pg.click('#hoja button:has-text("Añadir tarea")');w(pg,200);pg.fill('#bt-texto','Etiquetas al día');ok(pg,'Poner tarea');w(pg,300)
  espera('Etiquetas al día' in pg.inner_text('#hoja') and '0 de 1 tareas' in pg.inner_text('#bi-mes'),'la tarea queda en su evento')
  pg.screenshot(path=str(OUT/'v23_evento.png'))
  pg.click('#hoja .bi-check');w(pg,400);espera('1 de 1 tareas' in pg.inner_text('#bi-mes'),'y se marca desde la ficha')
  pg.click('#hoja button:has-text("Marcar como hecho")');w(pg,400);pg.click('#hoja button:has-text("Cerrar")');w(pg,150)
  espera('1 de 1 eventos hechos' in pg.inner_text('#bi-mes') and pg.locator('#bi-mes .bi-fila.hecha').count()==1,'evento hecho en verde')
  # Inventario ligado y repetición
  pg.click('text=Añadir un evento');w(pg,250);pg.fill('#be-tit','Inventario de Barra');pg.select_option('#be-tipo','inventario');pg.select_option('#be-ubi','u-barra|Fruta');pg.select_option('#be-rep','s');ok(pg,'Crear evento')
  espera(pg.evaluate("(()=>{const L=__T.bitacora_eventos.filter(e=>e.serie);return L.length===13&&L.every(e=>e.ubicacion_id==='u-barra'&&e.area==='Fruta')})()"),'evento semanal ligado a su inventario')
  pg.screenshot(path=str(OUT/'v23_mes.png'),full_page=True)
  pg.set_viewport_size({'width':1280,'height':900});w(pg,200);pg.screenshot(path=str(OUT/'v23_mes_pc.png'))
  espera(pg.locator('.bi-etqs em').first.is_visible(),'en ordenador el calendario enseña los nombres')
  # Otro restaurante: nada del anterior
  pg.evaluate("abrirRestaurante(UI.restaurantes[1])");w(pg,900);pg.evaluate("subBitacora('turno')");w(pg)
  espera('Temperaturas' not in pg.inner_text('#bi-turno') and pg.evaluate("R.id")=='r2','otro restaurante empieza con lo suyo')
  espera(not pg.errs,'sin errores de JavaScript '+str(pg.errs[:2]));pg.close()
  # Equipo del local: usa la bitácora pero no la gestiona
  pg=abrir("{superadmin:false,tipo:'restaurante',accesos:[{restaurante_id:'r1',tipo:'restaurante',permisos:{pedidos:false,bitacora:true}}]}");
  pg.evaluate("localStorage.setItem('dev_r1',JSON.stringify({origen:'SALA',persona:'Ana',avisos:true}));sessionStorage.setItem('quien_r1','1');abrirRestaurante(UI.restaurantes.find(r=>r.id==='r1'))");w(pg,900);pg.evaluate("elegirModulo('bitacora')");w(pg,600);limpio(pg)
  espera(not pg.locator('#bi-st-gerente').is_visible() and pg.locator('text=Añadir una tarea').count()==0,'el equipo no ve Gerente ni puede poner tareas')
  pg.click('#bi-st-mes');w(pg);espera(pg.locator('text=Añadir un evento').count()==0,'ni crear eventos')
  espera(not pg.errs,'sin errores con cuenta de restaurante '+str(pg.errs[:2]));pg.close()
  b.close()
print('\n'+('Todo correcto' if not fallos else f'{len(fallos)} fallos'));raise SystemExit(bool(fallos))
