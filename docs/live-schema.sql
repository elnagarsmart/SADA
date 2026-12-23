-- SADA live schema snapshot
-- Project: SADA (ref egdzitjhjtbloovqhxta, org sozkhqzzsudojjlnlgub, region eu-central-1)
-- Taken 2026-12-23 by read-only catalog queries against the live database.
-- THIS IS A REFERENCE SNAPSHOT, NOT A MIGRATION. Do not run it against the project:
-- everything below already exists there. It is here so code is built against the live DB,
-- not against the repo's supabase/schema.sql, which is behind (different policy names,
-- one bucket 'recordings-private' instead of sada-audio/sada-covers, no reshare columns).

-- Extensions installed: pg_stat_statements 1.11, pgcrypto 1.3, plpgsql 1.0, supabase_vault 0.3.2, uuid-ossp 1.1

-- Row counts at snapshot time (public tables, all zero): activity_log=0, friendships=0, profiles=0, recording_shares=0, recordings=0, transcript_segments=0; auth.users=0; storage.objects=0

-- ============ TABLES ============
create table public.activity_log (
  id uuid default gen_random_uuid() not null,
  actor_id uuid,
  recording_id uuid,
  action text not null,
  details jsonb default '{}'::jsonb not null,
  created_at timestamp with time zone default now() not null
);

create table public.friendships (
  id uuid default gen_random_uuid() not null,
  requester_id uuid not null,
  addressee_id uuid not null,
  status text default 'pending'::text not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null
);

create table public.profiles (
  id uuid not null,
  username text not null,
  display_name text not null,
  avatar_path text,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null
);

create table public.recording_shares (
  id uuid default gen_random_uuid() not null,
  recording_id uuid not null,
  owner_id uuid not null,
  recipient_id uuid not null,
  can_download boolean default false not null,
  can_view_transcript boolean default false not null,
  can_reshare boolean default false not null,
  status text default 'pending'::text not null,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null,
  can_listen boolean default true not null,
  shared_by_id uuid default auth.uid(),
  parent_share_id uuid
);

create table public.recordings (
  id uuid default gen_random_uuid() not null,
  owner_id uuid not null,
  title text not null,
  description text,
  original_filename text not null,
  mime_type text not null,
  file_size bigint not null,
  storage_path text not null,
  cover_path text,
  duration_seconds integer,
  created_at timestamp with time zone default now() not null,
  updated_at timestamp with time zone default now() not null
);

create table public.transcript_segments (
  id uuid default gen_random_uuid() not null,
  recording_id uuid not null,
  start_ms integer default 0 not null,
  end_ms integer,
  text text not null,
  source text default 'manual'::text not null,
  created_at timestamp with time zone default now() not null
);

