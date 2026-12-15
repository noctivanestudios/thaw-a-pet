--!strict
-- Authoritative server-local effects. Each change replaces the snapshot so active
-- chases invalidate their rate cache. Clients receive only the live HUD description.
local Effects = {}
export type Effect = { thaw: number, fill: number, drain: number, label: string, tip: string }
local normal = table.freeze({ thaw = 1, fill = 1, drain = 1, label = "", tip = "" })
Effects.heartwood = table.freeze({
	thaw = 1.5,
	fill = 1.05,
	drain = 0.95,
	label = "Heartwood Blessing",
	tip = "Thaw x1.5 | Catch boost +5% | Ring drain -5%",
})
local current: Effect = normal
local listener: (() -> ())? = nil
function Effects.onChanged(fn: () -> ())
	listener = fn
end
function Effects.get(): Effect
	return current
end
function Effects.select(effect: Effect?): boolean
	local nextEffect = effect or normal
	if current == nextEffect then
		return false
	end
	current = nextEffect
	if listener then
		listener()
	end
	return true
end
function Effects.publish(state: { [string]: any })
	if current ~= normal then
		state.serverEffect = { text = current.label, tip = current.tip, pace = current.thaw }
	end
end
return Effects
