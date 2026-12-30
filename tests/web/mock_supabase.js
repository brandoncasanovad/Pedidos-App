// Supabase simulado en memoria para probar la web sin conexión (sustituye a vendor/supabase.js).
// Datos genéricos de prueba. window.__ROL simula otro tipo de cuenta; window.__rpc guarda las llamadas.
(function(){
const U={id:'u1',email:'maestro@ejemplo.test',user_metadata:{}};
const ahora=Date.now(),hace=ms=>new Date(ahora-ms).toISOString();
const A=(id,nombre,extra={})=>({id,nombre,unidad:'ud',formatos:[],activo:true,...extra});
const articulos=[A('a1','Limones',{id_sap:'100200',unidad:'kg',formatos:[{nombre:'Caja',factor:10},{nombre:'kg',factor:1}]}),
  A('a2','Tónica 200 ml',{id_sap:'555',codigo:'TON200',codigo_barras:'8412345',formatos:[{nombre:'Caja',factor:24}]}),
  A('a3','Ginebra',{id_sap:'300',unidad:'botella'}),A('a4','Servilletas')];
const T={restaurantes:window.__SINREST?[]:[{id:'r1',nombre:'Bar Uno',color:'#c2410c',modulos:{},centro_sap:'C100'},{id:'r2',nombre:'Bar Dos',color:'#15803d',modulos:{}}],
 zonas:[{id:'z1',restaurante_id:'r1',nombre:'SALA',orden:1},{id:'z2',restaurante_id:'r1',nombre:'COCINA',orden:2}],areas:[],puntos_venta:[],
 productos:[{id:'p1',restaurante_id:'r1',nombre:'Limones',articulo_id:'a1',activo:true,zona:'SALA',area:'Fruta'},{id:'p2',restaurante_id:'r1',nombre:'Tónica 200 ml',articulo_id:'a2',activo:true,zona:'SALA',area:'Refrescos'},{id:'p3',restaurante_id:'r1',nombre:'Ginebra',articulo_id:'a3',activo:true,zona:'SALA',area:'Destilados'},{id:'p4',restaurante_id:'r1',nombre:'Servilletas',articulo_id:'a4',activo:true,zona:'COCINA',area:'Limpieza'},
   {id:'p5',restaurante_id:'r2',nombre:'Limones',articulo_id:'a1',activo:true,zona:'COCINA',area:'Fruta'},{id:'p6',restaurante_id:'r2',nombre:'Tónica 200 ml',articulo_id:'a2',activo:true,zona:'SALA',area:'Bebidas'}],
 traspasos:[],traspaso_lineas:[],
 pedidos:window.__PED||[{id:'p1',restaurante_id:'r1',estado:'pendiente',creado:hace(0),origen:'SALA',items:[{nombre:'Cerveza',cantidad:2}]}],
 albaranes:[],caducidades:[],plantillas:[],articulos,
 faltantes:[{id:'f1',restaurante_id:'r1',nombre:'Limones',zona:'SALA',origen:'albaran',albaran_numero:'ALB-1004',creado:hace(36e5),creado_por:'almacen1',estado:'pedido'}],
 ubicaciones:[{id:'u-barra',restaurante_id:'r1',nombre:'Barra',orden:1,activo:true,del_almacen:false},{id:'u-alm',restaurante_id:'r1',nombre:'Almacén',orden:2,activo:true,del_almacen:false}],
 ubicacion_articulos:[{ubicacion_id:'u-barra',articulo_id:'a1',area:'Fruta',orden:1},{ubicacion_id:'u-barra',articulo_id:'a2',area:'Refrescos',orden:2},{ubicacion_id:'u-barra',articulo_id:'a3',area:'Destilados',orden:3}],
 inventarios:[{id:'i-old',restaurante_id:'r1',ubicacion_id:'u-barra',ubicacion_nombre:'Barra',fecha:'2026-11-30',tipo:'completo',estado:'cerrado',creado:hace(12*864e5),creado_por:'barra1',cerrado_at:hace(12*864e5),cerrado_por:'barra1'}],
 inventario_lineas:[{id:'l-old1',inventario_id:'i-old',articulo_id:'a1',nombre:'Limones',area:'Fruta',cantidad:2,formato:'Caja',factor:10},{id:'l-old2',inventario_id:'i-old',articulo_id:'a2',nombre:'Tónica 200 ml',area:'Refrescos',cantidad:3,formato:'Caja',factor:24}],
 mermas:[{id:'m1',restaurante_id:'r1',articulo_id:'a3',nombre:'Ginebra',id_sap:'300',cantidad:1,formato:'botella',unidad:'botella',motivo:'02',zona:'SALA',persona:'Persona B',fecha:hace(2*36e5),creado_por:'barra1',jornada_id:'j1'}],
 mermas_aportes:[{id:'ap0',merma_id:'m1',restaurante_id:'r1',cantidad:1,persona:'Persona B',fecha:hace(2*36e5)}],
 mermas_jornadas:[{id:'j1',restaurante_id:'r1',fecha:new Date().toISOString().slice(0,10),estado:'abierta',abierta_at:hace(3*36e5)}],
 mermas_motivos:['Robo','Rotura','Caducidad','Degustación','Siniestros','Regalo','Merma','Desperdicio','Corrección Merma','Consumo aceite','Consumibles mesa','Traspaso ECI (-)'].map((d,i)=>({codigo:String(i+1).padStart(2,'0'),descripcion:d}))};
window.__T=T;
// El id de cada fila es el del artículo, salvo que se ponga otro (mismo artículo en dos áreas)
T.ubicacion_articulos.forEach(x=>{x.id=x.id||x.articulo_id;x.articulos=articulos.find(a=>a.id===x.articulo_id)});
function q(t){const f=[];const b={select(){return b},order(){return b},limit(){return b},range(){return b},
 eq(c,v){f.push(r=>r[c]===v);return b},in(c,v){f.push(r=>v.includes(r[c]));return b},is(c,v){f.push(r=>(r[c]??null)===v);return b},
 neq(){return b},...Object.fromEntries(Object.entries({gte:(a,z)=>a>=z,lte:(a,z)=>a<=z,lt:(a,z)=>a<z,gt:(a,z)=>a>z}).map(([k,c])=>[k,(col,v)=>{if(/^(bitacora_|caducidades|faltantes)/.test(t))f.push(r=>c(r[col],v));return b}])),not(){return b},or(){return b},ilike(){return b},
 maybeSingle(){b._one=1;return b},single(){b._one=1;return b},
 insert(x){(Array.isArray(x)?x:[x]).forEach(r=>(T[t]=T[t]||[]).push({id:'n'+Math.random(),activo:true,creado:new Date().toISOString(),...(t==='bitacora_tareas'?{quitada:false}:{}),...r}));return b},update(x){b._upd=x;return b},upsert(){return b},delete(){b._del=1;return b},
 then(res,rej){let d=(T[t]||[]).filter(r=>f.every(x=>x(r)));if(b._upd)d.forEach(r=>Object.assign(r,b._upd));if(b._del)T[t]=T[t].filter(r=>!d.includes(r));
  return Promise.resolve({data:b._one?d[0]||null:d,error:null,count:d.length}).then(res,rej)}};return b}
T.personas=window.__PERS||[];
const RPC={
 mi_rol:()=>window.__ROL||{superadmin:true,accesos:[]},
 productos_almacen:()=>[],
 mis_pedidos:()=>window.__MIS||[],
 enlace_codigo:()=>'K7QM-4XPA',
 enlace_regenerar:()=>'B3RT-9WZC',
 enlaces_ver:()=>window.__ENL||{entrantes:[],mios:[]},
 enlace_solicitar:a=>/K7QM-?4XPA/i.test(a.p_codigo)?{id:'e9',restaurante:'Bar Uno',estado:'pendiente',repetido:false}:{error:'Ese código no corresponde a ningún restaurante'},
 enlace_responder:()=>null, enlace_quitar:()=>null,
 alta_solicitar:a=>{window.__ALTA=a;return {id:'al1',estado:'pendiente'}},
 alta_estado:()=>window.__ALTAEST||null,
 admin_altas:()=>[{id:'al1',nombre:'Bar Nuevo',correo:'nuevo@ejemplo.test',logo:null,color:'#7A3E9D',estado:'pendiente',creado:new Date().toISOString()}],
 admin_alta_resolver:()=>'r9',
 sup_usuarios:()=>[{usuario:'barra1',permisos:{pedidos:true,mermas:true},ultimo_acceso:null,bloqueado:false}],
 sup_crear_usuario:()=>null, sup_editar_permisos:()=>null, sup_cambiar_clave:()=>null, sup_bloquear:()=>null,
 admin_almacenes:()=>[{id:'al1',nombre:'Almacén Central',usuarios:['almacen1'],restaurantes:['Bar Uno','Bar Dos']}],
 inventario_abrir:a=>{const u=T.ubicaciones.find(x=>x.id===a.p_ubicacion),ab=T.inventarios.filter(x=>x.ubicacion_id===u.id&&['abierto','revision'].includes(x.estado)),ya=ab.find(x=>!x.areas||(a.p_areas&&a.p_areas.every(z=>x.areas.includes(z))));if(ya)return ya.id;if(ab.some(x=>!a.p_areas||x.areas.some(z=>a.p_areas.includes(z))))throw new Error('ya se está contando');const i={id:'i-'+Math.random(),restaurante_id:u.restaurante_id,ubicacion_id:u.id,ubicacion_nombre:u.nombre,fecha:new Date().toISOString().slice(0,10),tipo:a.p_tipo,areas:a.p_areas,estado:'abierto',creado:new Date().toISOString(),creado_por:'maestro'};T.inventarios.push(i);return i.id},
 inventario_contar:a=>{T.inventario_lineas=T.inventario_lineas.filter(l=>!(l.inventario_id===a.p_inventario&&l.articulo_id===a.p_articulo&&l.area===a.p_area));
   if(a.p_cantidad!==null||a.p_sin_stock){const ar=articulos.find(x=>x.id===a.p_articulo),ua=T.ubicacion_articulos.find(x=>x.articulo_id===a.p_articulo);
   T.inventario_lineas.push({id:'l'+Math.random(),inventario_id:a.p_inventario,articulo_id:a.p_articulo,nombre:ar.nombre,id_sap:ar.id_sap,area:a.p_area||(ua&&ua.area),cantidad:a.p_cantidad||0,formato:a.p_formato,factor:a.p_factor,sin_stock:a.p_sin_stock})}},
 inventario_anadir_areas:a=>{const i=T.inventarios.find(x=>x.id===a.p_inventario);i.areas=[...new Set([...i.areas,...a.p_areas])]},
 bitacora_locales_ver:()=>{const r=RPC.mi_rol(),L=[...T.restaurantes.map(x=>({id:x.id,nombre:x.nombre,tipo:'restaurante'})),{id:'al1',nombre:'Almacén Central',tipo:'almacen'}];
   if(r.superadmin)return L.map(l=>({...l,gestion:true}));if(r.tipo==='almacen')return L.filter(l=>l.tipo==='almacen').map(l=>({...l,gestion:false}));
   return L.filter(l=>r.accesos.some(a=>a.restaurante_id===l.id)).map(l=>({...l,gestion:!!(r.accesos.find(a=>a.restaurante_id===l.id).permisos||{}).bitacora_gestion}))},
 bitacora_dia:a=>{const h=new Date(Date.now()-5*36e5).toISOString().slice(0,10),f=a.p_fecha||h,B=k=>(T['bitacora_'+k]=T['bitacora_'+k]||[]).filter(x=>x.restaurante_id===a.p_restaurante);
   B('plantillas').filter(p=>p.activo!==false&&!T.bitacora_tareas?.some(t=>t.plantilla_id===p.id&&t.fecha===h)).forEach(p=>(T.bitacora_tareas=T.bitacora_tareas||[]).push({id:'bt'+Math.random(),restaurante_id:p.restaurante_id,fecha:h,turno:p.turno,texto:p.texto,plantilla_id:p.id,quitada:false}));
   const t=B('tareas').filter(x=>!x.quitada),n=B('notas'),r=B('relevos'),u=r[r.length-1];
   return {fecha:f,hoy:h,tareas:t.filter(x=>x.fecha===f),sin_hacer:t.filter(x=>x.fecha<h&&!x.hecha_at),notas:n.filter(x=>x.fecha===f),averias:n.filter(x=>x.tipo==='averia'&&!x.resuelta_at),eventos:B('eventos').filter(x=>x.fecha===f),relevos:r.filter(x=>x.fecha===f),
     pendiente:u&&!u.leido_at?{...u,notas:n.filter(x=>x.fecha===u.fecha&&x.turno===u.turno),sin_hacer:t.filter(x=>x.fecha===u.fecha&&x.turno===u.turno&&!x.hecha_at).map(x=>x.texto)}:null}},
 bitacora_marcar:a=>{const x=T[a.p_tipo==='tarea'?'bitacora_tareas':'bitacora_eventos'].find(y=>y.id===a.p_id);x.hecha_at=a.p_hecha?new Date().toISOString():null;x.hecha_por=a.p_hecha?(a.p_persona||'maestro'):null;return {hecha_at:x.hecha_at,hecha_por:x.hecha_por}},
 bitacora_averia:a=>{const x=T.bitacora_notas.find(y=>y.id===a.p_id);if(a.p_resuelta){x.resuelta_at=new Date().toISOString();x.resuelta_por=a.p_persona||'maestro';x.resuelta_nota=a.p_nota}else x.cita=a.p_cita},
 bitacora_leer:a=>{const x=T.bitacora_relevos.find(y=>y.id===a.p_relevo);x.leido_at=new Date().toISOString();x.leido_por=a.p_persona||'maestro'},
 bitacora_cerrar_turno:a=>{(T.bitacora_relevos=T.bitacora_relevos||[]).push({id:'br'+Math.random(),restaurante_id:a.p_restaurante,fecha:a.p_fecha,turno:a.p_turno,nota:a.p_nota,cerrado_at:new Date().toISOString(),cerrado_por:a.p_persona||'maestro'});return {sin_hacer:0}},
 sap_marcar:a=>{const x=T[{merma:'mermas_jornadas',inventario:'inventarios',traspaso:'traspasos',albaran:'albaranes'}[a.p_tipo]].find(y=>y.id===a.p_id);x.sap_at=a.p_cargado?new Date().toISOString():null;x.sap_por=a.p_cargado?(a.p_persona||'maestro'):null;return {sap_at:x.sap_at,sap_por:x.sap_por}},
 inventario_estado:a=>{const i=T.inventarios.find(x=>x.id===a.p_inventario);i.estado=a.p_estado;if(a.p_estado==='cerrado'){i.cerrado_at=new Date().toISOString();i.cerrado_por='maestro'}},
 merma_registrar:a=>{const p=a.p;if((T.mermas_aportes||[]).some(x=>x.cliente_id&&x.cliente_id===p.cliente_id))return {repetido:true};
   let j=T.mermas_jornadas.find(x=>x.estado==='abierta'&&!!x.del_almacen===!!p.almacen&&(!p.almacen||x.restaurante_id===p.restaurante_id));if(!j){j={id:'j'+Math.random(),restaurante_id:p.restaurante_id,fecha:new Date().toISOString().slice(0,10),estado:'abierta',del_almacen:!!p.almacen};T.mermas_jornadas.push(j)}
   const ar=articulos.find(x=>x.id===p.articulo_id)||{};
   let m=T.mermas.find(x=>!x.anulada_at&&x.jornada_id===j.id&&(x.zona||'')===(p.zona||'')&&x.articulo_id===p.articulo_id&&x.motivo===p.motivo&&String(x.formato).toLowerCase()===String(p.formato).toLowerCase());
   if(m)m.cantidad+=p.cantidad;else{m={id:'m'+Math.random(),restaurante_id:p.restaurante_id,articulo_id:p.articulo_id,nombre:ar.nombre||p.nombre,id_sap:ar.id_sap,cantidad:p.cantidad,formato:p.formato,factor:p.factor,motivo:p.motivo,zona:p.zona,area:p.area,persona:p.persona,jornada_id:j.id,fecha:new Date().toISOString(),creado_por:'maestro'};T.mermas.unshift(m)}
   (T.mermas_aportes=T.mermas_aportes||[]).push({id:'ap'+Math.random(),merma_id:m.id,restaurante_id:p.restaurante_id,cantidad:p.cantidad,persona:p.persona,cliente_id:p.cliente_id,fecha:new Date().toISOString(),nota:p.nota,creado_por:'maestro'});
   return {id:m.id,cantidad:m.cantidad,sumado:m.cantidad>p.cantidad}},
 aporte_quitar:a=>{const x=T.mermas_aportes.find(y=>y.id===a.p_aporte);x.anulado_at=new Date().toISOString();const m=T.mermas.find(y=>y.id===x.merma_id);m.cantidad-=x.cantidad;if(m.cantidad<=0)m.anulada_at=x.anulado_at;return {id:m.id,cantidad:m.cantidad,anulada:!!m.anulada_at}},
 jornada_actual:a=>{const J=T.mermas_jornadas.filter(x=>!!x.del_almacen===!!a.p_almacen&&(!a.p_almacen||x.restaurante_id===a.p_restaurante));return J.find(x=>x.estado==='abierta')||J[J.length-1]||null},
 almacen_ubicacion:a=>{let u=T.ubicaciones.find(x=>x.restaurante_id===a.p_restaurante&&x.del_almacen);
   if(!u){u={id:'u-alm-'+a.p_restaurante,restaurante_id:a.p_restaurante,nombre:'Almacén Central (almacén)',del_almacen:true,activo:true,orden:999};T.ubicaciones.push(u)}
   T.ubicacion_articulos=T.ubicacion_articulos.filter(x=>x.ubicacion_id!==u.id);
   const vistos=new Set();T.productos.filter(p=>p.restaurante_id===a.p_restaurante&&p.activo).forEach(p=>{if(vistos.has(p.articulo_id))return;vistos.add(p.articulo_id);T.ubicacion_articulos.push({id:p.articulo_id,ubicacion_id:u.id,articulo_id:p.articulo_id,area:p.area||'General',orden:0,articulos:articulos.find(x=>x.id===p.articulo_id)})});
   return u.id},
 traspaso_crear:a=>{const p=a.p,R=T.restaurantes;const t={id:'t'+Math.random(),origen_id:p.origen,destino_id:p.destino,origen_nombre:R.find(r=>r.id===p.origen).nombre,destino_nombre:R.find(r=>r.id===p.destino).nombre,
     centro_origen:R.find(r=>r.id===p.origen).centro_sap||null,centro_destino:R.find(r=>r.id===p.destino).centro_sap||null,fecha:new Date().toISOString().slice(0,10),creado:new Date().toISOString(),creado_por:p.persona||'almacen1',nota:p.nota,iniciado_por:p.desde==='restaurante'?'restaurante':'almacen',estado:p.desde==='restaurante'?'enviado':null};
   T.traspasos.unshift(t);let fuera=0;
   p.lineas.forEach(l=>{const ar=articulos.find(x=>x.id===l.articulo_id);if(!ar.id_sap)throw new Error('sin ID SAP');const en=T.productos.some(x=>x.restaurante_id===p.destino&&x.articulo_id===l.articulo_id);if(!en)fuera++;
     T.traspaso_lineas.push({id:'tl'+Math.random(),traspaso_id:t.id,articulo_id:l.articulo_id,nombre:ar.nombre,id_sap:ar.id_sap,area:(T.productos.find(x=>x.restaurante_id===p.origen&&x.articulo_id===l.articulo_id)||{}).area,cantidad:l.cantidad,formato:l.formato,formato_sap:l.formato_sap,en_destino:en})});
   return {id:t.id,lineas:p.lineas.length,fuera_de_surtido:fuera}},
 traspaso_destinos:a=>T.restaurantes.filter(r=>r.id!==a.p_restaurante).map(r=>({id:r.id,nombre:r.nombre,color:r.color,logo_url:r.logo_url||null,articulos:[...new Set(T.productos.filter(p=>p.restaurante_id===r.id&&p.activo).map(p=>p.articulo_id))]})),
 traspaso_recibir:a=>{const t=T.traspasos.find(x=>x.id===a.p_id);let inc=0;T.traspaso_lineas.filter(l=>l.traspaso_id===t.id).forEach(l=>{const x=(a.p_lineas||[]).find(y=>y.id===l.id);l.recibido=x?x.recibido:l.cantidad;if(l.recibido<l.cantidad)inc++});t.estado=inc?'incidencias':'recibido';t.recibido_at=new Date().toISOString();t.recibido_por=a.p_persona||'bardos';t.nota_recepcion=a.p_nota;return {estado:t.estado,incidencias:inc}},
 traspaso_anular:a=>{const t=T.traspasos.find(x=>x.id===a.p_id);t.anulado_at=new Date().toISOString();t.anulado_por='almacen1';t.anulado_motivo=a.p_motivo},
 traspaso_exportado:a=>{const t=T.traspasos.find(x=>x.id===a.p_id);t.exportado_at=t.exportado_at||new Date().toISOString()},
 articulo_traspasable:a=>{articulos.find(x=>x.id===a.p_articulo).no_traspasable=!a.p_traspasable},
 jornada_cerrar:a=>{const j=T.mermas_jornadas.find(x=>x.id===a.p_jornada);j.estado='cerrada';j.cerrada_at=new Date().toISOString();j.cerrada_por=a.p_persona||'maestro';return j},
 jornada_enviada:a=>{const j=T.mermas_jornadas.find(x=>x.id===a.p_jornada);j.enviada_at=new Date().toISOString();return 1},
 motivo_merma_guardar:()=>null, restaurante_correo_mermas:()=>null, restaurante_mermas_zona:()=>null,
 articulos_importar_v2:a=>{const r={crear:[],cambiar:[],bajas:[],rechazos:[],recientes:[],iguales:0,omitidos:0,aplicado:!!a.p_aplicar};
   a.p_filas.forEach(f=>{const ex=articulos.find(x=>(f.id_sap&&x.id_sap===f.id_sap)||x.nombre.toLowerCase()===String(f.nombre).toLowerCase());
     if(/^s/i.test(f.baja||'')){ex?r.bajas.push({fila:f.fila,id:ex.id,nombre:ex.nombre}):r.rechazos.push({fila:f.fila,nombre:f.nombre,motivo:'Marcado de baja pero no está en el catálogo'});return}
     if(!ex){r.crear.push({fila:f.fila,nombre:f.nombre,id_sap:f.id_sap||null});return}
     if(ex.id_sap&&f.id_sap&&ex.id_sap!==f.id_sap){r.rechazos.push({fila:f.fila,nombre:ex.nombre,motivo:'Ya tiene el ID SAP '+ex.id_sap+' y en el Excel viene '+f.id_sap});return}
     if(f.formatos&&f.formatos.length&&JSON.stringify(f.formatos)!==JSON.stringify(ex.formatos))r.cambiar.push({fila:f.fila,id:ex.id,nombre:ex.nombre,cambios:{formatos:{antes:ex.formatos,despues:f.formatos}}});else r.iguales++});
   if(a.p_descargado)r.recientes=[{fila:2,nombre:'Limones',actualizado:new Date().toISOString(),por:'otro'}];
   if(!a.p_sobrescribir)r.omitidos=1;return r},
 // Respuesta de ejemplo: con «Fantasma» hay errores; si no, 1 nuevo, 1 cambia y, al reemplazar, 1 se quita
 catalogo_importar:a=>{if(window.__CAT)return window.__CAT(a);const mal=a.p_surtido.filter(x=>/fantasma/i.test(x.nombre)).map(x=>({hoja:'Surtido',fila:x.fila,nombre:x.nombre,motivo:'El producto no está en la hoja Articulos ni en el catálogo maestro'}));
   const x={fila:3,restaurante:'Bar Uno',zona:'SALA',uso:'pedidos'};
   return {errores:mal,avisos:[],articulos:a.p_articulos.length?RPC.articulos_importar_v2({...a,p_filas:a.p_articulos,p_descargado:null}):null,no_traspasables:0,ajenas:0,aplicado:a.p_aplicar&&!mal.length,
    surtido:mal.length?{}:{nuevos:[{...x,nombre:'Croissant',area:'Bollería',uso:'mermas'}],n_nuevos:1,cambian:[{...x,nombre:'Limones',area:'Cítricos',area_antes:'Fruta',uso_antes:'solo_pedidos',stock:null,stock_antes:null}],n_cambian:1,
      iguales:3,quitan:a.p_reemplazar?[{...x,nombre:'Servilletas',area:'Menaje',motivo:'No está en el Excel'}]:[],n_quitan:a.p_reemplazar?1:0,secciones:[{restaurante:'Bar Uno',zona:'SALA',area:'Bollería'}],restaurantes:['Bar Uno']}}},
 articulos_historial_ver:()=>[{at:new Date().toISOString(),articulo:'Tónica 200 ml',accion:'cambio',cambios:{formatos:{antes:[{nombre:'Caja',factor:null}],despues:[{nombre:'Caja',factor:24}]}},origen:'excel',por:'maestro'}],
 admin_usuarios:()=>[{usuario:'maestro',tipo:'maestro',restaurantes:[],restaurante_ids:[],permisos:{},ultimo_acceso:new Date().toISOString(),bloqueado:false},
   {usuario:'barra1',tipo:'restaurante',restaurantes:['Bar Uno'],restaurante_ids:['r1'],permisos:{pedidos:true},ultimo_acceso:null,bloqueado:!!window.__bloq}],
 admin_bloquear_usuario:a=>{window.__bloq=a.p_bloquear;return null},
 admin_registro_ver:()=>[{id:1,at:new Date().toISOString(),por:'maestro',accion:'editar',usuario:'barra1',detalle:{antes:{tipo:'restaurante',restaurantes:['Bar Uno'],permisos:{pedidos:true}},despues:{tipo:'restaurante',restaurantes:['Bar Uno'],permisos:{pedidos:true,mermas:true}}}}],
 mermas_exportadas:a=>{T.mermas.forEach(m=>{if(a.p_ids.includes(m.id))m.exportada_at=new Date().toISOString()});return a.p_ids.length},
};
window.supabase={createClient(){return{
 auth:{onAuthStateChange(cb){setTimeout(()=>cb('INITIAL_SESSION',window.__SINSESION?null:{user:U}),10);return{data:{subscription:{unsubscribe(){}}}}},signOut(){},signInWithPassword:async()=>({data:{},error:{message:'Invalid login credentials'}}),getSession:async()=>({data:{session:{user:U}}}),getUser:async()=>({data:{user:U}})},
 rpc:async(n,a)=>{window.__rpc=(window.__rpc||[]).concat([[n,a]]);try{return{data:RPC[n]?RPC[n](a):null,error:null}}catch(e){return{data:null,error:{message:String(e)}}}},
 from:q,channel(){const L=window.__canal=[],c={on(_,f,cb){L.push([f,cb]);return c},subscribe(){return c}};return c},removeChannel(){},
 storage:{from(){return{upload:async()=>({}),getPublicUrl:()=>({data:{publicUrl:'https://ejemplo.test/foto.jpg'}})}}},functions:{invoke:async()=>({})}}}};
})();
