# Prueba del módulo Mermas: anotar con motivo 01–11 (apuntes con id propio), libreta de hoy, cerrar jornada,
# Excel SAP, histórico y ajustes (motivos y correo).
# Uso: python3 tests/web/prueba_mermas.py   (CAPTURAS=/ruta guarda las capturas; por defecto /tmp)
import pathlib, os, json
from playwright.sync_api import sync_playwright
RAIZ=pathlib.Path(__file__).resolve().parents[2]; WEB=RAIZ/'web'; MOCK=str(RAIZ/'tests/web/mock_supabase.js'); OUT=pathlib.Path(os.environ.get('CAPTURAS','/tmp'))
fallos=[]
def espera(c,msg):
  print(('OK    ' if c else 'FALLA ')+msg)
  if not c: fallos.append(msg)
def pagina(b,ancho=390,alto=900):
  pg=b.new_page(viewport={'width':ancho,'height':alto},accept_downloads=True);errs=[];pg.on('pageerror',lambda e:errs.append(str(e)))
  pg.route('**/vendor/supabase.js',lambda r:r.fulfill(path=MOCK,content_type='text/javascript'))
  pg.route('**/sw.js',lambda r:r.fulfill(body='',content_type='text/javascript'))
  pg.add_init_script("localStorage.setItem('dev_r1',JSON.stringify({origen:'SALA',persona:'Persona A',avisos:true}))")
  pg.goto('file://'+str(WEB/'index.html'));pg.wait_for_timeout(1200)
  pg.click('#selector-lista .sel-rest >> nth=0');pg.wait_for_timeout(700)
  pg.click('.lz-card:has-text("Mermas")');pg.wait_for_timeout(500)
  pg.evaluate("document.querySelectorAll('[id^=overlay].show').forEach(o=>o.classList.remove('show'));goTab(8)");pg.wait_for_timeout(800)
  return pg,errs
