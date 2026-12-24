// One door for telling a person something happened in SADA.
//
// The app calls this after it creates a share. Today it answers honestly that
// push is not configured; the moment FCM secrets exist it delivers to every
// registered device, and no app code changes. Keeping the send in one function
// is what makes FCM a drop-in later instead of a rewrite.
//
// Secrets (Supabase function secrets, never in the app or the repo):
//   FCM_SERVICE_ACCOUNT  the Firebase service-account JSON, as one line
//   FCM_PROJECT_ID       the Firebase project id
// Without them this returns 200 {delivered: 0, push: "not_configured"}.

import { createClient } from "jsr:@supabase/supabase-js@2";
import { SignJWT, importPKCS8 } from "npm:jose@5";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

type Message = { title: string; body: string; data?: Record<string, string> };

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json" },
  });
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);

  const auth = req.headers.get("Authorization") ?? "";
  if (!auth.startsWith("Bearer ")) return json({ error: "missing_token" }, 401);

  const url = Deno.env.get("SUPABASE_URL")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const admin = createClient(url, serviceKey, { auth: { persistSession: false } });

  const { data: callerData, error: callerError } = await admin.auth.getUser(
    auth.slice("Bearer ".length),
  );
  const caller = callerData?.user;
  if (callerError || !caller) return json({ error: "invalid_token" }, 401);

  let payload: {
    recipient_id?: string;
    recording_id?: string;
    title?: string;
    body?: string;
    data?: Record<string, string>;
  };
  try {
    payload = await req.json();
  } catch {
    return json({ error: "bad_json" }, 400);
  }

  const recipientId = payload.recipient_id;
  if (!recipientId) return json({ error: "missing_fields" }, 400);
  if (recipientId === caller.id) return json({ error: "self" }, 400);

  // The caller may only notify someone they actually have a live share with.
  // Without this the function is an open channel to spam any account.
  const { data: share, error: shareError } = await admin
    .from("recording_shares")
    .select("id")
    .eq("recipient_id", recipientId)
    .eq("shared_by_id", caller.id)
    .in("status", ["pending", "active"])
    .limit(1)
    .maybeSingle();
  if (shareError) return json({ error: "share_lookup_failed", detail: shareError.message }, 500);
  if (!share) return json({ error: "no_share" }, 403);

  // The words live here, not in the app, so every channel says the same thing.
  let title = (payload.title ?? "").trim();
  let body = (payload.body ?? "").trim();
  if (!title || !body) {
    const composed = await compose(admin, caller.id, payload.recording_id);
    title = title || composed.title;
    body = body || composed.body;
  }

  const result = await deliver(admin, recipientId, { title, body, data: payload.data });
  return json(result);
});

/// The same sentence the app shows in its own notification, built from the
/// names in the database so a client cannot put words in the owner's mouth.
async function compose(
  admin: ReturnType<typeof createClient>,
  sharerId: string,
  recordingId?: string,
): Promise<{ title: string; body: string }> {
  let who = "حد";
  const { data: profile } = await admin
    .from("profiles")
    .select("display_name, username")
    .eq("id", sharerId)
    .maybeSingle();
  const name = (profile?.display_name as string | null)?.trim();
  const username = (profile?.username as string | null)?.trim();
  if (name) who = name;
  else if (username) who = username;

  let subject = "تسجيل";
  if (recordingId) {
    const { data: recording } = await admin
      .from("recordings")
      .select("title")
      .eq("id", recordingId)
      .maybeSingle();
    const recordingTitle = (recording?.title as string | null)?.trim();
    if (recordingTitle) subject = `«${recordingTitle}»`;
  }
  return { title: "مشاركة جديدة", body: `${who} شاركك ${subject}` };
}

/// Everything a message needs to reach a person's devices lives here, so the
/// delivery channel can change without touching the caller.
async function deliver(
  admin: ReturnType<typeof createClient>,
  recipientId: string,
  message: Message,
): Promise<Record<string, unknown>> {
  const tokens = await deviceTokens(admin, recipientId);
  if (tokens.length === 0) return { delivered: 0, push: "no_devices" };

  const serviceAccount = Deno.env.get("FCM_SERVICE_ACCOUNT");
  const projectId = Deno.env.get("FCM_PROJECT_ID");
  if (!serviceAccount || !projectId) return { delivered: 0, push: "not_configured", devices: tokens.length };

  let accessToken: string;
  try {
    accessToken = await fcmAccessToken(serviceAccount);
  } catch (error) {
    return { delivered: 0, push: "auth_failed", detail: String(error) };
  }

  let delivered = 0;
  const stale: string[] = [];
  for (const row of tokens) {
    const res = await fetch(
      `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`,
      {
        method: "POST",
        headers: {
          Authorization: `Bearer ${accessToken}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({
          message: {
            token: row.token,
            notification: { title: message.title, body: message.body },
            data: message.data ?? {},
          },
        }),
      },
    );
    if (res.ok) {
      delivered++;
    } else if (res.status === 404 || res.status === 400) {
      // The device uninstalled or the token rotated: stop sending to it.
      stale.push(row.token);
    }
  }
  if (stale.length > 0) {
    await admin.from("push_tokens").delete().in("token", stale);
  }
  return { delivered, push: "fcm", devices: tokens.length };
}

/// Device tokens are optional: the table only exists once push is switched on,
/// and its absence must not break a share.
async function deviceTokens(
  admin: ReturnType<typeof createClient>,
  recipientId: string,
): Promise<{ token: string }[]> {
  const { data, error } = await admin
    .from("push_tokens")
    .select("token")
    .eq("user_id", recipientId);
  if (error) return [];
  return (data ?? []) as { token: string }[];
}

async function fcmAccessToken(serviceAccountJson: string): Promise<string> {
  const account = JSON.parse(serviceAccountJson) as {
    client_email: string;
    private_key: string;
  };
  const key = await importPKCS8(account.private_key.replace(/\\n/g, "\n"), "RS256");
  const now = Math.floor(Date.now() / 1000);
  const assertion = await new SignJWT({
    scope: "https://www.googleapis.com/auth/firebase.messaging",
  })
    .setProtectedHeader({ alg: "RS256", typ: "JWT" })
    .setIssuer(account.client_email)
    .setAudience("https://oauth2.googleapis.com/token")
    .setIssuedAt(now)
    .setExpirationTime(now + 3600)
    .sign(key);

  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  if (!res.ok) throw new Error(`token ${res.status}`);
  const json = (await res.json()) as { access_token?: string };
  if (!json.access_token) throw new Error("no_access_token");
  return json.access_token;
}
