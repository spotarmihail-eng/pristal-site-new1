import json
import os
import sys
import urllib.error
import urllib.request
from pathlib import Path

TOKEN = os.environ.get("DISCORD_BOT_TOKEN", "").strip()
CHANNEL_ID = os.environ.get("DISCORD_CHANNEL_ID", "1486375854006206494").strip()
OUTPUT = Path("news.json")

if not TOKEN:
    print("DISCORD_BOT_TOKEN is not set; preserve the current news.json.")
    sys.exit(0)

url = f"https://discord.com/api/v10/channels/{CHANNEL_ID}/messages?limit=15"
request = urllib.request.Request(url, headers={"Authorization": f"Bot {TOKEN}", "User-Agent": "PristalNewsSync/1.0"})
try:
    with urllib.request.urlopen(request, timeout=20) as response:
        messages = json.loads(response.read().decode("utf-8"))
except urllib.error.HTTPError as error:
    detail = error.read().decode("utf-8", "replace")[:500]
    raise SystemExit(f"Discord API returned HTTP {error.code}: {detail}")
except Exception as error:
    raise SystemExit(f"Could not fetch Discord news: {error}")

items = []
for message in messages:
    content = (message.get("content") or "").strip()
    embeds = message.get("embeds") or []
    title = next((str(embed.get("title") or "").strip() for embed in embeds if embed.get("title")), "")
    if not content and embeds:
        content = " ".join(str(embed.get("description") or "").strip() for embed in embeds).strip()
    if not content and not title:
        continue
    author = (message.get("author") or {}).get("global_name") or (message.get("author") or {}).get("username") or "Pristal"
    items.append({
        "id": str(message.get("id", "")),
        "title": title or "Новость Pristal",
        "content": content[:1800],
        "author": author[:80],
        "created_at": message.get("timestamp")
    })

# Keep the latest messages first; Discord's API returns newest first.
OUTPUT.write_text(json.dumps(items, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
print(f"Saved {len(items)} Discord news items to {OUTPUT}")
