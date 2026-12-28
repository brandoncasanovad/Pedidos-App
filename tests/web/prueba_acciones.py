# Botones sin código en el HTML (js/acciones.js), política sin «unsafe-inline» y contraseñas filtradas.
# Sirve web/ por http, como en producción. Uso: python3 tests/web/prueba_acciones.py
import pathlib, os, re, threading, functools, hashlib, http.server
from playwright.sync_api import sync_playwright
RAIZ=pathlib.Path(__file__).resolve().parents[2]; WEB=RAIZ/'web'; MOCK=open(RAIZ/'tests/web/mock_supabase.js').read()
fallos=[]
def espera(c,msg):
  print(('OK    ' if c else 'FALLA ')+msg)
  if not c: fallos.append(msg)
# 1. En los archivos
html=(WEB/'index.html').read_text(); js={f.name:f.read_text() for f in (WEB/'js').glob('*.js')}
sin_coment=lambda s:re.sub(r'^\s*//.*$','',s,flags=re.M)
todo=html+''.join(sin_coment(s) for s in js.values())
csp=re.search(r'Content-Security-Policy" content="([^"]+)"',html)[1]
espera("script-src 'self';" in csp,'la política no admite código escrito en el HTML')
espera(not re.search(r'''[\s"'`]on[a-z]+=["']''',todo) and not re.search(r'<script>|javascript:',html),'ningún botón lleva código en el HTML')
decl=set(re.findall(r'^(?:async )?function ([\w$]+)',todo,re.M))
usadas={n for m in re.finditer(r'''data-(?:click|change|input|submit|enter)=(["'])(.*?)\1''',todo) for n in re.findall(r'(?:^|;|`)\s*([\w$]+)\(',m[2])}
espera(len(usadas)>200 and not usadas-decl,'todas las funciones de los botones existen: '+str(usadas-decl))
espera(all(f"js/{n}" in (WEB/'sw.js').read_text() for n in js),'todos los archivos se guardan para abrir sin conexión')

class H(http.server.SimpleHTTPRequestHandler):
  def log_message(s,*a): pass
