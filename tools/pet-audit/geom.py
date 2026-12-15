"""Roblox primitive geometry for the pet audit (runs inside Blender's Python: numpy + mathutils).

All coordinates are Roblox pet space: x = pet's right, y = up, the pet faces -Z, studs.
A part dict is one entry of export.luau's dump (size, cframe, shape, mesh, ...).

Primitives reproduced exactly as Roblox draws them:
  Block                      box of Size
  Block + SpecialMesh Sphere ellipsoid filling Size (x mesh Scale, + mesh Offset)
  Cylinder                   axis along local X, length Size.X, diameter min(Size.Y, Size.Z)
  Ball                       sphere of diameter min(Size)
  Wedge                      full bottom (-Y) and back (+Z) faces, slope facing front (-Z) and up
"""

import math

import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree

ELL_SEG, ELL_RING = 48, 24
CYL_SEG = 48


def kind_of(p):
    mesh = p.get("mesh")
    if mesh:
        mt = mesh.get("meshType")
        if mt == "Sphere":
            return "ell"
        return "mesh:" + str(mt)
    shape = p.get("shape") or "Block"
    return {"Block": "block", "Cylinder": "cyl", "Wedge": "wedge", "Ball": "ball", "CornerWedge": "corner"}.get(shape, "block")


def frame(p):
    c = p["cframe"]
    pos = np.array(c[:3], dtype=float)
    rot = np.array(c[3:], dtype=float).reshape(3, 3)  # columns = right, up, back vectors
    half = np.array(p["size"], dtype=float) / 2.0
    offset = np.zeros(3)
    mesh = p.get("mesh")
    if mesh:
        half = half * np.array(mesh.get("scale", [1, 1, 1]), dtype=float)
        offset = np.array(mesh.get("offset", [0, 0, 0]), dtype=float)
    return pos, rot, half, offset


def local_mesh(kind, h):
    """verts (N,3), faces [tuple], smooth flags [bool] in the part's local frame."""
    if kind in ("ell", "ball"):
        if kind == "ball":
            r = float(min(h))
            h = np.array([r, r, r])
        verts = [(0.0, h[1], 0.0)]
        for i in range(1, ELL_RING):
            th = math.pi * i / ELL_RING
            for j in range(ELL_SEG):
                ph = 2 * math.pi * j / ELL_SEG
                verts.append((h[0] * math.sin(th) * math.cos(ph), h[1] * math.cos(th), h[2] * math.sin(th) * math.sin(ph)))
        verts.append((0.0, -h[1], 0.0))
        faces = []
        for j in range(ELL_SEG):
            faces.append((0, 1 + (j + 1) % ELL_SEG, 1 + j))
        for i in range(ELL_RING - 2):
            a = 1 + i * ELL_SEG
            b = a + ELL_SEG
            for j in range(ELL_SEG):
                faces.append((a + j, a + (j + 1) % ELL_SEG, b + (j + 1) % ELL_SEG, b + j))
        last = len(verts) - 1
        a = 1 + (ELL_RING - 2) * ELL_SEG
        for j in range(ELL_SEG):
            faces.append((last, a + j, a + (j + 1) % ELL_SEG))
        return np.array(verts), faces, [True] * len(faces)
    if kind == "cyl":
        r = float(min(h[1], h[2]))
        verts, faces, smooth = [], [], []
        for x in (-h[0], h[0]):
            for j in range(CYL_SEG):
                ph = 2 * math.pi * j / CYL_SEG
                verts.append((x, r * math.cos(ph), r * math.sin(ph)))
        for j in range(CYL_SEG):
            faces.append((j, (j + 1) % CYL_SEG, CYL_SEG + (j + 1) % CYL_SEG, CYL_SEG + j))
            smooth.append(True)
        base = len(verts)
        for x in (-h[0], h[0]):
            for j in range(CYL_SEG):
                ph = 2 * math.pi * j / CYL_SEG
                verts.append((x, r * math.cos(ph), r * math.sin(ph)))
        faces.append(tuple(range(base, base + CYL_SEG)))
        faces.append(tuple(range(base + CYL_SEG, base + 2 * CYL_SEG)))
        smooth += [False, False]
        return np.array(verts), faces, smooth
    if kind == "wedge":
        x, y, z = h
        verts = [(-x, -y, -z), (x, -y, -z), (x, -y, z), (-x, -y, z), (-x, y, z), (x, y, z)]
        faces = [(0, 1, 2, 3), (3, 2, 5, 4), (0, 4, 5, 1), (0, 3, 4), (1, 5, 2)]
        return np.array(verts, dtype=float), faces, [False] * 5
    # block (and unknown meshes drawn as their box)
    x, y, z = h
    verts = [(-x, -y, -z), (x, -y, -z), (x, y, -z), (-x, y, -z), (-x, -y, z), (x, -y, z), (x, y, z), (-x, y, z)]
    faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (2, 3, 7, 6), (1, 2, 6, 5), (0, 4, 7, 3)]
    return np.array(verts, dtype=float), faces, [False] * 6


