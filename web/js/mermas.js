// =====================================================================
//  Módulo Mermas (como la libreta de la app antigua, sobre el catálogo maestro)
//  · Anotar: artículos de la zona del dispositivo, ficha rápida (cantidad, formato, motivo 01–11, nota, foto).
//  · Libreta de hoy: la jornada del restaurante, compartida. En la misma zona, el mismo artículo con el mismo
//    motivo y formato se SUMA a su línea (la base suma de una en una); otro motivo u otra zona, otra línea.
//    Cada aportación (quién, cuánto, cuándo) queda guardada y se puede quitar.
//  · Histórico: una tarjeta por jornada, Excel SAP y envío por correo.
//  Sin conexión: el apunte queda en el dispositivo con su id y se envía solo, sin duplicarse.
//  Parte de index.html; comparte sus variables y funciones globales.
// =====================================================================

const MER={aportes:[],sub:'anotar',sec:'',busca:'',sel:null,f:{},jornada:null,lista:[],motivos:[],frecuentes:[],jornadas:[],abiertas:new Set(),periodo:'30d'};

function motivoTexto(cod){
  const m=(MER.motivos||[]).find(x=>x.codigo===cod);
  return m&&m.descripcion?`${cod} · ${m.descripcion}`:(/^\d\d$/.test(cod||'')?'Motivo '+cod:(cod||''));
}
function subMermas(v){
  MER.sub=v;
  ['anotar','libreta','historico'].forEach(k=>{$('me-st-'+k).classList.toggle('on',k===v);$('me-'+k).style.display=k===v?'block':'none'});
  cargarMermas();
}
async function cargarMermas(){
  if(!R||!(UI.P||{}).mermas)return;
  enviarColaMermas();
  if(!MER.motivos.length){const{data}=await sb.from('mermas_motivos').select('*').order('codigo');MER.motivos=data||[]}
  await cargarJornadaMermas();
  if(MER.sub==='anotar'){await cargarArticulos();await cargarFrecuentesMermas();pintarAnotar()}
  else if(MER.sub==='libreta')pintarLibreta();
  else await cargarHistoricoMermas();
}
async function cargarJornadaMermas(){
  try{
    const{data,error}=await sb.rpc('jornada_actual',{p_restaurante:R.id});
    if(error)throw error;
    MER.jornada=data||null;
    if(MER.jornada){
      MER.lista=await cargarTodasLasFilas(()=>sb.from('mermas').select('*').eq('jornada_id',MER.jornada.id).order('fecha',{ascending:false}).order('id'));
      const ids=MER.lista.map(m=>m.id);
      MER.aportes=ids.length?await cargarTodasLasFilas(()=>sb.from('mermas_aportes').select('*').in('merma_id',ids).order('fecha').order('id')):[];
    }else{MER.lista=[];MER.aportes=[]}
  }catch(e){if(!esRed(e))toast('Error: '+(e.message||e),true)}
  const n=MER.lista.filter(m=>!m.anulada_at).length+colaMermas().length,d=$('dot-libreta');
  if(d){d.style.display=n&&MER.jornada?.estado!=='cerrada'?'inline-flex':'none';d.textContent=n}
}
async function cargarFrecuentesMermas(){
  if(MER.frecT&&Date.now()-MER.frecT<10*60000)return;
  const desde=new Date();desde.setDate(desde.getDate()-60);
  const{data}=await sb.from('mermas').select('articulo_id').eq('restaurante_id',R.id).gte('fecha',desde.toISOString()).is('anulada_at',null).limit(2000);
  const n={};(data||[]).forEach(m=>{if(m.articulo_id)n[m.articulo_id]=(n[m.articulo_id]||0)+1});
  MER.frecuentes=Object.entries(n).sort((a,b)=>b[1]-a[1]).slice(0,20).map(x=>x[0]);MER.frecT=Date.now();
}

