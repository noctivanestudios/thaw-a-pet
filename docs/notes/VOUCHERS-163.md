# Vouchers: tradable Robux purchases (spec revision 163, design draft)

Status: **design draft, not implemented, owner decisions open (section 10).** Branch `feat/vouchers-design`
from `integration-10` e38543f, offline, no Studio. Features VOU-01..VOU-04 in `design/features.json`; spec
revision 163 in `design/GAME_SPEC.md`; decision entry in `design/DECISIONS.md`. Nothing was created or
changed on Roblox, and no game code changed.

**Spec revision 169 (owner 2026-12-10, earned items):** the inventory also holds earned, account-bound items
(achievement Income Rush rewards), the panel and rail button are named **Items**, and every stack has an origin
(`paid` vouchers, `earned` items that never trade). Where this note differs, GAME_SPEC R48 (Origin, Items panel),
§4 Vouchers, §4 Trade, §4 Security (Items), §5 and §8 (Items panel) win.

## 0. Owner request and reading

Owner, 2026-12-09 (the last big mechanic before release): "Donations will be vouchers, like in Bee Swarm
Simulator. You buy it for Robux and can pass it to other players in trades, etc. This must apply to
everything. Make some inventory for this."

- "Donations" is the players' word for Robux purchases (UA/RU slang "донат"). It means the paid offers, not a
  tip jar. Player-facing text never says "donate" or "donation": Roblox's Community Standards ("Soliciting
  Donations") allow donation-style Robux prompts only when the buyer gets nothing in return, and our buyers get
  goods. The player words are **Shop** and **voucher**.
- Only the mechanic is taken: a Robux purchase becomes a **voucher**, an item held in the player's inventory
  that is either **used** (redeemed for its fixed effect) or **traded**. No name, art, text, layout or number of
  the reference game is copied.
- "Everything": all 12 current Robux offers become vouchers, including the six permanent passes (section 2).

## 1. The model in short

1. Every Robux offer is a developer product that grants **one voucher** of its type (12 types). No game pass is sold.
2. Vouchers are whole units in server-side stacks (`profile.vouchers[type] = count`); nothing is partly used.
3. **Use** (redeem) applies the offer's fixed effect, exactly as the purchase did before rev 163, at the moment of use.
4. **Trade**: voucher stacks ride the existing face-to-face trade window and its durable ledger, next to pets.
5. Nothing about a voucher is random; its effect is shown in full before the purchase, before use and in every trade.
6. Accounts with `IsPaidItemTradingAllowed` false (or unknown) cannot trade at all (unchanged): buy and use only.
7. Accounts with `ArePaidRandomItemsRestricted` true (R16) can neither buy nor use rate-boost vouchers.

## 2. Catalogue: every Robux offer and its voucher

Source: `src/shared/Products.luau` (9 active offers and 3 withdrawn keys, all ids still placeholders `0`), `Logic/PurchaseLogic`,
`Systems/Purchases`, GAME_SPEC §10. Voucher type keys equal today's offer keys, so saved receipts, pending
grants and analytics skus stay readable.

| # | Offer today | Voucher (type) | Use: what redeeming does | Stacking / caps at use | R16 | Suggested R$ (unchanged grid) | Listing |
|---|---|---|---|---|---|---|---|
| 1 | Wide Beam (pass) | Wide Beam (`wideBeam`) | Unlocks Wide Beam for this account forever: every thaw line melts 40 % faster (×1.4, R14) | Once per account; used when owned: refused "Already yours", voucher kept (it can still be traded) | yes | 79 | Unlisted |
| 2 | Double Coins (pass) | Double Coins (`doubleCoins`) | Unlocks ×2 Coins from thawing, exhibit income and Core Ice forever | Once per account (as above) | no | 149 | owner |
| 3 | Exhibit +3 (pass) | Exhibit +3 (`exhibitPlus`) | Unlocks +3 earning exhibit slots forever | Once per account | no | 199 | owner |
| 4 | Double Heat (pass) | Double Heat (`doubleHeat`) | Unlocks ×2 thaw speed on every block forever | Once per account | yes | 249 | Unlisted |
| 5 | Twin Beam (pass) | Twin Beam (`twinBeam`) | Unlocks the parallel second seam forever | Once per account | yes | 349 | Unlisted |
| 6 | VIP (pass) | VIP (`vip`) | Unlocks VIP forever: +1 exhibit slot, the VIP daily reward (20 min of income, at least 500 Coins), gold nameplate | Once per account; the daily reward is claimable at once | no | 399 | owner |
| 7 | Heat Rush (product) | Heat Rush (`heatRush`) | Thaw speed ×2 for 15 min; extends `boosts.heatUntil` (R14: extends, never multiplies) | Refused "Boost full (4 h max)" when the whole 15 min does not fit under 4 h; voucher kept | yes | 39 | Unlisted |
| 8 | Income Rush (product) | Income Rush (`incomeRush`) | Exhibit income ×2 for 30 min; extends `boosts.incomeUntil` | Same 4 h rule | no | 59 | owner |
| 9 | Coin Pouch (withdrawn, existing balances only) | Coin Pouch (`coinsS`) | Coins = 5 min of the player's steady income **at use**, at least 400 × best unlocked zone base (`PurchaseLogic.coinPackAmount`); pets received by trade in the last 24 h do not count toward that income (review M1) | The confirm shows the exact amount and Use sends it back; the server pays its own amount when it is at least the one shown, else refuses "Amount changed" and the confirm refreshes; refused "Coins full" only when the 1e18 cap would clip it | no | 29 | owner |
| 10 | Coin Chest (withdrawn, existing balances only) | Coin Chest (`coinsM`) | 20 min of steady income, at least 2,000 × zone base | As row 9 | no | 99 | owner |
| 11 | Coin Vault (withdrawn, existing balances only) | Coin Vault (`coinsL`) | 75 min of steady income, at least 9,000 × zone base | As row 9 | no | 299 | owner |
| 12 | Thaw Festival (product) | Thaw Festival (`festival`) | Coins ×2 for everyone in the **server where it is used** for 15 min; banner "Festival by <name>" names the user | Extends, max 2 h per server; refused "Festival full here (2 h max)" when 15 min do not fit | no | 149 | owner |

