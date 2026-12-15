# Coordinator handoff 2026-12-09 (continues COORDINATOR-HANDOFF-2026-12-08.md)

Integration branch: `integration-10` (worktree `.claude/worktrees/integration-10`), head 57b36c1 at the
time of writing, `World.BUILD_VERSION` 54. Rojo: `rojo serve default.project.json --port 34880` from the
integration-10 worktree (background shell of the coordinator session; the Studio plugin needs Connect).
Studio place "Thaw a Pet!" (placeId 91425961797923, Team Create). The world is code-built: after a sync run
`tools/studio/rebuild-edit-world.luau` (its reply may time out; check BuildComplete and the version).

## Owner decisions today

- Sounds parked: the owner picks all sounds later (AUD-01, PSND-01 blocked).
- Rev 162b breakout: control lock ~1.2 s kept.
- Vouchers (rev 163 draft, `docs/notes/VOUCHERS-163.md`): every Robux offer becomes a tradable voucher
  with an inventory. 8 owner questions open (pass check, prices, one-sided gifts, 24 h hold, regional
  price check, vouchers for pets, rail button vs Shop tab, "use now?"). No products created.
- Analytics/admin (rev 164, `docs/notes/ADMIN-CONSOLE-164.md`): everything inside Roblox (no VPS, no
  money); no chat logging; admin console WITH actions; the admin place is mainly for live-ops (server-wide
  boosts, events, announcements, schedules). Owner steps to create/publish the admin place are in the note;
  nothing published.
- World: no round shapes (RoundLint); no small decor ponds outside the hub (large ponds: max 1 per zone,
  not every zone — proposal Coral lagoon / Grotto cave lake / Amber flooded quarry awaits the owner; keep
  or drop the small Coral tide pools and Grotto spring also awaits the owner).
- Radiant Scar (`sanctum`): crater kept, tail removed, oblique-impact butterfly ejecta, zone-wide gold
  spread from the crater (densest at the crater), Hidden Shrine removed from the rim; its secret
  `sec.shrineBell` moved to the Heartwood keeper shrine (owner "та" = move). Golden air in the Scar and the
  Heartwood (area look), rest of the world unchanged.
- Heartwood (SCAR-05): giant tree x3 at the zone centre (crater fixed on the left,
  `HeartwoodLayout.CRATER_SIDE = -1`), massive asymmetric surface roots over the walls, grove decor,
  everything gold ("fully infected"), golden aura, asymmetric gold veins, domed crown covering ~94 % of the
  zone, far gold Highlight so the tree reads from Polar, shrine turned 180 deg between roots.
- Open owner question: the observatory's 12-sided drum/faceted dome still reads round — keep or redesign.

## Merged today (integration-10)

Forge+Amber decor; houses at player scale; vouchers design; journal+live-ops+admin place; Heartwood
(built, moved, x3, looks rounds 2-3); world lint debt; round-shapes pass; Studio point fixes rounds 1-2;
moths polish; Forge lava fall rounds 3-5; no small ponds; crater butterfly + polish + gold spread;
live-ops fixes (Studio heartbeat without JobId, toast text); EventGate spec allowlist; features.json
section signs restored.

## Verified

- Offline after the last merge: rbx-check PASS; world/Heartwood/crater specs 171 pass, 0 fail.
- Studio QA reports in `docs/qa/` (STUDIO-VISUAL-WORLD, -2, STUDIO-PETS-LIVEOPS, STUDIO-LAVAFALL-R3,
  STUDIO-CRATER-LAVA-PONDS, STUDIO-HEARTWOOD-R2, all 2026-12-09).
- Known runner quirk: pet specs (PetBuilder, PetAnim) must run WITHOUT `--dom`; with it they fail 24 tests
  on every base ("not a pet model").

## Not yet seen in Studio (next step)

Build 54: Heartwood round 3 (Polar far glow — does fog cover a Highlight?, massive roots and saddles,
shrine approach, shade under the crown, gold ground vs ice blocks, cameras), crater polish + gold spread
(`zone_polar` view vs the owner's screenshot, path readability, `Ground/Spread` Trimmed attribute), Forge
round 5 (lava eye25/front, nook, icicle drips, freed pond spots). Then the admin place in a separate
Studio window (owner), the multi-client QA pilot, LAUNCH-01..05 approvals.
