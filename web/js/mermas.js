// =====================================================================
//  Módulo Mermas
//  Registro rápido (artículo, cantidad, formato, motivo, zona, nota, foto),
//  historial con filtros, anulación y exportación a Excel para el ERP.
//  Sin conexión: la merma queda en el dispositivo y se envía sola.
// =====================================================================

const MOTIVOS_MERMA=[['caducado','Caducado'],['roto','Roto o dañado'],['elaboracion','Error de elaboración'],['devolucion','Devolución de cliente'],
  ['invitacion','Invitación'],['personal','Consumo de personal'],['perdida','Pérdida o robo'],['otro','Otro']];
const MOTIVO_TXT=Object.fromEntries(MOTIVOS_MERMA);
const MER={sub:'registrar',f:{},lista:[],periodo:'hoy',estado:'pendientes',motivo:''};

function subMermas(v){
  MER.sub=v;
  $('me-st-reg').classList.toggle('on',v==='registrar');$('me-st-hist').classList.toggle('on',v==='historial');
  $('me-registrar').style.display=v==='registrar'?'block':'none';$('me-historial').style.display=v==='historial'?'block':'none';
  cargarMermas();
}
async function cargarMermas(){
  if(!R||!(UI.P||{}).mermas)return;
  if(MER.sub==='registrar'){await cargarArticulos();pintarFormMerma()}
  enviarColaMermas();
  const[desde,hasta]=MER.sub==='registrar'?rangoMermas('hoy'):rangoMermas(MER.periodo);
  try{
    MER.lista=await cargarTodasLasFilas(()=>sb.from('mermas').select('*').eq('restaurante_id',R.id).gte('fecha',desde.toISOString()).lt('fecha',hasta.toISOString()).order('fecha',{ascending:false}).order('id'));
  }catch(e){MER.lista=[];if(!esRed(e))toast('Error: '+(e.message||e),true)}
  if(MER.sub==='registrar')pintarHoyMermas();else pintarHistorialMermas();
}
function rangoMermas(p){
  const h=new Date();h.setHours(0,0,0,0);const man=new Date(h);man.setDate(man.getDate()+1);
  if(p==='hoy')return [h,man];
  if(p==='7d'){const d=new Date(h);d.setDate(d.getDate()-6);return [d,man]}
  if(p==='mes')return [new Date(h.getFullYear(),h.getMonth(),1),man];
  if(p==='mesant')return [new Date(h.getFullYear(),h.getMonth()-1,1),new Date(h.getFullYear(),h.getMonth(),1)];
  return [new Date(h.getFullYear()-1,h.getMonth(),1),man];
}

