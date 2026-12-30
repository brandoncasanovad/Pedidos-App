// =====================================================================
//  Caducidades: calendario, lista y acciones (pertenece al módulo Mermas).
//  Parte de index.html; comparte sus variables y funciones globales.
// =====================================================================

// =====================================================================
//  Caducidades
// =====================================================================
const ACCIONES_CAD={usar:'Usar primero',merma:'Merma',devolver:'Devolver al proveedor',revisar:'Revisar'};
function hoyISO(){const d=new Date();return d.getFullYear()+'-'+String(d.getMonth()+1).padStart(2,'0')+'-'+String(d.getDate()).padStart(2,'0')}
function isoDe(d){return d.getFullYear()+'-'+String(d.getMonth()+1).padStart(2,'0')+'-'+String(d.getDate()).padStart(2,'0')}
function diasHasta(f){const[a,m,d]=f.split('-').map(Number);const h=new Date();h.setHours(0,0,0,0);return Math.round((new Date(a,m-1,d)-h)/86400000)}
function colorCad(c){if(c.estado==='resuelto')return '#b0bec5';const d=diasHasta(c.fecha);return d<0?'#7f1d1d':d<=2?'var(--rojo)':d<=7?'var(--ambar)':'#639922'}
function fondoCad(c){if(c.estado==='resuelto')return ['#eceff1','#546e7a'];const d=diasHasta(c.fecha);return d<0?['#fde2e2','#7f1d1d']:d<=2?['var(--rojo-c)','var(--rojo-t)']:d<=7?['var(--ambar-c)','var(--ambar-t)']:['var(--verde-c)','var(--verde-t)']}
function idsCad(){return idsVista().filter(id=>verTodos()?permisosDe(restDe(id)).caducidades:true)}
async function cargarCaducidades(){
  if(!R||!(UI.P||{}).caducidades)return;
  const desde=new Date();desde.setDate(desde.getDate()-60);
  try{
    DB.caducidades=await cargarTodasLasFilas(()=>sb.from('caducidades').select('*').in('restaurante_id',idsCad())
      .or(`estado.eq.pendiente,fecha.gte.${isoDe(desde)}`).order('fecha').order('producto'));
  }catch(e){return toast('Error: '+(e.message||e),true)}
  renderCaducidades();
}
function mesCal(d){const m=UI.calMes||new Date();UI.calMes=new Date(m.getFullYear(),m.getMonth()+d,1);renderCaducidades()}
function renderCaducidades(){
  const L=DB.caducidades||[],pend=L.filter(c=>c.estado==='pendiente');
  const cad=pend.filter(c=>diasHasta(c.fecha)<0).length,urg=pend.filter(c=>{const d=diasHasta(c.fecha);return d>=0&&d<=2}).length,sem=pend.filter(c=>{const d=diasHasta(c.fecha);return d>=3&&d<=7}).length;
  const dot=$('dot-cad');dot.style.display=(cad+urg)?'inline-flex':'none';dot.textContent=cad+urg;
  $('cad-resumen').innerHTML=[['cad','Caducados',cad,'#7f1d1d'],['urg','0–2 días',urg,'var(--rojo)'],['sem','3–7 días',sem,'var(--ambar)'],['todo','Pendientes',pend.length,'var(--txt)']]
    .map(([k,t,n,c])=>`<button data-click="filtrarCad('${k}')" style="${UI.cadFiltro===k?'border-color:var(--azul)':''}"><b style="color:${c}">${n}</b><span>${t}</span></button>`).join('');
  // Calendario del mes
  const m=UI.calMes||(UI.calMes=new Date(new Date().getFullYear(),new Date().getMonth(),1));
  const tit=m.toLocaleDateString('es-ES',{month:'long',year:'numeric'});$('cal-titulo').textContent=tit.charAt(0).toUpperCase()+tit.slice(1);
  const primero=new Date(m.getFullYear(),m.getMonth(),1),off=(primero.getDay()+6)%7;
  const inicio=new Date(primero);inicio.setDate(1-off);
  const porDia={};L.forEach(c=>{(porDia[c.fecha]=porDia[c.fecha]||[]).push(c)});
  const hoy=hoyISO();
  let html=['L','M','X','J','V','S','D'].map(d=>`<div class="cal-dow">${d}</div>`).join('');
  for(let i=0;i<42;i++){
    const d=new Date(inicio);d.setDate(inicio.getDate()+i);const iso=isoDe(d);
    if(i>=35&&d.getMonth()!==m.getMonth())break;
    const items=(porDia[iso]||[]).filter(c=>$('cad-resueltos').checked||c.estado==='pendiente');
    html+=`<button class="cal-dia ${d.getMonth()!==m.getMonth()?'fuera':''} ${iso===hoy?'hoy':''} ${UI.calDia===iso?'sel':''}" data-click="diaCad('${iso}')">
      ${d.getDate()}<span class="cal-puntos">${items.slice(0,6).map(c=>`<i style="background:${colorCad(c)}"></i>`).join('')}</span>${items.length>6?`<span class="cal-num">+${items.length-6}</span>`:''}</button>`;
  }
  $('cal-dias').innerHTML=html;
  // Lista
  const verRes=$('cad-resueltos').checked;
  let lista,titulo;
  if(UI.calDia){lista=L.filter(c=>c.fecha===UI.calDia&&(verRes||c.estado==='pendiente'));titulo='Caducan el '+new Date(UI.calDia+'T12:00').toLocaleDateString('es-ES',{weekday:'long',day:'numeric',month:'long'})}
  else if(UI.cadFiltro==='cad'){lista=pend.filter(c=>diasHasta(c.fecha)<0);titulo='Caducados sin resolver'}
  else if(UI.cadFiltro==='urg'){lista=pend.filter(c=>{const d=diasHasta(c.fecha);return d>=0&&d<=2});titulo='Caducan en 0–2 días'}
  else if(UI.cadFiltro==='sem'){lista=pend.filter(c=>{const d=diasHasta(c.fecha);return d>=3&&d<=7});titulo='Caducan en 3–7 días'}
  else if(UI.cadFiltro==='todo'){lista=verRes?L:pend;titulo='Todas las caducidades'}
  else{lista=L.filter(c=>(verRes||c.estado==='pendiente')&&diasHasta(c.fecha)<=14);titulo='Caducados y próximos 14 días'}
  $('cad-lista-titulo').textContent=titulo;
  $('cad-lista').innerHTML=lista.length?`<div class="card">${lista.map(c=>{
    const d=diasHasta(c.fecha),[bg,fg]=fondoCad(c);
    const txt=c.estado==='resuelto'?'<svg class="ic"><use href="#i-check"/></svg>':d<0?`<b>${-d}</b>días tarde`:d===0?'<b>HOY</b>':`<b>${d}</b>${d===1?'día':'días'}`;
    return `<div class="cad-item" style="${c.estado==='resuelto'?'opacity:.6':''}">
      <div class="cad-dias" style="background:${bg};color:${fg}">${txt}</div>
      <div class="cad-info"><div class="t">${chipRest(c.restaurante_id)} ${esc(c.producto)}${c.cantidad?` <span class="muted">· ${String(c.cantidad).replace('.',',')} ${esc(c.unidad||'')}</span>`:''}</div>
        <div class="m"><svg class="ic"><use href="#i-calendar"/></svg> ${new Date(c.fecha+'T12:00').toLocaleDateString('es-ES')} · <b>${esc(ACCIONES_CAD[c.accion]||c.accion)}</b>${c.lote?' · Lote '+esc(c.lote):''}${c.ubicacion?' · <svg class="ic"><use href="#i-pin"/></svg> '+esc(c.ubicacion):''}
        ${c.nota?'<br><svg class="ic"><use href="#i-note"/></svg> '+esc(c.nota):''}<br>Registrado por ${esc(c.creado_por_nombre||'—')}${c.estado==='resuelto'?`<br><svg class="ic"><use href="#i-check"/></svg> Resuelto por ${esc(c.resuelto_por_nombre||'—')}${c.resuelto_at?' · '+esc(fechaES(c.resuelto_at)):''}`:''}</div></div>
      <div class="cad-acc">
        ${c.estado==='pendiente'?`<button class="btn btn-verde btn-sm" data-click="resolverCad('${c.id}',true)"><svg class="ic"><use href="#i-check"/></svg> Resuelto</button>`:`<button class="btn btn-borde btn-sm" data-click="resolverCad('${c.id}',false)"><svg class="ic"><use href="#i-undo"/></svg> Reabrir</button>`}
        <span><button class="btn-link" data-click="editarCaducidad('${c.id}')">Editar</button> · <button class="btn-link" style="color:var(--rojo)" data-click="borrarCad('${c.id}')">Borrar</button></span>
      </div></div>`}).join('')}</div>`:'<div class="empty"><span class="ico"><svg class="ic"><use href="#i-calendar"/></svg></span>No hay caducidades aquí</div>';
}
async function editarCaducidad(id){
  const c=id?(DB.caducidades||[]).find(x=>x.id===id):null;
  const rests=idsCad().map(restDe);
  const fecha=c?c.fecha:(UI.calDia||isoDe(new Date(Date.now()+3*86400000)));
  const html=`<b>${c?'Editar caducidad':'<svg class="ic"><use href="#i-calendar"/></svg> Registrar caducidad'}</b>
    <div class="cad-form">
      ${rests.length>1?`<label class="full">Restaurante<select id="cf-rest">${rests.map(r=>`<option value="${r.id}" ${(c?c.restaurante_id:R.id)===r.id?'selected':''}>${esc(r.nombre)}</option>`).join('')}</select></label>`:''}
      <label class="full">Producto<input id="cf-prod" list="cf-prods" value="${esc(c?c.producto:'')}" placeholder="Escribe o elige del catálogo"></label>
      <datalist id="cf-prods">${(DB.productos||[]).slice(0,2000).map(p=>`<option value="${esc(p.nombre)}">`).join('')}</datalist>
      <label>Cantidad<input id="cf-cant" type="number" step="any" min="0" value="${c&&c.cantidad!=null?c.cantidad:''}"></label>
      <label>Unidad<input id="cf-uni" value="${esc(c?c.unidad||'':'ud')}" placeholder="ud, kg, caja…"></label>
      <label>Fecha de caducidad<input id="cf-fecha" type="date" value="${fecha}"></label>
      <label>Acción<select id="cf-acc">${Object.entries(ACCIONES_CAD).map(([k,t])=>`<option value="${k}" ${(c?c.accion:'usar')===k?'selected':''}>${t}</option>`).join('')}</select></label>
      <label>Lote<input id="cf-lote" value="${esc(c?c.lote||'':'')}"></label>
      <label>Ubicación<input id="cf-ubi" value="${esc(c?c.ubicacion||'':'')}" placeholder="Cámara 2, estante B…"></label>
      <label class="full">Nota<input id="cf-nota" value="${esc(c?c.nota||'':'')}"></label>
    </div>`;
  const v=await dialogo({html,botones:[{texto:'Cancelar',valor:null},{texto:c?'Guardar':'Registrar',valor:true,clase:'btn-azul'}]});
  if(!v)return;
  const prod=$('cf-prod').value.trim(),f=$('cf-fecha').value;
  if(!prod||!f)return toast('Indica producto y fecha',true);
  const p=(DB.productos||[]).find(x=>norm(x.nombre)===norm(prod));
  const cant=$('cf-cant').value;
  const fila={restaurante_id:$('cf-rest')?$('cf-rest').value:(c?c.restaurante_id:R.id),producto:prod,producto_id:p?p.id:null,
    cantidad:cant===''?null:Number(cant),unidad:$('cf-uni').value.trim()||null,fecha:f,accion:$('cf-acc').value,
    lote:$('cf-lote').value.trim()||null,ubicacion:$('cf-ubi').value.trim()||null,nota:$('cf-nota').value.trim()||null};
  const{error}=c?await sb.from('caducidades').update(fila).eq('id',c.id):await sb.from('caducidades').insert(fila);
  if(error)return toast(error.message,true);
  toast(c?'Caducidad actualizada':'<svg class="ic"><use href="#i-calendar"/></svg> Caducidad registrada');
  const[a,mm]=f.split('-').map(Number);UI.calMes=new Date(a,mm-1,1);UI.calDia=f;UI.cadFiltro=null;
  cargarCaducidades();
}
async function resolverCad(id,res){
  const{error}=await sb.from('caducidades').update({estado:res?'resuelto':'pendiente'}).eq('id',id);
  if(error)return toast(error.message,true);
  toast(res?'<svg class="ic"><use href="#i-check"/></svg> Marcada como resuelta':'Reabierta');cargarCaducidades();
  const c=(DB.caducidades||[]).find(x=>x.id===id);
  if(res&&c&&(c.accion==='merma'||diasHasta(c.fecha)<0)&&(UI.P||{}).mermas&&await confirmar('¿Registrar «'+c.producto+'» como merma?','Registrar merma'))mermaDesdeCaducidad(c);
}
async function borrarCad(id){
  if(!await confirmar('¿Borrar este registro de caducidad?','Borrar',true))return;
  const{error}=await sb.from('caducidades').delete().eq('id',id);
  if(error)return toast(error.message,true);
  toast('Registro borrado');cargarCaducidades();
}
