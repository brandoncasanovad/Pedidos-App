// =====================================================================
//  Plataforma: pantalla de inicio con los módulos, catálogo maestro y
//  utilidades compartidas por Mermas e Inventarios.
//  Usa las funciones globales de index.html ($, esc, I, toast, dialogo…).
// =====================================================================

const FORMATOS_BASE=['Unidad','Caja','Saco','Palet','Bolsa','Botella','Garrafa','Paquete','Rollo','Barril'];
const MODULOS={
  pedidos:{nombre:'Pedidos',icono:'cart',txt:'Pedir al almacén, lista 86 y albaranes'},
  mermas:{nombre:'Mermas',icono:'merma',txt:'Registrar mermas y caducidades y exportarlas al ERP'},
  inventarios:{nombre:'Inventarios',icono:'clipboard',txt:'Contar por ubicación y exportar a SAP'},
  traspasos:{nombre:'Traspasos',icono:'swap',txt:'Enviar mercancía a otro restaurante del mismo almacén y recibir la que te envían'},
  bitacora:{nombre:'Bitácora',icono:'note',txt:'Tareas de apertura y cierre, notas, averías y calendario del mes'}
};
// Lo que hace cada función vista desde el almacén
const TXT_ALM={bitacora:'Tareas de apertura y cierre del almacén, notas, averías y calendario',traspasos:'Pasar mercancía de un restaurante a otro',pedidos:'Preparar los pedidos de los restaurantes, albaranes y lista 86',mermas:'Mermas de cada restaurante por área, con Excel por área',inventarios:'Contar el surtido de cada restaurante por área'};
// En el almacén, Mermas e Inventario trabajan sobre el restaurante elegido en los chips (RM);
// en un restaurante, RM es el propio restaurante (R).
function enAlm(){return typeof vistaAlmacen==='function'&&vistaAlmacen()}
Object.defineProperty(window,'RM',{configurable:true,get(){
  if(!enAlm())return R;
  const L=UI.restaurantes||[];return L.find(r=>r.id===UI.restAlm)||L[0]||R;
}});
// Surtido de pedidos de un restaurante (el almacén lo necesita de varios)
async function cargarProdAlm(id){
  DB.prodAlm=DB.prodAlm||{};
  if(DB.prodAlm[id]&&Date.now()-(DB.prodAlm[id]._t||0)<5*60000)return DB.prodAlm[id];
  try{
    const L=await cargarTodasLasFilas(()=>sb.from('productos').select('id,articulo_id,area,zona,activo,nombre,uso').eq('restaurante_id',id).eq('activo',true).order('nombre').order('id'));
    L._t=Date.now();DB.prodAlm[id]=L;lsSet('prodalm_'+id,L);
  }catch(e){DB.prodAlm[id]=lsGet('prodalm_'+id,[]);if(!esRed(e))toast('Error: '+(e.message||e),true)}
  return DB.prodAlm[id];
}
function prodsDe(id){return enAlm()?((DB.prodAlm||{})[id]||[]):(DB.productos||[])}
// Área (sección de pedidos) de un artículo en un restaurante
function areaDe(rid,aid){const p=prodsDe(rid).find(x=>x.articulo_id===aid);return p?(p.area||'Sin área'):''}
// Chips de restaurante del almacén (arriba de Mermas e Inventario)
function pintarRestsAlm(cont,fn){
  const c=$(cont);if(!c)return;
  if(!enAlm()){c.innerHTML='';c.style.display='none';return}
  const L=UI.restaurantes||[],act=RM;
  c.style.display='block';
  c.innerHTML=`<div class="alm-rests-t">${I('store')} Restaurante</div><div class="chips alm-chips">${L.map(r=>`<button class="chip alm-chip ${act&&act.id===r.id?'active':''}" style="--rc:${esc(r.color||'#334155')}" onclick="UI.restAlm='${r.id}';${fn}()">${logoMini(r)}${esc(r.nombre)}</button>`).join('')}</div>`;
}
function logoMini(r){return `<span class="logo-mini" style="background:${esc(r.color||'#334155')}">${r.logo_url?`<img src="${esc(r.logo_url)}" alt="">`:esc((r.nombre||'?').charAt(0))}</span>`}
// Abreviaturas de SAP: SAP no admite el nombre completo («Unidad» → UN). Lo que no está en la lista sale con su nombre
const UNIDADES_SAP={un:'UN',ud:'UN',uds:'UN',und:'UN',unidad:'UN',unidades:'UN',cj:'CJ',caja:'CJ',cajas:'CJ',kg:'KG',kilo:'KG',kilos:'KG',l:'L',litro:'L',litros:'L'};
function unidadSap(t){return UNIDADES_SAP[norm(t||'').replace(/\.$/,'')]||t||''}
// La del catálogo («Caja=12 (CJ)») manda; si no tiene, la de la lista
function formatoSap(aid,formato){
  const a=(DB.articulos||[]).find(x=>x.id===aid);
  const f=a&&formatosDe(a).find(x=>norm(x.nombre)===norm(formato||''));
  return (f&&f.sap)||unidadSap(formato);
}
function fechaArchivo(d){const x=d?new Date(String(d).length===10?d+'T12:00':d):new Date();return String(x.getDate()).padStart(2,'0')+'-'+String(x.getMonth()+1).padStart(2,'0')+'-'+x.getFullYear()}
// Excel con cabecera (datos del documento arriba) y la tabla debajo
function descargarExcelCab(nombreArchivo,hoja,cab,cols,filas,anchos){
  if(typeof XLSX==='undefined'){toast('Cargando Excel… vuelve a intentarlo en un momento',true);return false}
  const aoa=[...cab,[],cols,...filas.map(f=>cols.map(c=>f[c]??''))];
  const wb=XLSX.utils.book_new(),ws=XLSX.utils.aoa_to_sheet(aoa);
  if(anchos)ws['!cols']=anchos.map(w=>({wch:w}));
  XLSX.utils.book_append_sheet(wb,ws,hoja);
  XLSX.writeFile(wb,nombreArchivo.replace(/[^\wÀ-ÿ.\- ]+/g,'_'));
  return true;
}
// Un Excel por área (almacén): Tipo_Restaurante_Area_DD-MM-AAAA.xlsx
// ---------- Ver un histórico como hoja de cálculo y copiar columnas (para pasarlo a SAP) ----------
// cab: [[etiqueta,valor]] · cols: nombres de columna · filas: objetos con esas claves
function valorCelda(v){return typeof v==='number'?String(Math.round(v*1000)/1000).replace('.',','):(v==null?'':String(v))}
async function copiarTexto(t){
  try{await navigator.clipboard.writeText(t);return true}catch(e){}
  const a=document.createElement('textarea');a.value=t;a.style.cssText='position:fixed;left:-9999px';document.body.appendChild(a);a.select();
  let ok=false;try{ok=document.execCommand('copy')}catch(e){}a.remove();return ok;
}
function verTabla(titulo,cab,cols,filas){
  cerrarTabla();
  const VT=window.VT={cols,filas};
  const d=document.createElement('div');d.id='vt';d.className='vt-ov';d.setAttribute('role','dialog');d.setAttribute('aria-label',titulo);
  d.innerHTML=`<div class="vt-caja">
    <div class="vt-cab"><b>${I('grid')} ${esc(titulo)}</b><button class="btn-icon" onclick="cerrarTabla()" aria-label="Cerrar">${I('x')}</button></div>
    ${cab&&cab.length?`<div class="vt-info">${cab.map(([k,v])=>`<span><small>${esc(k)}</small> ${esc(valorCelda(v))}</span>`).join('')}</div>`:''}
    <div class="vt-acc"><button class="btn btn-azul btn-sm" onclick="copiarTabla()">${I('copy')} Copiar todo</button>
      <small class="muted">${filas.length} ${filas.length===1?'fila':'filas'} · «Copiar» en cada columna copia solo esa columna, lista para pegar en SAP o en Excel.</small></div>
    <div class="vt-scroll"><table class="vt-t"><thead><tr><th class="vt-n">#</th>${cols.map((c,i)=>`<th><span>${esc(c)}</span><button class="vt-cp" onclick="copiarColumna(${i})">${I('copy')} Copiar</button></th>`).join('')}</tr></thead>
      <tbody>${filas.map((f,n)=>`<tr><td class="vt-n">${n+1}</td>${cols.map(c=>`<td class="${typeof f[c]==='number'?'vt-num':''}">${esc(valorCelda(f[c]))}</td>`).join('')}</tr>`).join('')||`<tr><td colspan="${cols.length+1}" class="muted">Sin filas.</td></tr>`}</tbody></table></div>
  </div>`;
  d.addEventListener('click',e=>{if(e.target===d)cerrarTabla()});
  document.body.appendChild(d);
}
function cerrarTabla(){const d=$('vt');if(d)d.remove()}
document.addEventListener('keydown',e=>{if(e.key==='Escape'&&$('vt'))cerrarTabla()});
async function copiarColumna(i){
  const V=window.VT;if(!V)return;const c=V.cols[i];
  const ok=await copiarTexto(V.filas.map(f=>valorCelda(f[c])).join('\n'));
  toast(ok?I('check')+' Columna «'+c+'» copiada ('+V.filas.length+' filas)':'No se pudo copiar',!ok);
}
async function copiarTabla(){
  const V=window.VT;if(!V)return;
  const t=[V.cols.join('\t'),...V.filas.map(f=>V.cols.map(c=>valorCelda(f[c]).replace(/[\t\n]/g,' ')).join('\t'))].join('\n');
  const ok=await copiarTexto(t);
  toast(ok?I('check')+' Tabla copiada: pégala en Excel o en SAP':'No se pudo copiar',!ok);
}
// ---------- Borrar del histórico (solo el maestro) ----------
function puedeBorrarHist(){return !!(UI.rol&&UI.rol.superadmin)}
// ---------- «Cargado en SAP» en los históricos ----------
// Marca lo que ya se ha pasado a SAP: la tarjeta queda en verde, con quién y cuándo. Se puede quitar.
const SAP={filtro:'todos',tipos:{
  inventario:{lista:()=>INV.hist||[],pintar:()=>renderHistoricoInv()},
  merma:{lista:()=>MER.jornadas||[],pintar:()=>pintarHistoricoMermas()},
  traspaso:{lista:()=>TRA.hist||[],pintar:()=>pintarHistTraspasos()},
  albaran:{lista:()=>DB.albaranes||[],pintar:()=>renderAlbaranes()}}};