// ---------- Registrar ----------
function pintarFormMerma(){
  const c=$('me-form');if(!c||MER.pintando)return;
  MER.pintando=true;try{pintarFormMerma2(c)}finally{MER.pintando=false}
  infoArtMerma();
}
function pintarFormMerma2(c){
  const f=MER.f,a=f.articulo_id?(DB.articulos||[]).find(x=>x.id===f.articulo_id):articuloPorTexto(f.nombre||'');
  const fs=a?formatosDe(a):[{nombre:'Unidad',factor:null},...FORMATOS_BASE.slice(1).map(n=>({nombre:n,factor:null}))];
  if(!f.formato||!fs.some(x=>norm(x.nombre)===norm(f.formato)))f.formato=(a&&a.unidad)||fs[0].nombre;
  const propios=new Set((DB.productos||[]).map(p=>p.articulo_id));
  const nombres=[...(DB.articulos||[])].sort((x,y)=>(propios.has(y.id)-propios.has(x.id))||x.nombre.localeCompare(y.nombre,'es')).map(x=>x.nombre);
  const zonas=(DB.zonas||[]).map(z=>z.nombre);if(f.zona===undefined)f.zona=DEV.origen||'';
  c.innerHTML=`<div class="card card-pad me-form">
    ${f.caducidad_id?`<p class="me-aviso">${I('calendar')} Desde caducidades</p>`:''}
    <div class="cfg-row"><label>Artículo</label>
      <input type="text" id="me-art" list="me-lista" value="${esc(f.nombre||'')}" placeholder="Escribe, busca o escanea el código" autocomplete="off" oninput="MER.f.nombre=this.value;MER.f.articulo_id=null;infoArtMerma()" onchange="setTimeout(pintarFormMerma,0)">
      <datalist id="me-lista">${nombres.map(n=>`<option value="${esc(n)}">`).join('')}</datalist>
      <small class="muted" id="me-art-info"></small></div>
    <div class="me-cant">
      <div class="cfg-row"><label>Cantidad</label><input type="text" id="me-cant" inputmode="decimal" value="${esc(f.cantidad||'')}" placeholder="0" oninput="this.value=this.value.replace(/[^0-9.,]/g,'');MER.f.cantidad=this.value"></div>
      <div class="cfg-row"><label>Formato</label><select id="me-fmt" onchange="MER.f.formato=this.value">${fs.map(x=>`<option ${norm(x.nombre)===norm(f.formato)?'selected':''}>${esc(x.nombre)}</option>`).join('')}</select></div></div>
    <div class="cfg-row"><label>Motivo</label><div class="chips me-motivos">${MOTIVOS_MERMA.map(([k,t])=>`<button class="chip ${f.motivo===k?'active':''}" onclick="MER.f.motivo='${k}';pintarFormMerma()">${t}</button>`).join('')}</div></div>
    <div class="me-cant">
      ${zonas.length?`<div class="cfg-row"><label>Zona</label><select onchange="MER.f.zona=this.value"><option value="">—</option>${zonas.map(z=>`<option ${z===f.zona?'selected':''}>${esc(z)}</option>`).join('')}</select></div>`:''}
      <div class="cfg-row" style="flex:2"><label>Nota (opcional)</label><input type="text" value="${esc(f.nota||'')}" oninput="MER.f.nota=this.value" placeholder="Qué pasó"></div></div>
    <div class="me-foto">
      <input type="file" id="me-foto-in" accept="image/*" capture="environment" style="display:none" onchange="fotoMerma(event)">
      ${f.fotoPrev?`<img src="${f.fotoPrev}" alt=""><button class="btn-link" onclick="MER.f.foto=null;MER.f.fotoPrev=null;pintarFormMerma()">Quitar foto</button>`
        :`<button class="btn btn-borde btn-sm" onclick="$('me-foto-in').click()">${I('camera')} Añadir foto (opcional)</button>`}</div>
    <button class="btn btn-rojo" id="me-ok" onclick="registrarMerma()">${I('merma')} Registrar merma</button>
    ${f.caducidad_id||f.nombre?`<button class="btn-link" style="margin-top:8px" onclick="MER.f={};pintarFormMerma()">Vaciar</button>`:''}</div>`;
}
function infoArtMerma(){
  const el=$('me-art-info');if(!el)return;
  const a=articuloPorTexto(MER.f.nombre||'');
  if(a&&norm(a.nombre)!==norm(MER.f.nombre)&&$('me-art')){MER.f.nombre=a.nombre;$('me-art').value=a.nombre}
  el.innerHTML=a?`${a.id_sap?'SAP '+esc(a.id_sap):'<span class="rojo">Sin ID SAP en el catálogo</span>'} · unidad ${esc(a.unidad)}`:(MER.f.nombre?'No está en el catálogo: se añadirá como artículo nuevo':'');
}
async function fotoMerma(ev){
  const file=ev.target.files[0];ev.target.value='';if(!file)return;
  try{MER.f.foto=await reducirImagen(file,1280);MER.f.fotoPrev=URL.createObjectURL(MER.f.foto);pintarFormMerma()}
  catch(e){toast(e.message||'No se pudo leer la foto',true)}
}
async function registrarMerma(){
  if(document.activeElement&&document.activeElement.blur)document.activeElement.blur();await new Promise(r=>setTimeout(r,0));
  const f=MER.f,cant=parseFloat(String(f.cantidad||'').replace(',','.'));
  if(!(f.nombre||'').trim())return toast('Elige el artículo',true);
  if(!(cant>0))return toast('Indica la cantidad',true);
  if(!f.motivo)return toast('Elige el motivo',true);
  const a=articuloPorTexto(f.nombre);
  const p={restaurante_id:R.id,articulo_id:a?a.id:null,nombre:f.nombre.trim(),cantidad:cant,formato:f.formato,factor:a?factorDe(a,f.formato):null,
    motivo:f.motivo,zona:f.zona||null,nota:(f.nota||'').trim()||null,caducidad_id:f.caducidad_id||null};
  const b=$('me-ok');b.disabled=true;
  try{
    if(f.foto){
      const ruta=`${R.id}/${Date.now()}-${Math.random().toString(36).slice(2,8)}.jpg`;
      const up=await sb.storage.from('mermas').upload(ruta,f.foto,{contentType:'image/jpeg'});
      if(up.error)throw up.error;
      p.foto_url=sb.storage.from('mermas').getPublicUrl(ruta).data.publicUrl;
    }
    const{error}=await sb.rpc('merma_registrar',{p});
    if(error)throw error;
    toast(`${I('check')} Merma registrada: ${fmtNum(cant)} ${esc(f.formato)} de ${esc(p.nombre)}`);
  }catch(e){
    if(!esRed(e)){b.disabled=false;return toast(e.message||String(e),true)}
    const k='mermas_cola_'+R.id,cola=lsGet(k,[]);cola.push(p);lsSet(k,cola);
    toast(`${I('wifi-off')} Sin conexión: la merma se enviará sola al volver la red`+(f.foto?' (sin la foto)':''),true);
  }
  MER.f={zona:f.zona};pintarFormMerma();cargarMermas();
}
async function enviarColaMermas(){
  if(!R)return;const k='mermas_cola_'+R.id;let cola=lsGet(k,[]);if(!cola.length||MER.enviando)return;
  MER.enviando=true;
  while(cola.length){
    const{error}=await sb.rpc('merma_registrar',{p:cola[0]});
    if(error&&esRed(error))break;
    if(error)toast('Una merma guardada sin conexión no se pudo enviar: '+error.message,true);
    cola.shift();lsSet(k,cola);
  }
  MER.enviando=false;
  const n=lsGet(k,[]).length,el=$('me-cola');if(el)el.innerHTML=n?`${I('wifi-off')} ${n} mermas pendientes de enviar desde este dispositivo`:'';
}
window.addEventListener('online',()=>{if(R)enviarColaMermas()});
function pintarHoyMermas(){
  const c=$('me-hoy');if(!c)return;
  const L=MER.lista.filter(m=>!m.anulada_at);
  c.innerHTML=`<h3 class="sec-t">Hoy · ${L.length} ${L.length===1?'merma':'mermas'}</h3>`+(L.length?tablaMermas(L.slice(0,30)):'<div class="empty">Nada registrado hoy.</div>');
}
function mermaDesdeCaducidad(c){
  MER.f={nombre:c.producto,cantidad:c.cantidad?String(c.cantidad):'',formato:c.unidad||'',motivo:'caducado',caducidad_id:c.id,nota:c.lote?'Lote '+c.lote:''};
  UI.modulo='mermas';goTab(8);subMermas('registrar');
}

