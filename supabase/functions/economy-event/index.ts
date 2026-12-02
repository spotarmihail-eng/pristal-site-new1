import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const pluginKey = Deno.env.get("PRISTAL_PLUGIN_KEY")!;

function safeEqual(a: string, b: string): boolean {
  const x = new TextEncoder().encode(a);
  const y = new TextEncoder().encode(b);
  if (x.length !== y.length) return false;
  let diff = 0;
  for (let i = 0; i < x.length; i++) diff |= x[i] ^ y[i];
  return diff === 0;
}

const json = (body: unknown, status = 200) =>
  new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") return json({ error: "method_not_allowed" }, 405);
  if (!pluginKey || !safeEqual(req.headers.get("X-Plugin-Key") || "", pluginKey)) {
    return json({ error: "forbidden" }, 403);
  }

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json({ error: "invalid_json" }, 400);
  }

  const userId = String(body.user_id || "");
  const reference = String(body.reference || "");
  const action = String(body.action || "");
  if (!/^[0-9a-f-]{36}$/i.test(userId) || !reference || reference.length > 160) {
    return json({ error: "invalid_user_or_reference" }, 400);
  }

  const db = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  if (action === "xp") {
    const amount = Number(body.amount);
    const reason = String(body.reason || "minecraft_event").slice(0, 100);
    if (!Number.isInteger(amount) || amount < 1 || amount > 100000) {
      return json({ error: "invalid_xp_amount" }, 400);
    }
    const { data, error } = await db.rpc("grant_prist_xp", {
      p_user_id: userId,
      p_amount: amount,
      p_reason: reason,
      p_reference: reference,
    });
    if (error) return json({ error: error.message }, 400);
    return json(data);
  }

  if (action === "prist") {
    const amount = Number(body.amount);
    const note = String(body.reason || "server_reward").slice(0, 100);
    if (!Number.isSafeInteger(amount) || amount < 1 || amount > 100000000) {
      return json({ error: "invalid_prist_amount" }, 400);
    }
    const { data, error } = await db.rpc("admin_credit_prist", {
      p_user_id: userId,
      p_amount: amount,
      p_external_reference: reference,
      p_note: note,
    });
    if (error) return json({ error: error.message }, 400);
    return json(data);
  }

  // Real-ruble credits are intentionally excluded: they must be issued only
  // by a payment webhook after verifying the payment provider's signature.
  return json({ error: "unsupported_action" }, 400);
});
