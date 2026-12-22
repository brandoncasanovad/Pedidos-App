// =====================================================================
//  Excel oficial del catálogo: hojas «Articulos», «Surtido» e «Inventario»
//  · Administración (maestro): todas las hojas, todos los restaurantes.
//  · Ajustes (restaurante): solo su Surtido y su Inventario.
//  La base valida y calcula la vista previa (RPC catalogo_importar, v19). Con errores no se aplica nada.
// =====================================================================
const USO_TXT={pedidos:'pedidos y mermas',solo_pedidos:'solo pedidos',mermas:'solo mermas'};
function hojaCat(wb,nombre){const k=wb.SheetNames.find(n=>norm(n)===nombre);return k?wb.Sheets[k]:null}
function esCatalogoOficial(wb){return !!(hojaCat(wb,'articulos')||hojaCat(wb,'surtido')||hojaCat(wb,'inventario'))}
// Filas de una hoja con su número real en Excel. Quita la fila gris de ayuda que lleva la plantilla debajo de los títulos.
function filasCat(ws){
  return XLSX.utils.sheet_to_json(ws,{defval:''}).filter(f=>{
    const g=n=>{const k=Object.keys(f).find(x=>norm(x).replace(/[\s_]+/g,' ')===n);return k?String(f[k]):''};
    return !(f.__rowNum__===1&&(/=/.test(g('baja'))||/vac[ií]o/i.test(g('restaurante')+g('zona')+g('no traspasable'))));
  });
}
const siCat=v=>/^(s[ií]|x|1|true|verdadero)$/i.test(String(v).trim());
function leerCatalogoOficial(wb,soloSurtido){
  const v=x=>x===undefined||x===null?'':String(x).trim();
  const out={articulos:[],surtido:[],inventario:[],descargado:null,sinSurtido:!hojaCat(wb,'surtido')&&!hojaCat(wb,'inventario'),articulosIgnorados:false};
  const wa=hojaCat(wb,'articulos'),ws=hojaCat(wb,'surtido');
  if(wa&&soloSurtido)out.articulosIgnorados=true;
  if(wa&&!soloSurtido){
    const F=filasCat(wa),c=n=>columnaExcel(F,n);
    const cN=c(['producto','nombre']),cS=c(['id sap','idsap']),cU=c(['unidad']),cF=c(['formatos']),cC=c(['categoria']),cB=c(['codigo barras','codigo de barras']),cT=c(['no traspasable']),cX=c(['baja']);
    if(F.length&&!cN&&!cS)throw new Error('En la hoja Articulos no encuentro la columna Producto ni ID_SAP');
    out.articulos=F.map(f=>({fila:f.__rowNum__+1,nombre:cN?v(f[cN]):'',id_sap:cS?v(f[cS]):'',codigo:'',codigo_barras:cB?v(f[cB]):'',unidad:cU?v(f[cU]):'',
      // «Caja=?» en el Excel: todavía no se sabe cuántas unidades trae
      formatos:cF?leerFormatos(v(f[cF]).replace(/\s*=\s*\?/g,'').replace(/\(\s*\?\s*\)/g,'').replace(/\?\s*\)/g,')')):[],
      categoria:cC?v(f[cC]):'',no_traspasable:cT?siCat(f[cT]):null,baja:cX&&siCat(f[cX])?'Sí':''})).filter(f=>f.nombre||f.id_sap);
  }
  if(ws){
    const F=filasCat(ws),c=n=>columnaExcel(F,n);
    const cN=c(['producto','nombre']),cS=c(['id sap','idsap']),cR=c(['restaurante']),cZ=c(['zona']),cP=c(['area pedidos']),cM=c(['area mermas']),cO=c(['stock objetivo']);
    if(F.length&&!cN&&!cS)throw new Error('En la hoja Surtido no encuentro la columna Producto ni ID_SAP');
    if(F.length&&!cP&&!cM)throw new Error('En la hoja Surtido no encuentro las columnas AREA_PEDIDOS y AREA_MERMAS');
    if(F.length&&!soloSurtido&&!cR)throw new Error('En la hoja Surtido no encuentro la columna RESTAURANTE. Sin ella, todo iría a todos los restaurantes');
    const g=(f,k)=>k?v(f[k]):'';
    out.surtido=F.map(f=>({fila:f.__rowNum__+1,nombre:g(f,cN),id_sap:g(f,cS),restaurante:g(f,cR),zona:g(f,cZ),area_pedidos:g(f,cP),area_mermas:g(f,cM),stock:g(f,cO)})).filter(f=>f.nombre||f.id_sap);
  }
  const wi=hojaCat(wb,'inventario');
  if(wi){
    const F=filasCat(wi),c=n=>columnaExcel(F,n),g=(f,k)=>k?v(f[k]):'';
    const cN=c(['producto','nombre']),cS=c(['id sap','idsap']),cR=c(['restaurante']),cU=c(['ubicacion']),cA=c(['area inventario','area']),cF=c(['formato','formatos']),cO=c(['orden']);
    if(F.length&&((!cN&&!cS)||!cU||!cA))throw new Error('En la hoja Inventario faltan columnas: Producto o ID_SAP, UBICACION y AREA_INVENTARIO');
    out.inventario=F.map(f=>({fila:f.__rowNum__+1,nombre:g(f,cN),id_sap:g(f,cS),restaurante:g(f,cR),ubicacion:g(f,cU),area:g(f,cA),formato:g(f,cF),orden:g(f,cO)})).filter(f=>f.nombre||f.id_sap);
  }
  const info=wb.Sheets.Info?XLSX.utils.sheet_to_json(wb.Sheets.Info,{header:1,defval:''}):[];
  const fd=(info.find(r=>norm(r[0])==='descargado')||[])[1];
  if(fd&&!isNaN(new Date(fd)))out.descargado=new Date(fd).toISOString();
  return out;
}
// Vista previa y aplicar. rest = null → maestro (todo); rest = restaurante → solo su Surtido
async function importarCatalogoOficial(wb,rest,reemplazar=false){
  let d;
  try{d=leerCatalogoOficial(wb,!!rest)}catch(e){return toast(esc(e.message||e),true)}
  if(rest&&d.sinSurtido)return toast('Este Excel no tiene la hoja Surtido ni Inventario. La hoja Articulos solo la importa el maestro',true);
  if(!d.articulos.length&&!d.surtido.length&&!d.inventario.length)return toast('El Excel no tiene ninguna fila rellena',true);
  let sobrescribir=false;
  const llamar=aplicar=>sb.rpc('catalogo_importar',{p_articulos:d.articulos,p_surtido:d.surtido,p_inventario:d.inventario,p_restaurante:rest?rest.id:null,p_aplicar:aplicar,p_sobrescribir:sobrescribir,p_reemplazar:reemplazar,p_descargado:d.descargado});
  for(;;){
    toast('Revisando el Excel…');
    const{data:r,error}=await llamar(false);
    if(error)return toast(esc(error.message),true);
    const n=cuentaCat(r),mal=r.errores.length;
    const espera=dialogo({html:htmlCatPrevia(r,{rest,d,sobrescribir,reemplazar}).replace(/>\s*\n\s*</g,'><'),botones:[
      {texto:mal||!n?'Cerrar':'Cancelar',valor:null},{texto:'Recalcular',valor:'modo',clase:'btn-borde ci-recalc'},
      ...(!mal&&n?[{texto:'Aplicar '+n+(n===1?' cambio':' cambios'),valor:'ok',clase:'btn-azul'}]:[])]});
    $('toast').classList.remove('show');
    const recalc=document.querySelector('#dlg-botones .ci-recalc');recalc.style.display='none';
    if($('ci-sobre'))$('ci-sobre').onchange=e=>{sobrescribir=e.target.checked;recalc.click()};
    if($('ci-reem'))$('ci-reem').onchange=e=>{reemplazar=e.target.checked;recalc.click()};
    const v=await espera;
    if(v==='modo')continue;
    if(v!=='ok')return;
    const s=r.surtido||{},qi=(r.inventario||{}).n_quitan||0,rec=r.articulos?r.articulos.recientes.length:0;
    if(rec&&!await confirmar(`${rec} ${rec===1?'artículo se ha cambiado':'artículos se han cambiado'} después de descargar este Excel. Si aplicas, se sustituye lo que se cambió. ¿Seguir?`,'Aplicar igualmente',true))continue;
    if(s.n_quitan&&!await confirmar(`Se ${s.n_quitan===1?'quita 1 producto':'quitan '+s.n_quitan+' productos'} del surtido y ${s.n_quitan===1?'dejará':'dejarán'} de salir en la app. ¿Seguir?`,'Aplicar y quitar',true))continue;
    if(qi&&!await confirmar(`${qi===1?'1 línea sale':qi+' líneas salen'} de las listas de inventario. Los inventarios cerrados no cambian. ¿Seguir?`,'Aplicar y quitar',true))continue;
    toast('Aplicando…');
    const{data:h,error:e2}=await llamar(true);
    if(e2)return toast(esc(e2.message),true);
    if(!h.aplicado){toast('Algo ha cambiado mientras tanto y ahora hay errores. No se ha aplicado nada',true);continue}
    toast(`${I('check')} Catálogo importado: ${cuentaCat(h)} cambios`);
    DB.articulos=null;
    if(R){cargarCatalogo();pintarUbicacionesAjustes()}
    if(rest)cargarArticulos(true);else cargarMaestroAdmin();
    return;
  }
}
function cuentaCat(r){
  const a=r.articulos||{crear:[],cambiar:[],bajas:[]},s=r.surtido||{},i=r.inventario||{};
  return a.crear.length+a.cambiar.length+a.bajas.length+(r.no_traspasables||0)+(s.n_nuevos||0)+(s.n_cambian||0)+(s.n_quitan||0)+(i.n_nuevos||0)+(i.n_cambian||0)+(i.n_quitan||0);
}
function htmlCatPrevia(r,{rest,d,sobrescribir,reemplazar}){
  const a=r.articulos||{crear:[],cambiar:[],bajas:[],recientes:[],iguales:0,omitidos:0},s={nuevos:[],cambian:[],quitan:[],secciones:[],restaurantes:[],n_nuevos:0,n_cambian:0,n_quitan:0,iguales:0,...(r.surtido||{})};
  const sec=(t,L,total,fn,cl='',lim=40)=>total?`<div class="vp-sec ${cl}"><h4>${t} · ${total}</h4>${L.slice(0,lim).map(fn).join('')}${total>Math.min(lim,L.length)?`<div class="muted vp-mas">y ${total-Math.min(lim,L.length)} más</div>`:''}</div>`:'';
  const sitio=x=>`${rest?'':esc(x.restaurante)+' › '}${esc(x.zona||'')} › ${esc(x.area||'')}`;
  const fila=(b,t)=>`<div class="vp-fila"><b>${b}</b><span>${t}</span></div>`;
  const mal=r.errores.length,iv={resumen:[],nuevos:[],quitan:[],n_nuevos:0,n_quitan:0,...(r.inventario||{})};
  const chk=(id,on,t,p)=>`<label class="dlg-check"><input type="checkbox" id="${id}" ${on?'checked':''}> <span>${t}<br><small class="muted">${p}</small></span></label>`;
  const errs=sec('Errores que hay que corregir',r.errores,mal,x=>fila(`${esc(x.hoja)}, fila ${x.fila} · ${esc(x.nombre||'')}`,esc(x.motivo)),'vp-rech',150);
  if(mal)return `<b>El Excel tiene ${mal===1?'1 error':mal+' errores'}</b><p class="muted" style="margin:6px 0 12px">No se ha cambiado nada. Corrige estas filas en el Excel y vuelve a subirlo.</p><div class="vp">${errs}</div>`;
  const cifras=(t,L)=>{L=L.filter(x=>x[1]);return `<div class="vp-cifras"><span class="muted">${t}:</span> ${L.map(([c,n,x])=>`<span class="badge ${c}">${n} ${x}</span>`).join('')||'<span class="muted">sin cambios</span>'}</div>`};
  const cambio=x=>{
    const c=[];
    if(norm(x.area_antes)!==norm(x.area))c.push(`<div class="vp-cambio"><span>Área</span> <s>${esc(x.area_antes||'—')}</s> → <b>${esc(x.area)}</b></div>`);
    if(x.uso_antes!==x.uso)c.push(`<div class="vp-cambio"><span>Sale en</span> <s>${USO_TXT[x.uso_antes]||''}</s> → <b>${USO_TXT[x.uso]}</b></div>`);
    if((x.stock_antes??null)!==(x.stock??null))c.push(`<div class="vp-cambio"><span>Stock objetivo</span> <s>${x.stock_antes??'—'}</s> → <b>${x.stock}</b></div>`);
    return `<div class="vp-fila"><b>${esc(x.nombre)}</b><span>${sitio(x)}</span>${c.join('')||'<div class="vp-cambio">Se pone el nombre del catálogo maestro</div>'}</div>`;
  };
  return `<b>Vista previa${rest?' · '+esc(rest.nombre):''}</b>
    <p class="muted" style="margin:6px 0 10px">Todavía no se ha cambiado nada.${s.restaurantes.length&&!rest?' Surtido de: '+esc(s.restaurantes.join(', '))+'.':''}</p>
    ${r.articulos?cifras('Artículos',[['b-v',a.crear.length,'nuevos'],['b-az',a.cambiar.length+(r.no_traspasables||0),'cambian'],['b-r',a.bajas.length,'de baja']]):''}
    ${d.surtido.length||s.n_quitan?cifras('Surtido',[['b-v',s.n_nuevos,'entran'],['b-az',s.n_cambian,'cambian'],['b-r',s.n_quitan,'se quitan'],['',s.iguales,'iguales']]):''}
    ${r.inventario?cifras('Inventario',[['b-v',iv.n_nuevos,'entran'],['b-az',iv.n_cambian,'cambian'],['b-r',iv.n_quitan,'se quitan'],['',iv.iguales,'iguales']]):''}
    ${r.articulos?chk('ci-sobre',sobrescribir,'Cambiar también los datos de artículos que ya tienen valor',a.omitidos?`${a.omitidos} ${a.omitidos===1?'dato distinto se queda':'datos distintos se quedan'} como está en la app`:'Si no, solo se rellena lo que está vacío'):''}
    ${d.surtido.length||d.inventario.length?chk('ci-reem',reemplazar,'Quitar lo que no está en este Excel','Márcalo solo si el Excel está completo'):''}
    ${a.recientes.length?`<div class="vp-aviso">${I('alert')} <b>Excel antiguo</b>: ${a.recientes.length} ${a.recientes.length===1?'artículo se cambió':'artículos se cambiaron'} en la app después de descargarlo (${a.recientes.slice(0,5).map(x=>esc(x.nombre)).join(', ')}${a.recientes.length>5?'…':''}).</div>`:''}
    ${r.ajenas?`<div class="vp-aviso">${I('alert')} ${r.ajenas===1?'1 fila es':r.ajenas+' filas son'} de otro restaurante y no se ${r.ajenas===1?'tiene':'tienen'} en cuenta. Revisa la columna RESTAURANTE si no lo esperabas.</div>`:''}
    ${d.articulosIgnorados?'<p class="muted vp-nota">La hoja Articulos es solo de consulta: la cambia el maestro.</p>':''}
    <div class="vp">
    ${sec('Se quitan del surtido',s.quitan,s.n_quitan,x=>fila(esc(x.nombre),sitio(x)+' · '+esc(x.motivo)),'vp-rech')}
    ${sec('Se quitan del inventario',iv.quitan,iv.n_quitan,x=>fila(esc(x.nombre),sitio(x)+' · '+esc(x.motivo)),'vp-rech')}
    ${sec('Ubicaciones de inventario',iv.resumen,iv.resumen.length,x=>fila((rest?'':esc(x.restaurante)+' › ')+esc(x.ubicacion)+(x.nueva?' <span class="badge b-v">nueva</span>':''),x.articulos+' artículos · '+esc((x.areas||[]).join(', '))))}
    ${sec('Artículos de baja',a.bajas,a.bajas.length,x=>fila(esc(x.nombre),x.id_sap?'SAP '+esc(x.id_sap):'sin ID SAP'))}
    ${sec('Avisos',r.avisos,r.avisos.length,x=>fila(`${esc(x.hoja)}, fila ${x.fila} · ${esc(x.nombre||'')}`,esc(x.motivo)))}
    ${sec('Secciones nuevas',s.secciones,s.secciones.length,x=>fila(esc(x.area),(rest?'':esc(x.restaurante)+' › ')+esc(x.zona)))}
    ${sec('Artículos nuevos',a.crear,a.crear.length,x=>fila(esc(x.nombre),x.id_sap?'SAP '+esc(x.id_sap):'sin ID SAP'))}
    ${sec('Artículos que cambian',a.cambiar,a.cambiar.length,x=>`<div class="vp-fila"><b>${esc(x.nombre)}</b>${htmlCambios(x.cambios)}</div>`)}
    ${sec('Entran en el surtido',s.nuevos,s.n_nuevos,x=>fila(esc(x.nombre),sitio(x)+' · '+USO_TXT[x.uso]))}
    ${sec('Cambian en el surtido',s.cambian,s.n_cambian,cambio)}
    ${sec('Entran en el inventario',iv.nuevos,iv.n_nuevos,x=>fila(esc(x.nombre),sitio(x)+(x.formato?' · '+esc(x.formato):'')))}
    </div>`;
}

