# Wateen connector for Claude

Lets Claude (claude.ai and the Claude app) read your Wateen data in any chat:
sleep, recovery, strain, steps, food, water, caffeine, workouts and journal for
the last 90 days.

It is a tiny server that runs in **your own free Cloudflare account**. Wateen
sends your last 90 days to it, protected by a private key that only your iPhone
and your server know. Claude reads it through three read-only tools:

| Tool | What Claude gets |
|---|---|
| `get_health_summary` | Profile, usual HRV and heart rate, averages, and one record per day for the last 1 to 90 days |
| `get_day` | Everything for one date, including each meal, workout and journal answer |
| `get_sync_status` | When your iPhone last sent data |

Claude can only read. It can't change anything in Wateen.

You don't need this for the quick route: **Settings > Claude > Ask Claude about
my data** sends a 7- or 30-day summary straight to the Claude app with no setup.

## Setup (about 10 minutes, all free)

The Cloudflare steps are easiest on a computer, but they work in Safari on the
iPhone too (turn the phone sideways for the code editor).

### 1. Make the worker

1. Sign up at [dash.cloudflare.com](https://dash.cloudflare.com/sign-up) (the free plan is enough; no card needed).
2. Go to **Workers & Pages** (under Compute) and tap **Create**, then **Create Worker** (the "Hello World" starter).
3. Name it `wateen` and tap **Deploy**.
4. Tap **Edit code**. Delete everything in `worker.js`, then paste the whole of
   [worker.js](https://raw.githubusercontent.com/kassemiero1/WATEEN-OPEN-SOURCE-/main/connector/worker.js)
   (open the link, select all, copy). Tap **Deploy**.

### 2. Give it storage

1. Go to **Storage & Databases > Workers KV** and tap **Create** (or Create namespace). Name it `wateen`.
2. Open your `wateen` worker, then **Settings > Bindings > Add > KV namespace**.
   Variable name: `WATEEN` (capitals). Namespace: `wateen`. Save.

### 3. Add your private key

1. In Wateen, open **Settings > Claude > Claude connector** and tap **Copy key**.
2. Back in the worker, open **Settings > Variables and Secrets > Add**.
   Type: **Secret**. Name: `WATEEN_KEY`. Value: paste the key. Tap **Deploy**.

### 4. Connect Wateen

1. Copy your worker's address from its overview page. It looks like
   `https://wateen.yourname.workers.dev`.
2. In Wateen > Settings > Claude connector, paste it under **Your server** and
   tap **Sync now**. You should see "Synced the last 90 days."

From then on Wateen syncs by itself when you open or leave the app (at most
every 30 minutes). Turn **Sync automatically** off to stop it.

### 5. Add it to Claude

1. In Wateen, tap **Copy connector link**.
2. In Claude (claude.ai in a browser or the Claude app), open **Settings >
   Connectors** and tap **Add custom connector**. Name: `Wateen`. URL: paste
   the link. Leave the advanced (OAuth) fields empty. Tap **Add**.
3. In a chat, make sure Wateen is switched on in the tools menu, then ask
   something like "How did I sleep this week, and what's hurting my recovery?"

Custom connectors depend on your Claude plan. If you don't see "Add custom
connector", the share route in Settings > Claude still works on any plan.

## Privacy

- Your data sits in your own Cloudflare account, in the KV store you made.
- The connector link contains your key. Anyone with it can read your data, so
  don't share the link. If it ever leaks, tap **Make a new key** in Wateen, put
  the new key in `WATEEN_KEY`, sync again and update the link in Claude.
- **Delete my data from the server** in Wateen wipes the copy on Cloudflare
  and turns automatic sync off.
- When Claude uses the tools, the numbers it reads become part of that chat,
  like anything else you tell Claude.

## Free plan limits

Cloudflare's free plan allows 100,000 requests and 1,000 KV writes a day.
Wateen writes a few dozen times a day at most, so it never gets close.

## Checking it works

- Open `https://wateen.yourname.workers.dev` in Safari: it should say
  "Wateen connector is running."
- If Sync now says the key wasn't accepted, `WATEEN_KEY` doesn't match the key
  in Wateen. Copy it again and redeploy.
- If it says to add a KV binding, step 2 is missing or the variable name isn't
  exactly `WATEEN`.