What changes for the buyer: the effect now happens at **use**, not at purchase. Coin vouchers therefore pay
the income of the moment of use (a voucher held from zone 1 to zone 5 pays zone-5 Coins); per Robux this is the
same value as buying later, which the old packs already gave. A festival voucher lets the buyer pick the server.

**Not vouchers, and why**
- Game passes as a product *type*: a pass is bound to the buying account by the platform and cannot move to
  another account. Roblox's Passes guide says to sell tradable items as developer products instead (section 3.4).
  The six pass effects become permanent **unlocks** saved in the profile after a voucher is used.
- Starter Pack and Thaw Charge: retired in rev 128 ("we do not sell pets"); their receipts keep resolving with
  nothing granted. No voucher grants a pet, a pet outcome, a heater, a crack or a token.
- Coins-priced items (heaters, tool rows, zones, follow slots, research): bought with Coins, not Robux; they are
  upgrades, not items.
- Earned effects (Core Warmth, the active bonus, achievements, titles, beam looks, decor): earned, never sold
  (rev 55, rev 111).
- The VIP daily reward: an effect of the VIP unlock, not an item.
- The used effect itself (a running boost, an unlock): bound to the account that used the voucher, never tradable.

**Existing pass owners.** None exist: every pass id in `Products.luau` is a placeholder and the SHP-01 owner
checklist (create the products on Roblox) has not been run (`docs/notes/SHP-01.md`). So the conversion costs
nothing if the owner confirms that no pass was created in Creator Hub (question 1). Fallback if any pass was
created and sold: its id goes into `Products.legacyPasses`; `Perks` keeps the runtime ownership check
(`UserOwnsGamePassAsync`, deny on failure) and treats it as that unlock for the session; the pass is taken off
sale; using a voucher of an unlock the account already has through the pass is refused "Already yours" and the
voucher stays (tradable). A pass is never turned into a voucher or a saved unlock (it can be refunded).

## 3. Platform rules (verified 2026-12-09)

Fetched 2026-12-09; Creator Docs pages carry `last_updated` 2026-12-09. Engineering reading, not legal advice.
`docs/research/MONETIZATION_POLICY.md` (2026-12-03) holds the wider research; this section re-checks what
vouchers touch.

**3.1 PolicyService** — https://create.roblox.com/docs/reference/engine/classes/PolicyService
- `GetPolicyInfoForPlayerAsync(player)` returns `IsPaidItemTradingAllowed`: required for "Any experience that
  allows users to purchase virtual items that they can trade with other players"; when true, "the player can
  trade virtual items that they purchased with in-experience currency or Robux". Also
  `ArePaidRandomItemsRestricted`. The call must be in `pcall`; it errors after more than 100 calls waiting on HTTP.
