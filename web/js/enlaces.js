// =====================================================================
//  Enlaces por código entre restaurantes, almacenes y supervisores.
//  · El restaurante ve su código en el menú de cuenta, lo puede regenerar y acepta o rechaza solicitudes.
//  · El almacén o el supervisor escribe el código; queda pendiente hasta que el restaurante acepte.
//  Parte de index.html; comparte sus variables y funciones globales.
// =====================================================================

function esEnlazador(){return ['almacen','supervisor'].includes(tipoCuenta())}
function nombreTipo(t){return {maestro:'Maestro',almacen:'Almacén',supervisor:'Supervisor',restaurante:'Restaurante'}[t]||'Restaurante'}
// Punto rojo en el botón de cuenta cuando hay solicitudes por responder
function pintarPuntoEnlaces(){
  const b=$('btn-cuenta');if(!b)return;
  const n=+(UI.rol?.enlaces_pendientes||0);
  let d=b.querySelector('.dot');
  if(!n){if(d)d.remove();return}
  if(!d){d=document.createElement('span');d.className='dot dot-cuenta';b.appendChild(d)}
  d.textContent=n;b.title=`Mi cuenta · ${n} solicitud${n>1?'es':''} de enlace`;
}
async function refrescarRolEnlaces(){
  const{data}=await sb.rpc('mi_rol');
  if(data){UI.rol=data;pintarPuntoEnlaces()}
}
function textoEstado(e){return e==='pendiente'?'<span class="badge b-am">Pendiente de aceptar</span>':'<span class="badge b-v">Enlazado</span>'}
function fechaEnlace(iso){return iso?new Date(iso).toLocaleDateString('es-ES',{day:'2-digit',month:'2-digit',year:'numeric'}):''}

