#!/usr/bin/env python3
"""Inspect ketch's flat cache.db: concatenated `<16-hex key><JSON record>` blobs.

stdout = one line per entry, newest first, so plain pipes work:
  ketch-cache | head -n 5
  ketch-cache | grep -c github
stderr carries the summary (parsed/bad/TTL/sources) so it never pollutes a pipe.
Optional db path argument overrides ~/Library/Caches/ketch/cache.db.
"""
import collections, json, os, pathlib, re, sys, time

args = sys.argv[1:]
path = pathlib.Path(os.environ.get("KETCH_CACHE_DB",
                        str(pathlib.Path.home() / "Library/Caches/ketch/cache.db")))
if args:
    path = pathlib.Path(args[0])

data = path.read_bytes()
now = time.time()
rows, bad = [], 0

for m in re.finditer(rb"[0-9a-f]{16}\{", data):
    start = m.end() - 1
    depth = 0
    end = None
    for i in range(start, len(data)):
        c = data[i]
        if c == 0x7B:            # {
            depth += 1
        elif c == 0x7D:          # }
            depth -= 1
            if depth == 0:
                end = i + 1
                break
    chunk = data[start:end] if end else data[start:start + 4096]
    try:
        rec = json.loads(chunk)
    except Exception:
        bad += 1
        continue
    p = rec.get("p") or {}
    rows.append({"key": data[m.start():m.start() + 16].decode(), "t": rec.get("t") or 0,
                 "s": rec.get("s"), "url": p.get("url") or p.get("query") or "",
                 "title": p.get("title") or "", "bytes": len(chunk)})

rows.sort(key=lambda r: -r["t"])
ttl = 72 * 3600
alive = sum(1 for r in rows if now - r["t"] < ttl)
srcs = ", ".join(f"{k}={v}" for k, v in collections.Counter(r["s"] for r in rows).most_common())
sys.stderr.write(f"file={len(data)/1e6:.1f}MB parsed={len(rows)} bad={bad} "
                 f"unexpired(<{ttl // 3600}h)={alive} expired={len(rows)-alive}\nsources: {srcs}\n")

for r in rows:
    age = (now - r["t"]) / 3600
    print(f"{r['s']:<9} {age:7.1f}h {r['bytes']//1024:5d}KB {r['key']} {r['url'][:80]}")