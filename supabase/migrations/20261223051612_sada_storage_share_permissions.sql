-- Keep private audio and cover access aligned with each active share's rights.
-- Owners retain access through their owner-prefixed storage paths.

drop policy if exists "owners and active recipients read audio" on storage.objects;
create policy "owners and permitted shares read audio"
  on storage.objects
  for select to authenticated
  using (
    bucket_id = 'sada-audio'
    and (
      (storage.foldername(name))[1] = (select auth.uid())::text
      or exists (
        select 1
          from public.recording_shares s
         where s.recording_id::text = (storage.foldername(objects.name))[2]
           and s.recipient_id = (select auth.uid())
           and s.status = 'active'
           and (s.can_listen or s.can_download)
      )
    )
  );

drop policy if exists "owners and active recipients read covers" on storage.objects;
create policy "owners and permitted shares read covers"
  on storage.objects
  for select to authenticated
  using (
    bucket_id = 'sada-covers'
    and (
      (storage.foldername(name))[1] = (select auth.uid())::text
      or exists (
        select 1
          from public.recording_shares s
         where s.recording_id::text = (storage.foldername(objects.name))[2]
           and s.recipient_id = (select auth.uid())
           and s.status = 'active'
           and (s.can_listen or s.can_download or s.can_view_transcript or s.can_reshare)
      )
    )
  );
