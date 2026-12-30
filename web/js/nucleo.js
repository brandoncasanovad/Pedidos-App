// =====================================================================
//  Núcleo: estado, utilidades, diálogos, push, sesión, carga de datos, tiempo real y navegación.
//  Parte de index.html; comparte sus variables y funciones globales.
// =====================================================================

// =====================================================================
//  Estado
// =====================================================================
let sb=null, canal=null, R=null;            // R = restaurante actual
let DB={pvs:[],zonas:[],areas:[],productos:[],pedidos:[],albaranes:[],caducidades:[],faltantes:[]};
let UI={tab:0,pv:null,area:null,cant:{},fmt:{},fmtLibre:{},abiertos:new Set(),albAbiertos:new Set(),
        busca:'',buscaAdmin:'',limite:150,origenAlm:'',nuevos:new Set(),propios:new Set()};
let AJ={};                                  // borrador de personalización
let DEV={origen:'',persona:'',avisos:true}; // ajustes de este dispositivo
let pollTimer=null, recargas={};

const FORMATOS_DEFAULT=['Unidad','Caja','Saco','Palet','Bolsa','Botella','Garrafa','Paquete','Rollo','Barril'];
const PALETA=['#185FA5','#0F766E','#3B6D11','#B45309','#C2410C','#B91C1C','#BE185D','#7C3AED','#334155','#111827'];
const COLORES={
  amarillo:{bg:'#FFF9C4',txt:'#5D4037'},verde:{bg:'#DCEDC8',txt:'#1B5E20'},azul:{bg:'#BBDEFB',txt:'#0D47A1'},
  rojo:{bg:'#FFCDD2',txt:'#7F0000'},naranja:{bg:'#FFE0B2',txt:'#7f3100'},morado:{bg:'#E1BEE7',txt:'#4A148C'},
  rosa:{bg:'#FCE4EC',txt:'#880E4F'},negro:{bg:'#263238',txt:'#ECEFF1'},gris:{bg:'#ECEFF1',txt:'#37474F'},
};
const ES_TAURI=!!window.__TAURI__;
const ES_ANDROID=/Android/i.test(navigator.userAgent);

// =====================================================================
//  Utilidades
// =====================================================================
function $(id){return document.getElementById(id)}
function toast(msg,err){
  // Los fallos de red llegan como "Failed to fetch" / "NetworkError": se traducen
  if(/failed to fetch|networkerror|load failed|network request failed/i.test(String(msg)))msg=navigator.onLine?'No se puede conectar con el servidor. Revisa la conexión y vuelve a intentarlo.':'Sin conexión a internet. Revisa la red y vuelve a intentarlo.';
  msg=String(msg).replace(/<svg[^]*?<\/svg>\s*/g,'').replace(/^[^\p{L}\p{N}"(¿¡«]+/u,'');const t=$('toast');t.textContent=msg;t.classList.toggle('error',!!err);t.classList.add('show');clearTimeout(t._h);t._h=setTimeout(()=>t.classList.remove('show'),3200)}
function I(n){return `<svg class="ic"><use href="#i-${n}"/></svg>`}
function esc(s){return String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]))}
// Texto dentro de una llamada en un atributo (data-click="f(${jsTxt(x)})"): esc() solo no basta, porque el navegador deshace
// las entidades antes de ejecutar. Devuelve ya las comillas.
function jsTxt(s){return esc(JSON.stringify(String(s??'')).replace(/</g,'\\u003c').replace(/\u2028/g,'\\u2028').replace(/\u2029/g,'\\u2029'))}
// Enlace a una foto: solo https (nunca javascript: u otros)
function urlSegura(u){return /^https:\/\//i.test(String(u||''))?String(u):''}
// Las fotos de mermas y averías son privadas (v30): lo pintado con data-foto recibe un enlace que caduca a la hora
const FOTOS_PRIV=new Map();
async function enlaceFoto(url){
  const m=/\/object\/(?:public|sign)\/mermas\/([^?]+)/.exec(url||'');if(!m)return urlSegura(url);
  const c=FOTOS_PRIV.get(m[1]);if(c&&c.t>Date.now())return c.p;
  const p=sb.storage.from('mermas').createSignedUrl(decodeURIComponent(m[1]),3600).then(r=>r.data?.signedUrl||'').catch(()=>'');
  FOTOS_PRIV.set(m[1],{p,t:Date.now()+50*60000});p.then(u=>{if(!u)FOTOS_PRIV.delete(m[1])});return p;
}
new MutationObserver(()=>document.querySelectorAll('[data-foto]').forEach(async el=>{
  const u=el.dataset.foto;el.removeAttribute('data-foto');const s=await enlaceFoto(u);
  if(s)el.tagName==='A'?el.href=s:el.src=s;else if(el.tagName==='IMG')el.alt='No se puede ver la foto';
})).observe(document.documentElement,{childList:true,subtree:true});
function norm(s){return String(s??'').toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g,'').trim()}
function fechaES(iso){const d=new Date(iso);return d.toLocaleDateString('es-ES',{day:'2-digit',month:'2-digit',year:'numeric'})+' · '+d.toLocaleTimeString('es-ES',{hour:'2-digit',minute:'2-digit'})}
function horaES(iso){return new Date(iso).toLocaleTimeString('es-ES',{hour:'2-digit',minute:'2-digit'})}
function normColor(s){
  const m={amarillo:'amarillo',yellow:'amarillo',verde:'verde',green:'verde',azul:'azul',blue:'azul',rojo:'rojo',red:'rojo',naranja:'naranja',orange:'naranja',morado:'morado',purple:'morado',rosa:'rosa',pink:'rosa',negro:'negro',black:'negro',gris:'gris',grey:'gris',gray:'gris'};
  return m[norm(s)]||null;
}
function colorStyle(c){const col=COLORES[c];return col?`background:${col.bg};color:${col.txt};`:''}
function lsGet(k,def){try{const v=localStorage.getItem(k);return v===null?def:JSON.parse(v)}catch(e){return def}}
function lsSet(k,v){try{localStorage.setItem(k,JSON.stringify(v))}catch(e){}}

// Mezcla un color hex con blanco/negro (t entre -1 y 1)
function tono(hex,t){
  const n=parseInt(String(hex).replace('#',''),16);if(isNaN(n))return hex;
  let r=n>>16&255,g=n>>8&255,b=n&255;
  const f=t<0?0:255,a=Math.abs(t);
  r=Math.round(r+(f-r)*a);g=Math.round(g+(f-g)*a);b=Math.round(b+(f-b)*a);
  return '#'+[r,g,b].map(x=>x.toString(16).padStart(2,'0')).join('');
}
function aplicarTema(color){
  const c=/^#[0-9a-f]{6}$/i.test(color||'')?color:'#185FA5';
  const s=document.documentElement.style;
  s.setProperty('--azul',c);s.setProperty('--azul-o',tono(c,-0.35));s.setProperty('--azul-c',tono(c,0.88));
  document.querySelector('meta[name=theme-color]').setAttribute('content',c);
}

// Carga TODAS las filas, de 1000 en 1000 (Supabase devuelve 1000 como máximo por consulta)
async function cargarTodasLasFilas(construir){
  const out=[],T=1000;
  for(let desde=0;;desde+=T){
    const{data,error}=await construir().range(desde,desde+T-1);
    if(error)throw error;
    out.push(...data);
    if(data.length<T)break;
  }
  return out;
}

