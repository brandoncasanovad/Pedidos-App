// =====================================================================
//  Ajustes y Administración: personalización, usuarios, puntos de venta, áreas, catálogo y fotos.
//  Parte de index.html; comparte sus variables y funciones globales.
// =====================================================================

// =====================================================================
//  Ajustes: personalización (con PIN)
// =====================================================================
async function desbloquear(){
  const pin=$('pin-entrada').value.trim();
  const{data,error}=await sb.rpc('comprobar_pin',{p_restaurante:R.id,p_pin:pin});
  if(error)return toast(error.message,true);
  if(!data)return toast('PIN incorrecto',true);
  UI.pin=pin;UI.pinOk=true;$('pin-entrada').value='';pintarAjustes();
}
function htmlDispositivo(){
  return `<div class="switch"><span><svg class="ic"><use href="#i-pin"/></svg> Zona de este dispositivo: <b>${esc(DEV.origen||'—')}</b>${DEV.persona?' · '+esc(DEV.persona):''}</span><button class="btn-link" onclick="abrirOrigen()">Cambiar</button></div>
    <label class="switch"><svg class="ic"><use href="#i-bell"/></svg> Avisarme de pedidos nuevos en este dispositivo <input type="checkbox" ${DEV.avisos?'checked':''} onchange="activarAvisos(this.checked)"></label>
    ${puedeCambiar()?`<div class="switch"><span><svg class="ic"><use href="#i-swap"/></svg> Acceso de ${UI.acceso==='propio'?'propietario':UI.acceso==='admin'?'administrador':'maestro'}</span><button class="btn-link" onclick="mostrarSelector()">Cambiar de restaurante</button></div>`:''}
    <div class="switch"><span><svg class="ic"><use href="#i-user"/></svg> ${esc(UI.cuenta||'')}</span><button class="btn-link" onclick="cerrarSesion()">Cerrar sesión</button></div>`;
}
function pintarAjustes(){
  if(!R)return;
  const bloq=!UI.pinOk;
  $('ajustes-bloqueo').style.display=bloq?'block':'none';
  $('ajustes-contenido').style.display=bloq?'none':'block';
  if(bloq){$('dispositivo-card-bloq').innerHTML=htmlDispositivo();return}
  const P=UI.P||{};
  $('ajustes-personalizar').style.display=P.personalizar?'block':'none';
  $('ajustes-catalogo').style.display=P.catalogo?'block':'none';
  if(AJ._rid!==R.id)AJ={_rid:R.id,nombre:R.nombre,color:R.color,logo:R.logo_url,modulos:Object.assign({almacen:true,albaranes:true},R.modulos||{})};
  $('aj-nombre').value=AJ.nombre;$('aj-nombre').oninput=e=>AJ.nombre=e.target.value;
  $('aj-codigo').textContent=UI.cuenta||'';
  $('aj-paleta').innerHTML=[...(AJ.sugeridos||[]),...PALETA.filter(c=>!(AJ.sugeridos||[]).includes(c.toUpperCase()))].map(c=>`<button style="background:${c}" class="${c.toLowerCase()===String(AJ.color).toLowerCase()?'sel':''}" onclick="AJ.color='${c}';aplicarTema('${c}');pintarAjustes()"></button>`).join('')+
    `<input type="color" value="${esc(AJ.color)}" title="Otro color" onchange="AJ.color=this.value;aplicarTema(this.value);pintarAjustes()">`;
  const img=$('aj-logo-img');if(AJ.logo){img.src=AJ.logo;img.style.display='block'}else img.style.display='none';
  $('aj-mod-almacen').checked=AJ.modulos.almacen!==false;$('aj-mod-almacen').onchange=e=>AJ.modulos.almacen=e.target.checked;
  $('aj-mod-albaranes').checked=AJ.modulos.albaranes!==false;$('aj-mod-albaranes').onchange=e=>AJ.modulos.albaranes=e.target.checked;
  $('dispositivo-card').innerHTML=htmlDispositivo();
  renderAdmin();pintarUsuariosSup();
}
async function cargarLogo(ev){
  const f=ev.target.files[0];ev.target.value='';if(!f)return;
  try{
    const r=await leerLogo(f);AJ.logo=r.url;AJ.sugeridos=r.colores;
    if(r.colores[0]){AJ.color=r.colores[0];aplicarTema(AJ.color);toast('Colores sacados del logo: los tienes los primeros en la paleta')}
    pintarAjustes();
  }catch(e){toast(e.message,true)}
}
async function guardarAjustes(){
  const pinNuevo=$('aj-pin-nuevo').value.trim();
  const{data,error}=await sb.rpc('guardar_ajustes',{p_restaurante:R.id,p_pin:UI.pin||'',p_nombre:AJ.nombre,p_color:AJ.color,p_logo:AJ.logo||null,p_modulos:AJ.modulos,p_pin_nuevo:pinNuevo||null});
  if(error)return toast(error.message,true);
  R=data;AJ={};pintarMarca();
  if(pinNuevo){UI.pin=pinNuevo;UI.tienePin=true;$('aj-pin-nuevo').value=''}
  pintarAjustes();toast('<svg class="ic"><use href="#i-check"/></svg> Personalización guardada');
}

