-- SADA | صدى — core schema, permissions and RLS.
-- Run only inside the dedicated SADA project. Safe to re-run.

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------- profiles
create table if not exists public.profiles (
  id           uuid primary key references auth.users(id) on delete cascade,
  username     text,
  display_name text,
  bio          text,
  avatar_path  text,
  created_at   timestamptz not null default now(),
  updated_at   timestamptz not null default now(),
  constraint username_format check (username is null or (char_length(username) between 3 and 24 and username !~ '\s'))
);
create unique index if not exists profiles_username_key on public.profiles (lower(username)) where username is not null;

-- ---------------------------------------------------------------- recordings
create table if not exists public.recordings (
  id               uuid primary key default gen_random_uuid(),
  owner_id         uuid not null references auth.users(id) on delete cascade,
  title            text not null default 'تسجيل جديد',
  storage_path     text not null unique,
  mime_type        text,
  size_bytes       bigint,
  duration_seconds numeric,
  cover_path       text,
  created_at       timestamptz not null default now(),
  updated_at       timestamptz not null default now()
);
create index if not exists recordings_owner_created_idx on public.recordings (owner_id, created_at desc);

-- ---------------------------------------------------------------- friendships
create table if not exists public.friendships (
  id           uuid primary key default gen_random_uuid(),
  requester_id uuid not null references auth.users(id) on delete cascade,
  addressee_id uuid not null references auth.users(id) on delete cascade,
  status       text not null default 'pending' check (status in ('pending','accepted','declined','blocked')),
  created_at   timestamptz not null default now(),
  responded_at timestamptz,
  unique (requester_id, addressee_id),
  check (requester_id <> addressee_id)
);
create index if not exists friendships_addressee_idx on public.friendships (addressee_id, status);
create index if not exists friendships_requester_idx on public.friendships (requester_id, status);

-- ---------------------------------------------------------------- shares
create table if not exists public.recording_shares (
  id                  uuid primary key default gen_random_uuid(),
  recording_id        uuid not null references public.recordings(id) on delete cascade,
  owner_id            uuid not null references auth.users(id) on delete cascade,
  shared_by           uuid not null references auth.users(id) on delete cascade,
  recipient_id        uuid not null references auth.users(id) on delete cascade,
  can_stream          boolean not null default true,
  can_download        boolean not null default false,
  can_view_transcript boolean not null default false,
  can_reshare         boolean not null default false,
  revoked_at          timestamptz,
  created_at          timestamptz not null default now(),
  check (owner_id <> recipient_id)
);
create unique index if not exists shares_active_unique on public.recording_shares (recording_id, recipient_id) where revoked_at is null;
create index if not exists shares_recipient_idx on public.recording_shares (recipient_id) where revoked_at is null;

-- ---------------------------------------------------------------- transcripts
create table if not exists public.transcript_segments (
  id            uuid primary key default gen_random_uuid(),
  recording_id  uuid not null references public.recordings(id) on delete cascade,
  owner_id      uuid not null references auth.users(id) on delete cascade,
  start_seconds numeric not null default 0,
  end_seconds   numeric,
  content       text not null,
  created_at    timestamptz not null default now(),
  check (end_seconds is null or end_seconds >= start_seconds)
);
create index if not exists transcript_recording_idx on public.transcript_segments (recording_id, start_seconds);

-- ---------------------------------------------------------------- activity
create table if not exists public.activity_log (
  id           uuid primary key default gen_random_uuid(),
  actor_id     uuid references auth.users(id) on delete set null,
  recording_id uuid references public.recordings(id) on delete cascade,
  action       text not null,
  created_at   timestamptz not null default now()
);

-- ---------------------------------------------------------------- helpers
-- Security-definer helpers keep the RLS policies from recursing into each other.
create or replace function public.owns_recording(p_recording uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.recordings r where r.id = p_recording and r.owner_id = auth.uid());
$$;

create or replace function public.has_share(p_recording uuid, p_permission text default 'can_stream')
returns boolean language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.recording_shares s
    where s.recording_id = p_recording
      and s.recipient_id = auth.uid()
      and s.revoked_at is null
      and case p_permission
            when 'can_stream' then s.can_stream
            when 'can_download' then s.can_download
            when 'can_view_transcript' then s.can_view_transcript
            when 'can_reshare' then s.can_reshare
            else false
          end
  );
