// =====================================================================
//  Lista 86 (faltantes).
//  Parte de index.html; comparte sus variables y funciones globales.
// =====================================================================

// =====================================================================
//  Lista 86 (faltantes)
// =====================================================================
const ORIGEN86={restaurante:['Restaurante','b-v'],almacen:['Almacén','b-az'],albaran:['Albarán','b-r']};
async function cargarFaltantes(){
  if(!R)return;
  const desde=new Date(Date.now()-7*864e5).toISOString();
  try{
    const{data,error}=await sb.from('faltantes').select('*').in('restaurante_id',idsVista())
      .or(`resuelto_at.is.null,resuelto_at.gte.${desde}`).order('creado',{ascending:false}).limit(1000);
    if(error)throw error;
    DB.faltantes=data||[];
  }catch(e){if(UI.tab===7)toast('Error: '+(e.message||e),true);return}
  renderFaltantes();
  if(UI.tab===0&&UI.subPed==='inicio')pintarInicio();
}
// Agrupa por nombre: en la vista del almacén, lo mismo en varios restaurantes sale una vez
function grupos86(L){
  const m=new Map();
  L.forEach(f=>{const k=norm(f.nombre);if(!m.has(k))m.set(k,[]);m.get(k).push(f)});
  return [...m.values()];
}
const ESTADOS86=[['pendiente','Sin gestionar'],['por_pedir','Pendiente de pedir'],['pedido','Pedido realizado'],['en_camino','En camino'],['proveedor','Sin stock proveedor'],['descatalogado','Descatalogado']];
const ESTADO86_TXT=Object.fromEntries(ESTADOS86);
function filtro86(){return UI.f86||'todos'}
function estado86(g){return g[0].estado||'pendiente'}
function renderFaltantes(){
  const L=DB.faltantes||[],act=L.filter(f=>!f.resuelto_at),hist=L.filter(f=>f.resuelto_at);
  const G=grupos86(act);
  const dot=$('dot-86');if(dot){dot.style.display=G.length?'inline-flex':'none';dot.textContent=G.length}
  if(!$('lista-86'))return;
  const cuenta=e=>G.filter(g=>estado86(g)===e).length;
  const fs=[['todos','Todo',G.length],...ESTADOS86.map(([k,t])=>[k,t,cuenta(k)]).filter(x=>x[2]||filtro86()===x[0])];
  $('f-86').innerHTML=fs.map(([k,t,n])=>`<button class="chip ${filtro86()===k?'active':''}" data-click="filtrarFaltantes('${k}')">${t} · ${n}</button>`).join('');
  const ver=filtro86()==='todos'?G:G.filter(g=>estado86(g)===filtro86());
  $('lista-86').innerHTML=ver.length?`<table class="t86"><thead><tr><th class="c-prod">Producto</th><th class="c-desde">Falta desde</th><th class="c-est">Estado</th></tr></thead>
    <tbody>${ver.map(fila86).join('')}</tbody></table>`
    :`<div class="empty">${act.length?'Nada en este estado.':'No falta nada. Cuando algo se acabe, apúntalo con «Apuntar».'}</div>`;
  const H=grupos86(hist).sort((a,b)=>new Date(b[0].resuelto_at)-new Date(a[0].resuelto_at)).slice(0,60);
  $('hist-86').innerHTML=H.length?`<table class="t86 t86-hist"><thead><tr><th class="c-prod">Producto</th><th class="c-desde">Repuesto</th><th class="c-est">Cómo</th></tr></thead>
    <tbody>${H.map(fila86hist).join('')}</tbody></table>`:'<div class="empty">Nada repuesto estos días.</div>';
}
function fila86(g){
  const f=g[0],ids=JSON.stringify(g.map(x=>x.id)),est=estado86(g);
  const rests=verTodos()?`<div>${g.map(x=>chipRest(x.restaurante_id)).join('')}</div>`:'';
  const notas=g.map(x=>x.nota).filter(Boolean);
  const origenes=[...new Set(g.map(x=>x.origen))].map(o=>{const alb=o==='albaran'?g.find(x=>x.albaran_numero):null;
    return `<span class="origen o-${esc(o)}">${esc((ORIGEN86[o]||[o])[0])}${alb?' '+esc(alb.albaran_numero):''}</span>`}).join(' ');
  const masAntiguo=g.reduce((a,x)=>new Date(x.creado)<new Date(a.creado)?x:a,f);
  return `<tr>
    <td class="c-prod"><b>${esc(f.nombre)}</b>${f.zona?`<small>${esc(f.zona)}</small>`:''}${rests}${notas.length?`<small>${I('note')} ${esc(notas.join(' · '))}</small>`:''}</td>
    <td class="c-desde">${haceCuanto(masAntiguo.creado).replace(/^hace /,'')}<small>${fechaCorta(masAntiguo.creado)}</small>${origenes}${f.creado_por?`<small>${esc(corto86(f.creado_por))}</small>`:''}</td>
    <td class="c-est"><select class="est86 est-${esc(est)}" data-change='cambiarEstado86(${esc(ids)},this.value)' aria-label="Estado de ${esc(f.nombre)}">
        ${ESTADOS86.map(([k,t])=>`<option value="${k}" ${k===est?'selected':''}>${t}</option>`).join('')}</select>
      ${f.estado_por&&est!=='pendiente'?`<small>${esc(corto86(f.estado_por))} · ${haceCuanto(f.estado_at)}</small>`:''}
      <button class="btn-repuesto" data-click='resolverFaltante(${esc(ids)},${jsTxt(f.nombre)})'>${I('check')} Repuesto</button></td></tr>`;
}
function fila86hist(g){
  const f=g[0],rests=verTodos()?`<div>${g.map(x=>chipRest(x.restaurante_id)).join('')}</div>`:'';
  return `<tr><td class="c-prod"><b>${esc(f.nombre)}</b>${rests}</td>
    <td class="c-desde">${haceCuanto(f.resuelto_at).replace(/^hace /,'')}<small>${fechaCorta(f.resuelto_at)}</small></td>
    <td class="c-est">${f.resuelto_como==='albaran'?'Servido en albarán':'Repuesto'}${f.resuelto_por?`<small>${esc(corto86(f.resuelto_por))}</small>`:''}
      ${g.length===1?`<button class="btn-link" style="margin-top:4px" data-click="reabrirFaltante('${f.id}')">Volver al 86</button>`:''}</td></tr>`;
}
function corto86(n){return String(n||'').replace(/@.*$/,'')}
function fechaCorta(iso){const d=new Date(iso);return d.toLocaleDateString('es-ES',{day:'numeric',month:'short'})+' · '+d.toLocaleTimeString('es-ES',{hour:'2-digit',minute:'2-digit'})}
async function cambiarEstado86(ids,estado){
  const{error}=await sb.rpc('faltante_estado',{p_ids:ids,p_estado:estado});
  if(error){toast(error.message,true);return cargarFaltantes()}
  (DB.faltantes||[]).forEach(f=>{if(ids.includes(f.id)){f.estado=estado;f.estado_por=UI.cuenta;f.estado_at=new Date().toISOString()}});
  renderFaltantes();toast('Estado: '+ESTADO86_TXT[estado]);
}
async function anadirFaltante(){
  const alm=vistaAlmacen()&&(UI.P||{}).almacen;
  const fuente=(alm&&DB.prodAlm?[...DB.prodAlm.values()]:(DB.productos||[])).filter(p=>p.uso!=='mermas');
  const nombres=[...new Set(fuente.map(p=>p.nombre))].sort((a,b)=>a.localeCompare(b,'es'));
  const rests=alm?(UI.restaurantes||[]).filter(r=>idsVista().includes(r.id)):[];
  const v=await dialogo({html:`<b>${I('box-off')} Apuntar en la lista 86</b>
    <input id="f86-nom" class="dlg-campo" list="f86-lista" placeholder="Producto (o escribe lo que falta)" autocomplete="off">
    <datalist id="f86-lista">${nombres.map(n=>`<option value="${esc(n)}">`).join('')}</datalist>
    <input id="f86-nota" class="dlg-campo" placeholder="Nota (opcional)" autocomplete="off">
    ${rests.length>1?`<div class="muted" style="margin-top:10px;font-size:13px">Falta para:</div><div class="f86-rests">${rests.map(r=>`<label><input type="checkbox" class="f86-r" value="${r.id}" checked> ${esc(r.nombre)}</label>`).join('')}</div>`:''}`,
    botones:[{texto:'Cancelar',valor:null},{texto:'Apuntar',valor:'ok',clase:'btn-rojo'}]});
  if(!v)return;
  const nom=$('f86-nom').value.trim(),nota=$('f86-nota').value.trim();
  if(!nom)return toast('Escribe qué falta',true);
  const ids=rests.length>1?[...document.querySelectorAll('.f86-r:checked')].map(x=>x.value):(rests.length?[rests[0].id]:[R.id]);
  if(!ids.length)return toast('Elige al menos un restaurante',true);
  const{data,error}=await sb.rpc('faltante_anadir',{p_restaurantes:ids,p_nombre:nom,p_nota:nota||null,p_origen:alm?'almacen':'restaurante'});
  if(error)return toast(error.message,true);
  toast(data?`${I('box-off')} «${esc(nom)}» apuntado en el 86`+(data>1?` (${data} restaurantes)`:''):'Ya estaba en la lista 86');
  await cargarFaltantes();
  if(UI.P.pedidos||UI.P.catalogo)cargarCatalogo();
}
async function resolverFaltante(ids,nombre){
  const{error}=await sb.rpc('faltante_resolver',{p_ids:ids});
  if(error)return toast(error.message,true);
  toast(`${I('check')} «${esc(nombre)}» repuesto`);
  await cargarFaltantes();
  if(UI.P.pedidos||UI.P.catalogo)cargarCatalogo();
}
async function reabrirFaltante(id){
  const{error}=await sb.rpc('faltante_reabrir',{p_id:id});
  if(error)return toast(error.message,true);
  toast('Vuelve a estar en el 86');
  await cargarFaltantes();
}
function haceCuanto(iso){const m=Math.round((Date.now()-new Date(iso))/60000);if(m<1)return 'ahora';if(m<60)return 'hace '+m+' min';const h=Math.round(m/60);if(h<48)return 'hace '+h+' h';return 'hace '+Math.round(h/24)+' días'}
function cargarScript(src){return new Promise((ok,ko)=>{if(document.querySelector(`script[data-src="${src}"]`))return ok();const s=document.createElement('script');s.src=src;s.dataset.src=src;s.onload=()=>ok();s.onerror=()=>ko(new Error('No se pudo cargar '+src));document.head.appendChild(s)})}