// ---------- Anotar ----------
// Artículos de la zona del dispositivo (surtido del restaurante), con su sección
function articulosZonaMermas(){
  const zona=DEV.origen||'',arts=DB.articulos||[],porId=new Map(arts.map(a=>[a.id,a])),vistos=new Set(),out=[];
  (DB.productos||[]).filter(p=>p.activo!==false&&(!zona||mismaZona(p.zona||'',zona))).forEach(p=>{
    const a=porId.get(p.articulo_id);if(!a||vistos.has(a.id)||a.activo===false)return;vistos.add(a.id);out.push({a,sec:p.area||'Sin sección'});
  });
  return out;
}
function pintarAnotar(){
  const c=$('me-anotar');if(!c)return;
  const zona=articulosZonaMermas(),secs=[...new Set(zona.map(x=>x.sec))].sort((a,b)=>a.localeCompare(b,'es'));
  const frec=MER.frecuentes.map(id=>(DB.articulos||[]).find(a=>a.id===id)).filter(Boolean);
  if(!MER.sec)MER.sec=frec.length?'__frec__':'__todo__';
  const q=norm(MER.busca||'');
  let L;
  if(q){
    // Busca primero en la zona y, si no hay nada, en todo el catálogo maestro
    const coincide=a=>norm(a.nombre).includes(q)||norm(a.id_sap||'').includes(q)||norm(a.codigo||'').includes(q)||String(a.codigo_barras||'')===MER.busca.trim();
    L=zona.map(x=>x.a).filter(coincide);
    if(!L.length)L=(DB.articulos||[]).filter(a=>a.activo!==false&&coincide(a)).slice(0,60);
  }else if(MER.sec==='__frec__')L=frec;
  else if(MER.sec==='__todo__')L=zona.map(x=>x.a);
  else L=zona.filter(x=>x.sec===MER.sec).map(x=>x.a);
  const hoy=new Set(MER.lista.filter(m=>!m.anulada_at&&(!DEV.origen||mismaZona(m.zona||'',DEV.origen))).map(m=>m.articulo_id));
  const chip=(k,t)=>`<button class="chip ${MER.sec===k&&!q?'active':''}" onclick="MER.sec='${k}';MER.busca='';$('me-busca').value='';pintarAnotar()">${esc(t)}</button>`;
  const n=MER.lista.filter(m=>!m.anulada_at).length+colaMermas().length;
  c.querySelector('.me-cab-n').textContent=n;
  c.querySelector('.me-zona').textContent=(DEV.origen?DEV.origen:'Todas las zonas')+(DEV.persona?' · '+DEV.persona:'');
  $('me-chips').innerHTML=(frec.length?chip('__frec__','Frecuentes'):'')+chip('__todo__','Todo')+secs.map(s=>`<button class="chip ${MER.sec===s&&!q?'active':''}" data-s="${esc(s)}" onclick="MER.sec=this.dataset.s;MER.busca='';$('me-busca').value='';pintarAnotar()">${esc(s)}</button>`).join('');
  $('me-arts').innerHTML=L.map(a=>`<button class="me-art ${hoy.has(a.id)?'hecho':''}" onclick="abrirFichaMerma('${a.id}')">
      <span class="me-art-txt"><b>${esc(a.nombre)}</b><small>${a.id_sap?'ID SAP '+esc(a.id_sap):'<span class="rojo">Sin ID SAP</span>'} · ${esc(formatosDe(a)[0]?.nombre||a.unidad||'ud')}</small></span>
      <span class="me-art-m">${hoy.has(a.id)?'Anotado hoy':I('plus')}</span></button>`).join('')
    ||`<div class="empty">${q?'Nada con «'+esc(MER.busca)+'». Prueba con el ID SAP o escanea el código.':MER.sec==='__frec__'?'Aún no hay mermas frecuentes.':'No hay artículos en esta sección.'}</div>`;
}
function abrirFichaMerma(id,extra={}){
  const a=(DB.articulos||[]).find(x=>x.id===id);if(!a)return;
  const fs=formatosDe(a);
  MER.sel=a;MER.f=Object.assign({cantidad:1,formato:fs[0]?.nombre||a.unidad||'ud',motivo:'',nota:'',foto:null,fotoPrev:null},extra);
  pintarFichaMerma();
}
function pintarFichaMerma(){
  const a=MER.sel,f=MER.f;if(!a)return;
  const fs=formatosDe(a),listo=!!f.motivo&&f.cantidad>0;
  abrirHoja(`<div class="hoja-cab"><span class="hoja-quien"><b style="font-size:18px">${esc(a.nombre)}</b><small>${a.id_sap?'ID SAP '+esc(a.id_sap):'Sin ID SAP'}${DEV.origen?' · '+esc(DEV.origen):''}</small></span>
      <button class="hoja-cerrar" onclick="cerrarHoja()" aria-label="Cerrar">${I('x')}</button></div>
    ${f.caducidad_id?`<p class="me-aviso">${I('calendar')} Desde caducidades</p>`:''}
    <div class="me-ficha-fila">
      <div class="me-cant-g"><button aria-label="Uno menos" onclick="cantFichaMerma(-1)">−</button>
        <input id="me-cant" inputmode="decimal" aria-label="Cantidad" value="${fmtNum(f.cantidad).replace('.',',')}" oninput="this.value=this.value.replace(/[^0-9.,]/g,'');MER.f.cantidad=parseFloat(this.value.replace(',','.'))||0;actualizarBotonMerma()">
        <button aria-label="Uno más" onclick="cantFichaMerma(1)">+</button></div>
      <div class="me-fmts">${fs.slice(0,4).map(x=>`<button class="${norm(x.nombre)===norm(f.formato)?'sel':''}" data-f="${esc(x.nombre)}" onclick="MER.f.formato=this.dataset.f;pintarFichaMerma()">${esc(x.nombre)}<small>${norm(x.nombre)===norm(a.unidad||'')?'unidad base':x.factor?'= '+fmtNum(x.factor)+' '+esc(a.unidad||''):'sin equivalencia'}</small></button>`).join('')}</div></div>
    <div class="hoja-sec"><span class="hoja-sec-t">Motivo</span>
      <div class="me-motivos-g">${MER.motivos.map(m=>`<button class="${f.motivo===m.codigo?'sel':''}" aria-label="${esc(motivoTexto(m.codigo))}" onclick="MER.f.motivo='${m.codigo}';pintarFichaMerma()">${m.codigo}</button>`).join('')}</div>
      <small class="me-motivo-txt">${f.motivo?esc(motivoTexto(f.motivo)):'Elige el código del motivo (01–11)'}</small></div>
    <div class="me-extra">
      <input type="text" id="me-nota" value="${esc(f.nota||'')}" placeholder="Nota (opcional)" oninput="MER.f.nota=this.value">
      <input type="file" id="me-foto-in" accept="image/*" capture="environment" style="display:none" onchange="fotoMerma(event)">
      ${f.fotoPrev?`<button class="btn btn-borde btn-sm me-foto-ok" onclick="MER.f.foto=null;MER.f.fotoPrev=null;pintarFichaMerma()"><img src="${f.fotoPrev}" alt=""> Quitar</button>`
        :`<button class="btn btn-borde btn-sm" onclick="$('me-foto-in').click()">${I('camera')} Foto</button>`}</div>
    <button class="btn me-anotar-b" id="me-ok" onclick="registrarMerma()" ${listo?'':'disabled'}>${I('plus')} ${listo?'Anotar '+fmtNum(f.cantidad)+' × '+esc(f.formato):'Elige el motivo'}</button>`);
}
function cantFichaMerma(d){MER.f.cantidad=Math.max(0,Math.round(((MER.f.cantidad||0)+d)*1000)/1000);pintarFichaMerma()}
function actualizarBotonMerma(){
  const b=$('me-ok'),f=MER.f;if(!b)return;const listo=!!f.motivo&&f.cantidad>0;
  b.disabled=!listo;b.innerHTML=I('plus')+' '+(listo?'Anotar '+fmtNum(f.cantidad)+' × '+esc(f.formato):f.motivo?'Indica la cantidad':'Elige el motivo');
}
async function fotoMerma(ev){
  const file=ev.target.files[0];ev.target.value='';if(!file)return;
  try{MER.f.nota=$('me-nota')?.value||MER.f.nota;MER.f.foto=await reducirImagen(file,1280);MER.f.fotoPrev=URL.createObjectURL(MER.f.foto);pintarFichaMerma()}
  catch(e){toast(e.message||'No se pudo leer la foto',true)}
}
function nuevoIdMerma(){return crypto.randomUUID?crypto.randomUUID():'10000000-1000-4000-8000-100000000000'.replace(/[018]/g,c=>(c^crypto.getRandomValues(new Uint8Array(1))[0]&15>>c/4).toString(16))}
function colaMermas(){return R?lsGet('mermas_cola_'+R.id,[]):[]}
async function registrarMerma(){
  const a=MER.sel,f=MER.f;if(!a)return;
  if(!(f.cantidad>0))return toast('Indica la cantidad',true);
  if(!f.motivo)return toast('Elige el motivo',true);
  // Cada apunte lleva su propio id: dos zonas anotando a la vez nunca se pisan, y un reenvío no se duplica
  const p={cliente_id:nuevoIdMerma(),restaurante_id:R.id,articulo_id:a.id,nombre:a.nombre,cantidad:f.cantidad,formato:f.formato,factor:factorDe(a,f.formato),
    motivo:f.motivo,zona:DEV.origen||null,persona:DEV.persona||null,nota:(f.nota||'').trim()||null,caducidad_id:f.caducidad_id||null,fecha:new Date().toISOString()};
  const b=$('me-ok');if(b)b.disabled=true;
  try{
    if(f.foto){
      const ruta=`${R.id}/${Date.now()}-${Math.random().toString(36).slice(2,8)}.jpg`;
      const up=await sb.storage.from('mermas').upload(ruta,f.foto,{contentType:'image/jpeg'});
      if(up.error)throw up.error;
      p.foto_url=sb.storage.from('mermas').getPublicUrl(ruta).data.publicUrl;
    }
    const{data,error}=await sb.rpc('merma_registrar',{p});
    if(error)throw error;
    toast(data&&data.sumado?`${I('check')} Sumado a la línea de ${esc(a.nombre)} (${esc(motivoTexto(f.motivo))}): ahora ${fmtNum(data.cantidad)} ${esc(f.formato)}`
      :`${I('check')} Anotado: ${fmtNum(f.cantidad)} ${esc(f.formato)} de ${esc(a.nombre)} · ${esc(motivoTexto(f.motivo))}`);
  }catch(e){
    if(!esRed(e)){if(b)b.disabled=false;return toast(e.message||String(e),true)}
    const cola=colaMermas();cola.push(p);lsSet('mermas_cola_'+R.id,cola);
    toast(`${I('wifi-off')} Sin conexión: se enviará sola al volver la red`+(f.foto?' (sin la foto)':''),true);
  }
  cerrarHoja();MER.sel=null;MER.f={};MER.frecT=0;
  await cargarJornadaMermas();pintarAnotar();
}
async function enviarColaMermas(){
  if(!R||MER.enviando)return;const k='mermas_cola_'+R.id;let cola=lsGet(k,[]);if(!cola.length)return;
  MER.enviando=true;
  while(cola.length){
    const{error}=await sb.rpc('merma_registrar',{p:cola[0]});
    if(error&&esRed(error))break;
    if(error)toast('Una merma guardada sin conexión no se pudo enviar: '+error.message,true);
    cola.shift();lsSet(k,cola);
  }
  MER.enviando=false;
}
window.addEventListener('online',()=>{if(R)enviarColaMermas().then(()=>{if(UI.tab===8)cargarMermas()})});
function mermaDesdeCaducidad(c){
  UI.modulo='mermas';goTab(8);subMermas('anotar');
  const a=articuloPorTexto(c.producto||'');
  if(a)setTimeout(()=>abrirFichaMerma(a.id,{cantidad:Number(c.cantidad)||1,caducidad_id:c.id,nota:c.lote?'Lote '+c.lote:''}),300);
  else toast('«'+c.producto+'» no está en el catálogo maestro: búscalo y anótalo a mano',true);
}
// Escáner: busca el artículo por código de barras, ID SAP o código y abre su ficha
function escanearMerma(){
  ESC.destino=code=>{
    const t=String(code).trim(),a=(DB.articulos||[]).find(x=>String(x.codigo_barras||'')===t||String(x.id_sap||'')===t||String(x.codigo||'')===t);
    if(!a){mensajeEscaner(`${I('alert')} ${esc(t)}: no está en el catálogo`,false);return}
    ESC.destino=null;$('dlg-botones').querySelector('button')?.click();setTimeout(()=>abrirFichaMerma(a.id),150);
  };
  abrirEscanerSimple('Escanear artículo','Apunta al código de barras o escribe el ID SAP.');
}