with sync_playwright() as p:
  exe=next((x for x in ['/usr/bin/google-chrome','/usr/bin/chromium'] if os.path.exists(x)),None)
  b=p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()
  pg,errs=pagina(b)
  # Anotar: empieza en Frecuentes; en «Todo» salen los artículos de la zona SALA
  espera(pg.locator('#me-chips .chip.active').inner_text()=='Frecuentes','Anotar empieza en Frecuentes')
  pg.click('#me-chips .chip:has-text("Todo")');pg.wait_for_timeout(200)
  espera(pg.locator('#me-arts .me-art').count()>=3,'Anotar: artículos de la zona del dispositivo')
  espera(pg.locator('#me-arts >> text=Servilletas').count()==0,'no salen artículos de otra zona (Cocina)')
  espera('Anotado hoy' in pg.inner_text('#me-arts'),'lo ya anotado hoy queda marcado')
  pg.fill('#me-busca','555');pg.wait_for_timeout(200)
  espera(pg.locator('#me-arts .me-art').count()==1 and 'Tónica' in pg.inner_text('#me-arts'),'busca por ID SAP')
  pg.fill('#me-busca','');pg.evaluate("MER.busca='';MER.sec='__todo__';pintarAnotar()")
  pg.screenshot(path=str(OUT/'mermas_anotar.png'))
  # Ficha: sin motivo no se puede anotar; con motivo sí, con id propio
  pg.locator('#me-arts .me-art:has-text("Limones")').click();pg.wait_for_timeout(300)
  espera(pg.locator('.me-motivos-g button').count()==11,'la ficha tiene los 11 motivos')
  espera(pg.locator('#me-ok').is_disabled(),'sin motivo no deja anotar')
  pg.click('.hoja button[aria-label="Uno más"]');pg.locator('.me-motivos-g button',has_text='01').click();pg.wait_for_timeout(200)
  espera('Caducidad' in pg.inner_text('.me-motivo-txt'),'muestra la descripción del motivo 01')
  pg.screenshot(path=str(OUT/'mermas_ficha.png'))
  pg.evaluate('window.__rpc=[]');pg.click('#me-ok');pg.wait_for_timeout(500)
  r=pg.evaluate("(window.__rpc||[]).find(r=>r[0]==='merma_registrar')")
  espera(r and r[1]['p']['motivo']=='01' and r[1]['p']['cantidad']==2 and r[1]['p']['zona']=='SALA' and r[1]['p']['persona']=='Persona A' and len(r[1]['p']['cliente_id'])==36,'anota con motivo, zona, persona e id propio')
  # Otra zona anota lo mismo: otro apunte
  pg.evaluate("DEV.origen='COCINA';DEV.persona='Persona C'")
  pg.evaluate("abrirFichaMerma('a1')");pg.wait_for_timeout(200);pg.locator('.me-motivos-g button',has_text='05').click();pg.click('#me-ok');pg.wait_for_timeout(500)
  ids=pg.evaluate("(window.__rpc||[]).filter(r=>r[0]==='merma_registrar').map(r=>r[1].p.cliente_id)")
  espera(len(ids)==2 and ids[0]!=ids[1],'dos zonas, mismo artículo: dos apuntes con id distinto')
  # Libreta
  pg.evaluate("subMermas('libreta')");pg.wait_for_timeout(600)
  n=pg.locator('#me-libreta .me-linea').count()
  espera(n==3,f'libreta: los 3 apuntes de la jornada por separado ({n})')
  espera('COCINA' in pg.inner_text('#me-libreta') and 'SALA' in pg.inner_text('#me-libreta'),'cada apunte con su zona')
  pg.screenshot(path=str(OUT/'mermas_libreta.png'))
  pg.click('#me-libreta button:has-text("Cerrar jornada")');pg.wait_for_timeout(300);pg.click('#dlg-botones button:has-text("Cerrar jornada")');pg.wait_for_timeout(600)
  espera('Jornada cerrada' in pg.inner_text('#me-libreta') and pg.locator('#me-libreta button:has-text("Excel SAP")').count()==1,'jornada cerrada con Excel SAP y correo')
  espera(pg.locator('#me-libreta .me-borrar').count()==0,'cerrada: ya no se borran apuntes')
  with pg.expect_download() as d: pg.click('#me-libreta button:has-text("Excel SAP")')
  ruta=d.value.path()
  import openpyxl
  import shutil,tempfile;dst=os.path.join(tempfile.mkdtemp(),'m.xlsx');shutil.copy(ruta,dst);espera(d.value.suggested_filename.endswith('.xlsx'),'descarga '+d.value.suggested_filename)
  ws=openpyxl.load_workbook(dst).active;cab=[c.value for c in ws[1]]
  espera(cab[:8]==['ID SAP','Código Producto','Producto','Área','Cantidad','Formato','Código Motivo','Motivo'],'Excel con las columnas de la app antigua '+str(cab[:8]))
  espera(ws.max_row==4,'Excel con una fila por apunte')
  pg.wait_for_timeout(300)
  espera(pg.evaluate("(window.__rpc||[]).some(r=>r[0]==='jornada_enviada')"),'al descargar queda la jornada enviada')
  pg.screenshot(path=str(OUT/'mermas_cerrada.png'))
  # Histórico
  pg.evaluate("subMermas('historico')");pg.wait_for_timeout(600)
  espera(pg.locator('#me-historico .me-jor').count()>=1,'histórico: una tarjeta por jornada')
  # Ajustes: motivos y correo (maestro)
  pg.evaluate("goTab(3)");pg.wait_for_timeout(900)
  espera(pg.locator('.me-mot-row').count()==11 and pg.locator('#aj-correo-mermas').count()==1,'Ajustes: 11 motivos y correo de mermas')
  espera(not errs,'sin errores de JavaScript '+str(errs))
  b.close()
print('Todo correcto' if not fallos else f'{len(fallos)} fallo(s)')
exit(1 if fallos else 0)
