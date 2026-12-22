// =====================================================================
//  Verificación en dos pasos (v29): además de la contraseña, un código de 6 números del móvil.
//  Para maestros y supervisores. La base no deja ver nada sin el código a quien la tiene activada (función yo()).
// =====================================================================
function puedeDosPasos(){return ['maestro','supervisor'].includes(tipoCuenta())&&!!sb?.auth?.mfa}
// ¿La cuenta la tiene activada y en esta sesión aún no se ha puesto el código?
async function faltaCodigo(){
  try{const r=await sb.auth.mfa.getAuthenticatorAssuranceLevel();return !!r.data&&r.data.nextLevel==='aal2'&&r.data.currentLevel!=='aal2'}catch(e){return false}
}
async function factorDosPasos(){
  const{data,error}=await sb.auth.mfa.listFactors();if(error)throw error;
  return (data?.totp||[]).find(f=>f.status==='verified')||null;
}
function soloNumeros(s){return String(s||'').replace(/\D/g,'')}
async function ponerCodigo(){
  const code=soloNumeros($('c-codigo').value);if(code.length!==6)return toast('El código tiene 6 números',true);
  await conBoton('b-codigo','Comprobando…',async()=>{
    try{
      const f=await factorDosPasos();if(!f)throw new Error('Vuelve a iniciar sesión');
      const{error}=await sb.auth.mfa.challengeAndVerify({factorId:f.id,code});if(error)throw error;
      $('c-codigo').value='';
      if(UI.recuperando)mostrarAuth('nueva');else await abrirMiRestaurante(UI.user);
    }catch(e){$('c-codigo').value='';toast(errorAuth(e),true)}
  });
}
async function hojaDosPasos(){
  let f;try{f=await factorDosPasos()}catch(e){return toast(errorAuth(e),true)}
  if(!f)return activarDosPasos();
  if(!await confirmar('La verificación en dos pasos está activada en tu cuenta.\n\n¿Quieres quitarla? Con la contraseña bastaría para entrar en todos tus restaurantes.','Quitarla',true))return;
  const{error}=await sb.auth.mfa.unenroll({factorId:f.id});if(error)return toast(errorAuth(error),true);
  try{await sb.auth.refreshSession()}catch(e){}
  toast('Verificación en dos pasos quitada');ofrecerDosPasos();
}
async function activarDosPasos(){
  let d;
  try{
    // Restos de un intento anterior a medias
    const l=await sb.auth.mfa.listFactors();if(l.error)throw l.error;
    for(const x of (l.data?.all||[]).filter(x=>x.status!=='verified'))await sb.auth.mfa.unenroll({factorId:x.id});
    const r=await sb.auth.mfa.enroll({factorType:'totp',issuer:'Wareorders',friendlyName:'Móvil'});if(r.error)throw r.error;d=r.data;
  }catch(e){return toast(errorAuth(e),true)}
  let msg='';
  for(;;){
    const qr=String(d.totp.qr_code||''),clave=String(d.totp.secret||'');
    const v=await dialogo({html:`<b>${I('shield')} Verificación en dos pasos</b><div class="dp">
      <ol><li>Instala una app de códigos en tu móvil: Google Authenticator, Microsoft Authenticator o Contraseñas del iPhone.</li>
      <li>Escanea este código con ella${/^otpauth:/.test(d.totp.uri||'')?`. Si estás en ese mismo móvil, <a href="${esc(d.totp.uri)}">ábrelo aquí</a>`:''}.</li>
      <li>Escribe abajo los 6 números que salen.</li></ol>
      ${qr.startsWith('data:image/')?`<img class="dp-qr" src="${esc(qr)}" alt="Código QR para la app de códigos">`:''}
      <p class="muted">¿No puedes escanearlo? Escribe esta clave en la app:<br><code class="dp-clave">${esc(clave.replace(/(.{4})/g,'$1 ').trim())}</code></p>
      ${msg?`<p class="rojo">${esc(msg)}</p>`:''}</div>`,input:'',botones:[{texto:'Ahora no',valor:null},{texto:'Activar',valor:'__input__',clase:'btn-azul'}]});
    if(v===null){try{await sb.auth.mfa.unenroll({factorId:d.id})}catch(e){}return}
    const code=soloNumeros(v);if(code.length!==6){msg='El código tiene 6 números.';continue}
    const{error}=await sb.auth.mfa.challengeAndVerify({factorId:d.id,code});
    if(error){msg=errorAuth(error);continue}
    break;
  }
  if($('lz-dos'))$('lz-dos').innerHTML='';
  await dialogo({html:`<b>${I('check')} Verificación en dos pasos activada</b><br><br>Desde ahora, al entrar se pide la contraseña y el código del móvil. En este dispositivo no se vuelve a pedir mientras no cierres sesión. Los demás dispositivos con tu cuenta tienen que volver a entrar.<br><br><span class="muted">Si pierdes el móvil, otro maestro te la puede quitar desde Administración → Usuarios.</span>`,botones:[{texto:'Entendido',valor:true,clase:'btn-azul'}]});
}
// Tarjeta en la pantalla de inicio de maestros y supervisores que no la tienen
async function ofrecerDosPasos(){
  const el=$('lz-dos');if(!el)return;el.innerHTML='';
  if(!puedeDosPasos()||!navigator.onLine||Date.now()-lsGet('dos_luego',0)<7*864e5)return;
  let f;try{f=await factorDosPasos()}catch(e){return}
  if(f||!$('lz-dos'))return;
  $('lz-dos').innerHTML=`<div class="lz-push">${I('shield')}<span><b>Protege tu cuenta</b><small>Tu cuenta abre varios restaurantes. Añade un código del móvil al entrar.</small></span>
    <span class="lz-push-b"><button class="btn btn-azul btn-sm" onclick="activarDosPasos()">Activar</button><button class="btn-link" onclick="lsSet('dos_luego',Date.now());$('lz-dos').innerHTML=''">Ahora no</button></span></div>`;
}
// Administración: alguien ha perdido el móvil
async function quitarDosPasosDe(usuario){
  if(!await confirmar(`¿Quitar la verificación en dos pasos de ${usuario}?\n\nHazlo solo si has hablado con esa persona: podrá entrar con su contraseña y se cierran sus sesiones abiertas.`,'Quitarla',true))return;
  const{error}=await sb.rpc('admin_quitar_dos_pasos',{p_usuario:usuario});if(error)return toast(error.message,true);
  toast('Verificación quitada. Que vuelva a activarla con su móvil nuevo.');cargarUsuarios();
}
