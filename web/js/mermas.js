// =====================================================================
//  Módulo Mermas (como la libreta de la app antigua, sobre el catálogo maestro)
//  · Anotar: artículos de la zona del dispositivo, ficha rápida (cantidad, formato, motivo 01–12, nota, foto).
//  · Libreta de hoy: la jornada del restaurante, compartida. En la misma zona, el mismo artículo con el mismo
//    motivo y formato se SUMA a su línea (la base suma de una en una); otro motivo u otra zona, otra línea.
//    Cada aportación (quién, cuánto, cuándo) queda guardada y se puede quitar.
//  · Histórico: una tarjeta por jornada, Excel SAP y envío por correo.
//  Sin conexión: el apunte queda en el dispositivo con su id y se envía solo, sin duplicarse.
//  Parte de index.html; comparte sus variables y funciones globales.
// =====================================================================

const MER={marca:{},aportes:[],sub:'anotar',sec:'',busca:'',sel:null,f:{},jornada:null,lista:[],motivos:[],frecuentes:[],jornadas:[],abiertas:new Set(),periodo:'30d'};

// En el almacén no hay zona ni «¿Quién eres?»: se trabaja por restaurante (chips) y área
// Zona en la que se anota: la del dispositivo, salvo que se elija otra arriba (MER.zona)
// ¿Este restaurante anota las mermas por zonas? (restaurantes.mermas_por_zona; sin decidir = sí)
function porZonaMer(){return !enAlm()&&!!RM&&RM.mermas_por_zona!==false}
function zonaMer(){return !porZonaMer()?'':(MER.zona!==undefined?MER.zona:(DEV.origen||''))}
function elegirZonaMer(z){MER.zona=z;MER.sec='';pintarAnotar()}
function pintarZonasMer(){
  const c=$('me-zonas');if(!c)return;
  const zonas=enAlm()?[]:(DB.zonas||[]).map(z=>z.nombre);
  if(zonas.length<2||!porZonaMer()){c.style.display='none';c.innerHTML='';return}
  c.style.display='flex';
  c.innerHTML=['',...zonas].map(z=>`<button class="${mismaZona(zonaMer(),z)?'on':''}" data-z="${esc(z)}" data-click="elegirZonaMer(this.dataset.z)">${z?I('pin')+' '+esc(z):'Todas las zonas'}</button>`).join('');
}
function personaMer(){return enAlm()?'':(DEV.persona||'')}
function grupoMer(m){return enAlm()||!porZonaMer()?(m.area||'Sin área'):(m.zona||'Sin zona')}
function cambiaRestMer(){MER.zona=undefined;MER.marca={};MER.sec='';MER.busca='';MER.frecT=0;MER.jornada=null;MER.lista=[];MER.aportes=[];const b=$('me-busca');if(b)b.value='';cargarMermas()}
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
  if(!RM||!(UI.P||{}).mermas)return;
  pintarRestsAlm('me-rests','cambiaRestMer');
  if(enAlm())await cargarProdAlm(RM.id);
  enviarColaMermas();
  if(!MER.motivos.length){const{data}=await sb.from('mermas_motivos').select('*').order('codigo');MER.motivos=data||[]}
  await preguntarZonaMermas();
  await cargarJornadaMermas();
  if(MER.sub==='anotar'){await cargarArticulos();await cargarFrecuentesMermas();pintarAnotar()}
  else if(MER.sub==='libreta')pintarLibreta();
  else await cargarHistoricoMermas();
}
// La primera vez, quien puede personalizar decide si este restaurante anota por zonas o todo junto
async function preguntarZonaMermas(){
  if(enAlm()||!RM||RM.mermas_por_zona!=null||!(UI.P||{}).personalizar||(DB.zonas||[]).length<2||MER.preguntado===RM.id)return;
  MER.preguntado=RM.id;
  const v=await dialogo({html:`<b>${I('pin')} ¿Cómo se anotan las mermas en ${esc(RM.nombre)}?</b><div style="text-align:left;margin-top:10px;font-size:14px;line-height:1.5">
      <b>Por zonas</b>: cada zona (${(DB.zonas||[]).map(z=>esc(z.nombre)).join(', ')}) anota lo suyo; útil si hay encargados por área.<br><br>
      <b>Todo junto</b>: salen todos los artículos de merma del restaurante, sin separar por zonas; útil si es un mismo equipo.<br><br>
      <small class="muted">Se puede cambiar después en Ajustes, con la función Mermas abierta.</small></div>`,
    botones:[{texto:'Por zonas',valor:true},{texto:'Todo junto',valor:false,clase:'btn-azul'}]});
  if(v===null||v===undefined)return;
  await guardarZonaMermas(v,true);
}
async function guardarZonaMermas(v,silencio){
  const{error}=await sb.rpc('restaurante_mermas_zona',{p_restaurante:RM.id,p_por_zona:!!v});
  if(error)return toast(error.message,true);
  RM.mermas_por_zona=!!v;MER.zona=undefined;MER.sec='';
  toast(I('check')+' '+RM.nombre+': mermas '+(v?'por zonas':'todo junto'));
  if(!silencio&&typeof pintarAnotar==='function'&&$('me-anotar'))pintarAnotar();
}
async function cargarJornadaMermas(){
  try{
    const{data,error}=await sb.rpc('jornada_actual',enAlm()?{p_restaurante:RM.id,p_almacen:true}:{p_restaurante:RM.id});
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
  const{data}=await sb.from('mermas').select('articulo_id').eq('restaurante_id',RM.id).gte('fecha',desde.toISOString()).is('anulada_at',null).limit(2000);
  const n={};(data||[]).forEach(m=>{if(m.articulo_id)n[m.articulo_id]=(n[m.articulo_id]||0)+1});
  MER.frecuentes=Object.entries(n).sort((a,b)=>b[1]-a[1]).slice(0,20).map(x=>x[0]);MER.frecT=Date.now();
}

// ---------- Anotar (como Nuevo pedido) ----------
// MER.marca[articulo] = {cant, mot, fmt, nota, foto, fotoPrev, caducidad_id}. Se anota todo de una vez.
// Un mismo artículo con dos motivos se anota en dos tandas.
// Artículos de la zona del dispositivo (surtido del restaurante), con su sección
function articulosZonaMermas(){
  const zona=zonaMer()||'',arts=DB.articulos||[],porId=new Map(arts.map(a=>[a.id,a])),vistos=new Set(),out=[];
  prodsDe(RM.id).filter(p=>p.activo!==false&&p.uso!=='solo_pedidos'&&(!zona||mismaZona(p.zona||'',zona))).forEach(p=>{
    const a=porId.get(p.articulo_id);if(!a||vistos.has(a.id)||a.activo===false)return;vistos.add(a.id);out.push({a,sec:p.area||'Sin sección'});
  });
  return out;
}
function marcaMerma(id){
  if(!MER.marca)MER.marca={};
  if(!MER.marca[id]){const a=(DB.articulos||[]).find(x=>x.id===id);MER.marca[id]={cant:0,mot:'',fmt:a?(formatosDe(a)[0]?.nombre||a.unidad||'ud'):'ud'}}
  return MER.marca[id];
}
function marcadasMermas(){return Object.entries(MER.marca||{}).filter(([,m])=>m.cant>0)}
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
    if(!L.length){
      // Lo que en este restaurante es «solo pedidos» (limpieza, menaje…) no se anota como merma
      const ps=prodsDe(RM.id),solo=new Set(ps.filter(p=>p.uso==='solo_pedidos').map(p=>p.articulo_id));
      ps.forEach(p=>{if(p.uso!=='solo_pedidos')solo.delete(p.articulo_id)});
      L=(DB.articulos||[]).filter(a=>a.activo!==false&&!solo.has(a.id)&&coincide(a)).slice(0,60);
    }
  }else if(MER.sec==='__frec__')L=frec;
  else if(MER.sec==='__todo__')L=zona.map(x=>x.a);
  else L=zona.filter(x=>x.sec===MER.sec).map(x=>x.a);
  // Lo marcado (aunque sea de otra sección) siempre a la vista, arriba
  const marcadas=marcadasMermas().map(([id])=>(DB.articulos||[]).find(a=>a.id===id)).filter(Boolean);
  L=[...marcadas.filter(a=>!L.includes(a)),...L];
  const hoy=new Set(MER.lista.filter(m=>!m.anulada_at&&(!zonaMer()||mismaZona(m.zona||'',zonaMer()))).map(m=>m.articulo_id));
  const chip=(k,t)=>`<button class="chip ${MER.sec===k&&!q?'active':''}" data-click="seccionMer('${k}')">${esc(t)}</button>`;
  const n=MER.lista.filter(m=>!m.anulada_at).length+colaMermas().length;
  c.querySelector('.me-cab-n').textContent=n;
  c.querySelector('.me-zona').textContent=enAlm()?'Almacén · mermas de '+RM.nombre:(!porZonaMer()?'Todo el restaurante':zonaMer()?zonaMer():'Todas las zonas')+(personaMer()?' · '+personaMer():'');
  pintarZonasMer();
  $('me-chips').innerHTML=(frec.length?chip('__frec__','Frecuentes'):'')+chip('__todo__','Todo')+secs.map(s=>`<button class="chip ${MER.sec===s&&!q?'active':''}" data-s="${esc(s)}" data-click="seccionMer(this.dataset.s)">${esc(s)}</button>`).join('');
  $('me-arts').innerHTML=L.map(a=>filaMerma(a,hoy.has(a.id))).join('')
    ||`<div class="empty">${q?'Nada con «'+esc(MER.busca)+'». Prueba con el ID SAP o escanea el código.':MER.sec==='__frec__'?'Aún no hay mermas frecuentes.':'No hay artículos en esta sección.'}</div>`;
  pintarBarraMermas();
}
// Motivos de un artículo marcado: los 12 con su nombre; al elegir se recogen en una línea con «Cambiar»
function motivosFila(a,m){
  if(m.mot&&!m.abreMot)return `<button class="me-mot-uno" data-click="abrirMotivoMerma('${a.id}')" aria-label="Cambiar el motivo de ${esc(a.nombre)} (${esc(motivoTexto(m.mot))})"><b>${esc(motivoTexto(m.mot))}</b><span>Cambiar</span></button>`;
  return `<div class="me-mot"><small class="${m.mot?'':'rojo'}">${m.mot?'Cambia el motivo':'Elige el motivo'}</small>
      <div class="me-mot-g">${MER.motivos.map(x=>`<button class="${m.mot===x.codigo?'sel':''}" aria-pressed="${m.mot===x.codigo}" data-click="motivoMerma('${a.id}','${esc(x.codigo)}')"><i>${esc(x.codigo)}</i>${esc(x.descripcion||'')}</button>`).join('')}</div></div>`;
}
function filaMerma(a,hoy){
  const m=(MER.marca||{})[a.id]||{cant:0,mot:'',fmt:formatosDe(a)[0]?.nombre||a.unidad||'ud'},on=m.cant>0;
  const fs=formatosDe(a).slice(0,4),f=fs.find(x=>norm(x.nombre)===norm(m.fmt));
  const fTxt=esc(m.fmt)+(f&&f.factor&&norm(f.nombre)!==norm(a.unidad||'')?' · '+fmtNum(f.factor)+' '+esc(a.unidad||''):'');
  return `<div class="me-fila ${on?'on':''}" id="mf-${a.id}">
    <div class="me-fila-top">
      <div class="me-fila-txt"><b>${esc(a.nombre)}</b>
        <span class="me-fila-sub">${fs.length>1?`<button class="me-fmt-b" data-click="cambiaFmtMerma('${a.id}')" aria-label="Cambiar formato (${esc(m.fmt)})">${fTxt} ${I('chevron-right')}</button>`:`<span class="me-fmt-b">${fTxt}</span>`}
        ${hoy&&!on?'<small class="me-hoy">Anotado hoy</small>':''}${m.nota||m.fotoPrev?'<small class="me-hoy">'+I(m.fotoPrev?'camera':'note')+'</small>':''}</span></div>
      <div class="qty"><button class="qbtn" aria-label="Quitar uno" data-click="cantMerma('${a.id}',-1)">−</button>
        <input class="qval" inputmode="decimal" aria-label="Cantidad de ${esc(a.nombre)}" value="${on?fmtNum(m.cant).replace('.',','):''}" placeholder="0" data-change="cantMermaTxt('${a.id}',this.value)">
        <button class="qbtn" aria-label="Añadir uno" data-click="cantMerma('${a.id}',1)">+</button></div>
    </div>
    ${on?motivosFila(a,m):''}
  </div>`;
}
function repintarFilaMerma(id){
  const el=$('mf-'+id),a=(DB.articulos||[]).find(x=>x.id===id);
  if(el&&a){const hoy=MER.lista.some(m=>!m.anulada_at&&m.articulo_id===id&&(!zonaMer()||mismaZona(m.zona||'',zonaMer())));el.outerHTML=filaMerma(a,hoy)}
  pintarBarraMermas();
}
function cantMerma(id,d){const m=marcaMerma(id);m.cant=Math.max(0,Math.round((m.cant+d)*1000)/1000);repintarFilaMerma(id)}
function cantMermaTxt(id,v){const m=marcaMerma(id);m.cant=Math.max(0,parseFloat(String(v).replace(',','.'))||0);repintarFilaMerma(id)}
function motivoMerma(id,cod){const m=marcaMerma(id);m.mot=cod;m.abreMot=false;repintarFilaMerma(id)}
function abrirMotivoMerma(id){marcaMerma(id).abreMot=true;repintarFilaMerma(id)}
function cambiaFmtMerma(id){
  const a=(DB.articulos||[]).find(x=>x.id===id);if(!a)return;
  const fs=formatosDe(a).slice(0,4),m=marcaMerma(id),i=fs.findIndex(x=>norm(x.nombre)===norm(m.fmt));
  m.fmt=fs[(i+1)%fs.length].nombre;repintarFilaMerma(id);
}
function pintarBarraMermas(){
  const b=$('me-barra');if(!b)return;
  const L=marcadasMermas(),sin=L.filter(([,m])=>!m.mot).length,listo=L.length&&!sin;
  b.querySelector('.me-barra-res').innerHTML=`<b>${L.length?L.length+(L.length===1?' artículo':' artículos'):'Nada marcado'}</b>
    <small class="${sin?'rojo':''}">${!L.length?'Pon la cantidad con − / +':sin?sin+' sin motivo':(enAlm()?'Libreta del almacén para '+esc(RM.nombre):!porZonaMer()?'Se suman a la libreta de '+esc(RM.nombre):'Se suman a la libreta de '+esc(zonaMer()||'tu zona'))}</small>`;
  const ok=$('me-ok');ok.disabled=!listo;
  ok.innerHTML=I('plus')+' '+(listo?'Anotar '+L.length+(L.length===1?' merma':' mermas'):L.length?'Falta elegir el motivo':'Anotar mermas');
  $('me-nf').disabled=!L.length;
}
// Nota y foto de lo marcado
function notaFotoMermas(){
  const L=marcadasMermas();if(!L.length)return;
  abrirHoja(`<div class="hoja-cab"><span class="hoja-quien"><b style="font-size:18px">Nota o foto</b><small>Opcional, para cada artículo marcado</small></span>
      <button class="hoja-cerrar" data-click="cerrarHoja();pintarAnotar()" aria-label="Cerrar">${I('x')}</button></div>
    <div class="hoja-grupo">${L.map(([id,m])=>{const a=(DB.articulos||[]).find(x=>x.id===id)||{};return `<div class="me-nf-fila">
      <b>${esc(a.nombre||'')} <small class="muted">${fmtNum(m.cant)} ${esc(m.fmt)}</small></b>
      <div class="me-extra"><input type="text" value="${esc(m.nota||'')}" placeholder="Nota (qué pasó)" aria-label="Nota de ${esc(a.nombre||'')}" data-input="notaMer('${id}',this.value)">
        <input type="file" id="mf-foto-${id}" accept="image/*" capture="environment" style="display:none" data-change="fotoMerma(event,'${id}')">
        ${m.fotoPrev?`<button class="btn btn-borde btn-sm me-foto-ok" data-click="quitarFotoMer('${id}')"><img src="${m.fotoPrev}" alt=""> Quitar</button>`
          :`<button class="btn btn-borde btn-sm" data-click="pulsar('mf-foto-${id}')">${I('camera')} Foto</button>`}</div></div>`}).join('')}</div>
    <button class="btn btn-azul" data-click="cerrarHoja();pintarAnotar()">Listo</button>`);
}
async function fotoMerma(ev,id){
  const file=ev.target.files[0];ev.target.value='';if(!file)return;
  try{const m=marcaMerma(id);m.foto=await reducirImagen(file,1280);m.fotoPrev=URL.createObjectURL(m.foto);notaFotoMermas()}
  catch(e){toast(e.message||'No se pudo leer la foto',true)}
}
function nuevoIdMerma(){return crypto.randomUUID?crypto.randomUUID():'10000000-1000-4000-8000-100000000000'.replace(/[018]/g,c=>(c^crypto.getRandomValues(new Uint8Array(1))[0]&15>>c/4).toString(16))}
function colaMermas(){return R?lsGet('mermas_cola_'+RM.id,[]):[]}
// Anota todo lo marcado. Cada artículo es una aportación con su propio id: en la misma zona,
// mismo artículo + motivo + formato se suma a su línea de la libreta.
async function registrarMerma(){
  const L=marcadasMermas();if(!L.length)return;
  if(L.some(([,m])=>!m.mot))return toast('Falta elegir el motivo',true);
  const b=$('me-ok');b.disabled=true;b.innerHTML='<span class="loader"></span> Anotando…';
  let ok=0,sumadas=0,cola=0,sinFoto=false;
  for(const[id,m]of L){
    const a=(DB.articulos||[]).find(x=>x.id===id);if(!a)continue;
    const p={cliente_id:nuevoIdMerma(),restaurante_id:RM.id,articulo_id:a.id,nombre:a.nombre,cantidad:m.cant,formato:m.fmt,factor:factorDe(a,m.fmt),
      motivo:m.mot,zona:zonaMer()||null,area:areaDe(RM.id,a.id)||null,almacen:enAlm()||undefined,persona:personaMer()||null,nota:(m.nota||'').trim()||null,caducidad_id:m.caducidad_id||null,fecha:new Date().toISOString()};
    try{
      if(m.foto){
        const ruta=`${RM.id}/${Date.now()}-${Math.random().toString(36).slice(2,8)}.jpg`;
        const up=await sb.storage.from('mermas').upload(ruta,m.foto,{contentType:'image/jpeg'});
        if(up.error)throw up.error;
        p.foto_url=sb.storage.from('mermas').getPublicUrl(ruta).data.publicUrl;
      }
      const{data,error}=await sb.rpc('merma_registrar',{p});
      if(error)throw error;
      ok++;if(data&&data.sumado)sumadas++;delete MER.marca[id];
    }catch(e){
      if(!esRed(e)){toast(a.nombre+': '+(e.message||e),true);continue}
      const q=colaMermas();q.push(p);lsSet('mermas_cola_'+RM.id,q);cola++;if(m.foto)sinFoto=true;delete MER.marca[id];
    }
  }
  if(ok)toast(`${I('check')} ${ok} ${ok===1?'merma anotada':'mermas anotadas'}${sumadas?` (${sumadas} sumada${sumadas>1?'s':''} a su línea)`:''}`);
  if(cola)toast(`${I('wifi-off')} Sin conexión: ${cola} se enviará${cola>1?'n':''} sola${cola>1?'s':''} al volver la red${sinFoto?' (sin la foto)':''}`,true);
  MER.frecT=0;await cargarJornadaMermas();pintarAnotar();
}
async function enviarColaMermas(){
  if(!RM||MER.enviando)return;const k='mermas_cola_'+RM.id;let cola=lsGet(k,[]);if(!cola.length)return;
  MER.enviando=true;
  while(cola.length){
    const{error}=await sb.rpc('merma_registrar',{p:cola[0]});
    if(error&&(esRed(error)||!await sesionSigue()))break;
    if(error)toast('Una merma guardada sin conexión no se pudo enviar: '+error.message,true);
    cola.shift();lsSet(k,cola);
  }
  MER.enviando=false;
}
window.addEventListener('online',()=>{if(RM)enviarColaMermas().then(()=>{if(UI.tab===8)cargarMermas()})});
// Desde Caducidades: deja marcado el artículo con su cantidad; falta elegir el motivo
function mermaDesdeCaducidad(c){
  const a=articuloPorTexto(c.producto||'');
  UI.modulo='mermas';goTab(8);subMermas('anotar');
  if(!a)return toast('«'+c.producto+'» no está en el catálogo maestro: búscalo y anótalo a mano',true);
  const m=marcaMerma(a.id);m.cant=Number(c.cantidad)||1;m.caducidad_id=c.id;m.nota=c.lote?'Lote '+c.lote:'';
  setTimeout(()=>{pintarAnotar();$('mf-'+a.id)?.scrollIntoView({block:'center'})},400);
}
// Escáner: cada lectura suma 1 a su artículo (como en pedidos)
function sumarPorCodigoMerma(code){
  const t=String(code).trim(),a=(DB.articulos||[]).find(x=>String(x.codigo_barras||'')===t||String(x.id_sap||'')===t||String(x.codigo||'')===t);
  if(!a)return false;
  const m=marcaMerma(a.id);m.cant+=1;return a;
}
function escanearMerma(){
  ESC.destino=code=>{
    const a=sumarPorCodigoMerma(code);
    if(!a){mensajeEscaner(`${I('alert')} ${esc(String(code).trim())}: no está en el catálogo`,false);return}
    mensajeEscaner(`${I('check')} ${esc(a.nombre)}: ${fmtNum(MER.marca[a.id].cant)} ${esc(MER.marca[a.id].fmt)}`,true);
  };
  abrirEscanerSimple('Escanear mermas','Cada lectura suma 1. Al terminar, elige el motivo de cada artículo.').then(()=>pintarAnotar());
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
  const zonas=[...new Set(L.map(grupoMer))].sort((x,y)=>(!!zonaMer()&&mismaZona(y,zonaMer())-mismaZona(x,zonaMer()))||x.localeCompare(y,'es'));
  const ultima=m=>{const A=aportesDe(m.id);return A.length?A[A.length-1].fecha:m.fecha};
  const linea=m=>{const A=aportesDe(m.id),P=personasDe(m);return `<div class="me-linea">
      <span class="me-cod" title="${esc(motivoTexto(m.motivo))}" aria-label="${esc(motivoTexto(m.motivo))}">${esc(m.motivo)}</span>
      <button class="me-linea-txt" data-click="verLineaMerma('${m.id}')"><b>${esc(m.nombre)}</b>
        <small>${esc(P.join(', '))}${A.length>1?' · '+A.length+' aportaciones':''} · ${horaES(ultima(m))}${A.some(x=>x.nota)?' · '+I('note'):''}${A.some(x=>x.foto_url)?' · '+I('camera'):''}</small></button>
      <span class="me-linea-cant"><b>${fmtNum(m.cantidad)}</b><small>${esc(m.formato||'')}</small></span></div>`};
  c.innerHTML=`<div class="me-estado ${cerrada?'cerrada':''}">
      <span class="me-estado-ico">${I(cerrada?'lock':'note')}</span>
      <span><b>${!j?'Sin mermas hoy':cerrada?'Jornada cerrada'+(j.cerrada_at?' a las '+horaES(j.cerrada_at):''):'Jornada abierta'}</b>
      <small>${!j?'La libreta se abre sola con la primera merma.':cerrada?(j.automatico?'Cierre automático':'Cerrada por '+esc(j.cerrada_por||''))+(j.enviada_at?' · enviada':' · falta enviarla'):(enAlm()?'Libreta del almacén para '+esc(RM.nombre)+': el mismo artículo con el mismo motivo se suma a su línea.':'Libreta compartida: en tu zona, el mismo artículo con el mismo motivo se suma a su línea.')}</small></span></div>
    <p class="muted me-fecha">${esc(fecha.charAt(0).toUpperCase()+fecha.slice(1))}</p>
    ${L.length?`<div class="me-totales"><div><b>${L.length}</b><small>${L.length===1?'línea':'líneas'}</small></div><div><b>${personas}</b><small>${personas===1?'persona':'personas'}</small></div><div><b>${zonas.length}</b><small>${enAlm()?(zonas.length===1?'área':'áreas'):(zonas.length===1?'zona':'zonas')}</small></div></div>`:''}
    ${cola.length?`<p class="me-aviso">${I('wifi-off')} ${cola.length} ${cola.length===1?'merma pendiente':'mermas pendientes'} de enviar desde este dispositivo</p>`:''}
    ${zonas.map(z=>`<h3 class="sec-t me-zona-t">${I('pin')} ${esc(z)}${zonaMer()&&mismaZona(z,zonaMer())?' <span class="badge b-az">tu zona</span>':''}</h3>
      <div class="me-lineas">${L.filter(m=>grupoMer(m)===z).sort((x,y)=>new Date(ultima(y))-new Date(ultima(x))).map(linea).join('')}</div>`).join('')
      ||'<div class="empty">Nada anotado todavía.</div>'}
    <div class="me-pie">${j&&!cerrada?`<button class="btn me-anotar-b" data-click="cerrarJornadaMermas()" ${L.length?'':'disabled'}>${I('lock')} Cerrar jornada</button>
        <small class="muted">${enAlm()?'Al cerrarla, el Excel sale uno por área. Si nadie la cierra, se cierra sola otro día.':'Se cierra para todas las zonas. Si nadie la cierra, se cierra sola al abrir la app otro día.'}</small>`
      :cerrada?`<div class="me-pie-g"><button class="btn btn-borde" data-click="excelJornada('${j.id}')">${I('download')} Excel SAP</button>
        <button class="btn me-anotar-b" data-click="correoJornada('${j.id}')">${I('mail')} Enviar por correo</button></div>
        <small class="muted">${RM.correo_mermas?'Se descarga el Excel y se abre el correo para '+esc(RM.correo_mermas):'Sin correo de mermas: ponlo en Ajustes'}</small>`:''}</div>`;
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
          ${x.foto_url?`<img class="foto-grande" data-foto="${esc(x.foto_url)}" alt="" style="margin-top:6px">`:''}</span>
          ${abierta&&!x.anulado_at?`<button class="btn-link rojo" data-click="quitarAporte('${x.id}')">Quitar</button>`:''}</div>`).join('')||'<p class="muted">Sin detalle de aportaciones.</p>'}</div></div>`,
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
  const{error}=await sb.rpc('jornada_cerrar',{p_jornada:j.id,p_persona:personaMer()||null});
  if(error)return toast(error.message,true);
  toast(I('lock')+' Jornada cerrada');cargarMermas();
}

