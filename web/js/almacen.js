// =====================================================================
//  Almacén: preparar pedidos, productos de sus restaurantes, preparación por ubicación y albaranes.
//  Parte de index.html; comparte sus variables y funciones globales.
// =====================================================================

// =====================================================================
//  Almacén
// =====================================================================
function renderAlmacen(){
  const dot=$('dot-alm');
  dot.style.display=DB.pedidos.length?'inline-flex':'none';dot.textContent=DB.pedidos.length;
  const origenes=[...new Set(DB.pedidos.map(p=>p.origen||'Sin indicar'))];
  if(UI.origenAlm&&!origenes.includes(UI.origenAlm))UI.origenAlm='';
  $('f-origen-alm').innerHTML=origenes.length>1?
    [`<button class="chip ${!UI.origenAlm?'active':''}" onclick="UI.origenAlm='';renderAlmacen()">Todos</button>`,
     ...origenes.map((o,i)=>`<button class="chip ${UI.origenAlm===o?'active':''}" data-o="${esc(o)}" onclick="UI.origenAlm=this.dataset.o;renderAlmacen()">${esc(o)}</button>`)].join(''):'';
  const lista=pedidosVisibles();
  const L=$('lista-pedidos');
  pintarSinStockDot();
  document.querySelectorAll('#modo-alm button').forEach(b=>b.classList.toggle('on',b.dataset.m===(UI.modoAlm||'ped')));
  document.body.classList.toggle('modo-ubic',UI.modoAlm==='ubic');
  L.classList.toggle('split',!!lista.length&&almDividida());
  if(lista.length&&UI.modoAlm==='ubic'){L.innerHTML=htmlPicking(lista);return}
  if(lista.length&&almDividida()){L.innerHTML=htmlAlmDividida(lista);return}
  if(!lista.length){L.innerHTML='<div class="empty"><span class="ico"><svg class="ic"><use href="#i-inbox"/></svg></span>No hay pedidos pendientes</div>';return}
  L.innerHTML=lista.map(p=>{
    const open=UI.abiertos.has(p.id)||document.body.classList.contains('grande');
    const n={red:0,amber:0,green:0};p.items.forEach(i=>{if(i.color)n[i.color]++});
    let badges=`<span class="badge b-az">${p.items.length} art.</span>`;
    if(n.red)badges+=` <span class="badge b-r">${n.red} sin stock</span>`;
    if(n.amber)badges+=` <span class="badge b-am">${n.amber} parcial</span>`;
    if(n.green)badges+=` <span class="badge b-v">${n.green} ok</span>`;
    const raros=p.items.filter(it=>inusual(p,it)).length;
    if(raros)badges+=` <span class="badge b-am">${I('trend-up')} ${raros} inusual${raros>1?'es':''}</span>`;
    const rows=p.items.map((it,ix)=>`
      <div class="irow ${it.color?'st-'+esc(it.color):''}">
        <span class="iname">${esc(it.nombre)} <span class="muted">· ${esc(ubicDe(it)||(it.zona?it.zona+' › '+it.area:it.area))}</span>${htmlInusual(p,it)}${it.nota?`<span class="inota"><svg class="ic"><use href="#i-note"/></svg> ${esc(it.nota)}</span>`:''}</span>
        <span class="ifmt"><svg class="ic"><use href="#i-package"/></svg> ${esc(it.formato||it.unidad||'ud')}</span>
        <span class="iqty">${esc(it.cantidad)}</span>
        <div class="cbtns">
          <button class="cbtn r ${it.color==='red'?'sel':''}" onclick="setColor('${p.id}',${ix},'red')" title="Sin stock"></button>
          <button class="cbtn a ${it.color==='amber'?'sel':''}" onclick="setColor('${p.id}',${ix},'amber')" title="Parcial"></button>
          <button class="cbtn g ${it.color==='green'?'sel':''}" onclick="setColor('${p.id}',${ix},'green')" title="Completo"></button>
        </div></div>`).join('');
    const origen=p.origen?`<span class="badge b-origen">${esc(p.origen)}</span>`:'';
    return `<div class="card ${UI.nuevos.has(p.id)?'nuevo':''}">
      <div class="phead" onclick="togglePed('${p.id}')">
        <div class="pavatar"><svg class="ic"><use href="#i-store"/></svg></div>
        <div class="pinfo"><div class="ptitle">${chipRest(p.restaurante_id)}${verTodos()&&restDe(p.restaurante_id).nombre===p.pv_nombre?'':esc(p.pv_nombre)} ${origen}</div>
          <div class="pmeta">${horaES(p.creado)} · ${esc(p.creado_por_nombre||p.persona||'')}${p.editado_at?' · <b>corregido</b>':''}${p.nota?' · <svg class="ic"><use href="#i-note"/></svg>':''} ${badges}</div></div>
        <span class="chev">${open?'▲':'▼'}</span>
      </div>
      <div class="pbody ${open?'open':''}">
        ${p.nota?`<div class="nota-alm"><svg class="ic"><use href="#i-note"/></svg> ${esc(p.nota)}</div>`:''}
        ${rows}
        ${p.preparado_por_nombre?`<div class="autores">En preparación por <b>${esc(p.preparado_por_nombre)}</b></div>`:''}
        <div class="acciones">
          <button class="btn btn-borde btn-sm" onclick="todoVerde('${p.id}')"><svg class="ic"><use href="#i-check"/></svg> Todo surtido</button>
          <button class="btn btn-verde btn-sm" onclick="generarAlbaran('${p.id}')"><svg class="ic"><use href="#i-file"/></svg> Generar albarán</button>
        </div></div></div>`;
  }).join('');
}
// ---------- Tablet y escritorio: lista de pedidos a la izquierda y detalle a la derecha ----------
function almDividida(){return innerWidth>=820&&UI.modoAlm!=='ubic'}
function elegirPedAlm(id){UI.selAlm=id;UI.nuevos.delete(id);renderAlmacen();const d=document.querySelector('.ad-lineas');if(d)d.scrollTop=0}
function estadoAlm(p){
  if(p.items.some(it=>inusual(p,it)))return ['Inusual','b-am',I('trend-up')+' '];
  if(p.preparando_at||p.items.some(i=>i.color))return ['En preparación','b-am',''];
  return ['Nuevo','b-az',''];
}
function htmlAlmDividida(lista){
  if(!lista.some(x=>x.id===UI.selAlm))UI.selAlm=lista[0].id;
  const p=lista.find(x=>x.id===UI.selAlm),r=restDe(p.restaurante_id);
  const izq=lista.map(x=>{
    const rx=restDe(x.restaurante_id),e=estadoAlm(x),marc=x.items.filter(i=>i.color).length;
    return `<button class="ai ${x.id===p.id?'sel':''} ${UI.nuevos.has(x.id)?'nuevo':''}" onclick="elegirPedAlm('${x.id}')">
      <span class="ai-l1"><span class="ai-punto" style="background:${esc(rx.color||'#94a3b8')}"></span><b>${esc(rx.nombre||x.pv_nombre||'')}${x.origen?' · '+esc(x.origen):''}</b><span class="ai-hace">${haceCuanto(x.creado)}</span></span>
      <span class="ai-l2"><span>${x.items.length} art.${marc?` · ${marc} marcados`:''}${x.creado_por_nombre||x.persona?' · '+esc(x.creado_por_nombre||x.persona):''}</span><span class="badge ${e[1]}">${e[2]}${e[0]}</span></span>
    </button>`}).join('');
  const n={red:0,amber:0,green:0};p.items.forEach(i=>{if(i.color)n[i.color]++});
  const marc=n.red+n.amber+n.green,tot=p.items.length;
  const filas=p.items.map((it,ix)=>{
    const m=(c,cl,ic,t)=>`<button class="am ${cl} ${it.color===c?'sel':''}" aria-label="${t}" title="${t}" aria-pressed="${it.color===c}" onclick="setColor('${p.id}',${ix},'${c}')">${I(ic)}</button>`;
    return `<div class="ad-fila ${it.color?'st-'+esc(it.color):''}">
      <div class="ad-prod"><b>${esc(it.nombre)}</b><span class="muted">${esc(ubicDe(it)||(it.zona?it.zona+' › '+(it.area||''):it.area||''))}</span>${htmlInusual(p,it)}${it.nota?`<span class="inota">${I('note')} ${esc(it.nota)}</span>`:''}</div>
      <div class="ad-cant"><b>${esc(it.cantidad)}</b> ${esc(it.formato||it.unidad||'ud')}</div>
      <div class="ad-marcas">${m('green','am-v','check','Completo')}${m('amber','am-a','minus','Parcial')}${m('red','am-r','x','Sin stock')}</div>
    </div>`}).join('');
  const resumen=[n.green?`${n.green} completo${n.green>1?'s':''}`:'',n.amber?`${n.amber} parcial${n.amber>1?'es':''}`:'',n.red?`${n.red} sin stock`:''].filter(Boolean).join(' · ');
  return `<div class="alm-div">
    <div class="ad-izq">${izq}</div>
    <div class="ad-det card">
      <div class="ad-cab">
        ${r.logo_url?`<span class="ad-logo"><img src="${esc(r.logo_url)}" alt="${esc(r.nombre)}"></span>`:`<span class="ad-logo ad-ini" style="background:${esc(r.color||'#334155')}">${esc((r.nombre||'?').slice(0,1))}</span>`}
        <div class="ad-tit"><h3>${esc(r.nombre||p.pv_nombre||'')}${p.origen?' · '+esc(p.origen):''}</h3>
          <span class="muted">${tot} artículo${tot>1?'s':''} · pedido${p.creado_por_nombre||p.persona?' por '+esc(p.creado_por_nombre||p.persona):''} a las ${horaES(p.creado)}${p.editado_at?' · <b>corregido</b>':''}${p.preparado_por_nombre?' · lo prepara '+esc(p.preparado_por_nombre):''}</span></div>
        <button class="btn btn-borde btn-sm" onclick="abrirEscaner()">${I('scan')} Escanear</button>
      </div>
      ${p.nota?`<div class="nota-alm">${I('note')} ${esc(p.nota)}</div>`:''}
      <div class="ad-lineas">${filas}</div>
      <div class="ad-pie">
        <div class="ad-prog"><b>${marc} de ${tot} marcados</b>${resumen?`<span class="muted">${resumen}</span>`:''}
          <div class="ad-barra"><span style="width:${Math.round(marc/tot*100)}%"></span></div></div>
        <button class="btn btn-borde btn-sm" onclick="todoVerde('${p.id}')">${I('check')} Todo surtido</button>
        <button class="btn btn-verde ad-albaran" onclick="generarAlbaran('${p.id}')">${I('file')} Generar albarán</button>
      </div>
    </div></div>`;
}
// Al girar la tablet o cambiar el tamaño de la ventana se cambia de vista
let _almAncho=almDividida();
addEventListener('resize',()=>{const d=almDividida();if(d!==_almAncho){_almAncho=d;if(UI.tab===1)renderAlmacen()}});
function togglePed(id){UI.nuevos.delete(id);UI.abiertos.has(id)?UI.abiertos.delete(id):UI.abiertos.add(id);renderAlmacen()}
async function setColor(pid,ix,color,forzar){
  const p=DB.pedidos.find(x=>x.id===pid);if(!p)return;
  const nuevo=forzar?color:(p.items[ix].color===color?null:color);
  p.items[ix].color=nuevo;renderAlmacen();
  // Solo se cambia ese artículo en el servidor: no pisa lo que marquen otros
  const{data,error}=await sb.rpc('marcar_item',{p_pedido:pid,p_idx:ix,p_color:nuevo});
  if(error)return toast('Error guardando: '+error.message,true);
  if(Array.isArray(data)){p.items=data;renderAlmacen()}
}
async function todoVerde(pid){
  const p=DB.pedidos.find(x=>x.id===pid);if(!p)return;
  p.items.forEach(i=>i.color='green');renderAlmacen();
  const{data,error}=await sb.rpc('marcar_todo',{p_pedido:pid,p_color:'green'});
  if(error)return toast('Error guardando: '+error.message,true);
  if(Array.isArray(data)){p.items=data;renderAlmacen()}
}
async function generarAlbaran(pid){
  const p=DB.pedidos.find(x=>x.id===pid);if(!p)return;
  const sinMarcar=p.items.filter(i=>!i.color).length;
  if(sinMarcar&&!await confirmar(`Hay ${sinMarcar} artículo(s) sin revisar. ¿Generar el albarán igualmente?`))return;
  const{data,error}=await sb.rpc('generar_albaran',{p_pedido:pid});
  if(error){toast(error.message,true);cargarPedidos();return}
  toast('<svg class="ic"><use href="#i-file"/></svg> Albarán '+data.numero+' generado');
  cargarPedidos();cargarAlbaranes();
}

