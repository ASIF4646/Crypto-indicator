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

function validSymbol(value: unknown): value is string {
  return typeof value === "string" &&
    value.length > 0 &&
    value.length <= 50 &&
    /^[A-Za-z0-9:./_-]+$/.test(value);
}

function validSearchQuery(value: unknown): value is string {
  return typeof value === "string" &&
    value.trim().length > 0 &&
    value.length <= 100 &&
    !Array.from(value).some((character) => {
      const code = character.charCodeAt(0);
      return code < 32 || code === 127;
    });
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (request.method !== "POST") return respond({ error: "method_not_allowed" }, 405);

  const authorization = request.headers.get("Authorization") ?? "";
  if (!authorization.startsWith("Bearer ")) return respond({ error: "unauthorized" }, 401);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY");
  const providerKey = Deno.env.get("TWELVE_DATA_API_KEY");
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
    { p_provider: "twelvedata", p_daily_limit: 700 },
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

  const action = body.action;
  const endpointByAction: Record<string, string> = {
    search: "symbol_search",
    quote: "quote",
    time_series: "time_series",
    profile: "profile",
    income_statement: "income_statement",
    balance_sheet: "balance_sheet",
    cash_flow: "cash_flow",
    statistics: "statistics",
    earnings: "earnings",
    dividends: "dividends",
    splits: "splits",
  };
  if (typeof action !== "string" || !(action in endpointByAction)) {
    return respond({ error: "unsupported_action" }, 400);
  }

  const url = new URL("https://api.twelvedata.com/" + endpointByAction[action]);
  if (action === "search") {
    const query = body.query;
    if (!validSearchQuery(query)) return respond({ error: "invalid_query" }, 400);
    url.searchParams.set("symbol", query.trim());
    url.searchParams.set("outputsize", "50");
    url.searchParams.set("show_plan", "true");
  } else {
    const symbol = body.symbol;
    if (!validSymbol(symbol)) return respond({ error: "invalid_symbol" }, 400);
    url.searchParams.set("symbol", symbol);
  }

  if (action === "time_series") {
    const allowedIntervals = ["1min", "5min", "15min", "30min", "1h", "2h", "4h", "1day", "1week", "1month"];
    const interval = typeof body.interval === "string" ? body.interval : "1day";
    if (!allowedIntervals.includes(interval)) return respond({ error: "invalid_interval" }, 400);
    const outputsize = typeof body.outputsize === "number"
      ? Math.max(20, Math.min(500, Math.floor(body.outputsize)))
      : 100;
    url.searchParams.set("interval", interval);
    url.searchParams.set("outputsize", String(outputsize));
  }

  if (typeof body.exchange === "string" && body.exchange.length <= 30) {
    url.searchParams.set("exchange", body.exchange);
  }
  if (typeof body.country === "string" && body.country.length <= 60) {
    url.searchParams.set("country", body.country);
  }
  if (typeof body.period === "string" && ["annual", "quarter"].includes(body.period)) {
    url.searchParams.set("period", body.period);
  }

  try {
    const providerResponse = await fetch(url, {
      headers: { Authorization: "apikey " + providerKey },
    });
    const providerData = await providerResponse.json();
    if (!providerResponse.ok || providerData.status === "error") {
      return respond({
        error: "market_provider_error",
        message: typeof providerData.message === "string"
          ? providerData.message
          : "The market-data provider rejected the request.",
      }, providerResponse.status === 429 ? 429 : 502);
    }
    return respond({
      provider: "Twelve Data",
      fetched_at: new Date().toISOString(),
      data: providerData,
    });
  } catch {
    return respond({ error: "market_provider_unavailable" }, 502);
  }
});