function pieSap(tipo,x,listo){
  if(x.sap_at)return `<div class="sap-pie"><button class="btn btn-sm btn-verde" onclick="marcarSap('${tipo}','${x.id}',false,this)" aria-pressed="true">${I('check-circle')} Cargado en SAP</button><small>${fechaCorta(x.sap_at)}${x.sap_por?' · '+esc(corto86(x.sap_por)):''}</small></div>`;
  return listo?`<div class="sap-pie"><button class="btn btn-sm btn-borde" onclick="marcarSap('${tipo}','${x.id}',true,this)" aria-pressed="false">${I('check')} Marcar como cargado en SAP</button></div>`:'';
}
function claseSap(x){return x.sap_at?' sap-ok':''}
function chipsSap(tipo,pendientes){
  return `<div class="chips">${[['todos','Todos'],['no','Por cargar'+(pendientes?' ('+pendientes+')':'')],['si','Cargados en SAP']].map(([k,t])=>`<button class="chip ${SAP.filtro===k?'active':''}" onclick="SAP.filtro='${k}';SAP.tipos['${tipo}'].pintar()">${t}</button>`).join('')}</div>`;
}
function pasaSap(x,listo){return SAP.filtro==='todos'||(SAP.filtro==='si'?!!x.sap_at:!x.sap_at&&listo)}
async function marcarSap(tipo,id,si,b){
  if(!si&&!await confirmar('¿Quitar la marca de «Cargado en SAP»? En SAP no cambia nada.','Quitar la marca'))return;
  if(b)b.disabled=true;
  const{data,error}=await sb.rpc('sap_marcar',{p_tipo:tipo,p_id:id,p_cargado:si,p_persona:(!enAlm()&&DEV.persona)||null});
  if(error){if(b)b.disabled=false;return toast(error.message,true)}
  const x=SAP.tipos[tipo].lista().find(y=>y.id===id);if(x)Object.assign(x,data);
  toast(si?I('check')+' Marcado como cargado en SAP':'Marca quitada');SAP.tipos[tipo].pintar();
}
async function borrarHistorico(tipo,id,que,despues){
  if(!puedeBorrarHist())return;
  if(!await confirmar(`¿Borrar ${que}?\n\nSe borra para siempre del histórico y no se puede deshacer. Si ya se pasó a SAP, allí no cambia nada. Queda anotado en el historial de administración.`,'Borrar para siempre',true))return;
  const{error}=await sb.rpc('historico_borrar',{p_tipo:tipo,p_id:id});
  if(error)return toast(error.message,true);
  toast(I('trash')+' Borrado del histórico');
  if(despues)despues();
}
async function excelsPorArea(tipo,rest,fecha,quien,cols,filas,anchos,extraCab){
  const areas={};filas.forEach(f=>{const a=f._area||'Sin área';(areas[a]=areas[a]||[]).push(f)});
  const L=Object.keys(areas).sort((a,b)=>a.localeCompare(b,'es'));let n=0;
  for(const a of L){
    const cab=[['Restaurante',rest],['Área',a],['Fecha',fechaArchivo(fecha).replace(/-/g,'/')],['Hecho por',quien||''],...(extraCab||[])];
    if(descargarExcelCab(`${tipo}_${rest}_${a}_${fechaArchivo(fecha)}.xlsx`,tipo,cab,cols,areas[a],anchos))n++;
    await new Promise(r=>setTimeout(r,450));     // varias descargas seguidas: el navegador las acepta mejor con una pausa
  }
  if(n>1)toast(`${I('download')} ${n} Excel descargados, uno por área`);
  return n;
}

// ---------- Módulos disponibles para la cuenta en este restaurante ----------
function modulosDisponibles(){
  if(!R)return [];
  if(vistaAlmacen()){const P=UI.P||{};return ['pedidos',...(P.mermas?['mermas']:[]),...(P.inventarios?['inventarios']:[]),...(P.traspasos?['traspasos']:[]),...(P.bitacora?['bitacora']:[])]}
  const P=UI.P||{},m=[];
  if(P.pedidos||P.almacen||P.albaranes||P.informes||P.catalogo)m.push('pedidos');
  if(P.mermas||P.caducidades)m.push('mermas');
  if(P.inventarios)m.push('inventarios');
  if(P.traspasos)m.push('traspasos');
  if(P.bitacora)m.push('bitacora');
  return m;
}
// ¿La pestaña n pertenece al módulo abierto? (Ajustes y Administración son comunes)
function enModulo(n){
  const m=UI.modulo||'pedidos';
  if(n===3)return m!=='bitacora';   // la bitácora se ajusta en su pestaña Gerente
  if(n===4)return true;
  if(n===5)return true;   // Caducidades: en todas las funciones (pedido por Brandon el 14/12)
  if(n===8)return m==='mermas';
  if(n===9)return m==='inventarios';
  if(n===10)return m==='traspasos';
  if(n===11)return m==='bitacora';
  return m==='pedidos';
}
function decidirModulo(){
  const mods=modulosDisponibles();
  if(!mods.includes(UI.modulo))UI.modulo=mods.length===1?mods[0]:null;
  const b=$('btn-modulo');
  if(b){b.style.display=mods.length>1?'flex':'none';$('btn-modulo-txt').textContent=UI.modulo?MODULOS[UI.modulo].nombre:'Inicio'}
  // En los dispositivos de restaurante se pregunta primero quién lo usa
  if(necesitaQuien()){UI.modulo=null;mostrarLanzador();return}
  if(UI.modulo)ocultarLanzador();else mostrarLanzador();
}

