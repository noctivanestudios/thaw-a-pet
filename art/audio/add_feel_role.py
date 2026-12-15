"""Add (or refresh) single roles in feel_sfx_candidates.json without re-querying every role.

    python art/audio/add_feel_role.py music_event [role ...]

Builds each named role from build_feel_candidates.py (ACTIONS or MUSIC) with every id already listed
in feel_sfx_candidates.json claimed, so the new role's candidates stay disjoint from every other
role's. Then regenerate the probe:
    python ~/.claude/skills/roblox-sfx/scripts/emit_probe.py art/audio/feel_sfx_candidates.json --out art/audio/feel_probe
"""

from __future__ import annotations

import json
import sys
from pathlib import Path

HERE = Path(__file__).parent
sys.path.insert(0, str(HERE))
import build_feel_candidates as B  # noqa: E402


def main(names: list[str]) -> int:
    path = HERE / "feel_sfx_candidates.json"
    feel = json.loads(path.read_text(encoding="utf-8"))
    wanted = [r for r in B.ACTIONS + B.MUSIC if r["role"] in names]
    missing = set(names) - {r["role"] for r in wanted}
    if missing:
        raise SystemExit(f"unknown roles: {sorted(missing)}")
    claimed: set[int] = set()
    for role in feel["roles"]:
        if role["role"] in names:
            continue
        for c in role["candidates"]:
            claimed.add(int(c["id"]))
    built = B.build(wanted, 5, claimed)
    by_role = {r["role"]: r for r in built}
    roles = [by_role.pop(r["role"], r) for r in feel["roles"]]
    roles.extend(by_role.values())
    feel["roles"] = roles
    path.write_text(json.dumps(feel, indent=1), encoding="utf-8", newline="\n")
    print(f"roles now {len(roles)}; built {[(r['role'], len(r['candidates'])) for r in built]}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
