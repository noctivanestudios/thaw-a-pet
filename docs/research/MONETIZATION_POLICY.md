# Thaw a Pet! — Monetization, Random Items and Trading Policy Research

> **Spec rev 128 (2026-12-06, owner: "we will not sell pets").** The Starter Pack and Thaw Charge described below are removed; their receipts resolve with nothing granted (`Products.retired`, `Systems/Receipts`). See `design/DECISIONS.md` "spec revision 128". The text below is the history.

Researched: 2026-12-03. Sources are official only: Roblox Creator Docs (create.roblox.com), Roblox Community Standards, Roblox Terms of Use, and Roblox DevForum announcements. Each source lists its retrieval date and, for Creator Docs, the page's `last_updated` metadata value. That value is often the docs build time, not the date the content last changed.

Anything not confirmed by an official source is marked **UNVERIFIED**. This is engineering research, not legal advice. Prices, products, and questionnaire answers are human decisions (AGENTS.md approval boundaries).

---

## 0. Decisive rules (summary)

| # | Rule | Source |
|---|------|--------|
| R1 | A paid random item (PRI) is anything bought **directly with Robux or indirectly with Robux-bought currency** that yields a random outcome. This covers capsule, enhancement, combination and **probability-modifier** items (luck boosts, pity systems, **enhanced resource drops**, rate-up scrolls). Bundling a random item into a paid pack makes the whole pack a PRI. | S1, S2, S3 |
| R2 | Before purchase, show every possible outcome with its numeric percentage. The percentages must total 100%. If the list is long, put it behind a button labelled "Info" or "Details"; a bare (i) icon is not enough. No outcome may leave the buyer with nothing. | S1, S2, S3 |
| R3 | Paid items that change the odds of other random outcomes must have their effect explained **numerically** before purchase. While they are active, the displayed odds must update to show the player's true odds. | S1, S2, S3 |
| R4 | Random rewards that cannot be paid for, directly or indirectly, are **not** PRIs. No odds disclosure is required for them. | S1, S3 |
| R5 | If `ArePaidRandomItemsRestricted == true`, the player must not reach paid random item generators. Use one of the listed treatments: a free earnable path, a fixed disclosed order, a direct purchase, hide, block, or teleport away. | S1, S2, S4 |
| R6 | If `IsPaidItemTradingAllowed == false`, the player must not be able to trade items bought with Robux or Robux-bought currency, including outcomes of PRIs. Checking whether a player may *acquire* an item and whether they may *trade* it are separate checks. | S1, S2, S3, S4 |
| R7 | A game that declares PRIs but does not respect the API is automatically made unavailable to the restricted groups. These are officially confirmed as UK users under 18 and all Australian users. | S9, S10 |
| R8 | `ProcessReceipt` / `BindReceiptHandler` must grant idempotently, keyed on `PurchaseId` with `UpdateAsync`, plus session locking. A receipt can be processed on two servers at the same time. | S6 |
| R9 | Do not hard-code prices. Read them at runtime on the client with `GetProductInfoAsync` / `GetDeveloperProductsAsync`. Managed (regional) pricing is on by default for passes. It is opt-in for developer products, and you must implement `GetUsersPriceLevelsAsync` before opting in when trading exists. | S7, S8, S11, S12 |
| R10 | Content Ratings / Maturity & Compliance answers must match the game and be resubmitted after any update that changes an answer. A game with no rating is restricted for all players. | S13, S14 |

---

## 1. Paid random items (loot boxes)

### Rules

- **Definition.** "Random items purchased directly or indirectly with Robux. This includes random items purchased with paid in-game currency." The listed item types are:
  - Capsule: a wheel, egg hatch or chest.
  - Enhancement: a random duration or a chance of success.
  - Combination: combining items for a better chance.
  - Probability modifier: "Luck boosts, Pity systems, Enhanced resource drops, Rate-up scrolls".
  - Source: S1.
- **Community Standards wording.** "purchases made directly with Robux (or indirectly via in-game currencies acquired with Robux) that give the buyer a random outcome with odds defined by the developer". It adds that "Probability Modifier Items … change the odds of random outcomes" and "Bundling several items including a random item into a single paid 'pack' … would still make the entire bundle a paid random item." Source: S3.
- **Disclosure rules** (S1, S3):
  - Odds are shown as percentages that total exactly 100%.
  - Rounding is allowed to at least 4 decimal places below the first non-zero digit, with a disclaimer.
  - A shared line ("Odds for each item listed below: X%") is allowed for items with equal odds.
  - If an outcome can only be obtained once, update the remaining odds for that player.
  - Odds must be disclosed "to the eligible user before the moment of purchase".
  - "All possible outcomes … must provide some benefit to the user".
