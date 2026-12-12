// =====================================================================
//  Resumen del responsable: avisos, indicadores y consumo.
//  Parte de index.html; comparte sus variables y funciones globales.
// =====================================================================

// ---------- Resumen del responsable ----------
const PERIODOS=[['7','7 días'],['30','30 días'],['mes','Este mes'],['mesant','Mes anterior'],['90','90 días']];
function idsInformes(){return (UI.restaurantes||[]).filter(r=>permisosDe(r).informes).map(r=>r.id)}
function rangoPeriodo(k){
  const h=new Date(),hoy=new Date(h.getFullYear(),h.getMonth(),h.getDate());
  const man=new Date(hoy);man.setDate(man.getDate()+1);
  if(k==='mes')return [new Date(hoy.getFullYear(),hoy.getMonth(),1),man];
  if(k==='mesant')return [new Date(hoy.getFullYear(),hoy.getMonth()-1,1),new Date(hoy.getFullYear(),hoy.getMonth(),1)];
  const d=new Date(man);d.setDate(d.getDate()-(+k));return [d,man];
}
async function cargarResumen(manual){
  const ids=idsInformes();if(!ids.length)return;
  try{
    const[rs,pa,pend,hb,f86]=await Promise.all([
      sb.rpc('resumen_panel',{p_restaurantes:ids}),
      sb.rpc('productos_almacen',{p_restaurantes:ids}),
      sb.from('pedidos').select('id,restaurante_id,origen,items,creado,pv_nombre').in('restaurante_id',ids).eq('estado','pendiente'),
      sb.rpc('habitual',{p_restaurantes:ids}),
      sb.from('faltantes').select('nombre,restaurante_id,creado,creado_por,origen').in('restaurante_id',ids).is('resuelto_at',null)]);
    if(rs.error)throw rs.error;
    UI.resumen=rs.data;
    UI.resSinStock=f86.error?(pa.data||[]).filter(p=>p.sin_stock):(f86.data||[]).map(f=>({nombre:f.nombre,restaurante_id:f.restaurante_id,sin_stock_por:f.creado_por,sin_stock_at:f.creado}));
    const hab=new Map((hb.data||[]).map(h=>[h.restaurante_id+'|'+norm(h.origen)+'|'+h.producto_id,h]));
    UI.resInusual=[];
    (pend.data||[]).forEach(p=>(p.items||[]).forEach(it=>{
      const h=hab.get(p.restaurante_id+'|'+norm(p.origen||'')+'|'+it.producto_id),q=Number(it.cantidad)||0;
      if(h&&h.veces>=3&&q>=Math.max(h.media*2,h.media+3))UI.resInusual.push({prioridad:2,tipo:'inusual',restaurante_id:p.restaurante_id,fecha:p.creado,
        texto:`Pedido inusual · ${it.nombre}: ${fmtNum(q)} ${it.formato||''}`,detalle:`Suele pedir ${fmtNum(h.media)} · ${p.origen||p.pv_nombre||''}`});
    }));
    renderResumenPanel();
    if(!UI.consumo||manual)cargarConsumo();
    if(manual)toast('Resumen actualizado');
  }catch(e){$('res-avisos').innerHTML=`<div class="card card-pad muted">No se pudo cargar el resumen: ${esc(e.message||e)}</div>`}
}
const ICONO_AVISO={incidencia:'alert',sin_empezar:'clock',sin_confirmar:'truck',caducado:'calendar',inusual:'trend-up'};
function renderResumenPanel(){
  const r=UI.resumen||{restaurantes:[],avisos:[]};
  const avisos=[...(r.avisos||[]),...(UI.resInusual||[])].sort((a,b)=>a.prioridad-b.prioridad||new Date(b.fecha)-new Date(a.fecha));
  const d=$('dot-res'),urg=avisos.filter(a=>a.prioridad<=2).length;d.style.display=urg?'inline-flex':'none';d.textContent=urg;
  const multi=(r.restaurantes||[]).length>1;
  $('res-avisos').innerHTML=avisos.length?`<div class="card">${avisos.slice(0,40).map(a=>`<div class="aviso-fila p${a.prioridad}">
      <span class="aviso-ico">${I(ICONO_AVISO[a.tipo]||'alert')}</span>
      <div><b>${esc(a.texto)}</b><small>${multi?esc(restDe(a.restaurante_id).nombre)+' · ':''}${a.tipo==='caducado'?'caducó el '+new Date(a.fecha).toLocaleDateString('es-ES'):haceCuanto(a.fecha)}${a.detalle?' · '+esc(a.detalle):''}</small></div></div>`).join('')}</div>`
    :`<div class="card card-pad todo-ok">${I('check-circle')} Todo en orden: no hay incidencias ni pedidos atascados.</div>`;
  const T=(n,txt,mal)=>`<div class="tile ${mal&&n?'mal':''}"><b>${n}</b><span>${txt}</span></div>`;
  $('res-rest').innerHTML=(r.restaurantes||[]).map(x=>`<div class="card res-card">
      <div class="res-head">${x.logo_url?`<img src="${esc(x.logo_url)}" alt="">`:`<span class="res-ini" style="background:${esc(x.color||'#185FA5')}">${esc((x.nombre||'?').charAt(0))}</span>`}<b>${esc(x.nombre)}</b></div>
      <div class="tiles">${T(x.pedidos_hoy,'Pedidos hoy')}${T(x.sin_empezar,'Sin empezar',true)}${T(x.en_preparacion,'Preparando')}${T(x.sin_confirmar,'Sin confirmar recepción',true)}
        ${T(x.incidencias_7d,'Incidencias 7 días',true)}${T(x.faltas_7d,'Faltas 7 días',true)}${T(x.sin_stock,'En el 86',true)}${T(x.caducados,'Caducados',true)}${T(x.caducan_pronto,'Caducan ≤ 3 días',true)}</div></div>`).join('');
  const L=UI.resSinStock||[];
  $('res-sinstock').innerHTML=L.length?`<div class="card">${L.sort((a,b)=>a.nombre.localeCompare(b.nombre,'es')).map(p=>`<div class="ss-fila"><span><b>${esc(p.nombre)}</b><small class="muted">${multi?esc(restDe(p.restaurante_id).nombre)+' · ':''}${p.sin_stock_por?esc(p.sin_stock_por)+' · ':''}${p.sin_stock_at?haceCuanto(p.sin_stock_at):''}</small></span></div>`).join('')}</div>`
    :`<div class="card card-pad muted">No hay nada en la lista 86.</div>`;
  const sel=$('cons-rest'),ant=sel.value;
  sel.innerHTML=(multi?'<option value="">Todos los restaurantes</option>':'')+(r.restaurantes||[]).map(x=>`<option value="${x.id}">${esc(x.nombre)}</option>`).join('');
  if(ant&&[...sel.options].some(o=>o.value===ant))sel.value=ant;
}
async function cargarConsumo(){
  UI.periodo=UI.periodo||'30';
  $('cons-periodo').innerHTML=PERIODOS.map(([k,t])=>`<button class="chip ${UI.periodo===k?'active':''}" onclick="UI.periodo='${k}';cargarConsumo()">${t}</button>`).join('');
  const[d,h]=rangoPeriodo(UI.periodo);UI.consRango=[d,h];
  $('cons-tabla').innerHTML='<div class="empty">Cargando…</div>';
  const{data,error}=await sb.rpc('consumo',{p_restaurantes:idsInformes(),p_desde:d.toISOString(),p_hasta:h.toISOString()});
  if(error){$('cons-tabla').innerHTML=`<div class="muted">${esc(error.message)}</div>`;return}
  UI.consumo=data||[];renderConsumo();
}
function filasConsumo(){
  const rid=$('cons-rest').value,q=norm($('cons-busca').value);
  const m=new Map();
  (UI.consumo||[]).filter(x=>(!rid||x.restaurante_id===rid)&&(!q||norm(x.producto).includes(q))).forEach(x=>{
    const k=norm(x.producto)+'|'+norm(x.formato);
    const a=m.get(k)||{producto:x.producto,formato:x.formato,zona:x.zona,area:x.area,pedidos:0,cantidad:0,servido:0,sin_stock:0,parcial:0};
    a.pedidos+=+x.pedidos;a.cantidad+=+x.cantidad;a.servido+=+x.servido;a.sin_stock+=+x.sin_stock;a.parcial+=+x.parcial;m.set(k,a);
  });
  return [...m.values()].sort((a,b)=>b.cantidad-a.cantidad||a.producto.localeCompare(b.producto,'es'));
}
function renderConsumo(){
  const F=filasConsumo(),ver=UI.consTodo?F:F.slice(0,60);
  const faltas=F.reduce((s,x)=>s+x.sin_stock,0);
  $('cons-tot').innerHTML=F.length?`<b>${F.length}</b> productos · <b>${fmtNum(F.reduce((s,x)=>s+x.cantidad,0))}</b> unidades pedidas · <b class="${faltas?'rojo':''}">${faltas}</b> veces sin stock`:'';
  $('cons-tabla').innerHTML=F.length?`<div class="tabla-wrap"><table class="tabla-cons"><thead><tr><th>Producto</th><th>Formato</th><th class="n">Pedidos</th><th class="n">Cantidad</th><th class="n">Sin stock</th></tr></thead><tbody>
    ${ver.map(x=>`<tr><td><b>${esc(x.producto)}</b><small class="muted">${esc(x.zona?x.zona+' › ':'')}${esc(x.area)}</small></td><td>${esc(x.formato)}</td><td class="n">${x.pedidos}</td><td class="n"><b>${fmtNum(x.cantidad)}</b></td><td class="n ${x.sin_stock?'rojo':''}">${x.sin_stock||''}</td></tr>`).join('')}</tbody></table></div>
    ${F.length>ver.length?`<div class="mas"><button class="btn-link" onclick="UI.consTodo=true;renderConsumo()">Ver los ${F.length} productos</button></div>`:''}`
    :'<div class="empty">No hay pedidos en este periodo</div>';
}
function exportarConsumo(){
  if(typeof XLSX==='undefined')return toast('Cargando Excel… vuelve a intentarlo en un momento',true);
  if(!UI.consumo)return toast('Aún no hay datos',true);
  const[d,h]=UI.consRango,f=x=>x.toLocaleDateString('es-ES');
  const hasta=new Date(h);hasta.setDate(hasta.getDate()-1);
  const filas=(UI.consumo||[]).filter(x=>!$('cons-rest').value||x.restaurante_id===$('cons-rest').value)
    .sort((a,b)=>a.restaurante.localeCompare(b.restaurante,'es')||(+b.cantidad)-(+a.cantidad))
    .map(x=>({Restaurante:x.restaurante,Zona:x.zona,'Sección':x.area,Producto:x.producto,Formato:x.formato,Pedidos:+x.pedidos,'Cantidad pedida':+x.cantidad,'Cantidad servida':+x.servido,'Veces sin stock':+x.sin_stock,'Veces parcial':+x.parcial}));
  const wb=XLSX.utils.book_new();
  const ws=XLSX.utils.json_to_sheet(filas);ws['!cols']=[{wch:22},{wch:10},{wch:16},{wch:34},{wch:12},{wch:9},{wch:15},{wch:16},{wch:15},{wch:13}];
  XLSX.utils.book_append_sheet(wb,ws,'Consumo');
  const res=((UI.resumen||{}).restaurantes||[]).map(x=>({Restaurante:x.nombre,'Pedidos hoy':+x.pedidos_hoy,'Sin empezar':+x.sin_empezar,'Preparando':+x.en_preparacion,'Sin confirmar recepción':+x.sin_confirmar,'Incidencias 7 días':+x.incidencias_7d,'Faltas 7 días':+x.faltas_7d,'En el 86':+x.sin_stock,'Caducados':+x.caducados,'Caducan ≤ 3 días':+x.caducan_pronto}));
  if(res.length)XLSX.utils.book_append_sheet(wb,XLSX.utils.json_to_sheet(res),'Resumen');
  XLSX.writeFile(wb,`Consumo ${f(d).replace(/\//g,'-')} a ${f(hasta).replace(/\//g,'-')}.xlsx`);
}
