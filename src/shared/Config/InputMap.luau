--!strict
-- The input map (GAME_SPEC §8 input map, CORE-09; rev 106 power modes, OVH-02-AC4): which key drives
-- which action in which InputContext. Controllers/InputController builds the Input Action System from
-- it; tests/Power.spec checks that no key has two actions in one context, that the mode keys live only
-- in the Power context (on in Thaw focus while the mode control shows) and that F only thaws.
--
--   Play (always on)     Thaw   hold LMB / F / gamepad R2 (touch: hold on the block, BeamController)
--                        Exit   Q / gamepad B / the EXIT button (closes a panel first, else leaves focus)
--                        Collect C / gamepad X (walking on the pad also collects, server side)
--                        Menu   M / gamepad Y: gamepad selection onto the HUD rail (nothing in focus,
--                               where the rail is hidden: ButtonY has no focus action, rev 106)
--   Focus (Thaw focus)   FocusThaw  gamepad A (sinks, so A thaws instead of jumping)
--   Power (Thaw focus, mode control shown; rev 106)
--                        PowerLow / PowerNormal / PowerOverdrive  keyboard 1 / 2 / 3
--                        PowerDown / PowerUp  gamepad L1 / R1 (one step, no wrap, locked modes skipped)
--   Menu discoverability (rev 120, PAD-02; not a context): in idle with nothing selected the D-pad and
--                        L1 / R1 also put the selection on the first rail button (MENU_OPEN below);
--                        ButtonB with the selection on the HUD and no panel takes it off (Exit)

export type ActionSpec = { name: string, display: string, keys: { Enum.KeyCode } }
export type Context = { name: string, priority: number, sink: boolean, actions: { ActionSpec } }

local InputMap = {}

InputMap.PLAY = {
	name = "Play",
	priority = 100,
	sink = false,
	actions = {
		{
			name = "Thaw",
			display = "Thaw",
			keys = { Enum.KeyCode.MouseLeftButton, Enum.KeyCode.F, Enum.KeyCode.ButtonR2 },
		},
		{ name = "Exit", display = "Exit", keys = { Enum.KeyCode.Q, Enum.KeyCode.ButtonB } },
		{ name = "Collect", display = "Collect", keys = { Enum.KeyCode.C, Enum.KeyCode.ButtonX } },
		{ name = "Menu", display = "Menu", keys = { Enum.KeyCode.M, Enum.KeyCode.ButtonY } },
	},
} :: Context

InputMap.FOCUS = {
	name = "Focus",
	priority = 200,
	sink = true,
	actions = {
		{ name = "FocusThaw", display = "Thaw", keys = { Enum.KeyCode.ButtonA } },
	},
} :: Context

InputMap.POWER = {
	name = "Power",
	priority = 300,
	sink = true,
	actions = {
		{ name = "PowerLow", display = "Low power", keys = { Enum.KeyCode.One } },
		{ name = "PowerNormal", display = "Normal power", keys = { Enum.KeyCode.Two } },
		{ name = "PowerOverdrive", display = "Overdrive", keys = { Enum.KeyCode.Three } },
		{ name = "PowerDown", display = "Lower power", keys = { Enum.KeyCode.ButtonL1 } },
		{ name = "PowerUp", display = "Higher power", keys = { Enum.KeyCode.ButtonR1 } },
	},
} :: Context

InputMap.CONTEXTS = { InputMap.PLAY, InputMap.FOCUS, InputMap.POWER } :: { Context }

-- FocusThaw feeds the same "Thaw" listeners.
InputMap.ALIAS = { FocusThaw = "Thaw" } :: { [string]: string }

-- The keyboard keys' mode numbers (PowerLogic wire numbers).
InputMap.MODE_KEY = { PowerLow = 1, PowerNormal = 2, PowerOverdrive = 3 } :: { [string]: number }
-- The gamepad steps.
InputMap.MODE_STEP = { PowerDown = -1, PowerUp = 1 } :: { [string]: number }

-- Rev 120 (PAD-02, owner gamepad session 2026-12-05: looked for the menu with the D-pad, R1 and L1):
-- gamepad keys that only put the selection on the first rail button, in idle with nothing selected and
-- no panel open (Logic/PadHints.opensRail, Controllers/PadHintsController). They are not an action:
-- the D-pad must keep reaching Roblox's own selection navigation untouched, so the controller only
-- watches them (UserInputService, on release). In Thaw focus they do nothing to the menu and L1 / R1
-- stay the power steps of the Power context.
InputMap.MENU_OPEN = {
	Enum.KeyCode.DPadUp,
	Enum.KeyCode.DPadDown,
	Enum.KeyCode.DPadLeft,
	Enum.KeyCode.DPadRight,
	Enum.KeyCode.ButtonL1,
	Enum.KeyCode.ButtonR1,
} :: { Enum.KeyCode }

return InputMap
