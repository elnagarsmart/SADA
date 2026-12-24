# notify-user

One function that tells a person something happened in SADA. The app calls it
after creating a share; the function decides how the message reaches them.

## What it does now

- Checks the caller's token and that the caller really has a live share with the
  recipient, so it cannot be used to message strangers.
- Looks for device tokens in `push_tokens` (see
  `docs/migrations/2026-12-24-push-tokens.sql`, **not applied yet**).
- Returns `{delivered: 0, push: "no_devices"}` when the recipient has no device
  registered, and `{delivered: 0, push: "not_configured"}` when the FCM secrets
  are missing. A share never fails because push is off.

## What turns it on

Two function secrets, set only in Supabase (never in the app, the repo or a
message):

- `FCM_SERVICE_ACCOUNT`: the Firebase service-account JSON on one line
- `FCM_PROJECT_ID`

Then apply the push-tokens migration and let the app register its token. The
delivery code path is already here: FCM HTTP v1, with dead tokens removed from
`push_tokens` when FCM rejects them.

## Deploy

```
supabase functions deploy notify-user --no-verify-jwt=false
```

Needs the Supabase management token, which lives with the Supabase agent.