-- ============ CONSTRAINTS ============
alter table public.activity_log add constraint activity_log_actor_id_fkey FOREIGN KEY (actor_id) REFERENCES auth.users(id) ON DELETE SET NULL;
alter table public.activity_log add constraint activity_log_pkey PRIMARY KEY (id);
alter table public.activity_log add constraint activity_log_recording_id_fkey FOREIGN KEY (recording_id) REFERENCES recordings(id) ON DELETE SET NULL;
alter table public.friendships add constraint friendships_addressee_id_fkey FOREIGN KEY (addressee_id) REFERENCES auth.users(id) ON DELETE CASCADE;
alter table public.friendships add constraint friendships_check CHECK ((requester_id <> addressee_id));
alter table public.friendships add constraint friendships_pkey PRIMARY KEY (id);
alter table public.friendships add constraint friendships_requester_id_addressee_id_key UNIQUE (requester_id, addressee_id);
alter table public.friendships add constraint friendships_requester_id_fkey FOREIGN KEY (requester_id) REFERENCES auth.users(id) ON DELETE CASCADE;
alter table public.friendships add constraint friendships_status_check CHECK ((status = ANY (ARRAY['pending'::text, 'accepted'::text, 'declined'::text, 'blocked'::text])));
alter table public.profiles add constraint profiles_display_name_check CHECK (((length(display_name) >= 1) AND (length(display_name) <= 80)));
alter table public.profiles add constraint profiles_id_fkey FOREIGN KEY (id) REFERENCES auth.users(id) ON DELETE CASCADE;
alter table public.profiles add constraint profiles_pkey PRIMARY KEY (id);
alter table public.profiles add constraint profiles_username_check CHECK (((username = lower(username)) AND ((length(username) >= 3) AND (length(username) <= 30))));
alter table public.profiles add constraint profiles_username_key UNIQUE (username);
alter table public.recording_shares add constraint recording_shares_check CHECK ((owner_id <> recipient_id));
alter table public.recording_shares add constraint recording_shares_owner_id_fkey FOREIGN KEY (owner_id) REFERENCES auth.users(id) ON DELETE CASCADE;
alter table public.recording_shares add constraint recording_shares_parent_share_id_fkey FOREIGN KEY (parent_share_id) REFERENCES recording_shares(id) ON DELETE SET NULL;
alter table public.recording_shares add constraint recording_shares_pkey PRIMARY KEY (id);
alter table public.recording_shares add constraint recording_shares_recipient_id_fkey FOREIGN KEY (recipient_id) REFERENCES auth.users(id) ON DELETE CASCADE;
alter table public.recording_shares add constraint recording_shares_recording_id_fkey FOREIGN KEY (recording_id) REFERENCES recordings(id) ON DELETE CASCADE;
alter table public.recording_shares add constraint recording_shares_recording_id_recipient_id_key UNIQUE (recording_id, recipient_id);
alter table public.recording_shares add constraint recording_shares_shared_by_id_fkey FOREIGN KEY (shared_by_id) REFERENCES auth.users(id) ON DELETE SET NULL;
alter table public.recording_shares add constraint recording_shares_status_allowed CHECK ((status = ANY (ARRAY['pending'::text, 'active'::text, 'revoked'::text, 'declined'::text])));
alter table public.recordings add constraint recordings_duration_seconds_check CHECK (((duration_seconds IS NULL) OR (duration_seconds >= 0)));
alter table public.recordings add constraint recordings_file_size_check CHECK ((file_size > 0));
alter table public.recordings add constraint recordings_owner_id_fkey FOREIGN KEY (owner_id) REFERENCES auth.users(id) ON DELETE CASCADE;
alter table public.recordings add constraint recordings_pkey PRIMARY KEY (id);
alter table public.recordings add constraint recordings_storage_path_key UNIQUE (storage_path);
alter table public.recordings add constraint recordings_title_check CHECK (((length(title) >= 1) AND (length(title) <= 160)));
alter table public.transcript_segments add constraint transcript_segments_check CHECK (((end_ms IS NULL) OR (end_ms >= start_ms)));
alter table public.transcript_segments add constraint transcript_segments_pkey PRIMARY KEY (id);
alter table public.transcript_segments add constraint transcript_segments_recording_id_fkey FOREIGN KEY (recording_id) REFERENCES recordings(id) ON DELETE CASCADE;
alter table public.transcript_segments add constraint transcript_segments_source_check CHECK ((source = ANY (ARRAY['manual'::text, 'auto'::text, 'imported'::text])));
alter table public.transcript_segments add constraint transcript_segments_start_ms_check CHECK ((start_ms >= 0));

-- ============ INDEXES (constraint-backed indexes omitted) ============
CREATE INDEX friendships_addressee_status_idx ON public.friendships USING btree (addressee_id, status);
CREATE INDEX shares_recipient_status_idx ON public.recording_shares USING btree (recipient_id, status);
CREATE INDEX shares_recording_status_idx ON public.recording_shares USING btree (recording_id, status);
CREATE INDEX recordings_owner_created_idx ON public.recordings USING btree (owner_id, created_at DESC);
CREATE INDEX transcript_recording_start_idx ON public.transcript_segments USING btree (recording_id, start_ms);

