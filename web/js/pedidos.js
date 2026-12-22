// =====================================================================
//  Pedidos (restaurante): quién pide, pantalla de pedidos, frecuentes, sin conexión y Mis pedidos.
//  Parte de index.html; comparte sus variables y funciones globales.
// =====================================================================

// =====================================================================
//  Origen del pedido (quién pide)
// =====================================================================
function guardarDev(){if(R)lsSet('dev_'+(UI.enAlmacen?ALMACEN:R.id),DEV)}
function pintarQuien(){$('quien-txt').textContent=DEV.origen?(DEV.origen+(DEV.persona?' · '+DEV.persona:'')):'Elige…'}
function abrirOrigen(){
  if(!R)return;
  const ops=DB.zonas.map(z=>z.nombre);
  if(!ops.length){toast('Este restaurante no tiene zonas: créalas en Ajustes',true);return}
  UI._origenSel=DEV.origen||'';
  $('origen-chips').innerHTML=ops.map((o,i)=>`<button class="chip ${o===UI._origenSel?'active':''}" data-o="${esc(o)}" onclick="selOrigen(this)">${esc(o)}</button>`).join('');
  $('o-persona').value=DEV.persona||'';
  $('overlay-origen').classList.add('show');
}
function selOrigen(el){UI._origenSel=el.dataset.o;document.querySelectorAll('#origen-chips .chip').forEach(c=>c.classList.toggle('active',c===el))}
function guardarOrigen(){
  if(!UI._origenSel)return toast('Elige desde dónde pides',true);
  DEV.origen=UI._origenSel;DEV.persona=$('o-persona').value.trim();guardarDev();
  $('overlay-origen').classList.remove('show');pintarQuien();
  // Abre directamente el área que coincide con el origen
  UI.area=frecuentes().length?'__frec__':(seccionesZona()[0]?.nombre||null);UI.areaElegida=false;UI.cant={};renderPedidoUI();
  if(UI.tab===3)pintarAjustes();
}

// =====================================================================
//  Pantalla de pedidos
// =====================================================================
function getFormatos(prod){return(prod.formatos&&prod.formatos.length)?prod.formatos:FORMATOS_DEFAULT}
function selPV(i){UI.pv=DB.pvs[i].id;renderPedidoUI()}
// Secciones y productos de la zona del dispositivo
function mismaZona(a,b){return norm(a)===norm(b)}
// Productos «solo mermas» (uso='mermas': cafés, copas, platos…) no salen en Nuevo pedido
function dePedidos(p){return p.uso!=='mermas'}
// Secciones de la zona; se esconden las que solo tienen productos de mermas
function seccionesZona(){
  const pz=DB.productos.filter(p=>mismaZona(p.zona,DEV.origen));
  return DB.areas.filter(a=>mismaZona(a.zona,DEV.origen)&&!(pz.some(p=>p.area===a.nombre)&&!pz.some(p=>p.area===a.nombre&&dePedidos(p))));
}
function productosZona(){return DB.productos.filter(p=>mismaZona(p.zona,DEV.origen)&&dePedidos(p))}
function selArea(i){UI.area=seccionesZona()[i].nombre;UI.areaElegida=true;UI.limite=150;renderPedidoUI()}

