// Turns a recording into transcript segments, so the owner does not have to
// type what was said.
//
// The app calls this with a recording id. The function asks the existing
// storage function for a short-lived download URL using the caller's own token,
// so a person can only transcribe a recording they are allowed to hear. The
// audio goes to the speech-to-text provider, and the segments are written back
// with source = 'auto'.
//
// Secret (Supabase function secrets only, never the app or the repo):
//   GROQ_API_KEY   a free Groq key; whisper-large-v3-turbo is used
// Without it the function answers 200 {configured: false, error: "not_configured"}
// and the app says plainly that automatic transcription is not switched on yet.

import { createClient } from "jsr:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

/// Groq refuses files over 25 MB; a longer recording is refused honestly
/// instead of being sent and failing at the provider.
const MAX_BYTES = 24 * 1024 * 1024;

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

  let payload: { recording_id?: string };
  try {
    payload = await req.json();
  } catch {
    return json({ error: "bad_json" }, 400);
  }
  const recordingId = payload.recording_id;
  if (!recordingId) return json({ error: "missing_fields" }, 400);

  const { data: recording, error: recordingError } = await admin
    .from("recordings")
    .select("id, owner_id, mime_type, original_filename")
    .eq("id", recordingId)
    .maybeSingle();
  if (recordingError) return json({ error: "lookup_failed", detail: recordingError.message }, 500);
  if (!recording) return json({ error: "not_found" }, 404);
  if (recording.owner_id !== caller.id) return json({ error: "not_owner" }, 403);

  const apiKey = Deno.env.get("GROQ_API_KEY");
  if (!apiKey) return json({ configured: false, error: "not_configured" });

  // The storage function owns the bucket credentials and the permission check.
  const signed = await fetch(`${url}/functions/v1/sada-upload-url`, {
    method: "POST",
    headers: { Authorization: auth, "Content-Type": "application/json" },
    body: JSON.stringify({ action: "download", recording_id: recordingId }),
  });
  if (!signed.ok) return json({ error: "audio_unavailable", status: signed.status }, 502);
  const signedBody = (await signed.json()) as { url?: string };
  const audioUrl = signedBody.url;
  if (!audioUrl) return json({ error: "audio_unavailable" }, 502);

  const audio = await fetch(audioUrl);
  if (!audio.ok) return json({ error: "audio_unavailable", status: audio.status }, 502);
  const bytes = new Uint8Array(await audio.arrayBuffer());
  if (bytes.byteLength > MAX_BYTES) {
    return json({ error: "too_large", bytes: bytes.byteLength }, 413);
  }

  const form = new FormData();
  form.append(
    "file",
    new Blob([bytes], { type: recording.mime_type ?? "audio/mp4" }),
    recording.original_filename ?? "recording.m4a",
  );
  form.append("model", "whisper-large-v3-turbo");
  form.append("response_format", "verbose_json");
  form.append("language", "ar");

  const transcription = await fetch("https://api.groq.com/openai/v1/audio/transcriptions", {
    method: "POST",
    headers: { Authorization: `Bearer ${apiKey}` },
    body: form,
  });
  if (!transcription.ok) {
    const detail = await transcription.text();
    return json({ error: "provider_failed", status: transcription.status, detail: detail.slice(0, 400) }, 502);
  }
  const result = (await transcription.json()) as {
    text?: string;
    segments?: { start: number; end: number; text: string }[];
  };

  const segments = (result.segments ?? [])
    .map((segment) => ({
      recording_id: recordingId,
      text: (segment.text ?? "").trim(),
      start_ms: Math.max(0, Math.round(segment.start * 1000)),
      end_ms: Math.max(0, Math.round(segment.end * 1000)),
      source: "auto",
    }))
    .filter((segment) => segment.text.length > 0);

  // A second run replaces what the machine wrote last time and leaves anything
  // the person typed themselves alone.
  await admin.from("transcript_segments").delete().eq("recording_id", recordingId).eq("source", "auto");
  if (segments.length > 0) {
    const { error: insertError } = await admin.from("transcript_segments").insert(segments);
    if (insertError) return json({ error: "save_failed", detail: insertError.message }, 500);
  }

  return json({ configured: true, segments: segments.length });
});