-- ============ ROW LEVEL SECURITY ============
alter table public.activity_log enable row level security;   -- force row level security: off
alter table public.friendships enable row level security;   -- force row level security: off
alter table public.profiles enable row level security;   -- force row level security: off
alter table public.recording_shares enable row level security;   -- force row level security: off
alter table public.recordings enable row level security;   -- force row level security: off
alter table public.transcript_segments enable row level security;   -- force row level security: off
-- storage.objects and the other storage tables already have RLS enabled by the platform.

-- ============ TRIGGER FUNCTIONS ============
CREATE OR REPLACE FUNCTION public.guard_friendship_update()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_actor uuid := auth.uid();
begin
  if v_actor is null then
    raise exception 'An authenticated participant is required';
  end if;

  if new.id is distinct from old.id
     or new.requester_id is distinct from old.requester_id
     or new.addressee_id is distinct from old.addressee_id then
    raise exception 'Friendship participants cannot be changed';
  end if;

  if v_actor = old.addressee_id
     and old.status = 'pending'
     and new.status in ('accepted', 'declined', 'blocked') then
    new.updated_at := now();
    return new;
  end if;

  if v_actor = old.requester_id
     and old.status = 'pending'
     and new.status = 'blocked' then
    new.updated_at := now();
    return new;
  end if;

  if v_actor in (old.requester_id, old.addressee_id)
     and old.status = 'accepted'
     and new.status = 'blocked' then
    new.updated_at := now();
    return new;
  end if;

  raise exception 'This friendship status transition is not allowed';
end;
$function$

CREATE OR REPLACE FUNCTION public.guard_recording_share_update()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_actor uuid := auth.uid();
begin
  if v_actor is null then
    raise exception 'An authenticated participant is required';
  end if;

  if new.id is distinct from old.id
     or new.recording_id is distinct from old.recording_id
     or new.owner_id is distinct from old.owner_id
     or new.recipient_id is distinct from old.recipient_id
     or new.shared_by_id is distinct from old.shared_by_id
     or new.parent_share_id is distinct from old.parent_share_id then
    raise exception 'Recording share participants and source cannot be changed';
  end if;

  if old.status = 'revoked' or old.status = 'declined' then
    if new.status is distinct from old.status then
      raise exception 'Closed recording shares cannot be reopened';
    end if;
  end if;

  if v_actor = old.owner_id then
    if new.status is distinct from old.status
       and not (old.status in ('pending', 'active') and new.status = 'revoked') then
      raise exception 'The owner can revoke a share but cannot accept it for the recipient';
    end if;
    new.updated_at := now();
    return new;
  end if;

  if v_actor = old.recipient_id
     and old.status = 'pending'
     and new.status in ('active', 'declined') then
    if new.can_listen is distinct from old.can_listen
       or new.can_download is distinct from old.can_download
       or new.can_view_transcript is distinct from old.can_view_transcript
       or new.can_reshare is distinct from old.can_reshare then
      raise exception 'Recipients cannot change permissions granted by the owner';
    end if;
    new.updated_at := now();
    return new;
  end if;

  if v_actor = old.shared_by_id
     and v_actor <> old.owner_id
     and old.status in ('pending', 'active')
     and new.status = 'revoked' then
    if new.can_listen is distinct from old.can_listen
       or new.can_download is distinct from old.can_download
       or new.can_view_transcript is distinct from old.can_view_transcript
       or new.can_reshare is distinct from old.can_reshare then
      raise exception 'A sharer can revoke but cannot change the owner permissions';
    end if;
    new.updated_at := now();
    return new;
  end if;

  raise exception 'This recording share action is not allowed';
end;
$function$

-- ============ TRIGGERS ============
CREATE TRIGGER guard_friendship_update BEFORE UPDATE ON public.friendships FOR EACH ROW EXECUTE FUNCTION guard_friendship_update();
CREATE TRIGGER guard_recording_share_update BEFORE UPDATE ON public.recording_shares FOR EACH ROW EXECUTE FUNCTION guard_recording_share_update();