def world_mesh(p):
    kind = kind_of(p)
    pos, rot, h, off = frame(p)
    v, f, s = local_mesh(kind, h)
    wv = (v + off) @ rot.T + pos
    return wv, f, s, kind


def _grid_quad(a, b, c, d, nu, nv, verts, faces):
    """bilinear grid over the quad a-b-c-d (a triangle when c == d)."""
    base = len(verts)
    for j in range(nv + 1):
        t = j / nv
        for i in range(nu + 1):
            s = i / nu
            verts.append((1 - t) * ((1 - s) * a + s * b) + t * ((1 - s) * d + s * c))
    for j in range(nv):
        for i in range(nu):
            k = base + j * (nu + 1) + i
            faces.append((k, k + 1, k + nu + 2, k + nu + 1))


def dense_mesh(p, step=0.05):
    """world mesh with vertices at most about `step` apart, for inside/outside component analysis."""
    kind = kind_of(p)
    pos, rot, h, off = frame(p)
    if kind in ("ell", "ball"):
        v, f, _ = local_mesh(kind, h)
    else:
        v, f = [], []

        def n_of(length):
            return int(min(60, max(1, math.ceil(length / step))))

        if kind == "cyl":
            r = float(min(h[1], h[2]))
            nl = n_of(2 * h[0])
            nr = n_of(r)
            for j in range(CYL_SEG):
                p0, p1 = 2 * math.pi * j / CYL_SEG, 2 * math.pi * (j + 1) / CYL_SEG
                e0 = np.array([0, r * math.cos(p0), r * math.sin(p0)])
                e1 = np.array([0, r * math.cos(p1), r * math.sin(p1)])
                xa, xb = np.array([-h[0], 0, 0]), np.array([h[0], 0, 0])
                _grid_quad(xa + e0, xb + e0, xb + e1, xa + e1, nl, 1, v, f)
                for x in (xa, xb):
                    _grid_quad(x + e0, x + e1, x, x, 1, nr, v, f)
        else:
            lv, lf, _ = local_mesh(kind, h)
            for face in lf:
                pts = [lv[k] for k in face]
                if len(pts) == 3:
                    pts.append(pts[2])
                a, b, c, d = pts
                _grid_quad(a, b, c, d, n_of(np.linalg.norm(b - a)), n_of(np.linalg.norm(d - a)), v, f)
        v = np.array(v, dtype=float)
    wv = (np.asarray(v) + off) @ rot.T + pos
    return wv, f


def inside(p, pts, eps=1e-4):
    """bool mask of world points strictly inside part p."""
    kind = kind_of(p)
    pos, rot, h, off = frame(p)
    q = (pts - pos) @ rot - off
    if kind == "ell":
        return ((q / h) ** 2).sum(axis=1) < 1 - eps
    if kind == "ball":
        r = min(h)
        return (q**2).sum(axis=1) < (r - eps) ** 2
    if kind == "cyl":
        r = min(h[1], h[2])
        return (np.abs(q[:, 0]) < h[0] - eps) & (q[:, 1] ** 2 + q[:, 2] ** 2 < (r - eps) ** 2)
    inbox = np.all(np.abs(q) < h - eps, axis=1)
    if kind == "wedge":
        return inbox & (q[:, 1] / h[1] < q[:, 2] / h[2] - eps)
    return inbox