// ---------- Libreta de hoy ----------
function aportesDe(mid){return (MER.aportes||[]).filter(x=>x.merma_id===mid&&!x.anulado_at)}
function personasDe(m){const L=aportesDe(m.id);const P=[...new Set(L.map(x=>x.persona||corto86(x.creado_por||'')).filter(Boolean))];return P.length?P:[m.persona||corto86(m.creado_por||'')]}
function pintarLibreta(){
  const c=$('me-libreta');if(!c)return;
  const j=MER.jornada,cerrada=j&&j.estado==='cerrada',L=MER.lista.filter(m=>!m.anulada_at),cola=colaMermas();
  const personas=new Set((MER.aportes||[]).filter(x=>!x.anulado_at).map(x=>x.persona||x.creado_por)).size||new Set(L.map(m=>m.persona||m.creado_por)).size;
  const fecha=new Date().toLocaleDateString('es-ES',{weekday:'long',day:'numeric',month:'numeric'});
  // Mi zona primero; dentro, lo último tocado arriba
  const zonas=[...new Set(L.map(m=>m.zona||'Sin zona'))].sort((x,y)=>(mismaZona(y,DEV.origen||'')-mismaZona(x,DEV.origen||''))||x.localeCompare(y,'es'));
  const ultima=m=>{const A=aportesDe(m.id);return A.length?A[A.length-1].fecha:m.fecha};
  const linea=m=>{const A=aportesDe(m.id),P=personasDe(m);return `<div class="me-linea">
      <span class="me-cod" title="${esc(motivoTexto(m.motivo))}" aria-label="${esc(motivoTexto(m.motivo))}">${esc(m.motivo)}</span>
      <button class="me-linea-txt" onclick="verLineaMerma('${m.id}')"><b>${esc(m.nombre)}</b>
        <small>${esc(P.join(', '))}${A.length>1?' · '+A.length+' aportaciones':''} · ${horaES(ultima(m))}${A.some(x=>x.nota)?' · '+I('note'):''}${A.some(x=>x.foto_url)?' · '+I('camera'):''}</small></button>
      <span class="me-linea-cant"><b>${fmtNum(m.cantidad)}</b><small>${esc(m.formato||'')}</small></span></div>`};
  c.innerHTML=`<div class="me-estado ${cerrada?'cerrada':''}">
      <span class="me-estado-ico">${I(cerrada?'lock':'note')}</span>
      <span><b>${!j?'Sin mermas hoy':cerrada?'Jornada cerrada'+(j.cerrada_at?' a las '+horaES(j.cerrada_at):''):'Jornada abierta'}</b>
      <small>${!j?'La libreta se abre sola con la primera merma.':cerrada?(j.automatico?'Cierre automático':'Cerrada por '+esc(j.cerrada_por||''))+(j.enviada_at?' · enviada':' · falta enviarla'):'Libreta compartida: en tu zona, el mismo artículo con el mismo motivo se suma a su línea.'}</small></span></div>
    <p class="muted me-fecha">${esc(fecha.charAt(0).toUpperCase()+fecha.slice(1))}</p>
    ${L.length?`<div class="me-totales"><div><b>${L.length}</b><small>${L.length===1?'línea':'líneas'}</small></div><div><b>${personas}</b><small>${personas===1?'persona':'personas'}</small></div><div><b>${zonas.length}</b><small>${zonas.length===1?'zona':'zonas'}</small></div></div>`:''}
    ${cola.length?`<p class="me-aviso">${I('wifi-off')} ${cola.length} ${cola.length===1?'merma pendiente':'mermas pendientes'} de enviar desde este dispositivo</p>`:''}
    ${zonas.map(z=>`<h3 class="sec-t me-zona-t">${I('pin')} ${esc(z)}${mismaZona(z,DEV.origen||'')?' <span class="badge b-az">tu zona</span>':''}</h3>
      <div class="me-lineas">${L.filter(m=>(m.zona||'Sin zona')===z).sort((x,y)=>new Date(ultima(y))-new Date(ultima(x))).map(linea).join('')}</div>`).join('')
      ||'<div class="empty">Nada anotado todavía.</div>'}
    <div class="me-pie">${j&&!cerrada?`<button class="btn me-anotar-b" onclick="cerrarJornadaMermas()" ${L.length?'':'disabled'}>${I('lock')} Cerrar jornada</button>
        <small class="muted">Se cierra para todas las zonas. Si nadie la cierra, se cierra sola al abrir la app otro día.</small>`
      :cerrada?`<div class="me-pie-g"><button class="btn btn-borde" onclick="excelJornada('${j.id}')">${I('download')} Excel SAP</button>
        <button class="btn me-anotar-b" onclick="correoJornada('${j.id}')">${I('mail')} Enviar por correo</button></div>
        <small class="muted">${R.correo_mermas?'Se descarga el Excel y se abre el correo para '+esc(R.correo_mermas):'Sin correo de mermas: ponlo en Ajustes'}</small>`:''}</div>`;
}
// Detalle de una línea: quién aportó cuánto; quitar una aportación o anular la línea
async function verLineaMerma(id,hist){
  let m=(hist?MER.lineasHist:MER.lista).find(x=>x.id===id)||MER.lista.find(x=>x.id===id);if(!m)return;
  let A=(MER.aportes||[]).filter(x=>x.merma_id===id);
  if(hist||!A.length){const r=await sb.from('mermas_aportes').select('*').eq('merma_id',id).order('fecha');A=r.data||[]}
  const abierta=!hist&&MER.jornada&&MER.jornada.id===m.jornada_id&&MER.jornada.estado==='abierta'&&!m.anulada_at;
  const v=await dialogo({html:`<b>${esc(m.nombre)}</b><div style="text-align:left;margin-top:10px;font-size:14px;line-height:1.55">
      <b>${fmtNum(m.cantidad)} ${esc(m.formato||'')}</b>${m.factor?` (= ${fmtNum(cantidadBase(m.cantidad,m.factor))} ${esc(m.unidad||'')})`:''} · ${esc(motivoTexto(m.motivo))} · ${esc(m.zona||'—')}<br>
      ${m.id_sap?'ID SAP '+esc(m.id_sap)+'<br>':''}
      ${m.anulada_at?`<span class="rojo">Anulada ${fechaCorta(m.anulada_at)} por ${esc(corto86(m.anulada_por||''))}${m.anulada_motivo?': '+esc(m.anulada_motivo):''}</span><br>`:''}
      <div class="me-aportes">${A.map(x=>`<div class="me-aporte ${x.anulado_at?'quitado':''}"><span><b>+${fmtNum(x.cantidad)}</b> ${esc(x.persona||corto86(x.creado_por||''))} · ${horaES(x.fecha)}
          ${x.nota?'<br><small>'+I('note')+' '+esc(x.nota)+'</small>':''}${x.anulado_at?'<br><small class="rojo">Quitada por '+esc(corto86(x.anulado_por||''))+(x.anulado_motivo?': '+esc(x.anulado_motivo):'')+'</small>':''}
          ${x.foto_url?`<img class="foto-grande" src="${esc(x.foto_url)}" alt="" style="margin-top:6px">`:''}</span>
          ${abierta&&!x.anulado_at?`<button class="btn-link rojo" onclick="quitarAporte('${x.id}')">Quitar</button>`:''}</div>`).join('')||'<p class="muted">Sin detalle de aportaciones.</p>'}</div></div>`,
    botones:[...(abierta||(hist&&!m.anulada_at)?[{texto:'Anular la línea',valor:'anular',clase:'btn-rojo-b'}]:[]),{texto:'Cerrar',valor:null,clase:'btn-azul'}]});
  if(v==='anular')anularMerma(id,hist);
}
async function quitarAporte(aid){
  const x=(MER.aportes||[]).find(a=>a.id===aid);
  $('dlg-botones').querySelector('button:last-child')?.click();
  const motivo=await pedirTexto(`¿Quitar ${x?fmtNum(x.cantidad):''} de ${x?esc(x.persona||''):''} de esta línea? Puedes decir por qué (opcional).`,'');if(motivo===null)return;
  const{data,error}=await sb.rpc('aporte_quitar',{p_aporte:aid,p_motivo:motivo});
  if(error)return toast(error.message,true);
  toast(data&&data.anulada?'Aportación quitada: la línea queda vacía y anulada':'Aportación quitada: la línea queda en '+fmtNum(data?.cantidad));cargarMermas();
}
async function anularMerma(id,hist){
  const m=(hist?MER.lineasHist:MER.lista).find(x=>x.id===id)||MER.lista.find(x=>x.id===id);if(!m)return;
  const n=aportesDe(id).length;
  const motivo=await pedirTexto(`¿Anular la línea entera (${fmtNum(m.cantidad)} ${m.formato||''} de ${m.nombre}${n>1?', '+n+' aportaciones':''})? Puedes decir por qué (opcional).`,'');if(motivo===null)return;
  const{error}=await sb.rpc('merma_anular',{p_id:id,p_motivo:motivo});
  if(error)return toast(error.message,true);
  toast('Línea anulada');hist?cargarHistoricoMermas():cargarMermas();
}
async function cerrarJornadaMermas(){
  const j=MER.jornada;if(!j)return;
  const n=MER.lista.filter(m=>!m.anulada_at).length;
  if(!await confirmar(`¿Cerrar la jornada con ${n} ${n===1?'merma':'mermas'}? Pasa al histórico para todas las zonas y ya no se puede corregir. Lo que se anote después irá a una jornada nueva.`,'Cerrar jornada'))return;
  const{error}=await sb.rpc('jornada_cerrar',{p_jornada:j.id,p_persona:DEV.persona||null});
  if(error)return toast(error.message,true);
  toast(I('lock')+' Jornada cerrada');cargarMermas();
}

