# JOIN-01 notes: join loading cover and a correct first HUD frame (spec rev 131; Studio pending)

Join loading agent, 2026-12-06, offline (no Studio). Owner input, verbatim and screenshot:
`design/owner-input/2026-12-06-join-loading.md` ("при заході в гру таке. Виглядає некрасиво і треба
поправити. Це буквально пару секунд, коли нічого ще не прогрузилось").

## What the screenshot showed, and why

| Seen | Cause | Fix |
|---|---|---|
| Blank sky, HUD over an empty world | Nothing covered the seconds between Roblox's loading screen and the first streamed world; the HUD is built in `init()` before the snapshot | The join cover (ReplicatedFirst) stays until the client is ready |
| Coins "0" | `coinsLabel` was created with `Text = "0"`, visible before the first snapshot | The pill is hidden with no text until `JoinRules.coinsKnown(state.coins)` |
| Home / Settings / Daily over the rail, the Bestiary caption cut | The `HudTop` ScreenGui (`TopbarSafeInsets`) spanned the whole window before Roblox's top bar had measured itself, so `HudLayout.topStrip(w, h)` centred the row at y = (h - 48) / 2. On the ~1100 px window that is 526-574 px, exactly where the screenshot has them, over the rail's second and third buttons | `JoinRules.stripReal`: the strip is laid out and shown only when it sits above the HUD's safe frame (its height <= the frame's offset below it) or is under half the frame's height; else it stays hidden (fallback: shown after 15 s with a warning) |
| A dark square on the Pets button | The gamepad Y glyph plate (PAD-02, `PadGlyph`: a dark plate, the pad's art on it), drawn while `PreferredInput` was Gamepad and before its art image had loaded | Under the cover; the bootstrap preloads the HUD's images (`ContentProvider:PreloadAsync`, at most 3 s) before it signals ready |

The strip's cause is read from the screenshot's geometry (and reproduced in `tests/JoinCover.spec`, which
lands the full-screen strip's buttons on the rail and the real 58 px strip's buttons clear of it). The live
values are confirmed in Studio by checklist step 2 (the `[Hud] top strip waits` line).

## Readiness signal (the single contract)

- **Signal:** the LocalPlayer's attribute `JoinReady` (`JoinRules.ATTRIBUTE`), set to `true` once by the
  client bootstrap (`src/client/init.client.luau`). A client-only attribute: it does not replicate and
  decides nothing. Any view that must wait for the first visible frame can read it, or `JoinCover`
  (`JoinRules.LIFTED_ATTRIBUTE`, `"ready"` or `"timeout"`), which the cover sets when it lifts.
- **Conditions** (`JoinRules.CONDITIONS`, all required):
  1. `snapshot`: `GetProfile` answered and every controller's `start` ran.
  2. `character`: the character exists with its `HumanoidRootPart` (the server spawns it after the profile).
  3. `streamed`: `game:IsLoaded()`, then with `Workspace.StreamingEnabled`
     `Player:RequestStreamAroundAsync(root.Position, 8)` returned (streamed in, or its 8 s cap).
  4. `hud`: `HudController.layoutState()` is real (the safe frame measured and the top strip on the real
     bar) and the frames have not changed size for 0.2 s (`JoinRules.hudSettled`), and the HUD's images are
     preloaded (or 3 s passed).
- **Cover:** `ReplicatedFirst/JoinCover` shows on its first frame, calls
  `ReplicatedFirst:RemoveDefaultLoadingScreen()`, and lifts (0.4 s fade, input passes from the fade's first
  frame) on `JoinReady` or 15 s after its first frame (`JoinRules.step`). On a timeout the bootstrap warns
  `[client] join cover timed out waiting on: ...` with the missing conditions.
- **Rules module:** `ReplicatedFirst/JoinRules` (pure; also mounted by `tools/sim/lune_env.luau` so
  `tests/JoinCover.spec` runs offline).

APIs checked against the Creator Docs (2026-12-06): `ReplicatedFirst:RemoveDefaultLoadingScreen` and the
Loading screens guide (a ScreenGui built by a ReplicatedFirst LocalScript, `IgnoreGuiInset`),
`ScreenGui.IgnoreGuiInset` (true sets DeviceSafeInsets, so `ScreenInsets = None` is set after it),
`ScreenInsets.TopbarSafeInsets` ("this area's position and size is dynamic"), `GuiService.TopbarInset`,
`Player:RequestStreamAroundAsync(position, timeOut)`, `ContentProvider:PreloadAsync(instances)`,
`game:IsLoaded()` / `game.Loaded`.

## Studio checklist (one batch; phone first)

Capture with video (or a frame-by-frame contact sheet) from the moment Play starts. Note for every step what
each frame shows: Roblox's loading screen, the cover, the fade, the first world + HUD frame.

1. **Phone 667 x 375** (Device Simulator, landscape, touch), Play solo:
   - Frame 1 onwards: the cover (sky blue to deep blue, "Thaw a Pet!" in the rounded display font, the
     snowflake turning slowly under it), not Roblox's grey loading screen and never the empty sky.
   - The cover lifts with a short fade; the first frame after it shows the world, the character at the pen,
     the Coins pill with the real number (a new profile: "0" only now, from the snapshot), the 2 + 2 + 1
     rail, Home / Settings / Daily in the top bar strip. Nothing moves after the fade (no strip jump, no
     rail shift, no Coins pop-in).
   - Output: `[JoinCover] lifted (ready) after N s` and `[client] join ready after N s`; no warning.
2. **Desktop** (Studio window about 1970 x 1100, the owner's size), Play solo: the same; Home / Settings /
   Daily at the top left of the top bar, never beside the rail. Copy the `[Hud] top strip waits: ...` line
   if it appears (it proves the provisional full-screen strip and its size); then
   `PlayerGui.Hud.HudQA:Invoke("join")` from the client: `real = true`, `strip` about 58 px tall,
   `offsetY` about 58, `topbarInset` height, `stripShown = true`, `coins` the number.
3. **Reduced Motion** (Studio Settings > Accessibility, or the in-game Roblox menu): rejoin; the snowflake
   stands still; the fade still runs.
4. **Slow network** (Studio Network Simulator or the QA MCP `set_network_profile`, a 3G / high-latency
   profile): rejoin; the cover holds while the world streams in; it lifts once the pen area is there (no
   holes in the hub on the first frame) or at 15 s. Record the lift time and reason.
5. **Timeout path:** in a Studio-only test, delay `GetProfile` (or block it with the QA tools): the cover
   lifts at 15 s with `reason = timeout`; the HUD shows no Coins number, the "Reconnecting" chip appears in
   the top strip; the warning lists `snapshot`. Undo the delay.
6. **Tablet** (iPad preset) and **console** (Xbox One 1920 x 1080, Large): the title and flake are centred,
   readable, inside the TV-safe area; the cover covers the whole screen, the top bar area included.
7. **Gamepad connected while joining** (Controller Emulator on before Play): no dark glyph plate without its
   art after the fade (the Y glyph shows with its art on the first rail button).
8. **Respawn** (Reset Character after the join): no cover comes back; the HUD stays put.

## Open questions

- Whether the owner wants a short minimum show time for the cover (none now: on a fast join it may show for
  well under a second and fade straight away).
- FTUE prompts, music and toasts that start in `start()` run under the cover; anything that should begin
  with the first visible frame can wait for the `JoinCover` attribute.
