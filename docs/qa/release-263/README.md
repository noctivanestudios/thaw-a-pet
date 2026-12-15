# R263 · Cases and Recovery preview · 2026-12-13

**The updated admin client passed the desktop preview and cancel check.** On 44524b8d the sixth recovery operation was hidden on both attempts. AdminApp blob `e84851bdc32c6253458b893d900844470e780b0e` exposed the last step via scrolling and cleared the stale footer.

| Path | Observed result | Evidence |
|---|---|---|
| Case list | Open c1 offered Confirm and Overturn. Confirmed c5 offered Recovery and Overturn. | [Cases](cases.jpg) |
| c1 confirmation | Preview displayed Confirm evidence for target 1. Close returned to Cases. | [Confirm](confirm.jpg) |
| c1 overturn | Preview displayed Overturn case for the same open evidence. Close returned to Cases. | [Overturn](overturn.jpg) |
| c5 recovery | Four profile summaries and six proposed steps. Step four requested 120 coins from 100 available and reported 20 outstanding. The final operation was unfreeze, uid ok, users {1}, target 1. | [Top](recovery-top.jpg) · [Bottom](recovery-bottom.jpg) |
| Cancel all previews | Footer cleared, both cases retained their states. Recovery reopened at scroll position zero. | [After Close](after-close.jpg) |
| No mutation | Each run recorded four previews, 14 successful authorization checks, zero commit requests and zero writes. Session teardown removed pending preview tokens. | [Measurements and request sequence](results.json) |

## Reproduction and scope

1. Run an isolated, muted, Studio 0/0 scratch with a fresh mock session and no LiveDevData. Keep the original startup mute and character sound guards. Only the existing disposable scratch was targeted. No new place, window, Rojo change or owner-session command was needed.
2. In Play only, mirror the admin project's GameData, PetMeta and Secrets catalogue mounts from the matching server code. Mount AdminProtocol, Handler, StaffKind, CaseKind and RecoveryKind from 44524b8d in transient copies. Keep admin init, Channels, Writer and Reader out of the fixture. Never start the admin server or use account search. The ordinary game place does not ship these admin components.
3. Follow the in-memory roster and handler pattern in tests/StaffAdmin.spec and the consoleFixture in tests/Recovery.spec. Use a synthetic reviewer (fixture 99), valid mock Admin roster and the real Handler and StaffKind.authorize. The synthetic target is 1. Seed c1 as open pet.dupe with reference open-evidence and c5 as the confirmed six-step fixture with confirmedBy 20 and reference bad. Resolve profiles from deep copies and use StorePort.memory for security, trades, staff, journal, admin and pet registry. No account was authorized or assigned a real role.
4. Expose only the isolated seat to a temporary preview-only adapter. Mock startup banner, local lookup, summary and empty live-ops replies. Use CaseKind.list and the real case and recovery previews. Refuse commits and all commands outside the narrow allowlist. Trap writes after initial seeding, compare every store, roster and profile with its initial deep copy at each request and exit. No approval, sanction, filter, audit write or real data path ran.
5. Run each unmodified AdminApp as a temporary LocalScript, hiding unrelated game HUDs. In the 1967×1124 desktop viewport, set the synthetic search field to 1 and use scoped Studio virtual mouse clicks on Player, Find, Actions and Cases. Preview Confirm and Overturn on c1 separately. Use Close each time. Preview c5, scroll six wheel steps over the body, close, reopen, close and reload Cases. Never click the final Confirm button or enter a reason. Captures are the game viewport at 1890×1080.
6. Release the handler session, remove temporary objects, restore the scratch HUD and stop Play. Both windows remained in Edit afterward. Scratch source and editor parity matched 659/659 against the current serving tree after each run. External work changed unrelated game and world files. No admin source was synced to the game project. Guard hash 1053756795 stayed unchanged. Each peer reported zero game audio sources and zero playback at entry and exit.

## Findings

- **High · Preview omitted part of a proposed action.** [Before](before-recovery.jpg) shows step six ending at its after value. The wrapped label reported TextFits false for 48 source lines. Window and canvas were both 723.68 px. Six scroll events left position at zero and the image was byte-identical. Reopening reproduced the failure. The fix reduces the lines per chunk from 60 to six. All eight resulting labels fit, canvas height reached 846 px and scroll position reached 122.32 px. The last line was readable at the bottom edge. Its label ended at rounded pixel 724. The lower edge has little spare room.
- **Low · Stale status.** [Before Close result](before-close.jpg) retained Previewing Recovery after dismissal. The revised client cleared the footer on all three preview types.
- The initial fixture setup omitted PetMeta, then the Secrets catalogue dependency of Migrate. Those two failed loads and six cascading require errors occurred before the first successful preview. The second run included both mounts from startup and recorded zero client or server errors. Its warnings were the local ConfigService failures in KillSwitch, LiveOps and Suspicion and the existing asset-type mismatch for 203785492. Exact messages appear in the measurements.

This checks the UI plus authorization and proposal logic in an isolated fixture. It does not cover real Staff.join, real account lookup, mobile layout, persistent stores, publication or execution of any proposed action.