// ---------- Excel SAP y correo ----------
async function filasJornada(jid){
  const L=await cargarTodasLasFilas(()=>sb.from('mermas').select('*').eq('jornada_id',jid).is('anulada_at',null).order('zona').order('fecha').order('id'));
  const ids=L.map(m=>m.id);
  const A=ids.length?await cargarTodasLasFilas(()=>sb.from('mermas_aportes').select('*').in('merma_id',ids).is('anulado_at',null).order('fecha').order('id')):[];
  const de=id=>A.filter(x=>x.merma_id===id);
  const centro=R.centro_sap||'';
  return L.map(m=>({'ID SAP':m.id_sap||'','Código Producto':m.codigo||'','Producto':m.nombre,'Área':m.zona||'','Cantidad':Number(m.cantidad),'Formato':m.formato||'',
    'Código Motivo':m.motivo,'Motivo':(MER.motivos.find(x=>x.codigo===m.motivo)||{}).descripcion||'','Cantidad en unidad base':cantidadBase(m.cantidad,m.factor),'Unidad':m.unidad||'',
    'Centro SAP':centro,'Fecha':isoDe(new Date(m.fecha)),'Hora':horaES(m.fecha),
    'Personas':[...new Set(de(m.id).map(x=>x.persona||corto86(x.creado_por||'')).filter(Boolean))].join(', ')||m.persona||'',
    'Aportaciones':de(m.id).length||1,'Nota':de(m.id).map(x=>x.nota).filter(Boolean).join(' · ')||m.nota||'','Foto':de(m.id).map(x=>x.foto_url).filter(Boolean).join(' ')||m.foto_url||''}));
}
async function excelJornada(jid,sinMarcar){
  const j=(MER.jornadas||[]).find(x=>x.id===jid)||MER.jornada;
  const filas=await filasJornada(jid);
  if(!filas.length){toast('Esta jornada no tiene mermas',true);return false}
  const nombre=`Mermas_${R.nombre}_${j?.fecha||isoDe(new Date())}.xlsx`;
  if(!descargarExcel(nombre,'Mermas',filas,[14,16,34,12,10,12,13,26,14,10,12,11,7,22,12,28,30]))return false;
  if(!sinMarcar){const{error}=await sb.rpc('jornada_enviada',{p_jornada:jid});if(error)toast(error.message,true)}
  return true;
}
async function correoJornada(jid){
  const j=(MER.jornadas||[]).find(x=>x.id===jid)||MER.jornada;
  if(!await excelJornada(jid))return;
  const fecha=j?.fecha?new Date(j.fecha+'T12:00').toLocaleDateString('es-ES'):'';
  const asunto=encodeURIComponent(`Mermas ${R.nombre} — ${fecha}`);
  const cuerpo=encodeURIComponent(`Adjunto el registro de mermas de ${R.nombre} del día ${fecha}.\n\nEl Excel se ha descargado en este dispositivo: adjúntalo a este correo.`);
  toast(I('mail')+' Abriendo el correo: adjunta el Excel descargado');
  setTimeout(()=>{location.href=`mailto:${encodeURIComponent(R.correo_mermas||'')}?subject=${asunto}&body=${cuerpo}`},800);
  setTimeout(cargarMermas,1500);
}

