import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status,
  headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" },
});

function constantTimeEqual(a: string, b: string): boolean {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  if (!a || !b || x.length !== y.length) return false;
  let diff = 0;
  for (let i = 0; i < x.length; i++) diff |= x[i] ^ y[i];
  return diff === 0;
}

Deno.serve(async (request: Request) => {
  if (request.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const expectedSecret = Deno.env.get("PRISTAL_ECONOMY_SECRET") ?? "";
  const suppliedSecret = request.headers.get("x-pristal-secret") ?? "";
  if (!constantTimeEqual(suppliedSecret, expectedSecret)) return json({ error: "Unauthorized" }, 401);

  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  if (!supabaseUrl || !serviceRoleKey) return json({ error: "Missing Supabase server secrets" }, 500);

  let body: Record<string, unknown>;
  try {
    body = await request.json();
  } catch {
    return json({ error: "Invalid JSON" }, 400);
  }

  const userId = String(body.user_id ?? "");
  const reference = String(body.reference ?? "");
  const action = String(body.action ?? "");
  const amount = Number(body.amount);
  const description = String(body.description ?? "Награда Pristal").slice(0, 180);

  if (!/^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i.test(userId)) {
    return json({ error: "user_id must be the Supabase Auth UUID" }, 400);
  }
  if (!reference || reference.length > 160) return json({ error: "A unique event reference is required" }, 400);
  if (!Number.isSafeInteger(amount) || amount < 1) return json({ error: "amount must be a positive integer" }, 400);

  const db = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  if (action === "xp") {
    if (amount > 1000000) return json({ error: "XP amount is too large" }, 400);
    const { data, error } = await db.rpc("admin_grant_xp", {
      p_user_id: userId,
      p_amount: amount,
      p_description: description,
      p_external_reference: reference,
    });
    if (error) return json({ error: error.message }, 400);
    return json({ ok: true, result: data });
  }

  if (action === "prist") {
    if (amount > 100000000) return json({ error: "Prist amount is too large" }, 400);
    const { data, error } = await db.rpc("admin_grant_prist", {
      p_user_id: userId,
      p_amount: amount,
      p_description: description,
      p_external_reference: reference,
    });
    if (error) return json({ error: error.message }, 400);
    return json({ ok: true, balance: data });
  }

  // RUB is deliberately not accepted here. Only a payment-provider webhook
  // may credit real money after verifying the provider's signature and status.
  return json({ error: "Unsupported action" }, 400);
});
