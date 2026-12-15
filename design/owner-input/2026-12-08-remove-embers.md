# Owner input 2026-12-08: remove the Ember mechanic

> Amber це дуже дивна механіка, яка ще й активується автоматично. Нема розуміння як це фармити і для чого
> потрібно. Краще просто виключити її

Reading: "Amber" here is the **Ember** (§4 Bestiary, rev 35/130): milestone Embers used automatically on
entering a zone to spawn a personal block of an undiscovered species, the ember pits at zone entrances, the
Ember chips in the Bestiary header, Ember rewards in achievements. Not the Amber Quarry zone.

Coordinator plan (sent to the owner; reversible defaults):
- Remove the mechanic end to end: no Ember grants, no automatic Ember blocks, no ember pits, no Bestiary
  Ember chips, no Ember text. Profile field kept and ignored (additive rule, rollback-safe); no live players.
- Rewards that were Embers: Bestiary milestones keep their income bonus only; the 9 achievement Embers and
  the rev 148 140-found milestone Ember become Income Rush boosts (short, already a reward type).
- Conditioned species stay reachable without Embers (every tier keeps an unconditioned species; night and
  Aurora species at night/Aurora; inner species in the Heartwood). Ember-only paths in specs/sims go.
- Runs after BST-00 merges (BST-00 owns AlbumLogic/Economy ALBUM_GLOBAL now).
