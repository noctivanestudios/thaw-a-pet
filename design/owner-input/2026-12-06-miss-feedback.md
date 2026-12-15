# Owner input 2026-12-06: a miss is not shown; the red-orange ember is gone

## Verbatim

> я тут навів повз тріщину, по пеперше далі не реєструє, що я промазав
> І друге, попав той гарний червоно-оранжевий кружечок в місці де я цілюсь і який показує, що йде перегрів, і

(message ends there; "попав" = "пропав", disappeared)

Screenshot `img/2026-12-06-miss-no-feedback.png` (main 5f5b83f): beam aimed off the seams on a Medium block,
the beam is the plain light-blue cone, no mark at the aim point; the overheat bar at the bottom centre barely
filled.

## Reading

1. A miss must read at once: when the beam is off every seam the aim point shows it (the beam/ember turns
   warm, the bar fills visibly), not silently.
2. Bring back the red-orange ember at the aim point that showed the overheat building (rev 121 removed the
   "ball of light" and the on/off look switch to stop the flicker). It should grow hotter (colour, size, glow)
   with the overheat meter, change smoothly (hysteresis, no per-frame toggling), and never flicker.
Owner liked it ("той гарний червоно-оранжевий кружечок"). Goes into the thaw feel work (rev 125).

## Follow-up (verbatim)

> Ну крч, верни кружечок і виправ баг
> І ще нема звуків перегріву. Треба якийсь звук ніби лазер не може пробити льод

Reading (coordinator, for rev 125):
3. The "bug": firing off the seams while holding still registers nothing (R42 counts only moving time; a still
   beam pauses the excursion). Owner reads it as a miss that is not registered. Decision: firing the beam on
   the ice off every seam is a miss whether the hand moves or not: the ember shows it at once and the meter
   fills (the slip grace for brief slips stays). Re-check overheat gates in trace_sim.
4. Overheat sound: a "the laser cannot pierce the ice" sound while the beam is off the seams (a strained,
   deflected hum / scrape that grows with the meter), distinct from the melting sizzle; a sharper warning near
   full and a clear overheat sound at the overheat. Source from the Creator Store via the roblox-sfx workflow
   (verified IsLoaded + TimeLength), no uploads.

## Follow-up 2 (verbatim)

> зроби лінії чуть більшими візуально.
> [quoting the coordinator: "Зараз шкала росте, лише коли промінь рухається повз тріщину. Якщо тримаєш його
> на місці, промах світиться червоним, але шкала стоїть."]
> Треба аби теж в такому випадку рахувавсяч перегрів

Decisions (rev 125): a still beam off every seam fills the overheat meter too; seam lines drawn a bit
thicker (rev 115 THICK 0.09 / MIN_PX 5 -> about 0.12 / 7 px), hit corridor unchanged or wider.

## Follow-up 3 (verbatim)

> І щоб швидше перегрів збирався

Decision (rev 125): overheat fills faster on a miss (moving or still). Default: about 2x the rev 106 rate
(a 0.5 s sweep off the seams = one serious error instead of 1 s), slip grace kept short; zone allowances
(10..3 serious errors) unchanged; trace_sim fairness gates re-tuned deliberately (a careful player still
never overheats).