- **Probability modifiers.** "If a user can purchase a 'lucky potion' or 'magic fishing rod' that improves the odds of more unlikely outcomes, these impacts must be numerically explained. The new odds … must also be dynamically updated when these items are active to show the user's true odds." Source: S1.
- **Free randomness.** "If your game offers randomized virtual rewards in exchange for completing an action that does not involve the payment of Robux or other in-game currency, you aren't required to disclose the odds." Source: S1. The 2026 FAQ says random outcomes that players cannot buy, directly or indirectly, are not PRIs (S2). The 2024 UK FAQ says: "If there is no way for a user to pay for the in-experience currency, then the random item is not a 'paid' random item." (S9)
- **Rate boosts in the ratings questionnaire.** The official Content Ratings questionnaire asks whether purchases include "items that can improve the rate of earning random items (e.g., random drop boosts), or any other chance-based purchases". Source: S13. Roblox therefore treats paid **rate** boosts on random drops as chance-based purchases for rating purposes.
- **Who is restricted.** `ArePaidRandomItemsRestricted` is returned per player by `PolicyService:GetPolicyInfoForPlayerAsync`. The officially confirmed groups are:
  - **UK users under 18**: in effect 2024-08-13 (S9).
  - **All Australian users**: from 2024-09-20 (S10).
  - Roblox maintains the list centrally and does not publish it (S2 FAQ). Code that respects the API adapts automatically. The full country list is **UNVERIFIED** and not published.
- **Treatments for restricted users** (S1):
  - A free, earnable path to the item.
  - A fixed order of outcomes, disclosed before purchase.
  - Direct purchase of a specific outcome, priced on its expected value.
  - Hide or remove the item.
  - Block the purchase with a message.
  - Teleport the player away.
  - The 2026 FAQ says blocking only the purchase step is compliant but confusing. Roblox prefers hiding the item or offering an alternative (S2).
- **Enforcement.** Moderation message, then fix and appeal. Confirmed violations can lead to game removal and account suspension (S2).
- **Promoted passes.** A pass promoted on the Buy Robux page "Cannot grant paid random items" (S5).

### How each Thaw a Pet product is classified

| Product | Price | Random element? | PRI status | Action |
|---|---|---|---|---|
| Free ice drops | 0 | Yes (pet rarity) | Not a PRI **only if** nothing paid changes their odds or count. See the boost row below. | Show the odds anyway: it costs nothing and supports the questionnaire answer. |
| Starter pack (one-time) | 99 | No: a guaranteed specific pet plus a heat upgrade | Not a PRI, provided it contains **no** random element (R1 bundle rule). | Never add a random egg, ice block or random bonus to the pack. |
| Charge (instant thaw) | 49 | No, if the target pet is already identified and fixed | Not a PRI, provided the pet's identity is locked on the server and shown **before** the prompt. | See implications below. |
| Coin packs | 29/99/299 | No | Coins become a **paid currency**. Any coin spend with a random outcome becomes a PRI, and anything bought with coins is a "paid item" for trading. | Coins must never buy random outcomes or luck. |
| 2x coins pass, income slots, 30-min income boost | 149/199/59 | No | Not a PRI. | None. |
| VIP (extra slot + daily **fixed** reward) | 399 | No, while the daily reward is fixed | Not a PRI. A random daily reward would make the pass a PRI. | Keep the daily reward deterministic. |
| Wider beam pass, 2x heat pass, second seam pass, 15-min 2x heat product, coin-bought heat upgrades | 79/249/349/39 | Indirect: they raise **throughput** of free random drops | **Gray area, UNVERIFIED.** "Enhanced resource drops" (S1) and "random drop boosts" (S13) suggest that paid boosts which raise the rate of earning random pets count as probability modifiers. | Pick design A or B below. |
| Festival (server 2x coins) | 149 | No | Not a PRI while it only multiplies coins. | It must never boost luck or drop rate. See section 5. |

### Implications for Thaw a Pet

