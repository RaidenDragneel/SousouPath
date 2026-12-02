# SousouPath "Share data" page (Cloudflare Worker)

Online at https://sousoupath-share.sousoupath-wow.workers.dev

The page where players paste the line of the addon's **Share data** window. Free Cloudflare plan, no account needed
for the players. The addon shows its address (`SH.URL` in `UI/Share.lua`).

## Put it online (once, ~10 minutes)

1. Make a free account on https://dash.cloudflare.com and install Node.js (https://nodejs.org).
2. In this folder (`tools/share-worker`):
   ```
   npx wrangler login
   ```
   (The data store, KV "sousoupath-share-SHARES", already exists on the account: its id is in `wrangler.toml`.)
3. A secret key for downloading the data (only you know it):
   ```
   npx wrangler secret put EXPORT_KEY
   ```
4. Publish:
   ```
   npx wrangler deploy
   ```
   It prints the address, e.g. `https://sousoupath-share.<your-name>.workers.dev`. Open it in the browser to check it.
5. Put that address in `UI/Share.lua` (`SH.URL = "..."`).

## Collect the data for a release

```
python3 tools/merge_reports.py --worker https://sousoupath-share.<your-name>.workers.dev <EXPORT_KEY>
```
It downloads every line sent, checks them and merges them into `Data/Community.lua` (with the ones already there).

## Limits

20 submissions per address per hour; a line is at most 30,000 characters; each player's newest version is kept.
The free plan allows 100,000 requests and 1,000 writes a day.
