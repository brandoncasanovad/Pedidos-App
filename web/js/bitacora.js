// =====================================================================
//  Módulo Bitácora
//  Turno: tarjeta «Briefing del turno» (relevo, caducidades, lista 86 y averías), tareas con check, notas y averías.
//  Mes: calendario de eventos (auditorías, inventarios…) y tareas; al tocar un día, pasado o futuro, sale todo lo suyo. Debajo, las tareas próximas. Las tareas de un evento las crea el gerente.
//  Gerente: tareas predeterminadas de Apertura y Cierre (salen solas), tareas sueltas y cumplimiento (del local y de cada persona).
//  Cada restaurante y cada almacén (los «locales») tienen la suya; quien gestiona varios puede crear en todos a la vez.
//  El día de trabajo cambia a las 05:00: el cierre de madrugada es del día anterior.
// =====================================================================

const TURNOS_BIT={apertura:'Apertura',cierre:'Cierre'};
const TIPOS_NOTA={averia:'Avería',personal:'Personal',proveedor:'Proveedor',cliente:'Cliente',limpieza:'Limpieza',otro:'Otro'};
const TIPOS_EVENTO={inventario:['Inventario','#185FA5'],auditoria:['Auditoría','#B5122A'],mantenimiento:['Mantenimiento','#D98A0B'],formacion:['Formación','#0F6E56'],otro:['Otro','#6B7280']};
const DIAS_BIT=['L','M','X','J','V','S','D'];
const BIT={sub:'turno',turno:null,fecha:null,dia:null,tipo:'averia',texto:'',foto:null,fotoPrev:null,mes:null,sel:null,eventos:[],tareasEv:[],tareasMes:[],todos:false,plantillas:[],locales:[],localesT:0,seg:{todos:false,periodo:'mes',quien:'',tareas:[],futuras:[],plantillas:[]}};
let bitCarga=0;

async function cargarLocalesBit(){
  if(BIT.locales.length&&BIT.cuenta===UI.user?.id&&Date.now()-BIT.localesT<5*60000)return;
  const{data,error}=await sb.rpc('bitacora_locales_ver');if(error)throw error;
  BIT.locales=data||[];BIT.localesT=Date.now();BIT.cuenta=UI.user?.id;
}
// El local abierto: el restaurante, o la ficha del almacén cuando se está en Almacén
function localBit(){return BIT.locales.find(l=>vistaAlmacen()?l.tipo==='almacen':R&&l.id===R.id)||null}
function idBit(){return (localBit()||{}).id}
function nombreLocalBit(id){return (BIT.locales.find(l=>l.id===id)||{}).nombre||''}
function gestionBit(){return !!(localBit()||{}).gestion}
function gestionablesBit(){return BIT.locales.filter(l=>l.gestion)}
// «Para qué locales»: solo si se gestiona más de uno. Empieza en el local abierto
function htmlLocalesBit(L,sel){
  if(L.length<2)return '';
  return `<div class="bi-locales" role="group" aria-label="Para qué locales"><b>Para qué locales</b><label><input type="checkbox" data-change="marcarLocalesBit(this.checked)"><span>Todos</span></label>
    ${L.map(l=>`<label><input type="checkbox" class="bl-l" value="${l.id}" ${l.id===sel?'checked':''}><span>${esc(l.nombre)}</span></label>`).join('')}</div>`;
}
function leerLocalesBit(sel){const L=[...document.querySelectorAll('.bl-l')];return L.length?L.filter(x=>x.checked).map(x=>x.value):[sel]}
// Lo creado en varios locales: ¿el cambio es solo aquí o en todos?
async function alcanceBit(tabla,x,verbo){
  if(!x.grupo||gestionablesBit().length<2)return 'uno';
  let q=sb.from(tabla).select('restaurante_id').eq('grupo',x.grupo);
  q=tabla==='bitacora_eventos'?q.eq('fecha',x.fecha):q.eq('activo',true);
  const{data}=await q,otros=[...new Set((data||[]).map(y=>y.restaurante_id))].filter(id=>id!==x.restaurante_id&&BIT.locales.some(l=>l.id===id&&l.gestion));
  if(!otros.length)return 'uno';
  return dialogo({html:`<b>¿Dónde lo ${verbo}?</b><p class="muted" style="margin-top:8px">También está en ${otros.map(id=>esc(nombreLocalBit(id))).join(', ')}.</p>`,
    botones:[{texto:'Cancelar',valor:null},{texto:'Solo en '+nombreLocalBit(x.restaurante_id),valor:'uno',clase:'btn-borde'},{texto:'En todos',valor:'grupo',clase:'btn-azul'}]});
}
function personaBit(){return DEV.persona||null}
function hoyBit(){return isoDe(new Date(Date.now()-5*36e5))}
function fechaBit(iso,op){return new Date(iso+'T12:00').toLocaleDateString('es-ES',op||{weekday:'long',day:'numeric',month:'long'})}
function mayus(t){return t.charAt(0).toUpperCase()+t.slice(1)}
function sumaDias(iso,n){const d=new Date(iso+'T12:00');d.setDate(d.getDate()+n);return isoDe(d)}
function soltarBit(){
  bitCarga++;Object.assign(BIT,{turno:null,fecha:null,dia:null,previo:null,ahora:'',verAverias:false,texto:'',foto:null,fotoPrev:null,sel:null,eventos:[],tareasEv:[],tareasMes:[],todos:false,plantillas:[]});
  Object.assign(BIT.seg,{todos:false,quien:'',tareas:[],futuras:[],plantillas:[]});
  ['bi-turno','bi-mes','bi-gerente'].forEach(id=>{if($(id))$(id).innerHTML='<div class="empty">Cargando…</div>'});
}
function subBitacora(v){BIT.sub=v;cargarBitacora()}
async function cargarBitacora(){
  if(!R||!(UI.P||{}).bitacora)return;
  const n=++bitCarga;
  try{await cargarLocalesBit()}catch(e){if(n===bitCarga)$('bi-'+BIT.sub).innerHTML=`<div class="empty">${esRed(e)?'Sin conexión. La bitácora necesita internet.':esc(e.message||e)}</div>`;return}
  if(n!==bitCarga)return;
  if(!localBit()){$('bi-'+BIT.sub).innerHTML=`<div class="empty">${vistaAlmacen()?'Esta cuenta no tiene ficha de almacén.':'No tienes la bitácora de este restaurante.'}</div>`;return}
  if(BIT.sub==='gerente'&&!gestionBit())BIT.sub='turno';
  $('bi-st-gerente').style.display=gestionBit()?'':'none';
  ['turno','mes','gerente'].forEach(k=>{$('bi-st-'+k).classList.toggle('on',k===BIT.sub);$('bi-'+k).style.display=k===BIT.sub?'block':'none'});
  if(BIT.sub==='turno')await cargarTurnoBit();else if(BIT.sub==='mes')await cargarMesBit();else await cargarGerenteBit();
}
// Tiempo real: si se está escribiendo, se espera a terminar
function refrescarBit(){
  const el=document.activeElement;
  if($('overlay-dialogo').classList.contains('show')||(el&&/^(TEXTAREA|INPUT|SELECT)$/.test(el.tagName)&&el.closest('#s11'))){clearTimeout(BIT.espera);BIT.espera=setTimeout(()=>{if(UI.tab===11)refrescarBit()},4000);return}
  cargarBitacora();
}
// Respaldo del tiempo real: cada minuto y al volver a la app. También hace falta para lo que cambia con la hora (el turno, lo que caduca)
function repasarBit(){
  if(document.visibilityState!=='visible'||!R||!(UI.P||{}).bitacora)return;
  if(document.body.classList.contains('lanzador-on'))cargarInicioBit();else if(UI.tab===11&&BIT.sub==='turno')refrescarBit();
}
setInterval(repasarBit,60000);
document.addEventListener('visibilitychange',repasarBit);
function errorBit(e){toast(esRed(e)?I('wifi-off')+' Sin conexión: inténtalo cuando vuelva la red':(e.message||e),true)}

