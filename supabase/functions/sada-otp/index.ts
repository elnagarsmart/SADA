// Phone sign-up for SADA: the six-digit code arrives on Telegram, not SMS.
//
// One function, five actions:
//   signup_code    { phone, password }  send a code for a new account
//   signup_verify  { phone, code, password }  check it and create the account
//   reset_code     { phone }            send a code to reset a password
//   reset_verify   { phone, code, password }  check it and set the new password
//   webhook        Telegram's own call, which links a chat to a phone number
//
// Rules Marwan set: the code dies after ten minutes, five tries, then the
// number is locked for fifteen. No code and no password is ever logged.
//
// Secrets (Supabase function secrets, never in the app or the repo):
//   TELEGRAM_BOT_TOKEN      from BotFather
//   TELEGRAM_WEBHOOK_SECRET the secret_token we register with Telegram
//   OTP_PEPPER              any long random string, mixed into the code hash
//   SUPABASE_SERVICE_ROLE_KEY and SUPABASE_URL come from the platform.

import { createClient } from "jsr:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const CODE_MINUTES = 10;
const MAX_ATTEMPTS = 5;
const LOCK_MINUTES = 15;

/** Phones are stored one way only: digits with a leading plus. */
function normalisePhone(raw: unknown): string | null {
  if (typeof raw !== "string") return null;
  const digits = raw.replace(/[^\d+]/g, "").replace(/(?!^)\+/g, "");
  if (!/^\+?\d{8,15}$/.test(digits)) return null;
  return digits.startsWith("+") ? digits : `+${digits}`;
}

/** The account behind a phone number is an auth user with this address. */
function emailFor(phone: string): string {
  return `p${phone.replace(/\D/g, "")}@phone.sada.app`;
}

async function hashCode(phone: string, code: string): Promise<string> {
  const pepper = Deno.env.get("OTP_PEPPER") ?? "";
  const data = new TextEncoder().encode(`${phone}:${code}:${pepper}`);
  const digest = await crypto.subtle.digest("SHA-256", data);
  return Array.from(new Uint8Array(digest)).map((b) => b.toString(16).padStart(2, "0")).join("");
}