// =====================================================================
//  Albaranes e impresión
// =====================================================================
function htmlAlbaran(a){
  const R=restDe(a.restaurante_id);
  const porArea={};a.items.forEach(i=>{const k=i.zona?i.zona+' › '+i.area:i.area;(porArea[k]=porArea[k]||[]).push(i)});
  const filas=Object.entries(porArea).map(([area,its])=>
    `<tr class="alb-area-row"><td colspan="4">${esc(area)}</td></tr>`+
    its.map(i=>{
      const pl=i.color==='green'?'pl-g':i.color==='amber'?'pl-a':i.color==='red'?'pl-r':'';
      const tx=i.color==='green'?'Completo':i.color==='amber'?'Parcial':i.color==='red'?'Sin stock':'—';
      const ix=a.items.indexOf(i),rec=a.recepcion?a.recepcion.find(r=>r.idx===ix):null;
      return `<tr><td>${pl?'<span class="pill '+pl+'"></span>':''}${esc(i.nombre)}${i.nota?`<br><small style="color:var(--ambar-t)"><svg class="ic"><use href="#i-note"/></svg> ${esc(i.nota)}</small>`:''}${rec&&rec.ok===false?`<br><small class="falta"><svg class="ic"><use href="#i-alert"/></svg> Recepción: ${esc(rec.nota||'no llegó bien')}</small>`:''}</td><td style="text-align:center">${esc(i.cantidad)}</td><td>${esc(i.formato||i.unidad||'ud')}</td><td style="text-align:right;color:var(--gris)">${tx}</td></tr>`;
    }).join('')).join('');
  return `<div class="alb-doc">
    <div class="alb-top">
      <div class="alb-marca">${R.logo_url?`<img src="${esc(R.logo_url)}" alt="">`:''}
        <div><div style="font-size:16px;font-weight:700">${esc(R.nombre)}</div>
        <div class="muted">Albarán de entrega · ${esc(a.pv_nombre)}${a.origen?' · '+esc(a.origen):''}${a.persona?' ('+esc(a.persona)+')':''}</div></div></div>
      <div style="text-align:right"><div class="alb-num">${esc(a.numero)}</div><div class="muted">${fechaES(a.creado)}</div></div>
    </div>
    <table class="alb">
      <thead><tr><th>Artículo</th><th style="text-align:center">Cant.</th><th>Formato</th><th style="text-align:right">Estado</th></tr></thead>
      <tbody>${filas}</tbody>
    </table>
    ${a.nota?`<div class="nota-alm" style="margin-top:10px"><svg class="ic"><use href="#i-note"/></svg> ${esc(a.nota)}</div>`:''}
    <div class="autores" style="margin-top:10px">
      ${a.pedido_por_nombre?`Pedido por <b>${esc(a.pedido_por_nombre)}</b>${a.pedido_creado?' · '+fechaES(a.pedido_creado):''}<br>`:''}
      ${a.preparado_por_nombre?`Preparado por <b>${esc(a.preparado_por_nombre)}</b> · ${fechaES(a.creado)}<br>`:''}
      ${a.recibido_at?`Recibido por <b>${esc(a.recibido_por_nombre||'—')}</b> · ${fechaES(a.recibido_at)}${a.recepcion_nota?' — '+esc(a.recepcion_nota):''}`:'<span class="estado e-servido">Pendiente de confirmar recepción</span>'}
    </div>
  </div>`;
}
function renderAlbaranes(){
  const fpv=$('f-pv'),vp=fpv.value,forg=$('f-org'),vo=forg.value;
  const pvsU=[...new Map(DB.albaranes.map(a=>[a.pv_id,a.pv_nombre])).entries()];
  fpv.innerHTML='<option value="">Todos los puntos de venta</option>'+pvsU.map(([id,n])=>`<option value="${esc(id)}">${esc(n)}</option>`).join('');
  fpv.value=vp;
  const orgs=[...new Set(DB.albaranes.map(a=>a.origen).filter(Boolean))];
  forg.innerHTML='<option value="">Todos los orígenes</option>'+orgs.map(o=>`<option value="${esc(o)}">${esc(o)}</option>`).join('');
  forg.value=vo;forg.style.display=orgs.length?'':'none';
  let albs=DB.albaranes;
  if(fpv.value)albs=albs.filter(a=>a.pv_id===fpv.value);
  if(forg.value)albs=albs.filter(a=>a.origen===forg.value);
  const fe=$('f-est').value;if(fe)albs=albs.filter(a=>a.estado===fe);
  const L=$('lista-albaranes'),chips=DB.albaranes.length?chipsSap('albaran',albs.filter(a=>!a.sap_at).length):'';
  albs=albs.filter(a=>pasaSap(a,true));
  if(!albs.length){L.innerHTML=chips+'<div class="empty"><span class="ico"><svg class="ic"><use href="#i-inbox"/></svg></span>No hay albaranes</div>';return}
  const bm={completo:'<span class="badge b-v">Completo</span>',parcial:'<span class="badge b-am">Parcial</span>',incidencias:'<span class="badge b-r">Con incidencias</span>'};
  L.innerHTML=chips+albs.map(a=>{
    const open=UI.albAbiertos.has(a.id);
    return `<div class="card${claseSap(a)}">
      <div class="phead" onclick="toggleAlb('${a.id}')">
        <div class="pavatar"><svg class="ic"><use href="#i-file"/></svg></div>
        <div class="pinfo">
          <div class="ptitle">${chipRest(a.restaurante_id)}${esc(a.pv_nombre)} <span class="alb-num">${esc(a.numero)}</span>${a.origen?` <span class="badge b-origen">${esc(a.origen)}</span>`:''}</div>
          <div class="pmeta">${fechaES(a.creado)} ${bm[a.estado]||''}</div>
        </div><span class="chev">${open?'▲':'▼'}</span>
      </div>${pieSap('albaran',a,true)}
      <div class="pbody ${open?'open':''}">
        ${open?htmlAlbaran(a):''}
        <div class="me-pie-g" style="margin-top:10px;padding:0"><button class="btn btn-borde btn-sm" onclick="imprimirAlbaran('${a.id}')"><svg class="ic"><use href="#i-printer"/></svg> Imprimir / PDF</button><button class="btn btn-borde btn-sm" onclick="tablaAlbaran('${a.id}')">${I('grid')} Ver tabla</button>${puedeBorrarHist()&&a.pedido_id?`<button class="btn-link rojo" onclick="borrarHistorico('pedido','${a.pedido_id}',${jsTxt('el pedido '+(a.numero||'')+' y su albarán')},()=>{cargarAlbaranes();if(typeof cargarPedidos==='function')cargarPedidos()})">${I('trash')} Borrar</button>`:''}</div>
      </div></div>`;
  }).join('');
}
function tablaAlbaran(id){
  const a=DB.albaranes.find(x=>x.id===id);if(!a)return;const R=restDe(a.restaurante_id);
  const est={green:'Completo',amber:'Parcial',red:'Sin stock'};
  const filas=a.items.map((i,ix)=>{const rec=a.recepcion?a.recepcion.find(r=>r.idx===ix):null;
    return {'Zona':i.zona||'','Área':i.area||'','Producto':i.nombre,'Cantidad':Number(i.cantidad),'Formato':i.formato||i.unidad||'ud','Estado':est[i.color]||'','Recepción':rec&&rec.ok===false?(rec.nota||'no llegó bien'):'','Nota':i.nota||''}});
  verTabla('Albarán '+a.numero+' · '+R.nombre,[['Restaurante',R.nombre],['Albarán',a.numero],['Fecha',fechaES(a.creado)],['Pedido por',a.pedido_por_nombre||''],['Preparado por',a.preparado_por_nombre||'']],
    ['Zona','Área','Producto','Cantidad','Formato','Estado','Recepción','Nota'],filas);
}
function toggleAlb(id){UI.albAbiertos.has(id)?UI.albAbiertos.delete(id):UI.albAbiertos.add(id);renderAlbaranes()}
function imprimirAlbaran(id){
  const a=DB.albaranes.find(x=>x.id===id);if(!a)return;
  if(ES_TAURI&&ES_ANDROID)return toast('En Android, imprime desde la versión web o desde el ordenador',true);
  $('print-area').innerHTML=htmlAlbaran(a);
  document.body.classList.add('printing');
  const fin=()=>{document.body.classList.remove('printing');window.removeEventListener('afterprint',fin)};
  window.addEventListener('afterprint',fin);
  setTimeout(()=>{window.print();setTimeout(fin,1500)},50);
}

