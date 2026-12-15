"""Curated thaw sound candidates (roblox-sfx skill format): toolbox details for hand-picked ids.

    python art/audio/build_thaw_candidates.py

Writes art/audio/thaw_sfx_candidates.json for emit_probe.py / pick.py. The order in each role is the
preference; Studio's IsLoaded + TimeLength gates decide.
"""

import json
import sys
from pathlib import Path

sys.path.insert(0, str(Path.home() / ".claude/skills/roblox-sfx/scripts"))
import find_sfx as F  # noqa: E402

ROLES = [
    dict(role="thaw_sizzle", query="ice crack and sizzle", kind="SoundEffect", min_len=2.0, max_len=60.0,
         volume=0.22, looped=True, ids=[9114858178, 9114858364, 9114542867, 4772620521, 9065756741]),
    dict(role="ice_crackle", query="ice crack", kind="SoundEffect", min_len=0.15, max_len=2.5,
         volume=0.3, looped=False, ids=[1571353871, 140692325552736, 76785701534748, 9114858583, 112737750172501]),
    dict(role="ice_shatter", query="ice break", kind="SoundEffect", min_len=0.3, max_len=3.5,
         volume=0.55, looped=False, ids=[9125610574, 104849421436739, 122218831341898, 109709695663318, 9118763343]),
]

out = {"spec": "art/audio/thaw_sfx_spec.json", "name": "thaw", "roles": []}
for r in ROLES:
    rows = F.fetch_details(r["ids"])
    byid = {row.get("id"): row for row in rows}
    cands = []
    for rank, i in enumerate(r["ids"]):
        row = byid.get(i)
        if row is None:
            print("missing details", i)
            continue
        c = dict(row)
        c["score"] = 20 - rank
        cands.append(c)
    rr = {k: v for k, v in r.items() if k != "ids"}
    rr["candidates"] = cands
    out["roles"].append(rr)

dest = Path(__file__).with_name("thaw_sfx_candidates.json")
dest.write_text(json.dumps(out, indent=1), encoding="utf-8")
for r in out["roles"]:
    print(r["role"])
    for c in r["candidates"]:
        print("  ", c.get("id"), (c.get("name") or "")[:50], c.get("listed_duration"), c.get("creator"), c.get("free"))
