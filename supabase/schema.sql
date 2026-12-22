-- SADA initial schema. Run only in the dedicated SADA project.
create extension if not exists pgcrypto;
create table if not exists public.profiles (
 id uuid primary key references auth.users(id) on delete cascade,
 username text unique, display_name text, avatar_path text,
 created_at timestamptz not null default now(),
 constraint username_format check (username is null or username ~ '^[a-zA-Z0-9_.-]{3,30}$')
);
create table if not exists public.recordings (
 id uuid primary key default gen_random_uuid(),
 owner_id uuid not null references auth.users(id) on delete cascade,
 title text not null default 'تسجيل جديد', storage_path text not null unique,
 mime_type text, size_bytes bigint, duration_seconds numeric, cover_path text,
 created_at timestamptz not null default now(), updated_at timestamptz not null default now()
);
create table if not exists public.friendships (
 id uuid primary key default gen_random_uuid(),
 requester_id uuid not null references auth.users(id) on delete cascade,
 addressee_id uuid not null references auth.users(id) on delete cascade,
 status text not null default 'pending' check(status in ('pending','accepted','declined','blocked')),
 created_at timestamptz not null default now(), unique(requester_id,addressee_id), check(requester_id<>addressee_id)
);
create table if not exists public.recording_shares (
 id uuid primary key default gen_random_uuid(),
 recording_id uuid not null references public.recordings(id) on delete cascade,
 owner_id uuid not null references auth.users(id) on delete cascade,
 recipient_id uuid not null references auth.users(id) on delete cascade,
 can_stream boolean not null default true, can_download boolean not null default false,
 can_view_transcript boolean not null default false, can_reshare boolean not null default false,
 revoked_at timestamptz, created_at timestamptz not null default now(), check(owner_id<>recipient_id)
);
create table if not exists public.transcript_segments (
 id uuid primary key default gen_random_uuid(),
 recording_id uuid not null references public.recordings(id) on delete cascade,
 owner_id uuid not null references auth.users(id) on delete cascade,
 start_seconds numeric not null default 0, end_seconds numeric, content text not null,
 created_at timestamptz not null default now(), check(end_seconds is null or end_seconds>=start_seconds)
);
create table if not exists public.activity_log (
 id uuid primary key default gen_random_uuid(), actor_id uuid references auth.users(id) on delete set null,
 recording_id uuid references public.recordings(id) on delete cascade, action text not null,
 created_at timestamptz not null default now()
);
create index if not exists recordings_owner_created_idx on public.recordings(owner_id,created_at desc);
create index if not exists shares_recipient_idx on public.recording_shares(recipient_id) where revoked_at is null;
create index if not exists transcript_recording_idx on public.transcript_segments(recording_id,start_seconds);
alter table public.profiles enable row level security;
alter table public.recordings enable row level security;
alter table public.friendships enable row level security;
alter table public.recording_shares enable row level security;
alter table public.transcript_segments enable row level security;
alter table public.activity_log enable row level security;
create policy "profiles read signed-in" on public.profiles for select to authenticated using(true);
create policy "profile insert self" on public.profiles for insert to authenticated with check(id=(select auth.uid()));
create policy "profile update self" on public.profiles for update to authenticated using(id=(select auth.uid())) with check(id=(select auth.uid()));
create policy "recordings owner read" on public.recordings for select to authenticated using(owner_id=(select auth.uid()));
create policy "recordings owner insert" on public.recordings for insert to authenticated with check(owner_id=(select auth.uid()));
create policy "recordings owner update" on public.recordings for update to authenticated using(owner_id=(select auth.uid())) with check(owner_id=(select auth.uid()));
create policy "recordings owner delete" on public.recordings for delete to authenticated using(owner_id=(select auth.uid()));
create policy "friendship participants read" on public.friendships for select to authenticated using(requester_id=(select auth.uid()) or addressee_id=(select auth.uid()));
create policy "friendship requester create" on public.friendships for insert to authenticated with check(requester_id=(select auth.uid()));
create policy "friendship participants update" on public.friendships for update to authenticated using(requester_id=(select auth.uid()) or addressee_id=(select auth.uid())) with check(requester_id=(select auth.uid()) or addressee_id=(select auth.uid()));
create policy "share owner or recipient read" on public.recording_shares for select to authenticated using(owner_id=(select auth.uid()) or recipient_id=(select auth.uid()));
create policy "share owner create" on public.recording_shares for insert to authenticated with check(owner_id=(select auth.uid()) and exists(select 1 from public.recordings r where r.id=recording_id and r.owner_id=(select auth.uid())));
create policy "share owner update" on public.recording_shares for update to authenticated using(owner_id=(select auth.uid())) with check(owner_id=(select auth.uid()));
create policy "share owner delete" on public.recording_shares for delete to authenticated using(owner_id=(select auth.uid()));
create policy "transcript owner or permitted recipient read" on public.transcript_segments for select to authenticated using(owner_id=(select auth.uid()) or exists(select 1 from public.recording_shares s where s.recording_id=transcript_segments.recording_id and s.recipient_id=(select auth.uid()) and s.can_view_transcript and s.revoked_at is null));
create policy "transcript owner insert" on public.transcript_segments for insert to authenticated with check(owner_id=(select auth.uid()) and exists(select 1 from public.recordings r where r.id=recording_id and r.owner_id=(select auth.uid())));
create policy "transcript owner update" on public.transcript_segments for update to authenticated using(owner_id=(select auth.uid())) with check(owner_id=(select auth.uid()));
create policy "transcript owner delete" on public.transcript_segments for delete to authenticated using(owner_id=(select auth.uid()));
create policy "activity actor read" on public.activity_log for select to authenticated using(actor_id=(select auth.uid()));
create policy "activity actor insert" on public.activity_log for insert to authenticated with check(actor_id=(select auth.uid()));
insert into storage.buckets(id,name,public,file_size_limit) values('recordings-private','recordings-private',false,524288000) on conflict(id) do update set public=false;
create policy "audio owner read" on storage.objects for select to authenticated using(bucket_id='recordings-private' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy "audio owner insert" on storage.objects for insert to authenticated with check(bucket_id='recordings-private' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy "audio owner update" on storage.objects for update to authenticated using(bucket_id='recordings-private' and (storage.foldername(name))[1]=(select auth.uid())::text) with check(bucket_id='recordings-private' and (storage.foldername(name))[1]=(select auth.uid())::text);
create policy "audio owner delete" on storage.objects for delete to authenticated using(bucket_id='recordings-private' and (storage.foldername(name))[1]=(select auth.uid())::text);