-- ============ POLICIES (public + storage.objects, 28 total) ============
-- public
create policy "users read own activity" on public.activity_log as permissive for select to authenticated using ((actor_id = ( SELECT auth.uid() AS uid)));
create policy "friendship participants read" on public.friendships as permissive for select to authenticated using (((( SELECT auth.uid() AS uid) = requester_id) OR (( SELECT auth.uid() AS uid) = addressee_id)));
create policy "participants update friendship" on public.friendships as permissive for update to authenticated using (((( SELECT auth.uid() AS uid) = requester_id) OR (( SELECT auth.uid() AS uid) = addressee_id))) with check (((( SELECT auth.uid() AS uid) = requester_id) OR (( SELECT auth.uid() AS uid) = addressee_id)));
create policy "requester may cancel request" on public.friendships as permissive for delete to authenticated using ((( SELECT auth.uid() AS uid) = requester_id));
create policy "users send own requests" on public.friendships as permissive for insert to authenticated with check ((( SELECT auth.uid() AS uid) = requester_id));
create policy "profiles visible to signed in users" on public.profiles as permissive for select to authenticated using (true);
create policy "users create own profile" on public.profiles as permissive for insert to authenticated with check ((( SELECT auth.uid() AS uid) = id));
create policy "users update own profile" on public.profiles as permissive for update to authenticated using ((( SELECT auth.uid() AS uid) = id)) with check ((( SELECT auth.uid() AS uid) = id));
create policy "owners create shares" on public.recording_shares as permissive for insert to authenticated with check (((owner_id = ( SELECT auth.uid() AS uid)) AND (EXISTS ( SELECT 1
   FROM recordings r
  WHERE ((r.id = recording_shares.recording_id) AND (r.owner_id = ( SELECT auth.uid() AS uid)))))));
create policy "owners delete shares" on public.recording_shares as permissive for delete to authenticated using ((owner_id = ( SELECT auth.uid() AS uid)));
create policy "owners update shares" on public.recording_shares as permissive for update to authenticated using ((owner_id = ( SELECT auth.uid() AS uid))) with check ((owner_id = ( SELECT auth.uid() AS uid)));
create policy "permitted recipients reshare recordings" on public.recording_shares as permissive for insert to authenticated with check (((shared_by_id = ( SELECT auth.uid() AS uid)) AND (parent_share_id IS NOT NULL) AND (EXISTS ( SELECT 1
   FROM recording_shares parent
  WHERE ((parent.id = recording_shares.parent_share_id) AND (parent.recording_id = recording_shares.recording_id) AND (parent.owner_id = recording_shares.owner_id) AND (parent.recipient_id = ( SELECT auth.uid() AS uid)) AND (parent.status = 'active'::text) AND parent.can_reshare)))));
create policy "recipient responds to pending share" on public.recording_shares as permissive for update to authenticated using (((recipient_id = ( SELECT auth.uid() AS uid)) AND (status = 'pending'::text))) with check (((recipient_id = ( SELECT auth.uid() AS uid)) AND (status = ANY (ARRAY['active'::text, 'declined'::text]))));
create policy "share participants read" on public.recording_shares as permissive for select to authenticated using (((owner_id = ( SELECT auth.uid() AS uid)) OR (recipient_id = ( SELECT auth.uid() AS uid))));
create policy "sharers read outgoing shares" on public.recording_shares as permissive for select to authenticated using ((shared_by_id = ( SELECT auth.uid() AS uid)));
create policy "sharers revoke outgoing shares" on public.recording_shares as permissive for update to authenticated using (((shared_by_id = ( SELECT auth.uid() AS uid)) AND (owner_id <> ( SELECT auth.uid() AS uid)) AND (status = ANY (ARRAY['pending'::text, 'active'::text])))) with check (((shared_by_id = ( SELECT auth.uid() AS uid)) AND (owner_id <> ( SELECT auth.uid() AS uid)) AND (status = 'revoked'::text)));
create policy "owners and active recipients read recordings" on public.recordings as permissive for select to authenticated using (((owner_id = ( SELECT auth.uid() AS uid)) OR (EXISTS ( SELECT 1
   FROM recording_shares s
  WHERE ((s.recording_id = recordings.id) AND (s.recipient_id = ( SELECT auth.uid() AS uid)) AND (s.status = 'active'::text))))));
