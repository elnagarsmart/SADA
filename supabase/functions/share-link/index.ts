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

Deno.serve(async (request) => {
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

  const { data: signed, error: signedError } = await client.storage
    .from(BUCKET)
    .createSignedUrl(recording.storage_path, SIGNED_URL_MINUTES * 60, {
      download: false,
    });
  if (signedError || !signed?.signedUrl) return json({ error: "server" }, 500);

  let downloadUrl: string | null = null;
  if (link.allow_download) {
    const { data: download } = await client.storage
      .from(BUCKET)
      .createSignedUrl(recording.storage_path, SIGNED_URL_MINUTES * 60, {
        download: `${(recording.title || "sada").slice(0, 60)}.m4a`,
      });
    downloadUrl = download?.signedUrl ?? null;
  }

  // Counting a listen is the one write this endpoint makes, and it never
  // touches anything but the counter.
  await client
    .from("share_links")
    .update({ views: (link.views ?? 0) + 1 })
    .eq("id", link.id);

  return json({
    title: recording.title,
    audio_url: signed.signedUrl,
    download_url: downloadUrl,
    duration_seconds: recording.duration_seconds ?? 0,
    trim_start_ms: recording.trim_start_ms ?? 0,
    trim_end_ms: recording.trim_end_ms ?? null,
    allow_download: !!link.allow_download,
    allow_reshare: !!link.allow_reshare,
    expires_at: link.expires_at,
  });
});