// ---------- Excel SAP y correo ----------
async function filasJornada(jid){
  await cargarArticulos();
  const L=await cargarTodasLasFilas(()=>sb.from('mermas').select('*').eq('jornada_id',jid).is('anulada_at',null).order('zona').order('fecha').order('id'));
  const ids=L.map(m=>m.id);
  const A=ids.length?await cargarTodasLasFilas(()=>sb.from('mermas_aportes').select('*').in('merma_id',ids).is('anulado_at',null).order('fecha').order('id')):[];
  const de=id=>A.filter(x=>x.merma_id===id);
  const centro=RM.centro_sap||'';
  return L.map(m=>({'ID SAP':m.id_sap||'','Código Producto':m.codigo||'','Producto':m.nombre,'Área':m.zona||'','Cantidad':Number(m.cantidad),'Formato':formatoSap(m.articulo_id,m.formato),
    'Código Motivo':m.motivo,'Motivo':(MER.motivos.find(x=>x.codigo===m.motivo)||{}).descripcion||'','Cantidad en unidad base':cantidadBase(m.cantidad,m.factor),'Unidad':formatoSap(m.articulo_id,m.unidad),
    'Centro SAP':centro,'Fecha':isoDe(new Date(m.fecha)),'Hora':horaES(m.fecha),
    'Personas':[...new Set(de(m.id).map(x=>x.persona||corto86(x.creado_por||'')).filter(Boolean))].join(', ')||m.persona||'',
    'Aportaciones':de(m.id).length||1,'Nota':de(m.id).map(x=>x.nota).filter(Boolean).join(' · ')||m.nota||'','Foto':de(m.id).some(x=>x.foto_url)||m.foto_url?'Sí':''}));
}
async function excelJornada(jid,sinMarcar){
  const j=(MER.jornadas||[]).find(x=>x.id===jid)||MER.jornada;
  if(j&&j.del_almacen)return excelJornadaAlmacen(j,sinMarcar);
  const filas=await filasJornada(jid);
  if(!filas.length){toast('Esta jornada no tiene mermas',true);return false}
  const nombre=`Mermas_${RM.nombre}_${j?.fecha||isoDe(new Date())}.xlsx`;
  if(!descargarExcel(nombre,'Mermas',filas,[14,16,34,12,10,12,13,26,14,10,12,11,7,22,12,28,30]))return false;
  if(!sinMarcar){const{error}=await sb.rpc('jornada_enviada',{p_jornada:jid});if(error)toast(error.message,true)}
  return true;
}
// Almacén: un Excel por área con Código SAP · Nombre · Cantidad · Formato (+ motivo)
async function excelJornadaAlmacen(j,sinMarcar){
  await cargarArticulos();
  const L=await cargarTodasLasFilas(()=>sb.from('mermas').select('*').eq('jornada_id',j.id).is('anulada_at',null).order('nombre').order('id'));
  if(!L.length){toast('Esta jornada no tiene mermas',true);return false}
  const quien=[...new Set(L.map(m=>m.persona||corto86(m.creado_por||'')).filter(Boolean))].join(', ');
  const cols=['Código SAP','Nombre','Cantidad','Formato','Código motivo','Motivo'];
  const filas=L.map(m=>({_area:m.area||areaDe(RM.id,m.articulo_id)||'Sin área','Código SAP':m.id_sap||'','Nombre':m.nombre,'Cantidad':Number(m.cantidad),
    'Formato':formatoSap(m.articulo_id,m.formato),'Código motivo':m.motivo,'Motivo':(MER.motivos.find(x=>x.codigo===m.motivo)||{}).descripcion||''}));
  const n=await excelsPorArea('Mermas',RM.nombre,j.fecha,quien,cols,filas,[14,36,10,10,13,26],[['Centro SAP',RM.centro_sap||''],['Hecho en','Almacén']]);
  if(!n)return false;
  if(!sinMarcar){const{error}=await sb.rpc('jornada_enviada',{p_jornada:j.id});if(error)toast(error.message,true)}
  return true;
}
// Ver la jornada como tabla (mismas columnas que el Excel)
async function tablaJornada(jid){
  const j=(MER.jornadas||[]).find(x=>x.id===jid)||MER.jornada;
  const fecha=j?.fecha?new Date(j.fecha+'T12:00').toLocaleDateString('es-ES'):'';
  if(j&&j.del_almacen){
    await cargarArticulos();
    const L=await cargarTodasLasFilas(()=>sb.from('mermas').select('*').eq('jornada_id',j.id).is('anulada_at',null).order('area').order('nombre').order('id'));
    const cols=['Área','Código SAP','Nombre','Cantidad','Formato','Código motivo','Motivo'];
    const filas=L.map(m=>({'Área':m.area||areaDe(RM.id,m.articulo_id)||'Sin área','Código SAP':m.id_sap||'','Nombre':m.nombre,'Cantidad':Number(m.cantidad),
      'Formato':formatoSap(m.articulo_id,m.formato),'Código motivo':m.motivo,'Motivo':(MER.motivos.find(x=>x.codigo===m.motivo)||{}).descripcion||''}));
    return verTabla('Mermas · '+RM.nombre+' · '+fecha,[['Restaurante',RM.nombre],['Fecha',fecha],['Centro SAP',RM.centro_sap||''],['Hecho en','Almacén']],cols,filas);
  }
  const filas=await filasJornada(jid);
  const cols=['ID SAP','Código Producto','Producto','Área','Cantidad','Formato','Código Motivo','Motivo','Cantidad en unidad base','Unidad','Fecha','Hora','Personas','Nota'];
  verTabla('Mermas · '+RM.nombre+' · '+fecha,[['Restaurante',RM.nombre],['Fecha',fecha],['Centro SAP',RM.centro_sap||'']],cols,filas);
}
async function correoJornada(jid){
  const j=(MER.jornadas||[]).find(x=>x.id===jid)||MER.jornada;
  if(!await excelJornada(jid))return;
  const fecha=j?.fecha?new Date(j.fecha+'T12:00').toLocaleDateString('es-ES'):'';
  const asunto=encodeURIComponent(`Mermas ${RM.nombre} — ${fecha}`);
  const cuerpo=encodeURIComponent(`Adjunto el registro de mermas de ${RM.nombre} del día ${fecha}.\n\nEl Excel se ha descargado en este dispositivo: adjúntalo a este correo.`);
  toast(I('mail')+' Abriendo el correo: adjunta el Excel descargado');
  setTimeout(()=>{location.href=`mailto:${encodeURIComponent(RM.correo_mermas||'')}?subject=${asunto}&body=${cuerpo}`},800);
  setTimeout(cargarMermas,1500);
}

