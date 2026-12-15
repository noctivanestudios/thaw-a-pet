--!strict
-- Client draw caps for 16 players (GAME_SPEC §13 rev 112, SRV-01-AC4): Logic/CrowdBudget. Other players'
-- followers: the nearest 20 full (10 with Low effects), silhouettes up to 45 drawn, the rest not drawn.
-- Exhibits: at most 6 pens built, the nearest to the camera, inside the 130/170-stud band. The worst
-- case of each at 16 players must not exceed what a full 10-player server could draw (rev 60/61).
-- Pure: runs offline (`lune run tools/sim/run_specs.luau CrowdBudget.spec`).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CrowdBudget = require(Shared.Logic.CrowdBudget) :: any
local HubLayout = require(Shared.HubLayout) :: any
local FollowFormation = require(Shared.Logic.FollowFormation) :: any

local function flat(a: Vector3, b: Vector3): number
	return Vector2.new(a.X - b.X, a.Z - b.Z).Magnitude
end

-- Drawn other-player followers (full, silhouettes) when `others` of them are in range.
local function drawn(others: number, low: boolean): (number, number)
	local full, sil = 0, 0
	for rank = 1, others do
		local lod = CrowdBudget.followerLod(rank, low)
		if lod == "full" then
			full += 1
		elseif lod == "sil" then
			sil += 1
		end
	end
	return full, sil
end

return function(t: any)
	t.test("SRV-01-AC4 followers: nearest 20 full (10 Low), silhouettes up to 45 drawn, the rest not drawn", function()
		t.expect(CrowdBudget.FOLLOW_SLOTS).toBe(FollowFormation.MAX)
		t.expect(CrowdBudget.followerLod(1, false)).toBe("full")
		t.expect(CrowdBudget.followerLod(20, false)).toBe("full")
		t.expect(CrowdBudget.followerLod(21, false)).toBe("sil")
		t.expect(CrowdBudget.followerLod(45, false)).toBe("sil")
		t.expect(CrowdBudget.followerLod(46, false)).toBe("off")
		t.expect(CrowdBudget.followerLod(10, true)).toBe("full")
		t.expect(CrowdBudget.followerLod(11, true)).toBe("sil")
		t.expect(CrowdBudget.followerLod(45, true)).toBe("sil")
		t.expect(CrowdBudget.followerLod(46, true)).toBe("off")
		-- 16 players: 75 others' followers can be in range; 20 full + 25 silhouettes (10 + 35 Low)
		local full, sil = drawn(75, false)
		t.expect(`{full}+{sil}`).toBe("20+25")
		full, sil = drawn(75, true)
		t.expect(`{full}+{sil}`).toBe("10+35")
	end)

	t.test("SRV-01-AC4 followers: a full 16-player crowd draws no more than a full 10-player one could", function()
		for _, low in { false, true } do
			-- rev 60: every other player's followers in range, all but the nearest full ones as silhouettes
			local tenOthers = (10 - 1) * CrowdBudget.FOLLOW_SLOTS
			local tenFull = math.min(tenOthers, if low then CrowdBudget.FOLLOW_FULL_LOW else CrowdBudget.FOLLOW_FULL)
			local tenSil = tenOthers - tenFull
			local full, sil = drawn((CrowdBudget.MAX_PLAYERS - 1) * CrowdBudget.FOLLOW_SLOTS, low)
			t.expect(full <= tenFull).toBe(true)
			t.expect(sil <= tenSil).toBe(true)
			t.expect(full + sil <= tenOthers).toBe(true)
			-- a 10-player crowd is drawn exactly as before (nothing culled)
			local f10, s10 = drawn(tenOthers, low)
			t.expect(f10).toBe(tenFull)
			t.expect(s10).toBe(tenSil)
		end
	end)

	t.test("SRV-01-AC4 exhibits: at most 6 pens, nearest first, built within 130 and kept to 170", function()
		local pens = {}
		for i = 1, 9 do
			table.insert(pens, { key = i, dist = i * 15, built = false })
		end
		local set = CrowdBudget.exhibitPens(pens)
		local n = 0
		for k in set do
			n += 1
			t.expect(k <= 6).toBe(true)
		end
		t.expect(n).toBe(6)
		-- an unbuilt pen beyond 130 waits; a built one stays to 170, then drops
		local band = CrowdBudget.exhibitPens({
			{ key = "a", dist = 131, built = false },
			{ key = "b", dist = 169, built = true },
			{ key = "c", dist = 171, built = true },
			{ key = "d", dist = 0 / 0, built = true },
		})
		t.expect(band.a).toBe(nil)
		t.expect(band.b).toBe(true)
		t.expect(band.c).toBe(nil)
		t.expect(band.d).toBe(nil)
		-- a built pen keeps its place against an unbuilt one up to EXHIBIT_KEEP studs nearer
		local full: { any } = {}
		for i = 1, 5 do
			table.insert(full, { key = i, dist = 10, built = true })
		end
		table.insert(full, { key = "old", dist = 60, built = true })
		table.insert(full, { key = "new", dist = 60 - CrowdBudget.EXHIBIT_KEEP + 1, built = false })
		local kept = CrowdBudget.exhibitPens(full)
		t.expect(kept.old).toBe(true)
		t.expect(kept.new).toBe(nil)
	end)

	t.test("SRV-01-AC4 exhibits: anywhere in the 16-pen hub no more pens build than the 10-pen hub allowed", function()
		-- the 10-pen hub's worst case under the old band (every pen within 170 built)
		local worstTen, worstSixteen = 0, 0
		local hx, z0, z1 = HubLayout.LOBBY_HALF_X, HubLayout.LOBBY_MIN_Z, HubLayout.LOBBY_MAX_Z
		for x = -hx, hx, 8 do
			for z = z0, z1, 8 do
				local cam = Vector3.new(x, 12, z)
				local ten = 0
				local pens = {}
				for i = 1, HubLayout.BASE_COUNT do
					local d = flat(cam, HubLayout.base(i).cframe.Position)
					if i <= 10 and d <= CrowdBudget.EXHIBIT_DROP then
						ten += 1
					end
					table.insert(pens, { key = i, dist = d, built = true })
				end
				worstTen = math.max(worstTen, ten)
				local n = 0
				for _ in CrowdBudget.exhibitPens(pens) do
					n += 1
				end
				worstSixteen = math.max(worstSixteen, n)
			end
		end
		t.expect(worstTen).toBe(CrowdBudget.EXHIBIT_PENS)
		t.expect(worstSixteen <= worstTen).toBe(true)
	end)
end
