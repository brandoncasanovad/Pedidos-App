# Bitácora: tareas próximas (Mes), cumplimiento general y por persona (Gerente), varios locales y lo que ve el equipo.
# Uso: python3 tests/web/prueba_seguimiento.py
import pathlib, os
from playwright.sync_api import sync_playwright
RAIZ=pathlib.Path(__file__).resolve().parents[2]; WEB=RAIZ/'web'; MOCK=str(RAIZ/'tests/web/mock_supabase.js'); OUT=pathlib.Path(os.environ.get('CAPTURAS','/tmp'))
fallos=[]
def espera(c,msg):
  print(('OK    ' if c else 'FALLA ')+msg)
  if not c: fallos.append(msg)
# Datos inventados: los días van contados desde hoy (0) para que la prueba valga cualquier día
DATOS="""()=>{const d=n=>sumaDias(hoyBit(),n),T=[];let i=0;
  const t=(r,f,turno,texto,persona,hecha,por,mas={})=>T.push({id:'s'+(++i),restaurante_id:r,fecha:d(f),turno,texto,persona,prioridad:false,quitada:false,creado_por:'maestro',hecha_at:hecha==null?null:d(hecha)+'T12:00:00Z',hecha_por:por||null,...mas});
  t('r1',-1,'apertura','Temperaturas',null,-1,'Persona A');t('r1',-2,'apertura','Temperaturas',null,-2,'Persona B');t('r1',-3,'apertura','Temperaturas',null,null);
  t('r1',-1,'cierre','Limpiar campana','Persona A',-1,'Persona A');t('r1',-2,'cierre','Limpiar campana','persona a',null);t('r1',-3,'cierre','Limpiar campana','Persona A',null);
  t('r1',-4,'cierre','Contar vajilla','Persona B',-3,'Persona B');t('r1',-1,'cierre','Quitada','Persona B',null,null,{quitada:true});
  t('r1',0,'cierre','Revisar neveras','Persona A',null);
  t('r1',1,'apertura','Recibir al técnico','Persona A',null,null,{prioridad:true});t('r1',3,'cierre','Cambiar aceite',null,null);t('r1',20,'apertura','Preparar auditoría','Persona B',null);
  t('r2',-1,'apertura','Temperaturas',null,-1,'Persona C');t('r2',2,'cierre','Pedir hielo','Persona C',null);
  __T.bitacora_tareas=T;__T.bitacora_plantillas=[['r1','apertura','Temperaturas'],['r1','apertura','Encender hornos'],['r1','cierre','Sacar la basura']].map(([r,k,x],n)=>({id:'p'+n,restaurante_id:r,turno:k,texto:x,dias:null,orden:n,activo:true}))}"""
