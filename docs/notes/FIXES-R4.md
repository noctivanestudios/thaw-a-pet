# Fixes R4 notes: Studio round 4 defects (main 3d95b25; offline, Studio re-check pending)

Branch `worktree-agent-a424a1c6f1b31faa4` (Hooks branch `worktree-agent-a9dd79d489ddfd569` merged first).
Source: Studio round 4 media `C:/Noctivane/Sandbox/thaw-a-pet/studio-2026-12-05-r4/`, evidence
`docs/qa/2026-12-05-studio-evidence.md` "Round 4". Calls: `design/DECISIONS.md` "spec revision 103" and
"Fixes R4". No feature status changed.

## What changed

| # | Defect | Fix | Test |
| --- | --- | --- | --- |
| 1 | Pets detail chips 6-7 px apart (phone, 1080p) | `CollectionLayout.CHIP_GAP` = the 12 px gap; the rarity chip's rim draws inside its rect | `PetsPanel.spec` (13 frames): 12 px across and down, a literal; fails on 6 px (checked) |
| 2 | A catch that auto-fills a pen slot voiced `place` and `reveal` in one frame | `PetVoiceLogic.claim` + `limits.petGap` 2 s: the reveal claims the pet's uid as BlockCracked arrives (StateSync's auto place comes 0.15 s later and stays silent) | `PetVoices.spec` "one voice per event" (both arrival orders; Follow then Base still two) |
| 3 | hammerhead_pup, lanternwhale, star_koi_dragon at 2.6 hang past the pedestal | `ExhibitLogic.pedestalScale` also takes the footprint (`PetLogic.speciesFootprint`): turned by the idle look (0.35 rad either way) it stays 0.1 studs inside the 3.2-stud top | `PedestalFit.spec` (`--dom`): 120 species x 6 sizes, every part corner; fails on the old fit for many species (checked) |
| 4 | Daily claim toast under the Daily card; rare-find banner behind the closing reveal card (~0.2 s, phone) | Daily holds toasts while open; the reveal card releases them after its slide; `RareFindController` pauses on `RevealController.drawn()` (open or sliding away) | `Jui01.spec` "order" (source checks) |
| 5 | Feel levels outside the band; pooled elderbark_bear copy at Volume 0.36 (0.89 x the pop); no weather cue for Snowfall | 21 bank volumes moved onto FEEL.md "Loudness band" by `apply_feel_bank.py` (no id swapped); pooled Sounds built at Volume 0 and a voice's scale capped at 0.9 (`FeedbackAudio.volumeOf`, `PetVoiceLogic.playScale`); one cooldown key per weather (`FeedbackLogic.weatherKey`) | `Feedback.spec` band, reveal rise, weather; `PetVoices.spec` cap |
| 6 | QLT-02-AC2 text vs rev 45 | Spec revision 103 (header, `spec_revision`, DECISIONS) | `game-plan validate`, `guard` |

Why the pooled copy exceeded the cap: `FeedbackAudio` built each pooled Sound at the clip's raw gain
(`s.Volume = gain`). The gain is set for the loudest size level (raw peak x gain x 0.9 = 0.8 x the pop), and
every play overwrote Volume with gain x level, but a copy not yet played (or one a tool played directly) sat
at gain x 1: 301.1 x 0.361 = 109 = 0.89 x 122. Also `play` allowed any scale up to 2.

Weather: the bank's one weather role (`weather_gust`) was already wired to every weather turn; a turn set
within 20 s of the previous one (QA `weather` commands) was swallowed by the action's single cooldown key.
Snowfall itself had no gap in the wiring.

## Studio re-check (one agent, after the merge; Rojo synced)

