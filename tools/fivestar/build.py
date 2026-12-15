#!/usr/bin/env python3
"""Five-star pet forms: Blender scenes -> Luau data modules (src/shared/PetParts/FiveStarData).

    python tools/fivestar/build.py [--overrides FILE] [--override DIR | --override ID=FILE ...]
                                   [--report FILE] [--dry-run]

From the repository root. Reads one FiveStar scene per species (default
C:/Noctivane/Sandbox/thaw-a-pet/giant-review/Blender/FiveStar/<id>.blend; an --override directory
holding <id>.blend, ID=FILE, or an --overrides list of ID=FILE lines replaces that species' scene),
checks the Base scenes beside them against the live base forms (lune run
tools/fivestar/base_ref.luau), fits every mesh to a Roblox Block or Wedge, keeps each part's motion
group, merges parts only where the result is the same geometry (tools/fivestar/merge.py) and
rewrites the data modules. Deterministic: the same scenes give the same files. A form still above
PetBuilder.MAX_PARTS after merging is left out (the game keeps its procedural five-star look) and
listed in the report. An override that does not fit (too many parts, or a mesh that is not one box
or wedge, such as several boxes joined into one object) is reported and the species keeps its
default scene.

Needs Blender (--blender, $BLENDER or the default install path) and Lune (rokit.toml).
"""

import argparse
import hashlib
import json
import os
import pathlib
import subprocess
import sys
import tempfile

sys.dont_write_bytecode = True
HERE = pathlib.Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

import geom as G  # noqa: E402
import merge as M  # noqa: E402

REPO = HERE.parents[1]
DEFAULT_SOURCE = "C:/Noctivane/Sandbox/thaw-a-pet/giant-review/Blender/FiveStar"
DEFAULT_BLENDER = "C:/Program Files/Blender Foundation/Blender 5.3/blender.exe"
OUT_DIR = REPO / "src" / "shared" / "PetParts" / "FiveStarData"
MAX_PARTS = 40
FORMAT = 1
# data modules, one per rarity (keeps each module small and lets a tier load alone)
CHUNKS = ["common", "uncommon", "rare", "epic", "legendary", "mythic", "celestial", "transcendent", "divine"]
# role letters PetBuilder's applyVariant reads ("eye" and "shine" keep their colour, "fixed" tints less)
ROLE = {"b": "b", "s": "s", "a": "a", "eye": "e", "shine": "h", "fixed": "f"}
FINISH = {"neon": "n", "mark": "m", "solid": "o", "glass": "g", "shiny": "s"}


def log(msg):
    print(f"[fivestar] {msg}", flush=True)


# sources ------------------------------------------------------------------------------------------


def read_overrides(path):
    """ID=FILE lines (blank lines and # comments ignored); relative files resolve from the list."""
    items = []
    lst = pathlib.Path(path)
    for raw in lst.read_text(encoding="utf-8").splitlines():
        line = raw.split("#", 1)[0].strip()
        if not line:
            continue
        if "=" not in line:
            raise SystemExit(f"{path}: not ID=FILE: {raw}")
        sid, file = (x.strip() for x in line.split("=", 1))
        f = pathlib.Path(file)
        items.append(f"{sid}={f if f.is_absolute() else lst.parent / f}")
    return items


def resolve_sources(source, overrides):
    src = pathlib.Path(source)
    files = {p.stem: p for p in sorted(src.glob("*.blend"))}
    defaults = dict(files)
    replaced = {}
    for item in overrides or []:
        if "=" in item and not pathlib.Path(item).exists():
            sid, path = item.split("=", 1)
            p = pathlib.Path(path)
            if not p.is_file():
                raise SystemExit(f"override {sid}: no file {p}")
            files[sid] = replaced[sid] = p
        else:
            d = pathlib.Path(item)
            if not d.is_dir():
                raise SystemExit(f"override {item}: not a directory or ID=FILE")
            for p in sorted(d.glob("*.blend")):
                files[p.stem] = replaced[p.stem] = p
    return files, replaced, defaults


def run(cmd, **kw):
    res = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace", **kw)
    if res.returncode != 0:
        sys.stderr.write(res.stdout[-4000:] + res.stderr[-4000:])
        raise SystemExit(f"command failed ({res.returncode}): {' '.join(map(str, cmd[:4]))} ...")
    return res