- **Recommended: design A, decoupling.** Roll each block's pet identity for free on the server when the block spawns, and reveal it before any paid action. Spawn cadence and per-block odds must not depend on any purchase. Paid heat, beam, seam and the 15-min boost then only shorten time-to-claim for an already-known pet. Of the two designs, this one gives Roblox the least reason to classify heat products as PRIs. It is still **UNVERIFIED**: there is no official ruling on pure speed boosts.
- **Design B: throughput raises the number of random rolls.** Treat every heat, beam and seam product, and coin packs if coins buy heat, as probability-modifier PRIs:
  - Show the boosted numbers before purchase, e.g. "2x heat: ice thaws in 50% of the time, about 2x pets per hour; rarity odds unchanged".
  - Show live odds or rates while the boost is active.
  - Answer Yes to chance-based purchases in the questionnaire.
  - For `ArePaidRandomItemsRestricted` users, hide those boosts or limit them to already-identified pets.
- **Never sell per-roll luck.** No luck potions, rarity rate-ups or paid pity. Doing so would make Thaw a Pet a full PRI game, with the UK/AU restrictions and trading gates that apply to PRIs.
- **The 49 R$ charge must target an already-identified, fixed pet.** Implementation requirements:
  - The server must lock that pet's identity before calling `PromptProductPurchase`.
  - The receipt has no custom payload. Before prompting, the server stores `pendingCharge = {blockId, petSpeciesId, expiresAt}` in the player profile, and the receipt handler grants exactly that pet.
  - If no pending target exists when the receipt arrives (rejoin, server shutdown), grant a deterministic fallback, such as a stored "charge token" or that same pet. Never grant a random pet.
  - This design is our own recommendation; the official rule is R1/R2.
- **Ice-drop odds.** Show them per ice tier in a panel labelled "Details", with percentages that total 100%. This is not mandatory while drops are free, but it is cheap insurance and required under design B.

---

## 2. Indirect purchases (currency or boosts used for random rolls)

### Rules

- "This policy also applies to indirect purchases. For example, if a user uses their Robux to purchase keys to open boxes, re-roll tokens, or spin tickets, you must disclose the odds of their potential award before they spend the in-game currency on the random outcome." Source: S1.
- "Paying Robux to buy gems or spin tickets that are spent at a prize wheel" is given as an example of a PRI. Source: S1.
- `ArePaidRandomItemsRestricted == true` blocks generators reached "either through Robux directly or game currency bought with Robux". Source: S4.
- A currency counts as paid once Robux can buy it, even if players can also earn it (S9 FAQ). A community reply in the 2025 thread agrees, but it is not from staff (S16).

### Implications for Thaw a Pet

- Because coin packs exist, **coins are a paid currency**. If coins can ever be spent on a random outcome (an ice block with an unknown pet, a reroll, a mystery crate), that spend is a PRI. It then needs odds shown before every coin spend and must be hidden or replaced for `ArePaidRandomItemsRestricted` users.
- Coins should only buy deterministic things: heat levels, slots, cosmetics with a known result. If coins buy heat upgrades and design B is used, coin packs are themselves indirect probability modifiers.
- Do not sell "reroll the identified pet" for Robux or coins. That would be a capsule PRI.

---

## 3. Trading

### Rules

- `IsPaidItemTradingAllowed`: "When `true`, the player can trade virtual items that they purchased with in-experience currency or Robux." It is required for "any experience that allows users to purchase virtual items that they can trade with other players". Source: S4.
- "For ineligible users defined by the API, creators must not allow them to access the ability to trade the resulting outcome of a paid random item or other paid items." Source: S1.
- Community Standards (S3):
  - Paid Item Trading: "some users are ineligible to trade paid items based on their local laws. If paid item trading is available in a game, creators must use the IsPaidItemTradingAllowed attribute of PolicyService".
  - Peer Trading: "users who are eligible to acquire [PRIs] may still be ineligible to trade them in-game."
- `AllowedExternalLinkReferences` is "a legacy field. It always returns an empty array." Do not use it. Source: S4.
- **Regional pricing arbitrage.** Managed pricing can make the same product cheaper in some regions. To control trades and gifts, use `MarketplaceService:GetUsersPriceLevelsAsync(userIds)`. It returns `{UserId, PriceLevel}`, where the level ranges from 1 to 1000 and 1000 means full global price.
  - Call it at player join.
  - Do not cache it beyond the session.
  - The docs give an example of trades allowed only between users with the same price level.
  - Before enabling managed pricing on developer products, you must implement this API (enablement step 2).
  - Sources: S7, S11, S12.