- Paid random items guide (https://create.roblox.com/docs/production/monetization/paid-random-items): "For
  ineligible users defined by the API, creators must not allow them to access the ability to trade the resulting
  outcome of a paid random item **or other paid items**."
- Community Standards, Paid Item Trading (https://about.roblox.com/community-standards#roblox-economy): "If paid
  item trading is available in a game, creators must use the IsPaidItemTradingAllowed attribute of PolicyService
  to ensure paid item trading is only accessible by eligible users."
- **Design.** Already built: `Perks.policy` caches both flags per session; a failed lookup is restrictive
  (`paidTrading = false`, `restrictedRandom = true`). `Systems/Trade` refuses every trade remote, hides the Trade
  prompt and re-checks at accept and commit. With vouchers this stays the rule: **such a player buys and uses
  vouchers but cannot trade at all** (pets included, as today). No per-item exception: whether "free pets only"
  would satisfy the rule is unverified (MONETIZATION_POLICY.md open item 3).

**3.2 Paid random items** — same guide; Community Standards "Paid Random Items".
- Paid random items are random outcomes bought directly or indirectly with Robux (capsule, enhancement,
  combination, probability modifier); bundling a random item into a pack makes the whole pack one.
- **Design.** Every voucher has one fixed, fully disclosed effect; no voucher is a pack, a draw, a reroll or a
  luck boost, and none can be bundled with one. Coin amounts depend on the player's own income (deterministic,
  shown exactly before use), never on a roll. Rate boosts stay in the conservative R16 reading (design A, the
  2026-12-03 grey zone): restricted accounts cannot buy them and, new in rev 163, cannot use them.

**3.3 Receipts** — https://create.roblox.com/docs/reference/engine/classes/MarketplaceService (ProcessReceipt)
- `ProcessReceipt` is called for unresolved purchases when the purchase completes, at a later successful prompt
  and when the user joins; there is no time-based retry; the callback "might run on two different servers at
  the same time"; `PurchaseGranted` "might still fail to be recorded"; unresolved purchases "are not removed or
  refunded". The official sample grants idempotently keyed on `PurchaseId`, and links session locking.
- **Design.** Unchanged router (`Systems/Receipts`): `PurchaseId` and a pending grant are recorded in the
  session-locked profile (ProfileStore), the save that holds them is confirmed, then the grant is applied, then
  `PurchaseGranted`. A failed save is `NotProcessedYet` with nothing kept; a crash after the save leaves a
  pending grant applied at the next load. The only new piece is the grant handler `voucher` (stack + 1), which
  never refuses (a full stack is a prompt check only, so a paid receipt is never left unresolved).

**3.4 Passes cannot carry tradable items** — https://create.roblox.com/docs/production/monetization/passes
("Gifting and trading")
- "Pass ownership can end at any time, such as when a trial ends, a purchase is refunded, or a player deletes the
  pass from their inventory, and the traded item stays with the other account. If you want players to trade an
  item, sell it as a developer product instead of granting it through a pass."
- **Design.** All six passes become developer products that grant vouchers. Trade-off for the owner: passes get
  the Roblox free-trial feature and regional pricing by default; developer products do not have free trials.

**3.5 Regional (managed) pricing and arbitrage** —
https://create.roblox.com/docs/production/monetization/regional-pricing,
https://create.roblox.com/docs/production/monetization/managed-pricing,
MarketplaceService `GetUsersPriceLevelsAsync`
- Regional prices are 30–100 % of the default price. "To prevent price arbitrage when users gift or trade items
  with different managed prices, you can manage in-game transfers with the GetUsersPriceLevelsAsync API." To
  enable managed pricing for developer products the guide lists, as step 2, "Implement the
  GetUsersPriceLevelsAsync method to regulate item transfers". Do not cache levels beyond the session; call at join.
- The managed pricing page says "New games and newly created items are enrolled in Managed pricing by default.
  Item-level opt-out is available at any time." The regional pricing page calls developer products opt-in.
  **The two pages disagree**, so each new voucher product's Managed Pricing setting must be checked by hand.
- Return shape: the guide shows `{ UserId, PriceLevel }` entries, the API reference says "a dictionary where the
  keys are user IDs (strings)". **Unverified**: confirm in Studio before use.
- **Design.** Recommended: **Managed Pricing off for every voucher product** (all buyers pay the default price,
  no arbitrage). Because new items may be enrolled by default and a slip would go unseen (review H1), the
  **price-level gate ships on**: `Vouchers.PRICE_LEVEL_GATE = true`, `PRICE_LEVEL_TOLERANCE = 0` (the docs'
  example, "the same price level"; any tolerance above 0 can be chained through a middle account, because stacks
  do not record where a unit was bought). Levels are fetched at join in `pcall`; a missing level refuses voucher
  cells (pets still trade); the gate is checked at offer time and again at commit. The owner turns the gate off
  only after confirming Managed Pricing is off on all 9 active products (approval 3), so friends in different regions
  can trade vouchers. A discount alarm backs it up: a voucher receipt whose `CurrencySpent` is below the product's
  default price logs a warning and the custom event `VoucherDiscount` (a Roblox Plus discount can also trigger it;
  it is a signal to check the product settings, not an enforcement). Price optimization tests (part of managed
  pricing) also show different prices; off with managed pricing off.

**3.6 Terms of Use and Community Standards** —
Terms of Use (effective 2026-11-01, page updated 2026-12-08):
https://en.help.roblox.com/hc/en-us/articles/115004647846-Roblox-Terms-of-Use;
Community Standards, Roblox Economy: https://about.roblox.com/community-standards#roblox-economy
- Terms 5.1: "Robux cannot be resold, transferred for value (except as expressly contemplated by the Roblox
  Terms), traded, or sold on secondary markets." Terms 6.5: purchases of Robux or Paid Services are final unless
  the Terms or law say otherwise.
- Fraud (Community Standards) includes "Engaging in off-platform, secondary market transactions for account
  access or virtual content from games", "Using third-party services to buy, sell, trade, or give away Robux",
  "Abusing refund or chargeback requests", and "Offering virtual content or functionality in exchange for Robux
  ... and removing functionality for buyers without proper notice".
- Contests: no games of chance or contests with Robux or real-money prizes.
- **Design.** Trades are item for item inside the game: no Robux field, no Robux transfer
  (`PromptRobuxTransferAsync` exists for Roblox Plus users and is **not** used), no "buy this for another player"
  flow, no codes or anything that leaves the game. The trade window never shows Robux prices (prices differ by
  region and would invite Robux valuation of player trades); it shows each voucher's exact effect. A voucher type
  is never deleted while players can hold it: a withdrawn offer stops selling, its vouchers stay usable and
  tradable (rev 128 removed only products that had never sold). We cannot police off-platform deals; the game
  offers no surface for them.

**3.7 Age, region and ratings**
- Restricted groups are Roblox's to define (officially confirmed for paid random items: UK under 18, Australia;
  `docs/research/MONETIZATION_POLICY.md` S9, S10). The game reads only the two flags; there is no age API for
  monetization, and none is needed.
