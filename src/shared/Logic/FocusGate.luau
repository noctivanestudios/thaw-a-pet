--!strict
-- What the HUD allows during Thaw focus (Codex audit 2026-12-04 #6). Pure; HudController applies it.
-- Settings could open over a live trace, and Exit then closed the panel first, leaving the player in
-- the thaw. The fix is a gate, not a pause: pausing a trace would need the server to hold the block
-- reservation and its timeout (Systems/Ice), which is thaw logic and a way to stall a block; the gate
-- changes nothing on the server. In focus only Home stays in the top strip, no panel opens, and Exit
-- always leaves the thaw (closing any overlay with it).

local FocusGate = {}

FocusGate.TOP_IN_FOCUS = { Home = true } :: { [string]: boolean }

export type Mode = "idle" | "focus"

-- Whether a top-strip button (HudLayout.TOP_ORDER) shows in `mode`.
function FocusGate.topVisible(name: string, mode: Mode): boolean
	return mode ~= "focus" or FocusGate.TOP_IN_FOCUS[name] == true
end

-- Notice cards (the "While you were away" card, the "Synergy unlocked!" card; Studio full-matrix QA
-- 2026-12-05 P3: they swallowed the next tap on a block). A notice is never modal over the world: the
-- card itself takes no input (GuiObject.Active false; only its buttons take their own taps), so a tap on
-- a block behind it starts the thaw. In Thaw focus it hides, so nothing covers the live trace, and
-- comes back after it (the huddle card steps aside and waits, HuddlesLayout).
FocusGate.NOTICE_TAKES_WORLD_INPUT = false

-- Whether a notice card shows in `mode`.
function FocusGate.noticeShown(mode: Mode): boolean
	return mode ~= "focus"
end

-- Whether a HUD panel may open in `mode`.
function FocusGate.canOpen(mode: Mode): boolean
	return mode ~= "focus"
end

-- What an Exit press does after the views on top (the reveal card) passed on it: "close" closes the
-- open panel or overlay; "leave" closes any of them and leaves Thaw focus.
function FocusGate.exit(mode: Mode): "close" | "leave"
	return if mode == "focus" then "leave" else "close"
end

return FocusGate