// ---------- Restaurante: código y solicitudes ----------
async function hojaEnlacesRestaurante(){
  if(!R)return;
  const[c,v]=await Promise.all([sb.rpc('enlace_codigo',{p_restaurante:R.id}),sb.rpc('enlaces_ver')]);
  if(c.error)return toast(c.error.message,true);
  const L=((v.data||{}).entrantes||[]).filter(e=>e.restaurante_id===R.id);
  const pend=L.filter(e=>e.estado==='pendiente'),acep=L.filter(e=>e.estado==='aceptado');
  const fila=e=>`<div class="enl-fila"><span class="enl-ico">${I(e.tipo==='almacen'?'warehouse':'user')}</span>
      <span class="enl-txt"><b>${esc(e.quien)}</b><small>${e.tipo==='almacen'?'Almacén':'Supervisor'} · ${e.estado==='pendiente'?'lo pidió '+esc(e.solicitado_por||'')+' el '+fechaEnlace(e.solicitado_at):'enlazado desde el '+fechaEnlace(e.resuelto_at)}</small></span>
      ${e.estado==='pendiente'?`<span class="enl-acc"><button class="btn btn-borde btn-sm" onclick="responderEnlace('${e.id}',false)">Rechazar</button><button class="btn btn-verde btn-sm" onclick="responderEnlace('${e.id}',true)">${I('check')} Aceptar</button></span>`
        :`<button class="btn-link enl-quitar" onclick="quitarEnlace('${e.id}','${esc(e.quien).replace(/'/g,'&#39;')}',false)">Quitar</button>`}</div>`;
  abrirHoja(`<div class="hoja-cab"><span class="hoja-avatar">${I('link')}</span><span class="hoja-quien"><b>Enlaces de ${esc(R.nombre)}</b><small>Almacenes y supervisores con acceso</small></span>
      <button class="hoja-cerrar" onclick="cerrarHoja()" aria-label="Cerrar">${I('x')}</button></div>
    <div class="hoja-sec"><span class="hoja-sec-t">Código de enlace</span><div class="hoja-grupo enl-codigo">
      <span class="enl-cod" id="enl-cod">${esc(c.data)}</span>
      <p class="muted">Dáselo solo al almacén o al supervisor que deba trabajar con ${esc(R.nombre)}. Con él te piden el enlace y tú decides si lo aceptas.</p>
      <div class="enl-acc"><button class="btn btn-borde btn-sm" onclick="copiarCodigoEnlace()">${I('copy')} Copiar</button><button class="btn btn-borde btn-sm" onclick="regenerarCodigoEnlace()">${I('refresh')} Generar uno nuevo</button></div>
    </div></div>
    <div class="hoja-sec"><span class="hoja-sec-t">Solicitudes${pend.length?` (${pend.length})`:''}</span><div class="hoja-grupo">${pend.map(fila).join('')||'<p class="enl-vacio muted">No hay solicitudes pendientes</p>'}</div></div>
    <div class="hoja-sec"><span class="hoja-sec-t">Enlazados</span><div class="hoja-grupo">${acep.map(fila).join('')||'<p class="enl-vacio muted">Ningún almacén ni supervisor enlazado</p>'}</div></div>`);
}
async function copiarCodigoEnlace(){
  const t=$('enl-cod')?.textContent||'';
  try{await navigator.clipboard.writeText(t);toast(I('check')+' Código copiado')}catch(e){toast('Cópialo a mano: '+t)}
}
async function regenerarCodigoEnlace(){
  if(!await confirmar('El código actual dejará de servir para pedir enlaces nuevos. Los enlaces ya aceptados siguen igual. ¿Generar uno nuevo?','Generar código nuevo'))return;
  const{error}=await sb.rpc('enlace_regenerar',{p_restaurante:R.id});
  if(error)return toast(error.message,true);
  toast(I('check')+' Código nuevo generado');hojaEnlacesRestaurante();
}
async function responderEnlace(id,aceptar){
  if(!aceptar&&!await confirmar('¿Rechazar esta solicitud? No tendrá acceso a tu restaurante.','Rechazar',true))return;
  const{error}=await sb.rpc('enlace_responder',{p_id:id,p_aceptar:aceptar});
  if(error)return toast(error.message,true);
  toast(aceptar?I('check')+' Enlace aceptado':'Solicitud rechazada');
  await refrescarRolEnlaces();
  if(UI.tab===4&&typeof cargarAdmin==='function')cargarAdmin();
  if($('hoja'))esEnlazador()?hojaMisEnlaces():hojaEnlacesRestaurante();
}
async function quitarEnlace(id,nombre,mio){
  const txt=mio?`¿Dejar de trabajar con ${nombre}? Perderás el acceso a sus pedidos y datos. Para volver necesitarás su código otra vez.`
              :`¿Quitar el enlace con ${nombre}? Dejará de tener acceso a este restaurante.`;
  if(!await confirmar(txt,'Quitar enlace',true))return;
  const{error}=await sb.rpc('enlace_quitar',{p_id:id});
  if(error)return toast(error.message,true);
  toast('Enlace quitado');
  if(mio){cerrarHoja();UI.sesionLista=false;return abrirMiRestaurante()}
  hojaEnlacesRestaurante();
}

