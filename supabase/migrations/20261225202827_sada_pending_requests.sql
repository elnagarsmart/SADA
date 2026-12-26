-- Validate new requests without changing storage access or existing rows.
create or replace function public.validate_sada_share_request()
returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if new.status <> 'pending' or new.shared_by_id is distinct from auth.uid() then
    raise exception 'A share must be requested by its sender';
  end if;
  if not exists (select 1 from public.recordings r
    where r.id = new.recording_id and r.owner_id = new.owner_id) then
    raise exception 'Invalid recording owner';
  end if;
  if not exists (select 1 from public.friendships f where f.status = 'accepted'
    and ((f.requester_id = new.shared_by_id and f.addressee_id = new.recipient_id)
      or (f.addressee_id = new.shared_by_id and f.requester_id = new.recipient_id))) then
    raise exception 'Sharing requires an accepted friendship';
  end if;
  return new;
end;
$$;
create trigger validate_sada_share_request before insert on public.recording_shares
  for each row execute function public.validate_sada_share_request();

create or replace function public.validate_sada_friend_request()
returns trigger language plpgsql set search_path = '' as $$
begin
  if new.status <> 'pending' or new.requester_id is distinct from auth.uid() then
    raise exception 'A friendship must begin as a request';
  end if;
  return new;
end;
$$;
create trigger validate_sada_friend_request before insert on public.friendships
  for each row execute function public.validate_sada_friend_request();
revoke all on function public.validate_sada_share_request() from public, anon, authenticated;
revoke all on function public.validate_sada_friend_request() from public, anon, authenticated;
