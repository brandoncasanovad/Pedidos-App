// =====================================================================
//  Alta de restaurantes (abierta, con aprobación del maestro), colores sacados del logo
//  y gestión de usuarios del restaurante por el supervisor.
//  Parte de index.html; comparte sus variables y funciones globales.
// =====================================================================

// ---------- Colores a partir del logo ----------
// Devuelve hasta 4 colores del logo que sirven de color principal (texto blanco legible encima).
function hexDe(r,g,b){return '#'+[r,g,b].map(v=>Math.max(0,Math.min(255,Math.round(v))).toString(16).padStart(2,'0')).join('').toUpperCase()}
function luminancia(hex){
  const c=[1,3,5].map(i=>parseInt(hex.slice(i,i+2),16)/255).map(v=>v<=0.03928?v/12.92:Math.pow((v+0.055)/1.055,2.4));
  return 0.2126*c[0]+0.7152*c[1]+0.0722*c[2];
}
function contrasteBlanco(hex){return 1.05/(luminancia(hex)+0.05)}
// Oscurece el color hasta que el texto blanco encima se lea bien (4,5:1)
function legibleConBlanco(hex){
  let r=parseInt(hex.slice(1,3),16),g=parseInt(hex.slice(3,5),16),b=parseInt(hex.slice(5,7),16),h=hexDe(r,g,b);
  for(let i=0;i<40&&contrasteBlanco(h)<4.5;i++){r*=0.93;g*=0.93;b*=0.93;h=hexDe(r,g,b)}
  return h;
}
function coloresDeImagen(img){
  const n=64,c=document.createElement('canvas'),s=Math.min(1,n/Math.max(img.width,img.height));
  c.width=Math.max(1,Math.round(img.width*s));c.height=Math.max(1,Math.round(img.height*s));
  const x=c.getContext('2d',{willReadFrequently:true});x.drawImage(img,0,0,c.width,c.height);
  const d=x.getImageData(0,0,c.width,c.height).data,cubos=new Map();
  for(let i=0;i<d.length;i+=4){
    const r=d[i],g=d[i+1],b=d[i+2],a=d[i+3];
    if(a<160)continue;                                   // transparente
    const mx=Math.max(r,g,b),mn=Math.min(r,g,b),sat=mx?(mx-mn)/mx:0;
    if(mx>235&&sat<0.12)continue;                        // casi blanco (fondo)
    const k=(r>>4)+'-'+(g>>4)+'-'+(b>>4);                // cubos de 16 tonos por canal
    const v=cubos.get(k)||{n:0,r:0,g:0,b:0,sat:0};v.n++;v.r+=r;v.g+=g;v.b+=b;v.sat+=sat;cubos.set(k,v);
  }
  const L=[...cubos.values()].map(v=>({n:v.n,hex:hexDe(v.r/v.n,v.g/v.n,v.b/v.n),sat:v.sat/v.n}))
    .sort((a,b)=>(b.n*(0.4+b.sat))-(a.n*(0.4+a.sat)));
  const out=[];
  for(const v of L){
    const h=legibleConBlanco(v.hex);
    // Que los colores propuestos se distingan entre sí
    if(out.every(o=>Math.abs(luminancia(o)-luminancia(h))>0.02||distColor(o,h)>60))out.push(h);
    if(out.length>=4)break;
  }
  return out;
}
function distColor(a,b){let s=0;for(const i of [1,3,5])s+=Math.pow(parseInt(a.slice(i,i+2),16)-parseInt(b.slice(i,i+2),16),2);return Math.sqrt(s)}
// Lee un archivo de imagen y lo deja pequeño (máx. 360×160) para guardarlo con el restaurante
function leerLogo(file){
  return new Promise((ok,mal)=>{
    if(!file||!/^image\//.test(file.type))return mal(new Error('Elige una imagen (PNG, JPG o WebP)'));
    const img=new Image();
    img.onload=()=>{
      const s=Math.min(1,360/img.width,160/img.height),c=document.createElement('canvas');
      c.width=Math.max(1,Math.round(img.width*s));c.height=Math.max(1,Math.round(img.height*s));
      c.getContext('2d').drawImage(img,0,0,c.width,c.height);
      let url=c.toDataURL('image/png');if(url.length>150000)url=c.toDataURL('image/webp',0.85);
      URL.revokeObjectURL(img.src);
      ok({url,colores:coloresDeImagen(img)});
    };
    img.onerror=()=>mal(new Error('No se pudo leer la imagen'));
    img.src=URL.createObjectURL(file);
  });
}

// ---------- Formulario público de alta ----------
const ALTA={logo:null,colores:[],color:'#185FA5'};
function pintarAlta(){
  const sw=[...ALTA.colores,...PALETA.filter(c=>!ALTA.colores.includes(c.toUpperCase())).slice(0,ALTA.colores.length?3:6)];
  $('alta-colores').innerHTML=sw.map((c,i)=>`<button type="button" class="alta-color ${c.toLowerCase()===ALTA.color.toLowerCase()?'sel':''}" style="background:${c}" aria-label="Color ${c}${i<ALTA.colores.length?' (de tu logo)':''}" onclick="ALTA.color='${c}';pintarAlta()"></button>`).join('')+
    `<label class="alta-color otro" title="Otro color"><input type="color" value="${ALTA.color}" onchange="ALTA.color=this.value.toUpperCase();pintarAlta()" aria-label="Otro color">${I('plus')}</label>`;
  $('alta-colores-txt').textContent=ALTA.colores.length?'Los primeros salen de tu logo. Elige el que quieras como color principal.':'Sube el logo y te propondremos colores sacados de él.';
  const nom=($('g-nombre').value||'').trim()||'Tu restaurante';
  $('alta-muestra').style.background=ALTA.color;
  $('alta-muestra').innerHTML=`${ALTA.logo?`<span class="alta-muestra-logo"><img src="${ALTA.logo}" alt=""></span>`:''}<b>${esc(nom)}</b><span class="alta-muestra-btn">Nuevo pedido</span>`;
  $('alta-logo-prev').innerHTML=ALTA.logo?`<img src="${ALTA.logo}" alt="Logo">`:I('image');
}
async function altaLogo(ev){
  const f=ev.target.files[0];ev.target.value='';if(!f)return;
  try{const r=await leerLogo(f);ALTA.logo=r.url;ALTA.colores=r.colores;if(r.colores[0])ALTA.color=r.colores[0];pintarAlta()}
  catch(e){toast(e.message,true)}
}
async function registrar(){
  const nombre=$('g-nombre').value.trim(),correo=$('g-email').value.trim(),p1=$('g-pass').value,p2=$('g-pass2').value;
  if(!nombre||!correo||!p1)return toast('Completa nombre, correo y contraseña',true);
  if(p1.length<8)return toast('La contraseña debe tener al menos 8 caracteres',true);
  if(p1!==p2)return toast('Las contraseñas no coinciden',true);
  await conBoton('b-registro','Enviando…',async()=>{
    const{error}=await sb.rpc('alta_solicitar',{p_nombre:nombre,p_correo:correo,p_clave:p1,p_logo:ALTA.logo,p_color:ALTA.color});
    if(error)return toast(error.message,true);
    $('g-pass').value='';$('g-pass2').value='';$('l-email').value=correo;
    aviso('Solicitud enviada',`Hemos recibido el alta de ${nombre}. Cuando el administrador la apruebe podrás entrar con ${correo} y tu contraseña. Si entras antes, te diremos cómo va.`);
  });
}
// Tras un inicio de sesión fallido con correo: ¿es una alta pendiente o rechazada?
async function avisoAltaPendiente(email,clave){
  if(!email.includes('@')||email.endsWith('@'+DOMINIO_USUARIOS))return false;
  const{data}=await sb.rpc('alta_estado',{p_correo:email,p_clave:clave});
  if(!data)return false;
  if(data.estado==='pendiente')aviso('Alta pendiente de aprobar',`La solicitud de ${data.nombre} todavía no está aprobada. En cuanto el administrador la apruebe podrás entrar con este correo y esta contraseña.`);
  else aviso('Alta no aprobada',`La solicitud de ${data.nombre} no se ha aprobado${data.motivo?': '+data.motivo:''}. Si crees que es un error, habla con el administrador.`);
  return true;
}

// ---------- Administración: solicitudes de alta ----------
async function cargarAltasAdmin(){
  const c=$('altas-lista');if(!c||!UI.rol?.superadmin)return;
  const{data,error}=await sb.rpc('admin_altas');
  if(error){c.innerHTML='';return}
  UI.altas=data||[];
  const pend=UI.altas.filter(a=>a.estado==='pendiente');
  $('altas-titulo').innerHTML=`${I('store')} Solicitudes de alta${pend.length?` <span class="dot">${pend.length}</span>`:''}`;
  c.innerHTML=UI.altas.map((a,i)=>`<div class="lrow alta-fila">
      <span class="alta-logo" style="background:${esc(a.color||'#185FA5')}">${a.logo?`<img src="${esc(a.logo)}" alt="">`:esc((a.nombre||'?').slice(0,1))}</span>
      <span class="nom"><b>${esc(a.nombre)}</b> ${a.estado==='pendiente'?'<span class="badge b-am">Pendiente</span>':a.estado==='aprobada'?'<span class="badge b-v">Aprobada</span>':'<span class="badge b-r">Rechazada</span>'}<br>
        <small class="muted">${esc(a.correo)} · ${fechaES(a.creado)}${a.resuelto_por?' · '+(a.estado==='aprobada'?'aprobada':'rechazada')+' por '+esc(a.resuelto_por):''}${a.motivo?' · '+esc(a.motivo):''}</small></span>
      ${a.estado==='pendiente'?`<span class="usr-acc"><button class="btn btn-borde btn-sm" onclick="resolverAlta(${i},false)">Rechazar</button><button class="btn btn-verde btn-sm" onclick="resolverAlta(${i},true)">${I('check')} Aprobar</button></span>`:''}
    </div>`).join('')||'<div class="lrow muted">No hay solicitudes de alta.</div>';
}
async function resolverAlta(i,aprobar){
  const a=(UI.altas||[])[i];if(!a)return;
  let motivo=null;
  if(aprobar){if(!await confirmar(`¿Aprobar el alta de ${a.nombre}? Se crea el restaurante y su cuenta (${a.correo}) con todos los permisos.`,'Aprobar'))return}
  else{motivo=await pedirTexto(`¿Por qué no se aprueba ${a.nombre}? (lo verá al intentar entrar; opcional)`,'');if(motivo===null)return}
  const{error}=await sb.rpc('admin_alta_resolver',{p_id:a.id,p_aprobar:aprobar,p_motivo:motivo||null});
  if(error)return toast(error.message,true);
  toast(aprobar?I('check')+' '+a.nombre+' dado de alta':'Solicitud rechazada');
  if(aprobar){const r=await sb.from('restaurantes').select('*').order('nombre');if(r.data)UI.restaurantes=r.data}
  cargarAdmin();
}

// ---------- Supervisor: usuarios de su restaurante (en Ajustes) ----------
async function pintarUsuariosSup(){
  const c=$('ajustes-usuarios');if(!c)return;
  if(tipoCuenta()!=='supervisor'||!R){c.style.display='none';return}
  c.style.display='block';
  const{data,error}=await sb.rpc('sup_usuarios',{p_restaurante:R.id});
  if(error){$('sup-lista').innerHTML=`<div class="lrow muted">${esc(error.message)}</div>`;return}
  UI.supUsuarios=data||[];
  $('sup-titulo').innerHTML=`${I('users')} Usuarios de ${esc(R.nombre)}`;
  $('sup-permisos').innerHTML='<span class="muted">Permisos:</span>'+PERMISOS.map(([k,t])=>`<label class="usr-rest"><input type="checkbox" name="sup-p" value="${k}" ${k==='pedidos'?'checked':''}> ${t}</label>`).join('');
  $('sup-lista').innerHTML=UI.supUsuarios.map((u,i)=>`<div class="lrow usr-row${u.bloqueado?' usr-bloq':''}">
      <span class="nom"><b>${I('user')} ${esc(u.usuario)}</b>${u.bloqueado?' <span class="badge b-r">bloqueado</span>':''}<br>
        <small class="muted">${esc(PERMISOS.filter(([k])=>(u.permisos||{})[k]).map(([,t])=>t.toLowerCase()).join(', ')||'sin permisos')}</small><br>
        <small class="muted">${u.ultimo_acceso?'Último acceso '+haceCuanto(u.ultimo_acceso):'Nunca ha entrado'}</small></span>
      <span class="usr-acc"><button class="btn-link" onclick="supEditar(${i})">Permisos</button>
        <button class="btn-link" onclick="supClave(${i})">Contraseña</button>
        <button class="btn-link" onclick="supBloquear(${i})">${u.bloqueado?'Desbloquear':'Bloquear'}</button></span></div>`).join('')
    ||'<div class="lrow muted">Este restaurante aún no tiene usuarios.</div>';
}
async function supCrear(){
  const usuario=$('sup-usuario').value.trim(),clave=$('sup-clave').value;
  if(!usuario||!clave)return toast('Escribe usuario y contraseña',true);
  if(usuario.includes('@'))return toast('El usuario no lleva @ (es un nombre, no un email)',true);
  const permisos=Object.fromEntries(PERMISOS.map(([k])=>[k,!!document.querySelector(`input[name="sup-p"][value="${k}"]:checked`)]));
  const{error}=await sb.rpc('sup_crear_usuario',{p_restaurante:R.id,p_usuario:usuario,p_clave:clave,p_permisos:permisos});
  if(error)return toast(error.message,true);
  $('sup-usuario').value='';$('sup-clave').value='';pintarUsuariosSup();
  await dialogo({html:`<b>${I('check')} Usuario creado</b><br><br>Usuario: <b>${esc(usuario)}</b><br>Contraseña: <b>${esc(clave)}</b><br><br><span class="muted">Apúntala y dásela a quien vaya a usarlo: no se vuelve a mostrar.</span>`,botones:[{texto:'Entendido',valor:true,clase:'btn-azul'}]});
}
async function supEditar(i){
  const u=UI.supUsuarios[i];if(!u)return;const p=u.permisos||{};
  const prom=dialogo({html:`<b>Permisos de ${esc(u.usuario)}</b><div class="usr-rests" style="margin-top:12px">${PERMISOS.map(([k,t])=>`<label class="usr-rest"><input type="checkbox" name="sed-p" value="${k}" ${p[k]?'checked':''}> ${t}</label>`).join('')}</div>`,
    botones:[{texto:'Cancelar',valor:false},{texto:'Guardar',valor:true,clase:'btn-azul'}]});
  let datos=null;$('dlg-botones').addEventListener('click',()=>{datos=Object.fromEntries(PERMISOS.map(([k])=>[k,!!document.querySelector(`input[name="sed-p"][value="${k}"]:checked`)]))},{capture:true,once:true});
  if(!await prom||!datos)return;
  const{error}=await sb.rpc('sup_editar_permisos',{p_usuario:u.usuario,p_permisos:datos});
  if(error)return toast(error.message,true);
  toast(I('check')+' Permisos de '+u.usuario+' guardados');pintarUsuariosSup();
}
async function supClave(i){
  const u=UI.supUsuarios[i];if(!u)return;
  const clave=await pedirTexto(`Nueva contraseña para ${u.usuario} (mínimo 6 caracteres)`,claveAleatoria());
  if(!clave)return;
  const{error}=await sb.rpc('sup_cambiar_clave',{p_usuario:u.usuario,p_clave:clave});
  if(error)return toast(error.message,true);
  await dialogo({html:`<b>${I('check')} Contraseña cambiada</b><br><br>Usuario: <b>${esc(u.usuario)}</b><br>Contraseña nueva: <b>${esc(clave)}</b>`,botones:[{texto:'Entendido',valor:true,clase:'btn-azul'}]});
}
async function supBloquear(i){
  const u=UI.supUsuarios[i];if(!u)return;
  if(!u.bloqueado&&!await confirmar(`¿Bloquear a ${u.usuario}? No podrá entrar hasta que lo desbloquees. Su sesión abierta caduca en menos de una hora.`,'Bloquear',true))return;
  const{error}=await sb.rpc('sup_bloquear',{p_usuario:u.usuario,p_bloquear:!u.bloqueado});
  if(error)return toast(error.message,true);
  toast(u.bloqueado?u.usuario+' desbloqueado':u.usuario+' bloqueado');pintarUsuariosSup();
}
