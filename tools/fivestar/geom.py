"""Box and wedge fitting for the five-star import (pure Python, no numpy).

Pet space is Roblox's: x right, y up, the pet faces -Z. Blender scenes use X right, Y front, Z up,
so a Blender point (x, y, z) is the pet-space point (x, z, -y).

A part is (shape, centre, rot, size): rot is a 3x3 rotation as three column vectors (right, up, back),
the layout of a Roblox CFrame's rotation. A Wedge follows Roblox: full bottom (-Y) and back (+Z)
faces, its slope faces forwards (-Z) and up.
"""

import math

EPS = 2e-4  # studs: how far a vertex may sit from the fitted shape's corner


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def mul(a, k):
    return (a[0] * k, a[1] * k, a[2] * k)


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def length(a):
    return math.sqrt(dot(a, a))


def unit(a):
    n = length(a)
    return (a[0] / n, a[1] / n, a[2] / n)


def b2r(v):
    return (v[0], v[2], -v[1])


def apply(rot, v):
    """rot (columns) times v."""
    return add(add(mul(rot[0], v[0]), mul(rot[1], v[1])), mul(rot[2], v[2]))


def local(rot, v):
    """rot transposed times v."""
    return (dot(rot[0], v), dot(rot[1], v), dot(rot[2], v))


def det(rot):
    return dot(rot[0], cross(rot[1], rot[2]))


def matrix_rot(m):
    """Pet-space rotation (columns) of a Blender 4x4 world matrix (rows), scale removed."""
    cols_b = [unit((m[0][j], m[1][j], m[2][j])) for j in range(3)]
    # R_pet = C^T R_blender C: the pet x, y, z axes are Blender x, z, -y
    cols = [b2r(cols_b[0]), b2r(cols_b[2]), mul(b2r(cols_b[1]), -1)]
    return cols


def newell(pts):
    n = (0.0, 0.0, 0.0)
    for i, a in enumerate(pts):
        b = pts[(i + 1) % len(pts)]
        n = add(n, ((a[1] - b[1]) * (a[2] + b[2]), (a[2] - b[2]) * (a[0] + b[0]), (a[0] - b[0]) * (a[1] + b[1])))
    return unit(n)


def closest_frame(axes, hint):
    """Orders and signs three orthonormal `axes` so they line up best with the columns of `hint`."""
    best, score = None, -1e9
    import itertools

    for perm in itertools.permutations(range(3)):
        cols = []
        s = 0.0
        for i, j in enumerate(perm):
            d = dot(axes[j], hint[i])
            cols.append(axes[j] if d >= 0 else mul(axes[j], -1))
            s += abs(d)
        if det(cols) < 0:
            # flip the axis that agrees least with its hint
            k = min(range(3), key=lambda i: abs(dot(cols[i], hint[i])))
            cols[k] = mul(cols[k], -1)
            s -= 2 * abs(dot(cols[k], hint[k]))
        if s > score:
            best, score = cols, s
    return best