def extents(p, axis):
    """half extent of the true shape along a world unit axis; returns (centre_along_axis, half)."""
    kind = kind_of(p)
    pos, rot, h, off = frame(p)
    centre = pos + rot @ off
    a = rot.T @ np.asarray(axis, dtype=float)
    if kind == "ell":
        half = math.sqrt(float(((a * h) ** 2).sum()))
    elif kind == "ball":
        half = float(min(h))
    elif kind == "cyl":
        r = min(h[1], h[2])
        half = abs(a[0]) * h[0] + r * math.sqrt(max(0.0, 1 - a[0] ** 2))
    elif kind == "wedge":
        v, _, _ = local_mesh("wedge", h)
        proj = v @ a
        c = float(np.dot(centre, axis))
        return c + float(proj.min()), c + float(proj.max())
    else:
        half = float((np.abs(a) * h).sum())
    c = float(np.dot(centre, axis))
    return c - half, c + half


def box_corners(p):
    pos, rot, h, off = frame(p)
    full = np.array(p["size"], dtype=float) / 2.0
    signs = np.array([[sx, sy, sz] for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)], dtype=float)
    return (signs * full) @ rot.T + pos


def surface_area(kind, h):
    if kind in ("ell", "ball"):
        if kind == "ball":
            r = min(h)
            return 4 * math.pi * r * r
        a, b, c = h
        pp = 1.6075
        return 4 * math.pi * (((a * b) ** pp + (a * c) ** pp + (b * c) ** pp) / 3) ** (1 / pp)
    if kind == "cyl":
        r = min(h[1], h[2])
        return 2 * math.pi * r * (2 * h[0]) + 2 * math.pi * r * r
    x, y, z = 2 * h
    if kind == "wedge":
        return x * z + x * y + x * math.hypot(y, z) + y * z
    return 2 * (x * y + y * z + x * z)


def volume(kind, h):
    if kind == "ell":
        return 4 / 3 * math.pi * h[0] * h[1] * h[2]
    if kind == "ball":
        return 4 / 3 * math.pi * min(h) ** 3
    if kind == "cyl":
        r = min(h[1], h[2])
        return math.pi * r * r * 2 * h[0]
    v = 8 * h[0] * h[1] * h[2]
    return v / 2 if kind == "wedge" else v


def _grid(n):
    t = (np.arange(n) + 0.5) / n * 2 - 1
    u, v = np.meshgrid(t, t)
    return u.ravel(), v.ravel()