// ---------- Entrada: ¿Quién eres? → ¿Qué vas a hacer? ----------
// Solo en cuentas de restaurante (dispositivos compartidos); el maestro y el almacén no lo necesitan.
function usaQuien(){return !!R&&tipoCuenta()==='restaurante'&&!vistaAlmacen()}
function claveQuien(){return 'quien_'+(R?R.id:'')}
function necesitaQuien(){
  if(!usaQuien())return false;
  try{return !sessionStorage.getItem(claveQuien())}catch(e){return false}
}
// Los nombres van con el restaurante y los lleva el gerente: se ven igual en todos los dispositivos.
// Mientras el gerente no haya puesto ninguno, cada dispositivo sigue con los suyos.
async function cargarPersonas(){
  const id=R.id;
  try{
    const{data,error}=await sb.from('personas').select('id,nombre').eq('restaurante_id',id).eq('activo',true).order('nombre');
    if(error)throw error;
    if(!R||R.id!==id)return;
    DB.personas=data||[];lsSet('personas_local_'+id,DB.personas);
  }catch(e){}
}
function listaDelLocal(){return (DB.personas||[]).length>0}
function gestionaPersonas(){return !!(UI.P||{}).bitacora_gestion}
async function anadirPersona(nombre){
  const n=String(nombre||'').trim().slice(0,40);if(!n)return null;
  const ya=(DB.personas||[]).find(p=>norm(p.nombre)===norm(n));if(ya)return ya.nombre;
  const{error}=await sb.from('personas').insert({restaurante_id:R.id,nombre:n});
  if(error&&!/duplicate/i.test(error.message)){toast(esRed(error)?'Sin conexión: no se ha podido añadir':error.message,true);return null}
  await cargarPersonas();return n;
}
async function retirarPersona(id){
  const{error}=await sb.from('personas').update({activo:false}).eq('id',id);
  if(error){toast(esRed(error)?'Sin conexión: no se ha podido quitar':error.message,true);return false}
  await cargarPersonas();return true;
}
function personasDispositivo(){
  if(listaDelLocal())return DB.personas.map(p=>p.nombre);
  const L=lsGet('personas_'+R.id,[]).filter(Boolean);
  if(DEV.persona&&!L.some(n=>norm(n)===norm(DEV.persona)))L.unshift(DEV.persona);
  return L.slice(0,12);
}
function bandaEntrada(arriba,cuerpo){
  return `<div class="lz-banda"><div class="lz-banda-in"><div class="lz-banda-sup">${arriba}</div>${cuerpo}</div></div>`;
}
function marcaWare(){return `<span class="ware-logo"><span class="ware-marca" aria-hidden="true"><svg viewBox="0 0 44 44"><rect width="44" height="44" rx="13"/><path d="M10 14 L16 31 L22 19 L28 31 L34 14"/></svg></span><span class="ware-txt">ware<span>orders</span></span></span>`}
function logoLocal(){
  return R&&R.logo_url&&!vistaAlmacen()?`<span class="lz-logo"><img src="${esc(R.logo_url)}" alt="${esc(R.nombre)}"></span>`:`<span class="lz-logo lz-logo-ini">${esc((R?R.nombre:'?').charAt(0))}</span>`;
}
function mostrarLanzador(){
  const mods=modulosDisponibles();
  if(!necesitaQuien()&&mods.length<2&&UI.modulo)return;
  UI.modulo=null;document.body.classList.add('lanzador-on');
  const b=$('btn-modulo-txt');if(b)b.textContent='Inicio';
  if(necesitaQuien())pintarQuienEres();else pintarFunciones();
}
function pintarQuienEres(){
  const L=personasDispositivo(),g=gestionaPersonas(),libre=g||!listaDelLocal();
  UI.quienSel=UI.quienSel||DEV.persona||'';if(listaDelLocal()&&!L.some(n=>norm(n)===norm(UI.quienSel)))UI.quienSel='';
  const paso=modulosDisponibles().length>1?'<span class="lz-paso">Paso 1 de 2</span>':'';
  $('lanzador').innerHTML=bandaEntrada(marcaWare()+paso,
      `<div class="lz-local">${logoLocal()}<span><small>Este dispositivo</small><b>${esc(R.nombre)}${DEV.origen?' · '+esc(DEV.origen):''}</b></span></div>`)+
    `<div class="lz-hoja"><div class="lz-hoja-in">
      <h1 class="lz-tit">¿Quién eres?</h1><p class="muted">Tu nombre sale en lo que hagas desde aquí.</p>
      <div class="lz-personas">${L.map(n=>`<button class="lz-persona${norm(n)===norm(UI.quienSel)?' on':''}" data-n="${esc(n)}" onclick="UI.quienSel=this.dataset.n;pintarQuienEres()"><span>${esc(n.charAt(0).toUpperCase())}</span>${esc(n)}</button>`).join('')}
        ${libre?`<button class="lz-persona lz-otra" onclick="otraPersona()">${I('plus')}${g?'Añadir persona':'Otra persona'}</button>`:''}</div>
      ${libre?'':'<p class="muted" style="margin-top:10px">¿No sale tu nombre? Pide a tu gerente que te añada.</p>'}
      <button class="btn btn-tinta lz-seguir" ${UI.quienSel?'':'disabled'} onclick="confirmarQuien()">${UI.quienSel?'Continuar como '+esc(UI.quienSel):'Elige quién eres'} ${I('chevron-right')}</button>
      <div class="lz-enlaces">${(UI.P||{}).pedidos?`<button class="btn-link" onclick="abrirOrigen()">${I('pin')} ${DEV.origen?'Cambiar la zona de este dispositivo':'Elegir la zona de este dispositivo'}</button>`:''}
        ${L.length&&libre?`<button class="btn-link" onclick="quitarPersona()">Quitar un nombre de la lista</button>`:''}</div>
    </div></div>`;
}
async function otraPersona(){
  const n=(await pedirTexto('¿Cómo te llamas? (como quieres que salga en los pedidos)',''));
  if(!n||!n.trim())return;
  const nom=gestionaPersonas()?await anadirPersona(n):n.trim().slice(0,40);if(!nom)return;
  UI.quienSel=nom;pintarQuienEres();
}
async function quitarPersona(){
  const L=personasDispositivo();
  const v=await dialogo({html:`<b>${listaDelLocal()?'Quitar de la lista de '+esc(R.nombre):'Quitar de la lista de este dispositivo'}</b>${listaDelLocal()?'<p class="muted">Deja de salir en todos los dispositivos. Lo que ya hizo sigue a su nombre.</p>':''}`,botones:[...L.map(n=>({texto:n,valor:n})),{texto:'Cancelar',valor:null}]});
  if(!v)return;
  if(listaDelLocal()){const p=DB.personas.find(x=>x.nombre===v);if(!p||!await retirarPersona(p.id))return}
  else lsSet('personas_'+R.id,L.filter(x=>x!==v));
  if(norm(DEV.persona)===norm(v)){DEV.persona='';guardarDev()}
  if(norm(UI.quienSel)===norm(v))UI.quienSel='';pintarQuienEres();
}
function confirmarQuien(){
  const n=(UI.quienSel||'').trim();if(!n)return;
  DEV.persona=n;guardarDev();
  if(!listaDelLocal())lsSet('personas_'+R.id,[n,...personasDispositivo().filter(x=>norm(x)!==norm(n))].slice(0,12));
  try{sessionStorage.setItem(claveQuien(),n)}catch(e){}
  if(typeof pintarQuien==='function'&&$('quien-txt'))pintarQuien();
  const mods=modulosDisponibles();
  if(mods.length===1)elegirModulo(mods[0]);else pintarFunciones();
}
function noSoyYo(){try{sessionStorage.removeItem(claveQuien())}catch(e){}UI.quienSel='';pintarQuienEres()}
function pintarFunciones(){
  const mods=modulosDisponibles();
  const multi=puedeCambiar()&&tipoCuenta()!=='almacen';
  const nombre=usaQuien()&&DEV.persona?DEV.persona:(UI.cuenta&&!UI.cuenta.includes('@')?UI.cuenta:'');
  const local=R?(vistaAlmacen()?'Almacén':R.nombre):'Wareorders';
  const arriba=usaQuien()&&DEV.persona?`<button class="lz-volver" onclick="noSoyYo()">${I('chevron-left')} No soy ${esc(DEV.persona)}</button>${mods.length>1?'<span class="lz-paso">Paso 2 de 2</span>':''}`:marcaWare();
  $('lanzador').innerHTML=bandaEntrada(arriba,
      `<div class="lz-hola"><span class="lz-ini">${esc((multi?local:nombre||local).charAt(0).toUpperCase())}</span><span>${multi?`<button class="lz-local-b" onclick="mostrarSelector()" aria-label="${esc(local)}: cambiar de restaurante">${esc(local)}${I('swap')}</button><small>${nombre?'Hola, '+esc(nombre)+' · ':''}Toca el nombre para cambiar</small>`
        :`<b>${nombre?'Hola, '+esc(nombre):esc(local)}</b><small>${nombre?esc(local):''}${usaQuien()&&DEV.origen?' · '+esc(DEV.origen):''}</small>`}</span></div>`)+
    `<div class="lz-hoja lz-hoja-gris"><div class="lz-hoja-in">
      <h1 class="lz-tit">¿Qué vas a hacer?</h1>
      <div id="lz-push"></div>
      <div class="lz-funciones">${mods.map(k=>`<button class="lz-fun lz-card" onclick="elegirModulo('${k}')"><span class="lz-fun-ico">${I(MODULOS[k].icono)}</span>
        <span class="lz-fun-txt"><b>${MODULOS[k].nombre}</b><small>${vistaAlmacen()&&TXT_ALM[k]||MODULOS[k].txt}</small><span class="lz-estado" id="lz-est-${k}"></span></span>${I('chevron-right')}</button>`).join('')}</div>
    </div></div>`;
  estadosFunciones(mods);ofrecerPush();
}
// Una línea de estado por función (si falla o no hay nada que contar, no se muestra)
async function estadosFunciones(mods){
  if(!R)return;
  const alm=vistaAlmacen(),pon=(k,t,cl)=>{const e=$('lz-est-'+k);if(e&&t){e.textContent=t;e.className='lz-estado badge '+(cl||'')}};
  try{
    const C=await porCargarSap(mods,alm),txt=n=>n?n+(n===1?' operación por cargar':' operaciones por cargar'):'',une=(...t)=>t.filter(Boolean).join(' · ');
    if(mods.includes('pedidos')&&alm)pon('pedidos',txt(C.pedidos),'b-az');
    if(mods.includes('pedidos')&&!alm){
      const F=(DB.faltantes||[]).filter(f=>!f.resuelto_at&&f.restaurante_id===R.id).length;
      const{count}=await sb.from('pedidos').select('id',{count:'exact',head:true}).eq('restaurante_id',R.id).eq('estado','pendiente');
      pon('pedidos',une(count?count+(count===1?' pedido en curso':' pedidos en curso'):F?F+(F===1?' producto en el 86':' productos en el 86'):'',txt(C.pedidos)),count?'b-am':F?'b-r':'b-az');
    }
    if(mods.includes('mermas')){
      pon('mermas',txt(C.mermas),'b-az');
    }
    if(mods.includes('inventarios')){
      const n=C.abiertos;pon('inventarios',une(n?n+(n===1?' abierto':' abiertos'):'',txt(C.inventarios)),C.inventarios?'b-az':'b-v');
    }
    if(mods.includes('traspasos')){
      const{count}=alm?{count:0}:await sb.from('traspasos').select('id',{count:'exact',head:true}).eq('destino_id',R.id).eq('estado','enviado').is('anulado_at',null);
      pon('traspasos',une(count?count+' por recibir':'',txt(C.traspasos)),count?'b-am':'b-az');pintarDotTr(count||0);
    }
    if(mods.includes('bitacora')){
      await cargarLocalesBit();
      const{data}=idBit()?await sb.rpc('bitacora_dia',{p_restaurante:idBit()}):{data:null};
      if(data){const n=data.tareas.filter(t=>!t.hecha_at).length,a=data.averias.length;pon('bitacora',data.pendiente?'Relevo por leer':n?n+(n===1?' tarea por hacer':' tareas por hacer'):a?a+(a===1?' avería abierta':' averías abiertas'):'',data.pendiente||n?'b-am':'b-r')}
    }
  }catch(e){}
}
// Lo terminado que nadie ha marcado como «Cargado en SAP» (lo mismo que el filtro «Por cargar» de cada histórico)
async function porCargarSap(mods,alm){
  const ids=alm?(UI.restaurantes||[]).map(r=>r.id):[R.id],C={pedidos:0,mermas:0,inventarios:0,abiertos:0,traspasos:0};
  const P=UI.P||{},todo=q=>cargarTodasLasFilas(q);
  await Promise.all([
    mods.includes('pedidos')&&(P.albaranes||alm)?todo(()=>sb.from('albaranes').select('id').in('restaurante_id',ids).is('sap_at',null).order('id')).then(L=>{C.pedidos=L.length}):0,
    mods.includes('mermas')&&P.mermas?(async()=>{
      const J=await todo(()=>sb.from('mermas_jornadas').select('id,del_almacen').in('restaurante_id',ids).eq('estado','cerrada').is('sap_at',null).order('id')),j=J.filter(x=>!!x.del_almacen===alm).map(x=>x.id),con=new Set();
      for(let i=0;i<j.length;i+=100)(await todo(()=>sb.from('mermas').select('id,jornada_id').in('jornada_id',j.slice(i,i+100)).is('anulada_at',null).order('id'))).forEach(m=>con.add(m.jornada_id));
      C.mermas=con.size})():0,
    mods.includes('inventarios')?(async()=>{
      const[U,V]=await Promise.all([todo(()=>sb.from('ubicaciones').select('id,del_almacen').in('restaurante_id',ids).order('id')),todo(()=>sb.from('inventarios').select('id,ubicacion_id,estado,sap_at').in('restaurante_id',ids).in('estado',['abierto','revision','cerrado']).order('id'))]);
      const mias=new Set(U.filter(u=>!!u.del_almacen===alm).map(u=>u.id)),L=V.filter(i=>mias.has(i.ubicacion_id));
      C.inventarios=L.filter(i=>i.estado==='cerrado'&&!i.sap_at).length;C.abiertos=L.filter(i=>i.estado!=='cerrado').length})():0,
    mods.includes('traspasos')?todo(()=>sb.from('traspasos').select('id,origen_id,iniciado_por').in('origen_id',ids).is('sap_at',null).is('anulado_at',null).order('id')).then(L=>{C.traspasos=L.filter(t=>!alm||t.iniciado_por!=='restaurante').length}):0]);
  return C;
}
// Recordatorio para activar las notificaciones en este dispositivo (el permiso solo lo puede dar quien lo usa)
async function ofrecerPush(){
  const c=$('lz-push');if(!c||typeof Notification==='undefined'&&!esIphoneSinInstalar())return;
  if(Date.now()-lsGet('push_luego',0)<7*864e5)return;
  if(!esIphoneSinInstalar()&&(!pushDisponible()||Notification.permission==='denied'||await pushActiva()))return;
  if($('lz-push')!==c)return;
  c.innerHTML=`<div class="lz-push">${I('bell')}<span><b>Activa los avisos en este dispositivo</b><small>Tareas, averías, pedidos y traspasos, aunque la app esté cerrada.</small></span>
    <span class="lz-push-b"><button class="btn btn-azul btn-sm" onclick="alternarPush().then(ofrecerPushOtra)">Activar</button><button class="btn-link" onclick="lsSet('push_luego',Date.now());$('lz-push').innerHTML=''">Ahora no</button></span></div>`;
}
function ofrecerPushOtra(){const c=$('lz-push');if(c)c.innerHTML='';ofrecerPush()}
function ocultarLanzador(){document.body.classList.remove('lanzador-on')}
function elegirModulo(m){
  UI.modulo=m;ocultarLanzador();
  $('btn-modulo-txt').textContent=MODULOS[m].nombre;
  pintarMarca();goTab(primeraPestana());
  if(m==='pedidos'&&!DEV.origen&&UI.P.pedidos&&tipoCuenta()!=='maestro')abrirOrigen();
}