// ---------- Historial y exportación ----------
function filtradasMermas(){
  return MER.lista.filter(m=>{
    if(MER.estado==='pendientes'&&(m.anulada_at||m.exportada_at))return false;
    if(MER.estado==='exportadas'&&(m.anulada_at||!m.exportada_at))return false;
    if(MER.estado==='anuladas'&&!m.anulada_at)return false;
    if(MER.motivo&&m.motivo!==MER.motivo)return false;
    return true;
  });
}
function pintarHistorialMermas(){
  const c=$('me-historial');if(!c)return;
  const L=filtradasMermas(),pend=MER.lista.filter(m=>!m.anulada_at&&!m.exportada_at).length;
  const per=[['hoy','Hoy'],['7d','7 días'],['mes','Este mes'],['mesant','Mes anterior'],['ano','Último año']];
  c.innerHTML=`<div class="chips">${per.map(([k,t])=>`<button class="chip ${MER.periodo===k?'active':''}" onclick="MER.periodo='${k}';cargarMermas()">${t}</button>`).join('')}</div>
    <div class="filtros">
      <select onchange="MER.estado=this.value;pintarHistorialMermas()">${[['pendientes','Pendientes de exportar'],['exportadas','Exportadas'],['anuladas','Anuladas'],['todas','Todas']].map(([k,t])=>`<option value="${k}" ${MER.estado===k?'selected':''}>${t}</option>`).join('')}</select>
      <select onchange="MER.motivo=this.value;pintarHistorialMermas()"><option value="">Todos los motivos</option>${MOTIVOS_MERMA.map(([k,t])=>`<option value="${k}" ${MER.motivo===k?'selected':''}>${t}</option>`).join('')}</select></div>
    <div class="me-resumen"><span><b>${L.length}</b> mermas en la lista · <b>${pend}</b> pendientes de exportar en el periodo</span>
      <button class="btn btn-azul btn-sm" onclick="exportarMermas()" ${L.some(m=>!m.anulada_at)?'':'disabled'}>${I('download')} Exportar a Excel</button></div>
    ${L.length?tablaMermas(L):'<div class="empty">No hay mermas con estos filtros.</div>'}`;
}
function tablaMermas(L){
  return `<table class="t86 me-tabla"><thead><tr><th>Artículo</th><th>Cantidad</th><th>Motivo</th></tr></thead><tbody>
    ${L.map(m=>`<tr onclick="verMerma('${m.id}')" class="${m.anulada_at?'me-anulada':''}">
      <td><b>${esc(m.nombre)}</b><small>${fechaCorta(m.fecha)}${m.zona?' · '+esc(m.zona):''} · ${esc(corto86(m.creado_por||''))}</small></td>
      <td><b>${fmtNum(m.cantidad)}</b> <small>${esc(m.formato||'')}</small></td>
      <td>${esc(MOTIVO_TXT[m.motivo]||m.motivo)}<small>${m.anulada_at?'<span class="rojo">Anulada</span>':m.exportada_at?'Exportada':'Pendiente'}${m.foto_url?' · '+I('camera'):''}</small></td></tr>`).join('')}</tbody></table>`;
}
async function verMerma(id){
  const m=MER.lista.find(x=>x.id===id);if(!m)return;
  const v=await dialogo({html:`<b>${esc(m.nombre)}</b><div style="text-align:left;margin-top:10px;font-size:14px;line-height:1.6">
      ${fmtNum(m.cantidad)} ${esc(m.formato||'')}${m.factor?` (= ${fmtNum(cantidadBase(m.cantidad,m.factor))} ${esc(m.unidad||'')})`:''} · ${esc(MOTIVO_TXT[m.motivo]||m.motivo)}<br>
      ${m.id_sap?'SAP '+esc(m.id_sap)+'<br>':''}${fechaCorta(m.fecha)}${m.zona?' · '+esc(m.zona):''} · ${esc(m.creado_por||'')}<br>
      ${m.nota?I('note')+' '+esc(m.nota)+'<br>':''}
      ${m.exportada_at?'Exportada '+fechaCorta(m.exportada_at)+' por '+esc(corto86(m.exportada_por||''))+'<br>':''}
      ${m.anulada_at?`<span class="rojo">Anulada ${fechaCorta(m.anulada_at)} por ${esc(corto86(m.anulada_por||''))}${m.anulada_motivo?': '+esc(m.anulada_motivo):''}</span>`:''}
      ${m.foto_url?`<img class="foto-grande" src="${esc(m.foto_url)}" alt="" style="margin-top:10px">`:''}</div>`,
    botones:[...(m.anulada_at?[]:[{texto:'Anular',valor:'anular',clase:'btn-rojo-b'}]),{texto:'Cerrar',valor:null,clase:'btn-azul'}]});
  if(v!=='anular')return;
  const motivo=await pedirTexto('¿Por qué se anula? (opcional)','');if(motivo===null)return;
  const{error}=await sb.rpc('merma_anular',{p_id:id,p_motivo:motivo});
  if(error)return toast(error.message,true);
  toast('Merma anulada');cargarMermas();
}
async function exportarMermas(){
  const L=filtradasMermas().filter(m=>!m.anulada_at);if(!L.length)return;
  const centro=R.centro_sap||'';
  const filas=L.map(m=>({'Fecha':isoDe(new Date(m.fecha)),'Hora':new Date(m.fecha).toLocaleTimeString('es-ES',{hour:'2-digit',minute:'2-digit'}),
    'Material (ID_SAP)':m.id_sap||'','Código producto':m.codigo||'','Descripción':m.nombre,'Centro/Almacén':centro,'Restaurante':R.nombre,'Zona':m.zona||'',
    'Cantidad':Number(m.cantidad),'Formato':m.formato||'','Equivalencia':m.factor||'','Cantidad en unidad base':cantidadBase(m.cantidad,m.factor),'Unidad de medida':m.unidad||'',
    'Motivo':MOTIVO_TXT[m.motivo]||m.motivo,'Nota':m.nota||'','Registrado por':m.creado_por||'','Foto':m.foto_url||'','ID merma':m.id}));
  const[d,h]=rangoMermas(MER.periodo),hh=new Date(h-1);
  if(!descargarExcel(`Mermas_${R.nombre}_${isoDe(d)}_a_${isoDe(hh)}.xlsx`,'Mermas',filas,[11,7,16,14,30,14,14,10,9,10,11,14,12,20,24,16,30,36]))return;
  const nuevas=L.filter(m=>!m.exportada_at);
  if(nuevas.length&&await confirmar(`¿Marcar estas ${nuevas.length} mermas como exportadas al ERP? Así no se vuelven a exportar por error.`,'Marcar exportadas')){
    const{error}=await sb.rpc('mermas_exportadas',{p_ids:nuevas.map(m=>m.id)});
    if(error)return toast(error.message,true);
    toast(`${I('check')} ${nuevas.length} mermas marcadas como exportadas`);cargarMermas();
  }
}
