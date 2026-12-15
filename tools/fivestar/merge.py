"""Exact part merges for the five-star import (tools/fivestar/build.py).

A form above the part budget may only lose parts whose removal leaves the same geometry and paint:

- two Blocks of one motion group with the same look (colour, material, transparency, reflectance,
  role, finish, shadow, rig mark, one-sided reason, detached) whose union is itself a box (same
  rotation, same extent on two axes, touching or overlapping on the third) become that box;
- a part of the same look lying wholly inside a Block of its motion group is dropped.

Parts of different motion groups are never merged, so everything that moves on its own stays apart.
Nothing else is simplified: a form that still has too many parts is reported, not degraded.
"""

import itertools

import geom as G

TOL = 2e-4  # studs: float noise in the scenes


def look(p):
    return (
        p["color"],
        p["material"],
        p["transparency"],
        p["reflectance"],
        p["role"],
        p["finish"],
        p["shadow"],
        p["rig"],
        p["oneSided"],
        p["detached"],
    )


def _aligned(a, b):
    for axis in a["rot"]:
        if max(abs(G.dot(axis, other)) for other in b["rot"]) < 1 - 1e-6:
            return False
    return True


def _interval(p, axis):
    c = G.dot(p["centre"], axis)
    e = sum(abs(G.dot(p["rot"][k], axis)) * p["size"][k] / 2 for k in range(3))
    return c - e, c + e


def box_union(a, b):
    """The box a + b when it is exactly a box, else None (both Blocks, same rotation up to axis order)."""
    if a["shape"] != "Block" or b["shape"] != "Block" or not _aligned(a, b):
        return None
    lo, hi, differ = [], [], 0
    for axis in a["rot"]:
        la, ha = _interval(a, axis)
        lb, hb = _interval(b, axis)
        if abs(la - lb) <= TOL and abs(ha - hb) <= TOL:
            lo.append(la)
            hi.append(ha)
            continue
        differ += 1
        if lb > ha + TOL or la > hb + TOL:
            return None
        lo.append(min(la, lb))
        hi.append(max(ha, hb))
    if differ > 1:
        return None
    size = tuple(hi[k] - lo[k] for k in range(3))
    centre = G.apply(a["rot"], tuple((hi[k] + lo[k]) / 2 for k in range(3)))
    return centre, size


def inside(outer, inner):
    if outer["shape"] != "Block":
        return False
    for c in G.box_corners(inner["centre"], inner["rot"], inner["size"], inner["shape"]):
        q = G.local(outer["rot"], G.sub(c, outer["centre"]))
        if any(abs(q[k]) > outer["size"][k] / 2 + TOL for k in range(3)):
            return False
    return True


def _step(parts):
    for i, j in itertools.combinations(range(len(parts)), 2):
        a, b = parts[i], parts[j]
        if a["group"] != b["group"] or look(a) != look(b):
            continue
        union = box_union(a, b)
        if union:
            a["centre"], a["size"] = union
            a["unchanged"] = False
            del parts[j]
            return f"{a['name']}+{b['name']}"
        if inside(a, b):
            del parts[j]
            return f"{a['name']}>{b['name']}"
        if inside(b, a):
            del parts[i]
            return f"{b['name']}>{a['name']}"
    return None


def merge(form, budget):
    """Merges in place until the form fits `budget` or no exact merge is left; returns the merges."""
    done = []
    parts = form["parts"]
    while len(parts) > budget:
        step = _step(parts)
        if not step:
            break
        done.append(step)
    return done