// ---------- Catálogo maestro (artículos) ----------
async function cargarArticulos(forzar){
  if(DB.articulos&&!forzar&&Date.now()-(UI.articulosT||0)<120000)return DB.articulos;
  try{
    DB.articulos=await cargarTodasLasFilas(()=>sb.from('articulos').select('*').eq('activo',true).order('nombre').order('id'));
    UI.articulosT=Date.now();lsSet('articulos_cache',DB.articulos);
  }catch(e){DB.articulos=DB.articulos||lsGet('articulos_cache',[]);if(!esRed(e))toast('Error cargando artículos: '+(e.message||e),true)}
  return DB.articulos;
}
function articuloPorTexto(txt){
  const q=norm(txt);if(!q)return null;
  const L=DB.articulos||[];
  return L.find(a=>norm(a.nombre)===q)||L.find(a=>a.codigo_barras&&norm(a.codigo_barras)===q)||L.find(a=>a.id_sap&&norm(a.id_sap)===q)||L.find(a=>a.codigo&&norm(a.codigo)===q)||null;
}
// Formatos con equivalencia: [{nombre, factor}] (factor = unidades base por formato; null si no se sabe)
function formatosDe(a){
  const L=(Array.isArray(a&&a.formatos)?a.formatos:[]).map(f=>typeof f==='string'?{nombre:f,factor:null}:f).filter(f=>f&&f.nombre);
  const base=(a&&a.unidad)||'ud';
  if(!L.length)return [{nombre:base,factor:1},...FORMATOS_BASE.filter(f=>norm(f)!==norm(base)).map(f=>({nombre:f,factor:null}))];
  if(!L.some(f=>norm(f.nombre)===norm(base)))L.push({nombre:base,factor:1});
  return L;
}
function factorDe(a,formato){const f=formatosDe(a).find(x=>norm(x.nombre)===norm(formato));return f&&f.factor?Number(f.factor):null}
function textoFormatos(fs){return (fs||[]).map(f=>typeof f==='string'?f:(f.factor?f.nombre+'='+fmtNum(f.factor):f.nombre)+(f.sap?' ('+f.sap+')':'')).join(', ')}
// "Caja=12, Botella" → [{nombre:'Caja',factor:12},{nombre:'Botella',factor:null}]
// "Caja=12 (CJ)": la abreviatura de SAP entre paréntesis es opcional
function leerFormatos(txt){
  return String(txt||'').split(/[,;]/).map(x=>x.trim()).filter(Boolean).map(x=>{
    let sap=null;const ab=x.match(/\s*\(\s*([A-Za-z0-9]{1,6})\s*\)\s*$/);if(ab){sap=ab[1].toUpperCase();x=x.slice(0,ab.index).trim()}
    const m=x.match(/^(.+?)\s*[=:x×]\s*([0-9]+(?:[.,][0-9]+)?)$/i);
    const f=m?{nombre:m[1].trim(),factor:parseFloat(m[2].replace(',','.'))}:{nombre:x,factor:null};
    if(sap)f.sap=sap;return f;
  });
}
function cantidadBase(cantidad,factor){return factor?Math.round(Number(cantidad)*Number(factor)*1000)/1000:''}

