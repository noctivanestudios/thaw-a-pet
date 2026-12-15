# Owner input 2026-12-09: boost chip tips, zone-gated events, rail names

Relayed by the coordinator (English, as sent to the HUD agent):

1. On the "Core Warmth 3:42" boost chip:

   > I don't understand what it gives. A description somewhere would be good, at least on hover.

   Brief: a one-line description for every boost chip (Core Warmth: thaw speed x1.2; Income Rush; any
   other boost chip), on mouse hover, tap and gamepad selection, auto-hiding; numbers from config, never
   typed twice; minimal text; readable at 667x375 and on desktop, inside safe areas, no overlap, with gaps.

2. Events:

   > No info about events from zones the player has not unlocked.

   Brief: inventory every announcement surface (HUD chips, countdowns, toasts, world-wide FX and sounds,
   notifications, map markers) with its zone and hide them for players without that zone. Core Ice (the hub)
   stays visible to everyone. Server-side per-player sends where possible (no leaking via attributes or
   remotes); client filtering only for what must replicate to everyone. Unlocking a zone mid-session starts
   showing its events.

3. On a screenshot of the rail (caption "Trophies", hover tooltip and panel title "Achievements"):

   > why is it not consistent??

   Brief: one name everywhere the player sees it ("Trophies": caption, tooltip, panel title, any toast naming
   the panel); internal ids unchanged; audit the other rail buttons (the Upgrades caption read "Upgrade").

Spec revision 158 (`design/GAME_SPEC.md`, `design/DECISIONS.md` "Spec revision 158"); plan HUD-01, EVT-01.
