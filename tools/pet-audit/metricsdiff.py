"""Geometry facts of two pet-audit runs side by side, for the species both have.

  python metricsdiff.py <before/metrics.json> <after/metrics.json> [--ids a,b]

Per species: parts, primitives (every part must stay Block or Wedge), pass-throughs with a real
second piece, coincident surfaces, floating groups, hidden parts, symmetry offsets and unpaired
off-centre parts. A line is printed for each species where a count grew or a new pass-through or
coincident pair appeared; the totals line counts the species compared and the ones that got worse.
Everything printed is a measurement, never a verdict.
"""

import argparse
import json


def facts(m):
    co = m.get("coincident_surfaces") or []
    return {
        "parts": m["parts"],
        "prims": {k for k in m["primitives"]},
        "pass": {(p["part"], p["through"]) for p in m["pass_through"]},
        "coin": {(c.get("a"), c.get("b")) for c in co} if co and isinstance(co[0], dict) else set(map(str, co)),
        "float": len(m.get("floating") or []),
        "hidden": set(m.get("hidden_parts") or []),
        "sym": len(m.get("symmetry_offsets") or []),
        "unpaired": len(m.get("unpaired_offcentre") or []),
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("before")
    ap.add_argument("after")
    ap.add_argument("--ids")
    a = ap.parse_args()
    B = json.load(open(a.before, encoding="utf-8"))["species"]
    A = json.load(open(a.after, encoding="utf-8"))["species"]
    ids = [x for x in (a.ids.split(",") if a.ids else A) if x in A and x in B]
    worse = []
    bad_prims = []
    for sid in ids:
        b, f = facts(B[sid]), facts(A[sid])
        if not f["prims"] <= {"block", "wedge"}:
            bad_prims.append(sid)
        notes = []
        if f["parts"] != b["parts"]:
            notes.append(f"parts {b['parts']} -> {f['parts']}")
        new_pass = f["pass"] - b["pass"]
        if new_pass:
            notes.append("new pass-through " + ", ".join(f"{x} through {y}" for x, y in sorted(new_pass)))
        new_coin = f["coin"] - b["coin"]
        if new_coin:
            notes.append(f"new coincident {sorted(new_coin)}")
        for k in ("float", "sym", "unpaired"):
            if f[k] > b[k]:
                notes.append(f"{k} {b[k]} -> {f[k]}")
        new_hidden = f["hidden"] - b["hidden"]
        if new_hidden:
            notes.append(f"newly hidden {sorted(new_hidden)}")
        gone = (b["pass"] - f["pass"]) | {("coincident", str(x)) for x in b["coin"] - f["coin"]}
        if notes:
            worse.append(sid)
            print(f"{sid}: " + "; ".join(notes))
        elif gone:
            print(f"{sid}: better ({len(gone)} pass-through/coincident gone)")
    print(f"compared {len(ids)}; worse {len(worse)}: {','.join(worse)}; non Block/Wedge: {','.join(bad_prims) or 'none'}")


if __name__ == "__main__":
    main()