- Content ratings (https://create.roblox.com/docs/production/promotion/content-ratings): the questionnaire asks
  whether users can buy digital goods and whether purchases are chance-based, and reminds that purchases must
  follow the Community Standards "including special requirements for Paid Random Items and Paid Item Trading".
  Before rev 163 no paid item was tradable (paid pets were Bound); from rev 163 **paid items are tradable**, so
  the owner re-checks the questionnaire answers when this ships (answers must match the game; a changed answer
  needs a resubmission). Vouchers do not change the chance-based answer.

**3.8 Refunds and chargebacks.** No official API tells the game that a developer product purchase was refunded
or charged back (none in the Developer Products guide or the MarketplaceService reference, 2026-12-09). A
voucher that was traded on stays with its new owner. Mitigations: the receipt ledger (90 days) plus lifetime
per-type counters (`voucherStats`) as support evidence; a trade hold on bought vouchers (24 h by default, question 4).
A hold does not outlast a chargeback window; it slows laundering and stops "buy it and give it to me now" pressure.
Removing vouchers from a player's save is a production-data change that needs the owner.

**3.9 Analytics limits** — https://create.roblox.com/docs/production/analytics/event-types,
https://create.roblox.com/docs/production/analytics/economy-events
- Economy: up to 10 resource types; transaction types beyond 20 are grouped as "Other"; item skus beyond 100 as
  "Other"; custom event names up to 100. Default transaction type `IAP` = "In-app purchases exchanging Robux for
  resources". The game uses 1 resource (Coins), 17 transaction types and 39 custom events.

**Unverified (checked in Studio or by the owner before release)**
1. The `GetUsersPriceLevelsAsync` return shape (3.5), only needed if the gate is turned on.
2. Whether newly created developer products in this experience default to Managed Pricing on (3.5).
3. Whether "free-provenance pets only" trading would be allowed for `IsPaidItemTradingAllowed = false`
   accounts (not used: they keep no trading).

## 4. Data: schema version 6

```luau
vouchers: { [string]: number },        -- voucher type -> count held, whole number >= 1 (0 entries removed)
unlocks: { [string]: number },         -- unlock key (wideBeam, doubleCoins, exhibitPlus, doubleHeat, twinBeam, vip) -> os.time() first unlocked; never removed
voucherStats: { bought: { [string]: number }, used: { [string]: number }, given: { [string]: number }, got: { [string]: number } }, -- lifetime per type (support evidence, analytics)
voucherHolds: { { t: string, n: number, u: number } }, -- bought units not tradable before os.time() u (Vouchers.TRADE_HOLD_SECONDS, 24 h by default, question 4); at most 64 entries (merging keeps the later end time)
```

- **Migrate step 5 → 6** (`Migrate.CURRENT = 6`): the four fields from the template when missing or not
  tables; nothing else moves. A pending grant saved by a version-5 server (`pendingGrants[id].k = heatRush`,
  `coinsS`, `festival`, ...) is applied after the step by the version-6 handler as **one voucher of its key**; its
  staged coin amount `n` is ignored and its receipt stays. Only Studio test profiles can hold one (no product was
  ever created on Roblox).
- **Why a bump** (not additive as rev 133/147): a version-5 server would ignore `unlocks`, so a player who used a
  Double Coins voucher would lose a paid perk for that session ("removing functionality for buyers", 3.6), and
  it could not settle a trade ledger that moves vouchers. `Migrate.supported` makes a version-5 server refuse a
  version-6 profile with the rejoin message and never overwrite it. A rollback past rev 163 is not supported
  once players hold vouchers. The failed-load rule is unchanged (R17).
- **Sanitize** (every load, each repair logged): `vouchers` keeps whole counts ≥ 1 (non-numbers and NaN → the
  entry is dropped and logged; fractions floor; negatives drop); an **unknown type is kept as it is** (never
  delete a paid item because a config is missing) and is neither shown nor tradable nor usable; `unlocks` keeps
  every key, a value that is not a whole number ≥ 0 becomes now (an unlock is never removed by repair);
  `voucherStats` counters become whole numbers ≥ 0; `voucherHolds` drops malformed or expired entries and keeps
  at most 64.
- **Session only**: the open trade offer (escrow), price levels.
- **Never clamped**: sanitize never lowers a valid count to `MAX_STACK` (999 is a prompt limit, not a data limit).

## 5. Server design

**Files** (implementation, one feature per agent; nothing here is built yet)
- `src/shared/Config/Vouchers.luau` (new): the 12 types in Shop order: `type`, `name`, `kind`
  (`unlock` | `boost` | `coins` | `festival`), `unlock`/`field`/`minutes`/`min` as needed, `rateBoost`, `effect`
  (the Shop's exact text), `useText` (the confirm format); `MAX_STACK = 999`, `TRADE_MAX = 99`,
  `TRADE_HOLD_SECONDS = 86400`, `FRESH_TRADE_SECONDS = 86400` (pets received by trade that long ago or less do
  not count toward coin voucher income), `PRICE_LEVEL_GATE = true`, `PRICE_LEVEL_TOLERANCE = 0`.
- `src/shared/Logic/VoucherLogic.luau` (new, pure, tested offline): `add`, `available(profile, escrow, now)`,
  `useRefusal(profile, type, ctx)`, `use(profile, type, ctx)` (the profile change), `parseTradeVouchers`,
  `checkTradeVouchers`, `giveTake` (ledger apply), `sanitize`, `holdsFor`, and **`take(profile, type, n, escrow)`,
  the only function that lowers a count** (review M2): it refuses while `pendingTrade ~= ""` or when fewer than n units
  are free of the open offer, and spends held units first. A test lists every writer of `profile.vouchers` (grant,
  take, ledger apply, sanitize of invalid entries only) and fails on a new one.
- `src/shared/Products.luau`: every offer `kind = "product"`, `grant = "voucher"`, `voucher = <type>`; rate-boost
  ones `unlisted = true`; `legacyPasses = {}` (section 2).
- `Systems/Purchases`: grant handler `voucher` (apply: stack + 1, `voucherStats.bought` + 1, a hold entry when
  the hold is on; after: Sync, Notify `voucher { type, prompted }`; `onGranted` raises the discount alarm when
  `CurrencySpent` is below the default price, 3.5). Prompt refusals: R16 (unchanged), stack at
  `MAX_STACK` ("vouchers full"), one prompt per product at a time (unchanged). The pass prompt path and the
  coin pack quote at prompt time go.
- `Systems/Vouchers` (new): remote `VoucherAction(action, type, seen?)`, action `use` (`seen` = the coin amount the
  confirm showed, required for coin types: a finite whole number ≥ 0); Guard 2 per s, burst 4; specs enum, a known
  type (string ≤ 32 bytes) and the optional number. QA (Studio + allowlist, QA profiles rolled back):
  `voucher(userId, type, n)` (n a whole number 1..999, else refused), `vouchers(userId)`.
- `Systems/Perks`: `ownsPass` becomes `owns(player, key)` = `profile.unlocks[key] ~= nil` or a legacy pass;
  `Perks.get` flags, **`Perks.hasAbility`** (Wide Beam and Twin Beam abilities, `Config/Abilities` `grantedBy` kind
  `pass` → `unlock`; read by `Systems/Ice`), **`VipDaily.confirmOwned`** (no platform lookup for an unlock; the
  lookup stays only for a legacy pass) and the locked-slot pedestals read it (review M4); an unlock fires
  `onChanged` (the exhibit refills, like a pass purchase today). A test covers every unlock key on every reader.
- `Systems/Trade`, `Logic/TradeLogic`, `Data/TradeJournal`: section 7.

**Use (redeem) flow**
1. Client: Use on a card → the confirm shows the exact result (coin amounts from the server snapshot, computed
   with the same income rule as the use).
2. Client: Use in the confirm → `VoucherAction("use", type, seen)`.
3. Server, in one step without yielding between the checks and the writes: profile loaded; type known;
   `pendingTrade == ""`; `available ≥ 1` (count minus the units in the open trade offer); kind rule (unlock not
   owned; boost room for the whole minutes under 4 h; festival room under 2 h on this server; Coins under the cap
   and the amount now at least `seen`, else "Amount changed"); R16 (`rateBoost` and `restrictedRandom` → refused,
   also while the policy is unknown); then the effect first and the count last (review L2): boost end time
   (`PurchaseLogic.extendUntil`), unlock stamp or Coins (`Wallet.add`, source `CoinPack`; nil → refused, nothing
   taken), then `take(…, 1)` and `voucherStats.used` + 1. The festival is the exception (review L1): `take` first,
   then `PlayerData.saveConfirmed` (the receipt router's confirmed save), then `Perks.extendFestival` + `WorldFx`;
   a failed save puts the unit back and refuses "Try again".
4. After: Sync, Perks `onChanged` for unlocks, a save request (unlocks are paid perks), toast, analytics. Every
   refusal changes nothing and keeps the voucher.

Consistency: the decrement and the profile effect are one in-memory change saved together by ProfileStore, so a
crash loses both or keeps both. The festival, a runtime effect, starts only after the save that holds its decrement.
Policy flags are looked up once per session at join (with retries, `Perks`); an unknown policy stays restrictive
for the session and a rejoin looks it up again (review L4).

## 6. UI (phone first; sizes per GAME_SPEC §8 window rules, `Logic/UiSizes`)

**Rail.** A sixth button **Vouchers** (a ticket icon, caption "Vouchers", one name in caption, tooltip and panel
title, rev 158 rule) right after Shop: Pets, Bestiary, Upgrades, Shop, Vouchers, Trophies. No count badge
(rev 107). The phone grids keep their row counts: 2 + 2 + 1 → 2 + 2 + 2 (667 × 375, iPhone frames), 3 + 2 → 3 + 3
(280 px tall Android, iPad); the Fire HD 10 row of five becomes six; the desktop column of 64 px (72 px with
captions) buttons grows by one step, and `HudLayout` switches to the grid where the column no longer fits above
the thumbstick zone, as it does today. Alternative if a sixth button is unwanted: a "Vouchers" tab inside the
Shop panel (question 7).

**Vouchers panel** (the HUD panel card tier: 520–760 px, share 0.45, phones up to 600):
- Title "Vouchers", close 48 px. Cards in Shop order, only types held, one column on phones, two where the card
  width allows (the Upgrades/Shop card geometry, `UpgradesLayout`).
- Card: the voucher art (a ticket plate in the offer's family colour carrying the Shop icon, no lettering), the
  name (body 24/20 px), the count "×3" (body), the exact effect (caption 20/18 px, the Shop's text), and one
  button **Use** (52 px desktop, at least 48 px phone, 12 px from everything).
- Instead of Use, a state line: "Already yours" (unlock owned), "Boost full (4 h max)", "Festival full here
  (2 h max)", "Not available for your account" (R16), "In trade" (all units offered or a commit settling),
  "Coins full". With the hold on, a second caption "Tradable in 5 h" (Use still works).
- Empty: "No vouchers yet." and a **Shop** button (opens the Shop).
- Gamepad: cards and buttons selectable with `GuiService.SelectedObject`, as the Shop.

**Confirm** (in-panel step, 24 px title, `UI/Dialog`): title "Use <name>?"; one line with the exact result:
- boosts "Thaw speed x2: 12 min left → 27 min left" / "Exhibit income x2: 30 min";
- coins "+41K Coins" (the server's amount, `Format.short`, exact; "Amount changed" refreshes it);
- unlocks the effect text ("Every thaw line melts 40% faster. Forever.");
- festival "Coins x2 for everyone in this server (7 players) for 15 min".
Buttons Use (main, 52 px) and Cancel (48 px), 12 px apart. After use: one toast ("+41K Coins", "Heat Rush 27:00").

**Shop.** Same cards, live prices (`GetProductInfoAsync`), exact effect text, Buy button. The first offer group follows the title directly (rev 186).
After a purchase the player prompted in this
session, the receipt opens **"<name> voucher added. Use it now?"** with the confirm's exact-result line and Use and
Keep (this card is the confirm; a refusal shows its state line instead of Use). A receipt delivered at join, or
for a purchase made outside the game, shows only the toast "Voucher added: <name>". Locked pass and VIP pedestals
open the Shop at the voucher's card, or the Vouchers panel when the player already holds one.

**Trade window** (§8 Trade window, `Logic/TradeLayout`, unchanged geometry):
- A side's 6 cells hold pets **and voucher stacks** (one cell per type, ×1–99). A voucher cell shows the ticket
  art and "×3"; cells of at least 84 px also show the name.
- Tapping a voucher cell puts its exact effect in the status line: "Heat Rush ×3: thaw speed x2 for 15 min each".
- Picker: a two-way switch **Pets | Vouchers** (48 px, 12 px gap) in the picker header; voucher tiles show the
  art, the name, "You have N" and − / + buttons (48 px each). The offer count updates at once.
- A one-sided offer that gives vouchers (or pets) and gets nothing shows, above Ready, "You get nothing back."
- Each player sees incoming vouchers **for themselves** (review L5): "Already yours" under an unlock they own,
  the coin amount at their own income ("≈ +1.2M Coins for you"), and "You can't use this" under rate-boost
  vouchers when R16 restricts them; the partner sees none of these lines (nothing about the policy leaks).
- History rows list vouchers both ways ("3 Heat Rush").

## 7. Trade rules, anti-scam and anti-dupe

- **Offer**: `TradeSetOffer(uids, vouchers?)` replaces the one-argument form (1 or 2 arguments): `vouchers` is a
  table with at most 6 keys (counted before iterating), only string keys of known types (≤ 32 bytes) and finite
  whole values 1..99; pets plus voucher types ≤ 6 cells (review L7). The offer is compared as one value, pets and
  voucher counts together: a count-only change (×5 to ×1) is an offer change during the countdown too (today's
  `sameList` compares pet uids only; review M3). Refusals (reason codes): `args`,
  `unknown voucher`, `voucher count`, `offer full`, `not enough vouchers` (count minus holds), `voucher policy`
  (price-level gate), `their vouchers full` (the receiver would pass 999). Any change bumps the offer version,
  clears both Ready and Confirm and starts the 3 s Ready hold (security audit M1, unchanged).
- **Who may trade**: both players need `IsPaidItemTradingAllowed` (unchanged; checked at invite, accept and
  commit). The price-level gate (3.5) is checked at offer time and at commit. `confirm`'s "empty" rule counts
  voucher units as well as pets (a voucher-only gift is not empty), and the commit's room check covers the 999
  stack limit as well as the 500 pets (review M3). The trade itself (face to face, both Ready, both Confirm, 3 s countdown, 20 s between commits, 60 an
  hour) is unchanged.
- **Escrow**: offered units stay in the profile but are not usable (`available` = count − offered); held units
  (the trade hold) are usable but not tradable. Every decrease other than the ledger apply itself goes through
  `VoucherLogic.take`, which refuses while
  `pendingTrade` is set, so a unit cannot be used and traded at once, and a future sink cannot skip the rule
  (review M2).
- **Commit** (`Data/TradeJournal` version 2): each ledger side carries `vg = { [type]: count }` beside `give`.
  Step 1 and the re-check after the `pendingTrade` save (M3) verify counts and receiver room; the conditional
  ledger write (step 3) is the decision; `apply` subtracts `mine.vg` and adds `theirs.vg` in the same
  non-yielding step that adds and removes pets, appends history, bumps `voucherStats.given/got` and clears
  `pendingTrade`. It runs only while `pendingTrade` equals the trade id, so a replay changes nothing; recovery at
  load applies a committed side before the profile is used. Each profile applies only its own side, so a
  receiver cannot see the giver's count: conservation rests on `take` refusing every decrease from the
  `pendingTrade` save (before the re-check) to the apply, receipts only adding and sanitize never lowering a
  valid count. A count short at apply is therefore impossible by construction; if it ever happens it takes what
  is there, logs `TradeAnomaly` at alert level (warn + analytics) and is a release blocker. Version-1 ledgers
  (pets only) still apply. The version-2 ledger check is shape only: any string type with a whole count moves,
  known or not, so a server that lacks a newer type still settles the trade instead of kicking the player on
  every join (`TradeStore` reports an unreadable ledger as unknown; review L3). Receipts during a commit only
  add to stacks (commutative with the trade's change).
- **Session locking**: ProfileStore holds each profile on one server; the trade ledger key is written once by a
  conditional `UpdateAsync` (`Data/TradeStore`, unchanged).
- **Value display**: the exact effect, never a Robux price (3.6).
- **Gifts**: only through the trade window, with both confirmations (question 3). No buy-for-someone, no mail,
  no gift to an offline player.

## 8. Analytics (§12)

- New economy resource **Vouchers** (2 of 10 resource types), amount 1 per unit, balance = the player's total
  vouchers: source transaction type `IAP` (the Robux purchase; sku = voucher type), sink `Redeem` (a use; sku =
  type). Transaction types 19 of 20 (17 Coins types + `IAP` + `Redeem`).
- Coins from a coin voucher: source `CoinPack` (unchanged type and skus `coinsS/M/L`).
- `PurchaseConfirmed` stays (value = Robux spent, field = the offer key).
- New custom event `VoucherTraded` (value = vouchers given; fields: types given, vouchers received, `gift` or
  `swap`): once per side per committed trade that moved a voucher. `VoucherDiscount` (value = Robux spent; fields
  the type, the default price): a voucher receipt below the default price (3.5). 41 of 100 custom events.
- No event for trades between players' Robux values (none exist).

## 9. Edge cases

| Case | Rule |
|---|---|
| Use while the same boost runs | Extends from the current end (R14, never multiplies); refused when the whole 15/30 min would pass 4 h; voucher kept |
| Unlock already owned (voucher or legacy pass) | Refused "Already yours"; voucher kept and still tradable |
| Festival running on this server | Extends; refused when 15 min would pass 2 h; the user can use it on another server |
| Coins at the 1e18 cap | Refused "Coins full" (practically unreachable) |
| Coin amount changes between confirm and use | Paid when the amount now is at least the one shown; otherwise "Amount changed" and the confirm refreshes (no stored quote to reuse; review M1) |
| Borrowed pets put on show to inflate coin vouchers | Pets received by trade in the last 24 h do not count toward coin voucher income (`TradeLogic.received` stamps `src = "trade"` and `at`) |
| Stack at 999 | Purchase prompt refused "vouchers full"; a receipt that still arrives is granted (may pass 999); trades that would push a receiver past 999 are refused |
| Offline recipient | Not possible: trades are face to face in one server; no mail, no gift to offline players. Receipts reach the buyer at their next join (platform) |
| Partially used voucher | Cannot exist: a voucher is one unit; once used it is an effect on the account, not an item |
| Partner leaves during countdown or commit | Existing TRD-02 rules: before the ledger decision nothing moves; after it, the leaver's side is applied at their next load |
| Receipt during an open trade or a commit | Stack + 1; the offer's escrow is unchanged; the commit's re-check counts the new total |
| Policy lookup failed at join | Restrictive defaults for the session (no trading, no rate-boost purchase or use); a rejoin looks it up again |
| Restricted account receives a rate-boost voucher by trade | Allowed (it is an item); cannot use it ("Not available for your account"); can trade it on |
| Policy changes mid-session (rare) | The next check applies it; nothing already used is taken back |
| Rate-boost voucher bought outside the game | Rate-boost products are Unlisted, so not sold outside; a receipt that arrives anyway grants the voucher |
| Withdrawn voucher type (future) | Stays an offer with `withdrawn = true`: not shown in the Shop, never prompted, a late receipt still grants it; held vouchers stay usable and tradable. Never moved to `Products.retired`, which means "grant nothing" (review L6) |
| Starter Pack / Thaw Charge receipts | Unchanged (rev 128): resolved, nothing granted |
| Version-5 server meets a version-6 profile | Refused with the rejoin message, never overwritten |
| Studio test receipts | QA test product ids (`Purchases.testProductIdForQA`) resolve only in Studio; QA grants mark the profile QA and are rolled back; Studio uses ProfileStore.Mock unless `LiveDevData`, and dev and live stores are separate (`Data/Stores`) |
| Refund or chargeback | No signal reaches the game (3.8); vouchers stay; support decisions are the owner's |
| Trade hold (24 h by default) | Bought units are usable at once and tradable after the hold; a use spends held units first; received units carry no hold; the commit re-check needs count − holds ≥ offered |

## 10. Owner approvals and questions

**Approvals needed (nothing below is done by an agent without the owner):**
1. Create **9 developer products** in experience 10780618639 (Creator Hub > Monetization > Developer Products,
   or an Open Cloud write with a least-privilege `developer-product:write` key the owner provides): names "Wide
   Beam voucher" ... "Thaw Festival voucher", description = the effect text, an icon each, the prices below.
2. Prices: suggestion = today's grid, unchanged: Wide Beam 79, Double Coins 149, Exhibit +3 199, Double Heat 249,
   Twin Beam 349, VIP 399, Heat Rush 39, Income Rush 59, Thaw
   Festival 149 R$.
3. Managed Pricing **off** on each voucher product (recommended; check each new product, the docs disagree on the
   default), then confirm it so the price-level gate can be turned off (question 5).
4. Listing: Wide Beam, Double Heat, Twin Beam and Heat Rush **Unlisted** (R16 cannot be checked outside the game);
   the other five Listed or Unlisted (owner).
5. No game pass created; if any already was, take it off sale and give its id for `legacyPasses`.
6. After release of rev 163: re-check the Content Ratings questionnaire answers (paid items now tradable).

**Questions (numbered, owner only):**
1. Confirm that no game pass was ever created for this experience, so all six passes simply become voucher
   products (recommended), or list the passes that exist.
2. Keep the price grid as it is for the vouchers (suggested), or change any price?
3. Gifts: may a player give vouchers in a one-sided trade (gets nothing back; both confirm; "You get nothing
   back." shown) like pets today? Recommended yes. A separate gift button or buying a voucher straight for
   another player is not proposed.
4. Trade hold on bought vouchers: 24 h before a bought voucher can be traded (the shipped default; use is never
   held; it slows laundering of charged-back Robux and "buy it and give it to me now" pressure), a shorter hold, or
   none (then a friend can be given a voucher the moment it is bought)?
5. Regional prices for voucher products: off (recommended). The price-level gate ships on (voucher trades only
   between equal price levels); once you confirm Managed Pricing is off on all 9 active products, may the gate be turned
   off so friends in different regions can trade vouchers?
6. Vouchers make Robux indirectly buy pets from other players (a voucher traded for a pet). The game itself still
   sells no pet (rev 128). Accept, or limit what vouchers can be traded for (for example vouchers only for
   vouchers)?
7. Inventory place: a sixth rail button "Vouchers" (recommended), or a Vouchers tab inside the Shop?
8. After a purchase in the Shop, ask "Use it now?" (recommended), or always keep the voucher silently?

## 11. Implementation plan

Order (one feature per implementation agent, `opus`/`xhigh`; QA `sonnet`/`high`): VOU-01 → VOU-02 → VOU-04 →
VOU-03. Rollout (review M5): no live players exist, so schema 6 ships with the vouchers. If vouchers ever ship
after launch, first publish a "version 6 reader" (`CURRENT = 6`, the new fields kept and sanitized, voucher
features off) so a rollback has a target, then the voucher release, publishing with "Migrate to latest update". Studio checks join batch B5 (trade, shop and analytics; 2 clients). Open approvals 1–5 block only the
real product ids (SHP-01-AC2); everything else is testable with Studio QA test products.

- **VOU-01** inventory: schema 6 + migration fixtures (`tests/Data.spec`, new `tests/Vouchers.spec`),
  `Config/Vouchers`, `Logic/VoucherLogic` (pure parts), Sync field `vouchers`, the rail button and the panel
  (`Logic/VouchersLayout` + `tests/VouchersLayout.spec` on the HUD device frames), QA grant command.
- **VOU-02** purchases: `Products` (12 voucher products, no passes, `legacyPasses`), the `voucher` handler,
  prompt refusals, Perks `owns`, Shop texts and the "Use it now?" step, analytics `IAP`.
- **VOU-04** use: `Systems/Vouchers` (remote, Guard, the `seen` amount), the four kinds, R16 at use, abilities, VIP
  daily and pedestals through `owns`, the festival's confirmed save, the confirm and states, analytics `Redeem`.
- **VOU-03** trade: `TradeSetOffer` extension, escrow, journal version 2 with crash tests at every step, the
  window's cells, picker switch and steppers, the gift line, the R16 note, the price-level gate behind config,
  history, `VoucherTraded`.
- Revised existing criteria: SHP-01 (description, AC3), SHP-02-AC2, SHP-03-AC1; LAUNCH-01 also depends on
  VOU-02..VOU-04.

## 12. Review

Independent design review, 2026-12-09: `roblox-security-auditor` (opus, read-only) over this note and the code it
extends (Receipts, Purchases, Trade, TradeLogic, TradeJournal, TradeStore, PlayerData, Migrate, Perks, VipDaily,
Guard). Result: 0 Critical, 1 High, 6 Medium, 7 Low; no voucher duplication path found. The code-specific claims were
checked before acceptance: `Perks.hasAbility` and `VipDaily.confirmOwned` read pass ownership only (M4),
`TradeLogic.setOffer` returns early on `sameList` of pet uids and `confirm` refuses `petCount == 0` (M3), and
the policy is looked up once at join with retries (L4).

| # | Finding | Resolution |
|---|---|---|
| H1 | The price-level gate was off by default; a voucher product enrolled in Managed Pricing by default would allow regional arbitrage unseen | Accepted: the gate ships on, tolerance 0 (a wider tolerance chains through middle accounts), fail closed, checked at offer and commit; the owner turns it off after confirming Managed Pricing is off on all 9 active products; `VoucherDiscount` alarm on receipts below the default price (3.5, approval 3, question 5) |
| M1 | Coin vouchers pay on income inflatable with borrowed pets; a per-type 120 s quote could be reused across a stack | Accepted: no stored quote (the client sends the amount it showed; the server pays its own amount only when it is at least that); pets received by trade in the last 24 h do not count toward coin voucher income (2, 5, 9) |
| M2 | Stack counts lose the per-uid safety net; "give the receiver the full amount" on a short count would create a unit; any future sink could skip the escrow | Accepted: `VoucherLogic.take` is the only decrement and refuses during `pendingTrade` and below the escrow; a test lists every writer of `profile.vouchers`; a short count is impossible by construction and alerts as a release blocker; sanitize never clamps to 999 (4, 5, 7) |
| M3 | `sameList` compares pet uids only (a count-only change during the countdown would not reset Confirm); "empty" and the room check count pets only | Accepted: the offer is compared as one value; "empty" counts voucher units; the commit's room check covers the 999 stack limit (7; VOU-03-AC1, AC3) |
| M4 | `Perks.hasAbility` (Wide Beam, Twin Beam in `Systems/Ice`) and `VipDaily.confirmOwned` read pass ownership only: used unlocks would not fully work | Accepted: both go through `Perks.owns`; the platform lookup stays only for legacy passes; a test per unlock key per reader (5; VOU-04-AC2) |
| M5 | No rollback target for schema 6 | Accepted as a rollout rule: no live players exist, so schema 6 ships with vouchers; after launch it would need a "version 6 reader" release first (11) |
| M6 | With no trade hold, one-sided gifts launder charged-back Robux | Accepted in part: the hold ships on at 24 h for bought units (use never held; a use spends held units first; merges keep the later end; a receipt never refuses); the owner may shorten or drop it (question 4). No hold outlasts a chargeback window (3.8) |
| L1 | The festival decrement was not saved before the festival ran | Accepted: `take`, confirmed save, then the festival; a failed save puts the unit back (5) |
| L2 | A raise between the decrement and `Wallet.add` would lose a voucher | Accepted: checks, the effect, then `take` and the stats (5) |
| L3 | A strict version-2 ledger check would make a server that lacks a newer voucher type report "unknown" and kick the player at every join | Accepted: the check is shape only and moves any string type (7) |
| L4 | "Until a later lookup succeeds" was wrong: policy is looked up once per session | Accepted: the text says restrictive for the session, a rejoin looks it up again (5, 9) |
| L5 | The receiver should see "Already yours" and coin amounts at their own income | Accepted: viewer-specific lines in the trade window (6) |
| L6 | Moving a withdrawn voucher to `Products.retired` would swallow late receipts | Accepted: a withdrawn offer keeps granting, flag `withdrawn` (9) |
| L7 | Argument validation detail for `TradeSetOffer` and `VoucherAction`; QA `voucher(n)` must reject negative or fractional n | Accepted (5, 7; VOU-03-AC1, VOU-04-AC2) |