// ---------- Descargar en el mismo formato ----------
// Productos de la app → filas del Excel. Igual en Sala y Cocina → ZONA vacía; igual en todos → RESTAURANTE vacío (solo maestro).
function filasSurtido(productos,restaurantes,zonas,articulos,juntar){
  const art=new Map(articulos.map(a=>[a.id,a])),porR=new Map(restaurantes.map(r=>[r.id,r]));
  const defecto=new Map(restaurantes.map(r=>{const L=zonas.filter(z=>z.restaurante_id===r.id).map(z=>norm(z.nombre)),sc=L.filter(z=>z==='sala'||z==='cocina');return [r.id,new Set(sc.length?sc:L)]}));
  const sitios=new Map();
  productos.forEach(p=>{
    if(!art.has(p.articulo_id)||!porR.has(p.restaurante_id))return;
    const k=[p.restaurante_id,norm(p.zona),p.articulo_id].join('|');
    if(!sitios.has(k))sitios.set(k,{r:p.restaurante_id,z:p.zona||'',a:p.articulo_id,igual:[],ped:[],mer:[]});
    const s=sitios.get(k),x={area:p.area||'',stock:p.stock_objetivo??''};
    (p.uso==='solo_pedidos'?s.ped:p.uso==='mermas'?s.mer:s.igual).push(x);
  });
  const lineas=new Map();   // misma colocación → en qué restaurantes y zonas
  const pon=(s,ap,am,st)=>{
    const k=JSON.stringify([s.a,ap,am,st]);
    if(!lineas.has(k))lineas.set(k,{a:s.a,ap,am,st,donde:new Map()});
    const D=lineas.get(k).donde;if(!D.has(s.r))D.set(s.r,new Map());D.get(s.r).set(norm(s.z),s.z);
  };
  sitios.forEach(s=>{
    s.igual.forEach(x=>pon(s,x.area,x.area,x.stock));
    for(let i=0;i<Math.max(s.ped.length,s.mer.length);i++){
      const p=s.ped[i],m=s.mer[i];
      if(p&&m&&p.stock!==m.stock){pon(s,p.area,'',p.stock);pon(s,'',m.area,m.stock)}   // cada uno con su stock
      else pon(s,p?p.area:'',m?m.area:'',(p||m).stock);
    }
  });
  const out=[];
  lineas.forEach(l=>{
    const zs=new Map();   // zona escrita en el Excel → restaurantes
    l.donde.forEach((Z,r)=>{
      const def=defecto.get(r),todas=def.size>1&&[...def].every(z=>Z.has(z));
      if(todas)zs.set('',[...(zs.get('')||[]),r]);
      Z.forEach((nombre,z)=>{if(!(todas&&def.has(z)))zs.set(nombre,[...(zs.get(nombre)||[]),r])});
    });
    const A=art.get(l.a);
    zs.forEach((rs,zona)=>{
      const todos=juntar&&restaurantes.length>1&&rs.length===restaurantes.length;
      (todos?['']:rs.map(r=>porR.get(r).nombre)).forEach(nom=>out.push({ID_SAP:A.id_sap||'',Producto:A.nombre,RESTAURANTE:nom,ZONA:zona,AREA_PEDIDOS:l.ap,AREA_MERMAS:l.am,STOCK_OBJETIVO:l.st}));
    });
  });
  return out.sort((x,y)=>x.Producto.localeCompare(y.Producto,'es')||x.RESTAURANTE.localeCompare(y.RESTAURANTE,'es')||x.ZONA.localeCompare(y.ZONA,'es'));
}
function filasInventario(invs,ubics,restaurantes,articulos){
  const art=new Map(articulos.map(a=>[a.id,a])),porR=new Map(restaurantes.map(r=>[r.id,r])),porU=new Map(ubics.filter(u=>!u.del_surtido&&porR.has(u.restaurante_id)).map(u=>[u.id,u]));
  return invs.filter(x=>porU.has(x.ubicacion_id)&&art.has(x.articulo_id)).map(x=>{const u=porU.get(x.ubicacion_id),a=art.get(x.articulo_id);
    return {ID_SAP:a.id_sap||'',Producto:a.nombre,RESTAURANTE:porR.get(u.restaurante_id).nombre,UBICACION:u.nombre,AREA_INVENTARIO:x.area,FORMATO:x.formato||'',ORDEN:x.orden}})
    .sort((x,y)=>x.RESTAURANTE.localeCompare(y.RESTAURANTE,'es')||x.UBICACION.localeCompare(y.UBICACION,'es')||x.ORDEN-y.ORDEN);
}
async function descargarCatalogoOficial(rest){
  if(typeof XLSX==='undefined')return toast('Cargando Excel… vuelve a intentarlo en un momento',true);
  try{
    toast('Preparando el Excel…');
    const uno=q=>rest?q.eq('restaurante_id',rest.id):q;
    const descargado=new Date().toISOString();
    const[arts,prods,zonas,ubics,invs]=await Promise.all([
      cargarTodasLasFilas(()=>sb.from('articulos').select('*').eq('activo',true).order('nombre').order('id')),
      cargarTodasLasFilas(()=>uno(sb.from('productos').select('id,restaurante_id,articulo_id,zona,area,uso,stock_objetivo').eq('activo',true)).order('id')),
      cargarTodasLasFilas(()=>uno(sb.from('zonas').select('id,restaurante_id,nombre')).order('id')),
      cargarTodasLasFilas(()=>uno(sb.from('ubicaciones').select('*').eq('activo',true)).order('id')),
      cargarTodasLasFilas(()=>sb.from('ubicacion_articulos').select('id,ubicacion_id,articulo_id,area,orden,formato').order('id'))]);
    const rs=rest?[rest]:(UI.restaurantes||[]).filter(r=>r.activo!==false);
    const wb=XLSX.utils.book_new();
    const hoja=(nombre,cols,filas,anchos)=>{const ws=XLSX.utils.json_to_sheet(filas,{header:cols});ws['!cols']=anchos.map(w=>({wch:w}));ws['!autofilter']={ref:XLSX.utils.encode_range({s:{r:0,c:0},e:{r:Math.max(filas.length,1),c:cols.length-1}})};XLSX.utils.book_append_sheet(wb,ws,nombre)};
    const hA=()=>hoja('Articulos',['ID_SAP','Producto','Unidad','Formatos','Categoria','Codigo_barras','No_traspasable','Baja'],
      arts.map(a=>({ID_SAP:a.id_sap||'',Producto:a.nombre,Unidad:a.unidad||'',Formatos:textoFormatos(a.formatos),Categoria:a.categoria||'',Codigo_barras:a.codigo_barras||'',No_traspasable:a.no_traspasable?'Sí':'',Baja:''})),[11,50,12,28,16,16,15,8]);
    const hS=()=>hoja('Surtido',['ID_SAP','Producto','RESTAURANTE','ZONA','AREA_PEDIDOS','AREA_MERMAS','STOCK_OBJETIVO'],filasSurtido(prods,rs,zonas,arts,!rest),[11,50,18,10,20,20,16]);
    const hI=()=>hoja('Inventario',['ID_SAP','Producto','RESTAURANTE','UBICACION','AREA_INVENTARIO','FORMATO','ORDEN'],filasInventario(invs,ubics,rs,arts),[11,50,18,16,18,16,8]);
    if(rest){hS();hI();hA()}else{hA();hS();hI()}
    const info=XLSX.utils.aoa_to_sheet([['Descargado',descargado],
      ['Surtido','RESTAURANTE vacío = todos. ZONA vacía = Sala y Cocina. AREA_PEDIDOS = sección en Nuevo pedido. AREA_MERMAS = sección al anotar mermas. Área vacía = no sale ahí.'],
      ['Inventario','Una fila por sitio donde se cuenta: el mismo producto puede estar en varias áreas. FORMATO: en qué se cuenta ahí («Caja» o «Unidad, Caja»). ORDEN: el orden de la lista.'],
      ['Articulos',rest?'Solo de consulta: copia de aquí el ID_SAP y el nombre a las otras hojas.':'Un producto por fila. Formatos: «Caja=12 (CJ)». Baja «Sí» = dar de baja.'],['Info','No borres esta hoja.']]);
    info['!cols']=[{wch:12},{wch:110}];XLSX.utils.book_append_sheet(wb,info,'Info');
    XLSX.writeFile(wb,(rest?'Surtido_'+rest.nombre.replace(/[^\wÀ-ÿ\-]+/g,'_'):'Catalogo_maestro')+'_'+isoDe(new Date())+'.xlsx');
  }catch(e){toast('No se pudo descargar: '+esc(e.message||e),true)}
}
async function descargarPlantillaCatalogo(){
  try{
    const r=await fetch('plantilla-catalogo.xlsx',{cache:'no-cache'});if(!r.ok)throw new Error('no disponible');
    const u=URL.createObjectURL(await r.blob()),a=document.createElement('a');
    a.href=u;a.download='Plantilla catalogo Wareorders.xlsx';document.body.appendChild(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(u),10000);
  }catch(e){toast('No se pudo descargar la plantilla: '+esc(e.message||e),true)}
}