srv=http.server.ThreadingHTTPServer(('127.0.0.1',0),functools.partial(H,directory=str(WEB)));threading.Thread(target=srv.serve_forever,daemon=True).start()
MALA='verano-azul-1'; huella=hashlib.sha1(MALA.encode()).hexdigest().upper()
with sync_playwright() as p:
  exe=next((x for x in ['/usr/bin/google-chrome','/usr/bin/chromium'] if os.path.exists(x)),None)
  b=p.chromium.launch(executable_path=exe) if exe else p.chromium.launch()
  pg=b.new_context(service_workers='block').new_page();errs=[];pg.on('pageerror',lambda e:errs.append(str(e)))
  pedidas=[]
  def hibp(r):
    pedidas.append(r.request.url)
    r.fulfill(body='0000000000000000000000000000000000A:3\r\n'+huella[5:]+':12\r\n',headers={'access-control-allow-origin':'*'}) if r.request.url.endswith(huella[:5]) else r.fulfill(body=hashlib.sha1(b'x').hexdigest().upper()[5:]+':0\r\n',headers={'access-control-allow-origin':'*'})
  pg.route('**/vendor/supabase.js',lambda r:r.fulfill(body=MOCK,content_type='text/javascript'))
  pg.route('https://api.pwnedpasswords.com/**',hibp)
  pg.goto(f'http://127.0.0.1:{srv.server_port}/');pg.wait_for_timeout(1200)
  # 2. Lo que se bloquea
  pg.evaluate("""()=>{const d=document.createElement('div');d.id='zz';d.innerHTML='<img src="data:," onerror="window.__pwn=1"><a id="z1" onclick="window.__pwn=1">x</a>';document.body.append(d);document.getElementById('z1').click()}""");pg.wait_for_timeout(200)
  espera(pg.evaluate('window.__pwn===undefined'),'un onclick u onerror colado no se ejecuta')
  mal=pg.evaluate("""()=>["fetch('x')","eval('1')","setTimeout('1',0)","constructor('x')","toString()","noExiste()","toast(UI)","toast(this.innerHTML)","toast('a')+1","UI.x=1","toast('a',"].filter(t=>{try{leerAcciones(t,document.body,null);return true}catch(e){return false}})""")
  espera(mal==[],'solo se llama a funciones de la app con datos sencillos: '+str(mal))
  # 3. Lo que funciona
  r=pg.evaluate("""()=>{const L=[];window.zA=(...a)=>L.push(a);const d=document.getElementById('zz');
    d.innerHTML=`<div data-click="zA('fuera')"><button data-u="Ana &quot;1&quot;" data-click="zA('a;b)',-2,1.5,true,null,[1,2]);zA(this.dataset.u,${jsTxt("d'e \\\\ (x);")})"><span id="z2">x</span></button></div><input id="z3" value="7" data-input="zA(this.value)" data-enter="zA('intro')"><form id="z4" data-submit="zA('form')"><button>e</button></form>`;
    document.getElementById('z2').click();const i=document.getElementById('z3');i.dispatchEvent(new Event('input',{bubbles:true}));
    for(const key of ['a','Enter'])i.dispatchEvent(new KeyboardEvent('keydown',{key,bubbles:true}));document.querySelector('#z4 button').click();return L}""")
  espera(r==[['a;b)',-2,1.5,True,None,[1,2]],['Ana "1"',"d'e \\ (x);"],['fuera'],['7'],['intro'],['form']],'clic, escribir, Intro y formularios llegan con sus datos: '+str(r))
  espera(pg.evaluate("getComputedStyle(document.querySelector('#zz div')).cursor")=='pointer','los elementos que no son botones también responden en el iPhone')
  # Todas las acciones pintadas en cada pantalla se entienden
  pg.evaluate("document.getElementById('zz').remove();abrirRestaurante(UI.restaurantes[0]).then(()=>0)");pg.wait_for_timeout(500);n=0;malas=[]
  for m,t in (('pedidos',0),('pedidos',2),('pedidos',5),('pedidos',6),('pedidos',7),('mermas',8),('inventarios',9),('traspasos',10),('bitacora',11),('pedidos',3),('pedidos',4)):
    pg.evaluate(f"UI.modulo='{m}';goTab({t});0");pg.wait_for_timeout(250)
    x=pg.evaluate("""()=>{let n=0;const malas=[];for(const k of ['click','change','input','submit','enter'])for(const el of document.querySelectorAll('[data-'+k+']')){n++;try{leerAcciones(el.dataset[k],el,null)}catch(e){malas.push(e.message)}}return[n,malas]}""");n+=x[0];malas+=x[1]
  espera(n>300 and not malas,f'{n} acciones pintadas, todas correctas: '+str(malas[:3]))
  # 4. Contraseñas filtradas
  espera(pg.evaluate(f"claveFiltrada('{MALA}')") is True and pg.evaluate("claveFiltrada('otra-que-no-sale')") is False,'reconoce una contraseña filtrada')
  espera(pedidas[0]=='https://api.pwnedpasswords.com/range/'+huella[:5],'solo se envían 5 caracteres de la huella')
  pg.evaluate("window.__n=0;sb.auth.updateUser=async()=>{__n++;return{data:{}}};0")
  def cambia(c):
    pg.evaluate("void cambiarMiClave()");pg.fill('#mc-1',c);pg.fill('#mc-2',c);pg.click('#dlg-botones >> text=Cambiar');pg.wait_for_timeout(400)
  cambia(MALA);espera(pg.evaluate('__n')==0,'no deja poner una contraseña filtrada')
  cambia('otra-que-no-sale');espera(pg.evaluate('__n')==1,'las demás sí')
  pg.unroute('https://api.pwnedpasswords.com/**');pg.route('https://api.pwnedpasswords.com/**',lambda r:r.abort())
  espera(pg.evaluate(f"claveFiltrada('{MALA}')") is False,'si el servicio no contesta, no bloquea a nadie')
  espera(not errs,'sin errores: '+'; '.join(errs)[:300]);b.close()
print('TODO OK' if not fallos else f'{len(fallos)} fallo(s)');raise SystemExit(1 if fallos else 0)