// ---------- Pantalla de inicio: el turno de ahora ----------
// Se carga aparte de la pestaña Turno, que puede estar en otro día.
const INI={clave:'',dia:null,turno:'',prox:null,pasos:'',orden:[],error:''};
const TAREAS_INICIO=4;
let iniCarga=0;
// Horarios (Brandon, 30/12): apertura de 06:00 a 14:00 y cierre de 14:00 a 22:00
const HORA_CIERRE_BIT=14;
// Si nadie lo cierra, la base cierra cada turno 10 minutos después de su hora (supabase/v41_cierre_automatico.sql)
const CIERRE_AUTO_BIT='Cierre automático',HORA_AUTO_BIT={apertura:'14:10',cierre:'22:10'};
function turnoPorHoraBit(){return new Date(Date.now()-5*36e5).getHours()>=HORA_CIERRE_BIT-5?'cierre':'apertura'}
// El turno que toca: el cierre, desde las 14:00 o en cuanto se cierra la apertura
function turnoAhoraBit(d){return (d.relevos||[]).some(r=>r.turno==='apertura')?'cierre':turnoPorHoraBit()}
function claveInicioBit(){return (UI.user?.id||'')+'|'+(vistaAlmacen()?'almacen':R?R.id:'')}
async function cargarInicioBit(){
  if(!$('lz-bit')||!R)return;
  const n=++iniCarga,clave=claveInicioBit(),vale=()=>n===iniCarga&&clave===claveInicioBit()&&$('lz-bit');
  try{
    await cargarLocalesBit();if(!vale())return;
    const id=idBit();
    if(!id){Object.assign(INI,{clave,dia:null,prox:null,error:vistaAlmacen()?'Esta cuenta no tiene ficha de almacén.':'No tienes la bitácora de este restaurante.'});return pintarInicioBit()}
    const[D,E]=await Promise.all([sb.rpc('bitacora_dia',{p_restaurante:id}),
      sb.from('bitacora_eventos').select('id,titulo,fecha,hora,hecha_at').eq('restaurante_id',id).is('hecha_at',null).gte('fecha',hoyBit()).order('fecha').order('hora').order('id').limit(1)]);
    if(D.error)throw D.error;
    const prox=(E.data||[])[0]||null;let pasos='';
    if(prox){const{data}=await sb.from('bitacora_tareas').select('id,hecha_at').eq('evento_id',prox.id).eq('quitada',false);if(data&&data.length)pasos=data.filter(t=>t.hecha_at).length+' de '+data.length+' tareas'}
    if(!vale())return;
    const turno=turnoAhoraBit(D.data);
    if(INI.clave!==clave||INI.turno!==turno)INI.orden=[];
    Object.assign(INI,{clave,dia:D.data,turno,prox,pasos,error:''});
  }catch(e){if(!vale())return;if(INI.clave!==clave||!INI.dia)Object.assign(INI,{clave,dia:null,prox:null});INI.error=esRed(e)?'Sin conexión. La bitácora necesita internet.':(e.message||String(e))}
  pintarInicioBit();
}
// Primero lo que falta (lo prioritario, arriba). Al marcar una no se mueve de sitio; cuando están todas las que se ven, entran las siguientes
function tareasInicioBit(T){
  let L=INI.orden.map(id=>T.find(t=>t.id===id)).filter(Boolean);
  if(L.length<Math.min(TAREAS_INICIO,T.length)||L.every(t=>t.hecha_at))
    L=[...T].sort((a,b)=>!!a.hecha_at-!!b.hecha_at||!!b.prioridad-!!a.prioridad).slice(0,TAREAS_INICIO);
  INI.orden=L.map(t=>t.id);return L;
}
function pintarInicioBit(){
  const c=$('lz-bit');if(!c)return;
  const d=INI.clave===claveInicioBit()?INI.dia:null,error=INI.clave===claveInicioBit()?INI.error:'';
  const pie=`<div class="lz-bit-pie"><button class="btn btn-tinta" data-click="abrirBitInicio()">Abrir bitácora</button><button class="btn btn-borde" data-click="abrirBitInicio('anotar')">Anotar</button></div>`;
  if(!d){c.innerHTML=`<div class="lz-bit-cab"><span><h1>Bitácora</h1><p>${esc(error||'Cargando…')}</p></span></div>${pie}`;$('lz-prox').innerHTML='';return}
  const T=d.tareas.filter(t=>t.turno===INI.turno),h=T.filter(t=>t.hecha_at).length,q=T.length-h,L=tareasInicioBit(T),cerrado=d.relevos.some(r=>r.turno===INI.turno);
  const p=d.pendiente&&!(d.pendiente.fecha===d.fecha&&d.pendiente.turno===INI.turno)?d.pendiente:null;
  const res=p?p.nota||(p.notas[0]||{}).texto||(p.sin_hacer.length?'Quedó sin hacer: '+p.sin_hacer.join(', '):'Sin novedades.'):'',a=d.averias.length,e=INI.prox;
  c.innerHTML=`<div class="lz-bit-cab"><span><h1>Turno de ${TURNOS_BIT[INI.turno].toLowerCase()}</h1><p>${error?esc(error):cerrado?'Turno cerrado'+(q?' · '+q+' sin hacer':''):!T.length?'Sin tareas en este turno':q?(q===1?'Queda 1 tarea':'Quedan '+q+' tareas'):'Todo hecho'}</p></span>${T.length?`<b class="lz-bit-n${q?'':' ok'}">${h}/${T.length}</b>`:''}</div>
    ${T.length?`<div class="lz-bit-barra"><i style="width:${Math.round(h*100/T.length)}%"></i></div>`:''}
    ${p?`<div class="lz-bit-av"><span><b>Relevo ${p.turno==='cierre'?'del cierre':'de la apertura'} sin leer.</b> <span class="lz-bit-res">${esc(res)}</span></span><button class="btn btn-sm" data-click="abrirBitInicio()">Leer</button></div>`:''}
    ${a?`<div class="lz-bit-av averia"><span><b>${a===1?'1 avería abierta':a+' averías abiertas'}.</b> <span class="lz-bit-res">${esc(d.averias[0].texto)}</span></span><button class="btn btn-sm" data-click="abrirBitInicio()">Ver</button></div>`:''}
    ${L.map(t=>`<button class="lz-tarea${t.hecha_at?' hecha':''}" data-id="${t.id}" aria-pressed="${!!t.hecha_at}" data-click="marcarInicioBit('${t.id}',this)"><i>${t.hecha_at?I('check'):''}</i><span>${esc(t.texto)}${t.hecha_at&&t.hecha_por?`<small>${esc(corto86(t.hecha_por))}</small>`:t.persona?`<small>Para ${esc(t.persona)}</small>`:''}</span>${t.prioridad&&!t.hecha_at?'<em class="badge b-r">Prioridad</em>':''}</button>`).join('')}
    ${T.length>L.length?`<button class="btn-link lz-bit-mas" data-click="abrirBitInicio()">Ver las ${T.length} tareas</button>`:''}
    ${!T.length&&gestionBit()?`<button class="btn-link lz-bit-mas" data-click="abrirBitInicio('gerente')">${I('plus')} Poner las tareas de cada turno</button>`:''}${pie}`;
  $('lz-prox').innerHTML=e?`<button class="lz-prox" data-click="abrirBitInicio('mes')"><span class="lz-prox-d"><b>${Number(e.fecha.slice(8))}</b>${fechaBit(e.fecha,{month:'short'}).replace('.','')}</span><span><b>${esc(e.titulo)}</b><small>${e.fecha===d.hoy?'Hoy':'Próximo evento'}${e.hora?' · '+e.hora.slice(0,5):''}${INI.pasos?' · '+INI.pasos:''}</small></span>${I('chevron-right')}</button>`:'';
}
async function marcarInicioBit(id,b){
  const t=INI.dia&&INI.dia.tareas.find(x=>x.id===id);if(!t)return;
  b.disabled=true;
  const{data,error}=await sb.rpc('bitacora_marcar',{p_tipo:'tarea',p_id:id,p_hecha:!t.hecha_at,p_persona:personaBit()});
  if(error){b.disabled=false;return errorBit(error)}
  Object.assign(t,data);const v=INI.dia.tareas.find(x=>x.id===id);if(v)Object.assign(v,data);
  pintarInicioBit();document.querySelector(`.lz-tarea[data-id="${id}"]`)?.focus({preventScroll:true});
}
// Entra en la Bitácora de hoy por donde toca
function abrirBitInicio(que){
  BIT.fecha=null;BIT.turno=INI.clave===claveInicioBit()&&INI.turno||null;BIT.anotar=que==='anotar';
  BIT.sub=que==='mes'||que==='gerente'?que:'turno';
  if(que==='mes'&&INI.prox){BIT.sel=INI.prox.fecha;BIT.mes=BIT.sel.slice(0,7)}
  elegirModulo('bitacora');
}

