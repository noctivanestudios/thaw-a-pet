--!strict
-- One load owns the player's join or respawn through the engine yield,
-- including recovery when the avatar dies before placement.
local SpawnAttempts = {}

function SpawnAttempts.run(
	load: () -> boolean,
	stillMissing: () -> boolean,
	waitFor: (number) -> (),
	report: (string) -> (),
	exhausted: () -> ()
): boolean
	for attempt = 1, 3 do
		local ok, placed = pcall(load)
		if ok and placed then
			return true
		end
		if not ok then
			report(tostring(placed))
		end
		if not stillMissing() then
			return false
		end
		if attempt == 3 then
			exhausted()
			return false
		end
		waitFor(attempt)
		if not stillMissing() then
			return false
		end
	end
	return false
end

return SpawnAttempts
