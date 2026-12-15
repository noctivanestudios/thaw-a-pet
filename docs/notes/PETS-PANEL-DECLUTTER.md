# Pets panel declutter (spec rev 152)

Owner: "The interface is beautiful, I want to keep it and its style. But now it is overloaded. Everything is in a
heap." (`design/owner-input/2026-12-08-pets-panel-clutter.md`). Client UI only; no server, remote or data change.
Decisions: `design/DECISIONS.md` "Spec revision 152".

## Where each element went

| Element (before) | After |
|---|---|
| Header: rarity, zone, sort buttons (always visible) | One **Filter** button; its popover holds the three. A chip with an X per active filter. |
| Header right: Builds, Show best (Trades once saved) | Right-aligned on the Following strip's row where they fit (else the toolbar row). |
| Release mode: Select all, Cancel, Release N + Keep best | Toolbar row next to Filter (HD 1080) or beside the strip (wider bodies). |
| Count line "N / 500 pets, On show n / s, Following f / F" (one or two lines) | "N / 500 pets" alone, muted, at the toolbar's right end. Followers = the strip's tiles. |
| Card: rarity word line | Gone (the rim colour; the detail names the rarity). Cards 136 px tall. |
| Card: "On show" badge | The corner toggle turns blue with a pedestal mark. |
| Card: follow toggle at the art's bottom right | Top right; the dark "tap to follow" paw only under the pointer (always on touch / gamepad). |
| Card: lock badge, Spark plate | Release mode only (the detail always shows both). Stars badge kept. |
| Card width 120 px in the wide list (names cut) | 120-156 px, the widest that keeps the side pane (`CollectionLayout.choose`). |
| Detail: rename pencil on a plate | Pencil without a plate. |
| Detail: variant chip "Normal", animal-size chip | Variant chip only for special variants; size chip gone. |
| Detail: Spark line "C" under the "Spark C" chip | The line only for a grade with an income modifier ("B, +7% income"). |
| Detail: pencil at the row's end | One gap after the name's text (pane and row page); the icon at the 48 px button's left. |
| Toolbar scrolled away with the cards (laptop) | Pinned under the strip where two card rows still show (desktops, the 1366 laptop); phones scroll it. |
| Card corner control 6 px in | 8 px in (6 sat on the rim). |

## Layout

`Logic/CollectionLayout.panel(w, h, opts)` replaces `list`/`header`: strip row (tiles left, actions right when they
fit), toolbar (`toolbar()`: filter, chips that shrink toward 88 px before wrapping, right group, count), grid, pane or
page, status. `popover(anchor, w, h)` places the Filter menu under the button (above it, or across, when there is no
room). Tests: `tests/PetsPanel.spec.luau` (all 13 HUD frames, popover), `QuickFollow`, `Qlt02`, `Loadouts`,
`TradeHooks`, `Rename`.

## Screenshots

`C:/Noctivane/Sandbox/thaw-a-pet/pets-panel-declutter/` (Studio, 85 pets, device simulator):

- Before: `before-1080-pane.jpg`, `before-1080-release.jpg`, `before-1366-list.jpg`, `before-1366-page.jpg`
- After: `after-1080-pane.jpg`, `after-1080-release.jpg`, `after-1080-filter.jpg`, `after-1366-list.jpg`,
  `after-1366-page.jpg`, `after-1366-hover.jpg`

## Visual review

Three rounds by a short-lived opus reviewer (findings and resolutions: `design/DECISIONS.md` "Spec revision 152").
Round 1 FIX (pane pencil, toolbar scrolling away on the laptop); round 2 FIX (pencil gap, duplicate Spark line,
page chips order); round 3 FIX on one low item: the pencil's visible gap is about 24-32 px, not 12 (open). Open owner calls: the popover's sort row has no "sort" mark,
rarity-coloured filter text on blue, the chips after the Bonus line on row pages (TAL-01-AC5), the detail keeps a
pet the filters hide.

Not verified: phones (deferred, owner 2026-12-08); `after-1080-release.jpg` and `after-1080-filter.jpg` are from round 1
(6 px corner inset, the old Spark line).
