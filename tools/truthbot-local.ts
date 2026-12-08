import { askGroq, readHistory, result, validSigningKey } from "../supabase/functions/_shared/truthbot.ts";

const key = Deno.env.get("GROQ_API_KEY");
if (!key) throw new Error("Set GROQ_API_KEY in the server environment.");
const model = Deno.env.get("GROQ_MODEL") || "openai/gpt-oss-20b";
// A per-process key is enough locally: after a restart, earlier answers are
// simply dropped from the conversation context.
const configuredKey = Deno.env.get("TRUTHBOT_SIGNING_KEY");
const signingKey = validSigningKey(configuredKey) ? configuredKey : crypto.randomUUID() + crypto.randomUUID();
let lastMinute: number[] = [];
let pending = false;

Deno.serve({ hostname: "127.0.0.1", port: 8877 }, async (request) => {
  const url = new URL(request.url);
  if (url.pathname !== "/truthbot") return result(404, { error: "not_found" });
  const history = await readHistory(request, signingKey);
  if (history instanceof Response) return history;
  const now = Date.now();
  lastMinute = lastMinute.filter((startedAt) => now - startedAt < 60_000);
  if (pending || lastMinute.length >= 6) return result(429, { error: "rate_limited" });
  lastMinute.push(now);
  pending = true;
  try {
    return await askGroq(history, key, model, signingKey);
  } finally {
    pending = false;
  }
});