// =====================================================================
//  Diálogos propios (las ventanas del sistema no funcionan en todas las apps)
// =====================================================================
function dialogo({html,input,botones}){
  return new Promise(res=>{
    const ov=$('overlay-dialogo'),inp=$('dlg-input');
    $('dlg-cuerpo').innerHTML=html;
    inp.style.display=input!==undefined?'block':'none';inp.value=input||'';
    inp.placeholder=input!==undefined&&/recepci/i.test(html)?'Nota general (opcional)':'';
    $('dlg-botones').innerHTML='';
    const fin=v=>{ov.classList.remove('show');document.removeEventListener('keydown',tecla);res(v)};
    const tecla=e=>{if(e.key==='Escape')fin(null);if(e.key==='Enter'&&input!==undefined)fin(inp.value)};
    botones.forEach(b=>{const el=document.createElement('button');el.className='btn '+(b.clase||'btn-borde');{const m=/^(<svg[^]*?<\/svg>)\s*/.exec(b.texto||'');el.innerHTML=(m?m[1]+' ':'')+esc(m?b.texto.slice(m[0].length):b.texto)}el.onclick=()=>fin(b.valor==='__input__'?inp.value:b.valor);$('dlg-botones').appendChild(el)});
    ov.onclick=e=>{if(e.target===ov)fin(null)};
    document.addEventListener('keydown',tecla);
    ov.classList.add('show');if(input!==undefined)setTimeout(()=>inp.focus(),30);
  });
}
async function confirmar(msg,ok='Aceptar',peligro=false){
  return !!(await dialogo({html:esc(msg),botones:[{texto:'Cancelar',valor:false},{texto:ok,valor:true,clase:peligro?'btn-rojo':'btn-azul'}]}));
}
async function pedirTexto(msg,def=''){
  const v=await dialogo({html:esc(msg),input:def,botones:[{texto:'Cancelar',valor:null},{texto:'Aceptar',valor:'__input__',clase:'btn-azul'}]});
  return v===null?null:String(v);
}
// ¿Aparece esta contraseña en alguna filtración conocida? Pregunta a Have I Been Pwned (gratis y sin cuenta):
// solo salen de aquí los 5 primeros caracteres de su huella, nunca la contraseña. Sin red o si no contesta, no se bloquea a nadie.
const CLAVE_FILTRADA='Esa contraseña aparece en filtraciones de otras webs: usa otra distinta';
async function claveFiltrada(p){
  const corte=new AbortController(),t=setTimeout(()=>corte.abort(),4000);
  try{
    const b=await crypto.subtle.digest('SHA-1',new TextEncoder().encode(p));
    const h=[...new Uint8Array(b)].map(x=>x.toString(16).padStart(2,'0')).join('').toUpperCase();
    const r=await fetch('https://api.pwnedpasswords.com/range/'+h.slice(0,5),{signal:corte.signal,credentials:'omit'});
    return r.ok&&(await r.text()).split('\n').some(l=>l.startsWith(h.slice(5)+':')&&!/:0\s*$/.test(l));
  }catch(e){return false}finally{clearTimeout(t)}
}
// Cambiar la contraseña de otro usuario. Las contraseñas no se pueden ver (se guardan cifradas):
// esto pone una nueva y la anterior deja de valer. Al terminar se enseña la nueva para apuntarla.
async function pedirClaveNueva(usuario){
  const v=await dialogo({html:`<b>${I('key')} Cambiar la contraseña de ${esc(usuario)}</b><div style="text-align:left;margin-top:8px;font-size:14px;line-height:1.5">
      <span class="rojo">La contraseña actual no se puede ver.</span> Si sigues, se pone esta nueva y la anterior <b>deja de funcionar</b>.<br>
      <small class="muted">Puedes dejar la sugerida o escribir otra (mínimo 10 caracteres, sin el nombre de usuario).</small></div>`,
    input:claveAleatoria(),botones:[{texto:'Cancelar',valor:null},{texto:'Cambiar contraseña',valor:'__input__',clase:'btn-azul'}]});
  const c=v===null?null:String(v).trim();
  if(c!==null&&c.length<10){toast('La contraseña debe tener al menos 10 caracteres',true);return null}
  if(c&&await claveFiltrada(c)){toast(CLAVE_FILTRADA,true);return null}
  return c||null;
}
async function mostrarClaveNueva(usuario,clave){
  await dialogo({html:`<b>${I('check')} Contraseña cambiada</b><br><br>Usuario: <b>${esc(usuario)}</b><br>Contraseña nueva: <b>${esc(clave)}</b><br><br><span class="muted">Apúntala y dásela: no se vuelve a mostrar. La anterior ya no vale.</span>`,botones:[{texto:'Entendido',valor:true,clase:'btn-azul'}]});
}
// ---------- Menú de cuenta: panel que sube desde abajo, por secciones ----------
function abrirHoja(html){
  cerrarHoja();
  const ov=document.createElement('div');ov.className='hoja-ov';ov.id='hoja';
  ov.innerHTML=`<div class="hoja" role="dialog" aria-modal="true" aria-label="Mi cuenta"><div class="hoja-asa" aria-hidden="true"></div>${html}</div>`;
  ov.onclick=e=>{if(e.target===ov)cerrarHoja()};
  document.body.appendChild(ov);document.addEventListener('keydown',hojaTecla);
  requestAnimationFrame(()=>ov.classList.add('show'));
}
function cerrarHoja(){const ov=$('hoja');if(ov)ov.remove();document.removeEventListener('keydown',hojaTecla)}
function hojaTecla(e){if(e.key==='Escape')cerrarHoja()}
async function menuCuenta(){
  if(!UI.sesionLista){toast('Aún no has iniciado sesión');return}
  const tc=tipoCuenta(),rol=nombreTipo(tc);
  const donde=R&&tc!=='almacen'?' · '+esc(UI.enAlmacen?'Almacén':R.nombre):'';
  const P=UI.P||{},persona=typeof usaQuien==='function'&&usaQuien()&&DEV.persona?DEV.persona:'';
  const fila=(acc,ico,txt,val='')=>`<button class="hoja-fila" data-click="accionCuenta('${acc}')">${I(ico)}<span class="hoja-txt">${txt}</span>${val?`<span class="hoja-val">${val}</span>`:''}${I('chevron-right')}</button>`;
  const inter=(acc,txt,desc,on)=>`<button class="hoja-fila" role="switch" aria-checked="${on}" data-click="accionCuenta('${acc}')"><span class="hoja-txt">${txt}<small>${desc}</small></span><span class="sw${on?' on':''}" aria-hidden="true"><i></i></span></button>`;
  const sec=(t,filas)=>filas.join('')?`<div class="hoja-sec"><span class="hoja-sec-t">${t}</span><div class="hoja-grupo">${filas.join('')}</div></div>`:'';
  const nombreFun=UI.modulo&&MODULOS[UI.modulo]?MODULOS[UI.modulo].nombre:'Inicio';
  const dondeF=[
    persona?fila('persona','user','Quién usa el dispositivo',esc(persona)):'',
    puedeCambiar()&&tc!=='almacen'?fila('cambiar','swap',llevaAlmacen()?'Restaurante o almacén':'Restaurante',esc(R?(UI.enAlmacen?'Almacén':R.nombre):'')):'',
    R&&modulosDisponibles().length>1?fila('modulo','grid','Función',esc(nombreFun)):'',
    P.pedidos&&R?fila('zona','pin','Zona de este dispositivo',DEV.origen?esc(DEV.origen):'<b class="hoja-elegir">Elegir</b>'):''];
  const disp=[
    P.almacen&&R?inter('avisos','Avisos de pedidos','Sonido cuando llega un pedido',!!DEV.avisos):'',
    pushDisponible()&&(P.pedidos||P.almacen)?inter('push','Notificaciones con la app cerrada','También con el móvil bloqueado',await pushActiva()):'',
    P.almacen&&R?inter('grande','Vista grande','Para tablet en el almacén',document.body.classList.contains('grande')):''];
  const pendE=+(UI.rol?.enlaces_pendientes||0),nEnl=(UI.rol?.accesos||[]).filter(a=>a.tipo===tc).length;
  const enl=[
    esEnlazador()?fila('misenlaces','link','Restaurantes enlazados',nEnl?String(nEnl):''):'',
    R&&P.personalizar&&!UI.enAlmacen&&!esEnlazador()?fila('enlaces','link','Código y enlaces de '+esc(R.nombre),pendE?`<b class="hoja-pend">${pendE} pendiente${pendE>1?'s':''}</b>`:''):'',
    tc==='supervisor'&&R&&P.personalizar?fila('enlaces','key','Código de '+esc(R.nombre),pendE?`<b class="hoja-pend">${pendE} pendiente${pendE>1?'s':''}</b>`:''):''];
  const cuenta=[fila('clave','key','Cambiar mi contraseña'),fila('otros','x','Cerrar mi sesión en los demás dispositivos'),puedeDosPasos()?fila('dospasos','shield','Verificación en dos pasos'):'',UI.rol?.superadmin?fila('admin','shield','Panel de administración'):''];
  const ini=(persona||UI.cuenta||'?').replace(/@.*/,'').slice(0,2).toUpperCase();
  abrirHoja(`<div class="hoja-cab"><span class="hoja-avatar">${esc(ini)}</span><span class="hoja-quien"><b>${esc(UI.cuenta||'')}</b><small>${rol}${donde}</small></span>
      <button class="hoja-cerrar" data-click="cerrarHoja()" aria-label="Cerrar">${I('x')}</button></div>
    ${sec('Dónde estás',dondeF)}${sec('Enlaces',enl)}${sec('Este dispositivo',disp)}${sec('Cuenta',cuenta)}
    <button class="hoja-salir" data-click="accionCuenta('salir')">Cerrar sesión</button>`);
}
async function accionCuenta(v){
  const interruptor={avisos:1,push:1,grande:1}[v];
  if(!interruptor)cerrarHoja();
  if(v==='cambiar')mostrarSelector();
  else if(v==='admin'){ocultarLanzador();goTab(4)}
  else if(v==='enlaces')hojaEnlacesRestaurante();
  else if(v==='misenlaces')hojaMisEnlaces();
  else if(v==='modulo')mostrarLanzador();
  else if(v==='zona')abrirOrigen();
  else if(v==='persona'){try{sessionStorage.removeItem(claveQuien())}catch(e){}UI.quienSel='';mostrarLanzador()}
  else if(v==='avisos')activarAvisos(!DEV.avisos);
  else if(v==='push')await alternarPush();
  else if(v==='grande'){const on=!document.body.classList.contains('grande');document.body.classList.toggle('grande',on);lsSet('vista_grande',on);renderAlmacen()}
  else if(v==='clave')cambiarMiClave();
  else if(v==='dospasos')hojaDosPasos();
  else if(v==='otros')cerrarOtras();
  else if(v==='salir')cerrarSesion();
  if(interruptor&&$('hoja'))menuCuenta();
}