- **Passes and trading.** "If you want players to trade an item, sell it as a developer product instead of granting it through a pass." Pass ownership can end through a free trial ending, a refund or a deletion, while a traded item stays with the other account. Source: S5.
- **Off-platform trading.** Selling or trading virtual content on secondary markets, or using third-party services to trade Robux, is fraud. Robux "cannot be … traded, or sold on secondary markets". Sources: S3, S15.
- **Which regions return false.** Not published by Roblox. **UNVERIFIED.** Community threads mention the Netherlands and South Korea, but there is no official confirmation.
- **Instance-level provenance.** It is **UNVERIFIED** whether allowing restricted users to trade only pets with free provenance satisfies the rule. No official statement covers it.

### Implications for Thaw a Pet

- **Store provenance on every pet instance** (unique ID): `source = Free | StarterPack | Charge | CoinPurchase | …`. Pets from the starter pack and from the charge are **paid items**.
- **Recommended default:** when `IsPaidItemTradingAllowed == false` for a player, hide the whole trading UI for that player and reject trade remotes server-side. This is the most robust reading.
  - A narrower option is allowing free-provenance pets only. It is **UNVERIFIED** and needs owner sign-off.
- **Check both parties on the server** at trade request and again at trade commit. If the PolicyService call fails (pcall error), treat the player as not allowed.
- **Starter pack.** Sell it as a **developer product**, not a pass, because its pet is tradable. Enforce one purchase per player on the server, and keep it **Unlisted** ("Unlisted developer products never appear in the Shop or outside your game"), so it cannot be bought repeatedly from the store page. Source: S8.
- **If managed pricing is enabled for developer products** (starter pack, charge, coins), use `GetUsersPriceLevelsAsync` to stop trades of paid-provenance pets between users at different price levels. Decide the policy, such as equal levels only, before opting in.
- **Never** let trades include Robux, and never sell pets for Robux outside the game.
- Pass benefits (VIP slot, heat) stay non-tradable and are applied at runtime, never saved as items.

---

## 4. Passes and developer products: rules and APIs

### Rules and APIs

- **Price range.**
  - Developer products: "The minimum price is 1 Robux, and the maximum price is 1 billion Robux." (S8)
  - Passes: the current Passes doc states no range. **UNVERIFIED** (believed to be the same, but not confirmed).
  - Promoted passes on the Buy Robux page must, if on sale, be priced ">49 and <801 Robux". They are given to users free with eligible Robux packages and cannot grant PRIs (S5).
- **Cross-game sales.** Cross-game pass and developer-product sales were disabled from **2026-05-30**. You can only prompt passes and products of the current game (S5, S6, S8).
- **Pass APIs** (S5, S6):
  - `MarketplaceService:PromptGamePassPurchase(player, gamePassId)`.
  - `PromptGamePassPurchaseFinished(player, passId, wasPurchased)` fires with `true` **when a free trial starts too**.
  - `MarketplaceService:UserOwnsGamePassAsync(userId, gamePassId)`: cached, and returns `true` during a trial. Call it every time access matters and never persist the result.
  - `MarketplaceService:GetPassOwnershipAsync(player, passId)` → `{Owned, Active, StartTime, EndTime}` tells a real purchase apart from a trial. It appears in the Passes guide (S5) but **not** in the MarketplaceService API reference (S6) as of 2026-12-03. **UNVERIFIED**: confirm in Studio before relying on it.
  - **Free trials** for passes are live from **2026-12-02**. A trial lasts one session and is disabled by default for new passes.
- **Developer product APIs** (S6, S8):
  - `MarketplaceService:PromptProductPurchase(player, productId)`. The `equipIfPurchased` and `currencyType` arguments are ignored.
  - Grant only through `ProcessReceipt`, never through `PromptProductPurchaseFinished`.
  - `MarketplaceService.ProcessReceipt = fn(receiptInfo) → Enum.ProductPurchaseDecision`. Set it once, in one server Script. Receipt fields: `PurchaseId, PlayerId, ProductId, PlaceIdWherePurchased, CurrencySpent, CurrencyType, ProductPurchaseChannel`.
  - Newer alternative: `MarketplaceService:BindReceiptHandler(Enum.ReceiptType.DeveloperProduct, handler, {productIds}?)` → `RBXScriptConnection`. It returns `Enum.ReceiptDecision.Processed / NotProcessedYet`. It takes precedence and falls through to `ProcessReceipt`, and it errors on duplicate bindings.
- **Idempotency guidance** (S6):
  - The official sample uses `UpdateAsync` keyed on `PurchaseId`.
  - The callback "might run on two different servers at the same time".
  - `NotProcessedYet` is retried only on rejoin or on another purchase. There is no time-based retry.
  - If no handler is set, receipts are auto-acknowledged.
  - `PurchaseGranted` can still fail to record, so receipts can be redelivered.
  - Use session locking to prevent duplicate grants across servers.
