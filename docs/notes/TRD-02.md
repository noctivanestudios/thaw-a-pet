# TRD-02 notes: durable trade commit and recovery (code and offline tests; Studio pending)

GAME_SPEC §4 Trade (ledger), §5 `pendingTrade` / `tradeHistory`, R17 (a failed load never becomes a
new player). No spec revision.

## Protocol (Data/TradeJournal, pure; Data/TradeStore, the ledger adapter)

1. **Check** both profiles: every offered pet still owned, unlocked, unbound; room for the incoming
   pets (cap 500); no other pendingTrade; enough DataStore request budget (standard read and write
   at least 12, audit M2). Otherwise abort ("changed", "full", "busy"). Systems/Trade has already
   counted the commit for pacing (20 s apart, 60 per hour) and set the pending lock on the gives.
2. **Pending**: `pendingTrade = id` in both profiles, saved in parallel with `PlayerData.saveConfirmed`
   (the confirm predicate checks the id is still there). A save that fails or throws, or a player who
   left, aborts: pendingTrade is cleared in every profile still here and nothing is written to the
   ledger; a stored pendingTrade (a player who left) is settled at the next load, which writes
   `aborted`. After the saves, offers and room are checked again ("changed", "full"; audit M3, L6).
   From step 2 until the trade settles, `Pets.isTradeLocked` covers the gives for every removal path
   while the live pendingTrade holds the id (audit M3).
3. **Decide**: one conditional `UpdateAsync` on key `trade_<id>` in `ThawPet_<channel>_Trades_v1`
   (returns nil when the key exists, so the first decision wins). The ledger holds both sides' full
   pet records (grade included, nickname dropped), names and the time. No answer after 1+3 tries
   (1, 2, 4 s): outcome unknown, nothing is assumed.
4. **Apply** in memory without yielding, idempotent by pet uid and guarded by `pendingTrade == id`:
   gives removed (place freed, follower dropped), received added (`src = "trade"`, `at` = trade time,
   unlocked, no nickname), discovery and best grade noted, history entry first (cap 20),
   `stats.trades + 1`, `pendingTrade = ""`. Then both profiles save. A give already gone at apply
   time is reported (`missing`): the server warns and logs `TradeAnomaly` (must never happen).

Recovery: a PlayerData ready step (`Trade.settle`, registered before the first load) runs before the
profile is published: repair, then `TradeJournal.recover` reads or decides the ledger (`aborted` if
nothing was decided) and applies or clears. An unreadable or unreachable ledger kicks the player with
the busy message (R17-like); the next join retries. In session, an unknown outcome keeps the pets
locked and retries the ledger at 10, 20, 40, 60, 120, 300 s and then every 300 s while the player
stays (audit L8); a decided ledger unlocks.

## Offline evidence

- `tests/TradeJournal.spec` 19 pass (14 + 5 audit cases: low budget, a give removed / locked /
  bound during the pending save, a collection filled during it, a missing give at apply, ledger size): a crash after every step (checked, pendingSet, pendingSaved,
  decided, applied1, applied2) and a reload of both profiles; a leave at every step; a pendingTrade
  save that fails or throws; a step-4 save failure; an aborted race; an unknown ledger (recover
  refuses); a pet already moved, a forged party, a full collection, a busy profile; double apply;
  foreign and unreadable ledgers. Invariants after each: every pet has exactly one owner, sk kept,
  nickname dropped, places consistent, history carries the grade.
- Engine (`tests/TradeEngine.spec`, Studio): leave during the countdown, crash after the decision +
  `PlayerData.reloadForQA`, a throwing pendingTrade save (`Trade.env.failSave`), a ledger outage
  (`TradeStore.failNextForQA`), a pet removed during the countdown, double confirm and forged ids.
  Audit cases: stale Ready/Confirm refused, pacing and a low budget, the pending lock surviving a
  cleared open-trade lock, an invite to a thawing player.
  QA commands (Studio, QA allowlist): `tradeCrashAt(step)`, `tradeFailSave(userId)`,
  `tradeFailLedger(n)`, `tradeLedger(id)`.

## Studio checklist

Run in the TRD-01 slot (same two clients): `QA:Invoke("runTests", nil, "TradeEngine")`, then step 7 of
TRD-01 (close P2 during the countdown). Optional manual crash: `QA:Invoke("tradeCrashAt",
"decided")`, trade, then rejoin both: pets swapped once, history on both, no `[PlayerData]` kick.

## Evidence lines

- `--evidence "TRD-02-AC1=TradeJournal.spec: crash after steps 2, 3 and 4 (each side) then reload: every pet exactly one owner, no duplicate or loss (14 pass)"`
- `--evidence "TRD-02-AC2=TradeEngine.spec leave during countdown pass [Studio]: cancelled, pets unlocked, exhibits unchanged; manual 2-client check [screens]"`
