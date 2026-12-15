--!strict
-- SEC-01-AC1 (GAME_SPEC R28, spec rev 111 / 119; design/ACHIEVEMENTS.md spoiler section): the secret
-- triggers in Logic/SecretLogic and the server catalogue (ServerScriptService Server/Secrets/Catalogue)
-- with fixture anchors, positions, ground states, movement flags, weathers, times, unlocked zones and
-- chain steps. Pure: runs offline (lune run tools/sim/run_specs.luau Secrets.spec) and in Studio. The
-- live server path (anchors from ServerStorage, prompts, the place poll) is tests/SecretsEngine.spec.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SecretLogic = require(Shared.Logic.SecretLogic) :: any
local AchievementsConfig = require(Shared.Config.Achievements) :: any
local Titles = require(Shared.Config.Titles) :: any
local TitleLogic = require(Shared.Logic.TitleLogic) :: any
local Server = ServerScriptService:WaitForChild("Server")
local Catalogue = require(Server:WaitForChild("Secrets"):WaitForChild("Catalogue")) :: any

-- The spoiler table of design/ACHIEVEMENTS.md: per secret its steps (zone or "hub", trigger, radius or
-- verb and hold, condition) and reward.
type Want = { steps: { { string } }, reward: { string } }
local WANT: { [string]: Want } = {
	["sec.snowFriend"] = { steps = { { "hub", "place", "6", "blizzard" } }, reward = { "decor", "snowFriend" } },
	["sec.wishingWell"] = { steps = { { "hub", "prompt", "Warm/1.5", "" } }, reward = { "beam", "wishwater" } },
	-- owner 2026-12-09: the hollow log and the lava fall are removed with their rewards (Fern and Smoke
	-- Quartz); their ids and places stay for saves (not built)
	["sec.hollowLog"] = { steps = { { "birch", "place", "2.5", "" } }, reward = { "none", "" } },
	["sec.lunchbox"] = { steps = { { "amber", "dig", "", "" } }, reward = { "beam", "oreGlint" } },
	["sec.topTerrace"] = { steps = { { "amber", "place", "4", "" } }, reward = { "beam", "highNoon" } },
	["sec.tideBell"] = { steps = { { "coral", "prompt", "Ring/0", "" } }, reward = { "decor", "tideBell" } },
	["sec.owlHollow"] = { steps = { { "pine", "place", "3", "night" } }, reward = { "beam", "nightSky" } },
	["sec.lavaFall"] = { steps = { { "forge", "place", "3", "" } }, reward = { "none", "" } },
	["sec.toad"] = { steps = { { "grotto", "prompt", "Warm/1.5", "night" } }, reward = { "decor", "toadStatue" } },
	["sec.echoCave"] = { steps = { { "grotto", "place", "3", "" } }, reward = { "beam", "glowworm" } },
	["sec.lostSled"] = { steps = { { "polar", "place", "5", "snowfall" } }, reward = { "beam", "glacier" } },
	-- owner 2026-12-09: its bell hangs in the Heartwood's keeper's shrine (the Heartwood is part of the
	-- sanctum zone, HeartwoodLayout.ZONE; tests/HeartwoodWorld.spec checks the built anchor and prompt)
	["sec.shrineBell"] = { steps = { { "sanctum", "prompt", "Ring/0", "" } }, reward = { "beam", "lotus" } },
	["sec.lanternPath"] = {
		steps = {
			{ "birch", "prompt", "Warm/1", "" },
			{ "coral", "prompt", "Warm/1", "" },
			{ "grotto", "prompt", "Warm/1", "" },
			{ "sanctum", "prompt", "Warm/1", "" },
		},
		reward = { "title", "lanternKeeper" },
	},
	["sec.starStones"] = {
		steps = {
			{ "hub", "place", "2.5", "night" },
			{ "pine", "place", "2.5", "night" },
			{ "polar", "place", "2.5", "aurora" },
		},
		reward = { "title", "starReader" },
	},
}
-- owner 2026-12-09: removed with their places (world/Secrets.UNHOSTED)
local UNBUILT = { ["sec.lavaFall"] = true, ["sec.hollowLog"] = true }
local ORDER = {
	"sec.snowFriend",
	"sec.wishingWell",
	"sec.hollowLog",
	"sec.lunchbox",
	"sec.topTerrace",
	"sec.tideBell",
	"sec.owlHollow",
	"sec.lavaFall",
	"sec.toad",
	"sec.echoCave",
	"sec.lostSled",
	"sec.shrineBell",
	"sec.lanternPath",
	"sec.starStones",
}

