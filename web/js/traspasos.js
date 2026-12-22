// =====================================================================
//  Traspasos: mercancía de un restaurante a otro.
//  · Almacén: elige De y A entre sus restaurantes; la mercancía pasa por el almacén (sin recepción).
//  · Restaurante (v14): De = su restaurante (solo envía lo suyo); A = los restaurantes que comparten
//    almacén con él. Va directa entre locales y el que recibe confirma la recepción.
//  · Siempre a la vista y en grande: De → A (logo y color de cada restaurante).
//  · Artículos: los del surtido de De que también tiene A. Con «Ver todos» salen los demás,
//    con el aviso «A no lo tiene» (avisa, no bloquea).
//  · Sin ID SAP o marcado «No traspasable» en el catálogo maestro: no se puede elegir.
//  · Excel para hacer la operación en SAP (columnas provisionales hasta tener la plantilla de SAP).
//  Parte de index.html; comparte sus variables y funciones globales.
// =====================================================================

const TRA={sub:'nuevo',de:null,a:null,todos:false,marca:{},busca:'',sec:'',hist:[],lineas:{},abiertos:new Set(),enviando:false,destinos:[]};

function restPorId(id){return (enAlm()?(UI.restaurantes||[]):[R,...(TRA.destinos||[])]).find(r=>r&&r.id===id)||null}
function surtidoTr(rid){return (enAlm()?((DB.prodAlm||{})[rid]||[]):(R&&rid===R.id?(DB.productos||[]):[])).filter(p=>p.uso!=='mermas')}
function idsSurtido(rid){
  if(!enAlm()&&R&&rid!==R.id)return new Set((TRA.destinos.find(d=>d.id===rid)||{}).articulos||[]);
  return new Set(surtidoTr(rid).map(p=>p.articulo_id).filter(Boolean));
}
// Traspasos que tiene que recibir este restaurante
function pendientesTr(){return enAlm()||!R?[]:(TRA.hist||[]).filter(t=>t.destino_id===R.id&&t.estado==='enviado'&&!t.anulado_at)}
function pintarDotTr(n){const d=$('dot-tras');if(d){d.style.display=n?'inline-flex':'none';d.textContent=n}}
function subTraspasos(v){
  TRA.sub=v;
  $('tr-st-nuevo').classList.toggle('on',v==='nuevo');$('tr-st-hist').classList.toggle('on',v==='historico');
  $('tr-nuevo').style.display=v==='nuevo'?'block':'none';$('tr-historico').style.display=v==='historico'?'block':'none';
  cargarTraspasos();
}
async function cargarTraspasos(){
  if(!R||!(UI.P||{}).traspasos)return;
  await cargarArticulos();
  if(enAlm())await Promise.all((UI.restaurantes||[]).map(r=>cargarProdAlm(r.id)));
  else{
    TRA.de=R.id;
    try{const{data,error}=await sb.rpc('traspaso_destinos',{p_restaurante:R.id});if(error)throw error;TRA.destinos=data||[];lsSet('tr_dest_'+R.id,TRA.destinos)}
    catch(e){TRA.destinos=lsGet('tr_dest_'+R.id,[]);if(!esRed(e))toast('Error: '+(e.message||e),true)}
    await cargarHistTraspasos(true);
  }
  if(TRA.de&&!restPorId(TRA.de))TRA.de=null;
  if(TRA.a&&(!restPorId(TRA.a)||TRA.a===TRA.de))TRA.a=null;
  if(TRA.sub==='nuevo')pintarTraspaso();else await cargarHistTraspasos();
}
// Por pasos: 1) De · 2) A · 3) artículos. En el paso 3 la dirección queda fija;
// para cambiarla hay que cancelar el traspaso y empezar otro.
function pasoTr(){return !TRA.de?1:!TRA.a?2:3}
function pasosVisibles(){return enAlm()?['De dónde sale','A dónde va','Artículos']:['A dónde va','Artículos']}
function eligeDe(id){TRA.zona=undefined;TRA.de=id;TRA.a=null;TRA.marca={};TRA.sec='';TRA.busca='';TRA.todos=false;pintarTraspaso();window.scrollTo(0,0)}
function eligeA(id){if(id===TRA.de)return;TRA.a=id;TRA.sec='';TRA.secElegida=false;pintarTraspaso();window.scrollTo(0,0)}
function atrasTr(){if(pasoTr()===2){TRA.de=null;pintarTraspaso()}}
async function cancelarTr(){
  const n=marcadasTr().length;
  if(n&&!await confirmar(`¿Cancelar este traspaso? Se pierden los ${n} ${n===1?'artículo marcado':'artículos marcados'}.`,'Cancelar traspaso',true))return;
  TRA.zona=undefined;TRA.de=enAlm()?null:R.id;TRA.a=null;TRA.marca={};TRA.sec='';TRA.busca='';TRA.todos=false;pintarTraspaso();window.scrollTo(0,0);
}
// Cabecera grande De → A
function ladoTraspaso(r,et){
  return `<div class="tr-lado ${r?'':'vacio'}" style="--rc:${esc(r?r.color||'#334155':'#A9B1BA')}">
    <small>${et}</small>
    ${r?`<span class="tr-logo">${r.logo_url?`<img src="${esc(r.logo_url)}" alt="">`:esc((r.nombre||'?').charAt(0))}</span><b>${esc(r.nombre)}</b>`
      :`<span class="tr-logo">?</span><b>${et==='De'?'¿De dónde sale?':'¿A dónde va?'}</b>`}</div>`;
}
function cabeceraDeA(de,a,extra){
  return `<div class="tr-dea">${ladoTraspaso(de,'De')}<span class="tr-flecha" aria-label="a">${I('chevron-right')}</span>${ladoTraspaso(a,'A')}${extra||''}</div>`;
}
// Artículos del surtido de De (una vez cada uno, con su área)
// Artículos de De (una vez cada uno). Con zona elegida, solo los de esa zona y con su sección allí.
function articulosTraspaso(conZona){
  const vistos=new Set(),out=[],porId=new Map((DB.articulos||[]).map(a=>[a.id,a])),z=conZona?TRA.zona:'';
  surtidoTr(TRA.de).filter(p=>!z||mismaZona(p.zona||'',z)).forEach(p=>{const a=porId.get(p.articulo_id);if(!a||vistos.has(a.id))return;vistos.add(a.id);out.push({a,sec:p.area||'Sin área',zona:p.zona||''})});
  return out;
}
function zonasTr(){return [...new Set(surtidoTr(TRA.de).map(p=>p.zona).filter(Boolean))].sort((x,y)=>x.localeCompare(y,'es'))}
// Frecuentes: lo que más ha salido de De en traspasos (últimos 60 días)
async function cargarFrecuentesTr(){
  const de=TRA.de;if(!de)return;
  TRA.frec=TRA.frec||{};const f=TRA.frec[de];if(f&&Date.now()-f.t<10*60000)return;
  try{
    const desde=new Date();desde.setDate(desde.getDate()-60);
    const{data:ts}=await sb.from('traspasos').select('id').eq('origen_id',de).is('anulado_at',null).gte('creado',desde.toISOString()).limit(500);
    const ids=(ts||[]).map(t=>t.id),n={};
    if(ids.length){const L=await cargarTodasLasFilas(()=>sb.from('traspaso_lineas').select('articulo_id,traspaso_id').in('traspaso_id',ids).order('id'));L.forEach(l=>n[l.articulo_id]=(n[l.articulo_id]||0)+1)}
    TRA.frec[de]={t:Date.now(),ids:Object.entries(n).sort((a,b)=>b[1]-a[1]).slice(0,20).map(x=>x[0])};
  }catch(e){TRA.frec[de]={t:Date.now(),ids:[]}}
}
function elegirZonaTr(z){TRA.zona=z;TRA.limite=0;if(TRA.sec!=='__frec__')TRA.sec='__todo__';TRA.secElegida=true;pintarTraspaso()}
function bloqueoTraspaso(a){return !a.id_sap?'Sin ID SAP':a.no_traspasable?'No traspasable':''}
function pasosTr(n){
  const t=pasosVisibles();if(!enAlm())n=n-1;
  return `<ol class="tr-pasos" aria-label="Paso ${n} de ${t.length}">${t.map((x,i)=>`<li class="${i+1<n?'hecho':i+1===n?'on':''}"><span>${i+1<n?I('check'):i+1}</span>${x}</li>`).join('')}</ol>`;
}
function tarjetaRest(r,fn,extra,des){
  return `<button class="tr-rest" style="--rc:${esc(r.color||'#334155')}" onclick="${fn}('${r.id}')" ${des?'disabled':''}>
    <span class="tr-logo">${r.logo_url?`<img src="${esc(r.logo_url)}" alt="">`:esc((r.nombre||'?').charAt(0))}</span>
    <span class="tr-rest-txt"><b>${esc(r.nombre)}</b>${extra?`<small>${extra}</small>`:''}</span>${I('chevron-right')}</button>`;
}
function pintarTraspaso(){
  const c=$('tr-nuevo');if(!c)return;
  if(!enAlm()&&R)TRA.de=R.id;
  const L=enAlm()?(UI.restaurantes||[]):(TRA.destinos||[]),de=restPorId(TRA.de),a=restPorId(TRA.a),n=pasoTr();
  const pend=pendientesTr();
  const avisoPend=pend.length?`<button class="tr-pend" onclick="subTraspasos('historico')">${I('inbox')}<span><b>${pend.length} ${pend.length===1?'traspaso por recibir':'traspasos por recibir'}</b><small>Confírmalo cuando llegue la mercancía</small></span>${I('chevron-right')}</button>`:'';
  if(n===1){
    c.innerHTML=pasosTr(1)+cabeceraDeA(null,null)+`<h3 class="tr-pregunta">¿De qué restaurante sale la mercancía?</h3>
      <div class="tr-rests">${L.map(r=>tarjetaRest(r,'eligeDe',surtidoTr(r.id).length+' productos en su surtido')).join('')}</div>`;
    return;
  }
  if(n===2){
    const enDe=idsSurtido(TRA.de);
    const comun=r=>{const s=idsSurtido(r.id);let k=0;enDe.forEach(x=>{if(s.has(x))k++});return k};
    const dests=L.filter(r=>r.id!==TRA.de);
    c.innerHTML=avisoPend+pasosTr(2)+cabeceraDeA(de,null)+`<h3 class="tr-pregunta">¿A qué restaurante va?</h3>
      <div class="tr-rests">${dests.map(r=>{const k=comun(r);return tarjetaRest(r,'eligeA',k+(k===1?' artículo':' artículos')+' en común con '+esc(de.nombre))}).join('')
        ||`<div class="empty">${esc(de.nombre)} no comparte almacén con ningún otro restaurante. Los traspasos se pueden hacer entre restaurantes enlazados con el mismo almacén.</div>`}</div>
      ${enAlm()?`<button class="btn-link tr-atras" onclick="atrasTr()">${I('chevron-left')} Cambiar el restaurante de origen</button>`:''}`;
    return;
  }
  // Paso 3: dirección fija. El marco se pinta una vez; la lista va aparte (pintarArtsTr) para que
  // buscar o marcar no vuelva a dibujar toda la pantalla.
  if(!TRA.frec||!TRA.frec[TRA.de]){cargarFrecuentesTr().then(()=>{if(pasoTr()===3)pintarTraspaso()})}
  const zonas=zonasTr();
  if(TRA.zona===undefined)TRA.zona=!enAlm()&&DEV.origen&&zonas.some(z=>mismaZona(z,DEV.origen))?zonas.find(z=>mismaZona(z,DEV.origen)):'';
  if(TRA.zona&&!zonas.some(z=>mismaZona(z,TRA.zona)))TRA.zona='';
  if(!enAlm())TRA.todos=false;   // en el restaurante solo lo que tienen los dos (decidido el 13/12)
  const d=datosTr(),fuera=d.todo.filter(x=>!d.enA.has(x.a.id)).length;
  if(TRA.sec&&!['__todo__','__frec__'].includes(TRA.sec)&&!d.secs.includes(TRA.sec))TRA.sec='';
  if(TRA.sec==='__frec__'&&!d.frec.length)TRA.sec='';
  if(!TRA.sec||(!TRA.secElegida&&d.frec.length&&TRA.sec==='__todo__'))TRA.sec=d.frec.length?'__frec__':'__todo__';
  c.innerHTML=avisoPend+pasosTr(3)+cabeceraDeA(de,a,`<span class="tr-fijo">${I('lock')} Dirección fija</span>`)+
    (enAlm()?`<label class="tr-todos"><input type="checkbox" ${TRA.todos?'checked':''} onchange="TRA.todos=this.checked;TRA.cache=null;pintarTraspaso()">
        <span>Ver todos los de ${esc(de.nombre)}<small>${fuera?fuera+' que '+esc(a.nombre)+' no tiene en su surtido':'Todo lo de '+esc(de.nombre)+' lo tiene también '+esc(a.nombre)}</small></span></label>`
      :`<p class="tr-comunes muted">${I('swap')} Productos que tienen ${esc(de.nombre)} y ${esc(a.nombre)}. Busca por nombre para ver el resto.</p>`)+`
<div class="me-busca"><input type="search" class="buscar" id="tr-busca" placeholder="Nombre, ID SAP o código" value="${esc(TRA.busca)}" oninput="buscarTr(this.value)" onkeydown="if(event.key==='Enter')sumarPorCodigoTr(this.value)">
        <button class="btn btn-borde me-esc" onclick="escanearTraspaso()" aria-label="Escanear código de barras">${I('scan')}</button></div>
      ${zonas.length>1?`<div class="tr-zonas" role="group" aria-label="Zona">${['',...zonas].map(z=>`<button class="${(TRA.zona||'')===z?'on':''}" data-z="${esc(z)}" onclick="elegirZonaTr(this.dataset.z)">${z?I('pin')+' '+esc(z):'Todas las zonas'}</button>`).join('')}</div>`:''}
      <div class="chips me-chips" id="tr-chips"></div>
      <div id="tr-arts" class="me-arts"></div>
      <div class="me-barra" id="tr-barra"></div>
      <button class="btn-link rojo tr-cancelar" onclick="cancelarTr()">${I('x')} Cancelar este traspaso</button>`;
  pintarArtsTr();pintarBarraTr();
}
// Datos de la lista, calculados una vez por De / A / zona / «ver todos»
function datosTr(){
  const k=[TRA.de,TRA.a,TRA.zona,TRA.todos,(DB.articulos||[]).length,surtidoTr(TRA.de).length,(((TRA.frec||{})[TRA.de])||{}).t].join('|');
  if(TRA.cache&&TRA.cache.k===k)return TRA.cache;
  const enA=idsSurtido(TRA.a),todo=articulosTraspaso(),todos=articulosTraspaso(true).filter(x=>TRA.todos||enA.has(x.a.id));
  const porId=new Map(todo.map(x=>[x.a.id,x]));
  const frec=((((TRA.frec||{})[TRA.de])||{}).ids||[]).map(id=>porId.get(id)).filter(Boolean).filter(x=>TRA.todos||enA.has(x.a.id));
  const secs=[...new Set(todos.map(x=>x.sec))].sort((x,y)=>x.localeCompare(y,'es'));
  // Texto de búsqueda ya normalizado, para no repetirlo en cada tecla
  todo.forEach(x=>{x.q=x.q||(norm(x.a.nombre)+' '+norm(x.a.id_sap||'')+' '+norm(x.a.codigo||''))});
  return TRA.cache={k,enA,todo,todos,frec,secs,porId};
}
const LIMITE_TR=80;
function pintarArtsTr(){
  const L=$('tr-arts');if(!L)return;
  const d=datosTr(),a=restPorId(TRA.a),de=restPorId(TRA.de),q=norm(TRA.busca||''),cb=(TRA.busca||'').trim();
  let V=TRA.sec==='__frec__'?d.frec:d.todos;
  // Al buscar salen todos los de De (también los que A no tiene, con su aviso)
  if(q)V=d.todo.filter(x=>x.q.includes(q)||String(x.a.codigo_barras||'')===cb);
  else if(TRA.sec!=='__todo__'&&TRA.sec!=='__frec__')V=V.filter(x=>x.sec===TRA.sec);
  const marcadas=d.todo.filter(x=>(TRA.marca[x.a.id]||{}).cant>0&&!V.includes(x));
  V=[...marcadas,...V];
  const total=V.length,lim=TRA.limite||LIMITE_TR;V=V.slice(0,lim);
  const chip=(k,t)=>`<button class="chip ${TRA.sec===k&&!q?'active':''}" data-s="${esc(k)}" onclick="TRA.sec=this.dataset.s;TRA.secElegida=true;TRA.busca='';TRA.limite=0;$('tr-busca').value='';pintarArtsTr()">${esc(t)}</button>`;
  const ch=$('tr-chips');if(ch)ch.innerHTML=(d.frec.length?`<button class="chip frec ${TRA.sec==='__frec__'&&!q?'active':''}" onclick="TRA.sec='__frec__';TRA.secElegida=true;TRA.busca='';TRA.limite=0;$('tr-busca').value='';pintarArtsTr()">${I('star')} Frecuentes</button>`:'')+chip('__todo__','Todo')+d.secs.map(s=>chip(s,s)).join('');
  L.innerHTML=V.map(x=>filaTraspaso(x.a,x.sec,d.enA.has(x.a.id),a)).join('')
    +(total>V.length?`<button class="btn btn-borde" onclick="TRA.limite=(TRA.limite||${LIMITE_TR})+${LIMITE_TR};pintarArtsTr()">Ver más (${total-V.length})</button>`:'')
    ||`<div class="empty">${q?'Nada con «'+esc(TRA.busca)+'» en '+esc(de.nombre)+'.':TRA.todos?esc(de.nombre)+' no tiene productos en su surtido.':esc(de.nombre)+' y '+esc(a.nombre)+' no tienen artículos en común. Activa «Ver todos».'}</div>`;
}
// Buscar: espera a que se deje de teclear un momento y solo repinta la lista
function buscarTr(v){TRA.busca=v;TRA.limite=0;clearTimeout(TRA.tBusca);TRA.tBusca=setTimeout(pintarArtsTr,140)}
function pintarListaTr(){pintarArtsTr()}
function filaTraspaso(a,sec,enA,destino){
  const blo=bloqueoTraspaso(a),m=TRA.marca[a.id]||{cant:0,fmt:formatosDe(a)[0]?.nombre||a.unidad||'ud'},on=m.cant>0;
  const fs=formatosDe(a).slice(0,4),f=fs.find(x=>norm(x.nombre)===norm(m.fmt));
  const fTxt=esc(m.fmt)+(f&&f.factor&&norm(f.nombre)!==norm(a.unidad||'')?' · '+fmtNum(f.factor)+' '+esc(a.unidad||''):'');
  return `<div class="me-fila ${on?'on':''} ${blo?'tr-bloq':''}" id="trf-${a.id}">
    <div class="me-fila-top">
      <div class="me-fila-txt"><b>${esc(a.nombre)}</b>
        <span class="me-fila-sub"><small class="muted">${a.id_sap?'SAP '+esc(a.id_sap)+' · ':''}${esc(sec)}</small>
        ${blo?'':fs.length>1?`<button class="me-fmt-b" onclick="cambiaFmtTr('${a.id}')" aria-label="Cambiar formato (${esc(m.fmt)})">${fTxt} ${I('chevron-right')}</button>`:`<span class="me-fmt-b">${fTxt}</span>`}
        ${blo?`<span class="badge b-r">${blo}</span>`:''}${!enA&&!blo?`<span class="badge b-am">${I('alert')} ${esc(destino.nombre)} no lo tiene</span>`:''}</span></div>
      ${blo?'':`<div class="qty"><button class="qbtn" aria-label="Quitar uno" onclick="cantTr('${a.id}',-1)">−</button>
        <input class="qval" inputmode="decimal" aria-label="Cantidad de ${esc(a.nombre)}" value="${on?fmtNum(m.cant).replace('.',','):''}" placeholder="0" onchange="cantTrTxt('${a.id}',this.value)">
        <button class="qbtn" aria-label="Añadir uno" onclick="cantTr('${a.id}',1)">+</button></div>`}
    </div></div>`;
}
function marcaTr(id){
  if(!TRA.marca[id]){const a=(DB.articulos||[]).find(x=>x.id===id);TRA.marca[id]={cant:0,fmt:a?(formatosDe(a)[0]?.nombre||a.unidad||'ud'):'ud'}}
  return TRA.marca[id];
}
function repintarFilaTr(id){
  const el=$('trf-'+id),a=(DB.articulos||[]).find(x=>x.id===id),dest=restPorId(TRA.a);
  if(el&&a&&dest){const d=datosTr(),x=d.porId.get(id);el.outerHTML=filaTraspaso(a,x?x.sec:'',d.enA.has(id),dest)}
  pintarBarraTr();
}
function cantTr(id,d){const m=marcaTr(id);m.cant=Math.max(0,Math.round((m.cant+d)*1000)/1000);repintarFilaTr(id)}
function cantTrTxt(id,v){const m=marcaTr(id);m.cant=Math.max(0,parseFloat(String(v).replace(',','.'))||0);repintarFilaTr(id)}
function cambiaFmtTr(id){
  const a=(DB.articulos||[]).find(x=>x.id===id);if(!a)return;
  const fs=formatosDe(a).slice(0,4),m=marcaTr(id),i=fs.findIndex(x=>norm(x.nombre)===norm(m.fmt));
  m.fmt=fs[(i+1)%fs.length].nombre;repintarFilaTr(id);
}
function marcadasTr(){return Object.entries(TRA.marca).filter(([,m])=>m.cant>0)}
function pintarBarraTr(){
  const b=$('tr-barra');if(!b)return;
  const L=marcadasTr(),de=restPorId(TRA.de),a=restPorId(TRA.a),enA=datosTr().enA;
  const fuera=L.filter(([id])=>!enA.has(id)).length;
  b.innerHTML=`<div class="me-barra-top"><span class="me-barra-res"><b>${L.length?L.length+(L.length===1?' artículo':' artículos'):'Nada marcado'}</b>
      <small class="${fuera?'rojo':''}">${!L.length?'Pon la cantidad con − / +':fuera?fuera+' que '+esc(a.nombre)+' no tiene':esc(de.nombre)+' → '+esc(a.nombre)}</small></span></div>
    <button class="btn me-anotar-b" id="tr-ok" onclick="hacerTraspaso()" ${L.length&&!TRA.enviando?'':'disabled'}>${I('swap')} ${L.length?'Traspasar '+L.length+(L.length===1?' artículo':' artículos'):'Traspasar'}</button>`;
}
// Escáner: cada lectura suma 1 (solo artículos de De)
function sumarPorCodigoTr(code){
  const t=String(code).trim(),x=articulosTraspaso().find(y=>String(y.a.codigo_barras||'')===t||String(y.a.id_sap||'')===t||String(y.a.codigo||'')===t);
  if(!x)return false;
  if(bloqueoTraspaso(x.a)){toast(x.a.nombre+': '+bloqueoTraspaso(x.a).toLowerCase(),true);return false}
  marcaTr(x.a.id).cant+=1;TRA.busca='';pintarTraspaso();toast(x.a.nombre+': +1');return x.a;
}
function escanearTraspaso(){
  ESC.destino=code=>{
    const a=sumarPorCodigoTr(code);
    if(!a){mensajeEscaner(`${I('alert')} ${esc(String(code).trim())}: no está en ${esc(restPorId(TRA.de)?.nombre||'')} o no se puede traspasar`,false);return}
    mensajeEscaner(`${I('check')} ${esc(a.nombre)}: ${fmtNum(TRA.marca[a.id].cant)} ${esc(TRA.marca[a.id].fmt)}`,true);
  };
  abrirEscanerSimple('Escanear para el traspaso','Cada lectura suma 1.').then(()=>pintarTraspaso());
}
async function hacerTraspaso(){
  const L=marcadasTr(),de=restPorId(TRA.de),a=restPorId(TRA.a);if(!L.length||!de||!a||TRA.enviando)return;
  const enA=idsSurtido(TRA.a),arts=new Map((DB.articulos||[]).map(x=>[x.id,x]));
  const fuera=L.filter(([id])=>!enA.has(id));
  const v=await dialogo({html:`${cabeceraDeA(de,a)}<div style="text-align:left;margin-top:12px;font-size:14px;line-height:1.5">
      ${L.map(([id,m])=>`<div class="tr-res-l"><span>${esc(arts.get(id)?.nombre||'')}${enA.has(id)?'':` <span class="badge b-am">${esc(a.nombre)} no lo tiene</span>`}</span><b>${fmtNum(m.cant)} ${esc(m.fmt)}</b></div>`).join('')}
      ${fuera.length?`<p class="me-aviso" style="margin-top:10px">${I('alert')} ${fuera.length} ${fuera.length===1?'artículo no está':'artículos no están'} en el surtido de ${esc(a.nombre)}. Se puede traspasar igual; revisa que exista en su centro SAP.</p>`:''}
      <div class="cfg-row" style="margin-top:10px"><label for="tr-nota">Nota (opcional)</label><input type="text" id="tr-nota" placeholder="p. ej. para el fin de semana"></div></div>`,
    botones:[{texto:'Cancelar',valor:null},{texto:'Traspasar',valor:'ok',clase:'btn-azul'}]});
  if(v!=='ok')return;
  const nota=(TRA.notaTmp||'').trim();TRA.notaTmp='';
  TRA.enviando=true;pintarBarraTr();
  const p={origen:de.id,destino:a.id,nota:nota||null,cliente_id:nuevoIdMerma(),...(enAlm()?{}:{desde:'restaurante',persona:DEV.persona||null}),
    lineas:L.map(([id,m])=>({articulo_id:id,cantidad:m.cant,formato:m.fmt,factor:factorDe(arts.get(id),m.fmt),formato_sap:formatoSap(id,m.fmt)!==m.fmt?formatoSap(id,m.fmt):null}))};
  const{data,error}=await sb.rpc('traspaso_crear',{p});
  TRA.enviando=false;
  if(error){pintarBarraTr();return toast(esRed(error)?'Sin conexión: el traspaso no se ha guardado. Inténtalo de nuevo con red.':error.message,true)}
  if(TRA.frec)delete TRA.frec[de.id];TRA.zona=undefined;TRA.marca={};TRA.de=enAlm()?null:R.id;TRA.a=null;TRA.sec='';TRA.todos=false;pintarTraspaso();
  const r=await dialogo({html:`${I('check-circle')} <b>Traspaso guardado</b><div style="margin-top:8px">${esc(de.nombre)} → ${esc(a.nombre)} · ${data?.lineas||L.length} ${(data?.lineas||L.length)===1?'artículo':'artículos'}</div><p class="muted" style="margin-top:6px">${enAlm()?'':esc(a.nombre)+' tiene que confirmar la recepción cuando llegue. '}Descarga el Excel para hacer la operación en SAP.</p>`,
    botones:[{texto:'Más tarde',valor:null},{texto:'Descargar Excel SAP',valor:'x',clase:'btn-azul'}]});
  if(r==='x'&&data?.id)await excelTraspaso(data.id);
}
// La nota se lee antes de que se cierre el diálogo
document.addEventListener('input',e=>{if(e.target&&e.target.id==='tr-nota')TRA.notaTmp=e.target.value});

