# transcribe

Turns a recording into transcript segments with a speech-to-text provider, so
the owner does not have to type what was said.

- Caller must own the recording (checked with the service role).
- The audio is fetched through `sada-upload-url` with the caller's own token, so
  the existing permission rules decide what is reachable.
- Provider: Groq, `whisper-large-v3-turbo`, Arabic, verbose JSON so every
  segment keeps its timestamp. Files over 24 MB are refused with `too_large`.
- Segments are written with `source = 'auto'`; a re-run replaces the previous
  automatic segments and never touches text a person typed.

## What turns it on

One function secret in Supabase (never in the app, the repo or a message):

```
GROQ_API_KEY=...
```

Without it the function answers `{configured: false, error: "not_configured"}`
and the app tells the person automatic transcription is not switched on yet.

## Deploy

```
supabase functions deploy transcribe
```

Needs the Supabase management token, which lives with the Supabase agent.