// ---------- Histórico ----------
async function cargarHistoricoMermas(){
  const dias={'7d':7,'30d':30,'90d':90,'ano':365}[MER.periodo]||30,desde=new Date();desde.setDate(desde.getDate()-dias);
  try{
    const{data,error}=await sb.from('mermas_jornadas').select('*').eq('restaurante_id',R.id).gte('fecha',isoDe(desde)).order('fecha',{ascending:false}).order('abierta_at',{ascending:false});
    if(error)throw error;MER.jornadas=data||[];
    const ids=MER.jornadas.map(j=>j.id);
    MER.lineasHist=ids.length?await cargarTodasLasFilas(()=>sb.from('mermas').select('*').in('jornada_id',ids).order('fecha').order('id')):[];
  }catch(e){MER.jornadas=[];MER.lineasHist=[];if(!esRed(e))toast('Error: '+(e.message||e),true)}
  pintarHistoricoMermas();
}
function pintarHistoricoMermas(){
  const c=$('me-historico');if(!c)return;
  const per=[['7d','7 días'],['30d','30 días'],['90d','3 meses'],['ano','Último año']];
  c.innerHTML=`<div class="chips">${per.map(([k,t])=>`<button class="chip ${MER.periodo===k?'active':''}" onclick="MER.periodo='${k}';cargarHistoricoMermas()">${t}</button>`).join('')}</div>
    ${MER.jornadas.map(j=>{
      const L=(MER.lineasHist||[]).filter(m=>m.jornada_id===j.id),V=L.filter(m=>!m.anulada_at),open=MER.abiertas.has(j.id);
      const pm={};V.forEach(m=>pm[m.motivo]=(pm[m.motivo]||0)+1);
      const est=j.estado==='abierta'?'<span class="badge b-am">Abierta</span>':j.enviada_at?'<span class="badge b-v">Enviada</span>':'<span class="badge b-az">Cerrada · sin enviar</span>';
      return `<div class="card me-jor">
        <button class="me-jor-cab" onclick="MER.abiertas.has('${j.id}')?MER.abiertas.delete('${j.id}'):MER.abiertas.add('${j.id}');pintarHistoricoMermas()" aria-expanded="${open}">
          <span><b>${new Date(j.fecha+'T12:00').toLocaleDateString('es-ES',{weekday:'short',day:'2-digit',month:'2-digit',year:'numeric'})}</b>
          <small>${V.length} ${V.length===1?'merma':'mermas'}${j.cerrada_at?' · '+(j.automatico?'cierre automático':'cerrada por '+esc(j.cerrada_por||'')):''}${j.enviada_at?' · enviada por '+esc(corto86(j.enviada_por||'')):''}</small>
          <small>${Object.entries(pm).sort().map(([k,n])=>`<span class="me-cod-s">${k}</span>×${n}`).join(' ')}</small></span>
          ${est}</button>
        ${open?`<div class="me-lineas">${L.map(m=>`<div class="me-linea ${m.anulada_at?'anulada':''}"><span class="me-cod">${esc(m.motivo)}</span>
            <button class="me-linea-txt" onclick="verLineaMerma('${m.id}',true)"><b>${esc(m.nombre)}</b><small>${esc(m.zona||'—')} · ${horaES(m.fecha)}${m.anulada_at?' · <span class="rojo">anulada</span>':''}</small></button><span class="me-linea-cant"><b>${fmtNum(m.cantidad)}</b><small>${esc(m.formato||'')}</small></span></div>`).join('')||'<div class="empty">Sin mermas.</div>'}</div>
          ${j.estado==='cerrada'&&V.length?`<div class="me-pie-g"><button class="btn btn-borde btn-sm" onclick="excelJornada('${j.id}')">${I('download')} Excel SAP</button><button class="btn btn-azul btn-sm" onclick="correoJornada('${j.id}')">${I('mail')} Enviar por correo</button></div>`:''}`:''}
      </div>`}).join('')||'<div class="empty">No hay jornadas en este periodo.</div>'}`;
}
// ---------- Ajustes de Mermas: correo del restaurante y motivos 01–11 ----------
async function htmlAjustesMermas(){
  const P=UI.P||{};
  if(!MER.motivos.length){const{data}=await sb.from('mermas_motivos').select('*').order('codigo');MER.motivos=data||[]}
  const maestro=!!UI.rol?.superadmin;
  return `<h3 class="sec-t">Mermas</h3>
    ${P.personalizar?`<div class="card card-pad"><div class="cfg-row"><label for="aj-correo-mermas">Correo al que se envían las mermas de ${esc(R.nombre)} (varios, separados por coma)</label>
      <div style="display:flex;gap:8px"><input type="email" id="aj-correo-mermas" value="${esc(R.correo_mermas||'')}" placeholder="mermas@ejemplo.com" style="flex:1">
      <button class="btn btn-azul btn-sm" onclick="guardarCorreoMermas()">Guardar</button></div></div></div>`:''}
    <div class="card"><div class="lrow"><span class="nom"><b>Motivos de merma</b><br><small class="muted">Los códigos 01–11 son los de SAP. ${maestro?'La descripción es opcional y la ven todos los restaurantes.':'Solo el maestro cambia las descripciones.'}</small></span></div>
      ${MER.motivos.map(m=>`<div class="lrow me-mot-row"><span class="me-cod">${m.codigo}</span>
        ${maestro?`<input type="text" value="${esc(m.descripcion||'')}" placeholder="Descripción del motivo ${m.codigo} (opcional)" aria-label="Descripción del motivo ${m.codigo}" onchange="guardarMotivoMerma('${m.codigo}',this.value)">`:`<span class="nom">${esc(m.descripcion||'Sin descripción')}</span>`}</div>`).join('')}</div>`;
}
async function guardarCorreoMermas(){
  const c=$('aj-correo-mermas').value.trim();
  const{error}=await sb.rpc('restaurante_correo_mermas',{p_restaurante:R.id,p_correo:c});
  if(error)return toast(error.message,true);
  R.correo_mermas=c.toLowerCase()||null;toast(I('check')+' Correo de mermas guardado');
}
async function guardarMotivoMerma(cod,desc){
  const{error}=await sb.rpc('motivo_merma_guardar',{p_codigo:cod,p_descripcion:desc});
  if(error)return toast(error.message,true);
  const m=MER.motivos.find(x=>x.codigo===cod);if(m)m.descripcion=desc.trim()||null;
  toast(I('check')+' Motivo '+cod+' guardado');
}