// ---------- Excel SAP (columnas provisionales hasta tener la plantilla de SAP) ----------
async function excelTraspaso(id){
  await cargarArticulos();
  const{data:t,error}=await sb.from('traspasos').select('*').eq('id',id).maybeSingle();
  if(error||!t)return toast(error?error.message:'Traspaso no encontrado',true);
  const L=await cargarTodasLasFilas(()=>sb.from('traspaso_lineas').select('*').eq('traspaso_id',id).order('area').order('nombre'));
  const cab=[['Traspaso',`${t.origen_nombre} → ${t.destino_nombre}`],['De',t.origen_nombre||''],['Centro SAP origen',t.centro_origen||''],['A',t.destino_nombre||''],['Centro SAP destino',t.centro_destino||''],
    ['Fecha',fechaArchivo(t.fecha).replace(/-/g,'/')],['Hecho por',corto86(t.creado_por||'')],...(t.nota?[['Nota',t.nota]]:[])];
  const cols=['Código SAP','Nombre','Cantidad','Formato','Área origen'];
  const filas=L.map(l=>({'Código SAP':l.id_sap||'','Nombre':l.nombre,'Cantidad':Number(l.cantidad),'Formato':l.formato_sap||formatoSap(l.articulo_id,l.formato),'Área origen':l.area||''}));
  if(descargarExcelCab(`Traspaso_${t.origen_nombre}_a_${t.destino_nombre}_${fechaArchivo(t.fecha)}.xlsx`,'Traspaso',cab,cols,filas,[18,36,10,10,16])){
    await sb.rpc('traspaso_exportado',{p_id:id});
    if(TRA.sub==='historico')cargarHistTraspasos();
  }
}

