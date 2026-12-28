// =====================================================================
//  Botones y campos sin código en el HTML. La política de la web (CSP) no deja ejecutar onclick="…":
//  en su lugar se escribe data-click="funcion('dato',3,this.value)" y aquí se busca la función y se la llama.
//  Atributos: data-click, data-change, data-input, data-submit y data-enter (tecla Intro).
//  Solo se admiten llamadas a funciones de la app, separadas por «;», con datos sencillos: textos, números,
//  true/false/null, listas, event, this, this.value, this.checked y this.dataset.x. Para algo más, se crea una función.
//  Lo que trae el navegador (fetch, eval…) no se puede llamar: DE_SERIE se apunta en marco.js, antes de cargar la app.
// =====================================================================
const RE_DATO=/\s*(?:'([^']*)'|("(?:[^"\\]|\\.)*"|\[[^\]]*\]|-?\d+(?:\.\d+)?|true|false|null)|(event)|this(?:\.(?:(value|checked)|dataset\.(\w+)))?)\s*([,)])/y;
function leerAcciones(texto,el,ev){
  const L=[];let i=0;
  const mal=()=>{throw new Error('Acción no válida: '+texto)};
  while(i<texto.length){
    const m=/^\s*([\w$]+)\(\s*(\)?)/.exec(texto.slice(i));if(!m)mal();
    const nombre=m[1],datos=[];i+=m[0].length;
    for(let fin=!!m[2];!fin;){
      RE_DATO.lastIndex=i;const d=RE_DATO.exec(texto);if(!d)mal();
      datos.push(d[1]!==undefined?d[1]:d[2]?JSON.parse(d[2]):d[3]?ev:d[4]?el[d[4]]:d[5]?el.dataset[d[5]]:el);
      i=RE_DATO.lastIndex;fin=d[6]===')';
    }
    if(DE_SERIE.has(nombre)||!Object.hasOwn(window,nombre)||typeof window[nombre]!=='function')mal();
    L.push([nombre,datos]);
    const s=/^\s*(;\s*|$)/.exec(texto.slice(i));if(!s)mal();i+=s[0].length;
  }
  return L;
}
function alOcurrir(ev,clave){
  // Como con onclick: primero el elemento tocado y después los que lo contienen
  const E=[];for(let el=ev.target;el&&el!==document;el=el.parentNode)if(el.dataset&&el.dataset[clave]!==undefined)E.push(el);
  for(const el of E)for(const[f,d]of leerAcciones(el.dataset[clave],el,ev))window[f](...d);
}
for(const t of ['click','change','input'])document.addEventListener(t,ev=>alOcurrir(ev,t));
document.addEventListener('submit',ev=>{ev.preventDefault();alOcurrir(ev,'submit')});
document.addEventListener('keydown',ev=>{if(ev.key==='Enter')alOcurrir(ev,'enter')});