$$;

create or replace function public.can_read_recording(p_recording uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select public.owns_recording(p_recording) or public.has_share(p_recording, 'can_stream');
$$;

create or replace function public.can_read_transcript(p_recording uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select public.owns_recording(p_recording) or public.has_share(p_recording, 'can_view_transcript');
$$;

create or replace function public.can_reshare_recording(p_recording uuid)
returns boolean language sql stable security definer set search_path = public as $$
  select public.has_share(p_recording, 'can_reshare');
$$;

-- ---------------------------------------------------------------- new-user trigger
create or replace function public.handle_new_user()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles (id, display_name)
  values (new.id, coalesce(nullif(new.raw_user_meta_data->>'display_name',''), split_part(new.email, '@', 1)))
  on conflict (id) do nothing;
  return new;
end $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------- search
create or replace function public.search_profiles(p_query text)
returns table (id uuid, username text, display_name text, avatar_path text)
language sql stable security definer set search_path = public as $$
  select p.id, p.username, p.display_name, p.avatar_path
  from public.profiles p
  where auth.uid() is not null
    and p.id <> auth.uid()
    and p_query is not null
    and char_length(btrim(p_query)) >= 2
    and (p.username ilike '%' || btrim(p_query) || '%' or p.display_name ilike '%' || btrim(p_query) || '%')
  order by (p.username ilike btrim(p_query) || '%') desc, p.username
  limit 20;
$$;

-- ---------------------------------------------------------------- RLS
alter table public.profiles            enable row level security;
alter table public.recordings          enable row level security;
alter table public.friendships         enable row level security;
alter table public.recording_shares    enable row level security;
alter table public.transcript_segments enable row level security;
alter table public.activity_log        enable row level security;

drop policy if exists "profiles read signed-in" on public.profiles;
create policy "profiles read signed-in" on public.profiles for select to authenticated using (true);
drop policy if exists "profile insert self" on public.profiles;
create policy "profile insert self" on public.profiles for insert to authenticated with check (id = (select auth.uid()));
drop policy if exists "profile update self" on public.profiles;
create policy "profile update self" on public.profiles for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));

drop policy if exists "recordings owner read" on public.recordings;
drop policy if exists "recordings readable" on public.recordings;
create policy "recordings readable" on public.recordings for select to authenticated using (public.can_read_recording(id));
drop policy if exists "recordings owner insert" on public.recordings;
create policy "recordings owner insert" on public.recordings for insert to authenticated with check (owner_id = (select auth.uid()));
drop policy if exists "recordings owner update" on public.recordings;
create policy "recordings owner update" on public.recordings for update to authenticated using (owner_id = (select auth.uid())) with check (owner_id = (select auth.uid()));
drop policy if exists "recordings owner delete" on public.recordings;
create policy "recordings owner delete" on public.recordings for delete to authenticated using (owner_id = (select auth.uid()));

drop policy if exists "friendship participants read" on public.friendships;
create policy "friendship participants read" on public.friendships for select to authenticated using (requester_id = (select auth.uid()) or addressee_id = (select auth.uid()));
drop policy if exists "friendship requester create" on public.friendships;
create policy "friendship requester create" on public.friendships for insert to authenticated with check (requester_id = (select auth.uid()) and status = 'pending');
drop policy if exists "friendship participants update" on public.friendships;
create policy "friendship participants update" on public.friendships for update to authenticated using (requester_id = (select auth.uid()) or addressee_id = (select auth.uid())) with check (requester_id = (select auth.uid()) or addressee_id = (select auth.uid()));
drop policy if exists "friendship participants delete" on public.friendships;
create policy "friendship participants delete" on public.friendships for delete to authenticated using (requester_id = (select auth.uid()) or addressee_id = (select auth.uid()));

