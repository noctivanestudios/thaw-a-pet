# Trading with nearby players

[Two-client Studio evidence for TRD-01 and TRD-02](../qa/dec12-184/trades/README.md)

## What exists

- `Logic/TradeLogic` (pure): offer parsing (≤ 6, no duplicates, strings ≤ 64), `offerBlock` (not
  owned / locked / trade bound), the session state machine (open → countdown → committing → closed;
  any offer change or Ready off clears both Ready and Confirm and stops the countdown; Confirm needs
  both Ready; a double Confirm is a no-op; the 3 s countdown), invite and accept checks with their own
  reason codes (prompt range 10 studs, server 12; 15 s expiry; 5 s cooldown; ≤ 3 pending), cards and
  received records (grade kept, nickname dropped), load repair.
- `Systems/Trade` (server): remotes `TradeInvite`, `TradeRespond`, `TradeSetOffer`, `TradeReady`,
  `TradeConfirm`, `TradeCancel`, all through `Guard.on` with rate limits and arg specs;
  same-server by construction (players are looked up in this server only), distance re-checked at
  accept; trade locks through `Pets.setTradeLocked` (follow, show, evolve, release and rename refuse
  "in trade"), cleared on cancel, leave, abort; player attributes `TradeOpen` (requests On and policy
  allows) and `Trading`. Restricted accounts: `IsPaidItemTradingAllowed` false or unknown hides and
  refuses trading (invite, accept and again at commit). Partner nicknames are never sent.
- Security audit 2026-12-04 (`docs/reviews/2026-12-04-trade-security-audit.md`): Ready and Confirm
  carry the offer version (stale ones refused "changed"); after a partner change the window marks the
  new cards and holds Ready / Confirm for 3 s; commits paced 20 s apart and 60 per hour; invites to a
  thawing player refused "trade focus"; `Name (@username)` on the request and the window; requests
  from blocked users declined without a card.
- `Controllers/TradeController`: a local ProximityPrompt "Trade" on every other player (10 studs, key
  T, gamepad Y, no hold) enabled only when both are open and not trading and the HUD is not in Thaw
  focus; the request card (popup tier, 15 s bar, Accept / Decline); the trade window on the HUD panel
  card (`Logic/TradeLayout`): two 6-cell offer grids with model, stars, Spark plate on every card,
  rarity rim, name on large cells; your cells open the
  picker (unlocked, unbound pets, best first); Ready / Confirm; the status line (tapped pet, countdown,
  "Saving..."); close = cancel. `TradeController.openHistory()` shows the last 20 trades.
- `Logic/TradeLayout` + `tests/TradeLayout.spec`: the arrangement per frame (side by side or stacked,
  bottom bar or right column, 3×2 / 2×3 / 6×1); 48 px targets, 12 px gaps, text ≥ 18 on phones, on all
  13 HUD frames.

## History and the picker

Pets shows Trades only after the first saved exchange. It opens the last 20 trades.
The picker starts with eligible pets. Bestiary has no wishlist action. There is no
SetWishlist remote, public list, partner payload or Wanted badge. Keep historical
lists private and inert. The original rev 101 notes are archival.

## Reproduction

Use two muted Studio clients with local mock profiles. On the mock server run
`game.ServerStorage.QA:Invoke("runTests", -1, "TradeEngine", -2)` and repeat with
`"TradeJournal"`. Pass the two current test IDs explicitly.

1. Walk P1 to ≤ 10 studs of P2: "Trade" prompt over P2 (T / Y / tap). Trigger: P2 gets
   "P1 wants to trade" with the bar; Accept: both windows open "Trade with ...". Screenshot both.
2. Picker: tap "+" → only unlocked, unbound pets; tap adds (green rim), Done. P1 offers 2, P2 offers 1.
   Every card shows its Spark plate; tap a partner card → status "Name, Rarity, Spark X".
3. AC1: both Ready; P1 changes the offer → both headers back to "Waiting", P2 sees the new card with
   a warm rim, "Their offer changed" and Ready / Confirm disabled for 3 s. Re-Ready,
   both Confirm → "Trading in 3..1" → "Saving..." → "Trade done!". Pets swapped, grades unchanged,
   no nickname on received pets; `QA:Invoke("trade", <userId>)` history +1 on both.
4. Locks: during an open trade, Follow / Show / Evolve / Release / Rename an offered pet → refused;
   after Cancel all work again.
5. AC3 (b) P2 Settings Trade requests Off → no prompt on P2; (c) a pending invite to P2 disappears
   when P2 turns Off; (d) at 30 studs no prompt, a forged invite refused "trade far" (TradeEngine covers
   the forgeries); (e) invite at 8 studs, P1 walks to 30 before Accept → "Move a little closer."
6. TRD-02-AC2: during the countdown close P2's client → P1 sees "Trade cancelled: P2 left", pets
   unlocked, exhibits unchanged.
7. Devices (Device Simulator on one client): Galaxy A06, iPhone 16 Pro Max, iPad, 1080p, a portrait
   phone. Check 12 px gaps between Ready / Confirm / cells / close, nothing under the jump button or
   thumbstick (touch controls are held while the window is open), text readable; gamepad can select
   cells and buttons. Output: no errors; `[Trade]` lines only for commits and aborts.
8. Audit L5: the request card and the window title read "Name (@username)"; P2 blocks P1 in the
   Roblox menu, P1 invites again → no card on P2, P1 sees "declined". While P2 thaws a block, P1's
   invite is refused "That player is thawing right now." Two trades within 20 s: the second Confirm
   says "Wait a moment before the next trade."
