--!strict
-- Ten strips in clockwise order, starting at the upper left corner. Each
-- cut has three snow-bearing top edges, two sides per flank and three feet.
-- The inner ring that shields the pet is shared by all cuts in ThawRegions.
local V = Vector2.new
export type Cut = { rim: { Vector2 }, waist: { Vector2 }, order: { number } }

-- order is the zero-based release rank of each strip within a depth.
-- A trace can still hold any of these strips in place until it closes.
local cuts: { Cut } = {
	{ -- Original scattered chips
		rim = {
			V(-1, 1),
			V(-0.44, 1),
			V(0.27, 1),
			V(1, 1),
			V(1, 0.12),
			V(1, -1),
			V(0.32, -1),
			V(-0.27, -1),
			V(-1, -1),
			V(-1, -0.17),
		},
		waist = {
			V(-0.71, 0.69),
			V(-0.24, 0.77),
			V(0.25, 0.62),
			V(0.69, 0.79),
			V(0.8, -0.08),
			V(0.69, -0.78),
			V(0.28, -0.95),
			V(-0.24, -0.96),
			V(-0.79, -0.82),
			V(-0.72, 0.07),
		},
		order = { 7, 4, 1, 8, 5, 2, 9, 6, 3, 0 },
	},
	{ -- Crown: a deep split under a wide snow cap, flanked by short teeth.
		rim = {
			V(-1, 1),
			V(-0.63, 1),
			V(0.59, 1),
			V(1, 1),
			V(1, -0.23),
			V(1, -1),
			V(0.48, -1),
			V(-0.19, -1),
			V(-1, -1),
			V(-1, 0.28),
		},
		waist = {
			V(-0.81, 0.79),
			V(-0.27, 0.57),
			V(0.31, 0.81),
			V(0.72, 0.53),
			V(0.71, -0.22),
			V(0.82, -0.83),
			V(0.34, -0.94),
			V(-0.21, -0.95),
			V(-0.63, -0.75),
			V(-0.79, 0.15),
		},
		order = { 1, 0, 2, 4, 7, 8, 9, 6, 5, 3 },
	},
	{ -- Shelf: a long sloping shard peels down the right side.
		rim = {
			V(-1, 1),
			V(-0.32, 1),
			V(0.09, 1),
			V(1, 1),
			V(1, -0.39),
			V(1, -1),
			V(0.17, -1),
			V(-0.49, -1),
			V(-1, -1),
			V(-1, 0.09),
		},
		waist = {
			V(-0.78, 0.54),
			V(-0.36, 0.8),
			V(0.16, 0.62),
			V(0.83, 0.69),
			V(0.59, -0.27),
			V(0.76, -0.81),
			V(0.21, -0.96),
			V(-0.32, -0.94),
			V(-0.69, -0.86),
			V(-0.69, -0.12),
		},
		order = { 8, 5, 1, 0, 2, 3, 6, 9, 7, 4 },
	},
	{ -- Spur: two long splinters fan out from the lower left.
		rim = {
			V(-1, 1),
			V(-0.18, 1),
			V(0.47, 1),
			V(1, 1),
			V(1, 0.31),
			V(1, -1),
			V(0.45, -1),
			V(-0.09, -1),
			V(-1, -1),
			V(-1, 0.37),
		},
		waist = {
			V(-0.66, 0.83),
			V(-0.12, 0.66),
			V(0.36, 0.75),
			V(0.75, 0.62),
			V(0.82, 0.16),
			V(0.62, -0.79),
			V(0.32, -0.96),
			V(-0.19, -0.94),
			V(-0.81, -0.72),
			V(-0.57, 0.03),
		},
		order = { 3, 6, 8, 7, 5, 9, 4, 1, 0, 2 },
	},
}
local FractureCuts = {}
function FractureCuts.forSeed(seed: number): Cut
	return cuts[1 + seed % #cuts]
end
return FractureCuts