def surface_samples(p, density=0.0025, lo=150, hi=1600):
    """exact surface points and outward normals (world), plus area per sample."""
    kind = kind_of(p)
    pos, rot, h, off = frame(p)
    area = surface_area(kind, h)
    n = int(min(hi, max(lo, area / density)))
    pts, nrm = [], []
    if kind in ("ell", "ball"):
        if kind == "ball":
            r = min(h)
            h = np.array([r, r, r])
        i = np.arange(n) + 0.5
        phi = np.arccos(1 - 2 * i / n)
        th = math.pi * (1 + 5**0.5) * i
        u = np.stack([np.cos(th) * np.sin(phi), np.cos(phi), np.sin(th) * np.sin(phi)], axis=1)
        pts = u * h
        nrm = u / h
    elif kind == "cyl":
        r = min(h[1], h[2])
        side = 2 * math.pi * r * 2 * h[0]
        ns = max(40, int(n * side / area))
        nc = max(20, (n - ns) // 2)
        k = max(4, int(math.sqrt(ns / 3)))
        xs = np.linspace(-h[0], h[0], k)
        phs = np.linspace(0, 2 * math.pi, max(8, ns // k), endpoint=False)
        X, PH = np.meshgrid(xs, phs)
        X, PH = X.ravel(), PH.ravel()
        P = [np.stack([X, r * np.cos(PH), r * np.sin(PH)], 1)]
        N = [np.stack([0 * X, np.cos(PH), np.sin(PH)], 1)]
        g = max(4, int(math.sqrt(nc * 4 / math.pi)))
        a, b = _grid(g)
        keep = a * a + b * b <= 1
        a, b = a[keep] * r, b[keep] * r
        for sx in (-1, 1):
            P.append(np.stack([np.full_like(a, sx * h[0]), a, b], 1))
            N.append(np.tile([sx, 0, 0], (len(a), 1)))
        pts, nrm = np.concatenate(P), np.concatenate(N).astype(float)
    else:
        x, y, z = h
        faces = []  # (centre, axis_u, axis_v, normal, half_u, half_v)
        if kind == "wedge":
            faces.append(((0, -y, 0), (1, 0, 0), (0, 0, 1), (0, -1, 0), x, z))
            faces.append(((0, 0, z), (1, 0, 0), (0, 1, 0), (0, 0, 1), x, y))
            L = math.hypot(y, z)
            faces.append(((0, 0, 0), (1, 0, 0), (0, y / L, z / L), (0, z / L, -y / L), x, L))
            for sx in (-1, 1):
                faces.append(((sx * x, 0, 0), (0, 1, 0), (0, 0, 1), (sx, 0, 0), y, z))
        else:
            for ax in range(3):
                for sg in (-1, 1):
                    c = [0, 0, 0]
                    c[ax] = sg * h[ax]
                    u_ax, v_ax = [(1, 2), (0, 2), (0, 1)][ax]
                    uu = [0, 0, 0]
                    uu[u_ax] = 1
                    vv = [0, 0, 0]
                    vv[v_ax] = 1
                    nn = [0, 0, 0]
                    nn[ax] = sg
                    faces.append((c, uu, vv, nn, h[u_ax], h[v_ax]))
        areas = np.array([4 * f[4] * f[5] for f in faces])
        P, N = [], []
        for f, fa in zip(faces, areas):
            g = max(3, int(math.sqrt(n * fa / areas.sum())))
            a, b = _grid(g)
            pp = np.array(f[0]) + np.outer(a * f[4], f[1]) + np.outer(b * f[5], f[2])
            if kind == "wedge" and abs(f[3][0]) == 1:
                keep = pp[:, 1] / y <= pp[:, 2] / z + 1e-9
                pp = pp[keep]
            P.append(pp)
            N.append(np.tile(f[3], (len(pp), 1)).astype(float))
        pts, nrm = np.concatenate(P), np.concatenate(N)
    nrm = nrm / np.linalg.norm(nrm, axis=1, keepdims=True)
    wp = (pts + off) @ rot.T + pos
    wn = nrm @ rot.T
    return wp, wn, area / max(1, len(wp))


def base_name(name):
    i = len(name)
    while i > 0 and name[i - 1].isdigit():
        i -= 1
    return name[:i] or name


class Part:
    def __init__(self, idx, p):
        self.i = idx
        self.p = p
        self.name = p["name"]
        self.base = base_name(p["name"])
        self.kind = kind_of(p)
        self.verts, faces, self.smooth, _ = world_mesh(p)
        pos, rot, h, off = frame(p)
        self.centre = pos + rot @ off
        # every primitive is convex: wind each face so its normal points away from the centre
        oriented = []
        for f in faces:
            pts = self.verts[list(f)]
            nrm = np.cross(pts[1] - pts[0], pts[2] - pts[0])
            if len(f) > 3 and np.linalg.norm(nrm) < 1e-12:
                nrm = np.cross(pts[2] - pts[0], pts[3] - pts[0])
            oriented.append(tuple(reversed(f)) if np.dot(nrm, pts.mean(axis=0) - self.centre) < 0 else tuple(f))
        self.faces = oriented
        self.bvh = BVHTree.FromPolygons([Vector(v) for v in self.verts], self.faces, all_triangles=False)
        self.lo = self.verts.min(axis=0)
        self.hi = self.verts.max(axis=0)
        self.rot = rot
        self.half = h
        self.vol = volume(self.kind, h)
        self.area = surface_area(self.kind, h)
        # dense welded mesh (vertices <= ~0.05 stud apart) for inside/outside and component analysis
        dv, df = dense_mesh(p)
        _, first, inv = np.unique(np.round(dv, 5), axis=0, return_index=True, return_inverse=True)
        inv = inv.reshape(-1)
        self.dverts = dv[first]
        adj = [set() for _ in range(len(self.dverts))]
        for f in df:
            ids = [int(inv[k]) for k in f]
            for a, b in zip(ids, ids[1:] + ids[:1]):
                if a != b:
                    adj[a].add(b)
                    adj[b].add(a)
        self.adj = adj
        self._samples = None

    def samples(self):
        if self._samples is None:
            self._samples = surface_samples(self.p)
        return self._samples

    def shape_matrix(self):
        h = self.half
        if self.kind == "cyl":
            r = min(h[1], h[2])
            h = np.array([h[0], r, r])
        return self.rot @ np.diag(h**2) @ self.rot.T


def _min_dist(a, b, cap):
    best = None
    for v in a.dverts:
        hit = b.bvh.find_nearest(Vector(v), cap)
        if hit[0] is not None and (best is None or hit[3] < best):
            best = hit[3]
            if best < 1e-4:
                return best
    return best


def _components(part, outside_mask):
    seen = np.zeros(len(part.dverts), dtype=bool)
    comps = []
    for s in np.nonzero(outside_mask)[0]:
        if seen[s]:
            continue
        stack = [s]
        seen[s] = True
        comp = []
        while stack:
            v = stack.pop()
            comp.append(v)
            for w in part.adj[v]:
                if outside_mask[w] and not seen[w]:
                    seen[w] = True
                    stack.append(w)
        comps.append(comp)
    return comps


def analyse(parts_json, gap_tol=0.05, coincident_tol=0.01, coincident_dot=0.99):
    """geometry facts for one model (normal variant)."""
    parts = [Part(i, p) for i, p in enumerate(parts_json)]
    n = len(parts)
    touching = {i: set() for i in range(n)}
    nearest_gap = {i: None for i in range(n)}
    pass_through = []
    coincident = []
    for i in range(n):
        A = parts[i]
        for j in range(i + 1, n):
            B = parts[j]
            if np.any(A.lo > B.hi + gap_tol + 0.01) or np.any(B.lo > A.hi + gap_tol + 0.01):
                continue
            overlap = len(A.bvh.overlap(B.bvh)) > 0
            a_in_b = inside(B.p, A.dverts)
            b_in_a = inside(A.p, B.dverts)
            contact = overlap or a_in_b.any() or b_in_a.any()
            if not contact:
                d1 = _min_dist(A, B, gap_tol + 0.2)
                d2 = _min_dist(B, A, gap_tol + 0.2)
                ds = [d for d in (d1, d2) if d is not None]
                d = min(ds) if ds else None
                for k in (i, j):
                    if d is not None and (nearest_gap[k] is None or d < nearest_gap[k]):
                        nearest_gap[k] = d
                if d is not None and d <= gap_tol:
                    contact = True
            else:
                nearest_gap[i] = 0.0
                nearest_gap[j] = 0.0
            if contact:
                touching[i].add(j)
                touching[j].add(i)
            if overlap:
                # the smaller part passing all the way through the larger one
                small, big, mask = (A, B, a_in_b) if A.vol <= B.vol else (B, A, b_in_a)
                comps = _components(small, ~mask)
                sig = []
                for comp in comps:
                    if len(comp) < max(3, 0.02 * len(small.dverts)):
                        continue
                    prot = 0.0
                    for v in comp:
                        hit = big.bvh.find_nearest(Vector(small.dverts[v]))
                        if hit[0] is not None:
                            prot = max(prot, hit[3])
                    if prot >= 0.03:
                        sig.append({"verts": len(comp), "protrusion": round(prot, 3)})
                if len(sig) >= 2:
                    pass_through.append({"part": small.name, "through": big.name, "pieces": sig})
            if contact:
                # coincident (same-facing, nearly identical) surfaces = z-fighting risk
                best = None
                for X, Y in ((A, B), (B, A)):
                    pts, nrm, da = X.samples()
                    hits = 0
                    for pt, nn in zip(pts, nrm):
                        loc, fn, _, d = Y.bvh.find_nearest(Vector(pt), coincident_tol)
                        if loc is not None and d <= coincident_tol and Vector(nn).dot(fn) > coincident_dot:
                            hits += 1
                    area = hits * da
                    if hits and (best is None or area > best["area"]):
                        best = {"a": X.name, "b": Y.name, "area": round(area, 4), "share": round(hits / len(pts), 3)}
                if best and best["area"] >= 0.002:
                    coincident.append(best)
    # cylinders: how much of each flat end is outside every other part (a cut end left in view)
    cyl_ends = []
    for P in parts:
        if P.kind != "cyl":
            continue
        pts, nrm, _ = P.samples()
        local_n = nrm @ P.rot
        others = [Q for Q in parts if Q is not P and not (np.any(Q.lo > P.hi) or np.any(P.lo > Q.hi))]
        hidden = np.zeros(len(pts), dtype=bool)
        for Q in others:
            hidden |= inside(Q.p, pts, eps=-0.002)
        ends = {}
        for sign, key in ((-1, "end_minus_x"), (1, "end_plus_x")):
            cap = local_n[:, 0] * sign > 0.99
            ends[key] = round(float((~hidden[cap]).mean()) if cap.any() else 0.0, 3)
        cyl_ends.append({"part": P.name, **ends})
    # connectivity from Body
    body = next((k for k, P in enumerate(parts) if P.name == "Body"), 0)
    comp_of = [-1] * n
    groups = []
    for s in range(n):
        if comp_of[s] >= 0:
            continue
        stack, g = [s], []
        comp_of[s] = len(groups)
        while stack:
            k = stack.pop()
            g.append(k)
            for m in touching[k]:
                if comp_of[m] < 0:
                    comp_of[m] = len(groups)
                    stack.append(m)
        groups.append(g)
    floating = []
    main = [k for k in range(n) if comp_of[k] == comp_of[body]]
    for g in groups:
        if comp_of[body] == comp_of[g[0]]:
            continue
        # distance from this group to the body chain (up to 1 stud)
        gap = None
        for a in g:
            for b in main:
                for X, Y in ((parts[a], parts[b]), (parts[b], parts[a])):
                    if np.any(X.lo > Y.hi + 1.0) or np.any(Y.lo > X.hi + 1.0):
                        continue
                    d = _min_dist(X, Y, 1.0)
                    if d is not None and (gap is None or d < gap):
                        gap = d
        floating.append({"parts": [parts[k].name for k in g], "gap_to_body_chain": None if gap is None else round(gap, 3)})
    # extents in the model frame (pivot frame applied by caller)
    lo = np.array([math.inf] * 3)
    hi = -lo
    for P in parts:
        for ax in range(3):
            e = np.zeros(3)
            e[ax] = 1
            a, b = extents(P.p, e)
            lo[ax] = min(lo[ax], a)
            hi[ax] = max(hi[ax], b)
    ground = []
    below = []
    for P in parts:
        a, _ = extents(P.p, [0, 1, 0])
        if a < lo[1] + 0.03:
            ground.append(P.name)
        if a < -0.01:
            below.append({"part": P.name, "depth": round(-a, 3)})
    # left/right symmetry of paired features, mirrored across the local mid-plane of the nearest
    # Head (face parts on a turned head) or of the Body (everything else)
    anchors = [P for P in parts if P.base == "Head"]
    body_part = parts[body]

    def anchor_of(P):
        best, bd = body_part, float(np.linalg.norm(P.centre - body_part.centre))
        for H in anchors:
            d = float(np.linalg.norm(P.centre - H.centre))
            if d < bd:
                best, bd = H, d
        return best

    def local(P, A):
        return A.rot.T @ (P.centre - A.centre)

    pairs, unpaired = [], []
    used = set()
    M = np.diag([-1.0, 1.0, 1.0])
    for P in parts:
        if P.i in used:
            continue
        A = anchor_of(P)
        lp = local(P, A)
        if lp[0] <= 0.03:
            continue
        mirrored = lp * np.array([-1, 1, 1])
        cands = [Q for Q in parts if Q.base == P.base and Q.kind == P.kind and Q.i not in used and Q is not P and local(Q, A)[0] < -0.03]
        if not cands:
            unpaired.append({"part": P.name, "x": round(float(lp[0]), 3), "anchor": A.name})
            continue
        Q = min(cands, key=lambda Q: float(np.linalg.norm(local(Q, A) - mirrored)))
        used.add(Q.i)
        used.add(P.i)
        off = float(np.linalg.norm(local(Q, A) - mirrored))
        SA = M @ (A.rot.T @ P.shape_matrix() @ A.rot) @ M
        SB = A.rot.T @ Q.shape_matrix() @ A.rot
        sdiff = float(np.linalg.norm(SA - SB) / max(1e-6, np.linalg.norm(SB)))
        pairs.append({"right": P.name, "left": Q.name, "anchor": A.name, "offset": round(off, 3), "shape_diff": round(sdiff, 3)})
    for Q in parts:
        if Q.i in used:
            continue
        A = anchor_of(Q)
        lq = local(Q, A)
        if lq[0] < -0.03:
            unpaired.append({"part": Q.name, "x": round(float(lq[0]), 3), "anchor": A.name})
    return {
        "bbox_lo": [round(float(x), 4) for x in lo],
        "bbox_hi": [round(float(x), 4) for x in hi],
        "floating": floating,
        "pass_through": pass_through,
        "coincident": coincident,
        "ground_contact": ground,
        "below_ground": below,
        "pairs": pairs,
        "unpaired": unpaired,
        "cyl_ends": cyl_ends,
        "body_centre_x": round(float(body_part.centre[0]), 3),
        "nearest_gap": {parts[k].name: (round(v, 3) if v is not None else None) for k, v in nearest_gap.items()},
    }
