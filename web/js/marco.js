// La app no se usa dentro de otra página: si la incrustan, se oculta y sale del marco.
if(self!==top){document.documentElement.style.display='none';try{top.location=self.location.href}catch(e){}}
// Lo que trae el navegador antes de cargar la app: los botones no pueden llamarlo (ver acciones.js)
const DE_SERIE=new Set(Object.getOwnPropertyNames(window));