function sixDigits(): string {
  const n = crypto.getRandomValues(new Uint32Array(1))[0] % 1000000;
  return n.toString().padStart(6, "0");
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

async function sendTelegram(
  chatId: number | string,
  text: string,
  keyboard = false,
): Promise<boolean> {
  const token = Deno.env.get("TELEGRAM_BOT_TOKEN");
  if (!token) return false;
  const body: Record<string, unknown> = { chat_id: chatId, text, parse_mode: "HTML" };
  if (keyboard) {
    // One tap shares the number, which is the only way the bot learns which
    // phone belongs to this chat.
    body.reply_markup = {
      keyboard: [[{ text: "مشاركة رقمي 📱", request_contact: true }]],
      resize_keyboard: true,
      one_time_keyboard: true,
    };
  }
  const res = await fetch(`https://api.telegram.org/bot${token}/sendMessage`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  return res.ok;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const url = Deno.env.get("SUPABASE_URL")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const admin = createClient(url, serviceKey, { auth: { persistSession: false } });

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "bad_json" }, 400);
  }
  const action = String(body.action ?? "");

  // ---- Telegram's own webhook: /start and a shared contact link the chat ----
  // Telegram never sends an `action`, so a body carrying `update_id` is the
  // webhook; the secret header is what proves it came from Telegram.
  const fromTelegram =
    action === "webhook" ||
    typeof (body as Record<string, unknown>).update_id !== "undefined" ||
    req.headers.get("X-Telegram-Bot-Api-Secret-Token") !== null;
  if (fromTelegram) {
    const secret = req.headers.get("X-Telegram-Bot-Api-Secret-Token") ?? "";
    if (!Deno.env.get("TELEGRAM_WEBHOOK_SECRET") || secret !== Deno.env.get("TELEGRAM_WEBHOOK_SECRET")) {
      return json({ error: "forbidden" }, 403);
    }
    const message = (body.message ?? {}) as Record<string, unknown>;
    const chat = (message.chat ?? {}) as Record<string, unknown>;
    const chatId = chat.id as number | undefined;
    const contact = message.contact as Record<string, unknown> | undefined;
    if (chatId && contact) {
      const phone = normalisePhone(contact.phone_number);
      if (phone) {
        await admin.from("telegram_links").upsert({ phone, chat_id: chatId }, { onConflict: "phone" });
        await sendTelegram(chatId, "تم ربط رقمك بصدى ✅\nارجع للتطبيق وأكمل التسجيل.");
        return json({ ok: true });
      }
    }
    if (chatId) {
      await sendTelegram(
        chatId,
        "أهلًا بيك في صدى 👋\nعشان نربط رقمك، دوس زر «مشاركة رقمي» تحت.",
        true,
      );
    }
    return json({ ok: true });
  }

  const phone = normalisePhone(body.phone);
  if (!phone) return json({ error: "bad_phone" }, 400);
  const purpose = action.startsWith("reset") ? "reset" : "signup";

  // ---- Send a code ----
  if (action === "signup_code" || action === "reset_code") {
    const { data: latest } = await admin
      .from("otp_codes")
      .select("locked_until")
      .eq("phone", phone)
      .order("created_at", { ascending: false })
      .limit(1)
      .maybeSingle();
    const lockedUntil = latest?.locked_until ? new Date(latest.locked_until as string) : null;
    if (lockedUntil && lockedUntil > new Date()) {
      return json({ error: "locked", until: lockedUntil.toISOString() }, 429);
    }

    const { data: link } = await admin
      .from("telegram_links")
      .select("chat_id")
      .eq("phone", phone)
      .maybeSingle();
    if (!link) return json({ error: "telegram_not_linked" }, 409);

    const code = sixDigits();
    const expires = new Date(Date.now() + CODE_MINUTES * 60 * 1000).toISOString();
    const { error: insertError } = await admin.from("otp_codes").insert({
      phone,
      purpose,
      code_hash: await hashCode(phone, code),
      expires_at: expires,
    });
    if (insertError) return json({ error: "store_failed" }, 500);

    const sent = await sendTelegram(
      link.chat_id as number,
      `كود صدى: <b>${code}</b>\nصالح ${CODE_MINUTES} دقايق. لو مش إنت اللي طلبته، اتجاهله.`,
    );
    if (!sent) return json({ error: "send_failed" }, 502);
    return json({ ok: true, sent: "telegram", expires_at: expires });
  }

  // ---- Check a code ----
  if (action === "signup_verify" || action === "reset_verify") {
    const code = String(body.code ?? "").replace(/\D/g, "");
    const password = String(body.password ?? "");
    if (!/^\d{6}$/.test(code)) return json({ error: "bad_code" }, 400);
    if (password.length < 8) return json({ error: "weak_password" }, 400);

    const { data: row } = await admin
      .from("otp_codes")
      .select("id, code_hash, attempts, expires_at, locked_until, consumed_at")
      .eq("phone", phone)
      .eq("purpose", purpose)
      .order("created_at", { ascending: false })
      .limit(1)
      .maybeSingle();
    if (!row) return json({ error: "no_code" }, 404);
    if (row.consumed_at) return json({ error: "already_used" }, 409);
    if (row.locked_until && new Date(row.locked_until as string) > new Date()) {
      return json({ error: "locked", until: row.locked_until }, 429);
    }
    if (new Date(row.expires_at as string) < new Date()) return json({ error: "expired" }, 410);

    const matches = (await hashCode(phone, code)) === row.code_hash;
    if (!matches) {
      const attempts = (row.attempts as number) + 1;
      const patch: Record<string, unknown> = { attempts };
      if (attempts >= MAX_ATTEMPTS) {
        patch.locked_until = new Date(Date.now() + LOCK_MINUTES * 60 * 1000).toISOString();
      }
      await admin.from("otp_codes").update(patch).eq("id", row.id);
      return json({ error: attempts >= MAX_ATTEMPTS ? "locked" : "wrong_code", attempts }, 401);
    }

    await admin.from("otp_codes").update({ consumed_at: new Date().toISOString() }).eq("id", row.id);

    const email = emailFor(phone);
    if (action === "signup_verify") {
      const created = await admin.auth.admin.createUser({
        email,
        password,
        email_confirm: true,
        phone_confirm: true,
        user_metadata: { phone, signup: "telegram" },
      });
      if (created.error) {
        const exists = String(created.error.message ?? "").toLowerCase().includes("already");
        return json({ error: exists ? "account_exists" : "create_failed" }, exists ? 409 : 500);
      }
    } else {
      // Reset: the account is found by its phone address.
      const { data: list } = await admin.auth.admin.listUsers();
      const user = list?.users?.find((u) => (u.email ?? "") === email);
      if (!user) return json({ error: "no_account" }, 404);
      const updated = await admin.auth.admin.updateUserById(user.id, { password });
      if (updated.error) return json({ error: "update_failed" }, 500);
    }

    // Hand the app a real session, so it signs in without a second round trip.
    const anon = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    const signIn = await fetch(`${url}/auth/v1/token?grant_type=password`, {
      method: "POST",
      headers: { apikey: anon, "Content-Type": "application/json" },
      body: JSON.stringify({ email, password }),
    });
    if (!signIn.ok) return json({ ok: true, session: null });
    const session = await signIn.json();
    return json({ ok: true, session });
  }

  return json({ error: "unknown_action" }, 400);
});