// ---------- Notificaciones push (web / PWA instalada) ----------
function esIphoneSinInstalar(){return !ES_TAURI&&/iPhone|iPad/.test(navigator.userAgent)&&!matchMedia('(display-mode: standalone)').matches}
function pushDisponible(){return !ES_TAURI&&'serviceWorker' in navigator&&'PushManager' in window&&!!(window.APP_CONFIG||{}).VAPID_PUBLICA}
async function subPush(){try{const reg=await navigator.serviceWorker.ready;return await reg.pushManager.getSubscription()}catch(e){return null}}
async function pushActiva(){return Notification.permission==='granted'&&!!(await subPush())}
function claveVapid(b64){const p='='.repeat((4-b64.length%4)%4),r=atob((b64+p).replace(/-/g,'+').replace(/_/g,'/'));return Uint8Array.from(r,c=>c.charCodeAt(0))}
async function guardarSubPush(sub){
  const j=sub.toJSON();
  const{error}=await sb.rpc('push_guardar',{p_endpoint:j.endpoint,p_p256dh:j.keys.p256dh,p_auth:j.keys.auth});
  if(error)throw error;
}
async function alternarPush(){
  if(!esIphoneSinInstalar()&&!pushDisponible()){toast('Este dispositivo no admite notificaciones');return}
  if(esIphoneSinInstalar()){
    await dialogo({html:'<b>Primero instala la app</b><p class="muted">En iPhone/iPad las notificaciones solo funcionan con la app añadida a la pantalla de inicio: botón Compartir → «Añadir a pantalla de inicio». Ábrela desde ahí y vuelve a activarlas.</p>',botones:[{texto:'Entendido',valor:1}]});return;
  }
  const actual=await subPush();
  if(actual&&Notification.permission==='granted'){
    if(!await confirmar('¿Dejar de recibir notificaciones en este dispositivo?'))return;
    await sb.from('push_suscripciones').delete().eq('endpoint',actual.endpoint);await actual.unsubscribe();
    toast('Notificaciones desactivadas en este dispositivo');return;
  }
  const perm=await Notification.requestPermission();
  if(perm!=='granted'){toast('Has bloqueado las notificaciones. Actívalas en los ajustes del navegador.');return}
  try{
    const reg=await navigator.serviceWorker.ready;
    const sub=actual||await reg.pushManager.subscribe({userVisibleOnly:true,applicationServerKey:claveVapid(window.APP_CONFIG.VAPID_PUBLICA)});
    await guardarSubPush(sub);
    toast('Listo: te llegarán avisos aunque la app esté cerrada');
  }catch(e){toast('No se pudieron activar: '+(e.message||e))}
}
// Si el dispositivo ya estaba suscrito, la suscripción queda a nombre de quien ha iniciado sesión
async function refrescarPush(){if(!pushDisponible()||Notification.permission!=='granted')return;const s=await subPush();if(s)guardarSubPush(s).catch(()=>{})}
async function quitarPushSesion(){if(!pushDisponible())return;const s=await subPush();if(s){try{await sb.from('push_suscripciones').delete().eq('endpoint',s.endpoint)}catch(e){}}}

