--!strict
-- Follow/build interactions that span more than one state change.
local Logic = game:GetService("ReplicatedStorage").Shared.Logic
local Migrate = require(game:GetService("ServerScriptService").Server.Data.Migrate)
local Builds = require(Logic.LoadoutLogic)
local Place = require(Logic.PlaceLogic)
local Quick = require(Logic.QuickFollow)
local Rest = require(Logic.FollowRest)

return function(t: any)
	t.test("FOL-06-AC2 sparse saved builds keep valid pets after a gap, in numeric order", function()
		local data: any = { version = Migrate.CURRENT, loadouts = Builds.empty(), settings = { pinActive = false } }
		local sparse: any = {
			[2] = "gone",
			[4] = "a",
			[5] = "gone",
			[9] = "b",
			[1000000000] = "c",
			[0] = "zero",
			[1.5] = "fraction",
			[math.huge] = "infinite",
			text = "stray",
		}
		data.loadouts.follow[2] = sparse
		data.loadouts.base[3] = { [1] = "x", [3] = "y", [6] = "z" }
		data.loadouts.base[1] = { "unchanged" }
		Migrate.run(data)
		local repairs = Migrate.sanitize(data)
		t.expect(table.concat(data.loadouts.follow[2], ",")).toBe("gone,a,b,c")
		t.expect(table.concat(data.loadouts.base[3], ",")).toBe("x,y,z")
		t.expect(table.find(repairs, "loadouts.follow[2]") ~= nil).toBe(true)
		t.expect(table.find(repairs, "loadouts.base[3]") ~= nil).toBe(true)
		t.expect(data.settings.pinActive).toBe(false)
		t.expect(data.loadouts.base[1]).toEqual({ "unchanged" })
		Migrate.run(data)
		t.expect(#Migrate.sanitize(data)).toBe(0)
		t.expect(Builds.copy(data.loadouts).follow[2]).toEqual({ "gone", "a", "b", "c" })
	end)

	t.test("FOL-06-AC2 gapped builds use the same order and capacity for copy, lookup and repair", function()
		for _, kind in Builds.KINDS do
			local builds: any = Builds.empty()
			local list = builds[kind][1]
			local expected = {}
			for i = Builds.MAX[kind] + 3, 1, -1 do
				list[3 * i] = `pet{i}`
				list[3 * i + 1] = `pet{i}`
				list[3 * i + 2] = string.rep("x", 65)
				if i <= Builds.MAX[kind] then
					expected[i] = `pet{i}`
				end
			end
			local data = { loadouts = builds }
			t.expect(Builds.copy(builds)[kind][1]).toEqual(expected)
			t.expect(Builds.get(data, kind, 1)).toEqual(expected)
			t.expect(list[1]).toBe(nil)
			t.expect(list[3]).toBe("pet1")
			t.expect(#Builds.repair(data)).toBe(1)
			t.expect(builds[kind][1]).toEqual(expected)
			t.expect(#Builds.repair(data)).toBe(0)
		end
	end)

	t.test("FOL-06-AC1 both builds respect every capacity and held slot on replay", function()
		for slots = 1, 5 do
			for active = 0, 14 do
				local ctx: Builds.Ctx = { trade = { f1 = true, b1 = true }, active = active }
				local p: any = { pets = {}, exhibit = {}, followSlots = slots, followers = {} }
				for i = 1, slots do
					p.pets[`f{i}`] = {}
					table.insert(p.followers, `f{i}`)
				end
				for i = 1, active do
					p.pets[`b{i}`] = {}
					p.exhibit[tostring(i)] = `b{i}`
				end
				for _, kind: Builds.Kind in Builds.KINDS do
					local set = {}
					local cap = if kind == "follow" then slots else active
					for i = 1, Builds.MAX[kind] do
						local uid = `{kind}-{i}`
						p.pets[uid] = {}
						table.insert(set, uid)
					end
					local plan = Builds.plan(p, kind, set, ctx)
					t.expect(#plan.want).toBe(math.max(0, cap - 1))
					t.expect(Builds.apply(p, plan)).toBe(cap > 1)
					local actual = Builds.snapshot(p, kind, active)
					t.expect(#actual).toBe(cap)
					for i = 1, cap - 1 do
						t.expect(table.find(actual, set[i]) ~= nil).toBe(true)
					end
					t.expect(p.followers[1]).toBe("f1")
					t.expect(p.exhibit["1"]).toBe(if active > 0 then "b1" else nil)
					t.expect(Builds.apply(p, Builds.plan(p, kind, set, ctx))).toBe(false)
					t.expect(Builds.snapshot(p, kind, active)).toEqual(actual)
				end
			end
		end
	end)

	t.test("FOL-05/06 a Base apply invalidates a pending swap without disturbing a traded follower", function()
		local p: any = {
			pets = { a = {}, b = {}, c = {} },
			followers = { "a", "b" },
			followSlots = 2,
			exhibit = { ["1"] = "c" },
		}
		local trade = { a = true }
		local function ctx(): Quick.Ctx
			return {
				owned = function(id: string)
					return p.pets[id] ~= nil
				end,
				followers = p.followers,
				slots = p.followSlots,
				trade = trade,
			}
		end
		t.expect(Quick.toggle(ctx(), "c", nil).action).toBe("pick")
		local intent = Quick.tapTile(ctx(), 2, "c")
		t.expect(intent.action).toBe("swap")
		local options = { trade = trade, active = 2 }
		local plan = Builds.plan(p, "base", { "a", "b" }, options)
		t.expect(Builds.apply(p, plan)).toBe(true)
		t.expect(Quick.swapValid(ctx(), "c")).toBe(false)
		assert(intent.id and intent.replace, "missing swap ids")
		local ok, reason = Place.swap(p, intent.id, intent.replace, trade)
		t.expect(ok).toBe(false)
		t.expect(reason).toBe("swap")
		t.expect(p.followers).toEqual({ "a" })
		t.expect(p.exhibit).toEqual({ ["1"] = "c", ["2"] = "b" })
		t.expect(Quick.toggle(ctx(), "c", nil).action).toBe("follow")
		t.expect(Place.follow(p, "c", trade)).toBe(true)
		t.expect(p.followers).toEqual({ "a", "c" })
		t.expect(p.exhibit).toEqual({ ["2"] = "b" })
	end)

	t.test("FOL-07 a brief step during the yawn resets the full sleep window and cues once per transition", function()
		local state = Rest.new(0.74)
		Rest.step(state, state.sleepAt - 2, false)
		t.expect(state.yawn > 0 and Rest.drowsy(state)).toBe(true)
		t.expect(Rest.step(state, 0.02, true)).toBe("wake")
		t.expect(Rest.drowsy(state)).toBe(false)
		local elapsed = 0
		local cues = {}
		local steps = { 0.06, 0.11, 0.027, 0.085 }
		local i = 1
		while elapsed < 57 do
			local dt = steps[i]
			elapsed += dt
			local cue = Rest.step(state, dt, false)
			if cue then
				table.insert(cues, cue)
			end
			assert(elapsed >= 10 or state.phase ~= "sit", "sat too early")
			assert(elapsed >= 40 or state.phase ~= "sleep", "slept too early")
			assert(elapsed < 55 or state.sleep == 1, "still awake")
			i = i % #steps + 1
		end
		t.expect(cues).toEqual({ "happy", "sleep" })
		t.expect(Rest.step(state, 0.03, true)).toBe("wake")
		t.expect(state.idle).toBe(0)
	end)
end
