-- Adds explicit recipient consent and delegated reshare controls.
-- This migration only adds columns, policies, and guards; it does not remove rows.

alter table public.recording_shares
  add column if not exists can_listen boolean not null default true,
  add column if not exists shared_by_id uuid default auth.uid() references auth.users(id) on delete set null,
  add column if not exists parent_share_id uuid references public.recording_shares(id) on delete set null;

do $$
declare
  v_constraint text;
begin
  select c.conname
    into v_constraint
    from pg_constraint c
   where c.conrelid = 'public.recording_shares'::regclass
     and c.contype = 'c'
     and pg_get_constraintdef(c.oid) like '%pending%'
     and pg_get_constraintdef(c.oid) like '%active%'
     and pg_get_constraintdef(c.oid) like '%revoked%'
   limit 1;

  if v_constraint is not null then
    execute format('alter table public.recording_shares drop constraint %I', v_constraint);
  end if;

  alter table public.recording_shares
    add constraint recording_shares_status_allowed
    check (status = any (array['pending', 'active', 'revoked', 'declined']));
end;
$$;

create or replace function public.guard_friendship_update()
returns trigger
language plpgsql
set search_path = ''
as $$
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
$$;

drop trigger if exists guard_friendship_update on public.friendships;
create trigger guard_friendship_update
before update on public.friendships
for each row execute function public.guard_friendship_update();

create or replace function public.guard_recording_share_update()
returns trigger
language plpgsql
set search_path = ''
as $$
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
$$;

drop trigger if exists guard_recording_share_update on public.recording_shares;
create trigger guard_recording_share_update
before update on public.recording_shares
for each row execute function public.guard_recording_share_update();

drop policy if exists "recipient responds to pending share" on public.recording_shares;
create policy "recipient responds to pending share"
  on public.recording_shares
  for update to authenticated
  using (recipient_id = (select auth.uid()) and status = 'pending')
  with check (recipient_id = (select auth.uid()) and status in ('active', 'declined'));

drop policy if exists "sharers read outgoing shares" on public.recording_shares;
create policy "sharers read outgoing shares"
  on public.recording_shares
  for select to authenticated
  using (shared_by_id = (select auth.uid()));

drop policy if exists "permitted recipients reshare recordings" on public.recording_shares;
create policy "permitted recipients reshare recordings"
  on public.recording_shares
  for insert to authenticated
  with check (
    shared_by_id = (select auth.uid())
    and parent_share_id is not null
    and exists (
      select 1
        from public.recording_shares parent
       where parent.id = recording_shares.parent_share_id
         and parent.recording_id = recording_shares.recording_id
         and parent.owner_id = recording_shares.owner_id
         and parent.recipient_id = (select auth.uid())
         and parent.status = 'active'
         and parent.can_reshare
    )
  );

drop policy if exists "sharers revoke outgoing shares" on public.recording_shares;
create policy "sharers revoke outgoing shares"
  on public.recording_shares
  for update to authenticated
  using (
    shared_by_id = (select auth.uid())
    and owner_id <> (select auth.uid())
    and status in ('pending', 'active')
  )
  with check (
    shared_by_id = (select auth.uid())
    and owner_id <> (select auth.uid())
    and status = 'revoked'
  );

