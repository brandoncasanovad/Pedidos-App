# v15 · productos «solo mermas» (uso='mermas'): no salen en Nuevo pedido, 86 ni traspasos; sí en Mermas.
# Uso: python3 tests/web/prueba_uso.py
import pathlib, os
from playwright.sync_api import sync_playwright
RAIZ=pathlib.Path(__file__).resolve().parents[2]; WEB=RAIZ/'web'; MOCK=str(RAIZ/'tests/web/mock_supabase.js')
fallos=[]
def espera(c,msg):
  print(('OK    ' if c else 'FALLA ')+msg)
  if not c: fallos.append(msg)
with sync_playwright() as p:
  exe=next((x for x in ['/usr/bin/google-chrome','/usr/bin/chromium'] if os.path.exists(x)),None)
  b=p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()
  pg=b.new_page(viewport={'width':390,'height':900});errs=[];pg.on('pageerror',lambda e:errs.append(str(e)))
  pg.route('**/vendor/supabase.js',lambda r:r.fulfill(path=MOCK,content_type='text/javascript'))
  pg.route('**/sw.js',lambda r:r.fulfill(body='',content_type='text/javascript'))
  pg.add_init_script("localStorage.setItem('dev_r1',JSON.stringify({origen:'SALA',persona:'Persona A',avisos:true}))")
  pg.goto('file://'+str(WEB/'index.html'));pg.wait_for_timeout(1200)
  pg.click('#selector-lista .sel-rest >> nth=0');pg.wait_for_timeout(700)
  pg.click('.lz-card:has-text("Pedidos")');pg.wait_for_timeout(500)
  pg.evaluate("document.querySelectorAll('[id^=overlay].show').forEach(o=>o.classList.remove('show'))")
  r=pg.evaluate("""()=>{
    const pz=DB.productos.filter(p=>mismaZona(p.zona,DEV.origen));
    const a=pz[0].area, enArea=pz.filter(p=>p.area===a);
    if(!DB.areas.some(x=>x.nombre===a))DB.areas.push({id:'ar1',nombre:a,zona:DEV.origen});
    const antes=seccionesZona().some(s=>s.nombre===a), n0=productosZona().length;
    pz[0].uso='mermas';
    const r1={quitado:!productosZona().some(p=>p.id===pz[0].id), n:productosZona().length===n0-1,
      sigue:enArea.length>1?seccionesZona().some(s=>s.nombre===a):true,
      merma:prodsDe(R.id).some(p=>p.id===pz[0].id), tras:!surtidoTr(R.id).some(p=>p.id===pz[0].id)};
    enArea.forEach(p=>p.uso='mermas');
    r1.oculta=antes&&!seccionesZona().some(s=>s.nombre===a);
    enArea.forEach(p=>p.uso='pedidos');
    const q=pz[1]||pz[0];q.uso='solo_pedidos';
    r1.soloPed=productosZona().some(p=>p.id===q.id)&&!articulosZonaMermas().some(x=>x.a.id===q.articulo_id);
    renderPedidoUI();return r1}""")
  espera(r['quitado'] and r['n'],'el producto solo de mermas no sale en Nuevo pedido')
  espera(r['sigue'],'su sección sigue mientras tenga productos de pedidos')
  espera(r['oculta'],'una sección con solo productos de mermas no sale en Nuevo pedido')
  espera(r['merma'],'en Mermas sí sale')
  espera(r['tras'],'no sale en traspasos')
  espera(r['soloPed'],'solo pedidos: sale en Nuevo pedido y no al anotar mermas')
  # Caducidades en todas las funciones
  espera(pg.evaluate("['pedidos','mermas','inventarios','traspasos'].every(m=>{UI.modulo=m;return enModulo(5)})"),'Caducidades sale en todas las funciones')
  # Mermas: se puede elegir la zona
  pg.evaluate("R.mermas_por_zona=true;UI.modulo='mermas';document.querySelectorAll('[id^=overlay].show').forEach(o=>o.classList.remove('show'));goTab(8)");pg.wait_for_timeout(800)
  pg.evaluate("DB.productos.forEach(p=>{if(p.uso==='mermas'||p.uso==='solo_pedidos')p.uso='pedidos'});MER.sec='__todo__';pintarAnotar()")
  espera(pg.locator('#me-zonas button').count()>=3,'Mermas: botones de zona (Todas, Sala, Cocina)')
  n1=pg.locator('#me-arts .me-fila').count()
  pg.locator('#me-zonas button',has_text='COCINA').click();pg.wait_for_timeout(200)
  pg.evaluate("MER.sec='__todo__';pintarAnotar()")
  espera(pg.evaluate("zonaMer()")=='COCINA' and 'COCINA' in pg.inner_text('#me-zonas button.on'),'al elegir Cocina se anota en Cocina')
  espera(pg.locator('#me-arts >> text=Servilletas').count()>=1,'salen los artículos de Cocina')
  # Restaurante que anota todo junto: sin botones de zona y salen los artículos de todas las zonas
  pg.evaluate("RM.mermas_por_zona=false;MER.zona=undefined;MER.sec='__todo__';pintarAnotar()")
  espera(not pg.locator('#me-zonas').is_visible() and pg.evaluate("zonaMer()")=='','todo junto: sin botones de zona')
  espera(pg.locator('#me-arts >> text=Servilletas').count()>=1 and pg.locator('#me-arts .me-fila').count()>=n1,'todo junto: salen los artículos de todas las zonas')
  pg.evaluate("RM.mermas_por_zona=true;pintarAnotar()")
  espera(pg.locator('#me-zonas').is_visible(),'por zonas: vuelven los botones de zona')
  # Sin decidir: se pregunta a quien puede personalizar
  pg.evaluate("RM.mermas_por_zona=null;MER.preguntado=null;preguntarZonaMermas();0");pg.wait_for_timeout(300)
  espera('Cómo se anotan las mermas' in pg.inner_text('#dlg-cuerpo'),'sin decidir: pregunta por zonas o todo junto')
  pg.locator('#dlg-botones button',has_text='Todo junto').click();pg.wait_for_timeout(300)
  espera(pg.evaluate("RM.mermas_por_zona")==False,'guarda «todo junto»')
  # Ver como tabla y copiar columnas
  pg.evaluate("verTabla('Prueba',[['Restaurante','Bar']],['ID SAP','Producto','Cantidad'],[{'ID SAP':'123','Producto':'Pan','Cantidad':1.5},{'ID SAP':'456','Producto':'Leche','Cantidad':2}])")
  espera(pg.locator('#vt .vt-t tbody tr').count()==2 and '1,5' in pg.inner_text('#vt .vt-t'),'Ver tabla: filas y decimales con coma')
  pg.evaluate("window._cp=null;copiarTexto=async t=>{window._cp=t;return true}")
  pg.locator('#vt .vt-cp').nth(0).click();pg.wait_for_timeout(150)
  espera(pg.evaluate("window._cp")=='123\n456','Copiar columna: solo esa columna, una por línea')
  pg.locator('#vt button',has_text='Copiar todo').click();pg.wait_for_timeout(150)
  espera(pg.evaluate("window._cp").startswith('ID SAP\tProducto\tCantidad\n123\tPan\t1,5'),'Copiar todo: con títulos y tabuladores')
  pg.keyboard.press('Escape');espera(pg.locator('#vt').count()==0,'Escape cierra la tabla')
  espera(pg.evaluate("UI.rol={superadmin:false};puedeBorrarHist()")==False and pg.evaluate("UI.rol={superadmin:true};puedeBorrarHist()")==True,'Borrar: solo el maestro')
  espera(not errs,'sin errores de JavaScript '+str(errs[:2]))
  b.close()
print('Todo correcto' if not fallos else f'{len(fallos)} fallo(s)'); exit(1 if fallos else 0)