// =====================================================================
//  Conexión y restaurante
// =====================================================================
function iniciar(){
  const C=window.APP_CONFIG||{};
  const url=C.SUPABASE_URL||lsGet('sb_url',''), key=C.SUPABASE_ANON_KEY||lsGet('sb_key','');
  if(!url||!key){$('overlay-conexion').classList.add('show');return}
  UI.recuperando=/type=recovery/.test(location.hash+location.search);
  sb=supabase.createClient(url,key,{auth:{persistSession:true,autoRefreshToken:true,detectSessionInUrl:true}});
  sb.auth.onAuthStateChange((evento,sesion)=>{
    // Las llamadas a Supabase se hacen fuera del aviso para no bloquearlo
    setTimeout(()=>{
      if(evento==='PASSWORD_RECOVERY'||(UI.recuperando&&sesion)){UI.recuperando=true;faltaCodigo().then(f=>mostrarAuth(f?'codigo':'nueva'));return}
      if(evento==='SIGNED_OUT'||!sesion){limpiarSesion();mostrarAuth('entrar');return}
      if(!UI.sesionLista&&(evento==='INITIAL_SESSION'||evento==='SIGNED_IN'))abrirMiRestaurante(sesion.user);
    },0);
  });
}
function conectarManual(){
  const u=$('m-url').value.trim(),k=$('m-key').value.trim();
  if(!u||!k)return toast('Completa URL y clave',true);
  lsSet('sb_url',u);lsSet('sb_key',k);$('overlay-conexion').classList.remove('show');iniciar();
}
function urlRetorno(){
  const C=window.APP_CONFIG||{};
  return location.protocol==='https:'?location.origin+location.pathname:(C.WEB_URL||undefined);
}
function vistaAuth(v){
  document.querySelectorAll('.vista-auth').forEach(d=>d.style.display=d.id==='v-'+v?'block':'none');
  const tabs=$('auth-tabs');tabs.style.display=(v==='entrar'||v==='registro')?'flex':'none';
  tabs.querySelectorAll('button').forEach(b=>b.classList.toggle('on',b.dataset.v===v));
  const foco={entrar:'l-email',registro:'g-nombre',olvide:'o-email',nueva:'n-pass',codigo:'c-codigo'}[v];
  if(foco&&matchMedia('(pointer:fine)').matches)setTimeout(()=>{const el=$(foco);if(el&&!el.value)el.focus()},30);
  if(v==='olvide'&&!$('o-email').value)$('o-email').value=$('l-email').value;
  if(v==='sinacceso')$('sinacceso-email').textContent=UI.cuenta||'';
  if(v==='registro')pintarAlta();
}
function verPass(id,btn){const i=$(id);const ver=i.type==='password';i.type=ver?'text':'password';btn.innerHTML=I(ver?'eye-off':'eye')}
function fuerza(p){
  let n=0;if(p.length>=10)n++;if(p.length>=14)n++;if(/[A-Z]/.test(p)&&/[a-z]/.test(p))n++;if(/\d/.test(p))n++;if(/[^A-Za-z0-9]/.test(p))n++;
  const niv=!p?null:p.length<10?['#E24B4A','Demasiado corta (mínimo 10)',15]:n<=2?['#EF9F27','Aceptable',45]:n<=3?['#8BB33A','Buena',72]:['#3B6D11','Muy segura',100];
  $('fuerza-barra').style.width=niv?niv[2]+'%':'0';$('fuerza-barra').style.background=niv?niv[0]:'';$('fuerza-txt').textContent=niv?niv[1]:'';
}
function mostrarAuth(v){vistaAuth(v);$('overlay-rest').classList.add('show')}
function aviso(titulo,texto){$('aviso-btn').style.display=UI.sesionLista||!/desactivado/i.test(titulo)?'':'none';$('aviso-titulo').textContent=titulo;$('aviso-texto').textContent=texto;mostrarAuth('aviso')}
function errorAuth(e){
  const m=String(e?.message||e);
  if(/invalid login credentials/i.test(m))return 'Email o contraseña incorrectos';
  if(/email not confirmed/i.test(m))return 'Falta confirmar el email: abre el enlace que te enviamos al registrarte';
  if(/already registered|already been registered|user already exists/i.test(m))return 'Ya existe una cuenta con ese email. Inicia sesión o recupera la contraseña';
  if(/rate limit|too many/i.test(m))return 'Demasiados intentos. Espera unos minutos y vuelve a probar';
  if(/password/i.test(m)&&/(short|least|weak)/i.test(m))return 'La contraseña es demasiado corta o débil (mínimo 10 caracteres)';
  if(/invalid totp|invalid.*code|code.*invalid/i.test(m))return 'El código no es correcto. Espera al siguiente y vuelve a probar';
  if(/aal2|insufficient_aal/i.test(m))return 'Hace falta el código de verificación. Cierra sesión y vuelve a entrar';
  if(/valid email|invalid email/i.test(m))return 'El email no es válido';
  return m;
}
async function conBoton(id,texto,fn){
  const b=$(id),orig=b?b.innerHTML:'';if(b){b.disabled=true;b.innerHTML='<span class="loader"></span> '+texto}
  try{await fn()}finally{if(b){b.disabled=false;b.innerHTML=orig}}
}
// "almacen.aeropuerto" → almacen.aeropuerto@usuarios.pedidos.local (usuarios creados desde el panel)
const DOMINIO_USUARIOS='usuarios.pedidos.local';
function emailDe(u){u=String(u||'').trim();return u.includes('@')?u.toLowerCase():u.toLowerCase().replace(/\s+/g,'.')+'@'+DOMINIO_USUARIOS}
function nombreCuenta(user){return user?.app_metadata?.usuario||user?.user_metadata?.usuario||String(user?.email||'').replace('@'+DOMINIO_USUARIOS,'')}
async function entrar(){
  const email=emailDe($('l-email').value),password=$('l-pass').value;
  if(!email||!password)return toast('Escribe email y contraseña',true);
  await conBoton('b-entrar','Entrando…',async()=>{
    const{error}=await sb.auth.signInWithPassword({email,password});
    if(error&&/invalid login/i.test(error.message)&&await avisoAltaPendiente(email,password))return;
    if(error)return toast(/invalid login/i.test(error.message)?'Usuario o contraseña incorrectos':errorAuth(error),true);
    $('l-pass').value='';
  });
}
async function olvide(){
  const email=$('o-email').value.trim();if(!email)return toast('Escribe el email',true);
  if(!email.includes('@'))return aviso('Pide una contraseña nueva','Los usuarios sin email no pueden recuperar la contraseña solos. Pide al administrador que te ponga una nueva desde su panel.');
  const{error}=await sb.auth.resetPasswordForEmail(email,{redirectTo:urlRetorno()});
  if(error)return toast(errorAuth(error),true);
  aviso('Revisa tu correo','Si existe una cuenta con '+email+', te llegará un enlace para crear una contraseña nueva. Ábrelo en este dispositivo o en la versión web.');
}
async function nuevaPass(){
  const p=$('n-pass').value;if(p.length<10)return toast('Mínimo 10 caracteres',true);
  if(await claveFiltrada(p))return toast(CLAVE_FILTRADA,true);
  const{data,error}=await sb.auth.updateUser({password:p});
  if(error)return toast(errorAuth(error),true);
  $('n-pass').value='';UI.recuperando=false;toast('<svg class="ic"><use href="#i-check"/></svg> Contraseña cambiada');
  history.replaceState(null,'',location.pathname);
  $('overlay-rest').classList.remove('show');
  if(!UI.sesionLista&&data.user)abrirMiRestaurante(data.user);
}
// Tras iniciar sesión: decide qué restaurante abrir según el rol de la cuenta
async function abrirMiRestaurante(user){
  try{
    if(user)UI.user=user;UI.yaAbierto=false;
    if(await faltaCodigo()){mostrarAuth('codigo');return}
    UI.cuenta=nombreCuenta(UI.user);
    let[rol,lista]=await Promise.all([sb.rpc('mi_rol'),sb.from('restaurantes').select('*').order('nombre')]);
    const cs='sesion_'+UI.user.id;
    if((rol.error&&esRed(rol.error))||(lista.error&&esRed(lista.error))){const c=lsGet(cs,null);if(c){rol={data:c.rol};lista={data:c.restaurantes};UI.sinRed=true;toast('Sin conexión: trabajando con los datos guardados',true)}}
    if(rol.error)throw rol.error;if(lista.error)throw lista.error;
    lsSet(cs,{rol:rol.data,restaurantes:lista.data});
    UI.rol=rol.data||{};UI.restTodos=lista.data||[];UI.restaurantes=misRestaurantes(false);UI.sesionLista=true;refrescarPush();pintarPuntoEnlaces();
    $('tab-admin').classList.toggle('oculto',!UI.rol.superadmin);
    document.body.classList.toggle('multi',puedeCambiar()&&tipoCuenta()!=='almacen');
    if(!UI.restaurantes.length&&llevaAlmacen()&&UI.restTodos.length)return abrirAlmacen();
    if(!UI.restaurantes.length){
      if(UI.rol.superadmin){$('overlay-rest').classList.remove('show');goTab(4);return}
      if(esEnlazador()){mostrarEnlazar();return}
      if(UI.rol.propio&&!UI.rol.propio.activo)return aviso('Restaurante desactivado','Tu restaurante está desactivado. Contacta con el administrador de la plataforma para reactivarlo.');
      if(await sesionSigue())mostrarAuth('sinacceso');
      return;
    }
    const ultimo=lsGet('ultimo_rest_'+UI.user.id,'');
    if(ultimo===ALMACEN&&llevaAlmacen())return abrirAlmacen();
    const elegido=UI.restaurantes.find(r=>r.id===ultimo)||((UI.restaurantes.length===1&&!UI.rol.superadmin&&!llevaAlmacen())||tipoCuenta()==='almacen'?UI.restaurantes[0]:null);
    if(elegido)abrirRestaurante(elegido);else mostrarSelector();
  }catch(e){toast('Error: '+(e.message||e),true);mostrarAuth('entrar')}
}
// Tipo de la cuenta: maestro (todo), almacen (recibe pedidos) o restaurante (hace pedidos)
function tipoCuenta(){
  if(UI.rol?.superadmin)return 'maestro';
  if(UI.rol?.tipo==='supervisor')return 'supervisor';
  if(UI.rol?.tipo==='almacen'||(UI.rol?.accesos||[]).some(a=>a.tipo==='almacen'))return 'almacen';
  return 'restaurante';
}
// Vista de almacén: la cuenta de almacén siempre; el maestro cuando la elige en el selector
const ALMACEN='__almacen__';
// Pueden abrir la vista Almacén desde el selector: el maestro y el supervisor que además lleva un almacén
function llevaAlmacen(){return !!UI.rol?.superadmin||!!UI.rol?.almacen_extra}
function vistaAlmacen(){return tipoCuenta()==='almacen'||(llevaAlmacen()&&!!UI.enAlmacen)}
// Ese supervisor ve en Almacén todos los restaurantes que sirve el almacén, y fuera de él solo los suyos
function misRestaurantes(almacen){
  const L=UI.restTodos||[];
  if(!UI.rol?.almacen_extra||UI.rol.superadmin||almacen)return L;
  return L.filter(r=>r.owner_id===UI.user?.id||(UI.rol.accesos||[]).some(a=>a.restaurante_id===r.id));
}
function abrirAlmacen(){const L=UI.rol?.almacen_extra?misRestaurantes(true):UI.restaurantes;if(L?.length)abrirRestaurante(L[0],true)}
function tipoAcceso(r){
  if(UI.rol?.superadmin)return 'admin';
  if(r.owner_id===UI.user?.id)return 'propio';
  return (UI.rol?.accesos||[]).find(a=>a.restaurante_id===r.id)?.tipo||'restaurante';
}
// Permisos en un restaurante (el servidor los comprueba también)
function permisosDe(r){
  const todo={pedidos:true,albaranes:true,catalogo:true,personalizar:true,almacen:true,caducidades:true,informes:true,mermas:true,inventarios:true,traspasos:true,bitacora:true,bitacora_gestion:true};
  if(!r)return {};
  if(llevaAlmacen()&&UI.enAlmacen)return {almacen:true,albaranes:true,caducidades:true,mermas:true,inventarios:true,traspasos:true,bitacora:true};   // el maestro viendo el almacén
  if(UI.rol?.superadmin||r.owner_id===UI.user?.id)return todo;
  const a=(UI.rol?.accesos||[]).find(x=>x.restaurante_id===r.id);
  if(!a)return {};
  if(a.tipo==='almacen')return {almacen:true,albaranes:true,caducidades:true,mermas:true,inventarios:true,traspasos:true,bitacora:true};
  if(a.tipo==='supervisor')return {...todo,almacen:false};   // supervisor: todo menos preparar pedidos
  const p=a.permisos||{};
  return {pedidos:p.pedidos!==false,albaranes:!!p.albaranes,catalogo:!!p.catalogo,personalizar:!!p.personalizar,caducidades:!!p.caducidades,informes:!!p.informes,mermas:!!p.mermas,inventarios:!!p.inventarios,traspasos:!!p.traspasos,bitacora:!!p.bitacora,bitacora_gestion:!!p.bitacora_gestion};
}
function puedeCambiar(){return llevaAlmacen()||(UI.restaurantes||[]).length>1}
function mostrarSelector(){
  const L=UI.rol?.almacen_extra?misRestaurantes(false):UI.restaurantes||[];UI.selector=L;
  $('selector-lista').innerHTML=L.map((r,i)=>{
    const t=tipoAcceso(r);
    const et=t==='propio'?'<span class="badge b-v">Tuyo</span>':t==='almacen'?'<span class="badge b-az">Almacén</span>':t==='supervisor'?'<span class="badge b-am">Supervisor</span>':t==='admin'?'<span class="badge b-am">Maestro</span>':'';
    const ini=esc((r.nombre||'?').trim().charAt(0).toUpperCase());
    return `<button class="sel-rest ${R&&R.id===r.id&&!UI.enAlmacen?'actual':''}" data-click="abrirDelSelector(${i})">
      <span class="sel-logo ${r.logo_url?'img':''}" style="background:${esc(r.color||'#185FA5')}">${r.logo_url?`<img src="${esc(r.logo_url)}" alt="">`:ini}</span>
      <span class="sel-nom">${esc(r.nombre)}${r.activo===false?' <span class="badge b-r">Desactivado</span>':''}</span>${et}</button>`;
  }).join('')||'<p class="auth-txt">No hay restaurantes todavía.</p>';
  if(llevaAlmacen()&&(L.length||UI.rol?.almacen_extra))$('selector-lista').innerHTML+=`<button class="sel-rest ${R&&UI.enAlmacen?'actual':''}" data-click="abrirAlmacen()">
      <span class="sel-logo" style="background:#334155">${I('truck')}</span>
      <span class="sel-nom">Almacén<br><small class="muted">Pedidos de todos los restaurantes</small></span><span class="badge b-az">Almacén</span></button>`;
  $('selector-admin').style.display=UI.rol?.superadmin?'flex':'none';
  $('selector-cerrar').style.display=R?'inline':'none';
  mostrarAuth('elegir');
}
async function abrirRestaurante(r,almacen=false){
  const antes=UI.enAlmacen;UI.enAlmacen=!!almacen&&llevaAlmacen();
  if(UI.rol?.almacen_extra&&!UI.rol.superadmin)UI.restaurantes=misRestaurantes(UI.enAlmacen);
  if(canal&&sb)sb.removeChannel(canal);canal=null;
  // Otro restaurante (o entrar o salir del almacén): nada del anterior puede quedarse a la vista
  const cambia=!R||R.id!==r.id||antes!==UI.enAlmacen;
  if(cambia){
    soltarInv();soltarBit();
    Object.assign(MER,{jornada:null,lista:[],aportes:[],frecT:0,zona:undefined,marca:{},sec:'',busca:''});
    Object.assign(TRA,{de:null,a:null,marca:{},zona:undefined,sec:'',busca:'',hist:[]});
  }
  R=r;DB.personas=lsGet('personas_local_'+r.id,[]);AJ={};UI.cant={};UI.fmt={};UI.fmtLibre={};UI.notas={};UI.editando=null;UI.mis=[];$('aviso-editando').style.display='none';$('nota-pedido').value='';UI.abiertos=new Set();UI.albAbiertos=new Set();UI.nuevos=new Set();UI.busca='';
  $('buscar-prod').value='';
  lsSet('ultimo_rest_'+UI.user.id,UI.enAlmacen?ALMACEN:R.id);
  $('overlay-rest').classList.remove('show');
  DEV=Object.assign({origen:'',persona:'',avisos:true},lsGet('dev_'+(UI.enAlmacen?ALMACEN:R.id),{}));
  UI.acceso=tipoAcceso(R);UI.P=permisosDe(R);
  UI.todos=vistaAlmacen()?true:lsGet('vista_todos_'+UI.user.id,false);
  document.body.classList.toggle('multi',puedeCambiar()&&tipoCuenta()!=='almacen');document.body.classList.remove('sin-rest');
  if(usaQuien())await cargarPersonas();
  if(R!==r)return;   // mientras tanto se ha elegido otro
  const modAntes=UI.modulo;decidirModulo();
  pintarMarca();
  // Primera pestaña permitida: el almacén empieza en Almacén
  if(UI.tab===4||!pestanaVisible(UI.tab)||(!UI.yaAbierto&&['maestro','supervisor'].includes(tipoCuenta()))||antes!==UI.enAlmacen||modAntes!==UI.modulo)goTab(primeraPestana());
  else if(cambia&&[3,8,9,10,11].includes(UI.tab))goTab(UI.tab);   // estas pestañas cargan sus datos al abrirse
  UI.yaAbierto=true;
  await cargarTodo();
  suscribir();
  if(UI.tab===3)pintarAjustes();
  if(!DEV.origen&&UI.P.pedidos&&!['maestro','supervisor'].includes(tipoCuenta())&&UI.modulo==='pedidos')abrirOrigen();
}
function clicMarca(){if(UI.sesionLista&&puedeCambiar()&&tipoCuenta()!=='almacen')mostrarSelector()}
function limpiarSesion(){
  FOTOS_PRIV.clear();
  if(canal&&sb)sb.removeChannel(canal);canal=null;
  UI.sesionLista=false;UI.enAlmacen=false;UI.restAlm=null;UI.modulo=null;document.body.classList.remove('lanzador-on');UI.rol={};UI.restaurantes=[];UI.user=null;$('tab-admin').classList.add('oculto');
  R=null;AJ={};UI.cant={};UI.notas={};UI.editando=null;UI.mis=[];DB={pvs:[],zonas:[],areas:[],productos:[],pedidos:[],albaranes:[],caducidades:[],faltantes:[]};
  aplicarTema('#185FA5');document.title='Wareorders';
  $('brand-nombre').textContent='Wareorders';$('brand-logo').style.display='none';$('live').classList.remove('on');
  document.querySelector('.brand').classList.remove('con-logo');
  $('overlay-origen').classList.remove('show');
  if(UI.tab!==0)goTab(0);
  renderPedidoUI();renderAlmacen();renderAlbaranes();
  $('lista-mis').innerHTML='';$('dot-mis').style.display='none';$('cad-lista').innerHTML='';$('dot-cad').style.display='none';
}
// Cada usuario puede cambiar su propia contraseña (necesita la sesión abierta)
async function cambiarMiClave(){
  const prom=dialogo({html:`<b>${I('key')} Cambiar mi contraseña</b><div style="margin-top:12px;text-align:left">
      <div class="cfg-row"><label for="mc-1">Nueva contraseña (mínimo 10 caracteres)</label><input type="password" id="mc-1" autocomplete="new-password"></div>
      <div class="cfg-row"><label for="mc-2">Repítela</label><input type="password" id="mc-2" autocomplete="new-password"></div></div>`,
    botones:[{texto:'Cancelar',valor:null},{texto:'Cambiar',valor:'ok',clase:'btn-azul'}]});
  // Leer los campos antes de que el diálogo se cierre
  let a='',b='';$('dlg-botones').addEventListener('click',()=>{a=$('mc-1').value;b=$('mc-2').value},{capture:true,once:true});
  if(await prom!=='ok')return;
  if(a.length<10)return toast('La contraseña necesita al menos 10 caracteres',true);
  if(UI.cuenta&&UI.cuenta.length>=4&&a.toLowerCase().includes(UI.cuenta.split('@')[0].toLowerCase()))return toast('La contraseña no puede llevar tu nombre de usuario',true);
  if(a!==b)return toast('Las dos contraseñas no coinciden',true);
  if(await claveFiltrada(a))return toast(CLAVE_FILTRADA,true);
  const{error}=await sb.auth.updateUser({password:a});
  if(error)return toast(/different|same/i.test(error.message)?'La nueva contraseña tiene que ser distinta de la actual':error.message,true);
  try{await sb.auth.signOut({scope:'others'})}catch(e){}   // los demás dispositivos tienen que volver a entrar
  toast(I('check')+' Contraseña cambiada');
}
// Cierra solo este dispositivo: la misma cuenta puede estar abierta en otros (por defecto Supabase los cerraría todos)
function salir(){return sb.auth.signOut({scope:'local'})}
// ¿Sigue abierta la sesión en el servidor? Si han cambiado la contraseña o bloqueado la cuenta, vuelve a la entrada.
// Solo cuenta un «no» claro: sin red o con cualquier error no se echa a nadie.
async function sesionSigue(){
  if(!sb||!UI.user||!navigator.onLine)return true;
  try{
    const{data,error}=await sb.rpc('sesion_vigente');
    if(error||data!==false||!UI.user)return true;
    await salir();
    toast('Esta sesión se ha cerrado porque ha cambiado la contraseña o el acceso. Vuelve a entrar.',true);
    return false;
  }catch(e){return true}
}
document.addEventListener('visibilitychange',()=>{if(document.visibilityState==='visible')sesionSigue()});
setInterval(sesionSigue,120000);
async function cerrarOtras(){
  if(!await confirmar('¿Cerrar la sesión de '+(UI.cuenta||'esta cuenta')+' en todos los demás dispositivos?\n\nÚsalo si has perdido un móvil o has dejado la sesión abierta en otro sitio. Si otras personas usan esta misma cuenta, también tendrán que volver a entrar.','Cerrar en los demás',true))return;
  const{error}=await sb.auth.signOut({scope:'others'});if(error)return toast(errorAuth(error),true);
  toast(I('check')+' Sesión cerrada en los demás dispositivos');
}
async function cerrarSesion(){
  if(!await confirmar('¿Cerrar la sesión'+(R?' de '+R.nombre:'')+' en este dispositivo?','Cerrar sesión',true))return;
  await quitarPushSesion();
  salir();
}
function pintarMarca(){
  aplicarTema(R.color);
  $('brand-nombre').textContent=R.nombre;document.title=R.nombre+' · Wareorders';
  const img=$('brand-logo');
  if(R.logo_url){img.src=R.logo_url;img.style.display='block'}else img.style.display='none';
  document.querySelector('.brand').classList.toggle('con-logo',!!R.logo_url);
  if(vistaAlmacen()){$('brand-nombre').textContent=tipoCuenta()==='almacen'?(UI.cuenta||'Almacén'):'Almacén';img.style.display='none';document.querySelector('.brand').classList.remove('con-logo');aplicarTema('#334155');document.title='Almacén · Wareorders'}
  document.querySelectorAll('.tabs .tab[data-t]').forEach(t=>t.classList.toggle('oculto',!pestanaVisible(+t.dataset.t)));
  if(!pestanaVisible(UI.tab))goTab(primeraPestana());
}
function pestanaPermitida(n){
  const P=UI.P||{},m=(R&&R.modulos)||{};
  if(n===0)return !!P.pedidos;
  if(n===1)return vistaAlmacen()&&!!P.almacen;   // dentro de un restaurante no se ve Almacén (el maestro lo abre desde el selector)
  if(n===2)return (!!P.albaranes||!!P.almacen)&&m.albaranes!==false;
  if(n===3)return !!P.catalogo||!!P.personalizar;
  if(n===4)return !!UI.rol?.superadmin;
  if(n===5)return !!P.caducidades;
  if(n===6)return !!P.informes;
  if(n===7)return !!R&&!!(P.pedidos||P.almacen||P.informes||P.catalogo);
  if(n===8)return !!R&&!!P.mermas;
  if(n===9)return !!R&&!!P.inventarios;
  if(n===10)return !!R&&!!P.traspasos;
  if(n===11)return !!R&&!!P.bitacora;
  return false;
}
function pestanaVisible(n){return pestanaPermitida(n)&&(typeof enModulo!=='function'||enModulo(n))}
function primeraPestana(){
  const orden=UI.modulo==='mermas'?[8,5,3,4]:UI.modulo==='inventarios'?[9,3,4]:UI.modulo==='traspasos'?[10,3,4]:UI.modulo==='bitacora'?[11,5,4]:(['maestro','supervisor'].includes(tipoCuenta())&&!UI.enAlmacen)?[6,1,0,2,5,7,3,4]:[1,0,2,5,6,7,3,4];
  return orden.find(pestanaVisible)??0;
}