create policy "owners create recordings" on public.recordings as permissive for insert to authenticated with check ((owner_id = ( SELECT auth.uid() AS uid)));
create policy "owners delete recordings" on public.recordings as permissive for delete to authenticated using ((owner_id = ( SELECT auth.uid() AS uid)));
create policy "owners update recordings" on public.recordings as permissive for update to authenticated using ((owner_id = ( SELECT auth.uid() AS uid))) with check ((owner_id = ( SELECT auth.uid() AS uid)));
create policy "owners and permitted recipients read transcript" on public.transcript_segments as permissive for select to authenticated using (((EXISTS ( SELECT 1
   FROM recordings r
  WHERE ((r.id = transcript_segments.recording_id) AND (r.owner_id = ( SELECT auth.uid() AS uid))))) OR (EXISTS ( SELECT 1
   FROM recording_shares s
  WHERE ((s.recording_id = transcript_segments.recording_id) AND (s.recipient_id = ( SELECT auth.uid() AS uid)) AND (s.status = 'active'::text) AND s.can_view_transcript)))));
create policy "owners manage transcript" on public.transcript_segments as permissive for all to authenticated using ((EXISTS ( SELECT 1
   FROM recordings r
  WHERE ((r.id = transcript_segments.recording_id) AND (r.owner_id = ( SELECT auth.uid() AS uid)))))) with check ((EXISTS ( SELECT 1
   FROM recordings r
  WHERE ((r.id = transcript_segments.recording_id) AND (r.owner_id = ( SELECT auth.uid() AS uid))))));
-- storage
create policy "owners and active recipients read audio" on storage.objects as permissive for select to authenticated using (((bucket_id = 'sada-audio'::text) AND (((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text) OR (EXISTS ( SELECT 1
   FROM recording_shares s
  WHERE (((s.recording_id)::text = (storage.foldername(objects.name))[2]) AND (s.recipient_id = ( SELECT auth.uid() AS uid)) AND (s.status = 'active'::text)))))));
create policy "owners and active recipients read covers" on storage.objects as permissive for select to authenticated using (((bucket_id = 'sada-covers'::text) AND (((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text) OR (EXISTS ( SELECT 1
   FROM recording_shares s
  WHERE (((s.recording_id)::text = (storage.foldername(objects.name))[2]) AND (s.recipient_id = ( SELECT auth.uid() AS uid)) AND (s.status = 'active'::text)))))));
create policy "owners delete audio" on storage.objects as permissive for delete to authenticated using (((bucket_id = 'sada-audio'::text) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text)));
create policy "owners delete covers" on storage.objects as permissive for delete to authenticated using (((bucket_id = 'sada-covers'::text) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text)));
create policy "owners upload audio" on storage.objects as permissive for insert to authenticated with check (((bucket_id = 'sada-audio'::text) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text)));
create policy "owners upload covers" on storage.objects as permissive for insert to authenticated with check (((bucket_id = 'sada-covers'::text) AND ((storage.foldername(name))[1] = (( SELECT auth.uid() AS uid))::text)));

-- ============ STORAGE BUCKETS (both private) ============
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values ('sada-audio', 'sada-audio', false, 524288000, null);
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values ('sada-covers', 'sada-covers', false, 10485760, null);
-- Path convention enforced by the storage policies: <auth.uid()>/<recording_id>/<file>
-- sada-audio: 500 MB per file; sada-covers: 10 MB per file; no MIME restrictions on either.
