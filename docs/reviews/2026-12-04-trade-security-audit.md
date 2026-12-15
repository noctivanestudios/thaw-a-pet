# Trade security audit — 2026-12-04

Scope: `main` @ 09b9f1b. Files: Trade, TradeLogic, TradeJournal, TradeStore, the PlayerData ready step, the PlaceLogic/Pets trade locks, TradeController, Net, the Trade*/Qlt03* specs, TRD-01/02, QLT-03, DECISIONS, GAME_SPEC R11/R40. Read-only review: no tests and no Studio runs. No Critical or High findings. I traced every leave, crash, shutdown, session-steal and rejoin interleaving through the commit protocol, and each one ended with exactly one owner per pet.

Attack surface (all through `Guard.on` with per-player buckets): TradeInvite(userId), TradeRespond(id ≤64, bool), TradeSetOffer({uid} ≤6), TradeReady(bool), TradeConfirm(), TradeCancel(), SetWishlist({sp} ≤5). Server to client: TradeSync and the attributes TradeOpen and Trading.

## Findings

1. **Medium: a last-moment swap is easy to miss, and Ready/Confirm are not tied to the offer the player saw.** TradeLogic.luau:197-257, Trade.luau:59-60, TradeController.luau:351,360,489-493. How it works: both players are Ready. The attacker swaps a ★5 crystal for a ★1 normal of the same species and presses Ready again right away. The victim only sees the headers go back to "Waiting". Nothing marks the changed cell and nothing pauses the buttons, so the victim taps Ready and Confirm from habit. A Ready that is still in flight when the swap lands counts for the new offer, so one tap can be enough. After the 3 s countdown the pet is gone. Fix: send `s.version` with Ready and Confirm and refuse "changed" when it does not match. On the client, mark the changed partner cells and disable Ready/Confirm for about 3 s after any partner change. This needs an owner decision because DECISIONS chose "no extra delay".
2. **Medium: there is no per-player limit on commits, so the DataStore budget and ledger storage can be used up.** Trade.luau:592-659, TradeStore.luau:60-68, DECISIONS.md:1786. Two clients working together can gift one pet back and forth about every 10 s. Each cycle makes 4 profile UpdateAsync calls and writes one `trade_<id>` key that is never deleted. A few such pairs slow other players' saves, push ledger decisions to "unknown" (which keeps pets locked), and grow storage toward the experience quota. Fix: add a commit cooldown per player (for example at least 20 s apart and at most 60 per hour). Before step 2, check `DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.UpdateAsync)` and abort with "busy" when it is low. Store compact ledger records and plan how long to keep them.
3. **Medium (latent duplication): only an in-memory lock protects offered pets between the check and the decision.** TradeJournal.luau:255-273 (up to about 24 s of yields), Pets.luau:204-235. `apply` skips gives that are already gone but always grants what the other side gave (TradeJournal.luau:151-174). Every current remover checks the lock (verified). However, running QA `tradeLock(uid, nil)` (QA.luau:249-265) during "Saving..." duplicates pets in Studio. Any future remover that skips the lock, such as the Thaw Charge use path or support tools, would duplicate pets in production. Fix: run `checkOffer` again after `savePending`. Make `Pets.isTradeLocked` also return true for the gives of a set `pendingTrade`. Raise an alert when `apply` finds a give missing.
4. **Low: borrowed pets count as discoveries.** TradeJournal.luau:167 leads to Album.luau:362-364. Lending pets to a friend or alt and getting them back unlocks zone milestones (permanent +2/3/5 % income, Coins, Embers; AlbumLogic.luau:317-328) and trade titles. The spec intends this and the rewards are bounded, so it is an owner decision. One option is to count traded pets for the Bestiary but pay milestone rewards only for caught species.
5. **Low: impersonation and harassment.** The invite card and the trade window show only the DisplayName (Trade.luau:219,256), so a copied display name can pass for a known trader. The server accepts invites the client UI would hide, during Thaw focus and from blocked users. Fix: show `@Name`, apply the Thaw-focus rule on the server too, and have the receiving client auto-decline blocked users.
6. **Low: received pets can push a collection past the 500 cap.** TradeJournal.luau:162-174. Room is checked only at step 1, and catches continue while the commit waits on saves and the ledger. Fix: check room again before the decision.
7. **Low: memory leak.** The delayed rate-drop report (Guard.luau:68-74) runs after `onLeave`. It re-creates `rejections[player]` (Trade.luau:783-791), and the Player object is then kept for the rest of the server's life. Fix: skip the hook when `player.Parent ~= Players`.
8. **Low: `resolveLater` stops retrying after 250 s.** Trade.luau:66,556-590. The pets stay locked and the player stays busy until they leave. Fix: keep retrying slowly, or tell the player to rejoin.
9. **Low: QA gating gaps.** The trade QA commands (Trade.luau:832-867) skip the UserId allowlist, and the `Trade.env` hooks exist in production builds (reachable only from server code). Studio `restoreQA` (PlayerData.luau:141-145) can leave a LiveDevData profile out of step with the dev ledger. Fix: call `QA.allowed(true, userId)` in each command and gate `Trade.env` on `IsStudio`.
10. **Low: docs don't match the code.** TRD-02.md:11-12 says an abort before the decision writes `aborted`, but the code does not (TradeJournal.luau:264-270). This is safe, because only the commit ever writes `committed`. DECISIONS says "every trade remote refuses policy", but SetWishlist, Ready and the other session remotes do not check it. The re-check at commit covers this. Fix the notes.

