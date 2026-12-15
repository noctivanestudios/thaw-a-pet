--!strict
-- A seeded random stream of its own (Park-Miller), for deterministic layouts that the engine and the
-- offline checks (Lune, whose Random is a different stream) must build identically: the sky's aurora
-- lines (Logic/AuroraLogic) and clouds (Logic/SkyLogic).

export type Stream = {
	next: (lo: number, hi: number) -> number, -- uniform in [lo, hi)
	int: (lo: number, hi: number) -> number, -- uniform integer in [lo, hi]
}

local function new(seed: number): Stream
	local s = seed % 2147483647
	if s <= 0 then
		s += 2147483646
	end
	local function nextNumber(lo: number, hi: number): number
		s = (s * 16807) % 2147483647
		return lo + (hi - lo) * (s - 1) / 2147483646
	end
	return {
		next = nextNumber,
		int = function(lo: number, hi: number): number
			return math.min(hi, lo + math.floor(nextNumber(0, 1) * (hi - lo + 1)))
		end,
	}
end

return { new = new }
