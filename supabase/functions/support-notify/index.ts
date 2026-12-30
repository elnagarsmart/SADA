// «وصلت رسالة دعم» — a short note to Marwan's Telegram when someone writes
// from «محتاج مساعدة؟» inside SADA.
//
// The app calls this right after it saves the message. The caller must be the
// person who wrote it: the function reads their token, asks Supabase who it
// belongs to, and only then sends. Nothing about the message goes anywhere
// except the owner's own chat.
//
// Secrets: TELEGRAM_BOT_TOKEN and SUPPORT_CHAT_ID come from the platform.
// SUPABASE_URL, SUPABASE_ANON_KEY and SUPABASE_SERVICE_ROLE_KEY come from it too.

import { createClient } from "jsr:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json; charset=utf-8" },
  });
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (request.method !== "POST") return json({ error: "method" }, 405);

  const token = (request.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (!token) return json({ error: "auth" }, 401);

  const url = Deno.env.get("SUPABASE_URL") ?? "";
  const anon = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
  const service = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (!url || !anon || !service) return json({ error: "server" }, 500);

  const asUser = createClient(url, anon, {
    global: { headers: { Authorization: `Bearer ${token}` } },
    auth: { persistSession: false },
  });
  const { data: who } = await asUser.auth.getUser();
  if (!who?.user) return json({ error: "auth" }, 401);

  const body = await request.json().catch(() => ({}));
  const id = typeof body?.id === "string" ? body.id : "";
  if (!id) return json({ error: "id" }, 400);

  const admin = createClient(url, service, { auth: { persistSession: false } });
  const { data: row } = await admin
    .from("support_messages")
    .select("id, user_id, name, email, platform, app_version, kind, message, created_at")
    .eq("id", id)
    .maybeSingle();
  if (!row) return json({ error: "gone" }, 404);
  if (row.user_id !== who.user.id) return json({ error: "forbidden" }, 403);

  const bot = Deno.env.get("TELEGRAM_BOT_TOKEN") ?? "";
  const chat = Deno.env.get("SUPPORT_CHAT_ID") ?? "";
  if (!bot || !chat) return json({ ok: true, notified: false });

  const text = [
    "📨 رسالة جديدة في صدى",
    `${row.name || "بدون اسم"} — ${row.email || "بدون إيميل"}`,
    `${row.platform || "—"} · ${row.app_version || "—"} · ${row.kind || "—"}`,
    "",
    String(row.message || "").slice(0, 1200),
  ].join("\n");

  const sent = await fetch(`https://api.telegram.org/bot${bot}/sendMessage`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ chat_id: chat, text, disable_web_page_preview: true }),
  });

  return json({ ok: true, notified: sent.ok });
});