def extract(blender, sources, tmp, label):
    """sources: [(species, file)]; returns species -> scene record (records come back in order)."""
    if not sources:
        return {}
    out = pathlib.Path(tmp) / f"{label}.json"
    cmd = [blender, "-b", "--factory-startup", "--disable-autoexec", "--python-exit-code", "1"]
    cmd += ["--python", str(HERE / "extract.py"), "--"]
    run(cmd + [str(out)] + [str(f) for _, f in sources])
    records = json.loads(out.read_text(encoding="utf-8"))
    assert len(records) == len(sources)
    return {sid: r for (sid, _), r in zip(sources, records)}


def live_base(tmp):
    out = pathlib.Path(tmp) / "live.json"
    run(["lune", "run", "tools/fivestar/base_ref.luau", str(out)], cwd=REPO)
    return {e["id"]: e for e in json.loads(out.read_text(encoding="utf-8"))["species"]}


# colours ------------------------------------------------------------------------------------------


def to_srgb(c):
    return c * 12.92 if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055


def hex_of(rgb):
    return "".join("%02X" % round(max(0.0, min(1.0, to_srgb(c))) * 255) for c in rgb[:3])


# live comparison ----------------------------------------------------------------------------------


def live_part(p):
    return (p["shape"], tuple(p["cframe"][:3]), G.roblox_rot(p["cframe"]), tuple(p["size"]))


def same_geometry(a, b, tol=2e-3):
    if a[0] != b[0]:
        return False
    return G.corner_error(G.box_corners(a[1], a[2], a[3], a[0]), G.box_corners(b[1], b[2], b[3], b[0])) <= tol