// =====================================================================
//  Administración de la plataforma (solo administrador)
// =====================================================================
async function cargarAdmin(){
  if(!UI.rol?.superadmin)return;
  $('admin-lista').innerHTML='<div class="empty"><span class="loader oscuro"></span></div>';
  const{data,error}=await sb.rpc('admin_restaurantes');
  if(error){$('admin-lista').innerHTML='';return toast(error.message,true)}
  UI.adminData=data||[];
  const al=await sb.rpc('admin_almacenes');UI.almacenes=al.data||[];
  renderAdminPlataforma();pintarFormUsuario();cargarUsuarios();pintarAlmacenesAdmin();cargarAltasAdmin();
}
function renderAdminPlataforma(){
  const q=norm(UI.buscaPlat||'');
  const L=(UI.adminData||[]).filter(r=>!q||norm(r.nombre).includes(q)||(r.usuarios||[]).some(u=>norm(u).includes(q)));
  const act=(UI.adminData||[]).filter(r=>r.activo).length;
  $('admin-resumen').textContent=`${(UI.adminData||[]).length} restaurantes · ${act} activos`;
  $('admin-lista').innerHTML=L.map(r=>{
    const ini=esc((r.nombre||'?').trim().charAt(0).toUpperCase());
    return `<div class="card adm-card ${r.activo?'':'inactivo'}">
      <div class="adm-head">
        <span class="sel-logo ${r.logo_url?'img':''}" style="background:${esc(r.color||'#185FA5')}">${r.logo_url?`<img src="${esc(r.logo_url)}" alt="">`:ini}</span>
        <div class="pinfo"><div class="ptitle">${esc(r.nombre)} ${r.activo?'<span class="badge b-v">Activo</span>':'<span class="badge b-r">Desactivado</span>'}</div>
          <div class="pmeta">alta ${new Date(r.creado).toLocaleDateString('es-ES')}</div></div>
      </div>
      <div class="adm-stats"><span><b>${r.productos}</b> productos</span><span><b>${r.pendientes}</b> pedidos pendientes</span><span><b>${r.albaranes}</b> albaranes</span></div>
      <div class="adm-maestros"><span class="muted">Usuarios:</span> ${(r.usuarios||[]).map(u=>`<span class="fmt-tag"><svg class="ic"><use href="#i-user"/></svg> ${esc(u)}</span>`).join('')||'<span class="badge b-am">Sin usuarios</span>'}</div>
      <div class="acciones">
        <button class="btn btn-azul btn-sm" onclick="entrarComoAdmin('${r.id}')">Entrar</button>
        <button class="btn ${r.activo?'btn-rojo-b':'btn-borde'} btn-sm" onclick="activarRest('${r.id}',${!r.activo})">${r.activo?'Desactivar':'Reactivar'}</button>
      </div></div>`;
  }).join('')||'<div class="empty"><span class="ico"><svg class="ic"><use href="#i-store"/></svg></span>No hay restaurantes</div>';
}
function claveAleatoria(){const c='abcdefghjkmnpqrstuvwxyz23456789';let s='';const a=crypto.getRandomValues(new Uint32Array(10));for(const n of a)s+=c[n%c.length];return s.slice(0,5)+'-'+s.slice(5)}
const PERMISOS=[['pedidos','Hacer pedidos'],['albaranes','Ver sus albaranes'],['caducidades','Caducidades'],['informes','Resumen e informes'],['catalogo','Gestionar catálogo y zonas'],['personalizar','Personalizar el restaurante'],['mermas','Mermas'],['inventarios','Inventarios'],['traspasos','Traspasos'],['bitacora','Bitácora'],['bitacora_gestion','Bitácora: gerente (tareas y eventos)']];
// Pinta la elección de restaurantes y permisos según el tipo (pref = prefijo de ids, sel = valores actuales)
function htmlAccesos(pref,tipo,sel={}){
  const L=UI.adminData||[],ids=sel.restaurante_ids||[],per=sel.permisos||{pedidos:true};
  if(tipo==='almacen'){
    const ops=(UI.almacenes||[]).map(a=>`<option value="${esc(a.nombre)}">`).join('');
    return {rests:`<label class="muted" for="${pref}-alm">Almacén al que pertenece (elige uno o escribe uno nuevo):</label>
      <input type="text" id="${pref}-alm" list="${pref}-alm-l" value="${esc(sel.almacen||'')}" placeholder="p. ej. AlmacenAero" autocomplete="off"><datalist id="${pref}-alm-l">${ops}</datalist>`,
      perms:'<span class="muted">Sus restaurantes se enlazan con el código de cada restaurante y el restaurante tiene que aceptarlo. Los usuarios del mismo almacén comparten restaurantes.</span>'};
  }
  if(tipo==='supervisor')return {rests:'<span class="muted">Restaurantes que lleva:</span>'+L.map(r=>`<label class="usr-rest"><input type="checkbox" name="${pref}-r" value="${r.id}" ${ids.includes(r.id)?'checked':''}> ${esc(r.nombre)}</label>`).join(''),
    perms:(UI.almacenes||[]).length?`<label class="muted" for="${pref}-alm">¿Lleva también un almacén?</label><select id="${pref}-alm"><option value="">No</option>${UI.almacenes.map(a=>`<option ${sel.almacen===a.nombre?'selected':''}>${esc(a.nombre)}</option>`).join('')}</select><span class="muted">Ve y gestiona todo en sus restaurantes. Con almacén, puede abrir también la vista Almacén. Además puede enlazar otros con su código.</span>`:'<span class="muted">Ve y gestiona todo en sus restaurantes.</span>'};
  const rests='<span class="muted">Restaurante:</span>'+
    L.map(r=>`<label class="usr-rest"><input type="radio" name="${pref}-r" value="${r.id}" ${ids.includes(r.id)?'checked':''}> ${esc(r.nombre)}</label>`).join('');
  const perms=`<span class="muted">Permisos:</span>`+PERMISOS.map(([k,t])=>`<label class="usr-rest"><input type="checkbox" name="${pref}-p" value="${k}" ${per[k]?'checked':''}> ${t}</label>`).join('');
  return {rests,perms};
}
// Lo que se manda al guardar: en un supervisor, «sync» = sus restaurantes y su almacén son exactamente estos
function permisosPara(tipo,p){return tipo==='supervisor'?{sync:true}:p}
function leerAccesos(pref){
  return {
    restaurantes:[...document.querySelectorAll(`input[name="${pref}-r"]:checked`)].map(i=>i.value),
    almacen:(document.getElementById(pref+'-alm')||{}).value?.trim()||null,
    permisos:Object.fromEntries(PERMISOS.map(([k])=>[k,!!document.querySelector(`input[name="${pref}-p"][value="${k}"]:checked`)]))
  };
}
function pintarAlmacenesAdmin(){
  const c=$('almacenes-lista');if(!c)return;
  const L=UI.almacenes||[];
  c.innerHTML=L.map(a=>`<div class="lrow usr-row"><span class="nom"><b>${I('warehouse')} ${esc(a.nombre)}</b><br>
      <small class="muted">${a.restaurantes.length?esc(a.restaurantes.join(', ')):'Sin restaurantes enlazados'}</small><br>
      <small class="muted">${a.usuarios.length?'Usuarios: '+esc(a.usuarios.join(', ')):'Sin usuarios'}</small></span></div>`).join('')||'<div class="lrow muted">Aún no hay almacenes. Se crean al dar de alta un usuario de tipo Almacén.</div>';
}
function pintarFormUsuario(){
  const h=htmlAccesos('nu',$('nu-tipo').value);
  $('nu-rests').innerHTML=h.rests;$('nu-permisos').innerHTML=h.perms;
}
const ICONO_TIPO={maestro:'<svg class="ic"><use href="#i-crown"/></svg>',almacen:'<svg class="ic"><use href="#i-warehouse"/></svg>',supervisor:'<svg class="ic"><use href="#i-users"/></svg>',restaurante:'<svg class="ic"><use href="#i-utensils"/></svg>','sin acceso':'<svg class="ic"><use href="#i-alert"/></svg>'};
function resumenPermisos(u){
  if(u.tipo!=='restaurante')return '';
  const p=u.permisos||{};return PERMISOS.filter(([k])=>p[k]).map(([,t])=>t.toLowerCase()).join(', ')||'sin permisos';
}
async function cargarUsuarios(){
  const[{data,error},dp]=await Promise.all([sb.rpc('admin_usuarios'),sb.rpc('admin_dos_pasos')]);
  if(error)return toast(error.message,true);
  UI.usuarios=data||[];const con2=new Set((dp.data||[]).map(x=>x.usuario));
  const et={maestro:'b-am',restaurante:'b-v',almacen:'b-az',supervisor:'b-am','sin acceso':'b-r'};
  $('usuarios-lista').innerHTML=`<div class="lrow usr-cab"><span class="muted">${UI.usuarios.length} ${UI.usuarios.length===1?'usuario':'usuarios'}</span><button class="btn-link" onclick="verRegistroAdmin()">${I('clock')} Historial de cambios</button></div>`+UI.usuarios.map((u,i)=>`<div class="lrow usr-row${u.bloqueado?' usr-bloq':''}">
      <span class="nom"><b>${ICONO_TIPO[u.tipo]||''} ${esc(u.usuario)}</b> <span class="badge ${et[u.tipo]||''}">${esc(u.tipo==='almacen'?'almacén':u.tipo)}</span>${u.bloqueado?' <span class="badge b-r">bloqueado</span>':''}${con2.has(u.usuario)?' <span class="badge b-v">dos pasos</span>':''}<br>
        <small class="muted">${u.almacen?esc(u.almacen)+' · ':''}${u.tipo==='maestro'?'Todos los restaurantes':u.restaurantes.length?esc(u.restaurantes.join(', ')):u.tipo==='almacen'||u.tipo==='supervisor'?'sin restaurantes enlazados todavía':'—'}${resumenPermisos(u)?' · '+esc(resumenPermisos(u)):''}</small><br>
        <small class="muted">${u.ultimo_acceso?'Último acceso '+haceCuanto(u.ultimo_acceso):'Nunca ha entrado'}</small></span>
      ${con2.has(u.usuario)&&u.usuario!==UI.cuenta?`<button class="btn-link" data-u="${esc(u.usuario)}" onclick="quitarDosPasosDe(this.dataset.u)">Ha perdido el móvil</button>`:''}
      ${u.tipo==='maestro'?'':`<span class="usr-acc"><button class="btn-link" onclick="editarUsuario(${i})">Editar</button>
      <button class="btn-link" onclick="copiarUsuario(${i})">Crear otro igual</button>
      <button class="btn-link" data-u="${esc(u.usuario)}" onclick="cambiarClave(this.dataset.u)">Cambiar contraseña</button>
      <button class="btn-link" data-u="${esc(u.usuario)}" data-b="${u.bloqueado?1:0}" onclick="bloquearUsuario(this.dataset.u,this.dataset.b!=='1')">${u.bloqueado?'Desbloquear':'Bloquear'}</button>
      <button class="del" title="Borrar usuario" aria-label="Borrar usuario" data-u="${esc(u.usuario)}" onclick="borrarUsuario(this.dataset.u)"><svg class="ic"><use href="#i-trash"/></svg></button></span>`}
    </div>`).join('')||'<div class="lrow muted">Sin usuarios</div>';
}
async function crearUsuario(){
  const usuario=$('nu-usuario').value.trim(),clave=$('nu-clave').value,tipo=$('nu-tipo').value;
  const{restaurantes,permisos,almacen}=leerAccesos('nu');
  if(!usuario||!clave)return toast('Escribe usuario y contraseña',true);
  if(usuario.includes('@'))return toast('El usuario no lleva @ (es un nombre, no un email)',true);
  if(tipo==='restaurante'&&!restaurantes.length)return toast('Elige el restaurante',true);
  if(tipo==='almacen'&&!almacen)return toast('Elige o escribe el almacén',true);
  const{error}=await sb.rpc('admin_crear_usuario',{p_usuario:usuario,p_clave:clave,p_tipo:tipo,p_restaurantes:restaurantes,p_permisos:permisosPara(tipo,permisos),p_almacen:almacen});
  if(error)return toast(error.message,true);
  $('nu-usuario').value='';$('nu-clave').value='';cargarAdmin();
  await dialogo({html:`<b><svg class="ic"><use href="#i-check"/></svg> Usuario creado</b><br><br>Usuario: <b>${esc(usuario)}</b><br>Contraseña: <b>${esc(clave)}</b><br><br><span class="muted">Apúntala y dásela a quien vaya a usarlo: no se vuelve a mostrar.</span>`,botones:[{texto:'Entendido',valor:true,clase:'btn-azul'}]});
}
// Otro usuario con el mismo tipo, restaurantes, almacén y permisos
async function copiarUsuario(i){
  const u=UI.usuarios[i];if(!u)return;
  const v=await dialogo({html:`<b>Nuevo usuario como ${esc(u.usuario)}</b><p class="muted" style="margin-top:6px">${u.restaurantes.length?esc(u.restaurantes.join(', ')):'Sin restaurantes'}${u.almacen?' · '+esc(u.almacen):''}</p>
    <div class="cad-form"><label class="full">Usuario<input id="cu-usuario" autocapitalize="none" spellcheck="false" autocomplete="off"></label><label class="full">Contraseña (mínimo 10)<input id="cu-clave" autocomplete="new-password" value="${claveAleatoria()}"></label></div>`,
    botones:[{texto:'Cancelar',valor:null},{texto:'Crear usuario',valor:'ok',clase:'btn-azul'}]});
  if(!v)return;
  const usuario=$('cu-usuario').value.trim(),clave=$('cu-clave').value;
  if(!usuario||usuario.includes('@'))return toast('Escribe un nombre de usuario, sin @',true);
  const tipo=['almacen','supervisor'].includes(u.tipo)?u.tipo:'restaurante';
  const{error}=await sb.rpc('admin_crear_usuario',{p_usuario:usuario,p_clave:clave,p_tipo:tipo,p_restaurantes:tipo==='almacen'?[]:u.restaurante_ids,p_permisos:permisosPara(tipo,u.permisos||{}),p_almacen:u.almacen||null});
  if(error)return toast(error.message,true);
  cargarAdmin();
  await dialogo({html:`<b>${I('check')} Usuario creado</b><br><br>Usuario: <b>${esc(usuario)}</b><br>Contraseña: <b>${esc(clave)}</b><br><br><span class="muted">Apúntala y dásela a quien vaya a usarlo: no se vuelve a mostrar.</span>`,botones:[{texto:'Entendido',valor:true,clase:'btn-azul'}]});
}
async function editarUsuario(i){
  const u=UI.usuarios[i];if(!u)return;
  let tipo=['almacen','supervisor'].includes(u.tipo)?u.tipo:'restaurante';
  const pinta=()=>{const h=htmlAccesos('ed',tipo,u);return `<b>Editar ${esc(u.usuario)}</b>
    <div style="margin-top:12px"><select id="ed-tipo" style="width:100%"><option value="restaurante" ${tipo==='restaurante'?'selected':''}>Restaurante: hace pedidos</option><option value="almacen" ${tipo==='almacen'?'selected':''}>Almacén: prepara pedidos</option><option value="supervisor" ${tipo==='supervisor'?'selected':''}>Supervisor: managers y area managers</option></select></div>
    <div class="usr-rests" id="ed-rests">${h.rests}</div><div class="usr-rests" id="ed-perms">${h.perms}</div>`};
  const prom=dialogo({html:pinta(),botones:[{texto:'Cancelar',valor:false},{texto:'Guardar',valor:true,clase:'btn-azul'}]});
  $('ed-tipo').onchange=e=>{tipo=e.target.value;const h=htmlAccesos('ed',tipo,{});$('ed-rests').innerHTML=h.rests;$('ed-perms').innerHTML=h.perms};
  // Leer antes de que el diálogo se cierre
  let datos=null;$('dlg-botones').addEventListener('click',()=>{datos=leerAccesos('ed')},{capture:true,once:true});
  if(!await prom)return;
  if(!datos)return;
  if(tipo==='restaurante'&&!datos.restaurantes.length)return toast('Elige el restaurante',true);
  if(tipo==='almacen'&&!datos.almacen)return toast('Elige o escribe el almacén',true);
  if(u.tipo==='supervisor'&&tipo!=='supervisor'&&!await confirmar(`${u.usuario} dejará de ser supervisor y perderá sus restaurantes enlazados. ¿Seguir?`,'Cambiar tipo',true))return;
  const{error}=await sb.rpc('admin_editar_usuario',{p_usuario:u.usuario,p_tipo:tipo,p_restaurantes:datos.restaurantes,p_permisos:permisosPara(tipo,datos.permisos),p_almacen:datos.almacen});
  if(error)return toast(error.message,true);
  toast('<svg class="ic"><use href="#i-check"/></svg> '+u.usuario+' actualizado');cargarAdmin();
}
async function cambiarClave(usuario){
  const clave=await pedirClaveNueva(usuario);
  if(!clave)return;
  const{error}=await sb.rpc('admin_cambiar_clave',{p_usuario:usuario,p_clave:clave});
  if(error)return toast(error.message,true);
  await mostrarClaveNueva(usuario,clave);
}
async function bloquearUsuario(usuario,bloquear){
  if(bloquear&&!await confirmar('¿Bloquear a '+usuario+'? No podrá entrar hasta que lo desbloquees. No se borra nada; si ya tenía la app abierta, la sesión se cierra en menos de una hora.','Bloquear',true))return;
  const{error}=await sb.rpc('admin_bloquear_usuario',{p_usuario:usuario,p_bloquear:bloquear});
  if(error)return toast(error.message,true);
  toast(I('check')+' '+usuario+(bloquear?' bloqueado':' desbloqueado'));cargarUsuarios();
}
const ACC_ADMIN={crear:['Alta','b-v'],editar:['Permisos','b-az'],'contraseña':['Contraseña','b-am'],'quitar dos pasos':['Dos pasos quitado','b-am'],bloquear:['Bloqueado','b-r'],desbloquear:['Desbloqueado','b-v'],borrar:['Borrado','b-r'],borrar_historico:['Borrado del histórico','b-r'],importar_catalogo:['Excel importado','b-az']};
function textoAccesos(a){
  if(!a||!a.tipo)return 'sin acceso';
  const p=a.permisos?PERMISOS.filter(([k])=>a.permisos[k]).map(([,t])=>t.toLowerCase()).join(', '):'';
  return (a.tipo==='almacen'?'Almacén':'Restaurante')+': '+(a.restaurantes||[]).join(', ')+(p?' · '+p:'');
}
async function verRegistroAdmin(){
  const{data,error}=await sb.rpc('admin_registro_ver',{p_limite:200});
  if(error)return toast(error.message,true);
  const filas=(data||[]).map(r=>{const[t,c]=ACC_ADMIN[r.accion]||[r.accion,''];const d=r.detalle||{};
    const det=r.accion==='editar'?`<div class="vp-cambio"><s>${esc(textoAccesos(d.antes))}</s> → <b>${esc(textoAccesos(d.despues))}</b></div>`:(r.accion==='crear'||r.accion==='borrar')&&d.tipo?`<div class="vp-cambio">${esc(textoAccesos(d))}</div>`:r.accion==='importar_catalogo'?`<div class="vp-cambio">${esc((d.restaurantes||[]).join(', '))} · surtido: ${d.nuevos||0} entran, ${d.cambian||0} cambian, ${d.quitan||0} se quitan${d.inventario?` · inventario: ${d.inventario} cambios`:''} · artículos: ${d.articulos_nuevos||0} nuevos, ${d.articulos_cambian||0} cambian, ${d.articulos_baja||0} de baja</div>`:'';
    return `<div class="vp-fila"><b>${esc(r.usuario||'')} <span class="badge ${c}">${t}</span></b><span class="muted">${esc(new Date(r.at).toLocaleString('es-ES'))}${r.por?' · por '+esc(r.por):''}</span>${det}</div>`}).join('');
  dialogo({html:`<b>${I('clock')} Historial de usuarios</b><p class="muted" style="margin:6px 0 10px">Altas, cambios de permisos, contraseñas, bloqueos y bajas. Las contraseñas nunca se guardan.</p><div class="vp">${filas||'<p class="muted">Aún no hay cambios registrados.</p>'}</div>`,
    botones:[{texto:'Cerrar',valor:null,clase:'btn-azul'}]});
}
async function borrarUsuario(usuario){
  if(!await confirmar('¿Borrar el usuario '+usuario+' para siempre? No se puede deshacer. Si solo quieres que deje de entrar, usa «Bloquear», que se puede deshacer. Los restaurantes y sus datos no se borran.','Borrar para siempre',true))return;
  const{error}=await sb.rpc('admin_borrar_usuario',{p_usuario:usuario});
  if(error)return toast(error.message,true);
  toast('Usuario borrado');cargarAdmin();
}
async function entrarComoAdmin(id){
  let r=(UI.restaurantes||[]).find(x=>x.id===id);
  if(!r){const{data}=await sb.from('restaurantes').select('*').eq('id',id).maybeSingle();r=data;if(r)UI.restaurantes.push(r)}
  if(r)abrirRestaurante(r);
}
async function activarRest(id,activo){
  const r=UI.adminData.find(x=>x.id===id);
  if(!activo&&!await confirmar('¿Desactivar "'+r.nombre+'"? Su cuenta dejará de poder entrar hasta que lo reactives. No se borra ningún dato.'))return;
  const{error}=await sb.rpc('admin_activar',{p_restaurante:id,p_activo:activo});
  if(error)return toast(error.message,true);
  toast(activo?'<svg class="ic"><use href="#i-check"/></svg> Reactivado':'Desactivado');cargarAdmin();
}