def box_corners(centre, rot, size, shape="Block"):
    h = mul(size, 0.5)
    if shape == "Wedge":
        local_pts = [(-1, -1, -1), (1, -1, -1), (1, -1, 1), (-1, -1, 1), (-1, 1, 1), (1, 1, 1)]
    else:
        local_pts = [(sx, sy, sz) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
    return [add(centre, apply(rot, (p[0] * h[0], p[1] * h[1], p[2] * h[2]))) for p in local_pts]


def corner_error(pts, corners):
    """Largest distance from a vertex to its nearest corner, and from a corner to its nearest vertex."""
    worst = 0.0
    for p in pts:
        worst = max(worst, min(length(sub(p, c)) for c in corners))
    for c in corners:
        worst = max(worst, min(length(sub(p, c)) for p in pts))
    return worst


def fit_box(pts, faces, hint):
    normals = [newell([pts[i] for i in f]) for f in faces]
    a1 = normals[0]
    a2 = next(n for n in normals if abs(dot(n, a1)) < 0.5)
    a2 = unit(sub(a2, mul(a1, dot(a2, a1))))
    a3 = cross(a1, a2)
    rot = closest_frame([a1, a2, a3], hint)
    loc = [local(rot, p) for p in pts]
    lo = [min(v[i] for v in loc) for i in range(3)]
    hi = [max(v[i] for v in loc) for i in range(3)]
    size = tuple(hi[i] - lo[i] for i in range(3))
    centre = apply(rot, tuple((hi[i] + lo[i]) / 2 for i in range(3)))
    err = corner_error(pts, box_corners(centre, rot, size))
    return ("Block", centre, rot, size, err)


def fit_wedge(pts, faces, hint):
    tri = [f for f in faces if len(f) == 3]
    if len(tri) != 2:
        raise ValueError("wedge without two triangles")
    t = [pts[i] for i in tri[0]]
    # the right angle of the side triangle: bottom-back edge of the wedge
    best = None
    for k in range(3):
        r, a, b = t[k], t[(k + 1) % 3], t[(k + 2) % 3]
        c = abs(dot(unit(sub(a, r)), unit(sub(b, r))))
        if best is None or c < best[0]:
            best = (c, r, a, b)
    _, r, a, b = best
    other = [pts[i] for i in tri[1]]
    candidates = []
    for top, front in ((a, b), (b, a)):
        y = unit(sub(top, r))
        z = unit(sub(r, front))
        x = cross(y, z)
        candidates.append([x, y, z])
    rot = max(candidates, key=lambda R: sum(dot(R[i], hint[i]) for i in range(3)))
    loc = [local(rot, p) for p in pts]
    lo = [min(v[i] for v in loc) for i in range(3)]
    hi = [max(v[i] for v in loc) for i in range(3)]
    size = tuple(hi[i] - lo[i] for i in range(3))
    centre = apply(rot, tuple((hi[i] + lo[i]) / 2 for i in range(3)))
    err = corner_error(pts, box_corners(centre, rot, size, "Wedge"))
    del other
    return ("Wedge", centre, rot, size, err)


def fit(obj):
    """(shape, centre, rot, size, err) of one extracted mesh object, in pet space (studs as drawn)."""
    pts = [b2r(v) for v in obj["verts"]]
    hint = matrix_rot(obj["matrix"])
    n, f = len(pts), obj["faces"]
    if n == 8 and len(f) == 6 and all(len(x) == 4 for x in f):
        return fit_box(pts, f, hint)
    if n == 6 and len(f) == 5:
        return fit_wedge(pts, f, hint)
    raise ValueError(f"{obj['name']}: {n} vertices and {len(f)} faces is neither a box nor a wedge")


def axis_angle(rot):
    """Rotation vector (axis times angle, radians) of a rotation given as columns (via a unit
    quaternion, Shepperd's method: stable near 0 and 180 degrees)."""
    m = [[rot[j][i] for j in range(3)] for i in range(3)]  # m[i][j] = rot[j][i]
    tr = m[0][0] + m[1][1] + m[2][2]
    if tr > 0:
        s = math.sqrt(tr + 1.0) * 2
        w, x, y, z = 0.25 * s, (m[2][1] - m[1][2]) / s, (m[0][2] - m[2][0]) / s, (m[1][0] - m[0][1]) / s
    elif m[0][0] > m[1][1] and m[0][0] > m[2][2]:
        s = math.sqrt(1.0 + m[0][0] - m[1][1] - m[2][2]) * 2
        w, x, y, z = (m[2][1] - m[1][2]) / s, 0.25 * s, (m[0][1] + m[1][0]) / s, (m[0][2] + m[2][0]) / s
    elif m[1][1] > m[2][2]:
        s = math.sqrt(1.0 + m[1][1] - m[0][0] - m[2][2]) * 2
        w, x, y, z = (m[0][2] - m[2][0]) / s, (m[0][1] + m[1][0]) / s, 0.25 * s, (m[1][2] + m[2][1]) / s
    else:
        s = math.sqrt(1.0 + m[2][2] - m[0][0] - m[1][1]) * 2
        w, x, y, z = (m[1][0] - m[0][1]) / s, (m[0][2] + m[2][0]) / s, (m[1][2] + m[2][1]) / s, 0.25 * s
    if w < 0:
        w, x, y, z = -w, -x, -y, -z
    n = math.sqrt(x * x + y * y + z * z)
    if n < 1e-12:
        return (0.0, 0.0, 0.0)
    angle = 2 * math.atan2(n, w)
    return (x / n * angle, y / n * angle, z / n * angle)


def from_axis_angle(v):
    angle = length(v)
    if angle < 1e-12:
        return [(1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0)]
    x, y, z = unit(v)
    c, s = math.cos(angle), math.sin(angle)
    t = 1 - c
    m = [
        [t * x * x + c, t * x * y - s * z, t * x * z + s * y],
        [t * x * y + s * z, t * y * y + c, t * y * z - s * x],
        [t * x * z - s * y, t * y * z + s * x, t * z * z + c],
    ]
    return [(m[0][j], m[1][j], m[2][j]) for j in range(3)]


def roblox_rot(components):
    """Columns of a Roblox CFrame's rotation from GetComponents() (x, y, z, R00 .. R22)."""
    r = components[3:]
    return [(r[0], r[3], r[6]), (r[1], r[4], r[7]), (r[2], r[5], r[8])]
