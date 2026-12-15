# Proposal: pet quality ("Spark") and the zone pacing curve

Date 2026-12-04 · Status: **approved by the owner with refinements (same day); carried into the spec by the next spec revision** (see `design/DECISIONS.md`). Nothing is built yet.

Owner request (2026-12-04, conversation, translated): "Let's plan that even within one variant of a pet there can be slightly different modifiers, like IVs in Pokémon, so there is a reason to hunt for better specimens. I also suggest that the first few zones go fairly fast and actively, and the further you go, the slower and harder it should feel. But new zones should keep introducing something new, so it does not feel monotonous. These are plans for now."

Owner decisions (2026-12-04, translated):

- Q1 one Spark value with grades: "Yes".
- Q3 pacing curve: "Yes"; zone and heater prices are retuned to it.
- Q5 launch scope: "All main mechanics at launch". This covers Q4 (Overdrive).
- Q2 (grade on the block) was not answered. The recommendation is the default and the owner may override it.
- Spark refinement: "But the minimum Spark will be F. A normal pet will have Spark around C–B; F up to C- is when you're unlucky. Above C when you're lucky, so the rarity of Spark must be non-uniform. S+ must be very hard to get (for example 0.01%)."
- Follow-up: "But there must be at least some difference between C and B, by the way."

Section A below shows the refined design; the first draft (uniform 0–100, +0–25 %) is superseded.

Data basis: the only measured numbers here come from the economy sim (`docs/ECONOMY_SIM.md`: 200 runs, active play, no offline income) and the config files. No player data exists yet. Every other number is a design target or is marked **Assumption**. Coins prices and reward amounts belong to the economy designer (ECO-01/ECO-02).

## A. Per-specimen quality: Spark

### A1. What rolls

Every pet gets one **Spark grade**, which says how lively it was when it came out of the ice. Spark only changes income. Player-facing text never says "IV" or "nature".

| Option | For | Against |
|---|---|---|
| **One Spark grade, income only** (chosen) | One letter, one badge. Auto, sorting, Keep best and trading still rank by one value. Chase balance is unchanged. | Less build depth |
| 2–3 stats (income, catch ease, exhibit charm) | More depth | Catch ease does nothing once the pet is caught, and charm is just income under another name. Three badges do not fit a phone chip, and "best" becomes ambiguous. |

Size already varies per pet (income × size) and stays as it is: it shows as model scale, not as a grade.

### A2. Grades, roll and income

There are nine grades, each at most two characters on a chip. The server rolls one integer r from 1 to 10,000 per prize and maps it to a grade through the cumulative weights. The roll is exact and testable.

| Grade | Stored | Weight of 10,000 (r up to) | Share | Income × | Step from the grade below |
|---|---|---|---|---|---|
| F | 1 | 150 (150) | 1.5 % | 0.85 | — |
| D | 2 | 450 (600) | 4.5 % | 0.90 | +0.05 |
| C- | 3 | 1,000 (1,600) | 10 % | 0.96 | +0.06 |
| C | 4 | 2,500 (4,100) | 25 % | 1.00 | +0.04 |
| C+ | 5 | 2,700 (6,800) | 27 % | 1.03 | +0.03 |
| B | 6 | 2,200 (9,000) | 22 % | 1.07 | +0.04 |
| A | 7 | 800 (9,800) | 8 % | 1.13 | +0.06 |
| S | 8 | 199 (9,999) | 1.99 % | 1.20 | +0.07 |
| S+ | 9 | 1 (10,000) | 0.01 % | 1.25 | +0.05 |

- **Shape.** A bell centred on C/C+:
  - typical C–B: 74 % of rolls, income ×1.00–1.07;
  - unlucky F–C-: 16 %, ×0.85–0.96;
  - lucky A–S+: 10 %, ×1.13–1.25.
- **S+** is 1 in 10,000 per roll.
- **Every step rises.** Income climbs 3–7 points per grade, so a B (×1.07) visibly out-earns a C (×1.00) on the stat line, as the owner asked.
- **Averages.** The mean multiplier is **×1.027** and the median grade is **C+**.
- **On view per zone** (30 fresh blocks): F 0.45, D 1.35, C- 3.0, C 7.5, C+ 8.1, B 6.6, A 2.4, S 0.6. An S+ shows up about once per 10,000 blocks rolled.
- **Economy.** The mean is ×1.027. Auto puts the best grades on show, so the exhibited mean is higher: **Assumption** ×1.05–1.10 until ECO-02 measures it. Prices are retuned together with the curve in section B.

