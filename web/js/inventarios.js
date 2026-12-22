// =====================================================================
//  Módulo Inventarios
//  Ubicación → Área → artículos. Un inventario completo abierto por ubicación, o varios
//  parciales a la vez si no comparten área (v27). Cada uno, contado en directo desde varios dispositivos (y sin conexión),
//  abierto → en revisión → cerrado. Al cerrar se descarga el Excel para SAP.
// =====================================================================

// Un artículo puede contarse en varias áreas de la misma ubicación. Cada fila del surtido (ubicacion_articulos.id)
// es una cuenta aparte: «k» es ese id y las líneas del recuento se enlazan por artículo + área.
const INV={ubics:[],surtido:[],inv:null,abiertos:[],lineas:new Map(),previo:null,canal:null,timers:{},sub:'recuento',area:null,filtro:'todos',busca:''};
const ESTADO_INV={abierto:['Abierto','b-v'],revision:['En revisión','b-am'],cerrado:['Cerrado','b-az'],anulado:['Anulado','b-r']};

const areaInvDe=x=>x.area||'General';
function claveLinea(l){const x=INV.surtido.find(s=>s.articulo_id===l.articulo_id&&areaInvDe(s)===l.area);return x?x.id:'l:'+l.id}
function filaSurtido(k){return INV.surtido.find(x=>x.id===k)}
function subInventario(v){
  INV.sub=v;
  $('iv-st-rec').classList.toggle('on',v==='recuento');$('iv-st-hist').classList.toggle('on',v==='historico');
  $('iv-recuento').style.display=v==='recuento'?'block':'none';$('iv-historico').style.display=v==='historico'?'block':'none';
  if(v==='historico')cargarHistoricoInv();else cargarInventario();
}
// Cada carga lleva un número: si mientras tanto se elige otro restaurante u otra ubicación, la respuesta antigua se descarta
// (si no, bajo «Reserva Ibérica» podían quedarse los productos de Beercode).
let invCarga=0;
// Al cambiar de restaurante: se envía lo que quede por enviar y no queda en pantalla nada del anterior
function soltarInv(){
  invCarga++;enviarColaInv();
  Object.values(INV.timers).forEach(clearTimeout);INV.timers={};
  if(INV.canal){sb.removeChannel(INV.canal);INV.canal=null}
  Object.assign(INV,{ubics:[],ubic:null,surtido:[],inv:null,abiertos:[],lineas:new Map(),previo:null,area:null,busca:'',filtro:'todos',hist:null,fHist:''});
  ['iv-recuento','iv-historico'].forEach(id=>{if($(id))$(id).innerHTML='<div class="empty">Cargando…</div>'});
  const d=$('dot-inv');if(d)d.style.display='none';
}
function cambiaRestInv(){soltarInv();if(INV.sub==='historico')cargarHistoricoInv();else cargarInventario()}
async function cargarInventario(){
  if(!RM||!(UI.P||{}).inventarios)return;
  const rest=RM,n=++invCarga,vieja=()=>n!==invCarga;
  pintarRestsAlm('iv-rests','cambiaRestInv');
  // Almacén: la ubicación «Almacen» del Excel con sus áreas; si el restaurante no la tiene, el surtido de pedidos
  if(enAlm()){
    try{
      const{data:uid,error}=await sb.rpc('almacen_ubicacion',{p_restaurante:rest.id});
      if(error)throw error;
      const{data:u}=await sb.from('ubicaciones').select('*').eq('id',uid).maybeSingle();
      if(vieja())return;
      INV.ubics=u?[u]:[];lsSet('inv_ubics_alm_'+rest.id,INV.ubics);
    }catch(e){if(vieja())return;INV.ubics=lsGet('inv_ubics_alm_'+rest.id,[]);if(!esRed(e))return toast('Error: '+(e.message||e),true)}
    INV.ubic=(INV.ubics[0]||{}).id||null;
    return cargarUbicacionInv();
  }
  try{
    const{data,error}=await sb.from('ubicaciones').select('*').eq('restaurante_id',rest.id).eq('activo',true).order('orden').order('nombre');
    if(vieja())return;
    if(error)throw error;
    INV.ubics=(data||[]).filter(u=>!u.del_almacen);lsSet('inv_ubics_'+rest.id,INV.ubics);
  }catch(e){if(vieja())return;INV.ubics=lsGet('inv_ubics_'+rest.id,[]);if(!esRed(e))return toast('Error: '+(e.message||e),true)}
  const ult=lsGet('inv_ubic_'+rest.id,'');
  if(!INV.ubics.some(u=>u.id===INV.ubic))INV.ubic=(INV.ubics.find(u=>u.id===ult)||INV.ubics[0]||{}).id||null;
  await cargarUbicacionInv();
}
async function elegirUbicacionInv(id){enviarColaInv();Object.values(INV.timers).forEach(clearTimeout);INV.timers={};INV.ubic=id;lsSet('inv_ubic_'+RM.id,id);INV.area=null;INV.busca='';const b=$('iv-busca');if(b)b.value='';await cargarUbicacionInv()}
async function cargarUbicacionInv(){
  const n=++invCarga,vieja=()=>n!==invCarga;
  INV.inv=null;INV.abiertos=[];INV.lineas=new Map();INV.previo=null;INV.surtido=[];
  if(INV.canal){sb.removeChannel(INV.canal);INV.canal=null}
  if(!INV.ubic)return renderInventario();
  const ck='inv_datos_'+INV.ubic;
  try{
    const[s,i]=await Promise.all([
      cargarTodasLasFilas(()=>sb.from('ubicacion_articulos').select('id,area,orden,formato,articulo_id,articulos(*)').eq('ubicacion_id',INV.ubic).order('orden').order('area').order('id')),
      sb.from('inventarios').select('*').eq('ubicacion_id',INV.ubic).in('estado',['abierto','revision']).order('creado')]);
    if(vieja())return;
    if(i.error)throw i.error;
    INV.surtido=s.filter(x=>x.articulos&&x.articulos.activo!==false);INV.abiertos=i.data||[];
    INV.inv=invElegido();
    if(!INV.inv&&INV.abiertos.length)await contarAbiertos();
    if(vieja())return;
    if(INV.inv){
      const L=await cargarTodasLasFilas(()=>sb.from('inventario_lineas').select('*').eq('inventario_id',INV.inv.id).order('id'));
      if(vieja())return;
      L.forEach(l=>INV.lineas.set(claveLinea(l),l));
    }
    lsSet(ck,{surtido:INV.surtido,inv:INV.inv,abiertos:INV.abiertos,lineas:[...INV.lineas.values()]});
  }catch(e){
    if(vieja())return;
    const c=lsGet(ck,null);if(!c||!esRed(e)){toast('Error: '+(e.message||e),true);return renderInventario()}
    INV.surtido=c.surtido;INV.inv=c.inv;INV.abiertos=c.abiertos||(c.inv?[c.inv]:[]);(c.lineas||[]).forEach(l=>INV.lineas.set(claveLinea(l),l));
    toast('Sin conexión: trabajando con lo guardado en este dispositivo',true);
  }
  aplicarColaInv();
  if(INV.inv)suscribirInv();else suscribirAbiertos();
  renderInventario();
  enviarColaInv();
}
// Con varios parciales abiertos, este dispositivo entra en el que eligió (o empezó). Un completo es de todos: se entra solo.
// Si no eligió ninguno, no se abre el de otra persona: se enseña qué se está contando y qué áreas quedan libres.
function invElegido(){
  const id=lsGet('inv_elegido_'+INV.ubic,'');
  return INV.abiertos.find(x=>x.tipo!=='parcial')||INV.abiertos.find(x=>x.id===id)||null;
}
async function contarAbiertos(){
  const L=await cargarTodasLasFilas(()=>sb.from('inventario_lineas').select('id,inventario_id,persona,actualizado_por').in('inventario_id',INV.abiertos.map(x=>x.id)).order('id'));
  INV.abiertos.forEach(x=>{const M=L.filter(l=>l.inventario_id===x.id);x.n=M.length;x.quien=[...new Set(M.map(l=>l.persona||corto86(l.actualizado_por||'')).filter(Boolean))]});
}
function suscribirAbiertos(){
  const ubic=INV.ubic;let t;
  INV.canal=sb.channel('invs-'+ubic).on('postgres_changes',{event:'*',schema:'public',table:'inventarios',filter:'ubicacion_id=eq.'+ubic},()=>{
    clearTimeout(t);t=setTimeout(()=>{if(INV.ubic===ubic&&!INV.inv)cargarUbicacionInv()},300)}).subscribe();
}
function entrarInv(id){lsSet('inv_elegido_'+INV.ubic,id);INV.area=null;INV.busca='';cargarUbicacionInv()}
// Deja este inventario abierto (lo contado se guarda) para contar otra área aparte
async function salirInv(){
  const inv=INV.inv;if(!inv)return;
  Object.values(INV.timers).forEach(clearTimeout);INV.timers={};
  for(let i=0;INV.enviando&&i<50;i++)await new Promise(r=>setTimeout(r,100));
  await enviarColaInv();if(INV.inv?.id!==inv.id)return;
  if(Object.keys(lsGet('inv_cola_'+inv.id,{})).length)return toast('Hay cambios sin enviar: espera a tener conexión',true);
  entrarInv('');
}
// Áreas que no está contando ningún inventario abierto
function areasLibresInv(){const O=new Set(INV.abiertos.flatMap(x=>x.areas||[]));return [...new Set(INV.surtido.map(areaInvDe))].filter(a=>!O.has(a))}
function htmlAbiertosInv(ubic){
  const L=areasLibresInv();
  return `<div class="card bi-lista"><h3>${I('users')} Se está contando en ${esc(ubic.nombre||'')}</h3>
      ${INV.abiertos.map(x=>`<div class="bi-fila"><span class="bi-txt"><b>${esc((x.areas||[]).join(', '))}</b><small>${x.quien&&x.quien.length?esc(x.quien.join(', ')):'Empezado por '+esc(corto86(x.creado_por||''))} · desde ${fechaCorta(x.creado)}${x.n!=null?' · '+x.n+(x.n===1?' línea contada':' líneas contadas'):''}${x.estado==='revision'?' · en revisión':''}</small></span>
        <button class="btn btn-borde btn-sm" onclick="entrarInv('${x.id}')">Entrar</button></div>`).join('')}</div>
    <div class="card card-pad iv-empezar">${L.length?`<h3>¿Vas a contar otra área?</h3><p class="muted">Quedan libres: ${esc(L.join(', '))}. Tu recuento va aparte y se cierra por separado.</p>
      <button class="btn btn-azul" onclick="empezarInventario('parcial')">${I('clipboard')} Contar otra área</button>`:'<h3>Todas las áreas se están contando</h3><p class="muted">Entra en una de ellas para ayudar.</p>'}</div>`;
}
function suscribirInv(){
  INV.canal=sb.channel('inv-'+INV.inv.id)
    .on('postgres_changes',{event:'*',schema:'public',table:'inventario_lineas',filter:'inventario_id=eq.'+INV.inv.id},p=>{
      const l=p.new&&p.new.articulo_id?p.new:null;
      // Al borrar, la base solo manda el id de la línea
      const k=l?claveLinea(l):([...INV.lineas].find(([,x])=>p.old&&x.id===p.old.id)||[])[0];
      if(!k||INV.timers[k])return;                       // este dispositivo lo está editando
      if(p.eventType==='DELETE')INV.lineas.delete(k);else INV.lineas.set(k,l);
      const el=document.activeElement;if(el&&el.id==='ivq_'+k)return;
      pintarFilaInv(k);pintarProgresoInv();
    })
    .on('postgres_changes',{event:'UPDATE',schema:'public',table:'inventarios',filter:'id=eq.'+INV.inv.id},p=>{
      if(!p.new)return;const antes=INV.inv.estado,areas=INV.inv.tipo+JSON.stringify(INV.inv.areas);INV.inv=p.new;INV.abiertos=INV.abiertos.map(x=>x.id===p.new.id?p.new:x);
      if(p.new.estado===antes&&p.new.tipo+JSON.stringify(p.new.areas)!==areas)return renderInventario();   // otro dispositivo ha añadido áreas
      if(p.new.estado!==antes){toast('Inventario '+ESTADO_INV[p.new.estado][0].toLowerCase()+(p.new.estado==='cerrado'&&p.new.cerrado_por?' por '+p.new.cerrado_por:''));
        if(p.new.estado==='cerrado'||p.new.estado==='anulado')cargarUbicacionInv();else renderInventario()}
    })
    .subscribe();
}