function renderPedidoUI(){
  $('pv-bloque').style.display=DB.pvs.length===1?'none':'block';
  $('pv-chips').innerHTML=DB.pvs.map((pv,i)=>
    `<button class="chip ${pv.id===UI.pv?'active':''}" onclick="selPV(${i})">${esc(pv.nombre)}</button>`
  ).join('')||'<p class="muted">Añade un punto de venta en Ajustes</p>';
  const frec=frecuentes(),habMap=habitualMap();
  if(UI.area==='__frec__'&&!frec.length)UI.area=seccionesZona()[0]?.nombre||null;
  $('area-chips').innerHTML=(frec.length?`<button class="chip area frec ${UI.area==='__frec__'?'active':''}" onclick="UI.area='__frec__';UI.areaElegida=true;UI.limite=150;renderPedidoUI()">${I('star')} Frecuentes</button>`:'')+(seccionesZona().map((a,i)=>
    `<button class="chip area ${a.nombre===UI.area?'active':''}" onclick="selArea(${i})">${esc(a.nombre)}</button>`
  ).join('')||`<p class="muted">${!DB.zonas.length?'<svg class="ic"><use href="#i-alert"/></svg> Este restaurante no tiene zonas: créalas en Ajustes → Zonas y secciones':DEV.origen?'Esta zona no tiene secciones: añádelas en Ajustes':'Elige desde qué zona pides'}</p>`);
  const q=norm(UI.busca);
  // Con búsqueda, se busca en todo el catálogo; sin ella, solo en el área elegida
  const pz=productosZona();
  let prods=q?pz.filter(p=>norm(p.nombre).includes(q)):UI.area==='__frec__'?frec:pz.filter(p=>p.area===UI.area);
  const total=prods.length;prods=prods.slice(0,UI.limite);
  $('prod-empty').style.display=total?'none':'block';
  $('prod-empty').textContent=!DB.productos.length?'Importa tu catálogo en Ajustes':q?'Ningún producto de tu zona coincide con la búsqueda':'No hay productos en esta sección';
  $('prod-list').innerHTML=prods.map(p=>{
    const k=UI.pv+'|'+p.id;
    const cant=UI.cant[k]||0;
    const fmts=getFormatos(p);
    const fmtActual=UI.fmt[k]||fmts[0];
    const isLibre=fmtActual==='__libre__';
    const options=fmts.map(f=>`<option value="${esc(f)}" ${fmtActual===f?'selected':''}>${esc(f)}</option>`).join('');
    const st=colorStyle(normColor(p.color));
    return `<div class="prow${cant?' con-cant':''}" style="${st}">
      <span class="pname">${p.foto_url?`<img class="pfoto" src="${esc(p.foto_url)}" loading="lazy" alt="" onclick="verFoto('${p.id}')">`:''}<span class="pn-txt">${esc(p.nombre)}${q||UI.area==='__frec__'?` <span class="muted">· ${esc(p.area)}</span>`:''}${UI.area==='__frec__'&&habMap.get(p.id)?`<span class="suele">suele pedir ${fmtNum(habMap.get(p.id).media)}</span>`:''}${p.sin_stock?`<span class="ss-badge">${I('box-off')} Sin stock en almacén</span>`:''}</span></span>
      <div class="prow-ctrl">
        <div class="fmt-wrap">
          <select class="fmt-select" onchange="cambFmt('${k}',this.value)" style="${st?'background:rgba(255,255,255,0.5)':''}">
            ${options}
            <option value="__libre__" ${isLibre?'selected':''}>Otro…</option>
          </select>
          <input class="fmt-libre ${isLibre?'show':''}" id="fl_${k}" type="text" placeholder="Escribe formato" value="${isLibre?esc(UI.fmtLibre[k]||''):''}" oninput="UI.fmtLibre['${k}']=this.value;renderResumen()">
        </div>
        <div class="qty">
          <button class="qbtn" onclick="camb('${k}',-1)">−</button>
          <span class="qval" id="q_${k}">${cant}</span>
          <button class="qbtn" onclick="camb('${k}',1)">+</button>
        </div>
      </div>
    </div>`;
  }).join('')+(total>prods.length?`<div class="mas"><button class="btn-link" onclick="UI.limite+=300;renderPedidoUI()">Mostrar más (${total-prods.length} restantes)</button></div>`:'');
  renderResumen();
}
function cambFmt(k,val){UI.fmt[k]=val;const l=$('fl_'+k);if(l)l.classList.toggle('show',val==='__libre__');renderResumen()}
function camb(k,d){const antes=UI.cant[k]||0;UI.cant[k]=Math.max(0,antes+d);const el=$('q_'+k);if(el){el.textContent=UI.cant[k];const f=el.closest('.prow');if(f)f.classList.toggle('con-cant',UI.cant[k]>0)}renderResumen();
  if(d>0&&!antes){const p=DB.productos.find(x=>x.id===k.split('|')[1]);if(p&&p.sin_stock)toast('Ojo: «'+p.nombre+'» está en la lista 86',true)}}