local DAY = { night = false, weather = "" }

-- A context in which `cond` holds, and one in which it does not (nil: no condition).
local function contexts(cond: string?): (any, any?)
	if cond == nil then
		return DAY, nil
	elseif cond == "night" then
		return { night = true, weather = "" }, DAY
	elseif cond == "aurora" then
		-- Aurora Night is a night weather: the weather id alone by day does not do
		return { night = true, weather = "aurora" }, { night = true, weather = "" }
	end
	return { night = false, weather = cond }, {
		night = false,
		weather = "snowfall" == cond and "blizzard" or "snowfall",
	}
end

-- Every zone unlocked, or every zone but `except`.
local function zonesBut(except: string?): { [string]: boolean }
	local z: { [string]: boolean } = {}
	for _, id in { "birch", "amber", "coral", "pine", "forge", "grotto", "polar", "sanctum" } do
		z[id] = id ~= except
	end
	return z
end

-- Every step of the catalogue: (id, k, step).
local function eachStep(fn: (string, number, any) -> ())
	for _, s in Catalogue.list do
		for k, step in Catalogue.places[s.id] do
			fn(s.id, k, step)
		end
	end
end

local ANCHOR = Vector3.new(140, 12, -60) -- a fixture anchor (a ledge top: not at y 0)

-- A place sample with every check holding at `pos`; `over` replaces fields.
local function sample(step: any, pos: Vector3, over: { [string]: any }?): any
	local ok = contexts(step.cond)
	local s: { [string]: any } =
		{ pos = pos, grounded = true, flaggedAt = nil, now = 100, ctx = ok, zones = zonesBut(nil) }
	local extra: { [string]: any } = over or {}
	for k, v in extra do
		s[k] = v
	end
	return s
end

local STAND = Vector3.new(0, SecretLogic.ROOT_UP, 0) -- a standing root over the spot