// ---------- Turno ----------
async function cargarTurnoBit(){
  const n=++bitCarga;
  const[{data,error},previo]=await Promise.all([sb.rpc('bitacora_dia',{p_restaurante:idBit(),p_fecha:BIT.fecha}),BIT.fecha?null:cargarPrevioBit()]);
  if(n!==bitCarga)return;
  if(error){$('bi-turno').innerHTML=`<div class="empty">${esRed(error)?'Sin conexión. La bitácora necesita internet.':esc(error.message)}</div>`;return}
  BIT.dia=data;BIT.previo=previo;
  // Con la pantalla abierta al llegar la hora del cambio (o el día siguiente), pasa sola al turno nuevo
  const ahora=data.hoy+turnoPorHoraBit();
  if(!BIT.turno||(!BIT.fecha&&BIT.ahora&&BIT.ahora!==ahora))BIT.turno=turnoAhoraBit(data);
  BIT.ahora=ahora;
  pintarTurnoBit();
  if(BIT.anotar){BIT.anotar=false;const t=$('bi-texto');if(t){t.scrollIntoView({block:'center'});t.focus()}}
}
function filaCheckBit(tipo,x,titulo,detalle,extra){
  const h=!!x.hecha_at;
  return `<div class="bi-fila${h?' hecha':''}"><button class="bi-check" data-click="marcarBit('${tipo}','${x.id}',${!h},this)" aria-pressed="${h}" aria-label="${h?'Quitar el visto de':'Dar por hecha'} ${esc(titulo)}">${h?I('check'):''}</button>
    <button class="bi-txt" data-click="${tipo==='evento'?`verEventoBit('${x.id}')`:`marcarBit('tarea','${x.id}',${!h},this)`}"><b>${esc(titulo)}</b><small>${h?'Hecha por '+esc(corto86(x.hecha_por||''))+' · '+fechaCorta(x.hecha_at):detalle}</small></button>${extra||''}</div>`;
}
function detalleTareaBit(t){
  return [t.evento?'Evento: '+esc(t.evento):t.plantilla_id?'Predeterminada':'Puesta por '+esc(corto86(t.creado_por||'')),t.persona?'Para '+esc(t.persona):''].filter(Boolean).join(' · ');
}
function notaBit(n){
  return `<div class="bi-nota"><span><b>${horaES(n.creado)} · ${esc(TIPOS_NOTA[n.tipo])}</b> ${esc(n.texto)}<small>${esc(n.persona||corto86(n.creado_por||''))}${n.resuelta_at?' · resuelta por '+esc(corto86(n.resuelta_por||''))+(n.resuelta_nota?': '+esc(n.resuelta_nota):''):''}</small>
    ${urlSegura(n.foto_url)?`<a data-foto="${esc(n.foto_url)}" target="_blank" rel="noopener"><img class="bi-foto" data-foto="${esc(n.foto_url)}" alt="Foto de la nota"></a>`:''}</span></div>`;
}
// «Briefing del turno»: el minibriefing. Las caducidades y la lista 86 se leen en vivo de sus tablas; no se copian en las notas.
// Pronto = de 0 a 2 días, el mismo tramo rojo de Caducidades y del aviso diario.
const DIAS_PRONTO_BIT=2,MAX_PREVIO_BIT=6;
async function cargarPrevioBit(){
  const ids=vistaAlmacen()?(UI.restaurantes||[]).map(r=>r.id):[R.id],desde=new Date(sumaDias(hoyBit(),-1)+`T${HORA_CIERRE_BIT}:00`).toISOString();
  const leer=f=>cargarTodasLasFilas(f).catch(()=>null);   // si una lista falla, se dice; el turno sale igual
  const cad=()=>sb.from('caducidades').select('*').in('restaurante_id',ids),fal=()=>sb.from('faltantes').select('*').in('restaurante_id',ids);
  const ve=!!(UI.P||{}).caducidades;
  const[c,cr,f,fr]=await Promise.all([
    ve?leer(()=>cad().eq('estado','pendiente').lte('fecha',sumaDias(hoyISO(),DIAS_PRONTO_BIT)).order('fecha').order('producto').order('id')):[],
    ve?leer(()=>cad().eq('estado','resuelto').gte('resuelto_at',desde).order('resuelto_at').order('id')):[],
    leer(()=>fal().is('resuelto_at',null).order('creado').order('id')),
    leer(()=>fal().gte('resuelto_at',desde).order('resuelto_at').order('id'))]);
  return {ve,cad:c,cadR:cr,fal:f,falR:fr,varios:ids.length>1};
}
function listaPrevioBit(L){return L.slice(0,MAX_PREVIO_BIT).join(', ')+(L.length>MAX_PREVIO_BIT?' y '+(L.length-MAX_PREVIO_BIT)+' más':'')}
function verAveriasBit(){BIT.verAverias=!BIT.verAverias;pintarTurnoBit()}
function irLista86Bit(){elegirModulo('pedidos');goTab(7)}
function filaPrevioBit(ico,titulo,detalle,accion,abierta){
  const d=`<span class="bi-ico">${I(ico)}</span><span class="bi-txt"><b>${titulo}</b>${detalle?`<small>${detalle}</small>`:''}</span>`;
  return accion?`<button class="bi-fila bi-previa" data-click="${accion}"${abierta===undefined?'':` aria-expanded="${abierta}"`}>${d}${I('chevron-right')}</button>`:`<div class="bi-fila">${d}</div>`;
}
function averiaBit(n){
  return `<div class="bi-fila"><span class="bi-txt"><b>${esc(n.texto)}</b><small>Desde ${fechaCorta(n.creado)} · ${esc(n.persona||corto86(n.creado_por||''))}${n.cita?' · técnico el '+fechaBit(n.cita,{weekday:'short',day:'numeric',month:'short'}):''}</small>
        ${urlSegura(n.foto_url)?`<a data-foto="${esc(n.foto_url)}" target="_blank" rel="noopener"><img class="bi-foto" data-foto="${esc(n.foto_url)}" alt="Foto de la avería"></a>`:''}
        <span class="bi-acc"><button class="btn btn-verde btn-sm" data-click="resolverAveriaBit('${n.id}')">Marcar resuelta</button><button class="btn btn-borde btn-sm" data-click="citaAveriaBit('${n.id}')">Fecha del técnico</button></span></span></div>`;
}
function htmlPrevioBit(p){
  const d=BIT.dia,V=BIT.previo||{cad:[],cadR:[],fal:[],falR:[]},F=[];
  const de=x=>V.varios?' · '+esc(restDe(x.restaurante_id).nombre):'',cuando=c=>{const n=diasHasta(c.fecha);return n<-1?'hace '+-n+' días':n<0?'ayer':n===0?'hoy':n===1?'mañana':'en '+n+' días'};
  if(p){
    const N=p.notas.filter(n=>!d.averias.some(a=>a.id===n.id)),partes=[N.map(notaBit).join(''),p.sin_hacer.length?`<p><b>Quedó sin hacer:</b> ${p.sin_hacer.map(esc).join(', ')}</p>`:''].join('');
    F.push(filaPrevioBit('repeat',p.nota?esc(p.nota):partes?'Relevo del turno anterior':'Todo hecho y sin novedades',`${p.cerrado_por===CIERRE_AUTO_BIT?CIERRE_AUTO_BIT:'Relevo de '+esc(corto86(p.cerrado_por||''))} · ${TURNOS_BIT[p.turno].toLowerCase()} del ${fechaBit(p.fecha,{weekday:'long',day:'numeric'})}, ${horaES(p.cerrado_at)}`)+(partes?`<div class="bi-previo-rel">${partes}</div>`:''));
  }
  if(V.cad===null)F.push(filaPrevioBit('calendar','No se han podido cargar las caducidades',''));
  else if(V.cad.length){
    const c=V.cad.filter(x=>diasHasta(x.fecha)<0).length,q=V.cad.length-c;
    F.push(filaPrevioBit('calendar',[c?c+(c===1?' caducado':' caducados'):'',q?(c?q+' que':q)+(q===1?' caduca pronto':' caducan pronto'):''].filter(Boolean).join(' y '),listaPrevioBit(V.cad.map(x=>`${esc(x.producto)} (${cuando(x)}${de(x)})`)),'goTab(5)'));
  }
  if(V.fal===null)F.push(filaPrevioBit('box-off','No se ha podido cargar la lista 86',''));
  else if(V.fal.length){
    const G=grupos86(V.fal);
    F.push(filaPrevioBit('box-off',G.length===1?'Falta 1 producto':`Faltan ${G.length} productos`,listaPrevioBit(G.map(g=>`${esc(g[0].nombre)} (${esc((ESTADO86_TXT[estado86(g)]||'').toLowerCase())}${V.varios?' · '+g.map(x=>esc(restDe(x.restaurante_id).nombre)).join(', '):''})`)),pestanaPermitida(7)&&modulosDisponibles().includes('pedidos')?'irLista86Bit()':''));
  }
  if(d.averias.length){
    F.push(filaPrevioBit('alert',d.averias.length===1?'1 avería abierta':d.averias.length+' averías abiertas',listaPrevioBit(d.averias.map(n=>esc(n.texto)+(n.cita?' · técnico el '+fechaBit(n.cita,{weekday:'short',day:'numeric',month:'short'}):''))),'verAveriasBit()',!!BIT.verAverias)+(BIT.verAverias?d.averias.map(averiaBit).join(''):''));
  }
  if(!F.length||(F.length===1&&p&&V.cad&&V.fal&&!V.cad.length&&!V.fal.length))F.push(filaPrevioBit('check-circle',V.ve?'Nada caduca pronto ni falta producto':'No falta ningún producto',''));
  const desde=new Date(BIT.turno==='cierre'?d.hoy+'T05:00':sumaDias(d.hoy,-1)+`T${HORA_CIERRE_BIT}:00`);
  const H=[...(V.cadR||[]).map(x=>[x.resuelto_at,`${esc(x.producto)}: caducidad resuelta${x.resuelto_por_nombre?' por '+esc(corto86(x.resuelto_por_nombre)):''}, ${horaES(x.resuelto_at)}${de(x)}`]),
    ...(V.falR||[]).map(x=>[x.resuelto_at,`${esc(x.nombre)}: ${x.resuelto_como==='albaran'?'servido en albarán':'repuesto'+(x.resuelto_por?' por '+esc(corto86(x.resuelto_por)):'')}, ${horaES(x.resuelto_at)}${de(x)}`])]
    .filter(x=>new Date(x[0])>=desde).sort((a,b)=>new Date(b[0])-new Date(a[0]));
  if(H.length)F.push(filaPrevioBit('check-circle','Ya resuelto',H.slice(0,MAX_PREVIO_BIT).map(x=>x[1]).join('<br>')+(H.length>MAX_PREVIO_BIT?'<br>y '+(H.length-MAX_PREVIO_BIT)+' más':'')).replace('bi-fila','bi-fila bi-previo-ok'));
  return `<div class="card bi-lista bi-previo"><h3>${I('clipboard')} Briefing del turno</h3>${F.join('')}
    ${p?`<div class="bi-previo-pie"><button class="btn btn-azul" data-click="leerRelevoBit('${p.id}',this)">${I('check')} Leído</button></div>`:''}</div>`;
}
function pintarTurnoBit(){
  const c=$('bi-turno'),d=BIT.dia;if(!c||!d)return;
  const esHoy=d.fecha===d.hoy,T=d.tareas.filter(t=>t.turno===BIT.turno),hechas=T.filter(t=>t.hecha_at).length;
  const rel=d.relevos.find(r=>r.turno===BIT.turno),p=esHoy?d.pendiente:null;
  const mio=p&&p.fecha===d.fecha&&p.turno===BIT.turno;   // el propio turno no se lee a sí mismo
  c.innerHTML=`<div class="bi-cab"><button class="btn btn-borde btn-sm" aria-label="Día anterior" data-click="diaBit(-1)">${I('chevron-left')}</button>
      <div><h2>${mayus(fechaBit(d.fecha))}</h2><small>${esHoy?'Hoy':'Día anterior'}${personaBit()?' · '+esc(personaBit()):''}</small></div>
      <button class="btn btn-borde btn-sm" aria-label="Día siguiente" ${esHoy?'disabled':''} data-click="diaBit(1)">${I('chevron-right')}</button></div>
    <div class="chips">${Object.entries(TURNOS_BIT).map(([k,t])=>{const L=d.tareas.filter(x=>x.turno===k);return `<button class="chip ${BIT.turno===k?'active':''}" data-click="turnoBit('${k}')">${t}${L.length?' · '+L.filter(x=>x.hecha_at).length+'/'+L.length:''}</button>`}).join('')}</div>
    ${esHoy?htmlPrevioBit(mio?null:p):''}
    ${d.eventos.length?`<div class="card bi-lista"><h3>${I('calendar')} Eventos del día</h3>${d.eventos.map(e=>filaCheckBit('evento',e,e.titulo,TIPOS_EVENTO[e.tipo][0]+(e.hora?' · '+e.hora.slice(0,5):''),I('chevron-right'))).join('')}</div>`:''}
    <div class="card bi-lista"><h3>${I('clipboard')} Tareas de ${TURNOS_BIT[BIT.turno].toLowerCase()} <span class="badge ${T.length&&hechas===T.length?'b-v':''}">${hechas} de ${T.length}</span></h3>
      ${T.map(t=>filaCheckBit('tarea',t,t.texto,detalleTareaBit(t),t.prioridad&&!t.hecha_at?'<span class="badge b-r">Prioridad</span>':'')).join('')||`<p class="muted bi-vacio">No hay tareas en este turno.${gestionBit()?' Ponlas en la pestaña Gerente.':''}</p>`}
      ${gestionBit()&&esHoy?`<button class="btn-link bi-mas" data-click="nuevaTareaBit()">${I('plus')} Añadir una tarea</button>`:''}</div>
    ${esHoy?`<div class="card card-pad bi-anotar"><h3>${I('note')} Anotar en la bitácora</h3>
      <div class="chips">${Object.entries(TIPOS_NOTA).map(([k,t])=>`<button class="chip ${BIT.tipo===k?'active':''}" data-click="tipoBit('${k}')">${t}</button>`).join('')}</div>
      <textarea id="bi-texto" rows="3" maxlength="2000" aria-label="Qué ha pasado" placeholder="Qué ha pasado" data-input="textoBit(this.value)">${esc(BIT.texto)}</textarea>
      ${BIT.tipo==='averia'?'<small class="muted">La avería queda abierta hasta que alguien la marque como resuelta.</small>':''}
      <input type="file" id="bi-foto" accept="image/*" capture="environment" style="display:none" data-change="fotoBit(event)">
      <div class="bi-acc">${BIT.fotoPrev?`<button class="btn btn-borde btn-sm me-foto-ok" data-click="quitarFotoBit()"><img src="${BIT.fotoPrev}" alt=""> Quitar</button>`:`<button class="btn btn-borde btn-sm" data-click="pulsar('bi-foto')">${I('camera')} Foto</button>`}
        <button class="btn btn-azul" style="flex:1" data-click="anotarBit(this)">Anotar</button></div></div>`:''}
    <div class="card card-pad"><h3>${I('list')} Notas del día</h3>${d.notas.map(n=>notaBit(n).replace(/<\/div>$/,(gestionBit()||(esHoy&&n.creado_por===UI.cuenta))?`<button class="btn-link rojo" aria-label="Borrar la nota" data-click="borrarNotaBit('${n.id}')">${I('trash')}</button></div>`:'</div>')).join('')||'<p class="muted">Todavía no hay notas.</p>'}</div>
    ${rel?`<div class="card card-pad bi-cerrado">${I('lock')} <span><b>${rel.cerrado_por===CIERRE_AUTO_BIT?`Turno de ${TURNOS_BIT[rel.turno].toLowerCase()} cerrado automáticamente`:`${TURNOS_BIT[rel.turno]} cerrada por ${esc(corto86(rel.cerrado_por||''))}`}</b> · ${horaES(rel.cerrado_at)}${rel.nota?'<br>'+esc(rel.nota):''}<br><small>${rel.leido_at?'Leído por '+esc(corto86(rel.leido_por||''))+' · '+fechaCorta(rel.leido_at):'El siguiente turno todavía no lo ha leído'}</small></span></div>`
      :d.fecha>=sumaDias(d.hoy,-1)?`<button class="btn btn-borde bi-cerrar" data-click="cerrarTurnoBit()">${I('lock')} Cerrar ${TURNOS_BIT[BIT.turno].toLowerCase()} y pasar el relevo</button>${esHoy?`<p class="muted bi-vacio" style="text-align:center">Si nadie lo cierra, se cierra solo a las ${HORA_AUTO_BIT[BIT.turno]}.</p>`:''}`:''}`;
}
function diaBit(n){const h=BIT.dia?BIT.dia.hoy:hoyBit(),f=sumaDias(BIT.fecha||h,n);BIT.fecha=f>=h?null:f;cargarTurnoBit()}
async function marcarBit(tipo,id,si,b){
  if(b)b.disabled=true;
  const{data,error}=await sb.rpc('bitacora_marcar',{p_tipo:tipo,p_id:id,p_hecha:si,p_persona:personaBit()});
  if(error){if(b)b.disabled=false;return errorBit(error)}
  const D=BIT.dia||{tareas:[],eventos:[]};
  [...D.tareas,...D.eventos,...BIT.eventos,...BIT.tareasEv,...BIT.tareasMes].filter(x=>x.id===id).forEach(x=>Object.assign(x,data));
  if($('hoja')&&BIT.verEvento)verEventoBit(BIT.verEvento);
  if(BIT.sub==='turno')pintarTurnoBit();else if(BIT.sub==='mes')pintarMesBit();
}
async function leerRelevoBit(id,b){
  b.disabled=true;const{error}=await sb.rpc('bitacora_leer',{p_relevo:id,p_persona:personaBit()});
  if(error){b.disabled=false;return errorBit(error)}
  toast(I('check')+' Relevo leído');cargarTurnoBit();
}
async function fotoBit(ev){
  const f=ev.target.files[0];ev.target.value='';if(!f)return;
  try{BIT.foto=await reducirImagen(f,1280);BIT.fotoPrev=URL.createObjectURL(BIT.foto);pintarTurnoBit()}catch(e){toast(e.message||'No se pudo leer la foto',true)}
}
async function anotarBit(b){
  const texto=BIT.texto.trim();if(!texto)return toast('Escribe qué ha pasado',true);
  b.disabled=true;
  try{
    const n={restaurante_id:idBit(),fecha:BIT.dia.hoy,turno:BIT.turno,tipo:BIT.tipo,texto,persona:personaBit()};
    if(BIT.foto){
      const ruta=idBit()+'/bitacora-'+nuevoId()+'.jpg',up=await sb.storage.from('mermas').upload(ruta,BIT.foto,{contentType:'image/jpeg'});
      if(up.error)throw up.error;n.foto_url=sb.storage.from('mermas').getPublicUrl(ruta).data.publicUrl;
    }
    const{error}=await sb.from('bitacora_notas').insert(n);if(error)throw error;
    BIT.texto='';BIT.foto=null;BIT.fotoPrev=null;toast(I('check')+' Anotado');cargarTurnoBit();
  }catch(e){b.disabled=false;errorBit(e)}   // lo escrito sigue en pantalla
}
async function borrarNotaBit(id){
  if(!await confirmar('¿Borrar esta nota de la bitácora?','Borrar',true))return;
  const{error}=await sb.from('bitacora_notas').delete().eq('id',id);if(error)return errorBit(error);cargarTurnoBit();
}
async function resolverAveriaBit(id){
  const t=await pedirTexto('¿Cómo se ha resuelto? (opcional)','');if(t===null)return;
  const{error}=await sb.rpc('bitacora_averia',{p_id:id,p_resuelta:true,p_persona:personaBit(),p_nota:t});
  if(error)return errorBit(error);toast(I('check')+' Avería resuelta');cargarTurnoBit();
}
async function citaAveriaBit(id){
  const n=BIT.dia.averias.find(x=>x.id===id);
  const v=await dialogo({html:`<b>¿Qué día viene el técnico?</b><div class="cad-form"><label class="full">Fecha<input type="date" id="bi-cita" value="${n&&n.cita||BIT.dia.hoy}"></label></div>`,botones:[{texto:'Cancelar',valor:null},{texto:'Guardar',valor:'ok',clase:'btn-azul'}]});
  if(!v)return;
  const{error}=await sb.rpc('bitacora_averia',{p_id:id,p_resuelta:false,p_cita:$('bi-cita').value||null});if(error)return errorBit(error);cargarTurnoBit();
}
async function cerrarTurnoBit(){
  const d=BIT.dia,F=d.tareas.filter(t=>t.turno===BIT.turno&&!t.hecha_at);
  const v=await dialogo({html:`<b>Cerrar ${TURNOS_BIT[BIT.turno].toLowerCase()}</b>${F.length?`<p class="rojo" style="margin-top:8px">Queda${F.length>1?'n':''} ${F.length} sin hacer: ${F.map(t=>esc(t.texto)).join(', ')}.</p>`:'<p style="margin-top:8px">Todas las tareas están hechas.</p>'}
    <div class="cad-form"><label class="full">Mensaje para el siguiente turno (opcional)<textarea id="bi-relevo-nota" rows="3" maxlength="1000"></textarea></label></div>`,botones:[{texto:'Cancelar',valor:null},{texto:'Cerrar turno',valor:'ok',clase:'btn-azul'}]});
  if(!v)return;
  const{error}=await sb.rpc('bitacora_cerrar_turno',{p_restaurante:idBit(),p_fecha:d.fecha,p_turno:BIT.turno,p_persona:personaBit(),p_nota:$('bi-relevo-nota').value});
  if(error)return errorBit(error);
  toast(I('lock')+' Turno cerrado. El siguiente verá el relevo');cargarTurnoBit();
}

