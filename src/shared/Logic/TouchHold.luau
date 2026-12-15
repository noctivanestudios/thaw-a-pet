--!strict
-- Who keeps Roblox's touch controls (thumbstick, jump button) hidden. roblox-ui-layout: a window that
-- covers the thumbstick or jump keep box sets GuiService.TouchControlsEnabled to false while it is open
-- and restores it on close. Each window holds a key (the HUD panel, the reveal card); the controls are
-- on exactly when no key is held, so a switched, stacked or double-closed window can never leave them
-- off with nothing open. Pure: the client passes the property's reader and writer, tests pass fakes.
-- Nothing else in the game writes TouchControlsEnabled.

local TouchHold = {}

export type Hold = {
	set: (key: string, on: boolean) -> (), -- hold (on) or release a key, then sync
	held: () -> boolean,
	keys: () -> { string }, -- the held keys, sorted (debug and tests)
	sync: () -> (), -- write the wanted value if the property differs (after a respawn, say)
	clear: () -> (), -- release every key
}

function TouchHold.new(read: () -> boolean, write: (enabled: boolean) -> ()): Hold
	local held: { [string]: true? } = {}

	local function sync()
		local want = next(held) == nil
		if read() ~= want then
			write(want)
		end
	end

	local function keys(): { string }
		local out = {}
		for k in held do
			table.insert(out, k)
		end
		table.sort(out)
		return out
	end

	return {
		set = function(key: string, on: boolean)
			held[key] = if on then true else nil
			sync()
		end,
		held = function(): boolean
			return next(held) ~= nil
		end,
		keys = keys,
		sync = sync,
		clear = function()
			table.clear(held)
			sync()
		end,
	}
end

return TouchHold
