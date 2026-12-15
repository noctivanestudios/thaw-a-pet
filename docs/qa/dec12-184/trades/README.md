# Trade and recovery checks | 13 December 2026

Build 3c928c3a | Local mock server and two muted Studio clients | Desktop 1967 x 1124 and simulated phone 666 x 374

[Results, flags and row dimensions](r28.json) include the engine and journal suite reports. The initial offer counts below distinguish two separate runs.

## TRD-01

- At 6 studs the [request](phone-invite.jpg) opened via the real Trade prompt. Accept opened both windows. Each [picker](phone-picker.jpg) included two eligible pets and excluded the locked pet.
- Starting at one each, [both ready](phone-bothready.jpg) changed to [both waiting](phone-change.jpg) when the first player added Ripple Otter. Re-ready and double confirmation led to [countdown](phone-countdown.jpg), then exactly one saved entry for each player. [Desktop history](desktop-history.jpg) and [phone history](phone-history.jpg) show Fernfox and Ripple Otter exchanged for Dambuilder Beaver. No pending journal on either side.
- The separate TradeEngine AC1 starts at two for one, adds a third after Ready, resets the offer to two and verifies one write, retained Spark and both histories. AC2 covers malformed, duplicate, foreign, locked, bound and oversized offers. AC3 covers prompt, opt-out, cancelling an outstanding invite, range at invitation and range again at acceptance. These negative cases use server dispatch with two test players.
- [Before](phone-before.jpg) the first saved trade the control had zero width. [After](phone-saved.jpg) the phone row had a 128 x 48 Trades button between controls with 12 px gaps. Desktop at 1.25 scale measured 160 x 60 with 15 px gaps. Both opened history. Neither [found](phone-found.jpg) nor [unfound](phone-hidden.jpg) entries or either picker exposed wishes. No wishlist reference in src, no SetWishlist remote. No legacy private profile was imported.

## TRD-02

TradeJournal passed 29/29 including interrupted preparation, pending saves, commit and applying either side. Each reload retained one owner per pet. TradeEngine passed 19/19 including calling the production leave handler during countdown. No decision write, both pets unlocked and both exhibits unchanged. This was a controlled leave callback with mock data.

The local Lune DOM run passed 71 checks for Trade, TradeHooks, TradeLayout, TradeView, TradeJournal, Wishlist and PetsPanel. One unrelated caught-zone case needs Play. The phone simulator does not measure physical touch. Logs included an asset type mismatch for 203785492, guest CoreGui prompt errors, unavailable local configuration, deliberate journal fault injections and test rejections. No trade UI exceptions.

## Other checks on the same build

Pets01 passed 13/13 with the original squad of three restored. Soc02 passed 15/15. Both clients received the same comet time and endpoints. The first block appeared 20.76 ms after impact and the effects cleared after 2.547 and 2.565 seconds. Close camera displacement was 0.175 studs, distant was zero. Unlocked-only delivery passed in Amber. The first qualifying standard heater reserved the Large block at zero progress. The second player received reserved. Expiry used the server sweep with an advanced test clock. Natural timing, live reduced motion and owner-selected audio remain unverified. SOC-02 stays open.
