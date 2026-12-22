# Importación segura del catálogo maestro (vista previa antes de aplicar, Baja, Excel antiguo, historial)
# y gestión de usuarios (bloquear, historial, cambiar mi contraseña).
# Uso: python3 tests/web/prueba_seguridad.py   (necesita playwright, Chrome/Chromium y openpyxl)
import pathlib, os, sys, tempfile, json
from openpyxl import Workbook
from playwright.sync_api import sync_playwright
RAIZ=pathlib.Path(__file__).resolve().parents[2]; WEB=RAIZ/'web'; MOCK=str(RAIZ/'tests/web/mock_supabase.js'); OUT=pathlib.Path(os.environ.get('CAPTURAS','/tmp'))
fallos=[]
def espera(c,msg):
  print(('OK    ' if c else 'FALLA ')+msg)
  if not c: fallos.append(msg)
# Excel de prueba: hoja Catálogo + hoja Info con la fecha de descarga
xls=pathlib.Path(tempfile.mkdtemp())/'catalogo.xlsx'
wb=Workbook();ws=wb.active;ws.title='Catálogo'
ws.append(['Producto','ID_SAP','Unidad','Formatos','Baja'])
ws.append(['Tónica 200 ml','555','ud','Caja=12',''])
ws.append(['Vasos pinta','700','ud','Caja=12',''])
ws.append(['Limones','100200','kg','',''])
ws.append(['Servilletas','','','','Sí'])
ws.append(['Producto fantasma','','','','Sí'])
ws.append(['Ginebra','999','','',''])
info=wb.create_sheet('Info');info.append(['Descargado','2026-12-01T10:00:00.000Z'])
wb.save(xls)
with sync_playwright() as p:
  exe=next((x for x in ['/usr/bin/google-chrome','/usr/bin/chromium'] if os.path.exists(x)),None)
  b=p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()
  pg=b.new_page(viewport={'width':1100,'height':900});errs=[];pg.on('pageerror',lambda e:errs.append(str(e)))
  pg.route('**/vendor/supabase.js',lambda r:r.fulfill(path=MOCK,content_type='text/javascript'))
  pg.route('**/sw.js',lambda r:r.fulfill(body='',content_type='text/javascript'))
  pg.goto('file://'+str(WEB/'index.html'));pg.wait_for_timeout(1200)
  rpc=lambda n:json.loads(pg.evaluate(f'JSON.stringify((window.__rpc||[]).filter(x=>x[0]==="{n}").map(x=>x[1]))'))
  pg.click('#selector-lista .sel-rest >> nth=0');pg.wait_for_timeout(600)
  pg.click('.lz-card:has-text("Pedidos")');pg.wait_for_timeout(400)
  pg.evaluate('goTab(4)');pg.wait_for_timeout(900)

  # --- Catálogo: vista previa
  pg.set_input_files('#maestro-excel',str(xls));pg.wait_for_timeout(900)
  llamadas=rpc('articulos_importar_v2')
  espera(len(llamadas)==1 and llamadas[0]['p_aplicar'] is False,'primero pide la vista previa (no aplica)')
  espera(llamadas and llamadas[0]['p_descargado'].startswith('2026-12-01'),'manda la fecha de descarga de la hoja Info')
  espera(llamadas and any(f.get('baja')=='Sí' for f in llamadas[0]['p_filas']),'lee la columna Baja')
  espera(llamadas and llamadas[0]['p_filas'][0]['fila']==2,'numera las filas como en Excel')
  txt=pg.inner_text('#dlg-cuerpo')
  espera('Vista previa' in txt and 'Todavía no se ha cambiado nada' in txt,'muestra la vista previa')
  espera('rechazados' in txt.lower() and 'Ya tiene el ID SAP' in txt,'muestra los rechazados con su motivo')
  espera('Este Excel es antiguo' in txt,'avisa de Excel antiguo')
  espera('Caja=12' in txt and 'Caja=24' in txt,'muestra el cambio de formatos (antes → después)')
  pg.screenshot(path=str(OUT/'s1_vista_previa.png'))
  # Cambiar de modo vuelve a calcular con sobrescribir
  pg.click('#dlg-botones >> text=Sobrescribir');pg.wait_for_timeout(700)
  ll=rpc('articulos_importar_v2');espera(len(ll)==2 and ll[1]['p_sobrescribir'] is True and ll[1]['p_aplicar'] is False,'«Sobrescribir» recalcula la vista previa')
  # Aplicar: como hay artículos cambiados después de descargar, pide confirmación
  pg.click('#dlg-botones >> text=Aplicar');pg.wait_for_timeout(400)
  espera('después de descargar este Excel' in pg.inner_text('#dlg-cuerpo'),'antes de aplicar avisa otra vez del Excel antiguo')
  pg.click('#dlg-botones >> text=Aplicar igualmente');pg.wait_for_timeout(700)
  ll=rpc('articulos_importar_v2');espera(len(ll)==3 and ll[2]['p_aplicar'] is True and ll[2]['p_sobrescribir'] is True,'aplica con el modo elegido')
  # Historial del catálogo
  pg.click('#admin-maestro >> text=Historial de cambios');pg.wait_for_timeout(600)
  t=pg.inner_text('#dlg-cuerpo');espera('Historial del catálogo' in t and 'Tónica 200 ml' in t and 'Caja=24' in t,'historial del catálogo con antes y después')
  pg.screenshot(path=str(OUT/'s2_historial_catalogo.png'))
  pg.click('#dlg-botones >> text=Cerrar');pg.wait_for_timeout(300)

  # --- Usuarios
  espera('Nunca ha entrado' in pg.inner_text('#usuarios-lista'),'usuarios: muestra quién nunca ha entrado')
  pg.click('#usuarios-lista button:has-text("Bloquear")');pg.wait_for_timeout(300)
  pg.click('#dlg-botones >> text=Bloquear');pg.wait_for_timeout(700)
  ll=rpc('admin_bloquear_usuario');espera(ll and ll[0]=={'p_usuario':'barra1','p_bloquear':True},'bloquea al usuario')
  espera('bloqueado' in pg.inner_text('#usuarios-lista') and pg.locator('#usuarios-lista button:has-text("Desbloquear")').count()==1,'aparece como bloqueado con «Desbloquear»')
  pg.screenshot(path=str(OUT/'s3_usuarios.png'))
  pg.click('#usuarios-lista >> text=Historial de cambios');pg.wait_for_timeout(600)
  t=pg.inner_text('#dlg-cuerpo');espera('Historial de usuarios' in t and 'barra1' in t and 'mermas' in t,'historial de usuarios con los permisos antes y después')
  pg.click('#dlg-botones >> text=Cerrar');pg.wait_for_timeout(300)
  pg.click('#usuarios-lista .del');pg.wait_for_timeout(300)
  espera('Bloquear' in pg.inner_text('#dlg-cuerpo') and 'para siempre' in pg.inner_text('#dlg-cuerpo'),'al borrar sugiere bloquear en su lugar')
  pg.click('#dlg-botones >> text=Cancelar');pg.wait_for_timeout(300)

  # --- Cambiar mi contraseña
  pg.evaluate("window.__clave=null;sb.auth.updateUser=async x=>{window.__clave=x.password;return{error:null}};0")
  pg.click('#btn-cuenta');pg.wait_for_timeout(400);pg.click('#hoja >> text=Cambiar mi contraseña');pg.wait_for_timeout(300)
  pg.fill('#mc-1','prueba-larga-9');pg.fill('#mc-2','abc124');pg.click('#dlg-botones >> text=Cambiar');pg.wait_for_timeout(300)
  espera(pg.evaluate('window.__clave') is None,'no cambia si las contraseñas no coinciden')
  pg.click('#btn-cuenta');pg.wait_for_timeout(400);pg.click('#hoja >> text=Cambiar mi contraseña');pg.wait_for_timeout(300)
  pg.fill('#mc-1','prueba-larga-9');pg.fill('#mc-2','prueba-larga-9');pg.click('#dlg-botones >> text=Cambiar');pg.wait_for_timeout(400)
  espera(pg.evaluate('window.__clave')=='prueba-larga-9','cambia la contraseña propia')
  espera(not errs,'sin errores de JavaScript '+str(errs))
  b.close()
print('\n'+('Todas las pruebas de seguridad correctas' if not fallos else f'{len(fallos)} fallos'));sys.exit(1 if fallos else 0)