// =====================================================================
//  Carga de datos
// =====================================================================
async function cargarTodo(){await Promise.all([cargarFaltantes(),cargarCatalogo(),cargarPedidos(),cargarAlbaranes(),cargarMisPedidos(),typeof cargarCaducidades==='function'?cargarCaducidades():null])}
async function cargarCatalogo(){
  if(!R)return;
  try{
    let zonas,pvs,areas,prods;
    try{
      [zonas,pvs,areas,prods]=await Promise.all([
        cargarTodasLasFilas(()=>sb.from('zonas').select('*').eq('restaurante_id',R.id).order('orden').order('nombre')),
        cargarTodasLasFilas(()=>sb.from('puntos_venta').select('*').eq('restaurante_id',R.id).eq('activo',true).order('nombre')),
        cargarTodasLasFilas(()=>sb.from('areas').select('*').eq('restaurante_id',R.id).order('nombre')),
        cargarTodasLasFilas(()=>sb.from('productos').select('*').eq('restaurante_id',R.id).eq('activo',true).order('nombre').order('id')),
      ]);
      lsSet('cat_'+R.id,{zonas,pvs,areas,prods});
    }catch(e){
      const c=lsGet('cat_'+R.id,null);if(!c||!esRed(e))throw e;
      ({zonas,pvs,areas,prods}=c);toast('Sin conexión: usando el catálogo guardado en este dispositivo',true);
    }
    DB.pvs=pvs;DB.zonas=zonas;DB.productos=prods;
    // Secciones con el nombre de su zona; ordenadas por zona y nombre
    const zn=Object.fromEntries(zonas.map(z=>[z.id,z.nombre]));
    DB.areas=areas.map(a=>({...a,zona:zn[a.zona_id]||''})).sort((x,y)=>(zonas.findIndex(z=>z.id===x.zona_id)-zonas.findIndex(z=>z.id===y.zona_id))||x.nombre.localeCompare(y.nombre,'es'));
    if(DEV.origen&&!zonas.some(z=>z.nombre===DEV.origen)&&zonas.length){DEV.origen='';guardarDev()}
    if(!DB.pvs.some(p=>p.id===UI.pv))UI.pv=DB.pvs[0]?.id||null;
    if(UI.area!=='__frec__'&&!seccionesZona().some(a=>a.nombre===UI.area))UI.area=seccionesZona()[0]?.nombre||null;
    renderPedidoUI();renderAdmin();pintarQuien();pintarCola();
    cargarHabitualZona();
  }catch(e){toast('Error cargando: '+(e.message||e),true)}
}
// Vista conjunta para cuentas con varios restaurantes (p. ej. el almacén)
function verTodos(){return !!UI.todos&&puedeCambiar()}
function idsVista(){return verTodos()?(UI.restaurantes||[]).map(r=>r.id):[R.id]}
function restDe(id){return (UI.restaurantes||[]).find(r=>r.id===id)||R}
function cambiarVista(todos){
  UI.todos=todos;lsSet('vista_todos_'+UI.user.id,todos);
  suscribir();cargarPedidos();cargarAlbaranes();
}
function chipRest(id){
  if(!verTodos())return '';
  const r=restDe(id);
  return r.logo_url?`<span class="rest-tag"><img src="${esc(r.logo_url)}" alt="${esc(r.nombre)}"></span>`:`<span class="badge b-az">${esc(r.nombre)}</span>`;
}
function pintarVista(){
  const html=puedeCambiar()&&!vistaAlmacen()?`<div class="vista-sw">
      <button class="${verTodos()?'':'on'}" data-click="cambiarVista(false)"><svg class="ic"><use href="#i-store"/></svg> ${esc(R?R.nombre:'')}</button>
      <button class="${verTodos()?'on':''}" data-click="cambiarVista(true)"><svg class="ic"><use href="#i-layers"/></svg> Todos los restaurantes</button></div>`:'';
  $('vista-alm').innerHTML=html;$('vista-alb').innerHTML=html;
}
async function cargarPedidos(manual){
  if(!R)return;
  try{
    const ids=idsVista();
    DB.pedidos=await cargarTodasLasFilas(()=>sb.from('pedidos').select('*').in('restaurante_id',ids).eq('estado','pendiente').order('creado',{ascending:true}));
    if((UI.P||{}).almacen)await cargarExtrasAlmacen(ids);
    renderAlmacen();
    if(manual)toast('Pedidos actualizados');
  }catch(e){if(manual)toast('Error: '+(e.message||e),true)}
}
async function cargarAlbaranes(manual){
  if(!R)return;
  try{
    const{data,error}=await sb.from('albaranes').select('*').in('restaurante_id',idsVista()).order('creado',{ascending:false}).limit(verTodos()?600:300);
    if(error)throw error;
    DB.albaranes=data;renderAlbaranes();
    if(manual)toast('Albaranes actualizados');
  }catch(e){if(manual)toast('Error: '+(e.message||e),true)}
}

