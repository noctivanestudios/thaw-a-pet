--!strict
-- Comet blocks, the pure part (SOC-02, GAME_SPEC §11): which zones a comet may land in, the class it
-- takes there, when it fades and when the next one comes. Systems/Comets owns the timer, the block and
-- the announcement.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local CometsConfig = require(ReplicatedStorage.Shared.Config.Comets)
local IceLogic = require(ReplicatedStorage.Shared.Logic.IceLogic)

local CometLogic = {}

-- The zones at least one of these profiles' `zones` sets has unlocked, in chain order.
function CometLogic.zones(unlocked: { { [string]: boolean } }): { string }
	local out: { string } = {}
	for _, b in Biomes.list do
		for _, set in unlocked do
			if set[b.id] == true then
				table.insert(out, b.id)
				break
			end
		end
	end
	return out
end

-- One zone of `zones`, uniform (nil when empty).
function CometLogic.pick(zones: { string }, rng: Random): string?
	if #zones == 0 then
		return nil
	end
	return zones[rng:NextInteger(1, #zones)]
end

-- The comet's class in a zone: the first of Comets.CLASSES the zone has a table for.
function CometLogic.classFor(biomeId: string): string?
	for _, cls in CometsConfig.CLASSES do
		if pcall(IceLogic.classWeights, biomeId, cls) then
			return cls
		end
	end
	return nil
end

-- Whether a comet that landed at `landedAt` fades at `now`: unclaimed (not cracked) and unreserved
-- after Comets.FADE seconds. A reserved comet waits for its reservation to end.
function CometLogic.fades(landedAt: number, now: number, cracked: boolean, reserved: boolean): boolean
	return not cracked and not reserved and now - landedAt >= CometsConfig.FADE
end

-- Seconds until the next comet (uniform in Comets.EVERY, whole seconds).
function CometLogic.nextIn(rng: Random): number
	local r = CometsConfig.EVERY
	return rng:NextInteger(r[1], r[2])
end

return CometLogic
