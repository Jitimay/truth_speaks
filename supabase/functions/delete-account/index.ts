import { createClient } from "npm:@supabase/supabase-js@2.93.3";

function result(status: number, body: Record<string, unknown>): Response {
  return Response.json(body, { status, headers: { "Cache-Control": "no-store" } });
}

Deno.serve(async (request) => {
  if (request.method !== "POST") return result(405, { error: "method_not_allowed" });
  if (request.headers.get("x-truthspeaks-confirmation") !== "delete-my-account") {
    return result(400, { error: "confirmation_required" });
  }
  const token = request.headers.get("authorization")?.match(/^Bearer ([^\s]+)$/i)?.[1];
  if (!token) return result(401, { error: "unauthorized" });

  const url = Deno.env.get("SUPABASE_URL");
  const publicKey = Deno.env.get("SUPABASE_ANON_KEY");
  const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !publicKey || !serviceKey) return result(503, { error: "service_unconfigured" });

  const options = {
    auth: { persistSession: false, autoRefreshToken: false, detectSessionInUrl: false },
    global: { fetch: (input: RequestInfo | URL, init?: RequestInit) =>
      fetch(input, { ...init, signal: AbortSignal.timeout(6000) }) },
  };
  try {
    const authClient = createClient(url, publicKey, options);
    const { data, error } = await authClient.auth.getUser(token);
    if (error || !data.user) return result(401, { error: "unauthorized" });

    const lastSignIn = Date.parse(data.user.last_sign_in_at ?? "");
    if (!Number.isFinite(lastSignIn) || Date.now() - lastSignIn > 5 * 60 * 1000) {
      return result(403, { error: "recent_sign_in_required" });
    }

    const adminClient = createClient(url, serviceKey, options);
    const { error: deletionError } = await adminClient.auth.admin.deleteUser(data.user.id);
    if (deletionError) return result(502, { error: "deletion_unavailable" });
    return result(200, { deleted: true });
  } catch (_) {
    return result(502, { error: "service_unavailable" });
  }
});
