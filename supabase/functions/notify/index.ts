// 荒謬樂園推播通知（Supabase Edge Function：notify）
// 第一版：有人在宵夜店留宵夜給你時，通知收件人的手機。
// Secrets：VAPID_PUBLIC、VAPID_PRIVATE（必填），VAPID_SUBJECT（選填，mailto: 或 https: 網址）。
// 產生金鑰：npx web-push generate-vapid-keys（公鑰由本函式提供給前端，不用改 index.html）。
import { createClient } from "npm:@supabase/supabase-js@2";
import webpush from "npm:web-push@3.6.7";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL")!;
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
webpush.setVapidDetails(
  Deno.env.get("VAPID_SUBJECT") || "https://jou1041.github.io/Absurd-Paradise/",
  Deno.env.get("VAPID_PUBLIC")!,
  Deno.env.get("VAPID_PRIVATE")!,
);

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};
const json = (b: unknown, s = 200) =>
  new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  try {
    const admin = createClient(SUPABASE_URL, SERVICE_KEY);
    const jwt = (req.headers.get("Authorization") || "").replace(/^Bearer\s+/i, "");
    const { data: { user } } = await admin.auth.getUser(jwt);
    if (!user) return json({ error: "unauthorized" }, 401);
    const { kind, id } = await req.json();
    if (kind === "vapid") return json({ key: Deno.env.get("VAPID_PUBLIC") });
    if (kind !== "night_gift") return json({ error: "bad kind" }, 400);

    const { data: g } = await admin.from("night_gifts")
      .select("id,from_user,to_user,pushed_at,created_at").eq("id", id).maybeSingle();
    if (!g || g.from_user !== user.id) return json({ error: "not found" }, 404);
    if (g.pushed_at) return json({ sent: 0, already: true });
    if (Date.now() - new Date(g.created_at).getTime() > 10 * 60 * 1000) return json({ error: "too old" }, 400);
    await admin.from("night_gifts").update({ pushed_at: new Date().toISOString() }).eq("id", id);

    const { data: subs } = await admin.from("push_subs").select("endpoint,p256dh,auth").eq("user_id", g.to_user);
    const payload = JSON.stringify({
      title: "荒謬樂園",
      body: "有人在宇宙最後一家宵夜店替你留了一份宵夜 🌙",
      tag: "night-" + id,
      url: "./?go=night",
    });
    let sent = 0;
    for (const s of subs || []) {
      try {
        await webpush.sendNotification({ endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } }, payload, { TTL: 86400 });
        sent++;
      } catch (e) {
        const code = (e as { statusCode?: number }).statusCode;
        if (code === 404 || code === 410) await admin.from("push_subs").delete().eq("endpoint", s.endpoint);
      }
    }
    return json({ sent });
  } catch (e) {
    return json({ error: String(e) }, 500);
  }
});