**Rarity order.** Income = zone base × rarity × size × variant × stars × stamp × Spark. The checks below use a normal-variant ★1 pet without a stamp.

- **At equal size, no tier overlaps the next** (× zone base): Common 0.85–1.25, Uncommon 1.275–1.875, Rare 2.55–3.75, Epic 10.2–15, Legendary 34–50, Mythic 93.5–137.5, Celestial 255–375, Transcendent 765–1,125, Divine 2,720–4,000.
- **The owner's rule, worst case.** Common never comes from Large or larger blocks (class pools; the rev 38 size-class fallbacks move no roll to Common in the current catalogue), so the best Common is a Medium block at size 1.25 and grade S+: 1.5625 × base. The poorest Rare is a Small block at size 0.8 and grade F: 3 × 0.8 × 0.85 = 2.04 × base. The ratio is 0.77, the same in every zone:

| Zone | Birch | Amber | Coral | Pine | Forge | Grotto | Polar | Sanctuary |
|---|---|---|---|---|---|---|---|---|
| Best Common /s | 1.56 | 15.6 | 156 | 1.56K | 15.6K | 156K | 1.56M | 15.6M |
| Poorest Rare /s | 2.04 | 20.4 | 204 | 2.04K | 20.4K | 204K | 2.04M | 20.4M |

- **Bounds for tuning.** The highest multiplier divided by the lowest is 1.47. It must stay below 1.5 (the Common→Uncommon step at equal size) and below 1.92 (Common vs Rare at worst sizes). ECO-02 and QLT-01 assert both bounds.
- **Not Spark's doing.** Size alone already lets a Medium Common out-earn a Small Uncommon. The variants (×1.5/×3/×8) and stars (×2.5) outrank a rarity step on purpose. None of this changes.

### A3. Where it shows (at a glance)

| Surface | Shows | Notes |
|---|---|---|
| Ice block chip (R2) | Grade plate beside the rarity chip. F–C- are plain; C–B have a small spark mark; A and S a bright mark; S+ shimmers. | Visible before any thaw or purchase. The plate is neutral and never uses a rarity colour. Text ≥ 18 px on a phone. |
| Catch reveal | "Spark B · income ×1.07". **Best yet!** shows when the catch beats the player's best of that species. | The first card ever explains Spark in one line. An S+ catch uses the Mythic+ rare-find banner (JUI-01). |
| Pets panel (rev 37 layout) | Grade at the card's top right; "Spark B · income ×1.07" in the detail view; Keep best in release mode. | The grade is a letter, never a star: ★ means evolution. |
| Bestiary entry | "Best Spark: A" at every research level, because it is the player's own record. The list row shows the best grade. | No new buttons (rev 35). No Spark chances anywhere. |
| Exhibit tag and follower | "Name · B". S and S+ pets carry a soft glint everyone sees. | The glint is off with Low effects. At most the 20 nearest glints are drawn. |
| Trade window | Grade on every offered card | Values come from the server |

### A4. Interactions

- **Variants:** the grade is rolled independently and is not an album key. The best grade is tracked per species.
- **Evolution (R9):** inputs still need the same species, variant and star. The result keeps the **best grade** of the three, as it keeps the largest size. This is the only way to raise a grade; it is free and deterministic.
- **Exhibit Auto:** ranks by income, which now includes Spark. Ties go to the better grade, then the newest pet.
- **Collection cap and release (R7):** the release flow gets **Keep best**.
  - It works per species + variant and keeps the top K by income. K is 1, 3 or 6; the default is 3, because evolution needs three.
  - It only selects up to a chosen rarity; the default is Rare.
  - It never selects pets that are locked, on show, following or in a trade, nor S/S+ pets unless the player ticks them.
  - Releasing S or S+ needs the same confirmation as Epic+.
- **Trading:** the grade travels in the pet record and the trade ledger. Bound pets keep their grade.
- **Fixed and paid sources:**
  - The Starter Pack pet is a fixed C+, shown in the offer.
  - Thaw Charge cracks a block whose grade is already shown.
  - Core Ice, Ember and comet pets roll their grade normally (free).
- **Titles (R23):**
  - Bright Eye: 10 catches of grade S or better.
  - Spark Scholar: a best of A or better on 30 species.
  - Pristine Finder (secret): any S+.
  - There is never an "all S+" goal.
- **Save data:**
  - New fields: `PetRecord.sk` (1–9), `album[sp].b` (best grade, never lost) and `stats.byGrade`.
  - Existing pets get **C+**, the median grade (×1.03).
  - Sanitize turns anything that is not an integer 1–9 into C+. No schema bump.
