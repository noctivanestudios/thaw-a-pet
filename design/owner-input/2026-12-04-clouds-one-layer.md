# Owner input 2026-12-04 (night): clouds one layer, slow, 75 %

Sent with a Studio screenshot of the round-6b clouds seen from below (stepped slabs: boxes on 2-3 height
steps, each with a separate darker underside).

## Verbatim

> хмари мають бути з 1 шару, не з 2-3. І рухатись повільно. і мати прозорість 75%

## Reading (decided while the owner was away; reversible)

1. One layer: every cloud is one flat slab at one height and one thickness (no height steps, no separate
   darker underside part); its outline stays an irregular union of grid cells (no symmetry, no repeats).
2. Slow motion: clouds hang in the world (not carried with the player) and drift slowly with one wind;
   the earlier whole-field turn around the player is gone.
3. "прозорість 75%" read like the aurora (owner confirmed that reading for the aurora the same night):
   75 % visible, Transparency 0.25. One value: `SkyData.TRANSPARENCY`.

## Follow-ups the same night

> І може чуть чуть нижче їх

The layer moved down from 440 to 370 studs above the sky rig (`SkyData.ALTITUDE`).

> При clear skies бачу по краям достатньо хмар, а прям над хабом щось їх дуже мало. Чуть збільш кількість хмар

The old field placed its clumps by distance from a lagged centre. Now 40 clumps (was 22) are spread
uniformly over the whole wrap square, so the clouds are as dense over the hub as at the edges: 60 clouds
in total. Clear weather shows 60 % of the clouds by day (was 50 %) and 40 % at night (was 35 %).
Sky.spec checks every quarter of the field and the middle.

## Sections (2026-12-04 night, after the self-lit slabs)

With a screenshot of two slabs overlapping:

> і що ти зробив? Чому тут шари хмари нашаровуються один на одний? Дивись, воно все має бути одним слоєм. Ні зверху ні знизу. Секції хмар - квадрати одного розміру. Хмара можне складатись з кількох секції, і хмари можуть бути малі (від 3 секцій) до великих(15 секцій-квадратиків). Секціх НЕ ПЕРЕСІКАЮТЬСЯ, і НЕ НАКЛАДАЮТЬСЯ одна на одну.
> І секції не мають розташовуватись симетрично

> Квадратики секції смари мають мати заокруглені краї там, де вони не з'єднуються з іншими сенкціями(тобто там де виступають назовні)

> Сонце і місяць мають бути теж квадратні, пласкі, з заокругленими краями

How each request was read (decided without asking, as ordered):
- **One flat sheet.** A cloud has no thickness and no top or underside. It is drawn on the underside of
  one invisible carrier part, as a SurfaceGui.
- **Sections.** Every section is the same square, 36 studs. A cloud has 3 to 15 sections, edge to edge on
  one grid, never overlapping. The outline has no mirror or turn symmetry, and no two clouds share one.
  Three sections can only form a line or an L, and both are symmetric, so the L is the one allowed shape.
- **Rounded corners.** A corner is rounded when no section touches it on either side, that is, when it
  sticks out. The radius is a third of a section. The straight parts are frames that never overlap, and
  each rounded corner is a clipped circle, so the 75 % visibility is the same everywhere.
- **Sun and moon.** Each is a flat rounded square: the engine's body with the client's rounded white
  square texture (`rbxasset://textures/ui/btn_white.png`).

## Balance and depth (2026-12-04 night, after gate 9)

With a screenshot of thin, stretched sheets:

> але щоб розташування секцій хмар не було незбаланованим. І добав їм глибини по висоті

How it was read:
- **"Ні зверху ні знизу" was over-read.** It meant no second layer above or below, not no thickness.
  Each cloud is now one 12-stud-deep block. Gate 9 also showed that the haze washed the flat
  SurfaceGui sheets out, at about 20 % visible.
- **Balanced.** The box's sides differ by at most one section. From 5 sections up, the outline fills at
  least 55 % of the box. The sections' mean sits near the box's middle. At most one section hangs on by
  a single side. No sections touch only at a corner, and there are no holes. Sizes peak in the middle
  of the 3–15 range.
- **One closed mesh per cloud.** It is built with EditableMesh as a Neon MeshPart, so nothing inside the
  cloud shows through the 75 % visibility. The corners that stick out are rounded top to bottom.
- **Fallback.** If editable meshes are refused, the clouds become non-overlapping Neon blocks with square
  corners. Before publishing, the owner must turn on "Enable Mesh / Image APIs" in the Creator
  Dashboard: game → Configure → Settings.
- **Sun and moon.** The texture moves to the filled `ui/RoundedRect8px.png`. Gate 9 found that
  `btn_white.png` drew hollow rings.