drop policy if exists "share owner or recipient read" on public.recording_shares;
create policy "share owner or recipient read" on public.recording_shares for select to authenticated using (owner_id = (select auth.uid()) or recipient_id = (select auth.uid()) or shared_by = (select auth.uid()));
drop policy if exists "share owner create" on public.recording_shares;
drop policy if exists "share create by owner or resharer" on public.recording_shares;
create policy "share create by owner or resharer" on public.recording_shares for insert to authenticated with check (
  shared_by = (select auth.uid())
  and (
    (owner_id = (select auth.uid()) and exists (select 1 from public.recordings r where r.id = recording_id and r.owner_id = (select auth.uid())))
    or public.can_reshare_recording(recording_id)
  )
);
drop policy if exists "share owner update" on public.recording_shares;
create policy "share owner update" on public.recording_shares for update to authenticated using (owner_id = (select auth.uid()) or shared_by = (select auth.uid())) with check (owner_id = (select auth.uid()) or shared_by = (select auth.uid()));
drop policy if exists "share owner delete" on public.recording_shares;
create policy "share owner delete" on public.recording_shares for delete to authenticated using (owner_id = (select auth.uid()) or shared_by = (select auth.uid()));

drop policy if exists "transcript owner or permitted recipient read" on public.transcript_segments;
create policy "transcript owner or permitted recipient read" on public.transcript_segments for select to authenticated using (public.can_read_transcript(recording_id));
drop policy if exists "transcript owner insert" on public.transcript_segments;
create policy "transcript owner insert" on public.transcript_segments for insert to authenticated with check (owner_id = (select auth.uid()) and public.owns_recording(recording_id));
drop policy if exists "transcript owner update" on public.transcript_segments;
create policy "transcript owner update" on public.transcript_segments for update to authenticated using (owner_id = (select auth.uid())) with check (owner_id = (select auth.uid()));
drop policy if exists "transcript owner delete" on public.transcript_segments;
create policy "transcript owner delete" on public.transcript_segments for delete to authenticated using (owner_id = (select auth.uid()));

drop policy if exists "activity actor read" on public.activity_log;
create policy "activity actor read" on public.activity_log for select to authenticated using (actor_id = (select auth.uid()));
drop policy if exists "activity actor insert" on public.activity_log;
create policy "activity actor insert" on public.activity_log for insert to authenticated with check (actor_id = (select auth.uid()));

-- ---------------------------------------------------------------- storage
insert into storage.buckets (id, name, public, file_size_limit)
values ('recordings-private', 'recordings-private', false, 524288000)
on conflict (id) do update set public = false;

drop policy if exists "audio owner read" on storage.objects;
create policy "audio owner read" on storage.objects for select to authenticated using (
  bucket_id = 'recordings-private' and (storage.foldername(name))[1] = (select auth.uid())::text
);
drop policy if exists "audio recipient read" on storage.objects;
create policy "audio recipient read" on storage.objects for select to authenticated using (
  bucket_id = 'recordings-private'
  and exists (
    select 1 from public.recordings r
    where r.storage_path = storage.objects.name
      and public.has_share(r.id, 'can_stream')
  )
);
drop policy if exists "audio owner insert" on storage.objects;
create policy "audio owner insert" on storage.objects for insert to authenticated with check (
  bucket_id = 'recordings-private' and (storage.foldername(name))[1] = (select auth.uid())::text
);
drop policy if exists "audio owner update" on storage.objects;
create policy "audio owner update" on storage.objects for update to authenticated using (
  bucket_id = 'recordings-private' and (storage.foldername(name))[1] = (select auth.uid())::text
) with check (
  bucket_id = 'recordings-private' and (storage.foldername(name))[1] = (select auth.uid())::text
);
drop policy if exists "audio owner delete" on storage.objects;
create policy "audio owner delete" on storage.objects for delete to authenticated using (
  bucket_id = 'recordings-private' and (storage.foldername(name))[1] = (select auth.uid())::text
);

-- ---------------------------------------------------------------- grants
grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on public.profiles, public.recordings, public.friendships,
  public.recording_shares, public.transcript_segments, public.activity_log to authenticated;
grant execute on function public.search_profiles(text) to authenticated;
grant execute on function public.owns_recording(uuid) to authenticated;
grant execute on function public.has_share(uuid, text) to authenticated;
grant execute on function public.can_read_recording(uuid) to authenticated;
grant execute on function public.can_read_transcript(uuid) to authenticated;
grant execute on function public.can_reshare_recording(uuid) to authenticated;
