import { createClient } from "npm:@supabase/supabase-js@2.93.3";

import { askGroq, readHistory, result, validSigningKey } from "../_shared/truthbot.ts";

Deno.serve(async (request) => {
  if (request.method !== "POST") return result(405, { error: "method_not_allowed" });
  const token = request.headers.get("authorization")?.match(/^Bearer ([^\s]+)$/i)?.[1];
  if (!token) return result(401, { error: "unauthorized" });
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_ANON_KEY");
  const providerKey = Deno.env.get("GROQ_API_KEY");
  const model = Deno.env.get("GROQ_MODEL");
  const signingKey = Deno.env.get("TRUTHBOT_SIGNING_KEY");
  if (!url || !key || !providerKey || !model || !validSigningKey(signingKey)) {
    return result(503, { error: "service_unconfigured" });
  }

  try {
    const supabase = createClient(url, key, {
      auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
      global: {
        headers: { Authorization: `Bearer ${token}` },
        fetch: (input, init) => fetch(input, { ...init, signal: AbortSignal.timeout(5000) }),
      },
    });
    // Authenticate before reading the body, so anonymous callers cost nothing.
    const { data, error: authError } = await supabase.auth.getUser(token);
    if (authError || !data.user) return result(401, { error: "unauthorized" });

    const history = await readHistory(request, signingKey);
    if (history instanceof Response) return history;

    const { data: allowed, error: quotaError } = await supabase.rpc("consume_truthbot_quota");
    if (quotaError) return result(503, { error: "quota_unavailable" });
    if (!allowed) return result(429, { error: "rate_limited" });

    return await askGroq(history, providerKey, model, signingKey);
  } catch (error) {
    return result(error instanceof DOMException && error.name === "TimeoutError" ? 504 : 502, { error: "service_unavailable" });
  }
});
