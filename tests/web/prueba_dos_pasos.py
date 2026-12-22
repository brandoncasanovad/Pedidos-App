# Verificación en dos pasos: activar, entrar con código, quitar, móvil perdido, y avisos con push_guardar.
# Uso: python3 tests/web/prueba_dos_pasos.py   (CAPTURAS=/ruta guarda las capturas)
import pathlib, os
from playwright.sync_api import sync_playwright
RAIZ=pathlib.Path(__file__).resolve().parents[2]; WEB=RAIZ/'web'; MOCK=str(RAIZ/'tests/web/mock_supabase.js'); OUT=pathlib.Path(os.environ.get('CAPTURAS','/tmp'))
fallos=[]
def espera(c,msg):
  print(('OK    ' if c else 'FALLA ')+msg)
  if not c: fallos.append(msg)
# Servicio de códigos simulado: el código bueno es 123456
MFA="""
window.__F=window.__F||[];window.__AAL='aal1';
const _t=setInterval(()=>{if(!window.supabase||window.supabase.__m)return;clearInterval(_t);const cc=window.supabase.createClient;window.supabase.__m=1;
 window.supabase.createClient=(...a)=>{const c=cc(...a);c.auth.refreshSession=async()=>({});c.auth.signOut=async o=>{window.__salir=o};c.auth.mfa={
  getAuthenticatorAssuranceLevel:async()=>({data:{currentLevel:__AAL,nextLevel:__F.some(f=>f.status==='verified')?'aal2':__AAL}}),
  listFactors:async()=>({data:{all:__F,totp:__F.filter(f=>f.status==='verified')}}),
  enroll:async o=>{const f={id:'f'+Math.random(),status:'unverified'};__F.push(f);window.__enr=o;return{data:{id:f.id,totp:{qr_code:'data:image/svg+xml;utf-8,<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 9 9"><path d="M0 0h3v3H0zM6 0h3v3H6zM0 6h3v3H0zM4 4h2v2H4z"/></svg>',secret:'ABCDEFGHJKLMNPQR',uri:'otpauth://totp/Wareorders:x?secret=ABC'}}}},
  challengeAndVerify:async({factorId,code})=>{if(code!=='123456')return{error:{message:'Invalid TOTP code entered'}};__F.find(f=>f.id===factorId).status='verified';window.__AAL='aal2';return{data:{}}},
  unenroll:async({factorId})=>{window.__F=__F.filter(f=>f.id!==factorId);return{data:{}}}};return c}},0);
"""
def pagina(b,antes='',ancho=390,alto=844):
  pg=b.new_page(viewport={'width':ancho,'height':alto});errs=[];pg.on('pageerror',lambda e:errs.append(str(e)))
  src=open(MOCK).read()+';\n'+MFA.replace("const _t=setInterval(()=>{if(!window.supabase||window.supabase.__m)return;clearInterval(_t);","{").replace("return c}},0);","return c}}")
  pg.route('**/vendor/supabase.js',lambda r:r.fulfill(body=src,content_type='text/javascript'))
  pg.route('**/sw.js',lambda r:r.fulfill(body='',content_type='text/javascript'))
  pg.add_init_script(antes);pg.goto('file://'+str(WEB/'index.html'));pg.wait_for_timeout(1300);return pg,errs
