# Studio three-player checks · e92f7acf · 2026-12-13

Chrrxs multiplayer group 428e4115-8105-43ac-be1c-c85e05a0b763 targeted the local scratch Edit session only. Server QA.runTests used three named local test players in the order −3, −2, −1. Each suite compared server pets, freed, coins, heater and active reservation before and 250 ms after the run.

| Suite | Passed | Failed | Skipped | State check |
|---|---:|---:|---:|---|
| PetMetaEngine.spec | 10 | 0 | 0 | No additional drift observed |
| OverheatEngine.spec | 8 | 0 | 0 | No additional drift observed |
| CoThawEngine.spec | 2 | 0 | 0 | **FAIL** on two players |
| Soc02.spec | 15 | 0 | 0 | No additional drift observed |
| CoreIceEngine.spec | 3 | 0 | 0 | No additional drift observed |

**Isolation defect.** Both CoThawEngine assertions passed, including the watcher exclusion. Its explicit participants −3 and −2 each retained one pet and one freed pet. Starting at zero coins, they retained 21,724,609 and 22,277,786 respectively. Player −1 had no measured drift. CoThawEngine.spec.luau lines 94–121 restore heater, zones, helper preference and position but omit the broader reward state. This was an in-memory test fixture leak. Compare each suite with its own baseline because subsequent runs started from nonzero state.

**Scope.** The PetMetaEngine suite included the stronger of two Hearth auras affecting the third player in range. The OverheatEngine suite included helper overheat versus reserver overheat. CoThawEngine tested Grotto Titan and Core Ice. No hardware inputs or visual multiplayer claims.

**Runtime.** The Studio server and all three clients reported PlaceId and GameId zero, no LiveDevData, zero game audio sources and zero playback before and after. The gameplay source guard was temporarily replaced by an in-memory stub returning true, retaining the original module untouched. ScratchSilence was ready on all clients. Log counts were 1 server error and 5 warnings, 11 errors and 1 warning per client. Sampled errors were “Workspace.__MCPEvalPayload:85: Expected identifier when parsing expression, got 'return'” during the QA bridge wait and “GetBlockedUserIds can not be called for guests!” from CoreGui. Only the first four error messages per peer were sampled.

**Cleanup.** Group teardown confirmed. Two subsequent inventories showed zero groups and exactly the original two Edit sessions. The original SilentSession returned to its original path with source and editor hashes 1053756795. All 615 scratch scripts and editor buffers matched Rojo after restoration, with just the two original local muting scripts. No project saves or published changes.