with sync_playwright() as p:
  exe=next((x for x in ['/usr/bin/google-chrome','/usr/bin/chromium'] if os.path.exists(x)),None)
  b=p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()
  def abrir(rol=None):
    pg=b.new_context(viewport={'width':390,'height':844},device_scale_factor=2).new_page();pg.errs=[];pg.on('pageerror',lambda e:pg.errs.append(str(e)))
    pg.route('**/vendor/supabase.js',lambda r:r.fulfill(path=MOCK,content_type='text/javascript'))
    pg.route('**/sw.js',lambda r:r.fulfill(body='',content_type='text/javascript'))
    if rol: pg.add_init_script('window.__ROL='+rol)
    pg.goto('file://'+str(WEB/'index.html'));pg.wait_for_timeout(1200);pg.evaluate(DATOS);return pg
  limpio=lambda pg:pg.evaluate("document.querySelectorAll('[id^=overlay].show').forEach(o=>o.classList.remove('show'))")
  w=lambda pg,t=450:pg.wait_for_timeout(t)
  mes=lambda pg:pg.inner_text('#bi-mes');ger=lambda pg:pg.inner_text('#bi-gerente')
  def entrar(pg,persona=None):
    if persona: pg.evaluate("n=>{localStorage.setItem('dev_r1',JSON.stringify({origen:'SALA',persona:n,avisos:true}));sessionStorage.setItem('quien_r1','1')}",persona)
    pg.evaluate("abrirRestaurante(UI.restaurantes.find(r=>r.id==='r1'))");w(pg,900);pg.evaluate("elegirModulo('bitacora')");w(pg,600);limpio(pg)
    pg.evaluate("BIT.seg.periodo='d7'");pg.click('#bi-st-mes');w(pg,600)
  # Quien gestiona
  pg=abrir();entrar(pg)
  t=mes(pg);espera(all(x in t for x in('Recibir al técnico','Para Persona A','Cambiar aceite','Preparar auditoría','Mañana')) and 'revisar neveras' not in t.lower().split('tareas próximas')[1] and 'Pedir hielo' not in t,'próximas: desde mañana, solo de este local')
  espera(pg.locator('.bi-pred').count()==7 and '3 predeterminadas' in t,'los 7 días siguientes enseñan las predeterminadas')
  espera(pg.evaluate("[...document.querySelectorAll('#s11 .subtabs button')].every(x=>x.scrollWidth<=x.clientWidth+1)&&document.documentElement.scrollWidth<=innerWidth"),'las pestañas caben en el móvil')
  pg.screenshot(path=str(OUT/'seg_proximas.png'),full_page=True)
  # El calendario: un día futuro, uno pasado y otro sin nada guardado
  def dia(n): pg.evaluate("n=>{const f=sumaDias(hoyBit(),n);BIT.sel=f;BIT.mes=f.slice(0,7);return cargarMesBit()}",n);w(pg,500);return pg.inner_text('#bi-dia-sel')
  d=dia(1);espera(all(x in d for x in('Tareas programadas','Recibir al técnico','Predeterminadas','Temperaturas','Encender hornos','Sacar la basura','Añadir una tarea')) and 'Cambiar aceite' not in d and pg.locator('#bi-dia-sel .bi-check').count()==0,'día futuro: lo programado y las predeterminadas que saldrán')
  espera(pg.inner_text('.bi-dia.sel .bi-num')=='1','el calendario dice cuántas tareas hay puestas')
  pg.screenshot(path=str(OUT/'cal_futuro.png'));pg.click('#bi-dia-sel button:has-text("Añadir una tarea")');w(pg,200)
  espera(pg.evaluate("$('bt-fecha').value===sumaDias(hoyBit(),1)"),'la tarea nueva sale con el día tocado');pg.click('#dlg-botones button:has-text("Cancelar")');w(pg,200)
  pg.evaluate("__T.bitacora_eventos=[{id:'ev1',restaurante_id:'r1',fecha:sumaDias(hoyBit(),-2),tipo:'auditoria',titulo:'Auditoría pasada'}];__T.bitacora_tareas.filter(t=>t.restaurante_id==='r1'&&t.texto==='Temperaturas'&&t.fecha<hoyBit()).forEach(t=>t.plantilla_id='p0')")
  d=dia(-2);espera(all(x in d for x in('1 de 2 hechas','Auditoría pasada','Limpiar campana','Sin hacer','Predeterminadas','Hecha por Persona B')) and 'Añadir una tarea' not in d,'día pasado: eventos, lo hecho, por quién y lo que faltó '+repr(d))
  pg.screenshot(path=str(OUT/'cal_pasado.png'))
  espera('No hay nada guardado' in dia(-6),'día pasado sin nada')
  pg.set_viewport_size({'width':1280,'height':900});dia(1);espera(pg.locator('.bi-dia.sel .bi-num').first.is_visible() and pg.evaluate("document.querySelector('#bi-dia-sel').getBoundingClientRect().left>=document.querySelector('.bi-cal').getBoundingClientRect().right&&document.documentElement.scrollWidth<=innerWidth"),'en ordenador, el número y el día tocado al lado');pg.screenshot(path=str(OUT/'cal_pc.png'));pg.set_viewport_size({'width':390,'height':844})
  dia(0);pg.click('#bi-mes .chip:has-text("Persona B")');w(pg,150);t=mes(pg);espera('Preparar auditoría' in t and 'Cambiar aceite' not in t and 'predeterminadas' not in t,'se filtra por persona')
  pg.click('#bi-mes .chip:text-is("Todas")');pg.click('#bi-st-gerente');w(pg,600);t=ger(pg)
  # 7 tareas pasadas sin contar la quitada ni lo de hoy; 4 hechas, una al día siguiente. Las 3 predeterminadas de hoy tampoco cuentan
  espera('57 %' in t and '4 de 7 tareas hechas' in t and '1 se hizo después de su día' in t,'general: hechas, total y fuera de su día '+repr(t[:160]))
  a=pg.inner_text('.bi-per:has-text("Persona A")');espera('33 %' in a and '1 de 3 a su nombre' in a and 'marcó 2' in a,'personal: junta el nombre aunque cambien las mayúsculas '+repr(a))
  espera('Lo que más se queda sin hacer' in t and '2 de 3' in t,'enseña lo que más falla')
  pg.screenshot(path=str(OUT/'seg_cumplimiento.png'))
  pg.click('.bi-per:has-text("Persona A")');w(pg,300);t=pg.inner_text('#hoja');espera(t.count('Limpiar campana')==2 and 'Revisar neveras' in t and 'Recibir al técnico' in t,'la ficha: sin hacer y próximas')
  pg.screenshot(path=str(OUT/'seg_persona.png'));pg.click('#hoja button:has-text("Cerrar")');w(pg,200)
  pg.click('#bi-gerente .chip:has-text("Todos mis locales")');w(pg,600);t=ger(pg);espera('Por local' in t and 'Bar Dos' in t and '5 de 8 tareas hechas' in t and 'Persona C' in t,'todos mis locales, comparados')
  pg.screenshot(path=str(OUT/'seg_locales.png'),full_page=True)
  pg.click('#bi-gerente .chip:has-text("Mes pasado")');w(pg,500);espera(pg.inner_text('#bi-gerente .chip.active >> nth=1')=='Mes pasado','cambia el periodo')
  pg.click('#bi-st-mes');w(pg,600)
  pg.click('button[aria-label="Quitar la tarea Cambiar aceite"]');w(pg,200);pg.click('#dlg-botones button:has-text("Quitar")');w(pg,500);espera('Cambiar aceite' not in mes(pg),'quien gestiona quita una próxima')
  espera(not pg.errs,'sin errores de JavaScript '+str(pg.errs[:2]))
  pg.evaluate("abrirRestaurante(UI.restaurantes[1])");w(pg,900);pg.evaluate("elegirModulo('bitacora');subBitacora('mes')");w(pg,600);t=mes(pg);espera('Pedir hielo' in t and 'Recibir al técnico' not in t,'otro restaurante, solo lo suyo');pg.close()
  # Equipo: lo del local y lo suyo
  pg=abrir("{superadmin:false,tipo:'restaurante',accesos:[{restaurante_id:'r1',tipo:'restaurante',permisos:{pedidos:false,bitacora:true}}]}");entrar(pg,'Persona A')
  pg.click('#bi-mes .chip:has-text("Para mí")');w(pg,150);t=mes(pg);espera('Recibir al técnico' in t and 'Cambiar aceite' not in t and pg.locator('#bi-mes .rojo').count()==0,'el equipo filtra lo suyo y no puede quitar')
  espera(not pg.locator('#bi-st-gerente').is_visible() and pg.locator('.bi-per').count()==0,'el equipo no ve el cumplimiento de nadie')
  espera(not pg.errs,'sin errores con cuenta de restaurante '+str(pg.errs[:2]));pg.close()
  b.close()
print('\n'+('Todo correcto' if not fallos else f'{len(fallos)} fallos'));raise SystemExit(bool(fallos))