// ---------- Pintar ----------
function areasInv(){
  let a=[...new Set(INV.surtido.map(x=>x.area||'General'))];
  if(INV.inv&&INV.inv.tipo==='parcial'&&INV.inv.areas&&INV.inv.areas.length)a=a.filter(x=>INV.inv.areas.includes(x));
  return a;
}
function surtidoInv(){const A=new Set(areasInv());return INV.surtido.filter(x=>A.has(x.area||'General'))}
function renderInventario(){
  const c=$('iv-recuento');if(!c)return;
  if(!INV.ubics.length&&enAlm()){c.innerHTML=`<div class="empty"><span class="ico">${I('clipboard')}</span>${esc(RM.nombre)} no tiene todavía productos que contar en el almacén.</div>`;return}
  if(!INV.ubics.length){
    c.innerHTML=`<div class="empty"><span class="ico">${I('clipboard')}</span>No hay ubicaciones de inventario en ${esc(RM.nombre)}.<br>
      ${(UI.P||{}).catalogo?`<button class="btn btn-azul btn-sm" style="margin:14px auto 0" onclick="goTab(3)">Crear ubicaciones en Ajustes</button>`:'Pide al responsable que las cree en Ajustes.'}</div>`;return;
  }
  const chips=enAlm()?'':`<div class="chips">${INV.ubics.map(u=>`<button class="chip ${u.id===INV.ubic?'active':''}" onclick="elegirUbicacionInv('${u.id}')">${esc(u.nombre)}</button>`).join('')}</div>`;
  const ubic=INV.ubics.find(u=>u.id===INV.ubic)||{};
  if(!INV.inv){
    const dot=$('dot-inv');if(dot)dot.style.display='none';
    if(INV.abiertos.length){c.innerHTML=chips+htmlAbiertosInv(ubic);return}
    const areas=[...new Set(INV.surtido.map(x=>x.area||'General'))];
    c.innerHTML=chips+(INV.surtido.length?`<div class="card card-pad iv-empezar"><h3>${esc(ubic.nombre||'')}: no hay inventario abierto</h3>
      <p class="muted">${new Set(INV.surtido.map(x=>x.articulo_id)).size} artículos en ${areas.length} ${areas.length===1?'área':'áreas'}: ${esc(areas.join(', '))}.</p>
      <button class="btn btn-azul" onclick="empezarInventario('completo')">${I('clipboard')} Empezar inventario completo</button>
      <button class="btn btn-borde" style="margin-top:8px" onclick="empezarInventario('parcial')">Inventario parcial (elegir áreas)</button></div>`
      :enAlm()?`<div class="empty">${esc(RM.nombre)} no tiene productos que contar en el almacén.</div>`:`<div class="empty">Esta ubicación no tiene artículos.${(UI.P||{}).catalogo?'<br>Añádelos en Ajustes → Ubicaciones de inventario.':''}</div>`);
    return;
  }
  const i=INV.inv,[et,ec]=ESTADO_INV[i.estado];
  const areas=areasInv();
  if(INV.area&&!areas.includes(INV.area))INV.area=null;
  c.innerHTML=chips+`<div class="iv-barra">
      <div class="iv-barra-info"><b>Inventario ${i.tipo==='parcial'?'parcial':'completo'} · ${esc(ubic.nombre||'')}</b> <span class="badge ${ec}">${et}</span>
        <small>Empezado ${fechaCorta(i.creado)}${i.creado_por?' por '+esc(corto86(i.creado_por)):''}</small>
        <div class="iv-prog"><div id="iv-prog-bar"></div></div><small id="iv-prog-txt"></small><small id="iv-cola"></small></div>
      <div class="iv-barra-acc">
        ${i.estado==='abierto'?`<button class="btn btn-sm iv-btn-claro" onclick="estadoInv('revision')">Pasar a revisión</button>`
          :`<button class="btn btn-sm iv-btn-claro" onclick="estadoInv('abierto')">Seguir contando</button><button class="btn btn-sm iv-btn-claro" onclick="cerrarInventario()">${I('lock')} Cerrar y exportar</button>`}
        <button class="btn-link iv-anular" onclick="estadoInv('anulado')">Anular</button></div></div>
    ${i.tipo==='parcial'?`<div class="cola-aviso" id="iv-parcial"><span><b>Parcial: solo ${esc(areas.join(', '))}.</b> Las demás áreas se pueden contar aparte a la vez.</span></div>
      <div class="iv-otras"><button class="btn btn-borde btn-sm" onclick="salirInv()">${I('swap')} Contar otra área</button>${areasLibresInv().length?'<button class="btn btn-borde btn-sm" onclick="anadirAreasInv()">Añadir áreas a este</button>':''}</div>`:''}
    ${i.estado==='revision'?'<div id="iv-revision"><div class="card card-pad muted">Preparando la revisión…</div></div>':''}
    <div class="chips" id="iv-filtro">${['todos','sin','contados'].map(f=>`<button class="chip ${INV.filtro===f?'active':''}" onclick="INV.filtro='${f}';renderListaInv()">${{todos:'Todos',sin:'Sin contar',contados:'Contados'}[f]}</button>`).join('')}</div>
    <div class="chips">${areas.length>1?`<button class="chip ${!INV.area?'active':''}" onclick="INV.area=null;renderInventario()">Todas las áreas</button>`:''}${areas.map(a=>`<button class="chip ${INV.area===a?'active':''}" data-a="${esc(a)}" onclick="INV.area=this.dataset.a;renderInventario()">${esc(a)}</button>`).join('')}</div>
    <input type="search" class="buscar" id="iv-busca" placeholder="Buscar por nombre, ID SAP, código o escanear…" value="${esc(INV.busca)}" oninput="INV.busca=this.value;renderListaInv()" onkeydown="if(event.key==='Enter')escanearInv(this.value)">
    <div id="iv-lista"></div>`;
  renderListaInv();pintarProgresoInv();pintarColaInv();
  if(i.estado==='revision')pintarRevisionInv();
}
// Formatos de la fila: primero los del Excel de inventario para esa área, después los del catálogo
function formatosInv(x){
  const cat=formatosDe(x.articulos),out=[];
  [...String(x.formato||'').split(',').map(t=>t.trim()).filter(Boolean).map(n=>cat.find(f=>norm(f.nombre)===norm(n))||{nombre:n,factor:null}),...cat]
    .forEach(f=>{if(!out.some(o=>norm(o.nombre)===norm(f.nombre)))out.push(f)});
  return out;
}
function renderListaInv(){
  const L=$('iv-lista');if(!L)return;
  const q=norm(INV.busca);
  let lista=surtidoInv();
  if(q)lista=lista.filter(x=>{const a=x.articulos;return norm(a.nombre).includes(q)||norm(a.id_sap).includes(q)||norm(a.codigo).includes(q)||norm(a.codigo_barras)===q});
  else if(INV.area)lista=lista.filter(x=>(x.area||'General')===INV.area);
  if(INV.filtro==='sin')lista=lista.filter(x=>!INV.lineas.has(x.id));
  if(INV.filtro==='contados')lista=lista.filter(x=>INV.lineas.has(x.id));
  document.querySelectorAll('#iv-filtro .chip').forEach((b,ix)=>b.classList.toggle('active',['todos','sin','contados'][ix]===INV.filtro));
  if(!lista.length){L.innerHTML=`<div class="empty">${q?'Sin resultados':'Nada en este filtro'}</div>`;return}
  const porArea={};lista.forEach(x=>{const k=x.area||'General';(porArea[k]=porArea[k]||[]).push(x)});
  L.innerHTML=Object.keys(porArea).map(a=>`<div class="card iv-grupo"><div class="iv-area"><span>${esc(a)}</span><span>${porArea[a].filter(x=>INV.lineas.has(x.id)).length}/${porArea[a].length}</span></div>
    ${porArea[a].map(x=>`<div id="ivr_${x.id}">${filaInv(x)}</div>`).join('')}</div>`).join('');
}
function filaInv(x){
  const a=x.articulos,aid=x.id,l=INV.lineas.get(aid),bloq=!INV.inv||!['abierto','revision'].includes(INV.inv.estado);
  const fs=formatosInv(x),fmt=l&&l.formato?l.formato:fs[0].nombre;
  const opts=fs.map(f=>`<option ${norm(f.nombre)===norm(fmt)?'selected':''}>${esc(f.nombre)}</option>`).join('')+(fs.some(f=>norm(f.nombre)===norm(fmt))?'':`<option selected>${esc(fmt)}</option>`)+'<option value="__otro__">Otro…</option>';
  const ss=l&&l.sin_stock,val=l&&!ss?fmtNum(l.cantidad):'';
  return `<div class="iv-fila ${l?(ss?'iv-sin':'iv-ok'):''}">
    <div class="iv-txt"><b>${esc(a.nombre)}</b><small>${[a.id_sap?'SAP '+esc(a.id_sap):'',a.codigo?esc(a.codigo):'',l&&(l.persona||l.actualizado_por)&&!(l.persona?norm(l.persona)===norm(DEV.persona||''):l.actualizado_por===UI.cuenta)?'Contado por '+esc(l.persona||corto86(l.actualizado_por)):''].filter(Boolean).join(' · ')}</small></div>
    <div class="iv-ctrl">
      <select class="iv-fmt" onchange="formatoInv('${aid}',this)" ${bloq||ss?'disabled':''}>${opts}</select>
      <div class="iv-qty"><button onclick="sumarInv('${aid}',-1)" ${bloq||ss?'disabled':''}>−</button>
        <input id="ivq_${aid}" type="text" inputmode="decimal" value="${val}" placeholder="0" ${bloq||ss?'disabled':''} oninput="this.value=this.value.replace(/[^0-9.,]/g,'');ponerInv('${aid}',this.value)">
        <button onclick="sumarInv('${aid}',1)" ${bloq||ss?'disabled':''}>+</button></div>
      <button class="iv-ss ${ss?'on':''}" onclick="sinStockInv('${aid}')" ${bloq?'disabled':''} title="No hay ninguno">Sin stock</button>
    </div></div>`;
}
function pintarFilaInv(aid){const x=filaSurtido(aid),el=$('ivr_'+aid);if(x&&el)el.innerHTML=filaInv(x)}
function pintarProgresoInv(){
  const S=surtidoInv(),n=S.filter(x=>INV.lineas.has(x.id)).length,t=S.length;
  const b=$('iv-prog-bar'),tx=$('iv-prog-txt');if(!b)return;
  b.style.width=(t?Math.round(n*100/t):0)+'%';tx.textContent=`${n} de ${t} líneas contadas`;
  const dot=$('dot-inv');if(dot){dot.style.display=INV.inv?'inline-flex':'none';dot.textContent=t-n}
}