// Excel: descarga un .xlsx con una hoja
function descargarExcel(nombreArchivo,hoja,filas,anchos){
  if(typeof XLSX==='undefined'){toast('Cargando Excel… vuelve a intentarlo en un momento',true);return false}
  const wb=XLSX.utils.book_new(),ws=XLSX.utils.json_to_sheet(filas);
  if(anchos)ws['!cols']=anchos.map(w=>({wch:w}));
  XLSX.utils.book_append_sheet(wb,ws,hoja);
  XLSX.writeFile(wb,nombreArchivo.replace(/[^\w.\- ]+/g,'_'));
  return true;
}
async function leerExcel(file){
  if(typeof XLSX==='undefined')throw new Error('Cargando Excel… vuelve a intentarlo');
  const wb=XLSX.read(await file.arrayBuffer());
  return XLSX.utils.sheet_to_json(wb.Sheets[wb.SheetNames[0]],{defval:''});
}
function columnaExcel(filas,nombres){
  const claves=Object.keys(filas[0]||{});
  return claves.find(k=>nombres.includes(norm(k).replace(/[\s_]+/g,' ')));
}

// ---------- Administración: catálogo maestro ----------
async function cargarMaestroAdmin(){
  if(!UI.rol?.superadmin||!$('admin-maestro'))return;
  await cargarArticulos(true);
  pintarMaestroAdmin();
}
function pintarMaestroAdmin(){
  const L=DB.articulos||[],q=norm(UI.buscaMaestro||'');
  const sinSap=L.filter(a=>!a.id_sap).length,sinFactor=L.filter(a=>!formatosDe(a).some(f=>f.factor&&f.factor!==1)).length;
  const ver=(q?L.filter(a=>norm(a.nombre).includes(q)||norm(a.id_sap).includes(q)||norm(a.codigo).includes(q)||norm(a.codigo_barras).includes(q)):L).slice(0,80);
  $('admin-maestro').innerHTML=`<div class="card card-pad">
      <p class="muted" style="margin-bottom:10px">Un solo catálogo para Pedidos, Mermas e Inventarios. <b>${L.length}</b> artículos · <b>${sinSap}</b> sin ID SAP.
      El Excel lleva tres hojas: <b>Articulos</b> (un producto por fila), <b>Surtido</b> (en qué zona y área sale en pedidos y mermas) e <b>Inventario</b> (en qué ubicación y área se cuenta).</p>
      <input type="file" id="maestro-excel" accept=".xlsx,.xls,.csv" style="display:none" onchange="importarMaestro(event)">
      <div style="display:flex;gap:10px;flex-wrap:wrap">
        <button class="btn btn-borde btn-sm" onclick="$('maestro-excel').click()">${I('upload')} Importar Excel</button>
        <button class="btn btn-borde btn-sm" onclick="descargarCatalogoOficial()">${I('download')} Descargar catálogo en Excel</button>
        <button class="btn btn-borde btn-sm" onclick="descargarPlantillaCatalogo()">${I('file')} Plantilla vacía</button>
        <button class="btn btn-borde btn-sm" onclick="verHistorialCatalogo()">${I('clock')} Historial de cambios</button>
        <button class="btn btn-azul btn-sm" onclick="editarArticulo()">＋ Nuevo artículo</button>
      </div>
      <p class="muted" style="margin-top:10px">Antes de aplicar un Excel verás qué entra, qué cambia y qué se quita. Si hay algún error, no se aplica nada. Para dar de baja un artículo, pon «Sí» en la columna <b>Baja</b>.</p></div>
    <input type="search" class="buscar" placeholder="Buscar por nombre, ID SAP o código…" value="${esc(UI.buscaMaestro||'')}" oninput="UI.buscaMaestro=this.value;pintarMaestroAdmin();this.focus();this.setSelectionRange(this.value.length,this.value.length)">
    <div class="card">${ver.map(a=>`<div class="lrow"><span class="nom"><b>${esc(a.nombre)}</b><br>
        <small class="muted">${a.id_sap?'SAP '+esc(a.id_sap):'<span class="rojo">sin ID SAP</span>'}${a.codigo?' · '+esc(a.codigo):''} · ${esc(a.unidad)}${a.formatos&&a.formatos.length?' · '+esc(textoFormatos(a.formatos)):''}</small></span>
        <button class="btn-link" onclick="editarArticulo('${a.id}')">Editar</button></div>`).join('')||'<div class="lrow muted">Sin resultados</div>'}
      ${L.length>ver.length&&!q?`<div class="lrow muted">Mostrando 80 de ${L.length}. Busca para encontrar el resto.</div>`:''}</div>`;
}
async function editarArticulo(id){
  const a=id?(DB.articulos||[]).find(x=>x.id===id):{nombre:'',unidad:'ud',formatos:[]};if(!a)return;
  const campo=(k,t,v,ph='')=>`<div class="cfg-row"><label>${t}</label><input type="text" id="ea-${k}" value="${esc(v||'')}" placeholder="${esc(ph)}" autocomplete="off"></div>`;
  const v=await dialogo({html:`<b>${id?'Editar artículo':'Nuevo artículo'}</b><div style="margin-top:12px;text-align:left">
      ${campo('nombre','Nombre',a.nombre)}${campo('id_sap','ID SAP (material)',a.id_sap)}${campo('codigo','Código',a.codigo)}
      ${campo('codigo_barras','Código de barras',a.codigo_barras)}${campo('unidad','Unidad base',a.unidad,'ud, kg, botella…')}
      ${campo('formatos','Formatos con equivalencia y abreviatura SAP',textoFormatos(a.formatos),'Caja=12 (CJ), Unidad=1 (UN)')}${campo('categoria','Categoría',a.categoria)}
      <label class="dlg-check"><input type="checkbox" id="ea-notras" ${a.no_traspasable?'checked':''}> No traspasable (el almacén no lo puede pasar de un restaurante a otro)</label>
      ${id?`<label class="dlg-check"><input type="checkbox" id="ea-baja"> Dar de baja (deja de aparecer)</label>`:''}</div>`,
    botones:[{texto:'Cancelar',valor:null},{texto:'Guardar',valor:'ok',clase:'btn-azul'}]});
  if(!v)return;
  const g=k=>$('ea-'+k).value.trim();
  const p={id:id||null,nombre:g('nombre'),id_sap:g('id_sap'),codigo:g('codigo'),codigo_barras:g('codigo_barras'),unidad:g('unidad'),formatos:leerFormatos(g('formatos')),categoria:g('categoria')};
  if(id&&$('ea-baja').checked){if(!await confirmar('¿Dar de baja «'+a.nombre+'»? Deja de aparecer en mermas e inventarios. Los registros antiguos no cambian.','Dar de baja',true))return;p.activo=false}
  const notras=$('ea-notras').checked;
  const{data:nid,error}=await sb.rpc('articulo_guardar',{p});
  if(error)return toast(error.message,true);
  if(notras!==!!a.no_traspasable&&(id||nid)){const r=await sb.rpc('articulo_traspasable',{p_articulo:id||nid,p_traspasable:!notras});if(r.error)toast(r.error.message,true)}
  toast(I('check')+' Artículo guardado');cargarMaestroAdmin();
}
async function importarMaestro(ev){
  const file=ev.target.files[0];ev.target.value='';if(!file)return;
  let datos,descargado=null;
  try{
    if(typeof XLSX==='undefined')throw new Error('Cargando Excel… vuelve a intentarlo');
    const wb=XLSX.read(await file.arrayBuffer());
    if(esCatalogoOficial(wb))return importarCatalogoOficial(wb,null);
    const filas=XLSX.utils.sheet_to_json(wb.Sheets[wb.SheetNames[0]],{defval:''});
    if(!filas.length)return toast('Excel vacío',true);
    // Fecha de descarga que la app guarda en la hoja «Info» al exportar
    const info=wb.Sheets.Info?XLSX.utils.sheet_to_json(wb.Sheets.Info,{header:1,defval:''}):[];
    const fd=(info.find(r=>norm(r[0])==='descargado')||[])[1];
    if(fd&&!isNaN(new Date(fd)))descargado=new Date(fd).toISOString();
    const c=n=>columnaExcel(filas,n);
    const cNom=c(['producto','nombre','articulo','descripcion','material descripcion']),cSap=c(['id sap','idsap','sap','material','material (id sap)','codigo sap']);
    const cCod=c(['codigo','codigo producto','cod','referencia']),cBar=c(['codigo barras','codigo de barras','ean','barras']);
    const cUni=c(['unidad','ud','unidad de medida','medida']),cFmt=c(['formatos','formato']),cCat=c(['categoria','familia']),cBaja=c(['baja','dar de baja']);
    if(!cNom&&!cSap)return toast('No encuentro la columna Producto ni ID_SAP',true);
    const v=x=>x===undefined||x===null?'':String(x).trim();
    datos=filas.map((f,i)=>({fila:i+2,nombre:cNom?v(f[cNom]):'',id_sap:cSap?v(f[cSap]):'',codigo:cCod?v(f[cCod]):'',codigo_barras:cBar?v(f[cBar]):'',
      unidad:cUni?v(f[cUni]):'',formatos:cFmt?leerFormatos(v(f[cFmt])):[],categoria:cCat?v(f[cCat]):'',baja:cBaja?v(f[cBaja]):''})).filter(f=>f.nombre||f.id_sap);
  }catch(e){return toast('Error: '+(e.message||e),true)}
  let sobrescribir=false;
  for(;;){
    const{data:r,error}=await sb.rpc('articulos_importar_v2',{p_filas:datos,p_aplicar:false,p_sobrescribir:sobrescribir,p_descargado:descargado});
    if(error)return toast(error.message,true);
    const n=r.crear.length+r.cambiar.length+r.bajas.length;
    const v=await dialogo({html:htmlVistaPrevia(r,sobrescribir,descargado),botones:[
      {texto:'Cancelar',valor:null},
      {texto:sobrescribir?'Solo rellenar vacíos':'Sobrescribir también lo que ya tiene valor',valor:'modo',clase:'btn-borde'},
      ...(n?[{texto:'Aplicar '+n+(n===1?' cambio':' cambios'),valor:'ok',clase:'btn-azul'}]:[])]});
    if(v==='modo'){sobrescribir=!sobrescribir;continue}
    if(v!=='ok')return;
    if(r.recientes.length&&!await confirmar(`${r.recientes.length} ${r.recientes.length===1?'artículo se ha cambiado':'artículos se han cambiado'} después de descargar este Excel. Si aplicas, se sustituye lo que se cambió. ¿Seguir?`,'Aplicar igualmente',true))return;
    const{data:h,error:e2}=await sb.rpc('articulos_importar_v2',{p_filas:datos,p_aplicar:true,p_sobrescribir:sobrescribir,p_descargado:descargado});
    if(e2)return toast(e2.message,true);
    toast(`${I('check')} ${h.crear.length} nuevos · ${h.cambiar.length} actualizados · ${h.bajas.length} de baja`);
    cargarMaestroAdmin();return;
  }
}
// Valor legible de un campo del catálogo para la vista previa y el historial
function valorCampo(k,x){
  if(x===null||x===undefined||x==='')return '—';
  if(k==='formatos')return textoFormatos(x)||'—';
  return String(x);
}
const CAMPOS_ART={nombre:'Nombre',id_sap:'ID SAP',codigo:'Código',codigo_barras:'Código de barras',unidad:'Unidad',formatos:'Formatos',categoria:'Categoría'};
function htmlCambios(c){
  return Object.entries(c||{}).map(([k,x])=>`<div class="vp-cambio"><span>${esc(CAMPOS_ART[k]||k)}</span> ${x.antes!==undefined?`<s>${esc(valorCampo(k,x.antes))}</s> → `:''}<b>${esc(valorCampo(k,x.despues))}</b></div>`).join('');
}
function htmlVistaPrevia(r,sobrescribir,descargado){
  const lim=40,mas=(L)=>L.length>lim?`<div class="muted vp-mas">y ${L.length-lim} más</div>`:'';
  const sec=(t,L,fn,cl='')=>L.length?`<div class="vp-sec ${cl}"><h4>${t} · ${L.length}</h4>${L.slice(0,lim).map(fn).join('')}${mas(L)}</div>`:'';
  return `<b>Vista previa de la importación</b>
    <p class="muted" style="margin:6px 0 12px">Todavía no se ha cambiado nada. Modo: <b>${sobrescribir?'sobrescribir lo que ya tiene valor':'solo rellenar lo vacío'}</b>.${descargado?' Excel descargado el '+esc(new Date(descargado).toLocaleString('es-ES'))+'.':''}</p>
    <div class="vp-cifras"><span class="badge b-v">${r.crear.length} nuevos</span><span class="badge b-az">${r.cambiar.length} cambian</span><span class="badge b-am">${r.bajas.length} de baja</span><span class="badge b-r">${r.rechazos.length} rechazados</span><span class="badge">${r.iguales} sin cambios</span></div>
    ${r.recientes.length?`<div class="vp-aviso">${I('alert')} <b>Este Excel es antiguo para ${r.recientes.length} ${r.recientes.length===1?'artículo':'artículos'}</b>: se cambiaron después de descargarlo (${r.recientes.slice(0,5).map(x=>esc(x.nombre)+(x.por?' por '+esc(x.por):'')).join(', ')}${r.recientes.length>5?'…':''}). Si aplicas, se pisa ese cambio. Lo más seguro: descarga el catálogo otra vez.</div>`:''}
    ${!sobrescribir&&r.omitidos?`<p class="muted vp-nota">${r.omitidos} ${r.omitidos===1?'dato no se cambia porque ya tiene':'datos no se cambian porque ya tienen'} valor. Para cambiarlos, pulsa «Sobrescribir».</p>`:''}
    <div class="vp">
    ${sec('Rechazados',r.rechazos,x=>`<div class="vp-fila"><b>Fila ${x.fila} · ${esc(x.nombre||'')}</b><span>${esc(x.motivo)}</span></div>`,'vp-rech')}
    ${sec('Nuevos',r.crear,x=>`<div class="vp-fila"><b>${esc(x.nombre)}</b><span>${x.id_sap?'SAP '+esc(x.id_sap):'sin ID SAP'}</span></div>`)}
    ${sec('Cambian',r.cambiar,x=>`<div class="vp-fila"><b>${esc(x.nombre)}</b>${htmlCambios(x.cambios)}</div>`)}
    ${sec('Se dan de baja',r.bajas,x=>`<div class="vp-fila"><b>${esc(x.nombre)}</b><span>${x.id_sap?'SAP '+esc(x.id_sap):''}</span></div>`)}
    </div>`;
}
async function verHistorialCatalogo(){
  const{data,error}=await sb.rpc('articulos_historial_ver',{p_articulo:null,p_limite:200});
  if(error)return toast(error.message,true);
  const acc={alta:['Alta','b-v'],cambio:['Cambio','b-az'],baja:['Baja','b-r'],reactivado:['Reactivado','b-v']};
  const filas=(data||[]).map(h=>{const[t,c]=acc[h.accion]||[h.accion,''];return `<div class="vp-fila">
      <b>${esc(h.articulo)} <span class="badge ${c}">${t}</span>${h.origen==='excel'?' <span class="badge">Excel</span>':''}</b>
      <span class="muted">${esc(new Date(h.at).toLocaleString('es-ES'))}${h.por?' · '+esc(h.por):''}</span>
      ${h.accion==='cambio'?htmlCambios(h.cambios):''}</div>`}).join('');
  dialogo({html:`<b>${I('clock')} Historial del catálogo</b><p class="muted" style="margin:6px 0 10px">Últimos 200 cambios, del más reciente al más antiguo.</p><div class="vp">${filas||'<p class="muted">Aún no hay cambios registrados.</p>'}</div>`,
    botones:[{texto:'Cerrar',valor:null,clase:'btn-azul'}]});
}
// ---------- Ajustes: ubicaciones de inventario y centro SAP ----------
async function pintarUbicacionesAjustes(){
  const cont=$('aj-ubicaciones');if(!cont||!R)return;
  const P=UI.P||{},pedidos=(UI.modulo||'pedidos')==='pedidos';
  // Cada módulo ve en Ajustes solo lo suyo
  const ac=$('ajustes-catalogo');if(ac&&!pedidos)ac.style.display='none';
  if(pedidos){cont.innerHTML='';return}
  if(!(P.catalogo||P.personalizar)||vistaAlmacen()){cont.innerHTML='';return}
  const ajMermas=UI.modulo==='mermas'&&P.mermas?await htmlAjustesMermas():'';
  const[u,ua]=await Promise.all([
    sb.from('ubicaciones').select('*').eq('restaurante_id',R.id).eq('activo',true).order('orden').order('nombre'),
    cargarTodasLasFilas(()=>sb.from('ubicacion_articulos').select('id,ubicacion_id,articulo_id').order('id')).then(data=>({data}),()=>({data:[]}))]);
  if(u.error){cont.innerHTML=`<div class="card card-pad muted">${esc(u.error.message)}</div>`;return}
  DB.ubicaciones=(u.data||[]).filter(x=>!x.del_surtido);
  const n=id=>new Set((ua.data||[]).filter(x=>x.ubicacion_id===id).map(x=>x.articulo_id)).size;
  cont.innerHTML=`<h2>${I('clipboard')} Mermas e inventarios</h2>
    <div class="card card-pad"><div class="cfg-row"><label>Centro SAP del restaurante (se exporta en mermas e inventarios)</label>
      <div style="display:flex;gap:8px"><input type="text" id="aj-centro" value="${esc(R.centro_sap||'')}" placeholder="p. ej. 1234" style="flex:1">
      <button class="btn btn-azul btn-sm" onclick="guardarCentro()">Guardar</button></div></div></div>
    ${P.catalogo?`<h3 class="sec-t">Ubicaciones de inventario</h3>
    <p class="muted" style="margin:-4px 0 10px">Dónde se cuenta (Almacén, Barra, Cámara…). Cada una con sus artículos por área; el mismo artículo puede estar en varias. Descarga el Excel, cambia la hoja <b>Inventario</b> y súbelo.</p>
    <div style="display:flex;gap:10px;flex-wrap:wrap;margin-bottom:12px"><button class="btn btn-borde btn-sm" onclick="descargarCatalogoOficial(R)">${I('download')} Descargar Excel</button>
      <button class="btn btn-azul btn-sm" onclick="$('excel-input').click()">${I('upload')} Importar Excel</button></div>
    <input type="file" id="ubic-excel" accept=".xlsx,.xls,.csv" style="display:none" onchange="importarUbicacion(event)">
    <div class="card">${DB.ubicaciones.map(x=>`<div class="lrow"><span class="nom"><b>${esc(x.nombre)}</b><br><small class="muted">${n(x.id)} artículos${x.centro_sap?' · centro '+esc(x.centro_sap):''}${x.del_almacen?' · se cuenta desde Almacén':''}</small></span>
        <button class="btn-link" onclick="verUbicacion('${x.id}')">Artículos</button>
        <button class="btn-link" onclick="importarEnUbicacion('${x.id}',false)">Importar</button>
        <button class="btn-link" onclick="editarUbicacionInv('${x.id}')">Editar</button></div>`).join('')||'<div class="lrow muted">Sin ubicaciones todavía</div>'}
      <div class="add-row"><input type="text" id="nueva-ubic" placeholder="Nueva ubicación (p. ej. Barra)" onkeydown="if(event.key==='Enter')crearUbicacion()">
        <button class="btn btn-azul btn-sm" onclick="crearUbicacion()">+ Añadir</button></div></div>`:''}${ajMermas}`;
}
async function guardarCentro(){
  const c=$('aj-centro').value.trim();
  const{error}=await sb.rpc('restaurante_centro',{p_restaurante:R.id,p_centro:c});
  if(error)return toast(error.message,true);
  R.centro_sap=c||null;toast('Centro SAP guardado');
}
async function crearUbicacion(){
  const nombre=$('nueva-ubic').value.trim();if(!nombre)return;
  const{error}=await sb.from('ubicaciones').insert({restaurante_id:R.id,nombre,orden:(DB.ubicaciones||[]).length+1});
  if(error)return toast(error.message.includes('duplicate')?'Ya existe esa ubicación':error.message,true);
  toast('Ubicación creada');pintarUbicacionesAjustes();
}
async function editarUbicacionInv(id){
  const u=(DB.ubicaciones||[]).find(x=>x.id===id);if(!u)return;
  const v=await dialogo({html:`<b>Ubicación</b><div style="margin-top:12px;text-align:left">
    <div class="cfg-row"><label>Nombre</label><input type="text" id="eu-nom" value="${esc(u.nombre)}"></div>
    <div class="cfg-row"><label>Centro / almacén SAP (si es distinto del restaurante)</label><input type="text" id="eu-centro" value="${esc(u.centro_sap||'')}"></div>
    <label class="dlg-check"><input type="checkbox" id="eu-baja"> Dar de baja esta ubicación</label></div>`,
    botones:[{texto:'Cancelar',valor:null},{texto:'Guardar',valor:'ok',clase:'btn-azul'}]});
  if(!v)return;
  const cambios={nombre:$('eu-nom').value.trim()||u.nombre,centro_sap:$('eu-centro').value.trim()||null};
  if($('eu-baja').checked){if(!await confirmar('¿Dar de baja «'+u.nombre+'»? Sus inventarios cerrados se conservan.','Dar de baja',true))return;cambios.activo=false}
  const{error}=await sb.from('ubicaciones').update(cambios).eq('id',id);
  if(error)return toast(error.message,true);
  toast('Guardado');pintarUbicacionesAjustes();
}
function importarEnUbicacion(id){
  UI.ubicImport=id;
  dialogo({html:`<b>Importar artículos</b><p class="muted" style="margin-top:8px">Columnas: Producto, Area (opcional: ID_SAP, Codigo, Unidad, Formatos).</p>`,
    botones:[{texto:'Cancelar',valor:null},{texto:'Añadir a los que hay',valor:'add',clase:'btn-borde'},{texto:'Reemplazar la lista',valor:'rep',clase:'btn-rojo'}]})
    .then(v=>{if(!v)return;UI.ubicReemplazar=v==='rep';$('ubic-excel').click()});
}
async function importarUbicacion(ev){
  const file=ev.target.files[0];ev.target.value='';if(!file||!UI.ubicImport)return;
  try{
    const filas=await leerExcel(file);if(!filas.length)return toast('Excel vacío',true);
    const c=n=>columnaExcel(filas,n),v=x=>x===undefined||x===null?'':String(x).trim();
    const cNom=c(['producto','nombre','articulo','descripcion']),cArea=c(['area','zona','seccion','departamento','categoria']);
    const cSap=c(['id sap','idsap','sap','material']),cCod=c(['codigo','cod','referencia']),cUni=c(['unidad','ud','medida']),cFmt=c(['formatos','formato']);
    if(!cNom)return toast('No encuentro la columna Producto',true);
    const datos=filas.filter(f=>v(f[cNom])).map(f=>({nombre:v(f[cNom]),area:cArea?v(f[cArea]):'',id_sap:cSap?v(f[cSap]):'',codigo:cCod?v(f[cCod]):'',
      unidad:cUni?v(f[cUni]).split(',')[0].trim():'',formatos:cFmt?leerFormatos(v(f[cFmt])):(cUni&&v(f[cUni]).includes(',')?leerFormatos(v(f[cUni])):[])}));
    if(UI.ubicReemplazar&&!await confirmar(`La lista de artículos de esta ubicación se sustituye por los ${datos.length} del Excel. Los inventarios ya hechos no cambian.`,'Reemplazar',true))return;
    const{data,error}=await sb.rpc('ubicacion_importar',{p_ubicacion:UI.ubicImport,p_filas:datos,p_reemplazar:!!UI.ubicReemplazar});
    if(error)return toast(error.message,true);
    toast(`${I('check')} ${data} artículos en la ubicación`);DB.articulos=null;pintarUbicacionesAjustes();
  }catch(e){toast('Error: '+(e.message||e),true)}
}
async function verUbicacion(id){
  const u=(DB.ubicaciones||[]).find(x=>x.id===id);if(!u)return;
  const{data,error}=await sb.from('ubicacion_articulos').select('id,area,orden,articulo_id,articulos(nombre,id_sap)').eq('ubicacion_id',id).order('orden').order('area');
  if(error)return toast(error.message,true);
  await cargarArticulos();
  const porArea={};(data||[]).forEach(x=>{(porArea[x.area]=porArea[x.area]||[]).push(x)});
  const v=await dialogo({html:`<b>${esc(u.nombre)} · ${new Set((data||[]).map(x=>x.articulo_id)).size} artículos</b><div class="ss-lista" style="text-align:left;max-height:50vh;overflow:auto;margin-top:10px">
      ${Object.keys(porArea).map(a=>`<div class="rarea">${esc(a)}</div>`+porArea[a].map(x=>`<div class="ss-fila"><span>${esc(x.articulos?.nombre||'?')}<small class="muted">${x.articulos?.id_sap?'SAP '+esc(x.articulos.id_sap):''}</small></span>
        <button class="btn-link" onclick="quitarDeUbicacion('${x.id}','${id}')">Quitar</button></div>`).join('')).join('')||'<p class="muted">Sin artículos. Impórtalos desde Excel o añade uno.</p>'}</div>
      <div style="display:flex;gap:6px;margin-top:10px"><input id="vu-nom" class="dlg-campo" list="vu-lista" placeholder="Artículo" style="flex:2;margin:0"><input id="vu-area" class="dlg-campo" placeholder="Área" style="flex:1;margin:0"></div>
      <datalist id="vu-lista">${(DB.articulos||[]).map(a=>`<option value="${esc(a.nombre)}">`).join('')}</datalist>`,
    botones:[{texto:'Cerrar',valor:null},{texto:'Añadir artículo',valor:'add',clase:'btn-azul'}]});
  if(v!=='add')return;
  const nom=$('vu-nom').value.trim();if(!nom)return verUbicacion(id);
  const r=await sb.rpc('ubicacion_anadir',{p_ubicacion:id,p_nombre:nom,p_area:$('vu-area').value.trim()});
  if(r.error)toast(r.error.message,true);else toast('Añadido');
  pintarUbicacionesAjustes();verUbicacion(id);
}
async function quitarDeUbicacion(uaId,ubicId){
  document.querySelector('#dlg-botones button')?.click();
  const{error}=await sb.from('ubicacion_articulos').delete().eq('id',uaId);
  if(error)return toast(error.message,true);
  toast('Quitado de la ubicación');pintarUbicacionesAjustes();verUbicacion(ubicId);
}