// =====================================================================
//  Tiempo real y avisos
// =====================================================================
function recargarEnBreve(que){
  clearTimeout(recargas[que]);
  recargas[que]=setTimeout(()=>{
    if(que==='pedidos'){if((UI.P||{}).almacen)cargarPedidos();if((UI.P||{}).pedidos)cargarMisPedidos()}
    else if(que==='albaranes')cargarAlbaranes();
    else if(que==='caducidades'&&typeof cargarCaducidades==='function')cargarCaducidades();
    else if(que==='faltantes')cargarFaltantes();
    else if(que==='bitacora'){if(document.body.classList.contains('lanzador-on'))cargarInicioBit();else if(UI.tab===11)refrescarBit()}
    else if(que==='mermas'&&UI.tab===8&&!$('hoja'))cargarMermas();
    else if(que==='productos'){if((UI.P||{}).pedidos||(UI.P||{}).catalogo)cargarCatalogo();if((UI.P||{}).almacen){UI.extrasT=0;cargarPedidos()}}
    if(UI.tab===6&&que!=='productos')cargarResumen();
  },250);
}
function suscribir(){
  if(canal)sb.removeChannel(canal);
  pintarVista();
  // En la vista conjunta no se filtra: la seguridad por filas ya limita a los restaurantes de la cuenta
  const ff=t=>verTodos()?{event:'*',schema:'public',table:t}:{event:'*',schema:'public',table:t,filter:'restaurante_id=eq.'+R.id};
  canal=sb.channel('rest-'+R.id+(verTodos()?'-todos':''))
    .on('postgres_changes',ff('pedidos'),p=>{
      if(p.eventType==='INSERT'&&p.new&&!UI.propios.has(p.new.id)&&(UI.P||{}).almacen&&(tipoCuenta()!=='maestro'||UI.enAlmacen)){UI.nuevos.add(p.new.id);avisarPedido(p.new)}
      // Restaurante: aviso cuando el almacén sirve uno de sus pedidos
      if(p.eventType==='UPDATE'&&p.new&&p.new.estado==='completado'&&(UI.P||{}).pedidos&&!(UI.P||{}).almacen){toast('<svg class="ic"><use href="#i-truck"/></svg> Tu pedido está servido: confírmalo al recibirlo');pitido()}
      recargarEnBreve('pedidos');
    })
    .on('postgres_changes',ff('albaranes'),()=>recargarEnBreve('albaranes'))
    .on('postgres_changes',ff('caducidades'),()=>recargarEnBreve('caducidades'))
    .on('postgres_changes',{event:'*',schema:'public',table:'mermas',filter:'restaurante_id=eq.'+R.id},()=>recargarEnBreve('mermas'))
    // Briefing del turno: sin filtro, para que lleguen también los borrados y, en el almacén, los de todos sus restaurantes (la seguridad por filas limita)
    .on('postgres_changes',{event:'*',schema:'public',table:'caducidades'},()=>recargarEnBreve('bitacora'))
    .on('postgres_changes',{event:'*',schema:'public',table:'faltantes'},()=>recargarEnBreve('bitacora'))
    .on('postgres_changes',{event:'*',schema:'public',table:'bitacora_tareas'},()=>recargarEnBreve('bitacora'))
    .on('postgres_changes',{event:'*',schema:'public',table:'bitacora_notas'},()=>recargarEnBreve('bitacora'))
    .on('postgres_changes',{event:'*',schema:'public',table:'bitacora_eventos'},()=>recargarEnBreve('bitacora'))
    .on('postgres_changes',{event:'*',schema:'public',table:'bitacora_relevos'},()=>recargarEnBreve('bitacora'))
    .on('postgres_changes',ff('faltantes'),p=>{
      if(p.eventType==='INSERT'&&p.new&&!p.new.resuelto_at&&p.new.creado_por!==UI.cuenta)toast(I('box-off')+' Lista 86: falta «'+esc(p.new.nombre)+'»'+(verTodos()?' · '+esc(restDe(p.new.restaurante_id).nombre):''),true);
      recargarEnBreve('faltantes');
    })
    .on('postgres_changes',ff('productos'),()=>recargarEnBreve('productos'))
    .on('postgres_changes',{event:'UPDATE',schema:'public',table:'restaurantes',filter:'id=eq.'+R.id},p=>{if(p.new){R=p.new;pintarMarca()}})
    .subscribe(st=>{$('live').classList.toggle('on',st==='SUBSCRIBED')});
}
async function avisarPedido(p){
  if(!DEV.avisos||(R.modulos||{}).almacen===false)return;
  const titulo='Nuevo pedido · '+(verTodos()?restDe(p.restaurante_id).nombre:(p.pv_nombre||''));
  const cuerpo=[p.origen,p.persona].filter(Boolean).join(' · ')+' — '+(p.items||[]).length+' artículos';
  toast(titulo);pitido();
  try{
    const N=window.__TAURI__?.notification;
    if(N){
      let ok=await N.isPermissionGranted();
      if(!ok)ok=(await N.requestPermission())==='granted';
      if(ok)N.sendNotification({title:titulo,body:cuerpo});
    }else if('Notification' in window&&Notification.permission==='granted'&&document.hidden){
      new Notification(titulo,{body:cuerpo,icon:'icon-192.png'});
    }
  }catch(e){}
}
function pitido(){
  try{
    const a=new (window.AudioContext||window.webkitAudioContext)();
    [0,0.18].forEach(t=>{const o=a.createOscillator(),g=a.createGain();o.frequency.value=880;o.connect(g);g.connect(a.destination);
      g.gain.setValueAtTime(0.15,a.currentTime+t);g.gain.exponentialRampToValueAtTime(0.001,a.currentTime+t+0.15);o.start(a.currentTime+t);o.stop(a.currentTime+t+0.16)});
  }catch(e){}
}
async function activarAvisos(on){
  DEV.avisos=on;guardarDev();
  if(on&&!ES_TAURI&&'Notification' in window&&Notification.permission==='default'){try{await Notification.requestPermission()}catch(e){}}
  if(on&&ES_TAURI){try{const N=window.__TAURI__.notification;if(!(await N.isPermissionGranted()))await N.requestPermission()}catch(e){}}
  toast(on?'<svg class="ic"><use href="#i-bell"/></svg> Avisos activados en este dispositivo':'<svg class="ic"><use href="#i-bell-off"/></svg> Avisos desactivados');
}