// ---------- Mes: calendario de eventos ----------
async function cargarMesBit(){
  const n=++bitCarga;BIT.mes=BIT.mes||hoyBit().slice(0,7);BIT.sel=BIT.sel||hoyBit();
  const[a,m]=BIT.mes.split('-').map(Number),desde=BIT.mes+'-01',hasta=isoDe(new Date(a,m,0,12));
  const ids=BIT.todos?BIT.locales.map(l=>l.id):[idBit()];
  try{
    const E=await cargarTodasLasFilas(()=>sb.from('bitacora_eventos').select('*').in('restaurante_id',ids).gte('fecha',desde).lte('fecha',hasta).order('fecha').order('hora').order('id'));
    const ev=E.map(e=>e.id),T=[];
    for(let i=0;i<ev.length;i+=100)T.push(...await cargarTodasLasFilas(()=>sb.from('bitacora_tareas').select('*').in('evento_id',ev.slice(i,i+100)).eq('quitada',false).order('fecha').order('creado').order('id')));
    // bitacora_dia crea las predeterminadas de hoy y de los últimos días si nadie había abierto ese local
    const mal=(await Promise.all(ids.map(id=>sb.rpc('bitacora_dia',{p_restaurante:id})))).find(x=>x.error);if(mal)throw mal.error;
    const[M,F,P]=await Promise.all([cargarTodasLasFilas(()=>sb.from('bitacora_tareas').select('*').in('restaurante_id',ids).eq('quitada',false).gte('fecha',desde).lte('fecha',hasta).order('fecha').order('orden').order('id')),futurasBit(ids),cargarTodasLasFilas(()=>sb.from('bitacora_plantillas').select('*').in('restaurante_id',ids).eq('activo',true).order('orden').order('id'))]);
    if(n!==bitCarga)return;
    BIT.eventos=E;BIT.tareasEv=T;BIT.tareasMes=M;Object.assign(BIT.seg,{futuras:F,plantillas:P});
  }catch(e){if(n===bitCarga)$('bi-mes').innerHTML=`<div class="empty">${esRed(e)?'Sin conexión. La bitácora necesita internet.':esc(e.message||e)}</div>`;return}
  pintarMesBit();
}
function pasosBit(e){const T=BIT.tareasEv.filter(t=>t.evento_id===e.id);return T.length?T.filter(t=>t.hecha_at).length+' de '+T.length+' tareas':''}
function pintarMesBit(){
  const c=$('bi-mes');if(!c)return;
  const[a,m]=BIT.mes.split('-').map(Number),hueco=(new Date(a,m-1,1).getDay()+6)%7,nd=new Date(a,m,0).getDate(),hoy=hoyBit(),E=BIT.eventos;
  const rest=e=>BIT.todos?' · '+esc(nombreLocalBit(e.restaurante_id)):'';
  const celda=d=>{const f=BIT.mes+'-'+String(d).padStart(2,'0'),L=E.filter(e=>e.fecha===f),TT=BIT.tareasMes.filter(t=>t.fecha===f&&!t.plantilla_id),hechas=TT.every(t=>t.hecha_at);
    return `<button class="bi-dia${f===BIT.sel?' sel':''}${f===hoy?' hoy':''}" data-click="selDiaBit('${f}')" aria-label="${fechaBit(f)}, ${L.length} ${L.length===1?'evento':'eventos'}, ${TT.length} ${TT.length===1?'tarea':'tareas'}"><span>${d}</span>
      <span class="bi-puntos">${L.slice(0,4).map(e=>`<i style="background:${e.hecha_at?'var(--verde)':TIPOS_EVENTO[e.tipo][1]}"></i>`).join('')}${TT.length?`<b class="bi-num${hechas?' hecha':''}">${TT.length}</b>`:''}</span></button>`};
  const S=E.filter(e=>e.fecha===BIT.sel),prox=E.filter(e=>e.fecha>=hoy&&!e.hecha_at&&e.fecha!==BIT.sel).slice(0,5);
  const fila=e=>filaCheckBit('evento',e,e.titulo,TIPOS_EVENTO[e.tipo][0]+(e.hora?' · '+e.hora.slice(0,5):'')+(pasosBit(e)?' · '+pasosBit(e):'')+rest(e),`<i class="bi-punto" style="background:${TIPOS_EVENTO[e.tipo][1]}"></i>`);
  c.innerHTML=`<div class="bi-cab"><button class="btn btn-borde btn-sm" aria-label="Mes anterior" data-click="mesBit(-1)">${I('chevron-left')}</button>
      <div><h2>${mayus(new Date(a,m-1,1).toLocaleDateString('es-ES',{month:'long',year:'numeric'}))}</h2><small>${E.length?E.filter(e=>e.hecha_at).length+' de '+E.length+' eventos hechos':'Sin eventos'}</small></div>
      <button class="btn btn-borde btn-sm" aria-label="Mes siguiente" data-click="mesBit(1)">${I('chevron-right')}</button></div>
    ${BIT.locales.length>1?`<div class="chips"><button class="chip ${!BIT.todos?'active':''}" data-click="todosMesBit(false)">${esc(nombreLocalBit(idBit()))}</button><button class="chip ${BIT.todos?'active':''}" data-click="todosMesBit(true)">Todos mis locales</button></div>`:''}
    <div class="bi-mes-dos"><div class="card bi-cal"><div class="bi-sem">${DIAS_BIT.map(x=>`<span>${x}</span>`).join('')}</div><div class="bi-dias">${'<span></span>'.repeat(hueco)}${Array.from({length:nd},(_,i)=>celda(i+1)).join('')}</div>
      <div class="bi-ley">${Object.values(TIPOS_EVENTO).map(([t,col])=>`<span><i style="background:${col}"></i>${t}</span>`).join('')}<span><b class="bi-num">2</b>Tareas puestas</span><span><i style="background:var(--verde)"></i>Hecho</span></div></div>
    ${htmlDiaMesBit(S.map(fila).join(''))}</div>
    ${prox.length?`<div class="card bi-lista"><h3>Lo que viene</h3>${prox.map(e=>`<div class="bi-fila"><button class="bi-txt" data-click="verEventoBit('${e.id}')"><b>${esc(e.titulo)}</b><small>${mayus(fechaBit(e.fecha,{weekday:'short',day:'numeric'}))}${e.hora?' · '+e.hora.slice(0,5):''}${pasosBit(e)?' · '+pasosBit(e):''}${rest(e)}</small></button><i class="bi-punto" style="background:${TIPOS_EVENTO[e.tipo][1]}"></i></div>`).join('')}</div>`:''}
    ${htmlProximasBit()}`;
}
// El día tocado: eventos, tareas programadas y predeterminadas. Hasta hoy son las que salieron, con quién las hizo; las de después, las que saldrán
function htmlDiaMesBit(eventos){
  const f=BIT.sel,hoy=hoyBit(),futuro=f>hoy,T=BIT.tareasMes.filter(t=>t.fecha===f),g=gestionBit(),todos=BIT.todos;
  const turnos=(a,b)=>(a.turno>b.turno)-(a.turno<b.turno),prog=T.filter(t=>!t.plantilla_id).sort(turnos),iso=(new Date(f+'T12:00').getDay()+6)%7+1;
  const pred=(futuro?BIT.seg.plantillas.filter(p=>!p.dias||p.dias.includes(iso)):T.filter(t=>t.plantilla_id)).slice().sort(turnos);
  const V=futuro?[]:T,h=V.filter(t=>t.hecha_at).length;
  const linea=t=>{
    const d=TURNOS_BIT[t.turno]+(t.persona?' · Para '+esc(t.persona):'')+(t.evento_id?' · De un evento':'');
    if(!futuro)return filaCheckBit('tarea',t,t.texto,d+(f<hoy?' · Sin hacer':'')+deLocalBit(t,todos),t.hecha_at?`<small class="muted">${TURNOS_BIT[t.turno]}${deLocalBit(t,todos)}</small>`:t.prioridad?'<span class="badge b-r">Prioridad</span>':'');
    return `<div class="bi-fila${t.hecha_at?' hecha':''}"><span class="bi-txt"><b>${esc(t.texto)}</b><small>${d}${t.hecha_at?' · Ya hecha':''}${deLocalBit(t,todos)}</small></span>${t.prioridad&&!t.hecha_at?'<span class="badge b-r">Prioridad</span>':''}</div>`};
  const bloque=(titulo,filas)=>filas?`<h4 class="bi-sub">${titulo}</h4>${filas}`:'';
  return `<div class="card bi-lista" id="bi-dia-sel"><h3>${mayus(fechaBit(f))}${V.length?` <span class="badge ${h===V.length?'b-v':''}">${h} de ${V.length} hechas</span>`:''}</h3>
      ${bloque('Eventos',eventos)}${bloque('Tareas programadas',prog.map(linea).join(''))}${bloque('Predeterminadas',pred.map(linea).join(''))}
      ${eventos||prog.length||pred.length?'':`<p class="muted bi-vacio">${f<hoy?'No hay nada guardado de este día.':'Nada previsto este día.'}</p>`}
      ${g&&f>=hoy?`<button class="btn-link bi-mas" data-click="nuevaTareaBit(null,'${f}')">${I('plus')} Añadir una tarea</button>`:''}
      ${g?`<button class="btn-link bi-mas" data-click="editarEventoBit()">${I('plus')} Añadir un evento</button>`:''}</div>`;
}
function mesBit(n){const[a,m]=BIT.mes.split('-').map(Number);BIT.mes=isoDe(new Date(a,m-1+n,1,12)).slice(0,7);BIT.sel=BIT.mes===hoyBit().slice(0,7)?hoyBit():BIT.mes+'-01';cargarMesBit()}
// Ficha del evento: sus tareas las crea el gerente, cuando quiera
async function verEventoBit(id){
  let e=BIT.eventos.find(x=>x.id===id)||((BIT.dia||{}).eventos||[]).find(x=>x.id===id);if(!e)return;
  BIT.verEvento=id;
  const{data,error}=await sb.from('bitacora_tareas').select('*').eq('evento_id',id).eq('quitada',false).order('fecha').order('creado');
  if(error)return errorBit(error);
  BIT.tareasEv=[...BIT.tareasEv.filter(t=>t.evento_id!==id),...(data||[])];
  const g=gestionBit();
  abrirHoja(`<div class="hoja-cab"><span class="hoja-quien"><b style="font-size:18px">${esc(e.titulo)}</b><small>${TIPOS_EVENTO[e.tipo][0]} · ${fechaBit(e.fecha)}${e.hora?' · '+e.hora.slice(0,5):''}${BIT.todos?' · '+esc(nombreLocalBit(e.restaurante_id)):''}</small></span>
      <button class="btn-link" data-click="cerrarHoja()">Cerrar</button></div>
    ${e.nota?`<p style="padding:0 4px 10px">${esc(e.nota)}</p>`:''}
    <button class="btn ${e.hecha_at?'btn-verde':'btn-azul'}" style="width:100%" data-click="marcarBit('evento','${e.id}',${!e.hecha_at},this)">${I('check')} ${e.hecha_at?'Hecho por '+esc(corto86(e.hecha_por||'')):'Marcar como hecho'}</button>
    ${e.tipo==='inventario'&&e.ubicacion_id&&!e.hecha_at?'<p class="muted" style="margin-top:8px">Se marca solo al cerrar ese inventario.</p>':''}
    <div class="card bi-lista" style="margin-top:14px"><h3>Tareas de este evento</h3>
      ${(data||[]).map(t=>filaCheckBit('tarea',t,t.texto,TURNOS_BIT[t.turno]+' del '+fechaBit(t.fecha,{weekday:'short',day:'numeric',month:'short'})+(t.persona?' · Para '+esc(t.persona):''),g?`<button class="btn-link rojo" aria-label="Quitar la tarea" data-click="quitarTareaBit('${t.id}')">${I('trash')}</button>`:'')).join('')||`<p class="muted bi-vacio">${g?'Todavía no hay tareas. Crea las que quieras.':'El gerente todavía no ha puesto tareas.'}</p>`}
      ${g?`<button class="btn-link bi-mas" data-click="nuevaTareaBit('${e.id}')">${I('plus')} Añadir tarea</button>`:''}</div>
    ${g?`<div class="bi-acc" style="margin-top:14px"><button class="btn btn-borde btn-sm" data-click="editarEventoBit('${e.id}')">${I('pencil')} Editar evento</button><button class="btn-link rojo" data-click="borrarEventoBit('${e.id}')">${I('trash')} Borrar</button></div>`:''}`);
}
async function editarEventoBit(id){
  const e=id?(BIT.eventos.find(x=>x.id===id)||((BIT.dia||{}).eventos||[]).find(x=>x.id===id)):null,rid=e?e.restaurante_id:idBit(),alm=(BIT.locales.find(l=>l.id===rid)||{}).tipo==='almacen';
  cerrarHoja();
  let U=[];
  if((UI.P||{}).inventarios||(UI.P||{}).catalogo){
    // Restaurante: sus ubicaciones. Almacén: lo que cuenta de cada restaurante
    let q=sb.from('ubicaciones').select('id,nombre,restaurante_id,del_almacen').eq('activo',true).eq('del_almacen',alm).order('orden');if(!alm)q=q.eq('restaurante_id',rid);
    const data=((await q).data||[]).map(u=>alm?{...u,nombre:restDe(u.restaurante_id).nombre}:u),ids=data.map(u=>u.id),A=ids.length?await cargarTodasLasFilas(()=>sb.from('ubicacion_articulos').select('id,ubicacion_id,area').in('ubicacion_id',ids).order('orden').order('id')).catch(()=>[]):[];
    U=data.map(u=>({...u,areas:[...new Set(A.filter(x=>x.ubicacion_id===u.id).map(x=>x.area))]}));
  }
  const op=(v,t,s)=>`<option value="${esc(v)}" ${s?'selected':''}>${esc(t)}</option>`;
  const v=await dialogo({html:`<b>${e?'Editar evento':'Nuevo evento'}</b><div class="cad-form">
      <label class="full">Qué es<input id="be-tit" maxlength="200" value="${esc(e?e.titulo:'')}" placeholder="p. ej. Auditoría de higiene"></label>
      <label>Tipo<select id="be-tipo" data-change="tipoEventoBit(this.value)">${Object.entries(TIPOS_EVENTO).map(([k,[t]])=>op(k,t,e?e.tipo===k:k==='auditoria')).join('')}</select></label>
      <label>Fecha<input type="date" id="be-fecha" value="${e?e.fecha:BIT.sel||hoyBit()}"></label>
      <label>Hora (opcional)<input type="time" id="be-hora" value="${e&&e.hora?e.hora.slice(0,5):''}"></label>
      ${e?'':`<label>Se repite<select id="be-rep">${op('','No se repite',true)}${op('s','Cada semana (3 meses)')}${op('m','Cada mes (6 meses)')}</select></label>`}
      <label class="full" id="be-inv" style="${e&&e.tipo==='inventario'?'':'display:none'}">${U.length?`Se marca solo al cerrar este inventario<select id="be-ubi">${op('','No, lo marcamos a mano',!e||!e.ubicacion_id)}${U.map(u=>op(u.id+'|',u.nombre+' · completo',e&&e.ubicacion_id===u.id&&!e.area)+u.areas.map(x=>op(u.id+'|'+x,u.nombre+' · '+x,e&&e.ubicacion_id===u.id&&e.area===x)).join('')).join('')}</select>`:''}</label>
      <label class="full">Nota (opcional)<textarea id="be-nota" rows="2" maxlength="1000">${esc(e?e.nota||'':'')}</textarea></label></div>
      ${e?'':htmlLocalesBit(gestionablesBit(),rid)}
      ${e?'':'<p class="muted" style="margin-top:8px">Las tareas las añades después, tocando el evento.</p>'}`,
    botones:[{texto:'Cancelar',valor:null},{texto:e?'Guardar':'Crear evento',valor:'ok',clase:'btn-azul'}]});
  if(!v)return;
  const titulo=$('be-tit').value.trim(),fecha=$('be-fecha').value;if(!titulo||!fecha)return toast('Pon qué es y la fecha',true);
  const tipo=$('be-tipo').value,[ub,ar]=(tipo==='inventario'&&$('be-ubi')?$('be-ubi').value:'').split('|');
  const x={titulo,tipo,fecha,hora:$('be-hora').value||null,nota:$('be-nota').value.trim()||null};
  if(tipo!=='inventario'||U.length)Object.assign(x,{ubicacion_id:ub||null,area:ar||null});
  let r;
  if(e){
    const a=await alcanceBit('bitacora_eventos',e,'cambias');if(!a)return;
    r=await sb.from('bitacora_eventos').update(x).eq('id',e.id);
    if(!r.error&&a==='grupo'){const{ubicacion_id,area,...comun}=x;r=await sb.from('bitacora_eventos').update(comun).eq('grupo',e.grupo).eq('fecha',e.fecha).neq('id',e.id)}
  }
  else{
    const locales=leerLocalesBit(rid);if(!locales.length)return toast('Elige al menos un local',true);
    const rep=$('be-rep').value,grupo=locales.length>1?nuevoId():null,F=[fecha];
    if(rep==='s')for(let i=1;i<13;i++)F.push(sumaDias(fecha,7*i));
    if(rep==='m'){const[a,m,d]=fecha.split('-').map(Number);for(let i=1;i<6;i++)F.push(isoDe(new Date(a,m-1+i,Math.min(d,new Date(a,m+i,0).getDate()),12)))}
    // En los demás restaurantes, el inventario se enlaza con la ubicación que se llama igual
    const otras={},u0=U.find(u=>u.id===x.ubicacion_id);
    if(u0&&!alm&&locales.length>1){const{data}=await sb.from('ubicaciones').select('id,nombre,restaurante_id').in('restaurante_id',locales).eq('activo',true).eq('del_almacen',false);(data||[]).filter(u=>norm(u.nombre)===norm(u0.nombre)).forEach(u=>otras[u.restaurante_id]=u.id)}
    r=await sb.from('bitacora_eventos').insert(locales.flatMap(l=>{const serie=rep?nuevoId():null,ub=l===rid?x.ubicacion_id||null:otras[l]||null;return F.map(f=>({...x,ubicacion_id:ub,area:ub?x.area||null:null,fecha:f,restaurante_id:l,serie,grupo}))}));
  }
  if(r.error)return errorBit(r.error);
  toast(e?'Evento guardado':I('calendar')+' Evento creado');BIT.mes=fecha.slice(0,7);BIT.sel=fecha;cargarBitacora();
}
async function borrarEventoBit(id){
  const e=BIT.eventos.find(x=>x.id===id)||((BIT.dia||{}).eventos||[]).find(x=>x.id===id);if(!e)return;cerrarHoja();
  const v=await dialogo({html:`<b>¿Borrar «${esc(e.titulo)}»?</b><p class="muted" style="margin-top:8px">Se borran también las tareas de ese evento.</p>`,
    botones:[{texto:'Cancelar',valor:null},...(e.serie?[{texto:'Este y los siguientes',valor:'serie',clase:'btn-borde'}]:[]),{texto:e.serie?'Solo este':'Borrar',valor:'uno',clase:'btn-rojo'}]});
  if(!v)return;
  const a=await alcanceBit('bitacora_eventos',e,'borras');if(!a)return;
  let q=sb.from('bitacora_eventos').delete();
  if(a==='grupo'){q=q.eq('grupo',e.grupo);q=v==='serie'?q.gte('fecha',e.fecha):q.eq('fecha',e.fecha)}
  else q=v==='serie'?q.eq('serie',e.serie).gte('fecha',e.fecha):q.eq('id',id);
  const{error}=await q;if(error)return errorBit(error);toast('Evento borrado');cargarBitacora();
}