function itemsCarrito(){
  const out=[];
  for(const[k,q]of Object.entries(UI.cant)){
    if(q<=0)continue;
    const[pvId,prodId]=k.split('|');
    if(pvId!==UI.pv)continue;
    const p=DB.productos.find(x=>x.id===prodId);if(!p)continue;
    const fmts=getFormatos(p);
    const fv=UI.fmt[k]||fmts[0];
    const fmt=fv==='__libre__'?(UI.fmtLibre[k]||'').trim()||fmts[0]:fv;
    const it={producto_id:p.id,nombre:p.nombre,unidad:p.unidad,zona:p.zona||null,area:p.area,cantidad:q,formato:fmt,color:null};
    if((UI.notas||{})[k])it.nota=UI.notas[k];
    out.push(it);
  }
  return out;
}
function renderResumen(){
  const items=itemsCarrito(),r=$('resumen'),b=$('btn-enviar');
  $('btn-guardar-hab').disabled=!items.length;
  b.innerHTML=UI.editando?'<svg class="ic"><use href="#i-save"/></svg> Guardar cambios del pedido':'<svg class="ic"><use href="#i-send"/></svg> Enviar pedido a almacén';
  if(!items.length){r.style.display='none';b.disabled=true;return}
  r.style.display='block';b.disabled=false;
  const porArea={};items.forEach(i=>{(porArea[i.area]=porArea[i.area]||[]).push(i)});
  r.innerHTML=Object.entries(porArea).map(([a,its])=>
    `<div class="rarea">${esc(a)}</div>`+its.map(i=>`<div class="rrow"><span>${esc(i.nombre)}${DB.productos.find(x=>x.id===i.producto_id)?.sin_stock?' <span class="badge b-r">86</span>':''}${i.nota?`<span class="inota"><svg class="ic"><use href="#i-note"/></svg> ${esc(i.nota)}</span>`:''}</span>
      <b>${esc(i.cantidad)} × ${esc(i.formato)} <button class="bnota" title="Nota para este artículo" onclick="notaArticulo('${UI.pv}|${i.producto_id}')"><svg class="ic"><use href="#i-pencil"/></svg></button></b></div>`).join('')
  ).join('');
}
async function notaArticulo(k){
  UI.notas=UI.notas||{};
  const p=DB.productos.find(x=>x.id===k.split('|')[1]);
  const t=await pedirTexto('Nota para "'+(p?p.nombre:'')+'" (p. ej. "si no hay de 1 L, de 5 L"):',UI.notas[k]||'');
  if(t===null)return;
  if(t.trim())UI.notas[k]=t.trim();else delete UI.notas[k];
  renderResumen();
}
function vaciarCarrito(){UI.cant={};UI.fmt={};UI.fmtLibre={};UI.notas={};$('nota-pedido').value=''}
// Carga unos artículos en el carrito (plantilla o pedido a corregir)
function cargarEnCarrito(items){
  let faltan=0;
  for(const i of items){
    const p=DB.productos.find(x=>x.id===i.producto_id);
    if(!p){faltan++;continue}
    const k=UI.pv+'|'+p.id;
    UI.cant[k]=i.cantidad;
    const fmts=getFormatos(p);
    if(i.formato&&fmts.includes(i.formato))UI.fmt[k]=i.formato;else if(i.formato){UI.fmt[k]='__libre__';UI.fmtLibre[k]=i.formato}
    if(i.nota){UI.notas=UI.notas||{};UI.notas[k]=i.nota}
  }
  return faltan;
}
async function cargarHabitual(){
  const{data,error}=await sb.from('plantillas').select('*').eq('restaurante_id',R.id).order('nombre');
  if(error)return toast(error.message,true);
  const L=(data||[]).filter(t=>!t.zona||mismaZona(t.zona,DEV.origen));
  if(!L.length)return dialogo({html:'<b><svg class="ic"><use href="#i-list"/></svg> Pedidos habituales</b><br><br><span class="muted">Aún no hay pedidos habituales'+(DEV.origen?' para '+esc(DEV.origen):'')+'. Prepara un carrito y pulsa "<svg class="ic"><use href="#i-star"/></svg> Guardar como habitual".</span>',botones:[{texto:'Entendido',valor:null,clase:'btn-azul'}]});
  $('dlg-botones').classList.add('dlg-menu');
  const v=await dialogo({html:'<b><svg class="ic"><use href="#i-list"/></svg> Pedidos habituales</b><br><span class="muted">Se añaden al carrito; luego puedes ajustar cantidades.</span>',
    botones:[...L.map((t,i)=>({texto:`${t.nombre} · ${t.items.length} art.`,valor:'c'+i})),{texto:'<svg class="ic"><use href="#i-trash"/></svg> Borrar uno…',valor:'borrar',clase:'btn-rojo-b'},{texto:'Cancelar',valor:null}]});
  $('dlg-botones').classList.remove('dlg-menu');
  if(v==='borrar'){
    $('dlg-botones').classList.add('dlg-menu');
    const b=await dialogo({html:'<b>¿Qué pedido habitual borras?</b>',botones:[...L.map((t,i)=>({texto:'<svg class="ic"><use href="#i-trash"/></svg> '+t.nombre,valor:i,clase:'btn-rojo-b'})),{texto:'Cancelar',valor:null}]});
    $('dlg-botones').classList.remove('dlg-menu');
    if(b===null||b===undefined)return;
    const{error:e}=await sb.from('plantillas').delete().eq('id',L[b].id);
    return e?toast(e.message,true):toast('Pedido habitual borrado');
  }
  if(!v)return;
  const t=L[+v.slice(1)];
  const faltan=cargarEnCarrito(t.items);
  renderPedidoUI();
  toast(`<svg class="ic"><use href="#i-list"/></svg> "${t.nombre}" cargado`+(faltan?` (${faltan} productos ya no están en el catálogo)`:''));
}
async function guardarHabitual(){
  const items=itemsCarrito();if(!items.length)return;
  const nombre=await pedirTexto('Nombre del pedido habitual (p. ej. "Pedido de lunes"):','');
  if(!nombre||!nombre.trim())return;
  const{error}=await sb.from('plantillas').insert({restaurante_id:R.id,nombre:nombre.trim(),zona:DEV.origen||null,
    items:items.map(i=>({producto_id:i.producto_id,cantidad:i.cantidad,formato:i.formato,nota:i.nota||null}))});
  if(error)return toast(error.message,true);
  toast('<svg class="ic"><use href="#i-star"/></svg> Guardado como habitual');
}
async function enviarPedido(){
  const items=itemsCarrito();
  if(!items.length||!R)return;
  const nota=$('nota-pedido').value.trim();
  if(UI.editando){
    const{error}=await sb.rpc('editar_pedido',{p_pedido:UI.editando,p_items:items,p_nota:nota});
    if(error)return toast(error.message,true);
    UI.editando=null;vaciarCarrito();$('aviso-editando').style.display='none';
    renderPedidoUI();toast('<svg class="ic"><use href="#i-check"/></svg> Pedido corregido');subPedidos('mis');return;
  }
  if(!DEV.origen){abrirOrigen();return toast('Indica desde qué zona pides',true)}
  const pv=DB.pvs.find(p=>p.id===UI.pv);if(!pv)return toast('Elige un punto de venta',true);
  const b=$('btn-enviar');b.disabled=true;b.innerHTML='<span class="loader"></span> Enviando…';
  const payload={id:nuevoId(),restaurante_id:R.id,pv_id:pv.id,pv_nombre:pv.nombre,items,estado:'pendiente',origen:DEV.origen,persona:DEV.persona||null,nota:nota||null};
  if(!navigator.onLine){encolarPedido(payload);return}
  try{
    const{error}=await sb.from('pedidos').insert(payload);
    if(error&&error.code!=='23505')throw error;
    UI.propios.add(payload.id);
    vaciarCarrito();
    renderPedidoUI();toast('Pedido enviado a almacén');cargarMisPedidos();
  }catch(e){if(esRed(e)){encolarPedido(payload);return}toast('Error al enviar: '+(e.message||e),true)}
  renderResumen();
}

