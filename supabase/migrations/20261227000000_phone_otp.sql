-- Phone sign-up with a code delivered on Telegram.
--
-- Two small tables, nothing else in the schema is touched:
--   otp_codes       one row per code we sent, with its hash, expiry and tries
--   telegram_links  which Telegram chat belongs to which phone number
--
-- Both are service-role only: no policy is created, so the anon and signed-in
-- keys see nothing at all.

create extension if not exists pgcrypto;

create table if not exists public.otp_codes (
  id            uuid primary key default gen_random_uuid(),
  phone         text not null,
  purpose       text not null check (purpose in ('signup', 'reset')),
  code_hash     text not null,
  attempts      int  not null default 0,
  expires_at    timestamptz not null,
  locked_until  timestamptz,
  consumed_at   timestamptz,
  created_at    timestamptz not null default now()
);

create index if not exists otp_codes_phone_created_idx
  on public.otp_codes (phone, created_at desc);

create table if not exists public.telegram_links (
  phone      text primary key,
  chat_id    bigint not null unique,
  linked_at  timestamptz not null default now()
);

alter table public.otp_codes      enable row level security;
alter table public.telegram_links enable row level security;

revoke all on public.otp_codes      from anon, authenticated;
revoke all on public.telegram_links from anon, authenticated;