## Verified safe

- Ledger: a single conditional UpdateAsync, so the first decision wins and retries reach the same answer. An unknown result is never treated as a decision, and an unknown ledger at load kicks the player (R17).
- `pendingTrade` is confirmed saved, checked against the saved copy, before the decision. `apply` runs only while `pendingTrade == id`, and `recover` runs before the profile is published.
- Each player can be in only one session. `isBusy` also covers `pendingTrade` and `resolving`, and accepting an invite drops every other invite.
- Evolve, release, follow, show, rename and lock all refuse offered pets.
- Any change to an offer, or Ready going off, resets both players and stops the countdown. The timer checks the version, the commit starts only once, and Cancel is refused while committing.
- Arguments: Guard specs check userId (integer, not NaN, inf or 0), strings up to 64 characters and booleans, and refuse extra arguments. Offers and wishlists must be arrays without duplicates. Ownership, lock and bound are checked again at commit.
- Trading policy is false until PolicyService answers. It is checked at invite, accept and commit.
- Ledger keys are server-generated GUIDs (42 characters). Store names are separated by channel, Studio always uses dev, and unlisted places refuse players.
- Bound pets are never traded, and nicknames never go to the other player.
- The distance check uses the client-controlled character position, so a player can teleport, but the other player still has to accept. Both players must be on the same server by construction.

## Not reviewed

Runtime behaviour (no tests or Studio runs), visuals, Sync/Exhibit beyond their lock checks, Purchases, and Wally packages.

## Resolution (Trade agent, 2026-12-04)

Fixed on branch `worktree-agent-a47d0a9050754a8df` (commits 1b6254f server, f1d35f2 client, plus docs).
Offline evidence: `rbx-check` PASS; Lune Trade.spec 12, TradeJournal.spec 19, TradeLayout.spec 3 and
Qlt03.spec 4 pass. The engine cases (TradeEngine.spec, 12) need the Studio two-player slot.

| # | Severity | Verdict | Resolution | Evidence |
|---|---|---|---|---|
| 1 (M1) | Medium | Agree | Ready/Confirm send the offer version (`s.offer`, bumped only by offer changes); an older one is refused "changed". Client: new partner cards get a warm rim, "Their offer changed", Ready/Confirm disabled 3 s (coordinator decision; DECISIONS updated, "no extra delay" superseded). | Trade.spec "audit M1"; TradeEngine "audit M1 engine" (Studio) |
| 2 (M2) | Medium | Agree | Per-UserId pacing: 20 s between commits, 60 per hour ("trade cooldown", "trade limit", "partner cooldown" at Confirm). The commit aborts "busy" below 12 on the `StandardRead` or `StandardWrite` budget (the docs mark the `UpdateAsync` request type legacy and map UpdateAsync to both standard budgets). Ledger cards keep only rebuild fields, names capped; retention plan in DECISIONS (90 days, owner-approved cleanup job later). | Trade.spec "audit M2"; TradeJournal.spec "audit M2" (budget, size); TradeEngine "audit M2 engine" |
| 3 (M3) | Medium | Agree | Offers and room re-checked after the pendingTrade save ("changed"/"full"). `Pets.setPendingGives`: gives of a live pendingTrade are locked for evolve, release, follow, show, rename, lock and `Pets.remove`, independent of the open-trade lock, so QA `tradeLock(uid, nil)` cannot free them. `apply` reports missing gives; the server warns and logs `TradeAnomaly`. | TradeJournal.spec "audit M3" (removed/locked/bound mid-save, missing give); TradeEngine "audit M3 engine" |
| 4 (L4) | Low | Accept as built | Kept as the spec reads (coordinator); noted in DECISIONS as an owner option (milestones only for caught species). | none needed |
| 5 (L5) | Low | Agree | `Name (@username)` on the request card and the window title; the server refuses invites to a player holding a thaw reservation ("trade focus"); the client declines requests from blocked users (`StarterGui:GetCore("GetBlockedUserIds")` plus the core block events). | TradeEngine "audit L5 engine"; Studio checklist step 9 (TRD-01.md) |
| 6 (L6) | Low | Agree | Room checked again after the pending save, right before the decision. | TradeJournal.spec "audit L6" |
| 7 (L7) | Low | Agree | The reject hook records only while `player.Parent == Players`. | Code (Trade.start onReject); no offline test (needs a real leave) |
| 8 (L8) | Low | Agree | `resolveLater` retries at 10, 20, 40, 60, 120, 300 s, then every 300 s while the player stays; a decided ledger unlocks. | Code review; TradeEngine "ledger outage" covers the settle path |
| 9 (L9) | Low | Agree | Trade QA commands check `QA.allowed` (player commands need the QA allowlist); `Trade.env` hooks are read only when `RunService:IsStudio()`. The LiveDevData `restoreQA` vs dev-ledger gap stays a Studio-only caveat (dev stores only). | Code (Trade QA block, `IS_STUDIO` gates) |
| 10 (L10) | Low | Agree | TRD-02.md and DECISIONS now say that an abort before the decision writes nothing and the next load writes `aborted`; the policy line names invite, accept and commit as the checks. | docs/notes/TRD-02.md, design/DECISIONS.md |