// =====================================================================
//  Mis pedidos (restaurante): estado, corregir, cancelar, recepción
// =====================================================================
function subPedidos(v){
  UI.subPed=v;
  for(const x of ['inicio','nuevo','mis']){$('st-'+x).classList.toggle('on',v===x);$('ped-'+x).style.display=v===x?'':'none'}
  if(v==='mis')cargarMisPedidos();
  if(v==='inicio'){pintarInicio();cargarMisPedidos()}
}
// Al abrir Pedidos: Inicio, salvo que haya un pedido a medias en el carrito
function subPedidoInicial(){return UI.subPed||(itemsCarrito().length?'nuevo':'inicio')}

// ---------- Inicio de Pedidos: buscador, nuevo pedido, último pedido y 86 ----------
function saludo(){
  const h=new Date().getHours(),s=h<6?'Buenas noches':h<14?'Buenos días':h<21?'Buenas tardes':'Buenas noches';
  const n=UI.cuenta&&!UI.cuenta.includes('@')?UI.cuenta.charAt(0).toUpperCase()+UI.cuenta.slice(1):'';
  return n?s+', '+n:s;
}
function iniBuscar(v){
  $('buscar-prod').value=v;UI.busca=v;UI.limite=150;$('ini-buscar').value='';
  subPedidos('nuevo');renderPedidoUI();
  const b=$('buscar-prod');b.focus();try{b.setSelectionRange(v.length,v.length)}catch(e){}
}
function pintarInicio(){
  if(!$('ped-inicio'))return;
  $('ini-hola').textContent=saludo();
  $('ini-desde').textContent=DEV.origen?'Pedir al almacén desde '+DEV.origen:'Pedir al almacén';
  const L=(UI.mis||[]).filter(p=>p.estado!=='cancelado');
  const p=L.find(x=>DEV.origen&&mismaZona(x.origen,DEV.origen))||L[0];
  if(!p){$('ini-ultimo').innerHTML=`<div class="card card-pad muted">Aún no hay pedidos${DEV.origen?' desde '+esc(DEV.origen):''}.</div>`}
  else{
    const e=estadoPedido(p),n=(p.items||[]).length;
    const chip={enviado:'b-az',prep:'b-am',servido:'b-v',recibido:e.t==='Recibido'?'b-v':'b-r'}[e.k]||'b-az';
    const pasos=['Enviado','En preparación','Servido','Recibido'];
    $('ini-ultimo').innerHTML=`<button class="card ini-ultimo" onclick="subPedidos('mis')">
      <span class="ini-ult-cab"><span><b>${n} ${n===1?'artículo':'artículos'}${p.origen?' · '+esc(p.origen):''}</b><small>Enviado ${haceCuanto(p.creado)}</small></span><span class="badge ${chip}">${esc(e.k==='servido'?'Servido':e.t)}</span></span>
      <span class="ini-pasos">${pasos.map((t,i)=>`<span class="${i<e.paso?'hecho':''}${i===e.paso-1?' actual':''}"><i></i>${t}</span>`).join('')}</span></button>`;
  }
  const F=(DB.faltantes||[]).filter(f=>!f.resuelto_at),b=$('ini-86');
  if(F.length&&pestanaVisible(7)){
    const nombres=[...new Set(F.map(f=>f.nombre))];
    b.style.display='flex';
    b.innerHTML=`<span class="ini-86-n">86</span><span class="ini-86-txt"><b>${nombres.length} ${nombres.length===1?'producto':'productos'} en falta</b><small>${esc(nombres.slice(0,3).join(', '))}${nombres.length>3?'…':''}</small></span><svg class="ic"><use href="#i-chevron-right"/></svg>`;
  }else b.style.display='none';
}
function estadoPedido(p){
  if(p.estado==='cancelado')return {k:'cancelado',t:'Cancelado',c:'e-cancelado',paso:0};
  if(p.albaran&&p.albaran.recibido_at){
    const inc=(p.albaran.recepcion||[]).some(r=>r.ok===false);
    return {k:'recibido',t:inc?'Recibido con incidencias':'Recibido',c:inc?'e-incid':'e-recibido',paso:4};
  }
  if(p.estado==='completado')return {k:'servido',t:'Servido · confirma la recepción',c:'e-servido',paso:3};
  if(p.preparando_at)return {k:'prep',t:'En preparación',c:'e-prep',paso:2};
  return {k:'enviado',t:'Enviado',c:'e-enviado',paso:1};
}
async function cargarMisPedidos(manual){
  if(!R||!(UI.P||{}).pedidos)return;
  const{data,error}=await sb.rpc('mis_pedidos',{p_restaurante:R.id,p_limite:80});
  if(error)return manual&&toast(error.message,true);
  UI.mis=data||[];renderMisPedidos();if(UI.subPed==='inicio')pintarInicio();
  if(manual)toast('Pedidos actualizados');
}
function renderMisPedidos(){
  const L0=UI.mis||[];
  const pendRecep=L0.filter(p=>estadoPedido(p).k==='servido').length;
  const d=$('dot-mis');d.style.display=pendRecep?'inline-flex':'none';d.textContent=pendRecep;
  const filtros=[['activos','En curso'],['todos','Todos']];
  UI.fMis=UI.fMis||'activos';
  $('f-mis').innerHTML=filtros.map(([k,t])=>`<button class="chip ${UI.fMis===k?'active':''}" onclick="UI.fMis='${k}';renderMisPedidos()">${t}</button>`).join('');
  const L=UI.fMis==='activos'?L0.filter(p=>['enviado','prep','servido'].includes(estadoPedido(p).k)):L0;
  if(!L.length){$('lista-mis').innerHTML=`<div class="empty"><span class="ico"><svg class="ic"><use href="#i-inbox"/></svg></span>${UI.fMis==='activos'?'No tienes pedidos en curso':'Aún no hay pedidos'}</div>`;return}
  $('lista-mis').innerHTML=L.map(p=>{
    const e=estadoPedido(p),a=p.albaran,open=(UI.misAbiertos||new Set()).has(p.id);
    // Lo que ha faltado según el almacén
    const falt=(a?a.items:p.items).map((it,ix)=>({it,ix})).filter(x=>x.it.color==='red'||x.it.color==='amber');
    const filas=(a?a.items:p.items).map((it,ix)=>{
      const rec=a&&a.recepcion?(a.recepcion.find(r=>r.idx===ix)):null;
      const alm=it.color==='red'?'<span class="falta">sin stock</span>':it.color==='amber'?'<span class="falta">parcial</span>':it.color==='green'?'<svg class="ic"><use href="#i-check"/></svg>':'';
      return `<div class="irow"><span class="iname">${esc(it.nombre)}${it.nota?`<span class="inota"><svg class="ic"><use href="#i-note"/></svg> ${esc(it.nota)}</span>`:''}${rec&&rec.ok===false?`<span class="inota"><svg class="ic"><use href="#i-alert"/></svg> Recepción: ${esc(rec.nota||'no llegó bien')}</span>`:''}</span>
        <span class="ifmt">${esc(it.cantidad)} × ${esc(it.formato||it.unidad||'ud')}</span><span style="min-width:70px;text-align:right;font-size:12px">${alm}</span></div>`;
    }).join('');
    const autores=[`Pedido por <b>${esc(p.creado_por_nombre||'—')}</b> · ${fechaES(p.creado)}${p.editado_at?' (corregido)':''}`,
      p.preparado_por_nombre?`Preparado por <b>${esc(p.preparado_por_nombre)}</b>`:'',
      a?`Albarán <b>${esc(a.numero)}</b> · ${fechaES(a.creado)}`:'',
      a&&a.recibido_at?`Recibido por <b>${esc(a.recibido_por_nombre||'—')}</b> · ${fechaES(a.recibido_at)}${a.recepcion_nota?' — '+esc(a.recepcion_nota):''}`:'',
      p.cancelado_at?`Cancelado por <b>${esc(p.cancelado_por_nombre||'—')}</b> · ${fechaES(p.cancelado_at)}`:''].filter(Boolean).join('<br>');
    const enCurso=['enviado','prep','servido'].includes(e.k);
    const verArt=`<button class="btn btn-borde btn-sm" onclick="toggleMis('${p.id}')">${I('list')} ${open?'Ocultar':'Artículos'}</button>`;
    const acciones=e.k==='servido'?`<button class="btn btn-verde mp-recibir" onclick="confirmarRecepcion('${p.id}')">${I('package-check')} Confirmar recepción</button><div class="mp-botones">${verArt}</div>`
      :e.k==='enviado'?`<div class="mp-botones">${verArt}<button class="btn btn-borde btn-sm" onclick="corregirPedido('${p.id}')">${I('pencil')} Corregir</button><button class="btn btn-rojo-b btn-sm" onclick="cancelarPedido('${p.id}')">Cancelar</button></div>`
      :e.k==='prep'?`<div class="mp-botones">${verArt}</div>`:'';
    const quien=p.creado_por_nombre||p.persona;
    return `<div class="card mp mp-${e.k}">
      <div class="mp-cab" onclick="toggleMis('${p.id}')">
        <div class="mp-tit"><b>${diaHora(p.creado)}</b>
          <span class="muted">${p.items.length} artículo${p.items.length>1?'s':''}${quien?' · '+esc(quien):''}${p.origen?' · '+esc(p.origen):''}${falt.length?` · <span class="falta">${falt.length} con falta</span>`:''}</span></div>
        <span class="estado ${e.c}">${e.k==='servido'?'Servido':e.t==='Recibido con incidencias'?'Con incidencias':e.t}</span>
        ${enCurso?'':`<span class="chev">${open?'▲':'▼'}</span>`}
      </div>
      ${enCurso?pasosPedido(p,e):''}
      ${acciones}
      <div class="pbody ${open?'open':''}">
        ${p.nota?`<div class="nota-alm"><svg class="ic"><use href="#i-note"/></svg> ${esc(p.nota)}</div>`:''}
        ${filas}
        <div class="autores">${autores}</div>
      </div></div>`;
  }).join('');
}
// «Hoy, 10:42», «Ayer, 18:05» o «12/12, 09:30»
function diaHora(iso){
  const d=new Date(iso),h=d.toLocaleTimeString('es-ES',{hour:'2-digit',minute:'2-digit'});
  const dias=Math.round((new Date().setHours(0,0,0,0)-new Date(d).setHours(0,0,0,0))/864e5);
  return (dias===0?'Hoy':dias===1?'Ayer':d.toLocaleDateString('es-ES',{day:'2-digit',month:'2-digit'}))+', '+h;
}
// Línea de estados vertical: Enviado → En preparación → Servido → Recibido
function pasosPedido(p,e){
  const a=p.albaran;
  const pasos=[['Enviado',p.creado,''],['En preparación',p.preparando_at,p.preparado_por_nombre?'por '+p.preparado_por_nombre:'Almacén'],
    ['Servido',a&&a.creado,a?'albarán '+a.numero:''],['Recibido',a&&a.recibido_at,'']];
  return `<ol class="mp-pasos">${pasos.map(([t,f,extra],i)=>{
    const n=i+1,cl=n<e.paso?'hecho':n===e.paso?'actual':'';
    return `<li class="${cl}"><span class="mp-punto"></span><span class="mp-txt">${t}${extra&&n<=e.paso?` <span class="muted">· ${esc(extra)}</span>`:''}</span>${f&&n<=e.paso?`<span class="mp-hora">${horaES(f)}</span>`:''}</li>`}).join('')}</ol>`;
}
function toggleMis(id){UI.misAbiertos=UI.misAbiertos||new Set();UI.misAbiertos.has(id)?UI.misAbiertos.delete(id):UI.misAbiertos.add(id);renderMisPedidos()}
async function cancelarPedido(id){
  if(!await confirmar('¿Cancelar este pedido? El almacén dejará de verlo.','Cancelar pedido',true))return;
  const{error}=await sb.rpc('cancelar_pedido',{p_pedido:id});
  if(error)return toast(error.message,true);
  toast('Pedido cancelado');cargarMisPedidos();
}
function corregirPedido(id){
  const p=(UI.mis||[]).find(x=>x.id===id);if(!p)return;
  if(p.origen&&!mismaZona(p.origen,DEV.origen)&&DB.zonas.some(z=>mismaZona(z.nombre,p.origen))){DEV.origen=DB.zonas.find(z=>mismaZona(z.nombre,p.origen)).nombre;guardarDev();pintarQuien()}
  vaciarCarrito();
  const faltan=cargarEnCarrito(p.items);
  $('nota-pedido').value=p.nota||'';
  UI.editando=id;$('aviso-editando').style.display='block';
  subPedidos('nuevo');renderPedidoUI();
  toast('<svg class="ic"><use href="#i-pencil"/></svg> Ajusta el pedido y pulsa "Guardar cambios"'+(faltan?` (${faltan} productos ya no están en el catálogo)`:''));
}
function salirEdicion(){UI.editando=null;vaciarCarrito();$('aviso-editando').style.display='none';renderPedidoUI()}
async function confirmarRecepcion(id){
  const p=(UI.mis||[]).find(x=>x.id===id);if(!p||!p.albaran)return;
  const a=p.albaran;
  const html=`<b><svg class="ic"><use href="#i-package-check"/></svg> Confirmar recepción · ${esc(a.numero)}</b><br><span class="muted">Desmarca lo que no haya llegado bien y explica qué pasó.</span>
    <div style="margin-top:10px;max-height:45vh;overflow:auto">${a.items.map((it,ix)=>{
      const nada=it.color==='red';
      return `<div class="recep-row"><label><input type="checkbox" id="rc_${ix}" ${nada?'':'checked'} onchange="document.getElementById('rn_${ix}').style.display=this.checked?'none':'block'"> ${esc(it.nombre)} <span class="muted">· ${esc(it.cantidad)} × ${esc(it.formato||'ud')}${nada?' · el almacén lo marcó sin stock':''}</span></label>
        <input type="text" id="rn_${ix}" placeholder="¿Qué pasó?" style="display:${nada?'block':'none'}" value="${nada?'No servido (sin stock)':''}"></div>`}).join('')}</div>`;
  const v=await dialogo({html,input:'',botones:[{texto:'Cancelar',valor:null},{texto:'<svg class="ic"><use href="#i-check"/></svg> Confirmar recepción',valor:'__input__',clase:'btn-verde'}]});
  if(v===null)return;
  const recepcion=a.items.map((_,ix)=>({idx:ix,ok:$('rc_'+ix).checked,nota:$('rc_'+ix).checked?null:($('rn_'+ix).value.trim()||null)}));
  const{error}=await sb.rpc('confirmar_recepcion',{p_albaran:a.id,p_recepcion:recepcion,p_nota:v});
  if(error)return toast(error.message,true);
  toast('<svg class="ic"><use href="#i-check"/></svg> Recepción confirmada');cargarMisPedidos();
}