// ---------- Almacén: productos de todos sus restaurantes y lo habitual ----------
async function cargarExtrasAlmacen(ids){
  const ahora=Date.now();
  if(DB.prodAlm&&UI.extrasT&&ahora-UI.extrasT<60000&&UI.extrasIds===ids.join())return;
  try{
    const[pa,hb]=await Promise.all([sb.rpc('productos_almacen',{p_restaurantes:ids}),
      (!DB.habAlm||!UI.habT||ahora-UI.habT>600000||UI.extrasIds!==ids.join())?sb.rpc('habitual',{p_restaurantes:ids}):Promise.resolve(null)]);
    if(pa.error)throw pa.error;
    DB.prodAlm=new Map((pa.data||[]).map(p=>[p.id,p]));
    if(hb&&!hb.error){DB.habAlm=new Map((hb.data||[]).map(h=>[h.restaurante_id+'|'+norm(h.origen)+'|'+h.producto_id,h]));UI.habT=ahora}
    UI.extrasT=ahora;UI.extrasIds=ids.join();
  }catch(e){DB.prodAlm=DB.prodAlm||new Map()}
}
function pedidosVisibles(){return DB.pedidos.filter(p=>!UI.origenAlm||(p.origen||'Sin indicar')===UI.origenAlm)}
function ubicDe(it){const p=DB.prodAlm&&DB.prodAlm.get(it.producto_id);return p&&p.ubicacion||''}
function habDe(p,it){return DB.habAlm&&DB.habAlm.get(p.restaurante_id+'|'+norm(p.origen||'')+'|'+it.producto_id)}
function inusual(p,it){
  const h=habDe(p,it),q=Number(it.cantidad)||0;
  return !!(h&&h.veces>=3&&q>=Math.max(h.media*2,h.media+3));
}
function htmlInusual(p,it){
  if(!inusual(p,it))return '';
  const h=habDe(p,it);
  return `<span class="inusual">${I('trend-up')} Inusual: suele pedir ${fmtNum(h.media)}</span>`;
}
function modoAlm(m){UI.modoAlm=m;lsSet('modo_alm',m);renderAlmacen()}
function pintarSinStockDot(){
  const n=DB.prodAlm?new Set([...DB.prodAlm.values()].filter(p=>p.sin_stock).map(p=>norm(p.nombre))).size:0;
  const d=$('dot-ss');if(d){d.style.display=n?'inline-flex':'none';d.textContent=n}
}
// Preparación agrupada por ubicación: un producto, todas las líneas de todos los pedidos
function gruposPicking(lista){
  const grupos=new Map();
  lista.forEach(p=>(p.items||[]).forEach((it,ix)=>{
    const pa=DB.prodAlm&&DB.prodAlm.get(it.producto_id)||{};
    const ubic=pa.ubicacion||'';
    const sec=(it.zona?it.zona+' › ':'')+(it.area||'Sin sección');
    const gk=ubic?'u:'+norm(ubic):'s:'+norm(sec);
    if(!grupos.has(gk))grupos.set(gk,{titulo:ubic||sec,ubic:!!ubic,prods:new Map()});
    const g=grupos.get(gk);
    const fmt=it.formato||it.unidad||'ud';
    const pk=norm(it.nombre)+'|'+norm(fmt);
    if(!g.prods.has(pk))g.prods.set(pk,{nombre:it.nombre,formato:fmt,total:0,lineas:[],pid:it.producto_id,foto:pa.foto_url,sinStock:pa.sin_stock});
    const pr=g.prods.get(pk);pr.total+=Number(it.cantidad)||0;pr.lineas.push({pid:p.id,ix});
  }));
  return [...grupos.values()].sort((a,b)=>(b.ubic-a.ubic)||a.titulo.localeCompare(b.titulo,'es',{numeric:true}));
}
function htmlPicking(lista){
  const gs=gruposPicking(lista);UI.pick=[];
  return `<p class="muted pick-ayuda">Todo lo pendiente junto, ordenado por ubicación. Al marcar un producto se marca en todos los pedidos.</p>`+gs.map(g=>{
    const prods=[...g.prods.values()].sort((a,b)=>a.nombre.localeCompare(b.nombre,'es'));
    return `<div class="card pick-grupo"><div class="pick-head">${I(g.ubic?'pin':'layers')}<b>${esc(g.titulo)}</b><span class="muted">${prods.length} producto${prods.length>1?'s':''}</span></div>`+prods.map(pr=>{
      const i=UI.pick.push(pr)-1;
      const cols=pr.lineas.map(l=>DB.pedidos.find(x=>x.id===l.pid).items[l.ix].color||'');
      const est=cols.every(c=>c===cols[0])?cols[0]:'';
      const chips=pr.lineas.map(l=>{const p=DB.pedidos.find(x=>x.id===l.pid),it=p.items[l.ix];
        return `<span class="pl-chip ${it.color?'c-'+esc(it.color):''}">${esc(restDe(p.restaurante_id).nombre)}${p.origen?' · '+esc(p.origen):''} <b>×${fmtNum(it.cantidad)}</b>${inusual(p,it)?' '+I('trend-up'):''}${it.nota?' '+I('note'):''}</span>`}).join('');
      return `<div class="pick-row ${est?'st-'+esc(est):''}">
        ${pr.foto?`<img class="pfoto" src="${esc(pr.foto)}" loading="lazy" alt="" onclick="verFoto(${jsTxt(pr.pid)})">`:''}
        <div class="pick-info"><b>${esc(pr.nombre)}</b> <span class="muted">${esc(pr.formato)}</span>${pr.sinStock?` <span class="badge b-r">sin stock</span>`:''}
          <div class="pick-lineas">${chips}</div>
          <button class="btn-link pick-ubic" onclick="editarUbicacion(${jsTxt(pr.pid)})">${g.ubic?'Cambiar ubicación':'Indicar ubicación'}</button></div>
        <span class="iqty">${fmtNum(pr.total)}</span>
        <div class="cbtns">
          <button class="cbtn r ${est==='red'?'sel':''}" onclick="pickColor(${i},'red')" title="Sin stock"></button>
          <button class="cbtn a ${est==='amber'?'sel':''}" onclick="pickColor(${i},'amber')" title="Parcial"></button>
          <button class="cbtn g ${est==='green'?'sel':''}" onclick="pickColor(${i},'green')" title="Completo"></button>
        </div></div>`;
    }).join('')+'</div>';
  }).join('')+`<div class="acciones pick-fin">${lista.map(p=>`<button class="btn btn-verde btn-sm" onclick="generarAlbaran('${p.id}')">${I('file')} Albarán ${esc(restDe(p.restaurante_id).nombre)}${p.origen?' · '+esc(p.origen):''}</button>`).join('')}</div>`;
}
async function pickColor(i,color){
  const pr=UI.pick[i];if(!pr)return;
  const todas=pr.lineas.every(l=>DB.pedidos.find(x=>x.id===l.pid)?.items[l.ix].color===color);
  const nuevo=todas?null:color;
  for(const l of pr.lineas){
    const p=DB.pedidos.find(x=>x.id===l.pid);if(!p)continue;
    p.items[l.ix].color=nuevo;
  }
  renderAlmacen();
  for(const l of pr.lineas){
    const{data,error}=await sb.rpc('marcar_item',{p_pedido:l.pid,p_idx:l.ix,p_color:nuevo});
    if(error){toast('Error guardando: '+error.message,true);break}
    const p=DB.pedidos.find(x=>x.id===l.pid);if(p&&Array.isArray(data))p.items=data;
  }
  renderAlmacen();
}
async function preguntarSinStock(pid){
  const pa=DB.prodAlm&&DB.prodAlm.get(pid);if(!pa||pa.sin_stock)return;
  const v=await dialogo({html:`<b>${I('box-off')} ¿«${esc(pa.nombre)}» está sin stock?</b><p class="muted">Si lo marcas, los restaurantes lo verán avisado al pedir hasta que lo marques como repuesto.</p>`,
    botones:[{texto:'Solo en este pedido',valor:null},{texto:'Marcar sin stock',valor:true,clase:'btn-rojo'}]});
  if(v)await cambiarProductoAlmacen(pid,{sin_stock:true},'«'+pa.nombre+'» marcado sin stock');
}
async function cambiarProductoAlmacen(pid,cambios,msg){
  const{data,error}=await sb.rpc('almacen_producto',{p_producto:pid,p_cambios:cambios});
  if(error){toast(error.message,true);return false}
  toast(msg+(data>1?` (en ${data} restaurantes)`:''));
  UI.extrasT=0;
  if((UI.P||{}).almacen)await cargarPedidos();
  if(UI.tab===3||UI.tab===0)cargarCatalogo();
  if(UI.tab===6)cargarResumen();
  return true;
}
async function editarUbicacion(pid){
  const pa=(DB.prodAlm&&DB.prodAlm.get(pid))||DB.productos.find(p=>p.id===pid);if(!pa)return;
  const t=await pedirTexto('Ubicación en el almacén de «'+pa.nombre+'» (p. ej. "Pasillo 3 · Estante B"):',pa.ubicacion||'');
  if(t===null)return;
  cambiarProductoAlmacen(pid,{ubicacion:t.trim()},t.trim()?'Ubicación guardada':'Ubicación quitada');
}
async function verSinStock(){
  const L=[...new Map([...(DB.prodAlm||new Map()).values()].filter(p=>p.sin_stock).map(p=>[norm(p.nombre),p])).values()].sort((a,b)=>a.nombre.localeCompare(b.nombre,'es'));
  const filas=L.map(p=>`<div class="ss-fila"><span><b>${esc(p.nombre)}</b><small class="muted">${p.sin_stock_por?esc(p.sin_stock_por)+' · ':''}${p.sin_stock_at?haceCuanto(p.sin_stock_at):''}</small></span><button class="btn btn-verde btn-sm" onclick="reponer('${p.id}')">Repuesto</button></div>`).join('');
  const v=await dialogo({html:`<b>${I('box-off')} Sin stock en almacén</b><div class="ss-lista">${filas||'<p class="muted">No hay ningún producto marcado sin stock.</p>'}</div>`,
    botones:[{texto:'Marcar otro producto…',valor:'otro'},{texto:'Cerrar',valor:null,clase:'btn-azul'}]});
  if(v==='otro'){const p=await elegirProductoAlmacen('¿Qué producto está sin stock?');if(p)await cambiarProductoAlmacen(p.id,{sin_stock:true},'«'+p.nombre+'» marcado sin stock');verSinStock()}
}
async function reponer(pid){
  document.querySelector('#dlg-botones .btn-azul')?.click();
  const pa=DB.prodAlm&&DB.prodAlm.get(pid);
  await cambiarProductoAlmacen(pid,{sin_stock:false},'«'+(pa?pa.nombre:'')+'» repuesto');
  if(UI.tab===1)verSinStock();
}
async function elegirProductoAlmacen(titulo){
  const nombres=[...new Map([...(DB.prodAlm||new Map()).values()].map(p=>[norm(p.nombre),p])).values()].sort((a,b)=>a.nombre.localeCompare(b.nombre,'es'));
  const v=await dialogo({html:`<b>${esc(titulo)}</b><input id="ep-input" class="dlg-campo" list="ep-lista" placeholder="Escribe el nombre del producto" autocomplete="off"><datalist id="ep-lista">${nombres.map(p=>`<option value="${esc(p.nombre)}">`).join('')}</datalist>`,
    botones:[{texto:'Cancelar',valor:null},{texto:'Aceptar',valor:'ok',clase:'btn-azul'}]});
  if(!v)return null;
  const q=norm($('ep-input').value);if(!q)return null;
  const p=nombres.find(x=>norm(x.nombre)===q)||nombres.find(x=>norm(x.nombre).includes(q));
  if(!p)toast('No encuentro ese producto',true);
  return p||null;
}