- **Live prices** (S6, S7, S11):
  - Use `MarketplaceService:GetProductInfoAsync(id, Enum.InfoType.GamePass | Enum.InfoType.Product)`. `GetProductInfo` is **deprecated** in its favour.
  - Fields: `PriceInRobux` (what this user pays), `UserBasePriceInRobux`, `PriceDiscountDetails` (e.g. a Roblox Plus discount), `IsForSale`.
  - `MarketplaceService:GetDeveloperProductsAsync()` → `Pages` lists all products.
  - Call from the **client** so the player sees their regional or test price.
  - The method supports transparent batching.
- **Managed pricing** (S7, S11, S12):
  - It combines regional pricing and price optimization.
  - Regional prices fall between 30% and 100% of the default price. Users on a VPN or with an undetermined location see the default price.
  - Passes are regionalized by default since 2026-03-30. Developer products are opt-in and require dynamic prices, plus `GetUsersPriceLevelsAsync` if trading exists.
  - New games and items are enrolled by default (S7).
  - Price optimization tests need about 60,000 transactions in 30 days, last about 3 weeks, and lock prices while running.
  - The Dynamic Price Check tool detects hard-coded prices.
- **Other store APIs** (optional): `RankProductsAsync` (strict rate limit, call once at join) and `RecommendTopProductsAsync` (needs at least one sale in the last 28 days). Source: S5, S8.
- **External sales.** Listed developer products can be sold outside the game only if `ProcessReceipt` is correct. Roblox checks this continuously and flags broken products (S8).
- **Removing what players paid for.** Community Standards list "Offering virtual content or functionality in exchange for Robux … and removing functionality for buyers without proper notice" as fraud (S3).
- **Open Cloud** (S17, S18). Base URL `https://apis.roblox.com`. Auth is an API key in the `x-api-key` header or OAuth 2.0. Bodies are **multipart/form-data**; a JSON body can fail with 415.

  | Action | Endpoint | Scope | Rate |
  |---|---|---|---|
  | Create pass | `POST /game-passes/v1/universes/{universeId}/game-passes` (fields: `name`*, `description`, `imageFile`, `isForSale`, `price`, `isRegionalPricingEnabled`) | `game-pass:write` | 5/s |
  | Update pass | `PATCH /game-passes/v1/universes/{universeId}/game-passes/{gamePassId}` (image field is `file`) | `game-pass:write` | 5/s |
  | Get / list passes | `GET …/game-passes/{gamePassId}/creator`, `GET …/game-passes/creator` | `game-pass:read` | 10/s |
  | Create product | `POST /developer-products/v2/universes/{universeId}/developer-products` (`name`*, `description`, `isForSale`, `price`, `imageFile`, `isRegionalPricingEnabled`) | `developer-product:write` | 3/s |
  | Update product | `PATCH /developer-products/v2/universes/{universeId}/developer-products/{productId}` (+ `storePageEnabled`) | `developer-product:write` | 3/s |
  | Get / list products | `GET …/developer-products/{productId}/creator`, `GET …/developer-products/creator` | `developer-product:read` | 10/s |
  | Localized name, description, icon | `/legacy-game-internationalization/v1/game-passes/…`, `/legacy-game-internationalization/v1/developer-products/…` | `legacy-game-pass:manage`, `legacy-developer-product:manage` | — |

  The Game passes API page says it also configures free trials, but no trial field is listed. **UNVERIFIED.**

### Implications for Thaw a Pet

- **Receipts.** One receipt router: either `BindReceiptHandler` per product, or a single `ProcessReceipt`.
  - Grant inside the profile session (ProfileStore) and record `PurchaseId` in the profile *before* returning `PurchaseGranted` or `Processed`.
  - If the player is not on this server, or the save fails, return `NotProcessedYet`.
- **Passes.** Apply all pass benefits (beam, 2x coins, slots, heat, seam, VIP) at runtime from `UserOwnsGamePassAsync`, and never save them.
  - Keep free trials **disabled** until we confirm that the VIP daily reward and the starter grants check real ownership (`Owned`) rather than an active trial.
  - The VIP daily reward must not be claimable during a trial unless that is an intended product decision.
- **Prices.** No hard-coded prices in the UI: every price label comes from `GetProductInfoAsync` on the client. Run the Dynamic Price Check before launch.
- **One-time and timed products.** The starter pack is a one-time Unlisted developer product. Boosts of 15 and 30 minutes are developer products, with expiry stored server-side as UTC end times.
- **Creating products.** Use Open Cloud with a least-privilege key (`game-pass:write`, `developer-product:write`, `*:read`) only after human approval of prices (AGENTS.md: production monetization). Prefer the dev/test universe first.
- **Pass changes.** Never weaken a sold pass without notice to players (S3).