// ---------- Seguimiento: tareas próximas (en Mes) y cumplimiento (en Gerente) ----------
const PERIODOS_BIT={d7:'7 días',mes:'Este mes',ant:'Mes pasado',d90:'3 meses'};
function rangoBit(k){
  const hoy=hoyBit(),[a,m]=hoy.split('-').map(Number);
  if(k==='mes')return [hoy.slice(0,7)+'-01',hoy];
  if(k==='ant')return [isoDe(new Date(a,m-2,1,12)),isoDe(new Date(a,m-1,0,12))];
  return [sumaDias(hoy,1-Number(k.slice(1))),hoy];
}
// Tareas puestas desde mañana en adelante
function futurasBit(ids){return cargarTodasLasFilas(()=>sb.from('bitacora_tareas').select('*').in('restaurante_id',ids).eq('quitada',false).gt('fecha',hoyBit()).order('fecha').order('turno').order('id'))}
async function cargarCumplimientoBit(){
  const g=BIT.seg,ids=g.todos?gestionablesBit().map(l=>l.id):[idBit()],[desde,hasta]=rangoBit(g.periodo);
  // bitacora_dia crea las predeterminadas de los últimos días si nadie había abierto ese local
  const G=await Promise.all(ids.map(id=>sb.rpc('bitacora_dia',{p_restaurante:id}))),mal=G.find(x=>x.error);if(mal)throw mal.error;
  const[tareas,futuras]=await Promise.all([
    cargarTodasLasFilas(()=>sb.from('bitacora_tareas').select('*').in('restaurante_id',ids).eq('quitada',false).gte('fecha',desde).lte('fecha',hasta).order('fecha').order('id')),futurasBit(ids)]);
  return {tareas,futuras};
}
function deLocalBit(x,todos){return todos?' · '+esc(nombreLocalBit(x.restaurante_id)):''}
// Lo de hoy sin hacer todavía no cuenta: el turno sigue abierto
function cuentaBit(L){
  const V=L.filter(t=>t.hecha_at||t.fecha<hoyBit()),h=V.filter(t=>t.hecha_at);
  return {n:V.length,h:h.length,p:V.length?Math.round(h.length*100/V.length):null,tarde:h.filter(t=>isoDe(new Date(Date.parse(t.hecha_at)-5*36e5))>t.fecha).length};
}
function barraBit(titulo,c){return `<div class="bi-cump"><span><b>${esc(titulo)}</b><span>${c.n?`${c.p} % · ${c.h} de ${c.n}`:'Sin tareas'}</span></span><div class="bi-barra"><i style="width:${c.p||0}%"></i></div></div>`}
// Por persona: las puestas a su nombre (de ahí sale el %) y las que ha marcado ella, fueran de quien fueran
function porPersonaBit(T){
  const M=new Map(),de=(nombre,t)=>{const k=norm(nombre)+'|'+t.restaurante_id;if(!M.has(k))M.set(k,{k,nombre,restaurante_id:t.restaurante_id,suyas:[],marco:0});return M.get(k)};
  T.forEach(t=>{if((t.persona||'').trim())de(t.persona.trim(),t).suyas.push(t);if(t.hecha_at&&t.hecha_por)de(corto86(t.hecha_por),t).marco++});
  return [...M.values()].map(x=>({...x,c:cuentaBit(x.suyas)})).sort((a,b)=>b.c.n-a.c.n||b.marco-a.marco||a.nombre.localeCompare(b.nombre));
}
function htmlProximasBit(){
  const g=BIT.seg,hoy=hoyBit(),yo=personaBit(),nombres=new Map();
  g.futuras.forEach(t=>{const p=(t.persona||'').trim();if(p&&!nombres.has(norm(p)))nombres.set(norm(p),p)});
  if(yo)nombres.delete(norm(yo));
  if(g.quien&&g.quien!==norm(yo||'')&&!nombres.has(g.quien))g.quien='';
  const L=g.futuras.filter(t=>!g.quien||norm(t.persona)===g.quien);
  const quien=[['','Todas'],...(yo?[[norm(yo),'Para mí']]:[]),...nombres];
  // Los 7 días siguientes enseñan también las predeterminadas; más allá, solo los días con algo puesto
  const dias=[...new Set([...(g.quien?[]:Array.from({length:7},(_,i)=>sumaDias(hoy,i+1))),...L.map(t=>t.fecha)])].sort();
  const dia=f=>{
    const D=L.filter(t=>t.fecha===f),iso=(new Date(f+'T12:00').getDay()+6)%7+1;
    const P=g.quien||f>sumaDias(hoy,7)?[]:g.plantillas.filter(p=>!p.dias||p.dias.includes(iso));
    if(!D.length&&!P.length)return '';
    return `<div class="card bi-lista"><h3>${f===sumaDias(hoy,1)?'Mañana, '+fechaBit(f):mayus(fechaBit(f))}${D.length?` <span class="badge">${D.length}</span>`:''}</h3>
      ${D.map(t=>`<div class="bi-fila${t.hecha_at?' hecha':''}"><span class="bi-txt"><b>${esc(t.texto)}</b><small>${TURNOS_BIT[t.turno]} · ${t.persona?'Para '+esc(t.persona):'Todo el turno'}${t.evento_id?' · De un evento':''}${t.hecha_at?' · Ya hecha':''}${deLocalBit(t,BIT.todos)}</small></span>${t.prioridad&&!t.hecha_at?'<span class="badge b-r">Prioridad</span>':''}
        ${(BIT.locales.find(l=>l.id===t.restaurante_id)||{}).gestion?`<button class="btn-link rojo" aria-label="Quitar la tarea ${esc(t.texto)}" data-click="quitarTareaBit('${t.id}')">${I('trash')}</button>`:''}</div>`).join('')}
      ${P.length?`<details class="bi-pred"><summary>${P.length} ${P.length===1?'predeterminada':'predeterminadas'}</summary>${P.map(p=>`<p>${esc(p.texto)}<small>${TURNOS_BIT[p.turno]}${deLocalBit(p,BIT.todos)}</small></p>`).join('')}</details>`:''}</div>`};
  return `<h3 class="sec-t">Tareas próximas</h3>${quien.length>1?`<div class="chips">${quien.map(([k,t])=>`<button class="chip ${g.quien===k?'active':''}" data-q="${esc(k)}" data-click="segQuienBit(this.dataset.q)">${esc(t)}</button>`).join('')}</div>`:''}
    ${dias.map(dia).join('')||`<div class="empty">${g.quien?'No hay tareas próximas para esta persona.':'No hay tareas puestas para los próximos días.'}</div>`}
    ${gestionBit()?`<button class="btn btn-borde" style="width:100%;justify-content:center" data-click="nuevaTareaBit()">${I('plus')} Añadir una tarea</button>`:''}`;
}
function htmlCumplimientoBit(){
  const g=BIT.seg,T=g.tareas,c=cuentaBit(T);
  const P=porPersonaBit(T),falla=new Map();
  T.filter(t=>t.fecha<hoyBit()).forEach(t=>{const k=norm(t.texto),x=falla.get(k)||{texto:t.texto,n:0,no:0};x.n++;if(!t.hecha_at)x.no++;falla.set(k,x)});
  const F=[...falla.values()].filter(x=>x.no).sort((a,b)=>b.no-a.no||b.no/b.n-a.no/a.n).slice(0,5);
  return `<h3 class="sec-t">Cumplimiento</h3>
    ${gestionablesBit().length>1?`<div class="chips"><button class="chip ${!g.todos?'active':''}" data-click="segTodosBit(false)">${esc(nombreLocalBit(idBit()))}</button><button class="chip ${g.todos?'active':''}" data-click="segTodosBit(true)">Todos mis locales</button></div>`:''}
    <div class="chips">${Object.entries(PERIODOS_BIT).map(([k,t])=>`<button class="chip ${g.periodo===k?'active':''}" data-click="segPeriodoBit('${k}')">${t}</button>`).join('')}</div>
    <div class="card card-pad"><h3>General</h3>
      <div class="bi-gran"><b>${c.n?c.p+' %':'–'}</b><span>${c.n?`${c.h} de ${c.n} tareas hechas${c.tarde?`<br>${c.tarde} ${c.tarde===1?'se hizo':'se hicieron'} después de su día`:''}`:'Sin tareas en este periodo'}</span></div>
      ${Object.entries(TURNOS_BIT).map(([k,t])=>barraBit(t,cuentaBit(T.filter(x=>x.turno===k)))).join('')}
      <p class="muted bi-pie">Lo de hoy cuenta cuando se marca o al acabar el día.</p></div>
    ${g.todos?`<div class="card card-pad"><h3>Por local</h3>${gestionablesBit().map(l=>barraBit(l.nombre,cuentaBit(T.filter(t=>t.restaurante_id===l.id)))).join('')}</div>`:''}
    <div class="card bi-lista"><h3>${I('users')} Por persona</h3>
      ${P.map(x=>`<button class="bi-fila bi-per" data-k="${esc(x.k)}" data-click="verPersonaBit(this.dataset.k)"><span class="bi-txt"><b>${esc(x.nombre)}</b><small>${x.c.n?`${x.c.h} de ${x.c.n} a su nombre`:'Ninguna a su nombre'} · marcó ${x.marco}${deLocalBit(x,g.todos)}</small>${x.c.n?`<span class="bi-barra"><i style="width:${x.c.p}%"></i></span>`:''}</span><b class="bi-per-n">${x.c.n?x.c.p+' %':'–'}</b>${I('chevron-right')}</button>`).join('')
        ||`<p class="muted bi-vacio">Todavía no hay tareas con nombre en este periodo.</p>`}</div>
    ${F.length?`<div class="card bi-lista"><h3>${I('alert')} Lo que más se queda sin hacer</h3>${F.map(x=>`<div class="bi-fila"><span class="bi-txt"><b>${esc(x.texto)}</b></span><span class="badge b-r">${x.no} de ${x.n}</span></div>`).join('')}</div>`:''}`;
}
// Ficha de una persona: lo que dejó sin hacer y lo que tiene por delante
function verPersonaBit(k){
  const g=BIT.seg,x=porPersonaBit(g.tareas).find(y=>y.k===k);if(!x)return;
  const hoy=hoyBit(),no=x.suyas.filter(t=>!t.hecha_at&&t.fecha<hoy).reverse(),v=[...x.suyas.filter(t=>!t.hecha_at&&t.fecha===hoy),...g.futuras.filter(t=>!t.hecha_at&&t.restaurante_id===x.restaurante_id&&norm(t.persona)===norm(x.nombre))];
  const lista=(titulo,L,vacio)=>`<div class="card bi-lista" style="margin-top:14px"><h3>${titulo}${L.length?` <span class="badge">${L.length}</span>`:''}</h3>${L.map(t=>`<div class="bi-fila"><span class="bi-txt"><b>${esc(t.texto)}</b><small>${TURNOS_BIT[t.turno]} · ${t.fecha===hoy?'hoy':fechaBit(t.fecha,{weekday:'short',day:'numeric',month:'short'})}</small></span></div>`).join('')||`<p class="muted bi-vacio">${vacio}</p>`}</div>`;
  abrirHoja(`<div class="hoja-cab"><span class="hoja-quien"><b style="font-size:18px">${esc(x.nombre)}</b><small>${esc(nombreLocalBit(x.restaurante_id))} · ${PERIODOS_BIT[g.periodo]}</small></span><button class="btn-link" data-click="cerrarHoja()">Cerrar</button></div>
    <div class="bi-gran"><b>${x.c.n?x.c.p+' %':'–'}</b><span>${x.c.n?`${x.c.h} de ${x.c.n} tareas a su nombre`:'Ninguna tarea a su nombre'}<br>Marcó ${x.marco} en total</span></div>
    ${lista('Sin hacer',no,'Nada pendiente en este periodo.')}${lista('Próximas',v,'Nada puesto a su nombre.')}`);
}

