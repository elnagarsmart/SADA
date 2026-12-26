import { createClient } from "npm:@supabase/supabase-js@2";

const reply = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store" } });

type Share = {
  id: string; recording_id: string; owner_id: string; recipient_id: string;
  shared_by_id: string | null; parent_share_id: string | null; status: string;
  can_listen: boolean; can_download: boolean; can_view_transcript: boolean; can_reshare: boolean;
};
const shareFields = "id,recording_id,owner_id,recipient_id,shared_by_id,parent_share_id,status,can_listen,can_download,can_view_transcript,can_reshare";

async function validChain(getParent: (id: string) => Promise<Share | null>, initial: Share): Promise<boolean> {
  let child = initial;
  const visited = new Set<string>();
  while (true) {
    if (child.status !== "active" || visited.has(child.id) || visited.size >= 64) return false;
    visited.add(child.id);
    if (!child.parent_share_id) return true;
    const parent = await getParent(child.parent_share_id);
    if (!parent) return false;
    if (parent.recording_id !== child.recording_id || parent.owner_id !== child.owner_id ||
      parent.recipient_id !== child.shared_by_id || !parent.can_reshare ||
      (child.can_listen && !parent.can_listen) || (child.can_download && !parent.can_download) ||
      (child.can_view_transcript && !parent.can_view_transcript) || (child.can_reshare && !parent.can_reshare)) return false;
    child = parent;
  }
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return reply(405, { error: "Method not allowed" });
  const authorization = req.headers.get("Authorization") ?? "";
  if (!authorization.startsWith("Bearer ")) return reply(401, { error: "Authentication required" });
  const url = Deno.env.get("SUPABASE_URL")!;
  const anon = Deno.env.get("SUPABASE_ANON_KEY")!;
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
  const client = createClient(url, anon, {
    global: { headers: { Authorization: authorization } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  try {
    const { data: { user }, error: authError } = await client.auth.getUser(authorization.slice(7));
    if (authError || !user) return reply(401, { error: "Invalid session" });
    const body = await req.json().catch(() => null);
    if (!body || typeof body.recordingId !== "string" || !["listen", "download"].includes(body.action)) {
      return reply(400, { error: "Invalid request" });
    }
    const { data: recording, error } = await client.from("recordings")
      .select("id,owner_id,storage_path,original_filename").eq("id", body.recordingId).maybeSingle();
    if (error || !recording) return reply(404, { error: "Recording unavailable" });
    const admin = createClient(url, serviceKey, { auth: { persistSession: false, autoRefreshToken: false } });
    if (recording.owner_id !== user.id) {
      const { data: shares, error: shareError } = await client.from("recording_shares")
        .select(shareFields).eq("recording_id", recording.id)
        .eq("recipient_id", user.id).eq("status", "active");
      const permission = body.action === "listen" ? "can_listen" : "can_download";
      let allowed = false;
      if (!shareError) for (const share of (shares ?? []) as Share[]) {
        if (share[permission] && await validChain(async (id) => {
          const { data, error } = await admin.from("recording_shares").select(shareFields).eq("id", id).maybeSingle();
          return error || !data ? null : data as Share;
        }, share)) { allowed = true; break; }
      }
      if (!allowed) {
        return reply(403, { error: "Permission denied" });
      }
    }
    if (!recording.storage_path.startsWith(recording.owner_id + "/")) {
      return reply(403, { error: "Invalid storage path" });
    }
    const options = body.action === "download" ? { download: recording.original_filename } : undefined;
    const { data, error: signError } = await admin.storage.from("sada-audio")
      .createSignedUrl(recording.storage_path, 60, options);
    if (signError || !data) return reply(404, { error: "Audio unavailable" });
    return reply(200, { signedUrl: data.signedUrl, expiresIn: 60 });
  } catch {
    return reply(500, { error: "Audio access failed" });
  }
});

