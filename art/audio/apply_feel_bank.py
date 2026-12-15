"""Write the feel sounds into Config/SoundBank (feel block). Spec rev 132 removed the pet voices
(Config/PetVoices and its clips block).

    python art/audio/apply_feel_bank.py candidates
        before Studio: each role's top-ranked candidate, `verified = false` (plays nothing)
    python art/audio/apply_feel_bank.py manifest FEEL_MANIFEST [--feel-loudness FILE]
        after the Studio probe and pick.py: the picks with their measured TimeLength, `verified = true`;
        --feel-loudness (default art/audio/feel_probe/loudness.txt, "role,peak;role,peak") moves each
        feel role outside its loudness band onto the band (docs/notes/FEEL.md "Loudness band") and
        records every measured raw peak in its entry (`peak`)

Only the text between the BEGIN/END markers changes; the thaw entries are never touched.
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
HERE = Path(__file__).parent
SOUNDBANK = ROOT / "src/shared/Config/SoundBank.luau"

BANK_BEGIN = "-- BEGIN feel block"
BANK_END = "-- END feel block"

POP_ROLE = "catch_pop"

# Loudness band (docs/notes/FEEL.md "Loudness band", Fixes R4 2026-12-05). A feel role's level is its raw
# PlaybackLoudness peak x its bank volume (Sound.Volume at action volume 1) as a share of the catch pop's
# (222.3 x 0.55 = 122). A role outside its class band gets the volume that puts it on the nearest edge;
# SHARE sets a role's level by design (the reveal bands rise with the tier). Music is not banded (its own
# group, crossfades and ducking). Config/FeedbackBank.loudness holds the same numbers for the specs.
FEEL_LOUDNESS = HERE / "feel_probe" / "loudness.txt"
BAND = {"ui": (0.25, 0.7), "sfx": (0.25, 1.0), "step": (0.05, 0.5)}
SHARE = {"reveal_t2": 0.75, "reveal_t3": 0.85, "reveal_t4": 1.0}
MAX_VOLUME = 1.5  # Sound.Volume allows up to 10; a quiet clip is lifted at most this far


def lua_str(s: str) -> str:
    out = []
    for ch in s or "":
        if ch in "\\\"":
            out.append("\\" + ch)
        elif 32 <= ord(ch) < 127:
            out.append(ch)
        else:
            out.append("?")
    return '"' + "".join(out).strip() + '"'


def num(x: float) -> str:
    return f"{float(x):.3f}".rstrip("0").rstrip(".") if x is not None else "0"


def replace_block(path: Path, begin: str, end: str, body: str) -> None:
    text = path.read_text(encoding="utf-8")
    a = text.index(begin)
    b = text.index(end, a)
    line_end = text.index("\n", a)
    new = text[: line_end + 1] + body + text[b:]
    path.write_text(new, encoding="utf-8", newline="\n")


def peak_field(peak: float | None) -> str:
    return f"peak = {num(peak)}, " if peak else ""


def bank_entry(role: str, sid: int, length: float, volume: float, looped: bool, name: str, creator: str,
               verified: bool, peak: float | None = None) -> str:
    return (
        f"\t{role} = {{ id = {sid}, length = {num(length)}, volume = {num(volume)}, {peak_field(peak)}"
        f"looped = {'true' if looped else 'false'}, name = {lua_str(name[:48])}, "
        f"creator = {lua_str(creator)}, verified = {'true' if verified else 'false'} }},\n"
    )


def feel_class(role: str) -> str | None:
    if role.startswith("music_"):
        return None
    if role.startswith("ui_"):
        return "ui"
    if role.startswith("step_"):
        return "step"
    return "sfx"


def feel_volume(role: str, volume: float, peak: float | None, pop: float | None) -> float:
    """The bank volume that keeps `role` in its loudness band (unchanged when inside it or unmeasured)."""
    cls = feel_class(role)
    if cls is None or role == POP_ROLE or not peak or not pop:
        return volume
    lo, hi = BAND[cls]
    share = SHARE.get(role)
    if share is None:
        level = peak * volume / pop
        if lo <= level <= hi:
            return volume
        share = lo if level < lo else hi
    exact = min(MAX_VOLUME, share * pop / peak)
    # written with 3 decimals: round towards the inside of the band
    if share >= hi:
        return math.floor(exact * 1000) / 1000
    if share <= lo:
        return math.ceil(exact * 1000) / 1000
    return round(exact, 3)


def read_feel_peaks(path: Path) -> dict[str, float]:
    out: dict[str, float] = {}
    for item in path.read_text(encoding="utf-8").strip().split(";"):
        parts = item.strip().split(",")
        if len(parts) == 2 and parts[1]:
            out[parts[0]] = float(parts[1])
    return out


def write(bank_rows: list[str], note: str) -> None:
    # one row per entry, kept as generated (StyLua would expand every row and make each regeneration
    # a noisy diff)
    bank = (
        f"-- {note}\n"
        "-- stylua: ignore start\n"
        "local FEEL: { [string]: Entry } = {\n" + "".join(bank_rows) + "}\n"
        "-- stylua: ignore end\n"
        "for role, entry in FEEL do\n\tSoundBank[role] = entry\nend\n"
    )
    replace_block(SOUNDBANK, BANK_BEGIN, BANK_END, bank)


def listed(c: dict) -> float:
    v = c.get("listed_duration")
    return float(v) if isinstance(v, (int, float)) else 0.0


def from_candidates() -> None:
    feel = json.loads((HERE / "feel_sfx_candidates.json").read_text(encoding="utf-8"))
    bank_rows = []
    for r in feel["roles"]:
        if not r["candidates"]:
            continue
        c = r["candidates"][0]
        bank_rows.append(bank_entry(r["role"], c["id"], listed(c), r["volume"], r["looped"], c["name"],
                                    c["creator"], False))
    write(bank_rows,
          "Unproven: each role's top-ranked candidate (listed length, a claim). Nothing plays until the "
          "Studio probe; docs/notes/FEEL.md")
    print(f"bank {len(bank_rows)} roles (all verified = false)")


def from_manifests(feel_path: str, feel_loudness: str | None) -> None:
    feel = json.loads(Path(feel_path).read_text(encoding="utf-8"))
    feel_file = Path(feel_loudness) if feel_loudness else FEEL_LOUDNESS
    feel_peaks = read_feel_peaks(feel_file) if feel_file.exists() else {}
    # PlaybackLoudness ignores Sound.Volume (Studio 2026-12-05: the catch pop read 222 at Volume 1, 0.3 and
    # 0.05), so the probe's peaks are raw levels: scale the pop by its bank volume before comparing.
    pop_volume = next((s["volume"] for s in feel["sounds"] if s["role"] == "catch_pop"), 1.0)
    bank_rows = []
    feel_pop = None
    if POP_ROLE in feel_peaks:
        feel_pop = feel_peaks[POP_ROLE] * pop_volume
    moved = []
    for s in feel["sounds"]:
        role_peak = feel_peaks.get(s["role"])
        volume = feel_volume(s["role"], s["volume"], role_peak, feel_pop)
        if volume != s["volume"]:
            moved.append(f"{s['role']} {num(s['volume'])}->{num(volume)}")
        bank_rows.append(bank_entry(s["role"], s["id"], s["length"], volume, s["looped"], s["name"],
                                    s["creator"], True, role_peak))
    # A feel role the manifest has no pick for (added after the probe, e.g. AUD-01's music_event, or
    # unfilled) keeps its top candidate, silent (`verified = false`), so its key never disappears.
    proven = {s["role"] for s in feel["sounds"]}
    feel_cands = json.loads((HERE / "feel_sfx_candidates.json").read_text(encoding="utf-8"))
    for r in feel_cands["roles"]:
        if r["role"] not in proven and r["candidates"]:
            c = r["candidates"][0]
            bank_rows.append(bank_entry(r["role"], c["id"], listed(c), r["volume"], r["looped"], c["name"],
                                        c["creator"], False))
    write(bank_rows,
          "Proven in Studio (IsLoaded, measured TimeLength in band" + (", loudness" if feel_peaks else "")
          + "); docs/ASSET_LOG.md")
    if feel_peaks:
        print(f"loudness band ({feel_file.name}): {', '.join(moved) or 'every role inside'}")
    print(f"bank {len(bank_rows)} roles; unfilled feel {[u['role'] for u in feel.get('unfilled', [])]}")


def main() -> int:
    args = sys.argv[1:]
    if args[:1] == ["candidates"]:
        from_candidates()
        return 0
    if args[:1] == ["manifest"] and len(args) >= 2:
        feel_loud = args[args.index("--feel-loudness") + 1] if "--feel-loudness" in args else None
        from_manifests(args[1], feel_loud)
        return 0
    print(__doc__)
    return 2


if __name__ == "__main__":
    raise SystemExit(main())
