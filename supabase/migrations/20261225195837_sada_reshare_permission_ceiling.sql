-- A recipient who may reshare can only pass on rights they already have.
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
         and (not recording_shares.can_listen or parent.can_listen)
         and (not recording_shares.can_download or parent.can_download)
         and (not recording_shares.can_view_transcript or parent.can_view_transcript)
         and (not recording_shares.can_reshare or parent.can_reshare)
    )
  );

create index if not exists recording_shares_owner_idx
  on public.recording_shares(owner_id);
create index if not exists recording_shares_shared_by_idx
  on public.recording_shares(shared_by_id);
create index if not exists recording_shares_parent_share_idx
  on public.recording_shares(parent_share_id);
create index if not exists activity_log_actor_idx
  on public.activity_log(actor_id);
create index if not exists activity_log_recording_idx
  on public.activity_log(recording_id);
