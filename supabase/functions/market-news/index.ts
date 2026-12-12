import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function respond(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (request.method !== "POST") return respond({ error: "method_not_allowed" }, 405);

  const authorization = request.headers.get("Authorization") ?? "";
  if (!authorization.startsWith("Bearer ")) return respond({ error: "unauthorized" }, 401);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const providerKey = Deno.env.get("MARKETNEWS_API_KEY");
  if (!supabaseUrl || !supabaseAnonKey || !providerKey) {
    return respond({ error: "provider_not_configured" }, 503);
  }

  const authClient = createClient(supabaseUrl, supabaseAnonKey, {
    global: { headers: { Authorization: authorization } },
  });
  const { data: authData, error: authError } = await authClient.auth.getUser();
  if (authError || !authData.user) return respond({ error: "unauthorized" }, 401);

  const { data: withinBudget, error: budgetError } = await authClient.rpc(
    "consume_provider_api_request",
    { p_provider: "marketnews", p_daily_limit: 40 },
  );
  if (budgetError || withinBudget !== true) {
    return respond({ error: "daily_provider_quota_exhausted" }, 429);
  }

  let body: Record<string, unknown>;
  try {
    body = await request.json();
  } catch {
    return respond({ error: "invalid_json" }, 400);
  }

  const categories = ["stocks", "crypto", "forex", "macro"];
  const category = typeof body.category === "string" ? body.category : "crypto";
  if (!categories.includes(category)) return respond({ error: "invalid_category" }, 400);

  const url = new URL("https://api.marketnewsapi.com/v1/news");
  url.searchParams.set("category", category);
  const limit = typeof body.limit === "number"
    ? Math.max(1, Math.min(50, Math.floor(body.limit)))
    : 20;
  url.searchParams.set("limit", String(limit));

  if (typeof body.tickers === "string" && body.tickers.length <= 500) {
    url.searchParams.set("tickers", body.tickers);
  }
  if (typeof body.q === "string" && body.q.length <= 100) {
    url.searchParams.set("q", body.q);
  }

  try {
    const providerResponse = await fetch(url, {
      headers: { Authorization: "Bearer " + providerKey },
    });
    const providerData = await providerResponse.json();
    if (!providerResponse.ok || providerData.error) {
      return respond({
        error: "news_provider_error",
        message: "The news provider rejected the request or its plan limit was reached.",
      }, providerResponse.status === 429 ? 429 : 502);
    }
    return respond({
      provider: "MarketNewsAPI",
      fetched_at: new Date().toISOString(),
      data: providerData,
    });
  } catch {
    return respond({ error: "news_provider_unavailable" }, 502);
  }
});