// ---------- Almacén y supervisor: mis restaurantes enlazados ----------
async function hojaMisEnlaces(){
  const{data,error}=await sb.rpc('enlaces_ver');
  if(error)return toast(error.message,true);
  const L=(data||{}).mios||[];
  const quien=tipoCuenta()==='almacen'&&UI.rol?.almacen?UI.rol.almacen.nombre:UI.cuenta;
  abrirHoja(`<div class="hoja-cab"><span class="hoja-avatar">${I('link')}</span><span class="hoja-quien"><b>Restaurantes enlazados</b><small>${esc(quien||'')} · ${nombreTipo(tipoCuenta())}</small></span>
      <button class="hoja-cerrar" onclick="cerrarHoja()" aria-label="Cerrar">${I('x')}</button></div>
    ${htmlEnlazar('h-cod')}
    <div class="hoja-sec"><span class="hoja-sec-t">Tus restaurantes</span><div class="hoja-grupo">${L.map(e=>`<div class="enl-fila">
        <span class="enl-ico" style="background:${esc(e.color||'#334155')}">${e.logo_url?`<img src="${esc(e.logo_url)}" alt="">`:esc((e.restaurante||'?').slice(0,1))}</span>
        <span class="enl-txt"><b>${esc(e.restaurante)}</b><small>${textoEstado(e.estado)}</small></span>
        <button class="btn-link enl-quitar" onclick="quitarEnlace('${e.id}','${esc(e.restaurante).replace(/'/g,'&#39;')}',true)">${e.estado==='pendiente'?'Cancelar':'Quitar'}</button></div>`).join('')
      ||'<p class="enl-vacio muted">Aún no tienes restaurantes enlazados</p>'}</div></div>`);
}
function htmlEnlazar(id){
  return `<div class="hoja-sec"><span class="hoja-sec-t">Enlazar un restaurante</span><div class="hoja-grupo enl-codigo">
    <p class="muted">Pide el código al responsable del restaurante. Cuando lo escribas, le llegará tu solicitud y tendrás acceso en cuanto la acepte.</p>
    <div class="enl-meter"><label class="sr-only" for="${id}">Código de enlace</label><input type="text" id="${id}" placeholder="XXXX-XXXX" maxlength="9" autocapitalize="characters" autocomplete="off" spellcheck="false" oninput="formatoCodigo(this)" onkeydown="if(event.key==='Enter')enlazarConCodigo('${id}')">
    <button class="btn btn-azul btn-sm" id="${id}-b" onclick="enlazarConCodigo('${id}')">${I('link')} Enlazar</button></div></div></div>`;
}
function formatoCodigo(inp){
  const v=inp.value.toUpperCase().replace(/[^A-Z0-9]/g,'').slice(0,8);
  inp.value=v.length>4?v.slice(0,4)+'-'+v.slice(4):v;
}
async function enlazarConCodigo(id){
  const cod=($(id)?.value||'').trim();
  if(cod.replace(/-/g,'').length!==8)return toast('El código tiene 8 letras o números (XXXX-XXXX)',true);
  await conBoton(id+'-b','Enviando…',async()=>{
    const{data,error}=await sb.rpc('enlace_solicitar',{p_codigo:cod});
    if(error)return toast(error.message,true);
    if(data?.error)return toast(data.error,true);
    $(id).value='';
    if(data.repetido)toast(data.estado==='aceptado'?`Ya estás enlazado con ${data.restaurante}`:`Ya pediste el enlace con ${data.restaurante}: falta que lo acepte`);
    else toast(I('check')+` Solicitud enviada a ${data.restaurante}. Tendrás acceso cuando la acepte`);
    if($('hoja'))hojaMisEnlaces();else pintarVistaEnlazar();
  });
}

// ---------- Pantalla de entrada para un almacén o supervisor sin restaurantes ----------
async function pintarVistaEnlazar(){
  $('enlazar-tipo').textContent=nombreTipo(tipoCuenta()).toLowerCase();
  $('enlazar-form').innerHTML=htmlEnlazar('e-cod');
  const{data}=await sb.rpc('enlaces_ver');
  const L=((data||{}).mios||[]).filter(e=>e.estado==='pendiente');
  $('enlazar-pend').innerHTML=L.length?`<div class="hoja-sec"><span class="hoja-sec-t">Esperando respuesta</span><div class="hoja-grupo">${L.map(e=>`<div class="enl-fila"><span class="enl-ico">${I('clock')}</span><span class="enl-txt"><b>${esc(e.restaurante)}</b><small>Pedido el ${fechaEnlace(e.solicitado_at)}</small></span></div>`).join('')}</div></div>`:'';
}
function mostrarEnlazar(){mostrarAuth('enlazar');pintarVistaEnlazar()}