- **Analytics:** `PetCaught` gains `grade`. A new `SparkBest` event fires when a species best goes up.

### A5. Server authority and exploits

- **Who rolls:** only the server, as part of the prize roll (R1, R20). Re-freeze, expiry and leaving keep or discard the grade and never reroll it.
- **Display only:** the block attribute `Spark` is for display.
- **Remotes:** none accepts a grade. Forged records change nothing, because the server reads `sk` from the profile.
- **Public anyway:** every client sees every block's grade, so datamining gains nothing.
- **QA:** grants with a set grade are possible in Studio only (allowlist).
- **Contested S+ blocks:** a contested S+ block goes to the first valid trace under R5, as with comets.

### A6. Paid-random rules

- **No reroll** of any kind. Coins are buyable through coin packs, so a Coins reroll would be a paid random item (`docs/research/MONETIZATION_POLICY.md` R1). Rerolls on a timer are excluded too.
- **No paid grade.** No product, pass, VIP perk, festival, boost or weather changes a grade or its odds; that would be a probability modifier (policy R3).
- **Why it stays outside the paid-random rules:** the grade is rolled for free at spawn and shown before any spend (policy R4), and that covers Thaw Charge too.

### A7. Retention, and young players

**Hypotheses** (to measure, not promised):

- Every block becomes a choice.
- Since the rev 29 even spread, the far end of a zone is worth the walk.
- Long zones keep a goal that never runs out.
- High grades create trade demand and something to show off.

**What to measure:**

- The share of catches at A or better. Rolls give 10 %; a higher share means players hunt.
- `SparkBest` per session.
- Keep best use and release volume.
- D1/D7 of players with at least one S catch vs those without. This shows a correlation only.

**Guard rails (audience 9–16):**

- Income moves by −15 % to +25 %, and typical pets sit within 7 %. Playing on always beats grinding grades.
- Spark gates nothing.
- No timers, streaks, limited-time grades or leaderboards. Titles are reachable in normal play.
- Grades are visible before the thaw, so there is no gamble.

## B. Zone pacing curve (approved)

### B1. Today (sim, free-to-play median, active play)

- **Time in each zone:** Birch 6.2 min, Amber 12.1, Coral 30.9, Pine 39.4, Forge ≈73, Grotto ≈126, Polar ≈204 min.
- **Steps:** ×1.95, 2.55, 1.28, 1.86, 1.72, 1.62.
- **Problem:** Coral is long for an early zone, and the step from Coral to Pine is almost flat.
- **Caveat (Codex full audit 2026-12-04, 2.3):** the sim always exhibits the best pets and pays income straight into the wallet, with no collector trips, so these times are optimistic. ECO-02 corrects the model before the retune.

### B2. Curve

**Time in zone k = 5 min × 1.9^(k−1).** Zones 1–3 get faster and zones 6–7 slower; the free-to-play total to the Sanctuary stays about 8.2 h.

| Zone | Today | Target time in zone | Next unlock at (f2p) | `--check` window | All passes (≈0.5×, reported) | Longest wait (reported) |
|---|---|---|---|---|---|---|
| 1 Birch | 6.2 min | 5 min | 5 min | 4–6 min | 2.5 min | ≤ 2 min |
| 2 Amber | 12.1 min | 9.5 min | 14.5 min | 12–17 min | 7.3 min | ≤ 2 min |
| 3 Coral | 30.9 min | 18 min | 33 min | 27–38 min | 16 min | ≤ 5 min |
| 4 Pine | 39.4 min | 34 min | 67 min | 55–80 min | 33 min | ≤ 5 min |
| 5 Forge | ≈73 min | 65 min | 2.2 h | 1.8–2.6 h | 66 min | ≤ 10 min |
| 6 Grotto | ≈126 min | 124 min | 4.3 h | 3.6–5.0 h | 2.1 h | ≤ 10 min |
| 7 Polar | ≈204 min | 235 min | 8.2 h | 7.0–9.5 h | 4.1 h | ≤ 15 min |
| 8 Sanctuary | open | open | — | — | — | ≤ 15 min |

- **Passes:** today about 2× faster; capping that at 1.5× is still an open owner decision from rev 11.
- **Wait limits and cycle feel** are **Assumptions**. A cycle (thaw + catch + walk) should take about 10–15 s in zones 1–2 and 30–45 s in zones 7–8.
- **How it gets harder:** through seams, rarer pets and smarter runners, never through longer holds (owner brief).

### B3. What each zone introduces (all at launch)

