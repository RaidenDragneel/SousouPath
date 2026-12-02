#!/usr/bin/env python3
"""Merges the quest facts shared by the players into the next version of the addon: Data/Community.lua.

Reads SousouPath saved-variable files (WTF/Account/<account>/SavedVariables/SousouPath.lua: your own records and the
reports received from the other players) and text files with the "SP1:..." lines players posted from the "Share data"
window (e.g. the GitHub issues, copied into a file).
Every report is checked like the addon does (the same format, the same limits); the newest version of each
contributor is kept, together with the reports already in Data/Community.lua.

Quest notes are free text: the new ones are printed so you can read them before releasing. A note you do not want
in the addon goes into tools/notes_blocklist.txt as "<contributor code>:<quest id>" (one per line): it is removed
from that report (the rest of the report stays).

Usage: python3 tools/merge_reports.py SousouPath.lua shared.txt [more files ...]
       python3 tools/merge_reports.py --worker https://sousoupath-share.<name>.workers.dev <EXPORT_KEY> [files ...]
       (--worker: downloads every line sent to the Share data page, tools/share-worker)
"""
import os
import re
import sys

from lupa.lua51 import LuaRuntime

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
OUT = os.path.join(ROOT, "Data", "Community.lua")
VALID = re.compile(r"^[\w.,;:/~\-]*$")
MAX_REPORT = 30000


def lua_str(s):
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"') + '"'


def current():
    """reports already shipped: code -> (version, text)"""
    out = {}
    if os.path.exists(OUT):
        for code, ver, text in re.findall(r'\{\s*"(\w+)",\s*(\d+),\s*"([^"]*)"\s*\}', open(OUT, encoding="utf-8").read()):
            out[code] = (int(ver), text)
    return out


def from_saved(path, lua):
    env = lua.eval("function(src) local f = assert(loadstring(src)); local t = {}; setfenv(f, t); f(); return t end")
    t = env(open(path, encoding="utf-8").read())
    db = t["SousouPathDB"]
    out = {}
    if db is None:
        return out
    encode = lua.eval("function(q) return OFA.Community.Encode(q) end")
    c = db["contrib"]
    if c is not None and c["id"]:
        out[c["id"]] = (int(c["v"] or 0), encode(c["q"]))
    s = db["sync"]
    if s is not None and s["reports"] is not None:
        for code, r in s["reports"].items():
            out[code] = (int(r["v"] or 0), r["d"] or "")
    return out


NOTE = re.compile(r"(;|:)n([A-Za-z0-9\-]+)(?=;|~|$)")
BLOCK = os.path.join(ROOT, "tools", "notes_blocklist.txt")


def note_text(v):
    return re.sub(r"-([0-9A-Fa-f]{2})", lambda m: chr(int(m.group(1), 16)), v).encode("latin-1").decode("utf-8", "replace")


def strip_notes(code, text, blocked):
    """the report without the blocked notes"""
    out = []
    for rec in text.split("~") if text else []:
        qid = rec.split(":", 1)[0]
        if "%s:%s" % (code, qid) in blocked:
            rec = NOTE.sub(lambda m: m.group(1) if m.group(1) == ":" else "", rec).replace(":;", ":")
            if rec.endswith(":"):
                continue
        out.append(rec)
    return "~".join(out)


def notes_of(text):
    for rec in text.split("~") if text else []:
        m = NOTE.search(rec)
        if m:
            yield rec.split(":", 1)[0], note_text(m.group(2))


def from_worker(url, key):
    import urllib.request
    req = urllib.request.Request(url.rstrip("/") + "/export", headers={"Authorization": "Bearer " + key})
    with urllib.request.urlopen(req, timeout=60) as r:
        return r.read().decode("utf-8")


def main(paths, extra_text=""):
    lua = LuaRuntime(unpack_returned_tuples=True)
    lua.execute("OFA = { Data = { quests = {} } }")
    src = open(os.path.join(ROOT, "Core", "Community.lua"), encoding="utf-8").read()
    lua.execute("local f = assert(loadstring(...)); f('SousouPath', OFA)", src)
    decode = lua.eval("function(s) return OFA.Community.Decode(s) ~= nil end")
    reports = current()
    before = dict(reports)
    blocked = set()
    if os.path.exists(BLOCK):
        blocked = {l.strip() for l in open(BLOCK, encoding="utf-8") if l.strip() and not l.startswith("#")}
    sources = [(p, None) for p in paths] + ([("worker", extra_text)] if extra_text else [])
    for p, text in sources:
        content = text if text is not None else open(p, encoding="utf-8", errors="replace").read()
        if "SousouPathDB" in content:
            got = from_saved(p, lua)
        else:
            got = {}
            for code, ver, text in re.findall(r"SP1:(\w+):(\d+):([\w.,;:/~\-]*)", content):
                if code not in got or got[code][0] < int(ver):
                    got[code] = (int(ver), text)
        for code, (ver, text) in got.items():
            if not re.match(r"^\w{1,12}$", code) or len(text) > MAX_REPORT or not VALID.match(text) or not decode(text):
                continue
            if code not in reports or reports[code][0] < ver:
                reports[code] = (ver, text)
    for code in list(reports):
        ver, text = reports[code]
        reports[code] = (ver, strip_notes(code, text, blocked))
    lines = [
        "-- GENERATED by tools/merge_reports.py from the reports shared by SousouPath players. DO NOT EDIT BY HAND.",
        "local _, OFA = ...",
        "-- { contributor code, version, report } (format: Core/Community.lua)",
        "OFA.CommunityReportList = {",
    ]
    for code in sorted(reports):
        ver, text = reports[code]
        lines.append("  { %s, %d, %s }," % (lua_str(code), ver, lua_str(text)))
    lines += ["}", "OFA.CommunityReports = {}",
              "for i, r in ipairs(OFA.CommunityReportList) do OFA.CommunityReports[i] = r[3] end", ""]
    open(OUT, "w", encoding="utf-8").write("\n".join(lines))
    print("reports: %d -> %s" % (len(reports), OUT))
    old = {(c, q, t) for c, (v, x) in before.items() for q, t in notes_of(x)}
    new = [(c, q, t) for c, (v, x) in sorted(reports.items()) for q, t in notes_of(x) if (c, q, t) not in old]
    if new:
        print("new notes to read (block one: add <code>:<quest> to tools/notes_blocklist.txt and run again):")
        for c, q, t in new:
            print("  %s:%s  %s" % (c, q, t))


if __name__ == "__main__":
    args = sys.argv[1:]
    worker_text = ""
    if len(args) >= 3 and args[0] == "--worker":
        worker_text = from_worker(args[1], args[2])
        print("downloaded: %d lines" % worker_text.count("SP1:"))
        args = args[3:]
    if not args and not worker_text:
        print(__doc__)
        sys.exit(1)
    main(args, worker_text)