return function(t: any)
	t.test(
		"SEC-01-AC1 the catalogue matches design/ACHIEVEMENTS.md: 14 secrets, places, triggers, conditions, rewards",
		function()
			t.expect(#Catalogue.list).toBe(14)
			for i, s in Catalogue.list do
				t.expect(s.id).toBe(ORDER[i])
				local w = WANT[s.id]
				-- owner 2026-12-09: the Forge's lava fall and the Birch hollow log are removed; their secrets
				-- are kept (saved ids) but not built, and have no reward
				t.expect(`{s.id}:{s.built}`).toBe(`{s.id}:{not UNBUILT[s.id]}`)
				local r = s.reward or { kind = "none", id = "" }
				t.expect(`{s.id}:{r.kind}/{r.id}`).toBe(`{s.id}:{w.reward[1]}/{w.reward[2]}`)
				local steps = Catalogue.places[s.id]
				t.expect(`{s.id}:{#steps}`).toBe(`{s.id}:{#w.steps}`)
				t.expect(`{s.id}:{s.steps or 1}`).toBe(`{s.id}:{#w.steps}`)
				for k, step in steps do
					local tr = step.trigger
					local how = if tr.kind == "place"
						then tostring(tr.radius)
						elseif tr.kind == "prompt" then `{tr.verb}/{tr.hold or 0}`
						else ""
					local got = `{step.zone or "hub"} {tr.kind} {how} {step.cond or ""}`
					local e = w.steps[k]
					t.expect(`{s.id}#{k}: {got}`).toBe(`{s.id}#{k}: {e[1]} {e[2]} {e[3]} {e[4]}`)
				end
			end
			-- One switch for the map, the achievement segment and unearned titles.
			t.expect(AchievementsConfig.MECHANICS.secrets).toBe(SecretLogic.ENABLED)
			t.expect(Titles.LIVE.secrets).toBe(SecretLogic.ENABLED)
			local want = {
				wanderer = "rare:secrets:5",
				secretKeeper = "legendary:secrets:12",
				lanternKeeper = "epic:secret:1:sec.lanternPath",
				starReader = "epic:secret:1:sec.starStones",
			}
			for id, rule in want do
				local title = Titles.byId[id]
				t.expect(title ~= nil).toBe(true)
				local key = if title.rule.key then `:{title.rule.key}` else ""
				t.expect(`{id}:{title.rarity}:{title.rule.kind}:{title.rule.count}{key}`).toBe(`{id}:{rule}`)
			end
			-- the catalogue is server-only: nothing under ReplicatedStorage is named after secrets
			t.expect(ReplicatedStorage:FindFirstChild("Secrets", true) == nil).toBe(true)
			t.expect(ReplicatedStorage:FindFirstChild("Catalogue", true) == nil).toBe(true)
		end
	)

	t.test("Release hides location secrets but keeps earned titles usable", function()
		t.expect(SecretLogic.ENABLED).toBe(false)
		local p = { titles = { owned = { wanderer = true }, equipped = "wanderer" } }
		local cards = TitleLogic.view(p)
		local kept = false
		for _, card in cards do
			if card.title.needs == "secrets" then
				t.expect(card.title.id).toBe("wanderer")
				kept = card.earned and card.equipped
			end
		end
		t.expect(kept).toBe(true)
	end)

	t.test(
		"SEC-01-AC1 Wanderer at the 5th find and Secret Keeper at the 12th (every built one), never one below",
		function()
			local p = {
				achievements = { done = {} :: { [string]: number }, counts = {}, steps = {} },
				titles = { owned = {} },
			}
			local wanderer, keeper = Titles.byId.wanderer, Titles.byId.secretKeeper
			-- (owner 2026-12-09: 12 secrets are built; the lava fall's and the hollow log's are not)
			local i = 0
			for _, id in ORDER do
				if not UNBUILT[id] then
					i += 1
					p.achievements.done[id] = 1
					t.expect(`{i}:{TitleLogic.earned(p, wanderer)}`).toBe(`{i}:{i >= 5}`)
					t.expect(`{i}:{TitleLogic.earned(p, keeper)}`).toBe(`{i}:{i >= 12}`)
				end
			end
			-- zone rows and open chain steps are no secrets found
			local q =
				{ achievements = { done = { ["birch.catch5"] = 1 }, counts = {}, steps = { ["sec.lanternPath"] = 3 } } }
			t.expect(TitleLogic.secretsFound(q)).toBe(0)
		end
	)

	t.test("SEC-01-AC1 place: found exactly when every check holds, and never otherwise", function()
		local n = 0
		eachStep(function(id, k, step)
			if step.trigger.kind ~= "place" then
				return
			end
			n += 1
			local name = `{id}#{k}`
			local r = step.trigger.radius
			local at = ANCHOR + STAND
			local function ready(pos: Vector3, over: { [string]: any }?): string
				local ok, why = SecretLogic.placeReady(step, ANCHOR, sample(step, pos, over))
				return `{name}:{if ok then "ok" else why}`
			end
			-- just inside and just outside the radius (flat), in several directions
			for _, dir in { Vector3.new(1, 0, 0), Vector3.new(0, 0, -1), Vector3.new(0.6, 0, 0.8) } do
				t.expect(ready(at + dir * (r - 0.05))).toBe(`{name}:ok`)
				t.expect(ready(at + dir * (r + 0.05))).toBe(`{name}:far`)
			end
			-- at standing height only: on the roof of a hideout or under the spot is not on it
			t.expect(ready(at + Vector3.new(0, SecretLogic.ROOT_TOL + 0.1, 0))).toBe(`{name}:far`)
			t.expect(ready(at - Vector3.new(0, SecretLogic.ROOT_TOL + 0.1, 0))).toBe(`{name}:far`)
			-- in the air, after a movement flag (a teleport or an R21 overdraw), in the wrong condition, in a
			-- locked zone
			t.expect(ready(at, { grounded = false })).toBe(`{name}:air`)
			t.expect(ready(at, { flaggedAt = 100 - (SecretLogic.FLAG_CLEAR - 0.1) })).toBe(`{name}:flag`)
			t.expect(ready(at, { flaggedAt = 100 - SecretLogic.FLAG_CLEAR })).toBe(`{name}:ok`)
			local _, wrong = contexts(step.cond)
			if wrong then
				t.expect(ready(at, { ctx = wrong })).toBe(`{name}:condition`)
				t.expect(ready(at, { ctx = DAY })).toBe(`{name}:condition`)
			end
			if step.zone then
				t.expect(ready(at, { zones = zonesBut(step.zone) })).toBe(`{name}:zone`)
				t.expect(ready(at, { zones = {} })).toBe(`{name}:zone`) -- a profile with no zones
			end
			-- NaN or infinite positions never count
			t.expect(ready(Vector3.new(0 / 0, 0, 0))).toBe(`{name}:far`)
			t.expect(ready(Vector3.new(math.huge, 0, 0))).toBe(`{name}:far`)
		end)
		t.expect(n).toBe(10) -- 7 single places and the 3 star stones
	end)

	t.test("SEC-01-AC1 place dwell: 0.9 s does not count, 1 s does; a break starts it again", function()
		local since, done = SecretLogic.dwell(nil, 10, true)
		t.expect(since).toBe(10)
		t.expect(done).toBe(false)
		since, done = SecretLogic.dwell(since, 10.9, true)
		t.expect(done).toBe(false)
		local s2, d2 = SecretLogic.dwell(since, 11.0, true)
		t.expect(s2).toBe(10)
		t.expect(d2).toBe(true)
		-- a break (any check failing at a poll) resets the clock
		local s3, d3 = SecretLogic.dwell(since, 10.5, false)
		t.expect(s3).toBe(nil)
		t.expect(d3).toBe(false)
		local s4, d4 = SecretLogic.dwell(s3, 10.6, true)
		t.expect(s4).toBe(10.6)
		t.expect(d4).toBe(false)
		local _, d5 = SecretLogic.dwell(s4, 11.5, true)
		t.expect(d5).toBe(false)
		local _, d6 = SecretLogic.dwell(s4, 11.6, true)
		t.expect(d6).toBe(true)
	end)

	t.test("SEC-01-AC1 movement flags: a move no walk explains is a jump (a teleport)", function()
		local walk, dt = 16, 0.5
		local limit = walk * SecretLogic.JUMP_SLACK * dt + SecretLogic.JUMP_EXTRA
		local a = Vector3.new(10, 3, 10)
		t.expect(SecretLogic.jumped(a, a + Vector3.new(limit - 0.1, 0, 0), dt, walk)).toBe(false)
		t.expect(SecretLogic.jumped(a, a + Vector3.new(0, 0, limit + 0.1), dt, walk)).toBe(true)
		-- a fall is not a jump (flat distance only); NaN is
		t.expect(SecretLogic.jumped(a, a - Vector3.new(0, 40, 0), dt, walk)).toBe(false)
		t.expect(SecretLogic.jumped(a, Vector3.new(0 / 0, 3, 10), dt, walk)).toBe(true)
		t.expect(SecretLogic.jumped(a, Vector3.new(math.huge, 3, 10), dt, walk)).toBe(true)
	end)

	t.test("SEC-01-AC1 prompt: 9 studs counts, 11 does not; line of sight, rate, condition and zone", function()
		local n = 0
		eachStep(function(id, k, step)
			if step.trigger.kind ~= "prompt" then
				return
			end
			n += 1
			local name = `{id}#{k}`
			local ok = contexts(step.cond)
			local function try(root: Vector3?, over: { [string]: any }?): (string, { number })
				local tr: { [string]: any } =
					{ root = root, clear = true, tries = {}, now = 50, ctx = ok, zones = zonesBut(nil) }
				local extra: { [string]: any } = over or {}
				for key, v in extra do
					tr[key] = v
				end
				local good, why, tries = SecretLogic.promptOk(step, ANCHOR, tr)
				return `{name}:{if good then "ok" else why}`, tries
			end
			t.expect((try(ANCHOR + Vector3.new(9, 0, 0)))).toBe(`{name}:ok`)
			t.expect((try(ANCHOR + Vector3.new(0, -2, 8.7)))).toBe(`{name}:ok`)
			t.expect((try(ANCHOR + Vector3.new(11, 0, 0)))).toBe(`{name}:far`)
			-- a script firing it from 30 studs (no reach check on the client's word)
			t.expect((try(ANCHOR + Vector3.new(0, 0, 30)))).toBe(`{name}:far`)
			t.expect((try(nil))).toBe(`{name}:far`)
			t.expect((try(Vector3.new(0 / 0, 0, 0)))).toBe(`{name}:far`)
			t.expect((try(ANCHOR + Vector3.new(5, 0, 0), { clear = false }))).toBe(`{name}:sight`)
			local _, wrong = contexts(step.cond)
			if wrong then
				t.expect((try(ANCHOR + Vector3.new(5, 0, 0), { ctx = wrong }))).toBe(`{name}:condition`)
			end
			if step.zone then
				t.expect((try(ANCHOR + Vector3.new(5, 0, 0), { zones = zonesBut(step.zone) }))).toBe(`{name}:zone`)
			end
			-- at most PROMPT_RATE tries a second; a refused try in range still uses the rate
			local tries: { number } = {}
			local verdicts: { string } = {}
			for i = 1, 3 do
				local v
				v, tries = try(ANCHOR + Vector3.new(5, 0, 0), { tries = tries, now = 50 + i * 0.2 })
				table.insert(verdicts, v)
			end
			t.expect(table.concat(verdicts, ",")).toBe(`{name}:ok,{name}:ok,{name}:rate`)
			local later = try(ANCHOR + Vector3.new(5, 0, 0), { tries = tries, now = 51.3 })
			t.expect(later).toBe(`{name}:ok`)
		end)
		t.expect(n).toBe(8) -- the well, the bell, the toad, the shrine and 4 lanterns
	end)

	t.test("SEC-01-AC1 dig: a dig twist catch at 14 studs counts, 16 does not", function()
		local step = Catalogue.places["sec.lunchbox"][1]
		local function dig(at: Vector3?, twist: string?, ctx: any?, zones: any?): string
			local ok, why = SecretLogic.digOk(step, ANCHOR, at, twist, ctx or DAY, zones or zonesBut(nil))
			return if ok then "ok" else why :: string
		end
		t.expect(dig(ANCHOR + Vector3.new(14, 0, 0), "dig")).toBe("ok")
		t.expect(dig(ANCHOR + Vector3.new(0, -12, 14.9), "dig")).toBe("ok") -- flat distance
		t.expect(dig(ANCHOR + Vector3.new(16, 0, 0), "dig")).toBe("far")
		t.expect(dig(ANCHOR + Vector3.new(0, 0, -16), "dig")).toBe("far")
		t.expect(dig(ANCHOR + Vector3.new(3, 0, 0), "slide")).toBe("twist")
		t.expect(dig(ANCHOR + Vector3.new(3, 0, 0), nil)).toBe("twist")
		t.expect(dig(nil, "dig")).toBe("far")
		t.expect(dig(ANCHOR + Vector3.new(3, 0, 0), "dig", nil, zonesBut("amber"))).toBe("zone")
		-- a dig step is never a place or a prompt, and the other kinds are never a dig
		t.expect((SecretLogic.placeReady(step, ANCHOR, sample(step, ANCHOR + STAND)))).toBe(false)
		local well = Catalogue.places["sec.wishingWell"][1]
		t.expect((SecretLogic.digOk(well, ANCHOR, ANCHOR, "dig", DAY, zonesBut(nil)))).toBe(false)
	end)

	t.test("SEC-01-AC1 chains: a step counts only after the saved one; nothing past the last", function()
		for _, id in { "sec.lanternPath", "sec.starStones" } do
			local steps = Catalogue.byId[id].steps
			local got: { string } = {}
			for have = 0, steps do
				local row: { string } = {}
				for step = 0, steps + 1 do
					table.insert(row, if SecretLogic.nextStep(have, steps, step) then "1" else "0")
				end
				table.insert(got, table.concat(row))
			end
			-- row = steps saved (0..n), column = step tried (0..n+1): only the next one counts
			local want: { string } = {}
			for have = 0, steps do
				local row: { string } = {}
				for step = 0, steps + 1 do
					table.insert(row, if step == have + 1 and step <= steps then "1" else "0")
				end
				table.insert(want, table.concat(row))
			end
			t.expect(table.concat(got, "|")).toBe(table.concat(want, "|"))
		end
		t.expect(SecretLogic.anchorName("sec.lanternPath", 2)).toBe("sec.lanternPath#2")
		t.expect(SecretLogic.anchorName("sec.owlHollow", nil)).toBe("sec.owlHollow")
	end)

	t.test("SEC-01-AC1 conditions: night, Snowfall, Blizzard and Aurora Night", function()
		local c = SecretLogic.condition
		t.expect(c(nil, DAY)).toBe(true)
		t.expect(c("night", DAY)).toBe(false)
		t.expect(c("night", { night = true, weather = "" })).toBe(true)
		t.expect(c("snowfall", { night = false, weather = "snowfall" })).toBe(true)
		t.expect(c("snowfall", { night = true, weather = "blizzard" })).toBe(false)
		t.expect(c("blizzard", { night = true, weather = "blizzard" })).toBe(true)
		t.expect(c("aurora", { night = false, weather = "aurora" })).toBe(false)
		t.expect(c("aurora", { night = true, weather = "aurora" })).toBe(true)
		t.expect(c("aurora", { night = true, weather = "" })).toBe(false)
		t.expect(c("rainbow", { night = true, weather = "rainbow" })).toBe(false)
	end)
end