def check_base(scene, live):
    """Differences between a Base scene and the live base form, and the translation that maps the
    scene onto it (the pivot can move by a hair when the bounds were measured on another build)."""
    lp = {p["name"]: p for p in live["parts"]}
    fitted = {}
    for o in scene["objects"]:
        shape, c, rot, size, _ = G.fit(o)
        fitted[o["name"]] = (shape, c, rot, size, o)
    deltas = [G.sub(live_part(lp[n])[1], f[1]) for n, f in fitted.items() if n in lp]
    deltas.sort(key=lambda d: (round(d[0], 4), round(d[1], 4), round(d[2], 4)))
    offset = deltas[len(deltas) // 2] if deltas else (0.0, 0.0, 0.0)
    if G.length(offset) < 1e-4:
        offset = (0.0, 0.0, 0.0)
    diffs = []
    for n, (shape, c, rot, size, o) in fitted.items():
        p = lp.get(n)
        if not p:
            diffs.append(f"{n}: not in the game")
            continue
        if not same_geometry((shape, G.add(c, offset), rot, size), live_part(p)):
            diffs.append(f"{n}: geometry")
        if hex_of(o["swatch"]) != p["color"]:
            diffs.append(f"{n}: colour {hex_of(o['swatch'])} vs {p['color']}")
        if abs((1 - o["swatch"][3]) - p["transparency"]) > 2e-3:
            diffs.append(f"{n}: transparency")
    for n in lp:
        if n not in fitted:
            diffs.append(f"{n}: missing from the scene")
    return diffs, offset


# five-star form -----------------------------------------------------------------------------------


def material_of(o):
    if (o["shader"].get("strength") or 0) > 0 or o["props"].get("material") == "Neon":
        return "Neon"
    return "SmoothPlastic"


def form_of(sid, scene, live, offset, base_scene=None):
    scale = live["scale"]
    # The scenes' collection pivots were measured on an older build: a builder wing's hinge is the
    # live base pivot, moved only as far as the five-star scene moves it from the base scene.
    attrs = live["attributes"]
    drawn = {g["id"]: g["pivot"] for g in (base_scene or {}).get("groups", [])}
    lp = {p["name"]: p for p in live["parts"]}
    palette = {c.lstrip("#").upper(): k for k, c in zip(("b", "s", "a"), live["palette"])}
    wings = {p.get("rig") for p in live["parts"] if p.get("rig")}
    groups = []
    gindex = {}
    for g in scene["groups"]:
        gindex[g["id"]] = len(groups) + 1
        pivot = G.add(G.b2r(g["pivot"]), offset)
        hinge = attrs.get("Rig" + g["id"])
        if hinge and g["id"] in drawn:
            pivot = G.add(tuple(hinge), G.sub(G.b2r(g["pivot"]), G.b2r(drawn[g["id"]])))
        groups.append(
            {
                "id": g["id"],
                "kind": g["kind"],
                "parent": g["parent"],
                "pivot": G.mul(pivot, 1 / scale),
            }
        )
    for g in groups:
        g["parent"] = gindex.get(g["parent"], 0)
    parts = []
    for o in scene["objects"]:
        p = o["props"]
        shape, c, rot, size, err = G.fit(o)
        if err > 1e-3:
            raise SystemExit(f"{sid}/{o['name']}: not a clean {shape} (corner error {err:.4f})")
        c = G.add(c, offset)
        group = o["group"]
        if group not in gindex:
            raise SystemExit(f"{sid}/{o['name']}: outside every motion group")
        name = o["name"]
        base = lp.get(name)
        inherited = "original_order" in p
        unchanged = bool(base) and inherited and same_geometry((shape, c, rot, size), live_part(base))
        colour = hex_of(o["swatch"])
        if base and base["color"] == colour:
            # the scene stores colours as 8-bit swatches; a base part painted with a blend of two
            # colours keeps its exact live value
            exact = base["rgb"]
            if any(abs(c * 255 - round(c * 255)) > 1e-4 for c in exact):
                colour = ",".join(f"{c:.9g}" for c in exact)
        material = material_of(o)
        alpha = o["swatch"][3]
        role = p.get("role")
        if not role:
            role = palette.get(colour, "fixed")
            if name.startswith("Iris"):
                role = "eye"
            elif name.startswith("Glint"):
                role = "shine"
        finish = p.get("finish") or p.get("source_finish") or ("neon" if material == "Neon" else "")
        rig = p.get("rig") or p.get("source_rig") or ""
        if not rig and group in wings:
            rig = group  # a new feather in a builder wing flaps with it
        coat = o["shader"].get("coat") or 0
        reflect = p.get("reflectance")
        if reflect is None:
            reflect = round(coat / 2.5, 3)
        detached = bool(base and base.get("detached"))
        if not detached and not base:
            # a new mote of an existing drifting set (Dream Tapir's trail) drifts with it
            stem = name.split("__")[0].rstrip("0123456789")
            detached = any(q.get("detached") and q["name"].rstrip("0123456789") == stem for q in live["parts"])
        transparency = round(1 - alpha, 3) if alpha < 0.999 else 0
        unchanged = (
            unchanged
            and hex_of(o["swatch"]) == base["color"]
            and material == base["material"]
            and abs(transparency - base["transparency"]) <= 2e-3
            and abs(float(reflect) - base["reflectance"]) <= 2e-3
            and bool(o["shadow"]) == bool(base["castShadow"])
        )
        if unchanged:
            # A kept part: the game keeps the base's own part (PetParts/FiveStarForms.apply); the data
            # carries the base's numbers (the scene's float noise and its choice among a box's
            # equivalent frames would otherwise differ by a hair).
            shape, c, rot, size = live_part(base)
        parts.append(
            {
                "name": name,
                "shape": shape,
                "centre": G.mul(c, 1 / scale),
                "rot": rot,
                "size": G.mul(size, 1 / scale),
                "group": gindex[group],
                "color": colour,
                "material": material,
                "transparency": transparency,
                "reflectance": round(float(reflect), 3),
                "shadow": bool(o["shadow"]),
                "role": role,
                "finish": finish,
                "rig": rig,
                "oneSided": p.get("oneSided") or "",
                "detached": detached,
                "unchanged": unchanged,
            }
        )
    # Parts the form keeps from the base, exactly as the game builds them, come first and in the
    # game's order: the game's z-fight guard then only moves the new and changed parts.
    order = {p["name"]: i for i, p in enumerate(live["parts"])}
    kept = sorted((p for p in parts if p["unchanged"]), key=lambda p: order[p["name"]])
    parts = kept + [p for p in parts if not p["unchanged"]]
    rest = live["attributes"]
    return {
        "id": sid,
        "rarity": live["rarity"],
        "scale": scale,
        "rest": (rest["Width"] / scale, rest["Height"] / scale, rest["Length"] / scale),
        "groups": groups,
        "parts": parts,
        "wings": sorted(w for w in wings if w),
    }


# encoding -----------------------------------------------------------------------------------------


def num(x, places):
    s = f"{x:.{places}f}"
    if "." in s:
        s = s.rstrip("0").rstrip(".")
    if s in ("-0", ""):
        s = "0"
    return s


def vec(v, places=4):
    return ",".join(num(x, places) for x in v)


def encode(form):
    """One species as text: a header, one line per motion group, one line per part."""
    lines = [f"{FORMAT}|{vec(form['rest'])}|{','.join(form['wings'])}"]
    for g in form["groups"]:
        lines.append(f"g|{g['id']}|{g['kind']}|{g['parent']}|{vec(g['pivot'])}")
    for p in form["parts"]:
        rv = G.axis_angle(p["rot"])
        rot = "" if G.length(rv) < 1e-7 else vec(rv, 6)
        # the game rebuilds the part from the written numbers: they must give the same corners
        back = G.from_axis_angle(tuple(float(x) for x in rot.split(","))) if rot else G.from_axis_angle((0, 0, 0))
        size = tuple(float(x) for x in vec(p["size"]).split(","))
        centre = tuple(float(x) for x in vec(p["centre"]).split(","))
        drift = G.corner_error(
            G.box_corners(p["centre"], p["rot"], p["size"], p["shape"]),
            G.box_corners(centre, back, size, p["shape"]),
        )
        if drift > 5e-4:
            raise SystemExit(f"{form['id']}/{p['name']}: encoding moves a corner by {drift:.5f}")
        flags = ROLE.get(p["role"], "f") + FINISH.get(p["finish"], "")
        if p["material"] == "Neon":
            flags += "N"
        if not p["shadow"]:
            flags += "x"
        if p["detached"]:
            flags += "d"
        if p["unchanged"]:
            flags += "u"
        lines.append(
            "|".join(
                [
                    p["name"],
                    "W" if p["shape"] == "Wedge" else "B",
                    str(p["group"]),
                    vec(p["size"]),
                    vec(p["centre"]),
                    rot,
                    p["color"],
                    flags,
                    num(p["transparency"], 3) if p["transparency"] else "",
                    num(p["reflectance"], 3) if p["reflectance"] else "",
                    p["rig"],
                    p["oneSided"],
                ]
            ).rstrip("|")
        )
    text = "\n".join(lines)
    assert "]]" not in text and "[[" not in text
    return text


HEADER = """--!strict
-- GENERATED by tools/fivestar/build.py from the five-star Blender scenes. Do not edit by hand:
-- change the scene and re-run the tool (docs/PETBUILDER.md, "Five-star forms").
-- One string per species, decoded by PetParts/FiveStarForms. Line 1: format|rest size|builder wings;
-- "g" lines: motion group id|kind|parent|pivot; other lines: one part each,
-- name|shape|group|size|centre|rotation vector|colour|flags|transparency|reflectance|rig|one-sided.
-- Flags: role (b s a, e eye, h shine, f fixed), finish (n neon, m mark, o solid, g glass, s shiny),
-- N Neon material, x no shadow, d detached, u a base part the form keeps (the game keeps the base's part).
-- Pet space before the recipe scale: x right, y up, facing -Z, origin at the base form's pivot.
"""


def write_modules(forms, sources, out_dir):
    out_dir.mkdir(parents=True, exist_ok=True)
    written = set()
    for chunk in CHUNKS:
        ids = sorted(sid for sid, f in forms.items() if f["rarity"] == chunk)
        if not ids:
            continue
        body = [HEADER.rstrip("\n"), f"-- {chunk}: {len(ids)} species", "local forms: { [string]: string } = {}"]
        for sid in ids:
            body.append(f"-- {sources[sid]}")
            body.append(f"forms.{sid} = [[\n{encode(forms[sid])}\n]]")
        body.append("return forms")
        name = chunk[0].upper() + chunk[1:] + ".luau"
        (out_dir / name).write_text("\n".join(body) + "\n", encoding="utf-8", newline="\n")
        written.add(name)
    for p in out_dir.glob("*.luau"):
        if p.name not in written:
            p.unlink()
    return sorted(written)


# main ---------------------------------------------------------------------------------------------


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--source", default=DEFAULT_SOURCE, help="folder of <species>.blend five-star scenes")
    ap.add_argument("--base", default=None, help="folder of Base scenes to check (default: Base beside --source)")
    ap.add_argument("--override", action="append", help="folder of <species>.blend, or ID=FILE (repeatable)")
    ap.add_argument("--overrides", default=None, help="file of ID=FILE lines (tools/fivestar/overrides.txt)")
    ap.add_argument("--blender", default=os.environ.get("BLENDER", DEFAULT_BLENDER))
    ap.add_argument("--report", default=None, help="write a JSON report here (keep it outside Git)")
    ap.add_argument("--dry-run", action="store_true", help="check and report, write no modules")
    args = ap.parse_args()

    overrides = (read_overrides(args.overrides) if args.overrides else []) + (args.override or [])
    files, replaced, defaults = resolve_sources(args.source, overrides)
    base_dir = pathlib.Path(args.base) if args.base else pathlib.Path(args.source).parent / "Base"
    with tempfile.TemporaryDirectory() as tmp:
        live = live_base(tmp)
        unknown = sorted(set(files) - set(live))
        if unknown:
            raise SystemExit(f"scenes for unknown species: {', '.join(unknown)}")
        five = extract(args.blender, [(s, files[s]) for s in sorted(files)], tmp, "five")
        # an override that does not fit falls back to the species' default scene
        fallback = extract(args.blender, [(s, defaults[s]) for s in sorted(replaced) if s in defaults], tmp, "default")
        base_sources = [(s, base_dir / f"{s}.blend") for s in sorted(files) if (base_dir / f"{s}.blend").is_file()]
        base = extract(args.blender, base_sources, tmp, "base")
    log(f"{len(five)} five-star scenes ({len(replaced)} overrides), {len(base)} base scenes, {len(live)} live species")

    def build_one(sid, scene, path, override):
        offset = (0.0, 0.0, 0.0)
        if sid in base:
            diffs, offset = check_base(base[sid], live[sid])
            if diffs or offset != (0.0, 0.0, 0.0):
                report["base"][sid] = {"offset": offset, "diffs": diffs}
        form = form_of(sid, scene, live[sid], offset, base.get(sid))
        before = len(form["parts"])
        merges = M.merge(form, MAX_PARTS)
        label = str(path).replace("\\", "/") if override else pathlib.Path(path).name
        line = f"{sid}: {label} sha256 {scene['sha256'][:16]}, {before} meshes -> {len(form['parts'])} parts"
        entry = {
            "source": str(path).replace("\\", "/"),
            "sha256": scene["sha256"],
            "meshes": before,
            "parts": len(form["parts"]),
            "merges": merges,
            "new": sum(1 for p in form["parts"] if not p["unchanged"]),
        }
        return form, line, entry

    report = {"base": {}, "forms": {}, "blocked": {}, "overrides": {}, "sources": {}}
    forms, sources = {}, {}
    for sid in sorted(five):
        result = None
        if sid in replaced:
            path = files[sid]
            try:
                result = build_one(sid, five[sid], path, True)
                why = None if result[2]["parts"] <= MAX_PARTS else f"{result[2]['parts']} parts after exact merges"
            except (ValueError, SystemExit) as err:
                why = f"{err} (one Roblox part per box or wedge: split joined meshes)"
            report["overrides"][sid] = {"source": str(path).replace("\\", "/"), "imported": why is None}
            if why:
                report["overrides"][sid]["why"] = why
                result = build_one(sid, fallback[sid], defaults[sid], False) if sid in fallback else None
        else:
            result = build_one(sid, five[sid], files[sid], False)
        if result is None:
            continue
        form, line, entry = result
        sources[sid] = line
        report["sources"][sid] = entry["source"]
        if len(form["parts"]) > MAX_PARTS:
            report["blocked"][sid] = entry
            continue
        report["forms"][sid] = entry
        forms[sid] = form
    if not args.dry_run:
        written = write_modules(forms, sources, OUT_DIR)
        log(f"wrote {len(forms)} forms to {OUT_DIR.relative_to(REPO)}: {', '.join(written)}")
    merged = sum(1 for e in report["forms"].values() if e["merges"])
    log(f"imported {len(forms)} ({merged} merged under {MAX_PARTS}), blocked {len(report['blocked'])}")
    for sid, e in report["blocked"].items():
        log(f"blocked {sid}: {e['meshes']} meshes, {e['parts']} after exact merges")
    taken = sum(1 for e in report["overrides"].values() if e["imported"])
    log(f"overrides: {taken} of {len(report['overrides'])} imported")
    for sid, e in report["overrides"].items():
        if not e["imported"]:
            log(f"override {sid} not imported ({e['why']}): default scene kept")
    for sid, e in report["base"].items():
        log(f"base {sid}: offset {G.length(e['offset']):.4f} studs, {len(e['diffs'])} differences {e['diffs'][:4]}")
    if args.report:
        pathlib.Path(args.report).write_text(json.dumps(report, indent=1), encoding="utf-8")
        log(f"report -> {args.report}")


if __name__ == "__main__":
    main()