async function tablaTraspaso(id){
  await cargarArticulos();
  const t=(TRA.hist||[]).find(x=>x.id===id),L=TRA.lineas[id]||[];if(!t)return;
  const cols=['Código SAP','Nombre','Cantidad','Formato','Área origen','Recibido'];
  const filas=L.map(l=>({'Código SAP':l.id_sap||'','Nombre':l.nombre,'Cantidad':Number(l.cantidad),'Formato':l.formato_sap||formatoSap(l.articulo_id,l.formato),'Área origen':l.area||'','Recibido':l.recibido==null?'':Number(l.recibido)}));
  verTabla('Traspaso · '+t.origen_nombre+' → '+t.destino_nombre,[['De',t.origen_nombre||''],['Centro SAP origen',t.centro_origen||''],['A',t.destino_nombre||''],['Centro SAP destino',t.centro_destino||''],['Fecha',fechaCorta(t.creado)],['Hecho por',corto86(t.creado_por||'')]],cols,filas);
}
// ---------- Histórico ----------
async function cargarHistTraspasos(sinPintar){
  try{
    const{data,error}=await sb.from('traspasos').select('*').order('creado',{ascending:false}).limit(200);
    if(error)throw error;
    // En un restaurante: lo que envía y lo que recibe
    TRA.hist=(data||[]).filter(t=>enAlm()||(R&&(t.origen_id===R.id||t.destino_id===R.id)));
    const ids=TRA.hist.map(t=>t.id);
    const L=ids.length?await cargarTodasLasFilas(()=>sb.from('traspaso_lineas').select('*').in('traspaso_id',ids).order('nombre').order('id')):[];
    TRA.lineas={};L.forEach(l=>(TRA.lineas[l.traspaso_id]=TRA.lineas[l.traspaso_id]||[]).push(l));
  }catch(e){if(!esRed(e))toast('Error: '+(e.message||e),true)}
  pendientesTr().forEach(t=>TRA.abiertos.add(t.id));
  pintarDotTr(pendientesTr().length);
  if(!sinPintar)pintarHistTraspasos();
}
function estadoTr(t){
  if(t.anulado_at)return '<span class="badge b-r">Anulado</span>';
  if(t.iniciado_por==='restaurante'){
    if(t.estado==='enviado')return '<span class="badge b-am">En camino</span>';
    if(t.estado==='incidencias')return '<span class="badge b-r">Recibido con incidencias</span>';
    return '<span class="badge b-v">Recibido</span>';
  }
  return t.exportado_at?'<span class="badge b-v">Exportado</span>':'<span class="badge b-az">Sin exportar</span>';
}
function tarjetaHistTr(t){
  const L=TRA.lineas[t.id]||[],open=TRA.abiertos.has(t.id),de=restPorId(t.origen_id),a=restPorId(t.destino_id);
  const rest=t.iniciado_por==='restaurante',soyDest=!enAlm()&&R&&t.destino_id===R.id,soyOrig=!enAlm()&&R&&t.origen_id===R.id;
  const recibir=soyDest&&rest&&t.estado==='enviado'&&!t.anulado_at;
  const puedeAnular=!t.anulado_at&&(enAlm()?(!rest||t.estado==='enviado'):(soyOrig&&t.estado==='enviado'));
  const puedeExcel=!t.anulado_at&&(enAlm()?!rest:soyOrig);
  const quien=rest?(soyOrig?'Enviado por '+esc(corto86(t.creado_por||'')):'Lo envió '+esc(t.origen_nombre||'')+(t.creado_por?' ('+esc(corto86(t.creado_por))+')':'')):'Almacén · '+esc(corto86(t.creado_por||''));
  const lin=l=>{const falta=l.recibido!=null&&Number(l.recibido)<Number(l.cantidad);
    return `<div class="me-linea"><span class="me-linea-txt"><b>${esc(l.nombre)}</b><small>SAP ${esc(l.id_sap||'')} · ${esc(l.area||'')}${l.en_destino?'':' · <span class="rojo">'+esc(t.destino_nombre||'')+' no lo tenía</span>'}${falta?' · <span class="rojo">llegaron '+fmtNum(l.recibido)+'</span>':''}</small></span><span class="me-linea-cant"><b>${fmtNum(l.cantidad)}</b><small>${esc(l.formato||'')}</small></span></div>`};
  return `<div class="card tr-hist${claseSap(t)} ${t.anulado_at?'anulado':''} ${recibir?'tr-hist-pend':''}">
    <button class="tr-hist-cab" onclick="TRA.abiertos.has('${t.id}')?TRA.abiertos.delete('${t.id}'):TRA.abiertos.add('${t.id}');pintarHistTraspasos()" aria-expanded="${open}">
      <span class="tr-hist-dea"><span class="tr-n" style="--rc:${esc(de?.color||'#334155')}">${esc(t.origen_nombre||'')}</span>${I('chevron-right')}<span class="tr-n" style="--rc:${esc(a?.color||'#334155')}">${esc(t.destino_nombre||'')}</span></span>
      <small>${fechaCorta(t.creado)} · ${L.length} ${L.length===1?'artículo':'artículos'} · ${quien}${t.nota?' · '+esc(t.nota):''}</small>
      ${t.recibido_at?`<small>Recibido ${fechaCorta(t.recibido_at)} por ${esc(corto86(t.recibido_por||''))}${t.nota_recepcion?' · '+esc(t.nota_recepcion):''}</small>`:''}
      ${estadoTr(t)}</button>
    ${recibir?'':pieSap('traspaso',t,puedeExcel)}
    ${open?`<div class="me-lineas">${L.map(lin).join('')}</div>
      ${t.anulado_at?`<p class="muted" style="padding:0 14px 12px">Anulado por ${esc(corto86(t.anulado_por||''))}${t.anulado_motivo?': '+esc(t.anulado_motivo):''}</p>`:''}
      ${recibir?`<div class="me-pie-g"><button class="btn me-anotar-b" onclick="recibirTraspaso('${t.id}')">${I('package-check')} Confirmar recepción</button></div>`
        :`<div class="me-pie-g"><button class="btn btn-borde btn-sm" onclick="tablaTraspaso('${t.id}')">${I('grid')} Ver tabla</button>${puedeAnular?`<button class="btn btn-borde btn-sm" onclick="anularTraspaso('${t.id}')">${I('x')} Anular</button>`:''}${puedeExcel?`<button class="btn btn-azul btn-sm" onclick="excelTraspaso('${t.id}')">${I('download')} Excel SAP</button>`:''}${puedeBorrarHist()?`<button class="btn-link rojo" onclick="borrarHistorico('traspaso','${t.id}','el traspaso ${esc(t.origen_nombre||'').replace(/'/g,'')} → ${esc(t.destino_nombre||'').replace(/'/g,'')} del ${fechaCorta(t.creado)}',cargarHistTraspasos)">${I('trash')} Borrar</button>`:''}</div>`}`:''}
  </div>`;
}
function pintarHistTraspasos(){
  const c=$('tr-historico');if(!c)return;
  const pend=pendientesTr(),todos=TRA.hist.filter(t=>!pend.includes(t)),listo=t=>!t.anulado_at&&(enAlm()?t.iniciado_por!=='restaurante':!!R&&t.origen_id===R.id),resto=todos.filter(t=>pasaSap(t,listo(t)));
  c.innerHTML=(pend.length?`<h3 class="sec-t">${I('inbox')} Por recibir</h3>${pend.map(tarjetaHistTr).join('')}${todos.length?'<h3 class="sec-t">Histórico</h3>':''}`:'')+(todos.length?chipsSap('traspaso',todos.filter(t=>listo(t)&&!t.sap_at).length):'')+
    (resto.map(tarjetaHistTr).join('')||(todos.length?'<div class="empty">Nada en este filtro.</div>':pend.length?'':'<div class="empty">Todavía no hay traspasos.</div>'));
}
// Recepción: por defecto llegó todo; se corrige lo que no llegó
async function recibirTraspaso(id){
  const t=TRA.hist.find(x=>x.id===id),L=TRA.lineas[id]||[];if(!t)return;
  TRA.recep={};
  const prom=dialogo({html:`<b>${I('package-check')} Confirmar recepción</b><div style="margin-top:6px">${esc(t.origen_nombre)} → ${esc(t.destino_nombre)}</div>
    <p class="muted" style="margin:6px 0 10px;font-size:13.5px">Si algo no llegó o llegó de menos, corrige la cantidad.</p>
    <div style="text-align:left">${L.map(l=>`<div class="tr-rec-l"><span><b>${esc(l.nombre)}</b><small>Enviado: ${fmtNum(l.cantidad)} ${esc(l.formato||'')}</small></span>
      <input type="text" inputmode="decimal" class="tr-rec-q" data-id="${l.id}" value="${fmtNum(l.cantidad).replace('.',',')}" aria-label="Llegaron de ${esc(l.nombre)}"></div>`).join('')}
    <div class="cfg-row" style="margin-top:10px"><label for="tr-rec-nota">Nota (opcional)</label><input type="text" id="tr-rec-nota" placeholder="p. ej. una caja rota"></div></div>`,
    botones:[{texto:'Cancelar',valor:null},{texto:'Confirmar',valor:'ok',clase:'btn-azul'}]});
  let lineas=[],nota='';
  $('dlg-botones').addEventListener('click',()=>{
    lineas=[...document.querySelectorAll('.tr-rec-q')].map(i=>({id:i.dataset.id,recibido:Math.max(0,parseFloat(String(i.value).replace(',','.'))||0)}));
    nota=($('tr-rec-nota')||{}).value||'';
  },{capture:true,once:true});
  if(await prom!=='ok')return;
  const{data,error}=await sb.rpc('traspaso_recibir',{p_id:id,p_lineas:lineas,p_nota:nota,p_persona:DEV.persona||null});
  if(error)return toast(error.message,true);
  toast(data&&data.incidencias?`${I('alert')} Recibido con ${data.incidencias} incidencia${data.incidencias>1?'s':''}`:I('check')+' Traspaso recibido');
  TRA.abiertos.delete(id);cargarHistTraspasos();
}
async function anularTraspaso(id){
  const t=TRA.hist.find(x=>x.id===id);if(!t)return;
  const motivo=await pedirTexto(`¿Anular el traspaso ${t.origen_nombre} → ${t.destino_nombre}?${t.exportado_at?' Ya se exportó: si se cargó en SAP, habrá que corregirlo allí también.':''} Puedes decir por qué (opcional).`,'');
  if(motivo===null)return;
  const{error}=await sb.rpc('traspaso_anular',{p_id:id,p_motivo:motivo});
  if(error)return toast(error.message,true);
  toast('Traspaso anulado');cargarHistTraspasos();
}