// ---------- Contar ----------
// Lo que se toca en este dispositivo queda a nombre de su persona («¿Quién eres?»)
function lineaLocal(aid){
  const x=filaSurtido(aid),l=INV.lineas.get(aid);
  const r=l?{...l}:{articulo_id:x.articulo_id,area:areaInvDe(x),cantidad:0,formato:formatosInv(x)[0].nombre,sin_stock:false};
  r.persona=DEV.persona||null;r.actualizado_por=UI.cuenta;return r;
}
function ponerInv(aid,txt){
  const n=parseFloat(String(txt).replace(',','.'));
  const l=lineaLocal(aid);
  if(txt===''||isNaN(n)){INV.lineas.delete(aid);programarInv(aid,null)}
  else{l.cantidad=Math.max(0,n);l.sin_stock=false;INV.lineas.set(aid,l);programarInv(aid,l)}
  const fila=document.querySelector('#ivr_'+aid+' .iv-fila');if(fila){fila.classList.toggle('iv-ok',INV.lineas.has(aid));fila.classList.remove('iv-sin')}
  pintarProgresoInv();
}
function sumarInv(aid,d){
  const l=lineaLocal(aid);l.cantidad=Math.max(0,Math.round(((INV.lineas.has(aid)?Number(l.cantidad):0)+d)*100)/100);l.sin_stock=false;
  INV.lineas.set(aid,l);programarInv(aid,l);pintarFilaInv(aid);pintarProgresoInv();
}
async function formatoInv(aid,sel){
  let f=sel.value;
  if(f==='__otro__'){f=await pedirTexto('Formato en el que cuentas (p. ej. Caja de 6):','');if(!f||!f.trim())return pintarFilaInv(aid);f=f.trim()}
  const l=lineaLocal(aid);l.formato=f;
  if(INV.lineas.has(aid)){INV.lineas.set(aid,l);programarInv(aid,l)}else{INV.lineas.set(aid,{...l,cantidad:0});programarInv(aid,INV.lineas.get(aid))}
  pintarFilaInv(aid);pintarProgresoInv();
}
function sinStockInv(aid){
  const l=lineaLocal(aid);
  if(INV.lineas.has(aid)&&l.sin_stock){INV.lineas.delete(aid);programarInv(aid,null)}
  else{l.sin_stock=true;l.cantidad=0;INV.lineas.set(aid,l);programarInv(aid,l)}
  pintarFilaInv(aid);pintarProgresoInv();
}
function escanearInv(txt){
  const q=norm(txt);if(!q)return;
  const casa=s=>norm(s.articulos.codigo_barras)===q||norm(s.articulos.id_sap)===q||norm(s.articulos.codigo)===q;
  // Si está en varias áreas, la que se está contando; si no, la primera sin contar
  const C=surtidoInv().filter(casa),x=C.find(s=>INV.area&&areaInvDe(s)===INV.area)||C.find(s=>!INV.lineas.has(s.id))||C[0];
  if(!x)return toast('Ese código no está en esta ubicación',true);
  INV.busca=x.articulos.nombre;$('iv-busca').value=INV.busca;renderListaInv();
  setTimeout(()=>{const i=$('ivq_'+x.id);if(i){i.focus();i.select()}},50);
}
// Envío con espera corta; si no hay red, queda en la cola del dispositivo
function programarInv(aid,l){
  clearTimeout(INV.timers[aid]);
  const cola=lsGet('inv_cola_'+INV.inv.id,{});const x=filaSurtido(aid),sitio={articulo_id:x.articulo_id,area:areaInvDe(x)};
  cola[aid]=l?{...sitio,cantidad:l.cantidad,formato:l.formato,sin_stock:!!l.sin_stock,persona:DEV.persona||null}:{...sitio,quitar:true};lsSet('inv_cola_'+INV.inv.id,cola);
  INV.timers[aid]=setTimeout(()=>{delete INV.timers[aid];enviarColaInv()},600);
  pintarColaInv();
}
async function enviarColaInv(){
  if(!INV.inv||INV.enviando)return;
  const inv=INV.inv,surtido=INV.surtido;   // aunque se cambie de restaurante, lo contado va a su inventario
  const k='inv_cola_'+inv.id,cola=lsGet(k,{}),ids=Object.keys(cola);if(!ids.length)return pintarColaInv();
  INV.enviando=true;
  try{
    for(const aid of ids){
      const c=cola[aid],q=c.quitar,x=surtido.find(y=>y.articulo_id===c.articulo_id);
      const{error}=await sb.rpc('inventario_contar',{p_inventario:inv.id,p_articulo:c.articulo_id,p_cantidad:q?null:c.cantidad,p_formato:q?null:c.formato,p_factor:!q&&x?factorDe(x.articulos,c.formato):null,p_sin_stock:q?false:c.sin_stock,p_persona:c.persona||DEV.persona||null,p_area:c.area});
      if(error){if(esRed(error)||!await sesionSigue())break;toast(error.message,true);if(/cerrado|anulado/.test(error.message)){lsSet(k,{});INV.enviando=false;return INV.inv?.id===inv.id?cargarUbicacionInv():undefined}}
      const ahora=lsGet(k,{});if(JSON.stringify(ahora[aid])===JSON.stringify(c)){delete ahora[aid];lsSet(k,ahora)}
    }
  }catch(e){}
  INV.enviando=false;pintarColaInv();
  if(INV.inv&&INV.inv.id!==inv.id)enviarColaInv();
}
function aplicarColaInv(){
  if(!INV.inv)return;
  const cola=lsGet('inv_cola_'+INV.inv.id,{});
  Object.values(cola).forEach(c=>{const x=INV.surtido.find(y=>y.articulo_id===c.articulo_id&&areaInvDe(y)===c.area);if(!x)return;if(c.quitar)INV.lineas.delete(x.id);else INV.lineas.set(x.id,{...lineaLocal(x.id),...c})});
}
function pintarColaInv(){
  const el=$('iv-cola');if(!el||!INV.inv)return;
  const n=Object.keys(lsGet('inv_cola_'+INV.inv.id,{})).length;
  el.innerHTML=n&&!navigator.onLine?`${I('wifi-off')} ${n} cambios guardados en este dispositivo: se enviarán al volver la conexión`:'';
}
window.addEventListener('online',()=>{if(INV.inv)enviarColaInv()});

