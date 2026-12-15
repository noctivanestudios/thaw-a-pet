--!strict
-- Client draw caps for a full server (GAME_SPEC §13 and §4 Pets / Exhibit, rev 112: 16 players per
-- server; SRV-01-AC4). Pure rules, no Instances: FollowerController asks `followerLod` for other
-- players' followers ranked by distance, ExhibitController asks `exhibitPens` which pens to build.
-- The caps keep a 16-player crowd's drawing at or below what a full 10-player server could put in
-- range under the rev 60/61 budgets: at 10 players at most 9 x 5 = 45 other players' followers were
-- ever in range, the nearest 20 full (10 with Low effects) and the rest silhouettes, so at most 45 are
-- drawn now (25 silhouettes, 35 with Low effects) and a 10-player server draws exactly as before; and
-- the exhibits of at most 6 pens (the 130/170-stud band held at most 6 of the 10 pens; it can hold 12
-- of the 16).

local CrowdBudget = {}

CrowdBudget.MAX_PLAYERS = 16 -- the server size these caps are sized for (the place's setting decides)
CrowdBudget.FOLLOW_SLOTS = 5 -- followers per player (FollowFormation.MAX)
CrowdBudget.FOLLOW_FULL = 20 -- other players' followers drawn as full models, the nearest first
CrowdBudget.FOLLOW_FULL_LOW = 10 -- ... with Low effects
CrowdBudget.FOLLOW_DRAWN = 45 -- other players' followers drawn at all (full + silhouettes); the rest not
CrowdBudget.EXHIBIT_PENS = 6 -- pens whose exhibits a client builds at once, the nearest first
CrowdBudget.EXHIBIT_BUILD = 130 -- studs from the camera to a pen's centre: an unbuilt pen builds within
CrowdBudget.EXHIBIT_DROP = 170 -- ... and a built one is kept within (memory on phones)
CrowdBudget.EXHIBIT_KEEP = 10 -- studs a built pen ranks nearer, so two pens at the edge do not swap

export type Lod = "full" | "sil" | "off"

-- The draw tier of the `rank`-th nearest other-player follower within the cull range (1 = nearest).
function CrowdBudget.followerLod(rank: number, low: boolean): Lod
	local full = if low then CrowdBudget.FOLLOW_FULL_LOW else CrowdBudget.FOLLOW_FULL
	if rank <= full then
		return "full"
	end
	if rank <= CrowdBudget.FOLLOW_DRAWN then
		return "sil"
	end
	return "off"
end

export type Pen = { key: any, dist: number, built: boolean }

-- Which pens build their exhibit now: a built pen within EXHIBIT_DROP or an unbuilt one within
-- EXHIBIT_BUILD of the camera, at most EXHIBIT_PENS of them, the nearest first (a built pen counts
-- EXHIBIT_KEEP studs nearer). Returns the set of the chosen keys.
function CrowdBudget.exhibitPens(pens: { Pen }): { [any]: boolean }
	local list: { { key: any, rank: number } } = {}
	for _, p in pens do
		local d = p.dist
		if type(d) ~= "number" or d ~= d then
			continue
		end
		local limit = if p.built then CrowdBudget.EXHIBIT_DROP else CrowdBudget.EXHIBIT_BUILD
		if d <= limit then
			table.insert(list, { key = p.key, rank = if p.built then d - CrowdBudget.EXHIBIT_KEEP else d })
		end
	end
	table.sort(list, function(a, b)
		return a.rank < b.rank
	end)
	local out: { [any]: boolean } = {}
	for i = 1, math.min(#list, CrowdBudget.EXHIBIT_PENS) do
		out[list[i].key] = true
	end
	return out
end

return CrowdBudget
