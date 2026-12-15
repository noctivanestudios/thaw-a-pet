# Field Notes review — 2026-12-04

Read-only roblox-reviewer pass on ZON-03 (Systems/Notes, Logic/NoteLogic, NotesController) after the
merge into main 7d5e1fe, relayed by the coordinator: no Critical, High or Medium findings. The Low items
were fixed on branch `worktree-agent-a3f4bf9fa7c3385ad` (after merging main a5b54c4). Each finding was
checked against the code before the fix; the offline tests below ran and passed, and the engine tests
are listed for Studio.

| # | Finding | Verdict | Resolution |
|---|---|---|---|
| 1 | GAME_SPEC R28 example payouts (Polar 19B, Sanctuary 570B) are stale | Confirmed: the rev 44 formula on today's unlock prices gives 12B and 370B (`tests/Notes.spec` reward test) | Spec rev 79 af48447: examples corrected, `noteCounts` added to §5 and the migration note; DECISIONS "spec revision 79"; `game-plan validate` ok, `guard` 72 -> 79 |
| 2 | `NoteLogic.apply` marks done inside its loop and the pay comes later; a nil `Wallet.add` is ignored | Confirmed (no double pay was possible: no yield in between, but a refused pay left a note done and unpaid) | e3ed55e: `NoteLogic.collect` counts without marking and returns the completing notes; `Systems/Notes` marks and pays each one together (`pcall(Wallet.add)`), and on nil or an error `NoteLogic.unmark` leaves it open one event short and warns. Tests: Notes.spec "collect leaves completions unmarked" (a mutation that marks in collect fails it); NotesEngine.spec "a failed pay leaves the note open" (Play) |
| 3 | The load repair runs in a spawned `onLoaded` on the live profile | Confirmed | e3ed55e: `Migrate.sanitize` calls `NoteLogic.repair` on the migrated copy inside the load's pcall; the onLoaded hook is gone. A missing field is filled quietly, a wrong type is reported. Test: Notes.spec AC2 sanitize part (a mutation that drops the call fails it) |
| 4 | `notesReset` keeps the session's paid list; `qaPlayer` falls back to the first player for a non-number uid | Confirmed | e3ed55e: `notesReset` clears `paid[p]`; `qaPlayer` returns nil unless the uid is a number. Test: NotesEngine.spec (Play) |
| 5 | Paid cracks (Thaw Charge) would count for notes | Confirmed as a gap (nothing marks a paid crack yet) | e3ed55e: `Rewards.Prize.paid: boolean?`; Notes ignores a grant with `prize.paid == true` (as it ignores `bound`). Expectation for the P0 thaw in `docs/notes/ZON-03.md`. Test: NotesEngine.spec (Play) |
| 6 | `:: any` casts in NoteLogic and Systems/Notes | Confirmed | e3ed55e: `twist: string?` on `Pets.Species`; typed flag lookup (`flagOf`) and typed flag copy; f71b99f: the controller's `nil :: any` placeholders became optional types |
| 7 | NotesController measures with `Enum.Font` through `GetTextSize`, not the labels' FontFace; a local named `wait` | Confirmed | f71b99f: `TextService:GetTextBoundsAsync` with `Theme.font` faces (cached; `GetTextSize` with the same family only if it fails); the tab and the zone card lay out in their own threads (one tab refresh at a time; a card measured after the player left the zone is dropped); `wait` renamed `sinceStep` |

## Evidence (offline, after the fixes)

- `lune run tools/sim/run_specs.luau Notes.spec`: 9 passed; Data 11, Conditions 6, Catalog 5, Ui 8,
  Economy 8 passed; Titles 5 passed and 2 engine skips; Album 13 passed and 4 engine skips;
  NotesEngine 4 skipped (needs Play).
- `node tools/rbx-check.mjs`: PASS. `node tools/sim/economy_sim.mjs --check`: check PASSED.

## Needs Studio

`QA:Invoke("runTests", uid, "NotesEngine")`: 4 tests (the new one covers items 2, 4 and 5 in the live
server). The client measuring (item 7) shows in the Notes tab and the zone card screenshots of the
`docs/notes/ZON-03.md` checklist.
