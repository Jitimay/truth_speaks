import { askGroq, readHistory, result, validSigningKey } from "../supabase/functions/_shared/truthbot";

// These counters live in one function instance. They bound a single instance;
// a Vercel Firewall rate limit and a Groq spend limit bound the deployment.
const perClient = new Map<string, number>();
let minute = -1;
let requests = 0;
let day = -1;
let dailyRequests = 0;

function dailyLimit(): number {
  const configured = Number.parseInt(process.env.TRUTHBOT_DAILY_LIMIT ?? "", 10);
  return Number.isFinite(configured) && configured > 0 ? configured : 1000;
}

export default {
  async fetch(request: Request): Promise<Response> {
    const key = process.env.GROQ_API_KEY;
    const signingKey = process.env.TRUTHBOT_SIGNING_KEY;
    const configured = Boolean(key) && validSigningKey(signingKey);
    if (request.method === "GET") return result(200, { service: "TruthBot", configured });
    if (!configured) return result(503, { error: "service_unconfigured" });

    const history = await readHistory(request, signingKey!);
    if (history instanceof Response) return history;

    const now = Date.now();
    const currentMinute = Math.floor(now / 60_000);
    const currentDay = Math.floor(now / 86_400_000);
    if (minute !== currentMinute) {
      minute = currentMinute;
      requests = 0;
      perClient.clear();
    }
    if (day !== currentDay) {
      day = currentDay;
      dailyRequests = 0;
    }
    const address = request.headers.get("x-vercel-forwarded-for") ?? "unknown";
    const clientRequests = perClient.get(address) ?? 0;
    if (requests >= 30 || clientRequests >= 6 || dailyRequests >= dailyLimit()) {
      return result(429, { error: "rate_limited" });
    }

    requests++;
    dailyRequests++;
    perClient.set(address, clientRequests + 1);
    return await askGroq(history, key!, process.env.GROQ_MODEL || "openai/gpt-oss-20b", signingKey!);
  },
};