No probe re-run is needed (no sound id changed; the raw peaks are the 2026-12-05 probe's).

1. Specs, Play (server): `game.ServerStorage.QA:Invoke("runTests", nil, "PedestalFit")`, then `"PetsPanel"`,
   `"PetVoices"`, `"Feedback"`, `"Jui01"`, `"Qlt02"`, `"Cnt02"` -> no failures (Jui01's order test and
   PetVoices' source check skip in Studio unless `.Source` is readable).
2. Chips (defect 1), 667x375 phone and HD 1080: `QA:Invoke("grantPet", uid, "moss_bun", 1.2, "normal", 1, 9)`
   (a Common at Spark S+, variant Normal: the r4 chip row), open Pets, pick it. Client command bar:
   `local c = game.Players.LocalPlayer.PlayerGui:FindFirstChild("Chips", true) local t = {} for _, g in c:GetChildren() do if g:IsA("GuiObject") and g.Visible then table.insert(t, g) end end table.sort(t, function(a, b) return a.AbsolutePosition.Y < b.AbsolutePosition.Y or (a.AbsolutePosition.Y == b.AbsolutePosition.Y and a.AbsolutePosition.X < b.AbsolutePosition.X) end) for i = 2, #t do print(t[i].Name, t[i].AbsolutePosition.X - (t[i-1].AbsolutePosition.X + t[i-1].AbsoluteSize.X)) end`
   -> every same-row gap >= 12 x the HUD scale (phone scale 1: >= 12 px); the rarity rim inside its chip.
   Screenshot the detail on both frames (visual-review subagent, gaps and overlap).
3. Voice (defect 2): free a pen slot (`QA:Invoke("exhibit", uid, "remove", nil, 1)`), catch a pet
   (`QA:Invoke("catchNear", uid, "birch_fawn")`, catch it). Client:
   `require(game.Players.LocalPlayer.PlayerScripts.Client.Controllers.PetVoiceController).log()` -> for that
   catch one `ok = true` entry (`reveal`); a `place` entry for it is absent or `ok = false`. Then Follow and
   Base the same pet 1 s apart -> two `place` entries `ok = true`.
4. Pedestal (defect 3), HD 1080: `grantPet` hammerhead_pup, lanternwhale and star_koi_dragon at size 2.6 and
   show them (`QA:Invoke("exhibit", uid, "place", <uid>, slot)`). Side and front views at pedestal height for
   10 s (idle look both ways): no part past the top's edge. Command bar (client):
   `for _, m in workspace.Exhibits:GetChildren() do if m:IsA("Model") then local p = m:GetPivot() local r = 0 for _, b in m:GetDescendants() do if b:IsA("BasePart") then local h = b.Size / 2 for _, s in {Vector3.new(1,1,1),Vector3.new(1,1,-1),Vector3.new(-1,1,1),Vector3.new(-1,1,-1),Vector3.new(1,-1,1),Vector3.new(1,-1,-1),Vector3.new(-1,-1,1),Vector3.new(-1,-1,-1)} do local q = p:PointToObjectSpace(b.CFrame * (h * s)) r = math.max(r, math.abs(q.X), math.abs(q.Z)) end end end print(m.Name, r) end end`
   -> every value <= 1.6 (the idle turn moves the pivot's frame with the pet, so this reads the unturned
   footprint; the turn is covered by PedestalFit.spec). Note the pets are smaller than before (DECISIONS).
5. Order (defect 4), 667x375 phone: open Daily, claim with QA or the button and reopen -> the claim toast
   is not under the card; `require(...Controllers.HudController).heldToasts()` lists it while the card is
   open; it shows when the card closes. Grant a Mythic catch (`catchNear` with a Mythic species) and record
   the card's close: the rare-find banner fades in only after the card is gone (frame by frame, no overlap).
6. Sound (defect 5), Play client: `require(game.ReplicatedStorage.Shared.Config.SoundBank).ui_open.volume` is
   0.262; play a few catches and Follow changes, then
   `for _, s in game:GetDescendants() do if s:IsA("Sound") and string.sub(s.Name, 1, 9) == "Fb_voice_" then print(s.Name, s.Volume) end end`
   -> every `Fb_voice_*` Volume <= the clip's gain x 0.9 (elderbark_bear <= 0.325; unplayed copies 0).
   Weather: `QA:Invoke("weather", "blizzard")`, then within 20 s `QA:Invoke("weather", "snowfall")` ->
   `require(...Controllers.FeedbackController).log()` lists `weather_change` twice.
7. Owner listening (FEEL.md step 9) with the new levels: the band is a guard, the owner's ear decides.

## Evidence lines (offline; paste after the merge)

```
--evidence "QLT-02-AC1=Fixes R4: Pets detail chips 12 px apart on all 13 frames (PetsPanel.spec, literal 12 px, fails on the old 6 px); Studio re-check docs/notes/FIXES-R4.md step 2"
--evidence "PSND-01-AC3=Fixes R4: one voice per catch (PetVoiceLogic.claim; PetVoices.spec 'one voice per event'); Studio re-check FIXES-R4 step 3"
--evidence "PSND-01-AC2=Fixes R4: every proven clip peak x gain x 0.9 <= 0.8 x the catch pop (PetVoices.spec cap); pooled copies built silent, play scale capped at 0.9"
--evidence "CNT-02-AC1=Fixes R4: exhibit pedestal fit keeps the footprint on the 3.2-stud top (PedestalFit.spec 120 species x 6 sizes)"
```

## Open

- Many species now stand smaller on the pedestal (birch_fawn at 2.2 no longer 3.95 studs). Larger pedestal
  tops are the alternative; that is a world change (`world/Hub.luau`) for the owner or the world agent.
- PetAnim motion (tails, fins) is covered only by the 0.1-stud margin; the all-species check uses the rest pose.
- HUD panels (DisplayOrder 10) also draw over the HUD toasts (5); only the Daily and reveal cards hold them.
- Studio round 4 read `reveal_t3` at 328; the probe gives 226 for `reveal_t3` and 337 for `reveal_t4`. Both
  are in the band now; the Studio re-check reads both.
