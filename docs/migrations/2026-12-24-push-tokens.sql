-- Device tokens for push notifications. NOT APPLIED: it needs Marwan's go-ahead
-- like every other schema change. Until it runs, notify-user answers
-- {push: "no_devices"} and everything else keeps working.
create table if not exists public.push_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  token text not null,
  platform text not null check (platform in ('android', 'ios', 'windows', 'web')),
  updated_at timestamptz not null default now(),
  unique (token)
);

alter table public.push_tokens enable row level security;

-- A person registers and removes only their own devices; the function reads
-- them with the service role.
create policy "own tokens are readable" on public.push_tokens
  for select using (auth.uid() = user_id);

create policy "own tokens can be registered" on public.push_tokens
  for insert with check (auth.uid() = user_id);

create policy "own tokens can be removed" on public.push_tokens
  for delete using (auth.uid() = user_id);

create index if not exists push_tokens_user_idx on public.push_tokens (user_id);
