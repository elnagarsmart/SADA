// Retired. SADA transcribes on the user's device.
Deno.serve(() => new Response(
  JSON.stringify({ error: "local_transcription_only" }),
  { status: 410, headers: { "Content-Type": "application/json" } },
));