| Zone | Main mechanic | Harder | Keeps it from feeling grindy |
|---|---|---|---|
| 1 Birch | The core verbs; Spark | Arc and zigzag seams only, tolerance ×1.15, runner 15 vs walk 16 | A purchase about every minute; 3 Field Notes |
| 2 Amber | First Titan/Core blocks on view; **Digger** pets burrow | Jagged seams; first Mythic; runner 16.2 vs 17.4 | The giants show the next heater; 3 Field Notes |
| 3 Coral | **Shell blocks**: a shell face, then an inner face (same work) | A rarer mix; runner 17.4 vs 18.7 | 4 Field Notes; Medium blocks mid-zone |
| 4 Pine | **Night animals** (R25 content); glowing eyes at night | Gorge corridors; tricks ×1.1 | Night every 30 min, no timer; 4 Field Notes |
| 5 Forge | **Overdrive** (free, heater 5+); **warm vents** | Bolt seams; first Celestial | A skill payoff on long blocks; 5 Field Notes |
| 6 Grotto | **Co-thaw** on zone 6–8 Titan/Core blocks; rarity glow | First Transcendent; tolerance ×0.95 | A reason to play with friends; 5 Field Notes |
| 7 Polar | **Slick ice** sheets; **Slider** penguins and seals; two Aurora-only species | Ring seams; 5–12 s catches | Aurora as a free treat; 6 Field Notes |
| 8 Sanctuary | **Rite seams** (one lit seam at a time); **Sun Gate** rays | Divine catches 12–20 s; tolerance ×0.92 | No end target; 6 Field Notes |

Exact rules: GAME_SPEC R26–R34 and §3 "Zone pacing and zone mechanics".

### B4. Risks and sim checks

1. **A slow late game is the main churn risk.** Polar takes about 9 sessions of 25 min. Mitigations: Field Notes, the Spark hunt, night and Aurora species, Titan/Core goals, the wait limits, and Core Ice every 7 min. Measure the zone and the minutes since the last progress beat at session end.
2. **Walking:** the zone 8 entry is about 3.5–3.8 min from the pen at walk 16 (ECO-01-AC3).
3. **Difficulty for young players:** each harder lever waits for the CAT-02 phone verdict and is tuned in playtests.
4. **Content cost:** five M–L mechanics now ship at launch (owner decision), so M3 grows.
5. **Low grades may pile up.** R20 rerolls a slot only on a crack, so skipped low-grade blocks stay on view. A full-server bot check is needed. A rule that melts stale blocks would change R20, so it is an owner decision.
6. **Chip density on phones:** confirm with screenshots.

Sim checks are ECO-02-AC1…AC3.

## C. Plan

New features (the next spec revision; ECO-01 then depends on ECO-02, because its AC1 checks the §1 windows that only the retune can meet):

| Id | Milestone | Title | Depends on |
|---|---|---|---|
| ECO-02 | M1 | Economy sim: live play model (audit 2.3, 2.7), pacing curve retune, Spark and zone mechanics | none |
| QLT-01 | M2 | Spark: server roll, income, save data and evolution | ICE-04, PET-01, PET-02 |
| QLT-02 | M3 | Spark on blocks, reveal, Pets, Bestiary and pens; Keep best and titles | QLT-01, EXH-01, ALB-01, CNT-02, TTL-01, JUI-01 |
| QLT-03 | M4 | Spark in trades and paid grants | QLT-01, TRD-01, TRD-02, SHP-01 |
| ZON-02 | M3 | Zone levers: seam styles, tolerance, trick rate and Diggers | ICE-07, CAT-03, ARC-01 |
| ZON-03 | M3 | Field Notes | ZON-01, TTL-01, EXH-01, ECO-02 |
| ZON-04 | M3 | Night animals and the Aurora species | WTH-02, CNT-01, ALB-01 |
| ZON-05 | M3 | Coral shell blocks | ZON-02, ICE-08 |
| ZON-06 | M3 | Overdrive and Forge warm vents | ZON-02, UPG-01, HTR-01 |
| ZON-07 | M3 | Co-thaw and Grotto rarity glow | ICE-06, ZON-02 |
| ZON-08 | M3 | Polar slick ice and Slider pets | ZON-02, CAT-03, WLD-03 |
| ZON-09 | M3 | Sanctuary rite seams and the Sun Gate | ZON-02, ALB-01, TTL-01, WLD-03 |

Build order: ECO-02 → QLT-01 → ZON-02 → QLT-02, ZON-03, ZON-04 → ZON-05 … ZON-09 in zone order → QLT-03 with trading.
