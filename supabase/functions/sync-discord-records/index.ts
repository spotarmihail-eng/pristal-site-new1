import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const json = (body: unknown, status = 200) => new Response(JSON.stringify(body), {
  status,
  headers: { "content-type": "application/json; charset=utf-8", "cache-control": "no-store" },
});

function constantTimeEqual(a: string, b: string): boolean {
  if (!a || !b || a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return diff === 0;
}

Deno.serve(async (request: Request) => {
  if (request.method !== "POST") return json({ error: "Method not allowed" }, 405);

  const syncSecret = Deno.env.get("DISCORD_SYNC_SECRET") ?? "";
  const providedSecret = request.headers.get("x-sync-secret") ?? "";
  if (!constantTimeEqual(providedSecret, syncSecret)) return json({ error: "Unauthorized" }, 401);

  const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
  const discordToken = Deno.env.get("DISCORD_BOT_TOKEN") ?? "";
  const channelId = Deno.env.get("DISCORD_CHANNEL_ID") ?? "1486375854006206494";
  if (!supabaseUrl || !serviceRoleKey || !discordToken) {
    return json({ error: "Missing Edge Function secrets" }, 500);
  }

  try {
    const discordResponse = await fetch(`https://discord.com/api/v10/channels/${channelId}/messages?limit=50`, {
      headers: { Authorization: `Bot ${discordToken}`, "User-Agent": "PristalRecordSync/1.0" },
    });
    if (!discordResponse.ok) {
      const details = (await discordResponse.text()).slice(0, 500);
      return json({ error: "Discord API error", status: discordResponse.status, details }, 502);
    }

    const messages = await discordResponse.json();
    if (!Array.isArray(messages)) return json({ error: "Unexpected Discord response" }, 502);

    const supabase = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const profileCache = new Map<string, string | null>();
    const records = [];

    for (const message of messages) {
      const discordUserId = String(message?.author?.id ?? "");
      const discordRecordId = String(message?.id ?? "");
      if (!discordUserId || !discordRecordId) continue;

      let userId = profileCache.get(discordUserId);
      if (userId === undefined) {
        const { data } = await supabase.from("profiles").select("id").eq("discord_id", discordUserId).maybeSingle();
        userId = data?.id ?? null;
        profileCache.set(discordUserId, userId);
      }

      records.push({
        user_id: userId,
        discord_user_id: discordUserId,
        discord_record_id: discordRecordId,
        record_kind: "message",
        record_payload: {
          channel_id: channelId,
          guild_id: message.guild_id ?? null,
          author: message.author?.global_name ?? message.author?.username ?? "Discord user",
          content: String(message.content ?? "").slice(0, 1800),
          jump_url: `https://discord.com/channels/${message.guild_id ?? "@me"}/${channelId}/${discordRecordId}`,
        },
        recorded_at: message.timestamp ?? new Date().toISOString(),
      });
    }

    if (records.length) {
      const { error } = await supabase.from("discord_records").upsert(records, {
        onConflict: "discord_record_id",
        ignoreDuplicates: true,
      });
      if (error) throw error;
    }

    return json({ ok: true, fetched: messages.length, stored: records.length, channel_id: channelId });
  } catch (error) {
    return json({ error: error instanceof Error ? error.message : "Unexpected sync error" }, 500);
  }
});
