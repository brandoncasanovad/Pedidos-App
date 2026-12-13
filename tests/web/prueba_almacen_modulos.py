# Almacén: Mermas e Inventario por restaurante (chips) y área, Excel uno por área, y Traspasos De → A.
# Uso: python3 tests/web/prueba_almacen_modulos.py   (CAPTURAS=/ruta guarda las capturas; por defecto /tmp)
import pathlib, os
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
  pg.goto('file://'+str(WEB/'index.html'));pg.wait_for_timeout(1200)
  pg.evaluate('abrirAlmacen()');pg.wait_for_timeout(800)
  return pg,errs
def modulo(pg,m):
  pg.evaluate(f"elegirModulo('{m}')");pg.wait_for_timeout(900)
def descargas(pg,accion,n):
  nombres=[]
  def guarda(d): nombres.append(d.suggested_filename)
  pg.on('download',guarda);accion();pg.wait_for_timeout(1200+600*n);pg.remove_listener('download',guarda)
  return nombres
with sync_playwright() as p:
  exe=next((x for x in ['/usr/bin/google-chrome','/usr/bin/chromium'] if os.path.exists(x)),None)
  b=p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()
  pg,errs=pagina(b)

  # El almacén entra directo a Almacén; con el botón de función ve las cuatro
  espera(pg.evaluate('UI.modulo')=='pedidos' and pg.evaluate('UI.tab')==1,'el almacén sigue entrando directo a preparar pedidos')
  espera(pg.evaluate('modulosDisponibles()')==['pedidos','mermas','inventarios','traspasos'],'el almacén tiene Pedidos, Mermas, Inventarios y Traspasos')
  pg.evaluate('mostrarLanzador()');pg.wait_for_timeout(300)
  espera(pg.locator('.lz-card:has-text("Traspasos")').count()==1,'«¿Qué vas a hacer?» muestra Traspasos')
  pg.screenshot(path=str(OUT/'almacen_funciones.png'))

  # ===== Mermas del almacén =====
  pg.click('.lz-card:has-text("Mermas")');pg.wait_for_timeout(900)
  espera(pg.locator('#me-rests .alm-chip').count()==2,'Mermas: chips con los restaurantes del almacén')
  espera('Bar Uno' in pg.locator('#me-rests .alm-chip.active').inner_text(),'empieza en el primer restaurante')
  pg.evaluate("MER.sec='__todo__';pintarAnotar()");pg.wait_for_timeout(200)
  espera(pg.locator('#me-arts .me-fila').count()==4,'sin zona: salen todos los productos del restaurante (Sala y Cocina)')
  espera(pg.locator('#me-chips .chip:has-text("Fruta")').count()==1,'las secciones son las áreas de pedidos')
  espera('Almacén · mermas de Bar Uno' in pg.inner_text('#me-anotar'),'cabecera: almacén y restaurante')
  pg.locator('#mf-a1 button[aria-label="Añadir uno"]').click();pg.locator('#mf-a1 .me-mot-fila button',has_text='03').click()
  pg.locator('#mf-a4 button[aria-label="Añadir uno"]').click();pg.locator('#mf-a4 .me-mot-fila button',has_text='01').click();pg.wait_for_timeout(150)
  espera('Libreta del almacén para Bar Uno' in pg.inner_text('#me-barra'),'la barra dice que va a la libreta del almacén')
  pg.screenshot(path=str(OUT/'almacen_mermas.png'))
  pg.evaluate('window.__rpc=[]');pg.click('#me-ok');pg.wait_for_timeout(800)
  R=pg.evaluate("(window.__rpc||[]).filter(r=>r[0]==='merma_registrar').map(r=>r[1].p)")
  r=next((x for x in R if x['articulo_id']=='a1'),{})
  espera(len(R)==2 and r.get('almacen') is True and r.get('area')=='Fruta' and r.get('zona') is None and r.get('restaurante_id')=='r1','anota como almacén, con el área y sin zona')
  # Cambiar de restaurante con los chips
  pg.click('#me-rests .alm-chip:has-text("Bar Dos")');pg.wait_for_timeout(800)
  pg.evaluate("MER.sec='__todo__';pintarAnotar()");pg.wait_for_timeout(200)
  espera(pg.locator('#me-arts .me-fila').count()==2,'Bar Dos: sus 2 productos')
  pg.click('#me-rests .alm-chip:has-text("Bar Uno")');pg.wait_for_timeout(800)
  # Libreta agrupada por área; cerrar y Excel uno por área
  pg.evaluate("subMermas('libreta')");pg.wait_for_timeout(700)
  txt=pg.inner_text('#me-libreta')
  espera('FRUTA' in txt.upper() and 'LIMPIEZA' in txt.upper() and 'Libreta del almacén para Bar Uno' in txt,'la libreta del almacén va por áreas: '+txt[:300].replace(chr(10),' | '))
  espera(pg.evaluate("MER.lista.every(m=>!m.zona)") and pg.evaluate("MER.jornada.del_almacen") is True,'la libreta es la del almacén (no la del restaurante)')
  pg.screenshot(path=str(OUT/'almacen_mermas_libreta.png'))
  pg.evaluate("confirmar=async()=>true");pg.evaluate("cerrarJornadaMermas()");pg.wait_for_timeout(700)
  N=descargas(pg,lambda:pg.evaluate(f"excelJornada(MER.jornada.id)"),2)
  hoy=pg.evaluate("fechaArchivo()")
  espera(sorted(N)==sorted([f'Mermas_Bar Uno_Fruta_{hoy}.xlsx',f'Mermas_Bar Uno_Limpieza_{hoy}.xlsx']),'Excel de mermas: uno por área con restaurante y área en el nombre ('+', '.join(N)+')')

  # ===== Inventario del almacén =====
  modulo(pg,'inventarios')
  espera(pg.locator('#iv-rests .alm-chip').count()==2,'Inventario: chips de restaurante')
  espera(pg.locator('#iv-recuento .chips .chip:has-text("Barra")').count()==0,'no salen las ubicaciones del restaurante')
  espera('Empezar inventario completo' in pg.inner_text('#iv-recuento') and '4 artículos en 4 áreas' in pg.inner_text('#iv-recuento'),'inventario con el surtido y las áreas de pedidos')
  pg.evaluate("empezarInventario('completo')");pg.wait_for_timeout(800)
  pg.evaluate("document.querySelectorAll('#dlg-botones button').forEach(b=>{if(/Empezar|Sí|Aceptar/.test(b.textContent))b.click()})");pg.wait_for_timeout(600)
  espera(pg.evaluate("!!INV.inv"),'inventario abierto')
  pg.evaluate("INV.lineas.set('a1',{articulo_id:'a1',cantidad:3,formato:'Caja'});INV.lineas.set('a2',{articulo_id:'a2',cantidad:2,formato:'Caja'})")
  pg.evaluate("window.__T.inventario_lineas.push({id:'x1',inventario_id:INV.inv.id,articulo_id:'a1',nombre:'Limones',id_sap:'100200',area:'Fruta',cantidad:3,formato:'Caja'},{id:'x2',inventario_id:INV.inv.id,articulo_id:'a2',nombre:'Tónica 200 ml',id_sap:'555',area:'Refrescos',cantidad:2,formato:'Caja'})")
  pg.screenshot(path=str(OUT/'almacen_inventario.png'))
  N=descargas(pg,lambda:pg.evaluate("exportarInventario(INV.inv.id)"),2)
  espera(sorted(N)==sorted([f'Inventario_Bar Uno_Fruta_{hoy}.xlsx',f'Inventario_Bar Uno_Refrescos_{hoy}.xlsx']),'Excel de inventario: uno por área ('+', '.join(N)+')')
  pg.evaluate("subInventario('historico')");pg.wait_for_timeout(600)
  espera('Barra' not in pg.inner_text('#iv-historico'),'el histórico del almacén no mezcla los inventarios del restaurante')

  # ===== Traspasos =====
  modulo(pg,'traspasos')
  espera(pg.evaluate('UI.tab')==10 and pg.locator('#tab-tras').is_visible(),'pestaña Traspasos')
  espera('¿De dónde sale?' in pg.inner_text('.tr-dea') and '¿A dónde va?' in pg.inner_text('.tr-dea'),'De → A visible desde el principio')
  pg.click('.tr-paso >> nth=0 >> .alm-chip:has-text("Bar Uno")');pg.wait_for_timeout(300)
  espera('2 en común' in pg.locator('.tr-paso').nth(1).inner_text(),'en A sale cuántos artículos tienen en común')
  espera(pg.locator('.tr-paso >> nth=1 >> .alm-chip:has-text("Bar Uno")').count()==0,'A no ofrece el mismo restaurante')
  pg.click('.tr-paso >> nth=1 >> .alm-chip:has-text("Bar Dos")');pg.wait_for_timeout(300)
  dea=pg.inner_text('.tr-dea')
  espera('Bar Uno' in dea and 'Bar Dos' in dea,'cabecera grande Bar Uno → Bar Dos')
  espera(pg.locator('#tr-arts .me-fila').count()==2,'por defecto solo lo que tienen los dos')
  pg.screenshot(path=str(OUT/'traspaso_nuevo.png'))
  pg.click('.tr-todos input');pg.wait_for_timeout(300)
  espera(pg.locator('#tr-arts .me-fila').count()==4,'«Ver todos» muestra todo el surtido de Bar Uno')
  espera('Bar Dos no lo tiene' in pg.inner_text('#trf-a3'),'avisa de lo que el destino no tiene')
  espera('Sin ID SAP' in pg.inner_text('#trf-a4') and pg.locator('#trf-a4 .qbtn').count()==0,'sin ID SAP no se puede elegir')
  pg.locator('#trf-a1 button[aria-label="Añadir uno"]').click();pg.locator('#trf-a1 button[aria-label="Añadir uno"]').click()
  pg.locator('#trf-a3 button[aria-label="Añadir uno"]').click();pg.wait_for_timeout(200)
  espera('Traspasar 2 artículos' in pg.inner_text('#tr-ok') and '1 que Bar Dos no tiene' in pg.inner_text('#tr-barra'),'la barra cuenta y avisa')
  pg.screenshot(path=str(OUT/'traspaso_marcado.png'),full_page=True)
  pg.evaluate('window.__rpc=[]');pg.click('#tr-ok');pg.wait_for_timeout(400)
  d=pg.inner_text('#dlg-cuerpo')
  espera('Bar Uno' in d and 'Bar Dos' in d and 'Limones' in d and '1 artículo no está' in d,'resumen De → A antes de traspasar, con el aviso')
  pg.screenshot(path=str(OUT/'traspaso_confirmar.png'))
  pg.fill('#tr-nota','Para el fin de semana')
  pg.click('#dlg-botones button:has-text("Traspasar")');pg.wait_for_timeout(700)
  R=pg.evaluate("(window.__rpc||[]).filter(r=>r[0]==='traspaso_crear').map(r=>r[1].p)")
  t=R[0] if R else {}
  espera(len(R)==1 and t.get('origen')=='r1' and t.get('destino')=='r2' and len(t.get('lineas',[]))==2 and t.get('nota')=='Para el fin de semana' and len(t.get('cliente_id',''))==36,'traspaso_crear con De, A, líneas, nota e id propio')
  l=next((x for x in t.get('lineas',[]) if x['articulo_id']=='a1'),{})
  espera(l.get('cantidad')==2 and l.get('formato')=='Caja' and l.get('factor')==10,'línea con cantidad, formato y equivalencia')
  N=descargas(pg,lambda:pg.click('#dlg-botones button:has-text("Descargar Excel SAP")'),1)
  espera(N==[f'Traspaso_Bar Uno_a_Bar Dos_{hoy}.xlsx'],'Excel del traspaso con De y A en el nombre ('+', '.join(N)+')')
  # Histórico
  pg.evaluate("subTraspasos('historico')");pg.wait_for_timeout(700)
  espera(pg.locator('.tr-hist').count()==1 and 'Exportado' in pg.inner_text('.tr-hist'),'histórico con el traspaso exportado')
  pg.click('.tr-hist-cab');pg.wait_for_timeout(300)
  espera('Bar Dos no lo tenía' in pg.inner_text('.tr-hist'),'el histórico recuerda lo que el destino no tenía')
  pg.screenshot(path=str(OUT/'traspaso_historico.png'))
  espera(not errs,'sin errores JS (móvil): '+'; '.join(errs))

  # Tablet y escritorio: capturas del traspaso
  for ancho,alto in ((820,1100),(1280,860)):
    pg2,errs2=pagina(b,ancho,alto);modulo(pg2,'traspasos')
    pg2.evaluate("eligeDe('r1');eligeA('r2')");pg2.wait_for_timeout(300)
    pg2.locator('#trf-a1 button[aria-label="Añadir uno"]').click();pg2.wait_for_timeout(200)
    pg2.screenshot(path=str(OUT/f'traspaso_{ancho}.png'))
    modulo(pg2,'mermas');pg2.screenshot(path=str(OUT/f'almacen_mermas_{ancho}.png'))
    espera(not errs2,f'sin errores JS ({ancho}px): '+'; '.join(errs2))
  b.close()
print('Todo correcto' if not fallos else f'{len(fallos)} fallo(s)')