// ---------- Estados ----------
async function empezarInventario(tipo){
  let areas=null;
  if(tipo==='parcial'){
    const todas=areasLibresInv();
    const v=await dialogo({html:`<b>Inventario parcial</b><p class="muted" style="margin:6px 0 10px">Elige las áreas que vas a contar.</p>
      <div class="f86-rests">${todas.map(a=>`<label><input type="checkbox" class="iv-ar" value="${esc(a)}"> ${esc(a)}</label>`).join('')}</div>`,
      botones:[{texto:'Cancelar',valor:null},{texto:'Empezar',valor:'ok',clase:'btn-azul'}]});
    if(!v)return;
    areas=[...document.querySelectorAll('.iv-ar:checked')].map(x=>x.value);
    if(!areas.length)return toast('Elige al menos un área',true);
  }
  const ubic=INV.ubic,{data,error}=await sb.rpc('inventario_abrir',{p_ubicacion:ubic,p_tipo:tipo,p_areas:areas});
  if(error){toast(error.message,true);return cargarUbicacionInv()}   // otro dispositivo se ha adelantado: se ve lo que hay
  lsSet('inv_elegido_'+ubic,data);toast(I('clipboard')+' Inventario empezado');if(INV.ubic===ubic)cargarUbicacionInv();
}
async function anadirAreasInv(){
  const inv=INV.inv,{data:ab}=await sb.from('inventarios').select('*').eq('ubicacion_id',inv.ubicacion_id).in('estado',['abierto','revision']);
  if(INV.inv?.id!==inv.id)return;if(ab)INV.abiertos=ab;
  if(!areasLibresInv().length){toast('Las demás áreas ya se están contando en otro inventario',true);return renderInventario()}
  const v=await dialogo({html:`<b>Añadir áreas</b><p class="muted" style="margin:6px 0 10px">Lo que ya está contado no cambia.</p>
    <div class="f86-rests">${areasLibresInv().map(a=>`<label><input type="checkbox" class="iv-ar" value="${esc(a)}"> ${esc(a)}</label>`).join('')}</div>`,
    botones:[{texto:'Cancelar',valor:null},{texto:'Añadir',valor:'ok',clase:'btn-azul'}]});
  if(!v)return;
  const areas=[...document.querySelectorAll('.iv-ar:checked')].map(x=>x.value);
  if(!areas.length)return toast('Elige al menos un área',true);
  const{error}=await sb.rpc('inventario_anadir_areas',{p_inventario:inv.id,p_areas:areas});
  if(error)return toast(error.message,true);
  toast('Áreas añadidas');if(INV.inv?.id===inv.id)cargarUbicacionInv();
}
async function estadoInv(estado){
  if(estado==='anulado'&&!await confirmar('¿Anular este inventario? Lo contado no se exporta. Queda en el histórico como anulado.','Anular',true))return;
  if(estado==='revision'){
    const S=surtidoInv(),sin=S.filter(x=>!INV.lineas.has(x.id)).length;
    if(sin&&!await confirmar(`Quedan ${sin} líneas sin contar. ¿Pasar a revisión igualmente?`,'Pasar a revisión'))return;
  }
  await enviarColaInv();
  const{error}=await sb.rpc('inventario_estado',{p_inventario:INV.inv.id,p_estado:estado});
  if(error)return toast(error.message,true);
  if(estado==='anulado'){toast('Inventario anulado');return cargarUbicacionInv()}
  INV.inv.estado=estado;renderInventario();
}
// Revisión: lo que falta por contar y diferencias con el último inventario cerrado
async function pintarRevisionInv(){
  const c=$('iv-revision');if(!c)return;
  if(!INV.previo){
    const{data}=await sb.from('inventarios').select('id,fecha,tipo,areas').eq('ubicacion_id',INV.ubic).eq('estado','cerrado').order('fecha',{ascending:false}).order('cerrado_at',{ascending:false}).limit(30);
    const A=areasInv();   // el último que contó alguna de estas áreas
    INV.previo={inv:(data||[]).find(x=>x.tipo!=='parcial'||(x.areas||[]).some(a=>A.includes(a)))||null,lineas:new Map()};
    if(INV.previo.inv){const L=await cargarTodasLasFilas(()=>sb.from('inventario_lineas').select('*').eq('inventario_id',INV.previo.inv.id).order('id'));L.forEach(l=>INV.previo.lineas.set(claveLinea(l),l))}
  }
  const S=surtidoInv(),sin=S.filter(x=>!INV.lineas.has(x.id)),varias=new Set(S.map(areaInvDe)).size>1;
  const base=l=>l.sin_stock?0:l.factor?Number(l.cantidad)*Number(l.factor):Number(l.cantidad);
  const comparables=(a,b)=>a.sin_stock||b.sin_stock||(a.factor&&b.factor)||norm(a.formato)===norm(b.formato);
  const dif=[];
  S.forEach(x=>{const l=INV.lineas.get(x.id),p=INV.previo.lineas.get(x.id);if(!l||!p||!comparables(l,p))return;
    const ah=base(l),an=base(p);if(an===ah)return;const pct=an?Math.round((ah-an)*100/an):100;
    if(Math.abs(pct)>=30)dif.push({n:x.articulos.nombre+(varias?' · '+areaInvDe(x):''),ah,an,pct,u:l.factor?x.articulos.unidad:l.formato})});
  dif.sort((a,b)=>Math.abs(b.pct)-Math.abs(a.pct));
  c.innerHTML=`<div class="card card-pad iv-rev"><h3>${I('eye')} Revisión antes de cerrar</h3>
    ${sin.length?`<p><b class="rojo">${sin.length} sin contar:</b> <span class="muted">${sin.slice(0,25).map(x=>esc(x.articulos.nombre)+(varias?' ('+esc(areaInvDe(x))+')':'')).join(', ')}${sin.length>25?'…':''}</span></p>`:'<p>'+I('check')+' Todo contado.</p>'}
    ${INV.previo.inv?(dif.length?`<p style="margin-top:8px"><b>Cambios de más del 30 % frente al ${fechaInv(INV.previo.inv.fecha)}:</b></p>
      <table class="t86 iv-dif"><thead><tr><th>Artículo</th><th>Antes</th><th>Ahora</th><th>Dif.</th></tr></thead><tbody>
      ${dif.slice(0,40).map(d=>`<tr><td>${esc(d.n)}</td><td>${fmtNum(d.an)}</td><td><b>${fmtNum(d.ah)}</b> <small>${esc(d.u||'')}</small></td><td class="${d.pct<0?'rojo':''}">${d.pct>0?'+':''}${d.pct} %</td></tr>`).join('')}</tbody></table>`
      :`<p class="muted" style="margin-top:8px">Sin cambios grandes frente al inventario del ${fechaInv(INV.previo.inv.fecha)}.</p>`):'<p class="muted" style="margin-top:8px">Es el primer inventario de esta ubicación: no hay con qué comparar.</p>'}</div>`;
}
function fechaInv(iso){return new Date(String(iso).length===10?iso+'T12:00':iso).toLocaleDateString('es-ES',{day:'2-digit',month:'2-digit',year:'numeric'})}
async function cerrarInventario(){
  await enviarColaInv();
  if(Object.keys(lsGet('inv_cola_'+INV.inv.id,{})).length)return toast('Hay cambios sin enviar: espera a tener conexión',true);
  const n=INV.lineas.size;
  if(!await confirmar(`Se cierra el inventario con ${n} líneas contadas y se descarga el Excel para SAP. Después ya no se puede cambiar (un responsable puede reabrirlo).`,'Cerrar y exportar'))return;
  const{error}=await sb.rpc('inventario_estado',{p_inventario:INV.inv.id,p_estado:'cerrado'});
  if(error)return toast(error.message,true);
  const id=INV.inv.id;
  await exportarInventario(id);
  toast(I('check')+' Inventario cerrado');cargarUbicacionInv();
}
async function exportarInventario(id){
  const{data:i,error}=await sb.from('inventarios').select('*').eq('id',id).single();
  if(error)return toast(error.message,true);
  const T=await cargarTodasLasFilas(()=>sb.from('inventario_lineas').select('*').eq('inventario_id',id).order('area').order('nombre'));
  // SAP no admite cantidades a 0: lo que está sin stock o a 0 no va en el Excel
  const L=T.filter(conStock);
  if(!L.length)return toast('Todo está sin stock o a 0: no hay nada que llevar a SAP',true);
  await cargarArticulos();
  if(enAlm()){
    const quien=[...new Set(L.map(l=>l.persona||corto86(l.actualizado_por||'')).filter(Boolean))].join(', ')||corto86(i.cerrado_por||i.creado_por||'');
    const filas=L.map(l=>({_area:l.area||'Sin área','Código SAP':l.id_sap||'','Nombre':l.nombre,'Cantidad':l.sin_stock?0:Number(l.cantidad),'Formato':formatoSap(l.articulo_id,l.formato)}));
    if(await excelsPorArea('Inventario',RM.nombre,i.fecha,quien,['Código SAP','Nombre','Cantidad','Formato'],filas,[14,36,10,10],[['Centro SAP',i.centro_sap||RM.centro_sap||''],['Hecho en','Almacén']]))
      await sb.rpc('inventario_exportado',{p_inventario:id});
    return;
  }
  const centro=i.centro_sap||RM.centro_sap||'';
  const filas=L.map(l=>({'Material (ID_SAP)':l.id_sap||'','Código producto':l.codigo||'','Descripción':l.nombre,'Centro/Almacén':centro,'Restaurante':RM.nombre,
    'Ubicación':i.ubicacion_nombre||'','Área':l.area||'','Cantidad contada':l.sin_stock?0:Number(l.cantidad),'Formato':formatoSap(l.articulo_id,l.formato),'Unidad de medida':formatoSap(l.articulo_id,l.unidad),
    'Fecha de recuento':i.fecha,'Equivalencia':l.factor||'','Cantidad en unidad base':l.sin_stock?0:cantidadBase(l.cantidad,l.factor),'Contado por':l.persona||corto86(l.actualizado_por||'')}));
  if(descargarExcel(`Inventario_${RM.nombre}_${i.ubicacion_nombre||''}${i.tipo==='parcial'&&(i.areas||[]).length?'_'+i.areas.join('-'):''}_${i.fecha}.xlsx`,'Inventario',filas,[16,14,32,14,16,14,14,14,12,12,14,12,16,16]))
    await sb.rpc('inventario_exportado',{p_inventario:id});
}