// ---------- Gerente ----------
async function nuevaTareaBit(eventoId,dia){
  const e=eventoId?(BIT.eventos.find(x=>x.id===eventoId)||((BIT.dia||{}).eventos||[]).find(x=>x.id===eventoId)):null,hoy=hoyBit(),rid=e?e.restaurante_id:idBit();
  // Tarea de un evento que está en varios locales: se puede poner en el mismo evento de los otros
  const ev={};let L=gestionablesBit();
  if(e){ev[rid]=e.id;if(e.grupo){const{data}=await sb.from('bitacora_eventos').select('id,restaurante_id').eq('grupo',e.grupo).eq('fecha',e.fecha);(data||[]).forEach(y=>ev[y.restaurante_id]=y.id)}L=L.filter(l=>ev[l.id])}
  const v=await dialogo({html:`<b>Nueva tarea</b>${e?`<p class="muted">Para «${esc(e.titulo)}», el ${fechaBit(e.fecha,{day:'numeric',month:'long'})}</p>`:''}<div class="cad-form">
      <label class="full">Qué hay que hacer<input id="bt-texto" maxlength="200"></label>
      <label>Turno<select id="bt-turno">${Object.entries(TURNOS_BIT).map(([k,t])=>`<option value="${k}" ${BIT.turno===k?'selected':''}>${t}</option>`).join('')}</select></label>
      <label>Día<input type="date" id="bt-fecha" min="${hoy}" value="${dia||hoy}"></label>
      <label class="full">Para quién (opcional)<input id="bt-persona" maxlength="40" placeholder="Todo el turno" list="bt-personas" autocomplete="off"><datalist id="bt-personas">${(vistaAlmacen()||rid!==R.id?[]:personasDispositivo()).map(x=>`<option value="${esc(x)}"></option>`).join('')}</datalist></label></div>
      <label class="dlg-check"><input type="checkbox" id="bt-prio"> Prioridad</label>${htmlLocalesBit(L,rid)}`,
    botones:[{texto:'Cancelar',valor:null},{texto:'Poner tarea',valor:'ok',clase:'btn-azul'}]});
  if(!v)return;
  const texto=$('bt-texto').value.trim(),fecha=$('bt-fecha').value;if(!texto||!fecha)return toast('Escribe qué hay que hacer y el día',true);
  const locales=leerLocalesBit(rid);if(!locales.length)return toast('Elige al menos un local',true);
  const grupo=locales.length>1?nuevoId():null,t={texto,fecha,turno:$('bt-turno').value,persona:$('bt-persona').value.trim()||null,prioridad:$('bt-prio').checked,grupo};
  const{error}=await sb.from('bitacora_tareas').insert(locales.map(l=>({...t,restaurante_id:l,evento_id:ev[l]||null})));
  if(error)return errorBit(error);
  toast(I('check')+' Tarea puesta para el '+fechaBit(fecha,{weekday:'long',day:'numeric'})+(locales.length>1?' en '+locales.length+' locales':''));
  await cargarBitacora();if(eventoId)verEventoBit(eventoId);
}
async function quitarTareaBit(id){
  if(!await confirmar('¿Quitar esta tarea?','Quitar',true))return;
  const{error}=await sb.from('bitacora_tareas').update({quitada:true}).eq('id',id);if(error)return errorBit(error);
  const ev=$('hoja')?BIT.verEvento:null;await cargarBitacora();if(ev)verEventoBit(ev);
}
async function pasarHoyBit(id){
  const{error}=await sb.from('bitacora_tareas').update({fecha:hoyBit()}).eq('id',id);if(error)return errorBit(error);toast('Tarea pasada a hoy');cargarGerenteBit();
}
async function cargarGerenteBit(){
  const n=++bitCarga;
  try{
    const[d,P,C]=await Promise.all([sb.rpc('bitacora_dia',{p_restaurante:idBit()}),
      cargarTodasLasFilas(()=>sb.from('bitacora_plantillas').select('*').eq('restaurante_id',idBit()).eq('activo',true).order('orden').order('creado').order('id')),cargarCumplimientoBit()]);
    if(d.error)throw d.error;if(!vistaAlmacen())await cargarPersonas();if(n!==bitCarga)return;
    BIT.dia=BIT.fecha?BIT.dia:d.data;BIT.sinHacer=d.data.sin_hacer;BIT.plantillas=P;Object.assign(BIT.seg,C);
  }catch(e){if(n===bitCarga)$('bi-gerente').innerHTML=`<div class="empty">${esRed(e)?'Sin conexión. La bitácora necesita internet.':esc(e.message||e)}</div>`;return}
  pintarGerenteBit();
}
function textoDiasBit(d){return !d||d.length===7?'Todos los días':d.length===1?'Los '+['lunes','martes','miércoles','jueves','viernes','sábados','domingos'][d[0]-1]:d.slice().sort().map(x=>DIAS_BIT[x-1]).join(' ')}
function pintarGerenteBit(){
  const c=$('bi-gerente');if(!c)return;
  const S=BIT.sinHacer||[];
  c.innerHTML=`<button class="btn btn-azul" style="width:100%;margin-bottom:14px" data-click="nuevaTareaBit()">${I('plus')} Poner una tarea</button>
    ${htmlCumplimientoBit()}
    ${S.length?`<div class="card bi-lista"><h3>${I('alert')} Sin hacer, últimos 7 días <span class="badge b-r">${S.length}</span></h3>${S.slice(0,30).map(t=>`<div class="bi-fila"><span class="bi-txt"><b>${esc(t.texto)}</b><small>${TURNOS_BIT[t.turno]} del ${fechaBit(t.fecha,{weekday:'short',day:'numeric',month:'short'})}</small></span>${t.plantilla_id?'':`<button class="btn btn-borde btn-sm" data-click="pasarHoyBit('${t.id}')">Pasar a hoy</button>`}<button class="btn-link rojo" aria-label="Quitar la tarea" data-click="quitarTareaBit('${t.id}')">${I('trash')}</button></div>`).join('')}</div>`:''}
    <h3 class="sec-t">Tareas predeterminadas</h3><p class="muted" style="margin:-4px 0 10px">Salen solas en cada turno los días que elijas.</p>
    ${Object.entries(TURNOS_BIT).map(([k,t])=>{const L=BIT.plantillas.filter(p=>p.turno===k);return `<div class="card bi-lista"><h3>${t}</h3>
      ${L.map((p,i)=>`<div class="bi-fila"><button class="bi-txt" data-click="editarPlantillaBit('${p.id}')"><b>${esc(p.texto)}</b><small>${textoDiasBit(p.dias)}</small></button>
        <button class="btn-link bi-flecha" aria-label="Subir ${esc(p.texto)}" ${i?'':'disabled'} data-click="moverPlantillaBit('${p.id}',-1)">↑</button><button class="btn-link bi-flecha" aria-label="Bajar ${esc(p.texto)}" ${i<L.length-1?'':'disabled'} data-click="moverPlantillaBit('${p.id}',1)">↓</button></div>`).join('')||'<p class="muted bi-vacio">Todavía no hay tareas.</p>'}
      <button class="btn-link bi-mas" data-click="editarPlantillaBit(null,'${k}')">${I('plus')} Añadir a ${t.toLowerCase()}</button></div>`}).join('')}
    ${vistaAlmacen()?'':`<div class="card card-pad"><h3>${I('users')} Personas de ${esc(R.nombre)}</h3><p class="muted" style="margin-bottom:10px">Son los nombres de «¿Quién eres?», iguales en todos los dispositivos. Solo los cambia el gerente.</p>
      <div class="bi-personas">${(DB.personas||[]).map(p=>`<span>${esc(p.nombre)}<button aria-label="Quitar a ${esc(p.nombre)}" data-click="quitarPersonaBit('${p.id}')">${I('x')}</button></span>`).join('')||'<p class="muted">Todavía no hay nadie. Hasta que añadas el primero, cada dispositivo usa sus propios nombres.</p>'}</div>
      <div class="add-row" style="padding:12px 0 0;border:0"><input type="text" id="bi-persona" maxlength="40" placeholder="Nombre" aria-label="Nombre de la persona" data-enter="nuevaPersonaBit()"><button class="btn btn-azul btn-sm" data-click="nuevaPersonaBit()">Añadir</button></div></div>`}`;
}
async function nuevaPersonaBit(){const n=await anadirPersona($('bi-persona').value);if(!n)return;toast(I('check')+' '+esc(n)+' en la lista');pintarGerenteBit();$('bi-persona').focus()}
async function quitarPersonaBit(id){
  const p=DB.personas.find(x=>x.id===id);if(!p||!await confirmar('¿Quitar a '+p.nombre+' de la lista de '+R.nombre+'? Lo que ya hizo sigue a su nombre.','Quitar',true))return;
  if(await retirarPersona(id))pintarGerenteBit();
}
async function editarPlantillaBit(id,turno){
  const p=id?BIT.plantillas.find(x=>x.id===id):null,dias=p&&p.dias||[1,2,3,4,5,6,7];
  const v=await dialogo({html:`<b>${p?'Editar tarea predeterminada':'Nueva tarea predeterminada'}</b><div class="cad-form">
      <label class="full">Qué hay que hacer<input id="bp-texto" maxlength="200" value="${esc(p?p.texto:'')}"></label>
      <label class="full">Turno<select id="bp-turno">${Object.entries(TURNOS_BIT).map(([k,t])=>`<option value="${k}" ${(p?p.turno:turno)===k?'selected':''}>${t}</option>`).join('')}</select></label></div>
      <div class="bi-semana" role="group" aria-label="Días">${DIAS_BIT.map((d,i)=>`<label><input type="checkbox" class="bp-dia" value="${i+1}" ${dias.includes(i+1)?'checked':''}><span>${d}</span></label>`).join('')}</div>${p?'':htmlLocalesBit(gestionablesBit(),idBit())}`,
    botones:[{texto:'Cancelar',valor:null},...(p?[{texto:'Quitar',valor:'quitar',clase:'btn-rojo'}]:[]),{texto:'Guardar',valor:'ok',clase:'btn-azul'}]});
  if(!v)return;
  let r;
  const cambiar=async(x,verbo)=>{const a=await alcanceBit('bitacora_plantillas',p,verbo);if(!a)return null;const q=sb.from('bitacora_plantillas').update(x);return a==='grupo'?q.eq('grupo',p.grupo).eq('activo',true):q.eq('id',id)};
  if(v==='quitar')r=await cambiar({activo:false},'quitas');
  else{
    const texto=$('bp-texto').value.trim(),d=[...document.querySelectorAll('.bp-dia:checked')].map(x=>+x.value);
    if(!texto)return toast('Escribe qué hay que hacer',true);if(!d.length)return toast('Elige al menos un día',true);
    const x={texto,turno:$('bp-turno').value,dias:d.length===7?null:d};
    if(p)r=await cambiar(x,'cambias');
    else{
      const locales=leerLocalesBit(idBit());if(!locales.length)return toast('Elige al menos un local',true);
      const grupo=locales.length>1?nuevoId():null,orden=Math.max(0,...BIT.plantillas.map(y=>y.orden))+1;
      r=await sb.from('bitacora_plantillas').insert(locales.map(l=>({...x,restaurante_id:l,orden,grupo})));
    }
  }
  if(!r)return;
  if(r.error)return errorBit(r.error);toast(v==='quitar'?'Ya no saldrá más':I('check')+' Guardado');cargarGerenteBit();
}
async function moverPlantillaBit(id,n){
  const p=BIT.plantillas.find(x=>x.id===id),L=BIT.plantillas.filter(x=>x.turno===p.turno),i=L.indexOf(p),j=i+n;if(!L[j])return;
  [L[i],L[j]]=[L[j],L[i]];
  const R2=await Promise.all(L.map((x,k)=>x.orden===k+1?null:sb.from('bitacora_plantillas').update({orden:k+1}).eq('id',x.id)));
  const e=R2.find(x=>x&&x.error);if(e)errorBit(e.error);cargarGerenteBit();
}
