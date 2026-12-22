// =====================================================================
//  Escáner de códigos de barras (cámara y lectores tipo teclado).
//  Parte de index.html; comparte sus variables y funciones globales.
// =====================================================================

// ---------- Escáner de códigos de barras ----------
const ESC={stream:null,timer:null,ctrl:null,ultimo:'',ultimoT:0,asignar:null};
async function abrirEscaner(){
  if(!DB.prodAlm)await cargarExtrasAlmacen(idsVista());
  const html=`<b>${I('scan')} Escanear productos</b>
    <p class="muted">Cada lectura marca como completo el siguiente pedido pendiente de ese producto.</p>
    <div class="esc-cam"><video id="esc-video" playsinline muted></video><div class="esc-linea"></div></div>
    <input id="esc-input" class="dlg-campo" inputmode="numeric" autocomplete="off" placeholder="O escribe el código / usa un lector y pulsa Enter">
    <div id="esc-res" class="esc-res"></div>`;
  const fin=dialogo({html,botones:[{texto:'Terminar',valor:null,clase:'btn-azul'}]});
  setTimeout(()=>{
    const i=$('esc-input');if(!i)return;
    i.onkeydown=e=>{if(e.key==='Enter'&&i.value.trim()){e.preventDefault();leerCodigo(i.value.trim());i.value=''}};
    iniciarCamara();
  },60);
  await fin;pararCamara();
  if(ESC.asignar){const c=ESC.asignar;ESC.asignar=null;await asignarCodigo(c)}
}
async function iniciarCamara(){
  const v=$('esc-video');if(!v)return;
  const sinCam=m=>{const c=document.querySelector('.esc-cam');if(c)c.style.display='none';$('esc-res').innerHTML=`<p class="muted">${m}</p>`;$('esc-input')?.focus()};
  if(!navigator.mediaDevices?.getUserMedia)return sinCam('Aquí no se puede usar la cámara: escribe el código o usa un lector de códigos.');
  try{
    if('BarcodeDetector' in window){
      let fmts=[];try{fmts=await BarcodeDetector.getSupportedFormats()}catch(e){}
      const quiero=['ean_13','ean_8','upc_a','upc_e','code_128','code_39','itf','qr_code'];
      const det=new BarcodeDetector({formats:fmts.length?quiero.filter(f=>fmts.includes(f)):quiero});
      ESC.stream=await navigator.mediaDevices.getUserMedia({video:{facingMode:{ideal:'environment'}},audio:false});
      v.srcObject=ESC.stream;await v.play();
      const bucle=async()=>{if(!ESC.stream)return;try{const r=await det.detect(v);if(r&&r[0])codigoLeido(r[0].rawValue)}catch(e){}ESC.timer=setTimeout(bucle,200)};
      bucle();
    }else{
      await cargarScript('vendor/zxing-browser.min.js');
      const lector=new ZXingBrowser.BrowserMultiFormatReader();
      ESC.ctrl=await lector.decodeFromConstraints({video:{facingMode:{ideal:'environment'}},audio:false},v,res=>{if(res)codigoLeido(res.getText())});
    }
  }catch(e){sinCam('No se pudo abrir la cámara ('+esc(e.message||e)+'). Escribe el código o usa un lector.')}
}
function pararCamara(){
  clearTimeout(ESC.timer);ESC.timer=null;
  try{ESC.stream&&ESC.stream.getTracks().forEach(t=>t.stop())}catch(e){}ESC.stream=null;
  try{ESC.ctrl&&ESC.ctrl.stop()}catch(e){}ESC.ctrl=null;
}
function codigoLeido(c){
  const ahora=Date.now();
  if(c===ESC.ultimo&&ahora-ESC.ultimoT<2500)return;
  ESC.ultimo=c;ESC.ultimoT=ahora;
  if(ESC.destino){ESC.destino(c);return}   // otro módulo (p. ej. Mermas) decide qué hacer con el código
  leerCodigo(c);
}
// Escáner genérico: cámara o lector; cada lectura va a ESC.destino
async function abrirEscanerSimple(titulo,txt){
  const html=`<b>${I('scan')} ${esc(titulo)}</b><p class="muted">${esc(txt)}</p>
    <div class="esc-cam"><video id="esc-video" playsinline muted></video><div class="esc-linea"></div></div>
    <input id="esc-input" class="dlg-campo" autocomplete="off" placeholder="O escribe el código / usa un lector y pulsa Enter">
    <div id="esc-res" class="esc-res"></div>`;
  const fin=dialogo({html,botones:[{texto:'Terminar',valor:null,clase:'btn-azul'}]});
  setTimeout(()=>{
    const i=$('esc-input');if(!i)return;
    i.onkeydown=e=>{if(e.key==='Enter'&&i.value.trim()){e.preventDefault();const v=i.value.trim();i.value='';ESC.destino&&ESC.destino(v)}};
    iniciarCamara();
  },60);
  await fin;pararCamara();ESC.destino=null;
}
function mensajeEscaner(html,ok){
  const res=$('esc-res');
  if(res&&$('overlay-dialogo').classList.contains('show')){res.insertAdjacentHTML('afterbegin',`<div class="esc-msg ${ok?'ok':'ko'}">${html}</div>`);while(res.children.length>4)res.lastChild.remove()}
  else{const t=document.createElement('div');t.innerHTML=html;toast(t.textContent,!ok)}
}
async function leerCodigo(code){
  code=String(code).trim();if(!code)return;
  const prods=[...(DB.prodAlm||new Map()).values()].filter(p=>p.codigo_barras===code);
  if(!prods.length){
    mensajeEscaner(`El código <b>${esc(code)}</b> no está asignado a ningún producto. <button class="btn-link" onclick="ESC.asignar=${jsTxt(code)};document.querySelector('#dlg-botones .btn')?.click()">Asignarlo</button>`,false);
    return;
  }
  const ids=new Set(prods.map(p=>p.id));
  for(const p of pedidosVisibles()){
    const ix=p.items.findIndex(it=>ids.has(it.producto_id)&&it.color!=='green');
    if(ix>=0){
      const it=p.items[ix];
      await setColor(p.id,ix,'green',true);pitido();
      mensajeEscaner(`${I('check')} <b>${esc(it.nombre)}</b> ×${fmtNum(it.cantidad)} · ${esc(restDe(p.restaurante_id).nombre)}${p.origen?' · '+esc(p.origen):''}`,true);
      return;
    }
  }
  mensajeEscaner(`<b>${esc(prods[0].nombre)}</b>: no queda nada pendiente de este producto`,false);
}
async function asignarCodigo(code){
  const p=await elegirProductoAlmacen('¿A qué producto pertenece el código '+code+'?');
  if(!p)return;
  if(await cambiarProductoAlmacen(p.id,{codigo_barras:code},'Código asignado a «'+p.nombre+'»'))abrirEscaner();
}
// Lectores de códigos que escriben como un teclado (pistola USB/Bluetooth)
(function(){
  let buf='',t=0;
  document.addEventListener('keydown',e=>{
    if(UI.tab!==1||$('overlay-dialogo').classList.contains('show'))return;
    const a=document.activeElement;if(a&&/INPUT|TEXTAREA|SELECT/.test(a.tagName))return;
    const ahora=Date.now();if(ahora-t>80)buf='';t=ahora;
    if(e.key==='Enter'){if(buf.length>=6){e.preventDefault();leerCodigo(buf)}buf='';return}
    if(e.key.length===1)buf+=e.key;
  });
})();