// En el histórico no se enseña lo marcado sin stock o a 0 (se sigue guardando)
const conStock=l=>!l.sin_stock&&Number(l.cantidad)>0;
const textoCeros=n=>n?`${n} ${n===1?'artículo':'artículos'} sin stock o a 0 no se ${n===1?'muestra':'muestran'}`:'';
async function tablaInventario(id){
  const{data:i,error}=await sb.from('inventarios').select('*').eq('id',id).single();
  if(error)return toast(error.message,true);
  const L=await cargarTodasLasFilas(()=>sb.from('inventario_lineas').select('*').eq('inventario_id',id).order('area').order('nombre'));
  await cargarArticulos();
  const V=L.filter(conStock),ceros=textoCeros(L.length-V.length);
  const centro=i.centro_sap||RM.centro_sap||'';
  const cols=enAlm()?['Área','Código SAP','Nombre','Cantidad','Formato']:['Material (ID_SAP)','Código producto','Descripción','Área','Cantidad contada','Formato','Unidad de medida','Equivalencia','Cantidad en unidad base','Contado por'];
  const filas=V.map(l=>enAlm()?{'Área':l.area||'Sin área','Código SAP':l.id_sap||'','Nombre':l.nombre,'Cantidad':l.sin_stock?0:Number(l.cantidad),'Formato':formatoSap(l.articulo_id,l.formato)}
    :{'Material (ID_SAP)':l.id_sap||'','Código producto':l.codigo||'','Descripción':l.nombre,'Área':l.area||'','Cantidad contada':l.sin_stock?0:Number(l.cantidad),'Formato':formatoSap(l.articulo_id,l.formato),
      'Unidad de medida':formatoSap(l.articulo_id,l.unidad),'Equivalencia':l.factor||'','Cantidad en unidad base':l.sin_stock?0:cantidadBase(l.cantidad,l.factor),'Contado por':l.persona||corto86(l.actualizado_por||'')});
  verTabla('Inventario · '+RM.nombre+' · '+(i.ubicacion_nombre||'')+' · '+fechaInv(i.fecha),[['Restaurante',RM.nombre],['Ubicación',i.ubicacion_nombre||''],['Fecha',fechaInv(i.fecha)],['Centro SAP',centro],...(ceros?[['No se muestran',(L.length-V.length)+' sin stock o a 0']]:[])],cols,filas);
}
// ---------- Histórico ----------
async function cargarHistoricoInv(){
  const c=$('iv-historico');if(!c||!RM)return;
  const rest=RM,n=++invCarga;
  pintarRestsAlm('iv-rests','cambiaRestInv');
  const{data,error}=await sb.from('inventarios').select('*').eq('restaurante_id',RM.id).order('fecha',{ascending:false}).order('creado',{ascending:false}).limit(200);
  if(n!==invCarga)return;
  if(error){c.innerHTML=`<div class="card card-pad muted">${esc(error.message)}</div>`;return}
  // El almacén ve solo los suyos; el restaurante, los de sus ubicaciones (no los del almacén)
  const{data:ua}=await sb.from('ubicaciones').select('id,del_almacen').eq('restaurante_id',rest.id);
  if(n!==invCarga)return;
  const delAlm=new Set((ua||[]).filter(u=>u.del_almacen).map(u=>u.id));
  INV.hist=(data||[]).filter(i=>delAlm.has(i.ubicacion_id)===enAlm());renderHistoricoInv();
}
function renderHistoricoInv(){
  const c=$('iv-historico');if(!c)return;
  const f=INV.fHist||'';const U=(INV.hist||[]).filter(i=>!f||i.ubicacion_id===f),listo=i=>i.estado==='cerrado',L=U.filter(i=>pasaSap(i,listo(i)));
  const ubs=[...new Map((INV.hist||[]).map(i=>[i.ubicacion_id,i.ubicacion_nombre])).entries()];
  const resp=(UI.P||{}).catalogo||UI.rol?.superadmin;
  c.innerHTML=`<div class="filtros"><select onchange="INV.fHist=this.value;renderHistoricoInv()"><option value="">Todas las ubicaciones</option>${ubs.map(([id,n])=>`<option value="${id}" ${id===f?'selected':''}>${esc(n)}</option>`).join('')}</select></div>${chipsSap('inventario',U.filter(i=>listo(i)&&!i.sap_at).length)}
    ${L.map(i=>{const[et,ec]=ESTADO_INV[i.estado];return `<div class="card${claseSap(i)}"><div class="iv-hist">
      <div class="iv-hist-txt"><b>${esc(i.ubicacion_nombre||'')} · ${fechaInv(i.fecha)}</b> <span class="badge ${ec}">${et}</span>${i.tipo==='parcial'?` <span class="badge">Parcial${(i.areas||[]).length?': '+esc(i.areas.join(', ')):''}</span>`:''}
        <small>${i.cerrado_por?'Cerrado por '+esc(corto86(i.cerrado_por))+' · '+fechaCorta(i.cerrado_at):i.creado_por?'Empezado por '+esc(corto86(i.creado_por)):''}${i.exportado_at?' · exportado '+fechaCorta(i.exportado_at):''}${i.reabierto_por?' · reabierto por '+esc(corto86(i.reabierto_por)):''}${i.anulado_por?' · anulado por '+esc(corto86(i.anulado_por)):''}</small></div>
      <div class="iv-hist-acc">
        <button class="btn-link" onclick="verInventario('${i.id}')">Ver</button>
        <button class="btn-link" onclick="tablaInventario('${i.id}')">${I('grid')} Tabla</button>
        ${i.estado==='cerrado'?`<button class="btn btn-borde btn-sm" onclick="exportarInventario('${i.id}')">${I('download')} Excel</button>`:''}
        ${i.estado==='cerrado'&&resp?`<button class="btn-link" onclick="reabrirInv('${i.id}')">Reabrir</button>`:''}
        ${i.estado==='cerrado'&&resp?`<button class="btn-link rojo" onclick="anularInvHist('${i.id}')">Anular</button>`:''}
        ${puedeBorrarHist()&&i.estado!=='abierto'?`<button class="btn-link rojo" onclick="borrarHistorico('inventario','${i.id}',${jsTxt('el inventario de '+(i.ubicacion_nombre||'')+' del '+fechaInv(i.fecha))},cargarHistoricoInv)">${I('trash')} Borrar</button>`:''}</div></div>${pieSap('inventario',i,listo(i))}</div>`}).join('')||`<div class="empty">${U.length?'Nada en este filtro.':'Todavía no hay inventarios.'}</div>`}`;
}
async function verInventario(id){
  const i=(INV.hist||[]).find(x=>x.id===id);
  const T=await cargarTodasLasFilas(()=>sb.from('inventario_lineas').select('*').eq('inventario_id',id).order('area').order('nombre'));
  const L=T.filter(conStock),ceros=textoCeros(T.length-L.length);
  const porArea={};L.forEach(l=>{(porArea[l.area||'']=porArea[l.area||'']||[]).push(l)});
  dialogo({html:`<b>${esc(i?i.ubicacion_nombre:'')} · ${i?fechaInv(i.fecha):''} · ${L.length} líneas</b>${ceros?`<p class="muted" style="margin-top:4px">${ceros}.</p>`:''}
    <div style="max-height:60vh;overflow:auto;margin-top:10px"><table class="t86"><thead><tr><th>Artículo</th><th>Cantidad</th><th>Formato</th></tr></thead><tbody>
    ${Object.keys(porArea).map(a=>`<tr><td colspan="3" class="iv-area-td">${esc(a)}</td></tr>`+porArea[a].map(l=>`<tr><td>${esc(l.nombre)}<small>${l.id_sap?'SAP '+esc(l.id_sap):''}</small></td><td><b>${fmtNum(l.cantidad)}</b></td><td>${esc(l.formato||'')}</td></tr>`).join('')).join('')}
    </tbody></table></div>`,botones:[{texto:'Cerrar',valor:null,clase:'btn-azul'}]});
}
async function reabrirInv(id){
  if(!await confirmar('¿Reabrir este inventario para corregirlo? Queda registrado quién lo reabre. Al cerrarlo de nuevo se vuelve a exportar y habrá que marcarlo otra vez como cargado en SAP.','Reabrir'))return;
  const{error}=await sb.rpc('inventario_estado',{p_inventario:id,p_estado:'abierto'});
  if(error)return toast(error.message,true);
  const i=(INV.hist||[]).find(x=>x.id===id);if(i){lsSet('inv_elegido_'+i.ubicacion_id,id);INV.ubic=i.ubicacion_id;lsSet('inv_ubic_'+RM.id,i.ubicacion_id)}
  toast('Inventario reabierto');subInventario('recuento');
}
async function anularInvHist(id){
  if(!await confirmar('¿Anular este inventario cerrado? Si ya se cargó en SAP, habrá que corregirlo allí también.','Anular',true))return;
  const{error}=await sb.rpc('inventario_estado',{p_inventario:id,p_estado:'anulado'});
  if(error)return toast(error.message,true);
  toast('Inventario anulado');cargarHistoricoInv();
}
