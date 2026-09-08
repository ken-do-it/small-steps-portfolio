import "jsr:@supabase/functions-js/edge-runtime.d.ts";

const jsonHeaders = { "Content-Type": "application/json" };

Deno.serve(async (request: Request) => {
  if (request.method !== "POST") {
    return new Response(JSON.stringify({ error: "Method not allowed" }), {
      status: 405,
      headers: jsonHeaders,
    });
  }

  const clientId = Deno.env.get("GOOGLE_OAUTH_CLIENT_ID");
  const clientSecret = Deno.env.get("GOOGLE_OAUTH_CLIENT_SECRET");
  if (!clientId || !clientSecret) {
    return new Response(JSON.stringify({ error: "OAuth server is not configured" }), {
      status: 503,
      headers: jsonHeaders,
    });
  }

  const body = await request.json().catch(() => null);
  const refreshToken = body?.refresh_token;
  if (typeof refreshToken !== "string" || refreshToken.length === 0) {
    return new Response(JSON.stringify({ error: "Missing refresh token" }), {
      status: 400,
      headers: jsonHeaders,
    });
  }

  let tokenResponse: Response;
  try {
    tokenResponse = await fetch("https://oauth2.googleapis.com/token", {
      method: "POST",
      headers: { "Content-Type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({
        client_id: clientId,
        client_secret: clientSecret,
        grant_type: "refresh_token",
        refresh_token: refreshToken,
      }),
    });
  } catch (_) {
    return new Response(JSON.stringify({ error: "token_exchange_unavailable" }), {
      status: 502,
      headers: jsonHeaders,
    });
  }
  const tokenData = await tokenResponse.json();
  if (!tokenResponse.ok || typeof tokenData.access_token !== "string") {
    const error = typeof tokenData.error === "string"
      ? tokenData.error
      : "token_refresh_failed";
    return new Response(JSON.stringify({ error }), {
      status: error === "invalid_grant" ? 401 : 502,
      headers: jsonHeaders,
    });
  }

  return new Response(
    JSON.stringify({
      access_token: tokenData.access_token,
      expires_in: tokenData.expires_in,
      token_type: tokenData.token_type,
    }),
    { status: 200, headers: jsonHeaders },
  );
});
