--!strict
-- Trade blocks may expire. An account hold also protects against irreversible pet removal.
local Freeze = {}

function Freeze.blocked(profile: any, now: number): boolean
	local sec = if type(profile) == "table" then profile.sec else nil
	if type(sec) ~= "table" then
		return false
	end
	local block = sec.tradeBlock
	if type(block) ~= "table" then
		return sec.hold == true or block ~= nil
	end
	return not (type(block.untilAt) == "number" and block.untilAt > 0 and now >= block.untilAt)
end

function Freeze.held(profile: any, now: number): boolean
	return Freeze.blocked(profile, now) and profile.sec.hold == true
end

return Freeze
