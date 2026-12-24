-- Trim markers for a recording.
--
-- The audio file itself is never cut: the original stays byte for byte as it
-- was uploaded, because the user asked for originals to be kept. The two
-- markers say which part of the file counts as the recording, and playback
-- starts and stops on them. Reset to full length is 0 / null.
--
-- Safe to run more than once.

alter table public.recordings
  add column if not exists trim_start_ms integer not null default 0,
  add column if not exists trim_end_ms integer;

do $$
begin
  if not exists (
    select 1 from pg_constraint where conname = 'recordings_trim_window_check'
  ) then
    alter table public.recordings
      add constraint recordings_trim_window_check
      check (
        trim_start_ms >= 0
        and (trim_end_ms is null or trim_end_ms > trim_start_ms)
        and (trim_end_ms is null or duration_seconds is null or trim_end_ms <= duration_seconds * 1000 + 1000)
      );
  end if;
end $$;

comment on column public.recordings.trim_start_ms is
  'Where playback starts, in milliseconds from the beginning of the stored file.';
comment on column public.recordings.trim_end_ms is
  'Where playback stops, in milliseconds. Null means the end of the file.';
