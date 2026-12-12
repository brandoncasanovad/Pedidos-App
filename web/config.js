// Conexión fija a Supabase.
// Rellena estos dos valores (Supabase → Project Settings → API).
// La clave "anon" es pública por diseño; NUNCA pongas aquí la "service_role".
window.APP_CONFIG = {
  SUPABASE_URL: 'https://ugdarmnwhfpwoawxdqca.supabase.co',
  SUPABASE_ANON_KEY: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InVnZGFybW53aGZwd29hd3hkcWNhIiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY4ODkwMzAsImV4cCI6MjExMjQ2NTAzMH0.4qV4VXivOybjN5bRAXKirDG2_sQ32FW3AsTZKP60gvE',
  // Dirección de la versión web: los enlaces de confirmación y de nueva contraseña llevan aquí
  WEB_URL: 'https://brandoncasanovad.github.io/Pedidos-App/'
};
// Clave pública para notificaciones push (es pública por diseño; la privada está en Supabase Vault)
window.APP_CONFIG.VAPID_PUBLICA = 'BLAAYFTBBk7uCscFBm4cP34QiP80aRCoWITwO6x_M66jqvOuerg15nXo4btUKJ868dFlENyZlJZxn_HFebmXSRE';
