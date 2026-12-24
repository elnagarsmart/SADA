# delete-account

Deletes the signed-in user's own account: his auth user, his recordings, the
shares on them, their transcripts, their covers and their stored audio. Nothing
that belongs to anyone else is touched.

## Secret

Only one, and it must be set in the Supabase project, never in the app or the
repo:

    supabase secrets set SUPABASE_SERVICE_ROLE_KEY=... --project-ref <ref>

`SUPABASE_URL` is provided by the platform.

## Request

    POST /functions/v1/delete-account
    Authorization: Bearer <user access token>
    { "confirm_username": "<his username>" }

Answers 400 `confirm_mismatch` when the typed username does not match, 409
`active_shares` while any of his recordings is still shared and active (the app
tells him to revoke those first), and `{ "deleted": true }` when it is done.

## Deploy

    supabase functions deploy delete-account --project-ref <ref>