// ---------- Acciones pequeñas de las pantallas -----------------------
function pulsar(id){$(id).click()}
function quitarAviso(clave,id){lsSet(clave,Date.now());$(id).innerHTML=''}
function ponerClaveAleatoria(id){$(id).value=claveAleatoria()}
function alternarEn(conj,id){conj.has(id)?conj.delete(id):conj.add(id)}
// Entrada y restaurantes
function abrirDelSelector(i){abrirRestaurante(UI.selector[i])}
function cerrarSelector(){$('overlay-rest').classList.remove('show')}
function selectorAdmin(){cerrarSelector();ocultarLanzador();goTab(4)}
function reintentarSesion(){UI.sesionLista=false;abrirMiRestaurante()}
function elegirQuien(n){UI.quienSel=n;pintarQuienEres()}
function activarPushYOfrecer(){return alternarPush().then(ofrecerPushOtra)}
// Pedidos y almacén
function buscarProducto(v){UI.busca=v;UI.limite=150;renderPedidoUI()}
function verFrecuentes(){UI.area='__frec__';UI.areaElegida=true;UI.limite=150;renderPedidoUI()}
function verMasProductos(){UI.limite+=300;renderPedidoUI()}
function ponerFormatoLibre(k,v){UI.fmtLibre[k]=v;renderResumen()}
function filtrarMisPedidos(k){UI.fMis=k;renderMisPedidos()}
function recibidoCompleto(ix,si){$('rn_'+ix).style.display=si?'none':'block'}
function filtrarOrigenAlm(o){UI.origenAlm=o;renderAlmacen()}
function borrarPedidoAlb(id,texto){borrarHistorico('pedido',id,texto,()=>{cargarAlbaranes();cargarPedidos()})}
function filtrarFaltantes(k){UI.f86=k;renderFaltantes()}
function periodoConsumo(k){UI.periodo=k;cargarConsumo()}
function verTodoConsumo(){UI.consTodo=true;renderConsumo()}
function filtrarCad(k){UI.calDia=null;UI.cadFiltro=k;renderCaducidades()}
function diaCad(iso){UI.calDia=UI.calDia===iso?null:iso;UI.cadFiltro=null;renderCaducidades()}
function asignarEscaneado(code){ESC.asignar=code;document.querySelector('#dlg-botones .btn')?.click()}
// Ajustes, catálogo y administración
function ponerColor(c){AJ.color=c;aplicarTema(c);pintarAjustes()}
function quitarLogo(){AJ.logo=null;pintarAjustes()}
function buscarEnAjustes(v){UI.buscaAdmin=v;renderAdmin()}
function buscarEnPlataforma(v){UI.buscaPlat=v;renderAdminPlataforma()}
function bloquearSegun(usuario,b){return bloquearUsuario(usuario,b!=='1')}
function colorAlta(c){ALTA.color=c.toUpperCase();pintarAlta()}
function descargarCatalogoAqui(){return descargarCatalogoOficial(R)}
function buscarMaestro(el){UI.buscaMaestro=el.value;pintarMaestroAdmin();el.focus();el.setSelectionRange(el.value.length,el.value.length)}
function elegirRestAlm(id,fn){UI.restAlm=id;window[fn]()}
function filtrarSap(k,tipo){SAP.filtro=k;SAP.tipos[tipo].pintar()}
// Bitácora
function marcarLocalesBit(si){document.querySelectorAll('.bl-l').forEach(x=>x.checked=si)}
function turnoBit(k){BIT.turno=k;pintarTurnoBit()}
function tipoBit(k){BIT.tipo=k;pintarTurnoBit()}
function textoBit(v){BIT.texto=v}
function quitarFotoBit(){BIT.foto=null;BIT.fotoPrev=null;pintarTurnoBit()}
function selDiaBit(f){BIT.sel=f;pintarMesBit()}
function todosMesBit(si){BIT.todos=si;cargarMesBit()}
function tipoEventoBit(v){$('be-inv').style.display=v==='inventario'?'':'none'}
function segQuienBit(q){BIT.seg.quien=q;pintarMesBit()}
function segTodosBit(si){BIT.seg.todos=si;cargarGerenteBit()}
function segPeriodoBit(k){BIT.seg.periodo=k;cargarGerenteBit()}
// Inventarios
function filtrarInv(f){INV.filtro=f;renderListaInv()}
function areaInv(a){INV.area=a;renderInventario()}
function buscarInv(v){INV.busca=v;renderListaInv()}
function teclearInv(aid,el){el.value=el.value.replace(/[^0-9.,]/g,'');ponerInv(aid,el.value)}
function filtrarHistInv(v){INV.fHist=v;renderHistoricoInv()}
function borrarHistInv(id,texto){borrarHistorico('inventario',id,texto,cargarHistoricoInv)}
// Mermas
function seccionMer(k){MER.sec=k;MER.busca='';$('me-busca').value='';pintarAnotar()}
function buscarMer(v){MER.busca=v;clearTimeout(MER.tb);MER.tb=setTimeout(pintarAnotar,140)}
function codigoMer(el){const a=sumarPorCodigoMerma(el.value);if(a){el.value='';MER.busca='';pintarAnotar();toast(a.nombre+': +1')}}
function notaMer(id,v){MER.marca[id].nota=v}
function quitarFotoMer(id){MER.marca[id].foto=null;MER.marca[id].fotoPrev=null;notaFotoMermas()}
function periodoMer(k){MER.periodo=k;cargarHistoricoMermas()}
function abrirJornadaMer(id){alternarEn(MER.abiertas,id);pintarHistoricoMermas()}
function borrarHistMer(id,texto){borrarHistorico('merma',id,texto,cargarHistoricoMermas)}
function zonaMermasYReabrir(si){return guardarZonaMermas(si).then(()=>abrirAjustesMermasOtraVez())}
// Traspasos
function todosTr(si){TRA.todos=si;TRA.cache=null;pintarTraspaso()}
function seccionTr(s){TRA.sec=s;TRA.secElegida=true;TRA.busca='';TRA.limite=0;$('tr-busca').value='';pintarArtsTr()}
function verMasTr(){TRA.limite=(TRA.limite||LIMITE_TR)+LIMITE_TR;pintarArtsTr()}
function abrirHistTr(id){alternarEn(TRA.abiertos,id);pintarHistTraspasos()}
function borrarHistTr(id,texto){borrarHistorico('traspaso',id,texto,cargarHistTraspasos)}