with sync_playwright() as p:
  exe=next((x for x in ['/usr/bin/google-chrome','/usr/bin/chromium'] if os.path.exists(x)),None)
  b=p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()
  # Sin activar: entra como siempre y se le ofrece en el inicio
  pg,errs=pagina(b)
  espera(not pg.is_visible('#v-codigo'),'sin activar no pide código')
  pg.evaluate("abrirRestaurante(UI.restaurantes[0]).then(()=>mostrarLanzador());0");pg.wait_for_timeout(900)
  espera(pg.locator('#lz-dos >> text=Protege tu cuenta').count()==1,'el inicio ofrece activarla al maestro');pg.screenshot(path=str(OUT/'dp_inicio.png'))
  pg.click('#lz-dos >> text=Activar');pg.wait_for_timeout(400)
  espera(pg.locator('.dp-qr').is_visible() and 'ABCD EFGH' in pg.inner_text('.dp-clave'),'enseña el QR y la clave');pg.screenshot(path=str(OUT/'dp_activar.png'))
  pg.fill('#dlg-input','000000');pg.click('#dlg-botones >> text=Activar');pg.wait_for_timeout(400)
  espera('no es correcto' in pg.inner_text('#dlg-cuerpo'),'con un código malo no se activa')
  pg.fill('#dlg-input','123 456');pg.click('#dlg-botones >> text=Activar');pg.wait_for_timeout(400)
  espera('activada' in pg.inner_text('#dlg-cuerpo') and pg.evaluate("__F.length===1&&__F[0].status==='verified'"),'con el bueno se activa');pg.click('#dlg-botones >> text=Entendido')
  espera(pg.inner_text('#lz-dos')=='','la tarjeta desaparece')
  # Cancelar no deja restos
  pg.evaluate("window.__F=[];activarDosPasos();0");pg.wait_for_timeout(300);pg.click('#dlg-botones >> text=Ahora no');pg.wait_for_timeout(200)
  espera(pg.evaluate('__F.length')==0,'«Ahora no» no deja nada a medias')
  # Administración: ver quién la tiene y quitarla
  pg.evaluate("""(()=>{const r=sb.rpc;sb.rpc=async(n,a)=>{(window.__ll=window.__ll||[]).push([n,a]);return n==='admin_dos_pasos'?{data:[{usuario:'barra1'}]}:r(n,a)};$('usuarios-lista')||document.body.insertAdjacentHTML('beforeend','<div id="usuarios-lista"></div>');cargarUsuarios()})()""");pg.wait_for_timeout(400)
  espera(pg.evaluate("$('usuarios-lista').innerHTML.split('dos pasos').length-1")==1 and 'Ha perdido el móvil' in pg.evaluate("$('usuarios-lista').innerHTML"),'administración: marca y botón solo en quien la tiene')
  pg.evaluate("quitarDosPasosDe('barra1');0");pg.wait_for_timeout(200);pg.click('#dlg-botones >> text=Quitarla');pg.wait_for_timeout(300)
  espera(pg.evaluate("__ll.some(x=>x[0]==='admin_quitar_dos_pasos'&&x[1].p_usuario==='barra1')"),'la quita otro maestro')
  # Avisos del dispositivo
  pg.evaluate("guardarSubPush({toJSON:()=>({endpoint:'https://web.push.apple.com/z',keys:{p256dh:'k',auth:'a'}})}).then(()=>0)")
  espera(pg.evaluate("__ll.some(x=>x[0]==='push_guardar'&&x[1].p_auth==='a')"),'los avisos se guardan con push_guardar')
  espera(not errs,'sin errores: '+'; '.join(errs)[:200])
  # Activada: al entrar pide el código antes de cargar nada
  for w,h in ((390,844),(1280,800)):
    pg,errs=pagina(b,"window.__F=[{id:'f1',status:'verified'}]",w,h)
    espera(pg.is_visible('#v-codigo') and not pg.evaluate("(window.__rpc||[]).some(x=>x[0]==='mi_rol')"),f'{w}px: pide el código y no carga nada antes');pg.screenshot(path=str(OUT/f'dp_codigo_{w}.png'))
    pg.fill('#c-codigo','111111');pg.click('#b-codigo');pg.wait_for_timeout(300)
    espera(pg.is_visible('#v-codigo') and 'no es correcto' in pg.inner_text('#toast'),f'{w}px: código malo, sigue fuera')
    pg.fill('#c-codigo','123456');pg.click('#b-codigo');pg.wait_for_timeout(900)
    espera(not pg.is_visible('#v-codigo') and pg.evaluate('UI.sesionLista'),f'{w}px: con el código entra')
    espera(not errs,'sin errores: '+'; '.join(errs)[:200])
  b.close()
print('TODO OK' if not fallos else f'{len(fallos)} fallo(s)');raise SystemExit(1 if fallos else 0)