// ---------- Lo que más pide cada zona ----------
async function cargarHabitualZona(){
  if(!R||!(UI.P||{}).pedidos)return;
  const k='hab_'+R.id;
  try{
    const{data,error}=await sb.rpc('habitual',{p_restaurantes:[R.id]});
    if(error)throw error;
    DB.habitual=data||[];lsSet(k,DB.habitual);
  }catch(e){DB.habitual=lsGet(k,[])}
  if(!UI.areaElegida&&frecuentes().length)UI.area='__frec__';
  renderPedidoUI();
}
function habitualMap(){
  if(!R||!DEV.origen)return new Map();
  return new Map((DB.habitual||[]).filter(h=>h.restaurante_id===R.id&&mismaZona(h.origen,DEV.origen)).map(h=>[h.producto_id,h]));
}
function frecuentes(){
  const m=habitualMap();if(!m.size)return [];
  return productosZona().filter(p=>m.has(p.id))
    .sort((a,b)=>(m.get(b.id).veces-m.get(a.id).veces)||a.nombre.localeCompare(b.nombre,'es')).slice(0,40);
}
async function repetirUltimo(){
  if(!DEV.origen)return abrirOrigen();
  if(!(UI.mis||[]).length)await cargarMisPedidos();
  const p=(UI.mis||[]).find(x=>x.estado!=='cancelado'&&mismaZona(x.origen,DEV.origen));
  if(!p)return toast('Aún no hay pedidos anteriores desde '+DEV.origen);
  if(itemsCarrito().length&&!await confirmar('Se sumará a lo que ya tienes en el carrito. ¿Continuar?','Añadir'))return;
  const faltan=cargarEnCarrito((p.items||[]).map(i=>({...i,nota:null})));
  renderPedidoUI();
  toast('Cargado el pedido del '+fechaES(p.creado)+(faltan?` (${faltan} productos ya no están en el catálogo)`:''));
}
function verFoto(id){
  const p=DB.productos.find(x=>x.id===id)||(DB.prodAlm&&DB.prodAlm.get(id));if(!p||!p.foto_url)return;
  dialogo({html:`<img class="foto-grande" src="${esc(p.foto_url)}" alt=""><b>${esc(p.nombre)}</b>`,botones:[{texto:'Cerrar',valor:null}]});
}

