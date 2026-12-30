// A share link anyone can open: /s/<token>.
//
// The link carries one recording, nothing else. The page asks this function
// for it with the token; the function decides whether the link is still alive
// and hands back a short-lived URL for the audio. The storage bucket stays
// private, the owner's id never leaves the server, and the link stops working
// the moment the owner revokes it or the expiry passes.
//
// Rules Marwan set: a long random token, listening and (optionally) downloading
// and re-sharing, seven days by default, the owner can revoke, and the page is
// never indexed.
//
// Secrets: SUPABASE_URL and SUPABASE_SERVICE_ROLE_KEY come from the platform.
// The service role is only ever read here, never sent anywhere.

import { createClient } from "jsr:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Cache-Control": "no-store",
};

/** How long the audio URL stays valid. Long enough to listen, short enough
 *  that a copied URL dies quickly. */
const SIGNED_URL_MINUTES = 120;

const BUCKET = "sada-audio";

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...cors, "Content-Type": "application/json; charset=utf-8" },
  });
}

/** Tokens are compared exactly: anything that is not a plain token is refused
 *  before it reaches the database. */
function readToken(raw: string | null): string | null {
  if (!raw) return null;
  const token = raw.trim();
  if (!/^[A-Za-z0-9_-]{16,128}$/.test(token)) return null;
  return token;
}


// ---- Backblaze B2 (S3-compatible) presigning --------------------------------
// The audio lives in B2, not in Supabase Storage. The bucket keys are project
// secrets that this function shares with `sada-upload-url`, so it signs its own
// short-lived GET URL and no extra key leaves the platform.

const enc = new TextEncoder();

function hex(buffer: ArrayBuffer): string {
  return [...new Uint8Array(buffer)].map((b) => b.toString(16).padStart(2, "0")).join("");
}

async function sha256Hex(text: string): Promise<string> {
  return hex(await crypto.subtle.digest("SHA-256", enc.encode(text)));
}

async function hmac(key: ArrayBuffer | Uint8Array, text: string): Promise<ArrayBuffer> {
  const cryptoKey = await crypto.subtle.importKey(
    "raw",
    key,
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  return await crypto.subtle.sign("HMAC", cryptoKey, enc.encode(text));
}

function uriEncode(value: string): string {
  return encodeURIComponent(value).replace(/[!'()*]/g, (c) =>
    "%" + c.charCodeAt(0).toString(16).toUpperCase()
  );
}

function encodeKeyPath(key: string): string {
  return key.split("/").map(uriEncode).join("/");
}

async function presignB2(key: string, seconds: number, downloadName?: string): Promise<string | null> {
  const endpoint = Deno.env.get("B2_ENDPOINT") ?? "";
  const bucket = Deno.env.get("B2_BUCKET") ?? "";
  const region = Deno.env.get("B2_REGION") ?? "us-east-005";
  const keyId = Deno.env.get("B2_KEY_ID") ?? "";
  const secret = Deno.env.get("B2_APPLICATION_KEY") ?? "";
  if (!endpoint || !bucket || !keyId || !secret) return null;

  const base = endpoint.startsWith("http") ? endpoint : `https://${endpoint}`;
  const host = new URL(base).host;
  const now = new Date();
  const amzDate = now.toISOString().replace(/[:-]|\.\d{3}/g, "");
  const dateStamp = amzDate.slice(0, 8);
  const scope = `${dateStamp}/${region}/s3/aws4_request`;

  const query: Array<[string, string]> = [
    ["X-Amz-Algorithm", "AWS4-HMAC-SHA256"],
    ["X-Amz-Credential", `${keyId}/${scope}`],
    ["X-Amz-Date", amzDate],
    ["X-Amz-Expires", String(seconds)],
    ["X-Amz-SignedHeaders", "host"],
  ];
  if (downloadName) {
    query.push(["response-content-disposition", `attachment; filename="${downloadName}"`]);
  }
  const canonicalQuery = query
    .map(([k, v]) => `${uriEncode(k)}=${uriEncode(v)}`)
    .sort()
    .join("&");

  const canonicalUri = `/${bucket}/${encodeKeyPath(key)}`;
  const canonicalRequest = [
    "GET",
    canonicalUri,
    canonicalQuery,
    `host:${host}\n`,
    "host",
    "UNSIGNED-PAYLOAD",
  ].join("\n");

  const stringToSign = [
    "AWS4-HMAC-SHA256",
    amzDate,
    scope,
    await sha256Hex(canonicalRequest),
  ].join("\n");

  let signingKey = await hmac(enc.encode(`AWS4${secret}`), dateStamp);
  signingKey = await hmac(signingKey, region);
  signingKey = await hmac(signingKey, "s3");
  signingKey = await hmac(signingKey, "aws4_request");
  const signature = hex(await hmac(signingKey, stringToSign));

  return `${base.replace(/\/$/, "")}${canonicalUri}?${canonicalQuery}&X-Amz-Signature=${signature}`;
}

Deno.serve(async (request) => {
  try {
  if (request.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (request.method !== "GET" && request.method !== "POST") {
    return json({ error: "method" }, 405);
  }

  const url = new URL(request.url);
  const token = readToken(url.searchParams.get("token"));
  if (!token) return json({ error: "gone" }, 404);

  const client = createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    { auth: { persistSession: false } },
  );

  const { data: link, error } = await client
    .from("share_links")
    .select("id, recording_id, owner_id, allow_download, allow_reshare, expires_at, revoked_at, views")
    .eq("token", token)
    .maybeSingle();
  if (error) return json({ error: "server" }, 500);
  if (!link) return json({ error: "gone" }, 404);
  if (link.revoked_at) return json({ error: "revoked" }, 410);
  if (link.expires_at && new Date(link.expires_at).getTime() < Date.now()) {
    return json({ error: "expired" }, 410);
  }

  const { data: recording, error: recordingError } = await client
    .from("recordings")
    .select("title, storage_path, duration_seconds, trim_start_ms, trim_end_ms")
    .eq("id", link.recording_id)
    .maybeSingle();
  if (recordingError) return json({ error: "server" }, 500);
  if (!recording) return json({ error: "gone" }, 404);

  // A short-lived signed URL straight from B2, signed with the project's own
  // bucket secrets. Nothing new is stored and no other key is needed.
  const audioUrl = await presignB2(recording.storage_path, SIGNED_URL_MINUTES * 60);
  if (!audioUrl) return json({ error: "server" }, 500);

  const downloadUrl = link.allow_download
    ? await presignB2(
      recording.storage_path,
      SIGNED_URL_MINUTES * 60,
      `${(recording.title || "sada").slice(0, 60)}.m4a`,
    )
    : null;

  // Counting a listen is the one write this endpoint makes, and it never
  // touches anything but the counter.
  await client
    .from("share_links")
    .update({ views: (link.views ?? 0) + 1 })
    .eq("id", link.id);

  return json({
    title: recording.title,
    audio_url: audioUrl,
    download_url: downloadUrl,
    duration_seconds: recording.duration_seconds ?? 0,
    trim_start_ms: recording.trim_start_ms ?? 0,
    trim_end_ms: recording.trim_end_ms ?? null,
    allow_download: !!link.allow_download,
    allow_reshare: !!link.allow_reshare,
    expires_at: link.expires_at,
  });
  } catch (error) {
    console.error("share-link failed", error);
    return json({ error: "server" }, 500);
  }
});
