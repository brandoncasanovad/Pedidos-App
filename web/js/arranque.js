// Arranque: se carga el último
if(lsGet('vista_grande',false))document.body.classList.add('grande');
UI.modoAlm=lsGet('modo_alm','ped');

// Web instalable en iPhone/Android (sin conexión muestra la última versión)
if('serviceWorker' in navigator&&!ES_TAURI&&location.protocol==='https:'){navigator.serviceWorker.register('sw.js').catch(()=>{})}

iniciar();