// =====================================================================
//  Ajustes: puntos de venta, áreas y catálogo
// =====================================================================
const COLORES_ADMIN=Object.entries(COLORES).map(([k,v])=>({k,bg:v.bg}));
function renderAdmin(){
  if(!R)return;
  $('admin-pvs').innerHTML=DB.pvs.map(pv=>
    `<div class="lrow"><span class="nom"><svg class="ic"><use href="#i-store"/></svg> ${esc(pv.nombre)}</span><button class="del" onclick="borrarPV('${pv.id}')"><svg class="ic"><use href="#i-trash"/></svg></button></div>`
  ).join('')||'<div class="lrow"><span class="nom muted">Sin puntos de venta</span></div>';
  const opZonas=z=>DB.zonas.map(o=>`<option value="${o.id}" ${o.id===z?'selected':''}>${esc(o.nombre)}</option>`).join('');
  $('admin-zonas').innerHTML=DB.zonas.map(z=>{
    const secs=DB.areas.filter(a=>a.zona_id===z.id);
    return `<div class="card zona-card">
      <div class="zona-head"><b><svg class="ic"><use href="#i-pin"/></svg> ${esc(z.nombre)}</b><span class="muted">${DB.productos.filter(p=>mismaZona(p.zona,z.nombre)).length} productos</span><button class="del" title="Borrar zona" onclick="borrarZona('${z.id}')"><svg class="ic"><use href="#i-trash"/></svg></button></div>
      <div class="secc-list">${secs.map(a=>`<span class="secc">${esc(a.nombre)} <small>${DB.productos.filter(p=>mismaZona(p.zona,z.nombre)&&p.area===a.nombre).length}</small>
        <select title="Mover a otra zona" onchange="moverSeccion('${a.id}',this.value)">${opZonas(z.id)}</select>
        <button title="Borrar sección" onclick="borrarArea('${a.id}')">×</button></span>`).join('')||'<span class="muted">Sin secciones</span>'}</div>
      <div class="fmt-add-row"><input type="text" id="ns_${z.id}" placeholder="Nueva sección en ${esc(z.nombre)}" onkeydown="if(event.key==='Enter')agregarArea('${z.id}')"><button class="btn btn-azul btn-sm" onclick="agregarArea('${z.id}')">+</button></div>
    </div>`;
  }).join('')||'<div class="card card-pad muted">Sin zonas</div>';
  $('np-area').innerHTML=DB.areas.map(a=>`<option value="${a.id}">${esc(a.zona?a.zona+' › ':'')}${esc(a.nombre)}</option>`).join('');
  $('prod-count').textContent=DB.productos.length+' productos en el catálogo';
  const q=norm(UI.buscaAdmin);
  const lista=(q?DB.productos.filter(p=>norm(p.nombre).includes(q)||norm(p.area).includes(q)||norm(p.zona).includes(q)):DB.productos);
  const vis=lista.slice(0,200);
  $('admin-prods').innerHTML=vis.map(p=>{
    const fmts=getFormatos(p);
    const tags=fmts.map((f,i)=>`<span class="fmt-tag">${esc(f)}<button onclick="quitarFmt('${p.id}',${i})">×</button></span>`).join('');
    const colActual=normColor(p.color);
    const cpBtns=COLORES_ADMIN.map(c=>`<button class="cp-btn ${colActual===c.k?'sel':''}" style="background:${c.bg}" title="${c.k}" onclick="setColorProd('${p.id}','${c.k}')"></button>`).join('');
    return `<div class="lrow" style="flex-direction:column;align-items:flex-start;gap:6px;${colorStyle(colActual)}">
      <div style="display:flex;width:100%;align-items:center">
        ${p.foto_url?`<img class="pfoto" src="${esc(p.foto_url)}" loading="lazy" alt="" onclick="verFoto('${p.id}')">`:''}<span class="nom"><b>${esc(p.nombre)}</b>${p.uso==='mermas'?' <span class="badge b-am" title="Solo sale al anotar mermas, no en Nuevo pedido">solo mermas</span>':p.uso==='solo_pedidos'?' <span class="badge b-az" title="Solo sale en Pedidos, no al anotar mermas">solo pedidos</span>':''} <span class="muted">· ${esc(p.unidad)} · ${esc(p.zona?p.zona+' › ':'')}${esc(p.area)}</span>
          <span class="prod-extra">${p.codigo_barras?`<span>${I('scan')} ${esc(p.codigo_barras)}</span>`:''}${p.ubicacion?`<span>${I('pin')} ${esc(p.ubicacion)}</span>`:''}${p.sin_stock?`<span class="rojo">${I('box-off')} Sin stock</span>`:''}</span></span>
        <button class="del" title="Foto" onclick="elegirFoto('${p.id}')">${I('camera')}</button>
        <button class="del" title="Código y ubicación" onclick="editarDetalles('${p.id}')">${I('pencil')}</button>
        <button class="del" onclick="borrarProducto('${p.id}')"><svg class="ic"><use href="#i-trash"/></svg></button>
      </div>
      <div style="padding-left:2px">${tags}
        <div class="fmt-add-row">
          <input type="text" id="nf_${p.id}" placeholder="+ formato" onkeydown="if(event.key==='Enter')addFmt('${p.id}')">
          <button class="btn btn-azul btn-sm" onclick="addFmt('${p.id}')">+</button>
        </div>
      </div>
      <div class="color-picker">${cpBtns}
        <button class="cp-btn cp-none ${!colActual?'sel':''}" title="Sin color" onclick="setColorProd('${p.id}','')"><svg class="ic"><use href="#i-x"/></svg></button>
      </div>
    </div>`;
  }).join('')+(lista.length>vis.length?`<div class="lrow"><span class="nom muted">Se muestran 200 de ${lista.length}. Usa el buscador para encontrar el resto.</span></div>`:'')
   ||'<div class="lrow"><span class="nom muted">Catálogo vacío</span></div>';
}
async function setColorProd(prodId,color){
  const p=DB.productos.find(x=>x.id===prodId);if(!p)return;
  const{error}=await sb.from('productos').update({color:color||null}).eq('id',prodId);
  if(error)return toast('Error: '+error.message,true);
  p.color=color||null;renderAdmin();renderPedidoUI();
}
async function agregarPV(){
  const n=$('nuevo-pv').value.trim();if(!n)return;
  const{error}=await sb.from('puntos_venta').insert({restaurante_id:R.id,nombre:n});
  if(error)return toast('Error: '+error.message,true);
  $('nuevo-pv').value='';toast('Punto de venta añadido');cargarCatalogo();
}
async function borrarPV(id){
  if(!await confirmar('¿Desactivar este punto de venta?'))return;
  const{error}=await sb.from('puntos_venta').update({activo:false}).eq('id',id);
  if(error)return toast('Error: '+error.message,true);
  toast('Desactivado');cargarCatalogo();
}
async function agregarZona(){
  const n=$('nueva-zona').value.trim();if(!n)return;
  if(DB.zonas.some(z=>norm(z.nombre)===norm(n)))return toast('Esa zona ya existe',true);
  const{error}=await sb.from('zonas').insert({restaurante_id:R.id,nombre:n,orden:DB.zonas.length+1});
  if(error)return toast('Error: '+error.message,true);
  $('nueva-zona').value='';toast('Zona añadida');cargarCatalogo();
}
async function borrarZona(id){
  const z=DB.zonas.find(x=>x.id===id);if(!z)return;
  const prods=DB.productos.filter(p=>mismaZona(p.zona,z.nombre));
  if(!await confirmar(`¿Borrar la zona "${z.nombre}" y sus secciones?`+(prods.length?`\nSus ${prods.length} productos se desactivarán.`:'')))return;
  for(let i=0;i<prods.length;i+=200){
    const{error}=await sb.from('productos').update({activo:false}).in('id',prods.slice(i,i+200).map(p=>p.id));
    if(error)return toast('Error: '+error.message,true);
  }
  const{error}=await sb.from('zonas').delete().eq('id',id);
  if(error)return toast('Error: '+error.message,true);
  toast('Zona borrada');cargarCatalogo();
}
async function agregarArea(zonaId){
  const inp=$('ns_'+zonaId),n=inp.value.trim();if(!n)return;
  if(DB.areas.some(a=>a.zona_id===zonaId&&norm(a.nombre)===norm(n)))return toast('Esa sección ya existe en esta zona',true);
  const{error}=await sb.from('areas').insert({restaurante_id:R.id,zona_id:zonaId,nombre:n});
  if(error)return toast('Error: '+error.message,true);
  inp.value='';toast('Sección añadida');cargarCatalogo();
}
async function moverSeccion(areaId,zonaId){
  const a=DB.areas.find(x=>x.id===areaId),z=DB.zonas.find(x=>x.id===zonaId);if(!a||!z||a.zona_id===zonaId)return;
  if(DB.areas.some(x=>x.zona_id===zonaId&&x.nombre===a.nombre))return toast('Ya hay una sección "'+a.nombre+'" en '+z.nombre,true),renderAdmin();
  const e1=(await sb.from('areas').update({zona_id:zonaId}).eq('id',areaId)).error;
  if(e1)return toast('Error: '+e1.message,true);
  // Los productos de la sección pasan con ella
  const e2=(await sb.from('productos').update({zona:z.nombre}).eq('restaurante_id',R.id).eq('area',a.nombre).eq('zona',a.zona)).error;
  if(e2)return toast('Error: '+e2.message,true);
  toast(`"${a.nombre}" movida a ${z.nombre}`);cargarCatalogo();
}
async function borrarArea(id){
  const a=DB.areas.find(x=>x.id===id);if(!a)return;
  const prods=DB.productos.filter(p=>mismaZona(p.zona,a.zona)&&p.area===a.nombre);
  if(!await confirmar(`¿Borrar la sección "${a.nombre}" de ${a.zona}?`+(prods.length?`\nSus ${prods.length} productos se desactivarán.`:'')))return;
  for(let i=0;i<prods.length;i+=200){
    const{error}=await sb.from('productos').update({activo:false}).in('id',prods.slice(i,i+200).map(p=>p.id));
    if(error)return toast('Error: '+error.message,true);
  }
  const{error}=await sb.from('areas').delete().eq('id',id);
  if(error)return toast('Error: '+error.message,true);
  toast('Sección borrada');cargarCatalogo();
}
async function agregarProducto(){
  const n=$('np-nombre').value.trim(),u=$('np-unidad').value.trim()||'ud',a=DB.areas.find(x=>x.id===$('np-area').value);
  if(!n||!a)return toast('Completa nombre y sección',true);
  const{error}=await sb.from('productos').insert({restaurante_id:R.id,nombre:n,unidad:u,zona:a.zona||null,area:a.nombre,formatos:[u]});
  if(error)return toast('Error: '+error.message,true);
  $('np-nombre').value='';$('np-unidad').value='';toast('Producto añadido');cargarCatalogo();
}
async function borrarProducto(id){
  const{error}=await sb.from('productos').update({activo:false}).eq('id',id);
  if(error)return toast('Error: '+error.message,true);
  toast('Producto eliminado');cargarCatalogo();
}
async function addFmt(prodId){
  const inp=$('nf_'+prodId);const val=inp.value.trim();if(!val)return;
  const p=DB.productos.find(x=>x.id===prodId);if(!p)return;
  const fmts=[...getFormatos(p),val];
  const{error}=await sb.from('productos').update({formatos:fmts}).eq('id',prodId);
  if(error)return toast('Error: '+error.message,true);
  p.formatos=fmts;renderAdmin();toast('Formato añadido');
}
async function quitarFmt(prodId,idx){
  const p=DB.productos.find(x=>x.id===prodId);if(!p)return;
  const fmts=getFormatos(p).filter((_,i)=>i!==idx);
  const{error}=await sb.from('productos').update({formatos:fmts.length?fmts:null}).eq('id',prodId);
  if(error)return toast('Error: '+error.message,true);
  p.formatos=fmts;renderAdmin();
}
async function importarExcel(ev){
  const file=ev.target.files[0];if(!file||!R)return;ev.target.value='';
  try{
    if(typeof XLSX==='undefined')throw new Error('Cargando Excel… vuelve a intentarlo');
    const wb=XLSX.read(await file.arrayBuffer());
    if(esCatalogoOficial(wb))return importarCatalogoOficial(wb,R);
    // Excel antiguo de una sola hoja: solo añade o actualiza
    const filas=XLSX.utils.sheet_to_json(wb.Sheets[wb.SheetNames[0]],{defval:''});
    if(!filas.length)return toast('El Excel está vacío',true);
    const claves=Object.keys(filas[0]);
    const col=ops=>claves.find(k=>ops.includes(norm(k)));
    const cProd=col(['producto','nombre','articulo','descripcion','referencia']);
    const cUni=col(['unidad','ud','medida']);
    let cZona=col(['zona']);
    let cArea=col(['seccion','subzona','sub zona','area','departamento','categoria']);
    if(!cArea&&cZona){cArea=cZona;cZona=null}  // una sola columna: es la sección
    const cFmts=col(['formatos','formatos_disponibles','opciones','formato']);
    const cColor=col(['color','colour','color_fondo','fondo']);
    const cCod=col(['codigo','codigo de barras','codigo_barras','cod barras','ean','barcode','codigo ean']);
    const cUbi=col(['ubicacion','ubicacion almacen','pasillo','estanteria','hueco']);
    const cFoto=col(['foto','imagen','foto_url','url foto','url imagen']);
    if(!cProd)return toast('No encuentro la columna Producto/Nombre',true);
    if(!cArea)return toast('No encuentro la columna Sección/Área',true);
    // Zona de una sección: la que diga el Excel, la de una sección existente con ese nombre o, por nombre, Sala o Cocina
    // "Beercode Cocina" → "Cocina" (quita el nombre del restaurante delante)
    const limpiaZona=z=>{const r=norm(R.nombre);if(z&&norm(z).startsWith(r+' ')){const resto=z.trim().slice(R.nombre.trim().length).trim();return resto||z}return z};
    const zonaDe=(sec,zonaExcel)=>{
      if(zonaExcel)return limpiaZona(zonaExcel);
      const ex=DB.areas.find(a=>norm(a.nombre)===norm(sec));if(ex&&ex.zona)return ex.zona;
      const sala=DB.zonas.find(z=>norm(z.nombre)==='sala'),cocina=DB.zonas.find(z=>norm(z.nombre)==='cocina');
      if(/barra|sala|cafeter|menaje/i.test(sec)&&sala)return sala.nombre;
      return (cocina||DB.zonas[0]||{nombre:'Cocina'}).nombre;
    };
    const val=v=>{const s=String(v??'').trim();return s&&s!=='nan'?s:''};
    const nuevos=filas.filter(f=>val(f[cProd])).map(f=>{
      const unidad=(cUni&&val(f[cUni]))||'ud';
      let formatos=cFmts&&val(f[cFmts])?val(f[cFmts]).split(',').map(x=>x.trim()).filter(Boolean):null;
      if(!formatos||!formatos.length)formatos=[unidad];
      const area=val(f[cArea]),zona=zonaDe(area,cZona?val(f[cZona]):'');
      const o={restaurante_id:R.id,nombre:val(f[cProd]),unidad:formatos[0],zona,area,formatos,color:normColor(cColor?f[cColor]:'')||null};
      if(cCod&&val(f[cCod]))o.codigo_barras=val(f[cCod]).replace(/\.0$/,'');
      if(cUbi&&val(f[cUbi]))o.ubicacion=val(f[cUbi]);
      if(cFoto&&/^https?:\/\//.test(val(f[cFoto])))o.foto_url=val(f[cFoto]);
      return o;
    });
    toast('Importando '+nuevos.length+' productos…');
    // Crea las zonas y secciones que falten
    const zonasExcel=[...new Set(nuevos.map(n=>n.zona))].filter(z=>z&&!DB.zonas.some(x=>norm(x.nombre)===norm(z)));
    let zonasDB=[...DB.zonas];
    if(zonasExcel.length){
      const{data,error}=await sb.from('zonas').insert(zonasExcel.map((nombre,i)=>({restaurante_id:R.id,nombre,orden:zonasDB.length+i+1}))).select();
      if(error)throw error;zonasDB=zonasDB.concat(data);
    }
    const idZona=n=>zonasDB.find(z=>norm(z.nombre)===norm(n))?.id;
    nuevos.forEach(n=>{const z=zonasDB.find(x=>norm(x.nombre)===norm(n.zona));if(z)n.zona=z.nombre});
    const pares=[...new Map(nuevos.filter(n=>n.area).map(n=>[norm(n.zona)+'|'+norm(n.area),n])).values()];
    const faltan=pares.filter(n=>!DB.areas.some(a=>mismaZona(a.zona,n.zona)&&norm(a.nombre)===norm(n.area)));
    // Usa el nombre exacto de la sección si ya existía (mayúsculas, tildes)
    nuevos.forEach(n=>{const ex=DB.areas.find(a=>mismaZona(a.zona,n.zona)&&norm(a.nombre)===norm(n.area));if(ex)n.area=ex.nombre});
    // Modo añadir: lo que ya existe (misma zona, sección y nombre) se actualiza en vez de duplicarse
    let actualizados=0;
    {
      const clave=x=>norm(x.zona)+'|'+norm(x.area)+'|'+norm(x.nombre);
      const existentes=new Map(DB.productos.map(p=>[clave(p),p]));
      const nuevosDeVerdad=[];
      for(const n of nuevos){
        const ex=existentes.get(clave(n));
        if(!ex){nuevosDeVerdad.push(n);continue}
        const cambios={unidad:n.unidad,formatos:n.formatos,color:n.color??ex.color};
        ['codigo_barras','ubicacion','foto_url'].forEach(c=>{if(n[c])cambios[c]=n[c]});
        const{error}=await sb.from('productos').update(cambios).eq('id',ex.id);
        if(error)throw error;actualizados++;
      }
      nuevos.length=0;nuevos.push(...nuevosDeVerdad);
    }
    if(faltan.length){const{error}=await sb.from('areas').insert(faltan.map(n=>({restaurante_id:R.id,zona_id:idZona(n.zona),nombre:n.area})));if(error)throw error}
    for(let i=0;i<nuevos.length;i+=500){const{error}=await sb.from('productos').insert(nuevos.slice(i,i+500));if(error)throw error}
    toast(`<svg class="ic"><use href="#i-check"/></svg> ${nuevos.length} productos nuevos`+(actualizados?`, ${actualizados} ya existían (actualizados)`:'')+(zonasExcel.length?` (+${zonasExcel.length} zonas)`:'')+(faltan.length?` (+${faltan.length} secciones)`:''));
    cargarCatalogo();
  }catch(e){toast('Error al importar: '+(e.message||e),true)}
}

// ---------- Catálogo: fotos, código y ubicación ----------
function elegirFoto(pid){
  const p=DB.productos.find(x=>x.id===pid);if(!p)return;
  const inp=document.createElement('input');inp.type='file';inp.accept='image/*';
  if(p.foto_url){
    dialogo({html:`<img class="foto-grande" src="${esc(p.foto_url)}" alt=""><b>${esc(p.nombre)}</b>`,botones:[{texto:'Quitar foto',valor:'quitar',clase:'btn-rojo-b'},{texto:'Cambiar foto',valor:'cambiar',clase:'btn-azul'},{texto:'Cerrar',valor:null}]})
      .then(async v=>{if(v==='cambiar')inp.click();if(v==='quitar'){const{error}=await sb.from('productos').update({foto_url:null}).eq('id',pid);if(error)return toast(error.message,true);toast('Foto quitada');cargarCatalogo()}});
  }else inp.click();
  inp.onchange=async()=>{
    const f=inp.files[0];if(!f)return;
    try{
      toast('Subiendo foto…');
      const blob=await reducirImagen(f,640);
      const ruta=`${R.id}/${pid}-${Date.now()}.jpg`;
      const up=await sb.storage.from('productos').upload(ruta,blob,{contentType:'image/jpeg',upsert:true});
      if(up.error)throw up.error;
      const url=sb.storage.from('productos').getPublicUrl(ruta).data.publicUrl;
      const{error}=await sb.from('productos').update({foto_url:url}).eq('id',pid);
      if(error)throw error;
      toast('Foto guardada');cargarCatalogo();
    }catch(e){toast('No se pudo subir la foto: '+(e.message||e),true)}
  };
}
function reducirImagen(file,max){
  return new Promise((ok,ko)=>{
    const img=new Image();
    img.onload=()=>{
      const k=Math.min(1,max/Math.max(img.width,img.height));
      const c=document.createElement('canvas');c.width=Math.round(img.width*k);c.height=Math.round(img.height*k);
      const x=c.getContext('2d');x.fillStyle='#fff';x.fillRect(0,0,c.width,c.height);x.drawImage(img,0,0,c.width,c.height);
      c.toBlob(b=>b?ok(b):ko(new Error('No se pudo procesar la imagen')),'image/jpeg',0.82);
      URL.revokeObjectURL(img.src);
    };
    img.onerror=()=>ko(new Error('Imagen no válida'));
    img.src=URL.createObjectURL(file);
  });
}
async function editarDetalles(pid){
  const p=DB.productos.find(x=>x.id===pid);if(!p)return;
  const v=await dialogo({html:`<b>${esc(p.nombre)}</b>
    <label class="dlg-lbl">Código de barras<input id="dd-cod" class="dlg-campo" inputmode="numeric" value="${esc(p.codigo_barras||'')}" placeholder="EAN / código del producto"></label>
    <label class="dlg-lbl">Ubicación en el almacén<input id="dd-ubi" class="dlg-campo" value="${esc(p.ubicacion||'')}" placeholder="p. ej. Pasillo 3 · Estante B"></label>
    <label class="dlg-check"><input type="checkbox" id="dd-ss" ${p.sin_stock?'checked':''}> En la lista 86 (falta)</label>
    <p class="muted" style="font-size:12px">Se aplica también al mismo producto en los demás restaurantes que gestionas.</p>`,
    botones:[{texto:'Cancelar',valor:null},{texto:'Guardar',valor:'ok',clase:'btn-azul'}]});
  if(!v)return;
  cambiarProductoAlmacen(pid,{codigo_barras:$('dd-cod').value.trim(),ubicacion:$('dd-ubi').value.trim(),sin_stock:$('dd-ss').checked},'Guardado');
}