// =====================================================================
//  Navegación
// =====================================================================
function goTab(n){
  UI.tab=n;
  document.querySelectorAll('.tab').forEach(t=>t.classList.toggle('active',t.dataset.t==n));
  document.querySelectorAll('.screen').forEach((s,i)=>s.classList.toggle('active',i===n));
  clearInterval(pollTimer);
  // Respaldo por si se corta el tiempo real
  if(n===1){cargarPedidos();pollTimer=setInterval(cargarPedidos,60000)}
  if(n===2){cargarAlbaranes();pollTimer=setInterval(cargarAlbaranes,90000)}
  if(n===0&&R)cargarCatalogo();
  document.body.classList.toggle('sin-rest',!R);
  if(n===3){pintarAjustes();pintarUbicacionesAjustes()}
  if(n===4){cargarAdmin();cargarMaestroAdmin()}
  if(n===8)cargarMermas();
  if(n===9){if(INV.sub==='historico')cargarHistoricoInv();else cargarInventario()}
  if(n===10)cargarTraspasos();
  if(n===11)cargarBitacora();
  if(n===5)cargarCaducidades();
  if(n===7)cargarFaltantes();
  if(n===6){cargarResumen();pollTimer=setInterval(cargarResumen,120000)}
  if(n===0)subPedidos(subPedidoInicial());
}

// ---------- Utilidades de red, ids y números (usadas por Pedidos, Mermas e Inventarios) ----------
function esRed(e){return !navigator.onLine||/failed to fetch|networkerror|load failed|network request failed|fetch failed/i.test(String(e?.message||e))}
function nuevoId(){try{return crypto.randomUUID()}catch(e){return 'xxxxxxxx-xxxx-4xxx-yxxx-xxxxxxxxxxxx'.replace(/[xy]/g,c=>{const r=Math.random()*16|0;return(c==='x'?r:(r&3|8)).toString(16)})}}
function fmtNum(n){n=Number(n)||0;return Number.isInteger(n)?String(n):n.toLocaleString('es-ES',{maximumFractionDigits:1})}