---

## 5. Server-wide paid boosts (festival)

### Rules

- No official Roblox rule specifically about paid boosts that benefit other players was found in Creator Docs, Community Standards or DevForum announcements. **UNVERIFIED**: no specific rule exists, or none was found.
- General rules that apply:
  - Deterministic effects are not PRIs (R1).
  - An effect that changes luck or drop rates is a probability modifier and needs numeric disclosure and live odds (R3).
  - Receipts are delivered only while the buyer is on a server (S6).
  - Removing paid functionality without notice is listed as fraud (S3).
  - Contests or games of chance with Robux prizes are prohibited (S3).

### Implications for Thaw a Pet

- The festival multiplies **coins only**. It must never boost luck, rarity or drop and thaw throughput for others. Under design B that would make it a probability modifier forced on non-payers, including `ArePaidRandomItemsRestricted` users.
- **Prompt copy** must say exactly: "This server only, X minutes, 2x coins for everyone here."
- **Where it applies.** The receipt may be processed on a different server than the one where the purchase was made (`PlaceIdWherePurchased`, delivery on rejoin). Apply the festival to the server where the buyer is when the grant runs, and document this.
- **Shutdown during a festival.** If the server shuts down mid-festival (`BindToClose`), store the remaining minutes as a token on the buyer's profile, or define and disclose the behaviour. This is our recommendation, not an official rule.
- The festival is not random, so it needs no `ArePaidRandomItemsRestricted` gating.

---

## 6. Content Ratings / Maturity & Compliance questionnaire

### Rules

- **Two questionnaire versions exist.** Roblox is moving to the **Content Ratings** questionnaire, which has IARC and Roblox sections (S13, metadata 2026-12-03). The older **Maturity & Compliance** page is still published (S14, metadata 2026-11-10).
  - S14 contains explicit questions:
    - Paid random items Q1 "Does this game contain paid random items?" and Q2 "Does this game respect the ArePaidRandomItemsRestricted policy API?"
    - Paid item trading Q1 "Does this game contain the ability for users to trade items that they paid for?" and Q2 "Does this game respect the IsPaidItemTradingAllowed policy API?"
  - S13 covers the same ground through IARC questions:
    - "Does the app allow users to purchase digital goods?"
    - "Can these purchases include random items …, items that can improve the rate of earning random items (e.g., random drop boosts), or any other chance-based purchases?"
  - The 2026 DevForum audit checklist says the questionnaire must declare PRIs (S2).
  - Which exact questions appear for our game is **UNVERIFIED** until the questionnaire is opened in Creator Hub.
- **Other relevant questions in S13:**
  - Player-to-player communication through voice, text, emotes or shared content: "Most games meet the criteria".
  - Block, report and chat moderation: answer Yes, because Roblox provides them.
  - "Can interactions be limited to invited friends only?": Yes if private servers exist.
  - Gambling themes: this category "does **not** apply to paid random items".
- **Roblox section** (S13, S14):
  - Social hangout: the primary activity is chatting.
  - Free-form user creation: drawing or pixel canvases.
  - Media sharing, cross-experience content, AI interaction.
  - Social hangouts and free-form creation are limited to players 16+.
- **Effect of ratings** (S13, S15b):
  - Minimal or Mild: eligible for Roblox Kids (5–8) and Select (9–15).
  - Moderate: Select and 16+.
  - No rating: restricted for all players.
  - If an update changes an answer, the questionnaire must be resubmitted.
  - Inaccurate answers lead to moderation.

### Implications for Thaw a Pet (expected answers, owner to confirm)

| Question | Expected answer | Condition |
|---|---|---|
| App type | Game | — |
| Users can purchase digital goods | **Yes** | Passes and developer products |
| Chance-based purchases / random drop boosts | **No** under design A; **Yes** under design B or if coins buy random outcomes | Keep design A to answer No (**UNVERIFIED** that moderation agrees) |
| Paid random items (legacy Q1/Q2) | Same as the row above. If Yes, then Q2 = Yes (respects `ArePaidRandomItemsRestricted`) | — |
| Paid item trading (legacy Q1/Q2) | **Yes / Yes** (respects `IsPaidItemTradingAllowed`) | Starter-pack, charge and coin-bought pets are tradable |
| Player communication | Yes | If TextChatService chat is enabled |
| Block / report / chat moderation | Yes | Provided by Roblox |
| Limited to invited friends | Yes only if private servers are sold or enabled | — |
| Gambling themes | No | — |
| Social hangout, free-form creation, media sharing, AI | No | Re-answer if pet naming, drawing, screenshot sharing or AI pets are added |
| Target rating | Minimal or Mild | Needed to reach Kids and Select |

