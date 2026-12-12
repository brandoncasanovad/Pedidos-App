// Envía notificaciones push (Web Push / VAPID). La llama la base de datos (pg_net)
// con la cabecera x-push-secreto; las claves se leen de Supabase Vault.
import webpush from "npm:web-push@3.6.7";
import { createClient } from "npm:@supabase/supabase-js@2";

const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!);
let conf: { publica: string; privada: string; secreto: string } | null = null;

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("Método no permitido", { status: 405 });
  if (!conf) {
    const { data, error } = await sb.rpc("push_config");
    if (error || !data?.privada) return new Response("Sin configuración", { status: 500 });
    conf = data;
    webpush.setVapidDetails("mailto:avisos@pedidos.app", conf!.publica, conf!.privada);
  }
  if (req.headers.get("x-push-secreto") !== conf!.secreto) return new Response("No autorizado", { status: 401 });

  const { subs = [], titulo = "Pedidos", cuerpo = "", tag = null } = await req.json();
  const payload = JSON.stringify({ titulo, cuerpo, tag });
  const caducadas: string[] = [];
  let enviadas = 0;
  await Promise.all(subs.map(async (s: { endpoint: string }) => {
    try { await webpush.sendNotification(s, payload, { TTL: 86400, urgency: "high" }); enviadas++; }
    catch (e) { const c = (e as { statusCode?: number }).statusCode; if (c === 404 || c === 410) caducadas.push(s.endpoint); }
  }));
  if (caducadas.length) await sb.from("push_suscripciones").delete().in("endpoint", caducadas);
  return Response.json({ enviadas, caducadas: caducadas.length });
});
