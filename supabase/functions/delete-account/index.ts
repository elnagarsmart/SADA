// Deletes the caller's own account and everything that belongs to them.
//
// The service-role key exists only as a project secret: it is never in the app,
// the repo or any message. Nothing belonging to anyone else is touched, and a
// recording that is still actively shared blocks the deletion until the owner
// revokes it, so nobody loses access to a recording without being told first.
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { 'content-type': 'application/json' },
  });

Deno.serve(async (req) => {
  if (req.method !== 'POST') return json({ error: 'method_not_allowed' }, 405);

  const url = Deno.env.get('SUPABASE_URL');
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY');
  if (!url || !serviceKey) return json({ error: 'not_configured' }, 500);

  const token = (req.headers.get('Authorization') ?? '')
    .replace(/^Bearer\s+/i, '')
    .trim();
  if (!token) return json({ error: 'unauthorized' }, 401);

  const admin = createClient(url, serviceKey, { auth: { persistSession: false } });
  const { data: auth, error: authError } = await admin.auth.getUser(token);
  if (authError || !auth?.user) return json({ error: 'unauthorized' }, 401);
  const uid = auth.user.id;

  const body = await req.json().catch(() => ({}));
  const typed = String(body?.confirm_username ?? '').trim().toLowerCase();
  const { data: profile } = await admin
    .from('profiles')
    .select('username')
    .eq('id', uid)
    .maybeSingle();
  const username = String(profile?.username ?? '').toLowerCase();
  if (!username || typed !== username) return json({ error: 'confirm_mismatch' }, 400);

  const { data: recordings } = await admin
    .from('recordings')
    .select('id, storage_path, cover_path')
    .eq('owner_id', uid);
  const rows = recordings ?? [];
  const ids = rows.map((row: { id: string }) => row.id);

  if (ids.length > 0) {
    const { count } = await admin
      .from('recording_shares')
      .select('id', { count: 'exact', head: true })
      .eq('status', 'active')
      .in('recording_id', ids);
    if ((count ?? 0) > 0) return json({ error: 'active_shares', active: count }, 409);
  }

  // Audio lives in Backblaze B2; it is removed through the same function the
  // app uses, with the caller's own token, so no extra credential is needed.
  for (const row of rows as { id: string }[]) {
    try {
      await fetch(`${url}/functions/v1/sada-upload-url`, {
        method: 'POST',
        headers: { Authorization: `Bearer ${token}`, 'content-type': 'application/json' },
        body: JSON.stringify({ action: 'remove', recording_id: row.id }),
      });
    } catch (_) {
      // A leftover object cannot block deleting the account; the row goes.
    }
  }

  // Covers and the avatar sit in the covers bucket under his own folder.
  const coverPaths: string[] = [];
  for (const row of rows as { id: string }[]) {
    coverPaths.push(`${uid}/recordings/${row.id}/cover.jpg`, `${uid}/recordings/${row.id}/cover.png`);
  }
  coverPaths.push(`${uid}/avatar/avatar.jpg`, `${uid}/avatar/avatar.png`);
  try {
    await admin.storage.from('sada-covers').remove(coverPaths);
  } catch (_) {
    // Same reasoning as the audio above.
  }

  if (ids.length > 0) {
    await admin.from('transcript_segments').delete().in('recording_id', ids);
  }
  await admin.from('recording_shares').delete().or(`owner_id.eq.${uid},recipient_id.eq.${uid}`);
  await admin.from('activity_log').delete().eq('actor_id', uid);
  await admin.from('recordings').delete().eq('owner_id', uid);
  await admin.from('friendships').delete().or(`requester_id.eq.${uid},addressee_id.eq.${uid}`);
  await admin.from('profiles').delete().eq('id', uid);

  const { error: deleteError } = await admin.auth.admin.deleteUser(uid);
  if (deleteError) return json({ error: 'auth_delete_failed' }, 500);

  return json({ deleted: true, recordings: ids.length });
});
