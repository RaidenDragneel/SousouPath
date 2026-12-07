// SousouPath "Share data" page (Cloudflare Worker, free plan).
// Players open the page, paste the "SP1:..." line from the addon's Share data window and send it. No account.
//   GET  /         the page
//   POST /submit   the line(s): checked like the addon checks them, the newest version of each player is kept (KV)
//   GET  /export   every line kept, one per line, for tools/merge_reports.py (header "Authorization: Bearer <key>")
// Bindings (wrangler.toml): KV namespace SHARES; secret EXPORT_KEY (wrangler secret put EXPORT_KEY).

const MAX_REPORT = 30000;         // characters of one report (the addon's limit)
const MAX_BODY = 200000;          // characters of one submission
const PER_HOUR = 20;              // submissions per address per hour
const LINE = /SP1:(\w{1,12}):(\d{1,7}):([\w.,;:\/~\-]*)/g;

// a report: <quest>:a<zone>,<x>,<y>;f...;o<z>,<x>,<y>/...;m<A|N>;l<level>;n<note>, records separated by "~"
// (the note: letters and digits, every other byte as "-" and two hex digits, at most 120 bytes)
function valid(rep) {
  if (rep.length > MAX_REPORT) return false;
  if (rep === "") return true;
  const pt = /^(\d{1,5}),(\d{1,3}(\.\d)?),(\d{1,3}(\.\d)?)$/;
  const okPt = (s) => { const m = pt.exec(s); return m && +m[2] <= 100 && +m[4] <= 100; };
  const recs = rep.split("~");
  if (recs.length > 3000) return false;
  for (const rec of recs) {
    const m = /^(\d{1,7}):(.+)$/.exec(rec);
    if (!m) return false;
    for (const part of m[2].split(";")) {
      const k = part[0], v = part.slice(1);
      if (k === "a" || k === "f") { if (!okPt(v)) return false; }
      else if (k === "o") { const s = v.split("/"); if (s.length > 8 || !s.every(okPt)) return false; }
      else if (k === "m") { if (v !== "A" && v !== "N") return false; }
      else if (k === "l") { if (!/^\d{1,2}$/.test(v) || +v < 1 || +v > 60) return false; }
      else if (k === "n") { if (v.length > 360 || !/^([A-Za-z0-9]|-[0-9A-Fa-f]{2})+$/.test(v)) return false; }
      else return false;
    }
  }
  return true;
}

const PAGE = (msg) => `<!doctype html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>SousouPath - Share your data</title>
<style>body{font-family:system-ui,sans-serif;background:#0f1117;color:#e6e6e6;max-width:720px;margin:40px auto;padding:0 16px}
h1{color:#ffd100;font-size:22px}textarea{width:100%;height:160px;background:#1a1d27;color:#e6e6e6;border:1px solid #3d4258;border-radius:6px;padding:8px;font-family:monospace}
button{background:#7a1414;color:#fff;border:0;border-radius:6px;padding:10px 22px;font-size:15px;cursor:pointer;margin-top:10px}button:hover{background:#9a1c1c}
.msg{margin:14px 0;padding:10px;border-radius:6px;background:#1e2a1e}.small{color:#9aa0b4;font-size:13px}</style></head><body>
<h1>SousouPath - Share your data</h1>
<p>In the game: SousouPath window, <b>Share data</b>. The line is already selected: press <b>Ctrl+C</b>, paste it below and press <b>Send</b>.</p>
${msg ? `<div class="msg">${msg}</div>` : ""}
<form method="post" action="/submit"><textarea name="data" placeholder="SP1:..." required></textarea><br><button type="submit">Send</button></form>
<p class="small">The line holds only quest facts with their positions (where quest givers, turn-ins and objectives are, and quests that are not offered) and the notes you wrote on quests.
No items, gold, or character, guild or account names. It goes into the next version of SousouPath for every player. Thank you!</p>
</body></html>`;

const html = (body, status = 200) => new Response(body, { status, headers: { "content-type": "text/html; charset=utf-8" } });

export default {
  async fetch(req, env) {
    const url = new URL(req.url);
    if (req.method === "GET" && url.pathname === "/") return html(PAGE(""));

    if (req.method === "POST" && url.pathname === "/submit") {
      const ip = req.headers.get("cf-connecting-ip") || "?";
      const hour = Math.floor(Date.now() / 3600000);
      const rk = `ip:${ip}:${hour}`;
      const count = parseInt((await env.SHARES.get(rk)) || "0", 10);
      if (count >= PER_HOUR) return html(PAGE("Too many submissions from here: try again in an hour."), 429);
      await env.SHARES.put(rk, String(count + 1), { expirationTtl: 3700 });

      let text = "";
      const type = req.headers.get("content-type") || "";
      if (type.includes("form")) text = String((await req.formData()).get("data") || "");
      else text = await req.text();
      if (text.length > MAX_BODY) return html(PAGE("That is too long: paste only the line from the addon."), 413);

      let kept = 0, seen = 0;
      for (const m of text.matchAll(LINE)) {
        seen++;
        const [, cid, ver, rep] = m;
        if (rep === "" || !valid(rep)) continue;      // an empty line: nothing recorded yet
        const key = `r:${cid}`;
        const old = await env.SHARES.get(key, "json");
        if (old && old.v >= +ver) continue;
        await env.SHARES.put(key, JSON.stringify({ v: +ver, d: rep, at: Date.now() }));
        kept++;
      }
      if (seen === 0) return html(PAGE("No SousouPath line found. Copy the line that starts with SP1: from the Share data window."), 400);
      if (kept === 0 && [...text.matchAll(LINE)].every((m) => m[3] === "")) return html(PAGE("Nothing to share yet: play a bit with SousouPath first, then share again."));
      return html(PAGE(kept > 0 ? "Thanks for sharing! It goes into the next update for everyone."
        : "Received: nothing new compared with what you sent before. Thank you anyway!"));
    }

    if (req.method === "GET" && url.pathname === "/export") {
      if (!env.EXPORT_KEY || req.headers.get("authorization") !== `Bearer ${env.EXPORT_KEY}`) return new Response("no", { status: 403 });
      const lines = [];
      let cursor;
      do {
        const page = await env.SHARES.list({ prefix: "r:", cursor });
        for (const k of page.keys) {
          const r = await env.SHARES.get(k.name, "json");
          if (r) lines.push(`SP1:${k.name.slice(2)}:${r.v}:${r.d}`);
        }
        cursor = page.list_complete ? undefined : page.cursor;
      } while (cursor);
      return new Response(lines.join("\n") + "\n", { headers: { "content-type": "text/plain; charset=utf-8" } });
    }

    return new Response("not found", { status: 404 });
  },
};