// ---------- Histórico ----------
async function cargarHistoricoMermas(){
  const dias={'7d':7,'30d':30,'90d':90,'ano':365}[MER.periodo]||30,desde=new Date();desde.setDate(desde.getDate()-dias);
  try{
    const{data,error}=await sb.from('mermas_jornadas').select('*').eq('restaurante_id',RM.id).gte('fecha',isoDe(desde)).order('fecha',{ascending:false}).order('abierta_at',{ascending:false});
    if(error)throw error;MER.jornadas=(data||[]).filter(j=>!!j.del_almacen===enAlm());
    const ids=MER.jornadas.map(j=>j.id);
    MER.lineasHist=ids.length?await cargarTodasLasFilas(()=>sb.from('mermas').select('*').in('jornada_id',ids).order('fecha').order('id')):[];
  }catch(e){MER.jornadas=[];MER.lineasHist=[];if(!esRed(e))toast('Error: '+(e.message||e),true)}
  pintarHistoricoMermas();
}
function pintarHistoricoMermas(){
  const c=$('me-historico');if(!c)return;
  const per=[['7d','7 días'],['30d','30 días'],['90d','3 meses'],['ano','Último año']];
  const nl=j=>(MER.lineasHist||[]).some(m=>m.jornada_id===j.id&&!m.anulada_at),listo=j=>j.estado==='cerrada'&&nl(j);
  c.innerHTML=`<div class="chips">${per.map(([k,t])=>`<button class="chip ${MER.periodo===k?'active':''}" data-click="periodoMer('${k}')">${t}</button>`).join('')}</div>${chipsSap('merma',MER.jornadas.filter(j=>listo(j)&&!j.sap_at).length)}
    ${MER.jornadas.filter(j=>pasaSap(j,listo(j))).map(j=>{
      const L=(MER.lineasHist||[]).filter(m=>m.jornada_id===j.id),V=L.filter(m=>!m.anulada_at),open=MER.abiertas.has(j.id);
      const pm={};V.forEach(m=>pm[m.motivo]=(pm[m.motivo]||0)+1);
      const est=j.estado==='abierta'?'<span class="badge b-am">Abierta</span>':j.sap_at?'<span class="badge b-v">Cargada</span>':'<span class="badge b-az">Cerrada · por cargar</span>';
      return `<div class="card me-jor${claseSap(j)}">
        <button class="me-jor-cab" data-click="abrirJornadaMer('${j.id}')" aria-expanded="${open}">
          <span><b>${new Date(j.fecha+'T12:00').toLocaleDateString('es-ES',{weekday:'short',day:'2-digit',month:'2-digit',year:'numeric'})}</b>
          <small>${V.length} ${V.length===1?'merma':'mermas'}${j.cerrada_at?' · '+(j.automatico?'cierre automático':'cerrada por '+esc(j.cerrada_por||'')):''}${j.enviada_at?' · enviada por '+esc(corto86(j.enviada_por||'')):''}</small>
          <small>${Object.entries(pm).sort().map(([k,n])=>`<span class="me-cod-s">${k}</span>×${n}`).join(' ')}</small></span>
          ${est}</button>
        ${pieSap('merma',j,listo(j))}
        ${open?`<div class="me-lineas">${L.map(m=>`<div class="me-linea ${m.anulada_at?'anulada':''}"><span class="me-cod">${esc(m.motivo)}</span>
            <button class="me-linea-txt" data-click="verLineaMerma('${m.id}',true)"><b>${esc(m.nombre)}</b><small>${esc(m.zona||'—')} · ${horaES(m.fecha)}${m.anulada_at?' · <span class="rojo">anulada</span>':''}</small></button><span class="me-linea-cant"><b>${fmtNum(m.cantidad)}</b><small>${esc(m.formato||'')}</small></span></div>`).join('')||'<div class="empty">Sin mermas.</div>'}</div>
          <div class="me-pie-g">${V.length?`<button class="btn btn-borde btn-sm" data-click="tablaJornada('${j.id}')">${I('grid')} Ver tabla</button>`:''}${j.estado==='cerrada'&&V.length?`<button class="btn btn-borde btn-sm" data-click="excelJornada('${j.id}')">${I('download')} Excel SAP</button><button class="btn btn-azul btn-sm" data-click="correoJornada('${j.id}')">${I('mail')} Enviar por correo</button>`:''}${puedeBorrarHist()&&j.estado==='cerrada'?`<button class="btn-link rojo" data-click="borrarHistMer('${j.id}','la jornada de mermas del ${new Date(j.fecha+'T12:00').toLocaleDateString('es-ES')} (${V.length} ${V.length===1?'merma':'mermas'})')">${I('trash')} Borrar</button>`:''}</div>`:''}
      </div>`}).join('')||`<div class="empty">${MER.jornadas.length?'Nada en este filtro.':'No hay jornadas en este periodo.'}</div>`}`;
}
// ---------- Ajustes de Mermas: correo del restaurante y motivos 01–12 ----------
async function htmlAjustesMermas(){
  const P=UI.P||{};
  if(!MER.motivos.length){const{data}=await sb.from('mermas_motivos').select('*').order('codigo');MER.motivos=data||[]}
  const maestro=!!UI.rol?.superadmin;
  return `<h3 class="sec-t">Mermas</h3>
    ${P.personalizar?`<div class="card card-pad"><div class="cfg-row"><label for="aj-correo-mermas">Correo al que se envían las mermas de ${esc(RM.nombre)} (varios, separados por coma)</label>
      <div style="display:flex;gap:8px"><input type="email" id="aj-correo-mermas" value="${esc(RM.correo_mermas||'')}" placeholder="mermas@ejemplo.com" style="flex:1">
      <button class="btn btn-azul btn-sm" data-click="guardarCorreoMermas()">Guardar</button></div></div>
      <div class="cfg-row"><label>Cómo se anotan las mermas en ${esc(RM.nombre)}</label>
      <div class="tr-zonas" role="group" aria-label="Mermas por zonas o todo junto"><button class="${RM.mermas_por_zona!==false?'on':''}" data-click="zonaMermasYReabrir(true)">${I('pin')} Por zonas</button><button class="${RM.mermas_por_zona===false?'on':''}" data-click="zonaMermasYReabrir(false)">Todo junto</button></div>
      <small class="muted">Por zonas: cada zona anota lo suyo (encargados por área). Todo junto: salen todos los artículos de merma (un mismo equipo).</small></div></div>`:''}
    <div class="card"><div class="lrow"><span class="nom"><b>Motivos de merma</b><br><small class="muted">Los códigos 01–12 son los de SAP. ${maestro?'La descripción es opcional y la ven todos los restaurantes.':'Solo el maestro cambia las descripciones.'}</small></span></div>
      ${MER.motivos.map(m=>`<div class="lrow me-mot-row"><span class="me-cod">${m.codigo}</span>
        ${maestro?`<input type="text" value="${esc(m.descripcion||'')}" placeholder="Descripción del motivo ${m.codigo} (opcional)" aria-label="Descripción del motivo ${m.codigo}" data-change="guardarMotivoMerma('${m.codigo}',this.value)">`:`<span class="nom">${esc(m.descripcion||'Sin descripción')}</span>`}</div>`).join('')}</div>`;
}
function abrirAjustesMermasOtraVez(){if(typeof pintarUbicacionesAjustes==='function')pintarUbicacionesAjustes()}
async function guardarCorreoMermas(){
  const c=$('aj-correo-mermas').value.trim();
  const{error}=await sb.rpc('restaurante_correo_mermas',{p_restaurante:RM.id,p_correo:c});
  if(error)return toast(error.message,true);
  RM.correo_mermas=c.toLowerCase()||null;toast(I('check')+' Correo de mermas guardado');
}
async function guardarMotivoMerma(cod,desc){
  const{error}=await sb.rpc('motivo_merma_guardar',{p_codigo:cod,p_descripcion:desc});
  if(error)return toast(error.message,true);
  const m=MER.motivos.find(x=>x.codigo===cod);if(m)m.descripcion=desc.trim()||null;
  toast(I('check')+' Motivo '+cod+' guardado');
}