// ---------- Pedidos sin conexión ----------
function colaKey(){return 'cola_pedidos_'+(UI.user?.id||'')}
function cola(){return lsGet(colaKey(),[])}
function guardarCola(c){lsSet(colaKey(),c);pintarCola()}
function pintarCola(){
  const el=$('cola-aviso');if(!el)return;
  const n=cola().filter(x=>!R||x.payload.restaurante_id===R.id).length;
  el.style.display=n?'flex':'none';el.querySelector('span').innerHTML=n===1?'<b>1 pedido</b> guardado sin conexión: se enviará solo al volver la red.':`<b>${n} pedidos</b> guardados sin conexión: se enviarán solos al volver la red.`;
}
function encolarPedido(payload){
  guardarCola([...cola(),{payload,t:Date.now()}]);
  UI.propios.add(payload.id);
  vaciarCarrito();renderPedidoUI();
  toast('Sin conexión: el pedido se ha guardado y se enviará solo en cuanto vuelva la red',true);
}
async function enviarCola(){
  if(UI._enviandoCola||!sb||!UI.user)return;
  const c=cola();if(!c.length)return;
  UI._enviandoCola=true;let enviados=0;
  try{
    for(const x of c){
      const{error}=await sb.from('pedidos').insert(x.payload);
      if(error&&error.code!=='23505'){
        if(esRed(error)||!await sesionSigue())break;   // con la sesión cerrada se guarda para cuando vuelva a entrar
        toast('No se pudo enviar un pedido guardado: '+error.message,true);
      }else enviados++;
      guardarCola(cola().filter(y=>y.payload.id!==x.payload.id));
    }
  }finally{UI._enviandoCola=false}
  if(enviados){toast(enviados===1?'Se ha enviado el pedido que estaba guardado sin conexión':`Se han enviado ${enviados} pedidos guardados sin conexión`);cargarMisPedidos()}
}
window.addEventListener('online',()=>{enviarCola();if(UI.sinRed&&UI.user){UI.sinRed=false;abrirMiRestaurante()}});
setInterval(()=>{if(navigator.onLine&&cola().length)enviarCola()},30000);