---

## 7. Age, region and policy considerations

### Rules

- **`PolicyService:GetPolicyInfoForPlayerAsync(player)`** returns these fields (S4):
  - `AreAdsAllowed`
  - `ArePaidRandomItemsRestricted`
  - `IsContentSharingAllowed`
  - `IsEligibleToPurchaseCommerceProduct`
  - `IsEligibleToPurchaseSubscription`
  - `IsPaidItemTradingAllowed`
  - `IsPhotoToAvatarAllowed`
  - `IsSubjectToChinaPolicies`
  - `AllowedExternalLinkReferences` (legacy, always an empty array)
  - `IsEndlessContentLoadAllowed`
  - `IsEndlessContentAutoplayAllowed`
- **Calling it.** Wrap the call in `pcall`. It errors if called more than 100 times before an HTTP response comes back. On the client it works for the local player only (S4).
  - S13 mentions `GetPolicyInfoForPlayersAsync` (plural), but S4 does not list it. **UNVERIFIED.**
- **Testing.** Studio **Player Emulator** (Test menu → Enable Test Profile → Region) emulates a player's country and the related policy flags (S19). The 2026 DevForum checklist recommends it for testing ineligible-user behaviour (S2).
- **No age API for monetization.** No official API exposes a player's age or an "under 13" flag for monetization gating. Spending for minors is handled by Roblox parental controls and account tiers (S15b). Hiding monetization from under-13 players specifically is **not available** through an official API. **UNVERIFIED** that any such requirement exists; none was found.
- **Account tiers and publishing to under-16 audiences** (S15b):
  - Tiers: Roblox Kids (5–8), Roblox Select (9–15), Roblox (age-checked 16+).
  - Publishing to Kids and Select requires:
    - a verified creator account with 2FA;
    - a Minimal or Mild rating (Moderate for Select only);
    - a refundable fee or 2+ months of Plus/Premium;
    - an evaluation of 100 unique plays by highly engaged, age-checked 16+ users within 60 days, or a refundable 50,000 R$ expedited review.
  - Kids and Select games without assigned IARC ratings by 2027-01-26 may be removed from the Kids and Select catalog in Australia (S13).

### Implications for Thaw a Pet

- **One `PolicyGate` server module.**
  - At `PlayerAdded`, call `GetPolicyInfoForPlayerAsync` in `pcall` with retry.
  - Cache the result for the session only.
  - On failure, use restrictive defaults: `ArePaidRandomItemsRestricted = true`, `IsPaidItemTradingAllowed = false`.
  - Send a minimal flag set to the client, used only to hide UI. Enforcement stays on the server: trade remotes and any PRI-classified purchase remotes re-check the server-side flags.
- **Purchase gating.** If design B is chosen, gate heat, beam and seam purchases for `ArePaidRandomItemsRestricted` users (hide them in the shop), or offer them a deterministic alternative.
- **Tests.** Add QA cases in Player Emulator for Region = United Kingdom (with an under-18 test profile, if the emulator supports it: **UNVERIFIED**) and Region = Australia. Check that the trade UI is hidden when `IsPaidItemTradingAllowed = false`.
- **Ratings.** Plan for a Minimal or Mild rating and the Kids and Select evaluation. The fee and the expedited review cost money and need human approval.

---

## UNVERIFIED items (open questions)

1. Whether paid **speed/throughput** boosts on free random drops (heat, beam, seam, 15-min heat) are PRIs (probability modifiers). The official wording ("Enhanced resource drops", "random drop boosts") points toward yes for designs where payment increases the number of random rolls. There is no explicit ruling for design A.
2. The full list of countries and age groups where `ArePaidRandomItemsRestricted` is true or `IsPaidItemTradingAllowed` is false. Only UK under-18 and all Australian users are officially confirmed, and only for PRIs.
3. Whether letting restricted users trade only pets with free provenance satisfies `IsPaidItemTradingAllowed`. The recommended default is to hide trading entirely.
4. The pass price range. It is not stated in the current Passes doc.
5. `GetPassOwnershipAsync` (in the Passes guide, missing from the API reference) and `GetPolicyInfoForPlayersAsync` (in Content Ratings, missing from the PolicyService reference).
6. The field name for free-trial configuration in the Open Cloud game passes API.
7. Any rule specific to server-wide paid boosts that benefit other players.
8. Which questionnaire version and questions Creator Hub will show for this game.
9. Whether Player Emulator can emulate an under-18 UK profile.

