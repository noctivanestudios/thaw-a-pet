--!strict
-- Pure weather rules (GAME_SPEC R22): the next weather (weighted, never the previous one), the
-- effects of a weather (the only place the server reads its modifiers).

local WeatherData = require(script.Parent.Parent.Config.WeatherData)

local WeatherLogic = {}

export type Effects = {
	respawnSeconds: number?,
	thawSpeed: number,
	catchCoins: number,
	variantChance: number,
}

function WeatherLogic.get(id: any): WeatherData.Weather?
	if type(id) ~= "string" then
		return nil
	end
	return WeatherData.byId[id]
end

-- Whether a weather may be drawn for a slot (night-only weathers only at night, rev 13).
function WeatherLogic.eligible(w: WeatherData.Weather, previous: string, night: boolean): boolean
	return w.id ~= previous and (w.nightOnly ~= true or night)
end

-- The weather after `previous` for a slot that is (or is not) at night: weighted over the eligible
-- ones. `roll` is in [0, 1).
function WeatherLogic.next(previous: string, roll: number, night: boolean?): string
	local isNight = night == true
	local total = 0
	for _, w in WeatherData.list do
		if WeatherLogic.eligible(w, previous, isNight) then
			total += w.weight
		end
	end
	local r = math.clamp(roll, 0, 0.999999) * total
	local last = WeatherData.FIRST
	for _, w in WeatherData.list do
		if WeatherLogic.eligible(w, previous, isNight) then
			last = w.id
			if r < w.weight then
				return w.id
			end
			r -= w.weight
		end
	end
	return last
end

-- Spec rev 115 (owner 2026-12-05: "a Blizzard window at the top flashes on and off at once"): the client
-- put up the HUD chip and a toast on every change of the `Weather` attribute, so weathers set one after
-- another (a QA run, any flip and back) showed a toast for a moment before the next replaced it, and a
-- toast read the previous weather's end time. The HUD follows a change only once the weather has held
-- SETTLE seconds; the toast only while at least TOAST_LEFT seconds of it remain.
WeatherLogic.SETTLE = 1.5
WeatherLogic.TOAST_LEFT = 5

export type HudStep = "none" | "wait" | "chip" | "toast"

-- What the HUD does about the weather `id` that has held `heldFor` seconds with `left` seconds to go
-- (nil: unknown) while it shows `shown` (nil: nothing yet): "none" (already shown), "wait" (not
-- settled), "chip" (show it without a toast: the weather in place on joining, or too little of it
-- left) or "toast" (show and announce it).
function WeatherLogic.hudStep(id: string, shown: string?, heldFor: number, left: number?): HudStep
	if id == shown then
		return "none"
	end
	if shown == nil then
		return "chip"
	end
	if heldFor < WeatherLogic.SETTLE then
		return "wait"
	end
	if left == nil or not (left >= WeatherLogic.TOAST_LEFT and left < math.huge) then
		return "chip"
	end
	return "toast"
end

-- Modifiers with defaults (1 = no change); unknown ids have no effect.
function WeatherLogic.effects(id: string): Effects
	local w = WeatherData.byId[id]
	local e: WeatherData.Effects = if w then w.effects else {}
	return {
		respawnSeconds = e.respawnSeconds,
		thawSpeed = e.thawSpeed or 1,
		catchCoins = e.catchCoins or 1,
		variantChance = e.variantChance or 1,
	}
end

return WeatherLogic
