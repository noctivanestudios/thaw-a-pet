"""Feel sound candidates (AUD-01 actions and music) in the roblox-sfx format. Spec rev 132 removed the
pet voices (and their voice_candidates.json).

    python art/audio/build_feel_candidates.py

Searches the Creator Store audio toolbox (unauthenticated, no key, no upload) per role and writes
    art/audio/feel_sfx_candidates.json   action sounds and area music
for emit_probe.py / pick.py (roblox-sfx skill). Nothing here is a measurement: the listed duration
is a claim, and only the Studio probe (IsLoaded, TimeLength in the role's band) decides.

Filters (judgment, recorded in docs/notes/FEEL.md):
  * free only, audioType filter on the search (SoundEffect or Music);
  * no rips of games, shows or memes (names and artists checked against BLOCK), original content only;
  * every role's candidates are disjoint from every other role's (a pick is never shared);
  * Roblox's licensed libraries (Roblox, ProSoundEffects, APM, DistroKid) rank first.
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path.home() / ".claude/skills/roblox-sfx/scripts"))
import find_sfx as F  # noqa: E402

HERE = Path(__file__).parent

# creator ids of libraries Roblox licensed for every experience (stock SFX and music)
LICENSED = {1: "Roblox", 7462895450: "ProSoundEffects"}
LICENSED_NAMES = {"apm music", "distrokidofficial", "prosoundeffects", "roblox"}

BLOCK = [
    "minecraft", "undertale", "deltarune", "pokemon", "pikachu", "mario", "zelda", "sonic", "fortnite",
    "among us", "amogus", "spongebob", "ed edd", "eene", "oneshot", "terraria", "fnaf", "freddy",
    "five nights", "genshin", "disney", "nintendo", "kirby", "animal crossing", "meme", "bruh", "anime",
    "vine", "tiktok", "adopt me", "pet sim", "minion", "simpsons", "family guy", "fart", "earrape",
    "ear rape", "bass boost", "loud", "distort", "hollow knight", "celeste", "stardew", "toby fox",
    "plants vs", "pvz", "angry birds", "subway surf", "my little pony", "mlp", "hello kitty", "roblox oof",
    "oof", "doors", "piggy", "rainbow friends", "huggy", "poppy", "skibidi", "sus", "cartoon network",
    "looney", "tom and jerry", "scooby", "peppa", "bluey", "shrek", "star wars", "marvel", "halo ",
    "overwatch", "valorant", "league of legends", "lol ", "dota", "warcraft", "wow ", "skyrim", "zombie",
    "gun", "explosion", "scream", "horror", "creepy", "jumpscare", "death", "kill", "blood",
    "half-life", "half life", "hl2", "hl_", "day of defeat", "brawl", "slime rancher", "dark souls",
    "phoenix wright", "objection", "dragon ball", "dbz", "mortal kombat", "grow a garden", "scp", "mvm",
    "tf2", "team fortress", "blue lock", "athena", "ace attorney", "yumeko", "lucio", "eggman", "slugcat",
    "rain world", "gojo", "jujutsu", "csgo", "counter strike", "desert eagle", "hexaphaetus", "charger",
    "left 4 dead", "l4d", "ark ", "naruto", "one piece", "jojo", "demon slayer", "sans", "papyrus", "obby",
    "mugen", "kunigami", "shulk", "xenoblade", "smash", "brainrot", "toasterino", "tralala", "gotcha",
    "untitled", "made with", "bullet", "medkit", "punch", "hit ", "damage", "weapon", "sword", "fight",
    "murder", "alien", "robot", "zapsplat", "mixkit", "apple ", "iphone", "windows", "discord", "steam ",
    "youtube", "twitch", "spotify", "netflix", "yhwach", "enderman", "powerwash", "mega evolv", "wither",
    "stomach book", "!!!", "rizzy", "missile", "bleach", "joestar", "cirno", "touhou", "megumi", "fushiguro",
    "warframe", "kaido", "dragon quest", "sm64", "mario 64", "isaac", "cooked", "cannelloni", "money money",
    "protocol", "boss", "pistol", "silencer", "dmax", "pew", "frankenstein", "ballista", "doom", "gunfire",
    "magazine", "reload", "usfiv", "m bison", "cricket bat", "melee", "tony hawk", "skater", "gost", "payter",
    "kiryu", "kazuma", "r corp", "cotl", "touch the bars", "two people", "train", "engine", "azure", "fireball",
    "devil", "go unicorn", "phrase", "deli", "pressure", "predictable", "dead", "unfortunate", "wish i", "sorry",
    "suspenseful", "rage", "skybreaker", "h20", "said", "siren", "signal", "captain", "mm2", "vixen", "star fox",
    "hawk-tuah", "hawk tuah", "c00lkidd", "m. bison", "gundam", "knife2", "ganbaru", "corrupted", "marya", "ptf",
    "rhino dash", "mimimimi", "yakuza", "whelen", "cencom", "revolver", "(mc)", "umbrella man",
]
# words that say nothing about what a sound is; a candidate must share a word outside this set
GENERIC = {"ui", "cute", "small", "soft", "short", "baby", "big", "sound", "sounds", "effect", "sfx",
           "audio", "game", "button", "item", "new", "the", "a", "of", "and"}


def stem(t: str) -> str:
    for suffix in ("ing", "ed", "es", "s"):
        if t.endswith(suffix) and len(t) - len(suffix) >= 3:
            return t[: -len(suffix)]
    return t


def words(text: str) -> set[str]:
    return {stem(t) for t in re.split(r"[^a-z0-9]+", text.lower()) if t}


def relevant(row: dict, query: str) -> bool:
    want = {w for w in words(query) if w not in GENERIC}
    return bool(want & words(row.get('name', '')))  # the name only: an artist name says nothing


def blocked(row: dict) -> bool:
    """A single word blocks as a whole (stemmed) word, so "eat" never blocks "creature"; a phrase or a
    token with punctuation blocks as a substring."""
    text = f" {row.get('name', '')} {row.get('artist', '')} ".lower()
    toks = words(text)
    for w in BLOCK:
        w = w.strip()
        if " " in w or not w.isalnum():
            if w in text:
                return True
        elif stem(w) in toks:
            return True
    return False


# local scratch cache of toolbox answers (not committed): a re-run after a 429 resumes where it stopped
CACHE = HERE / "_toolbox_cache.json"
_cache: dict = json.loads(CACHE.read_text(encoding="utf-8")) if CACHE.exists() else {"search": {}, "details": {}}


def _save_cache() -> None:
    CACHE.write_text(json.dumps(_cache), encoding="utf-8")


_raw_get = F._get


def _get(url: str, params: dict) -> dict:
    """find_sfx._get with a pause per request and long waits on HTTP 429 (the toolbox rate-limits)."""
    import time
    import urllib.error
    for wait in (0, 15, 30, 60, 120):
        if wait:
            print(f"  rate limited, waiting {wait} s", file=sys.stderr)
            time.sleep(wait)
        time.sleep(0.4)
        try:
            return _raw_get(url, params, tries=1)
        except SystemExit as exc:
            if "429" not in str(exc):
                raise
    raise SystemExit("toolbox still rate-limited after 5 tries")


def search(query: str, kind: str, limit: int = 30) -> list[dict]:
    key = f"{kind}|{query}"
    if key not in _cache["search"]:
        page = _get(F.MARKETPLACE, {"limit": limit, "keyword": query, "sortType": F.SORT_RELEVANCE,
                                    "audioTypes": kind})
        _cache["search"][key] = [int(r["id"]) for r in page.get("data") or []]
        _save_cache()
    ids = _cache["search"][key]
    missing = [i for i in ids if str(i) not in _cache["details"]]
    if missing:
        F._get = lambda url, params, tries=3: _get(url, params)  # fetch_details through the throttle
        try:
            rows = F.fetch_details(missing)
        finally:
            F._get = _raw_get
        for row in rows:
            _cache["details"][str(int(row["id"]))] = row
        _save_cache()
    return [dict(_cache["details"][str(i)]) for i in ids if str(i) in _cache["details"]]


def licensed(row: dict) -> bool:
    return row.get("creator_id") in LICENSED or (row.get("creator") or "").lower() in LICENSED_NAMES


def rank(row: dict, query: str, kind: str, lo: float, hi: float) -> float:
    s = F.score(row, query, kind)
    listed = row.get("listed_duration")
    if isinstance(listed, (int, float)) and listed > 0:
        if lo <= listed <= hi:
            s += 2.0  # a claim, used only to order candidates; the probe gates
        elif listed > hi * 3:
            s -= 3.0
    if licensed(row):
        s += 1.5
    elif row.get("creator_verified"):
        s += 0.5
    return round(s, 3)


def build(roles: list[dict], per_role: int, claimed: set[int]) -> list[dict]:
    out = []
    for r in roles:
        kind = r.get("kind", "SoundEffect")
        lo, hi = r["min_len"], r["max_len"]
        seen: dict[int, dict] = {}
        for q in r["queries"]:
            for row in search(q, kind):
                rid = int(row["id"])
                if rid in claimed or rid in seen or not row.get("free", True) or blocked(row):
                    continue
                if not relevant(row, q):
                    continue
                if row.get("audioType") and row["audioType"] not in (kind, "Unknown"):
                    continue
                row["score"] = rank(row, q, kind, lo, hi)
                row["query"] = q
                seen[rid] = row
            if len(seen) >= per_role * 3:
                break
        cands = sorted(seen.values(), key=lambda x: -x["score"])[:per_role]
        for c in cands:
            claimed.add(int(c["id"]))
        out.append({
            "role": r["role"],
            "query": r["queries"][0],
            "kind": kind,
            "min_len": lo,
            "max_len": hi,
            "volume": r["volume"],
            "looped": bool(r.get("looped", False)),
            "group": r.get("group", "SFX"),
            "candidates": cands,
        })
        names = ", ".join(f"{c['id']}:{(c['name'] or '')[:22]}({c.get('listed_duration')})" for c in cands[:3])
        print(f"{r['role']:<24} {len(cands)}  {names}", file=sys.stderr)
    return out


def R(role, queries, lo, hi, vol, group="SFX", kind="SoundEffect", looped=False):
    return dict(role=role, queries=queries, min_len=lo, max_len=hi, volume=vol, group=group, kind=kind,
                looped=looped)


# Action sounds (Config/FeedbackBank maps actions to these roles). Bands are the design decision.
ACTIONS = [
    # UI (SoundGroup UI)
    R("ui_tap", ["ui click", "button click soft"], 0.02, 0.5, 0.4, "UI"),
    R("ui_open", ["ui pop open", "menu open", "ui whoosh"], 0.05, 0.9, 0.35, "UI"),
    R("ui_close", ["ui close", "menu close", "ui swipe"], 0.05, 0.9, 0.3, "UI"),
    R("ui_reject", ["ui error", "ui denied", "wrong buzz soft"], 0.05, 1.0, 0.3, "UI"),
    R("ui_toast", ["notification pop", "ui notification"], 0.05, 1.2, 0.3, "UI"),
    # economy and progress
    R("coin_collect", ["coin collect", "coins pickup", "coin jingle"], 0.1, 1.5, 0.45),
    R("purchase_ok", ["purchase success", "cash register", "buy item"], 0.2, 2.5, 0.5),
    R("upgrade_buy", ["upgrade", "level up", "power up short"], 0.3, 2.5, 0.5),
    R("daily_claim", ["reward chest open", "treasure chest", "reward collect", "reward", "chest open"], 0.3, 3.0, 0.5),
    R("title_unlock", ["achievement unlocked", "achievement", "badge earned"], 0.4, 3.0, 0.5),
    R("milestone", ["discovery chime", "magic book", "book page turn"], 0.3, 3.0, 0.45),
    R("zone_unlock", ["unlock magic", "door unlock", "area unlocked"], 0.6, 4.5, 0.55),
    R("barrier_melt", ["ice melting", "steam whoosh", "melt"], 0.5, 5.0, 0.45),
    R("zone_bounce", ["boing", "bounce back", "spring bounce"], 0.1, 1.2, 0.4),
    # pets
    R("pet_follow", ["magic pop", "pop sparkle", "cute pop"], 0.1, 1.2, 0.4),
    R("pet_store", ["poof", "vanish", "puff"], 0.1, 1.2, 0.4),
    R("pet_show", ["place item", "item drop pop", "soft thud", "plop", "pop place"], 0.1, 1.2, 0.45),
    R("pet_evolve", ["power up magic", "evolve", "transform magic"], 0.6, 4.0, 0.55),
    R("pet_release", ["sparkle fade", "magic disappear", "wind chime", "release sparkle"], 0.3, 2.5, 0.4),
    R("pet_rename", ["pencil write", "scribble", "writing"], 0.15, 1.5, 0.4),
    R("pet_lock", ["lock click", "padlock"], 0.05, 0.8, 0.4),
    # catch
    R("net_swing", ["swoosh", "whoosh swing", "swing"], 0.1, 0.8, 0.45),
    R("catch_pop", ["bubble pop", "pop", "catch"], 0.1, 1.0, 0.55),
    R("reward_jingle", ["success jingle", "win jingle short", "correct answer"], 0.4, 2.5, 0.45),
    R("runner_escape", ["whoosh away", "dash whoosh", "quick whoosh", "zip"], 0.2, 1.5, 0.45),
    R("runner_vanish", ["teleport", "magic blink", "warp"], 0.1, 1.2, 0.45),
    R("refreeze", ["freeze", "ice forming", "frost"], 0.3, 3.0, 0.5),
    R("chase_start", ["action sting", "chase sting", "alert sting"], 0.5, 4.0, 0.4),
    # reveal (by rarity band) and announcements
    R("reveal_build", ["riser", "magic charge", "build up short"], 0.4, 3.0, 0.4),
    R("reveal_t1", ["pop chime", "small reward chime", "ding"], 0.2, 1.5, 0.45),
    R("reveal_t2", ["magic sparkle chime", "sparkle", "shimmer"], 0.5, 2.5, 0.5),
    R("reveal_t3", ["fanfare short", "victory fanfare", "triumph"], 1.0, 4.0, 0.5),
    R("reveal_t4", ["heavenly choir", "angelic", "epic choir"], 1.5, 6.0, 0.5),
    R("reveal_new", ["new item", "discover", "twinkle"], 0.2, 2.0, 0.4),
    R("rare_banner", ["announcement", "horn fanfare", "royal fanfare"], 0.5, 3.5, 0.45),
    R("festival", ["party horn", "celebration", "fireworks"], 0.5, 4.5, 0.5),
    R("glint", ["twinkle", "sparkle short", "glint"], 0.1, 1.5, 0.35),
    # world
    R("weather_gust", ["wind gust", "wind whoosh", "wind"], 1.0, 8.0, 0.35),
    R("step_snow", ["footstep snow", "snow step", "walking snow"], 0.05, 0.8, 0.3),
    R("step_ice", ["footstep ice", "ice step", "walking ice"], 0.05, 0.8, 0.3),
    R("step_wood", ["footstep wood", "wood step", "walking wood"], 0.05, 0.8, 0.3),
    R("step_stone", ["footstep stone", "stone step", "footstep concrete"], 0.05, 0.8, 0.3),
]

# Area music (SoundGroup Music): calm, cold, ambient; looped and crossfaded by FeedbackMusic.
MUSIC = [
    R("music_hub", ["cozy winter", "calm winter", "peaceful snow"], 30, 420, 0.3, "Music", "Music", True),
    R("music_birch", ["calm forest", "peaceful forest morning"], 30, 420, 0.3, "Music", "Music", True),
    R("music_amber", ["warm ambient", "calm desert"], 30, 420, 0.3, "Music", "Music", True),
    R("music_coral", ["underwater ambient", "ocean calm"], 30, 420, 0.3, "Music", "Music", True),
    R("music_pine", ["snowy forest", "winter forest"], 30, 420, 0.3, "Music", "Music", True),
    R("music_forge", ["calm ambient pads", "ember ambient"], 30, 420, 0.3, "Music", "Music", True),
    R("music_grotto", ["cave ambient", "mysterious calm"], 30, 420, 0.3, "Music", "Music", True),
    R("music_polar", ["arctic ambient", "frozen ambient"], 30, 420, 0.3, "Music", "Music", True),
    R("music_sanctum", ["ethereal ambient", "temple ambient"], 30, 420, 0.3, "Music", "Music", True),
    # AUD-01 event theme (Core Ice, comets): brighter and more magical than the area loops, still calm
    R("music_event", ["magical wonder", "starry night", "celestial ambient", "magic winter"], 30, 420, 0.3,
      "Music", "Music", True),
]


def main() -> int:
    claimed: set[int] = set()
    feel = build(ACTIONS, 6, claimed) + build(MUSIC, 5, claimed)
    (HERE / "feel_sfx_candidates.json").write_text(
        json.dumps({"spec": "art/audio/build_feel_candidates.py", "name": "feel", "roles": feel}, indent=1),
        encoding="utf-8")
    empty = [r["role"] for r in feel if not r["candidates"]]
    print(f"feel roles {len(feel)}, empty: {empty}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