---

## Sources

| ID | Source | URL | Date |
|---|---|---|---|
| S1 | Paid random items policy guidelines (Creator Docs) | https://create.roblox.com/docs/production/monetization/paid-random-items | retrieved 2026-12-03; metadata 2026-12-03 (older alias `/virtual-items`, metadata 2026-05-27) |
| S2 | DevForum announcement "Clarifying Requirements for Paid Random Items" | https://devforum.roblox.com/t/clarifying-requirements-for-paid-random-items/4654622 | posted 2026-05-26 |
| S3 | Roblox Community Standards, Roblox Economy section (Fraud, Paid Item Trading, Paid Random Items, Contests) | https://about.roblox.com/community-standards#roblox-economy-paid-random-items | retrieved 2026-12-03; no date on the page |
| S4 | PolicyService API reference | https://create.roblox.com/docs/reference/engine/classes/PolicyService | retrieved 2026-12-03; metadata 2026-12-03 |
| S5 | Passes (Creator Docs) | https://create.roblox.com/docs/production/monetization/passes | retrieved 2026-12-03; metadata 2026-12-03 |
| S6 | MarketplaceService API reference | https://create.roblox.com/docs/reference/engine/classes/MarketplaceService | retrieved 2026-12-03; metadata 2026-12-03 |
| S7 | Regional pricing / Managed pricing / Price optimization | https://create.roblox.com/docs/production/monetization/regional-pricing ; …/managed-pricing ; …/price-optimization | retrieved 2026-12-03; metadata 2026-12-03 |
| S8 | Developer Products (Creator Docs) | https://create.roblox.com/docs/production/monetization/developer-products | retrieved 2026-12-03; metadata 2026-12-03 |
| S9 | DevForum "Update on Paid Random Items Restriction for UK Users Under 18" | https://devforum.roblox.com/t/update-on-paid-random-items-restriction-for-uk-users-under-18/3072183 | posted 2024-07-16; updated 2024-08-13 |
| S10 | DevForum "Update on Paid Random Items Restriction for Australian Users" | https://devforum.roblox.com/t/update-on-paid-random-items-restriction-for-australian-users/3153602 | posted 2024-09-10; effective 2024-09-20 |
| S11 | DevForum "Introducing Regional Pricing for Developer Products" | https://devforum.roblox.com/t/introducing-regional-pricing-for-developer-products/3971235 | posted 2025-10-01 |
| S12 | DevForum "Enabling Regional Prices for All Passes…" | https://devforum.roblox.com/t/enabling-regional-prices-for-all-passes-to-grow-your-global-audience/4471199 | posted 2026-03-05; effective 2026-03-30 |
| S13 | Content ratings (Creator Docs) | https://create.roblox.com/docs/production/promotion/content-ratings | retrieved 2026-12-03; metadata 2026-12-03 |
| S14 | Content maturity and compliance (Creator Docs, legacy questionnaire) | https://create.roblox.com/docs/production/promotion/content-maturity | retrieved 2026-12-03; metadata 2026-11-10 |
| S15 | Roblox Terms of Use (section 5.1, Robux) | https://en.help.roblox.com/hc/en-us/articles/115004647846-Roblox-Terms-of-Use | effective 2026-11-01 |
| S15b | Roblox Kids and Select (Creator Docs) | https://create.roblox.com/docs/production/publishing/kids-and-select | retrieved 2026-12-03; metadata 2026-12-03 |
| S16 | DevForum community thread "Seeking Clarifications for IsPaidItemTradingAllowed" (no staff answer; context only) | https://devforum.roblox.com/t/seeking-clarifications-for-ispaiditemtradingallowed/3623462 | posted 2025-04-23 |
| S17 | Open Cloud Game passes API | https://create.roblox.com/docs/cloud/api/game-passes | retrieved 2026-12-03; metadata 2026-12-03 |
| S18 | Open Cloud Developer products API | https://create.roblox.com/docs/cloud/api/developer-products (and /docs/cloud/reference/features/developer-products) | retrieved 2026-12-03; metadata 2026-12-03 |
| S19 | Studio testing modes, Player emulation | https://create.roblox.com/docs/studio/testing-modes | retrieved 2026-12-03; metadata 2026-12-03 |
