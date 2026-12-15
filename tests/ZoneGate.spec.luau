--!strict
-- Spec rev 150 (GAME_SPEC R13; owner 2026-12-08, design/owner-input/2026-12-08-afk-zone-unlock.md): the zone
-- species gate. Unlocking zone k + 1 needs its Coins AND EconomyData `zoneGate.need[<zone k + 1>]` species
-- of zone k found (the Bestiary's found flag).
-- AC1 (unit, data): every zone after the starter has a whole count of at least 1, at most its gate zone's
-- unconditioned Common-Rare species (no luck wall: no night, weather, inner-only, event-only or Epic+
-- species is ever needed), the numbers tools/sim/economy_sim.mjs checks.
-- AC2 (unit): the rule on synthetic catalogues: only the gate zone's Overworld species count (traded and
-- Ember finds too: the album flag), inner-only and event-only ones never; a night species counts once found
-- but never raises plainLow.
-- AC3 (unit): ZoneLogic refuses "species" after the chain order and before the price, changes nothing, and
-- the barrier prompt's card carries both shortfalls; UnlockLogic's "species" condition kind.
-- AC4 (unit): never re-locks: a zone already unlocked stays open with an empty album.
-- AC5 (unit + engine): ZoneGateBlocked and ActivePlay are known events; the server refuses a short gate
-- with "species" before the range check, nothing spent, and logs ZoneGateBlocked once per zone and reason
-- (Play with a player; t.skip otherwise).

local QaTarget = require(script.Parent.QaTarget) :: any
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local EconomyData = require(Shared.Config.EconomyData) :: any
local Biomes = require(Shared.Config.Biomes) :: any
local PetsConfig = require(Shared.Config.Pets) :: any
local UiText = require(Shared.Config.UiText) :: any
local HubLayout = require(Shared.HubLayout) :: any
local ZoneLogic = require(Shared.Logic.ZoneLogic) :: any
local ZoneGateLogic = require(Shared.Logic.ZoneGateLogic) :: any
local UnlockLogic = require(Shared.Logic.UnlockLogic) :: any

-- the gate's counts as decided in spec rev 150 (docs/notes/ACTIVE-PLAY-150.md)
local NEED = { amber = 4, coral = 5, pine = 7, forge = 7, grotto = 9, polar = 8, sanctum = 6 }

-- An album with `n` of zone `zoneId`'s gate species found (catalogue order), plus `extra` ids.
local function albumWith(zoneId: string, n: number, extra: { string }?): { [string]: any }
	local a: { [string]: any } = {}
	local ids = {}
	for _, sp in PetsConfig.list do
		if sp.biome == zoneId and ZoneGateLogic.set(zoneId)[sp.id] then
			table.insert(ids, sp.id)
		end
	end
	for i = 1, n do
		a[ids[i]] = { d = true, c = 1 }
	end
	if extra then
		for _, id in extra do
			a[id] = { d = true }
		end
	end
	return a
end

local function profile(fields: { [string]: any }): { [string]: any }
	local p: { [string]: any } = { coins = 1e9, heater = 1, zones = { birch = true }, stats = {}, album = {} }
	for k, v in fields do
		p[k] = v
	end
	return p
end

local function snapshot(p: { [string]: any }): string
	local keys = {}
	for k, v in p.zones do
		table.insert(keys, `{k}={tostring(v)}`)
	end
	table.sort(keys)
	return `{tostring(p.coins)}|{table.concat(keys, ",")}`
end

return function(t: any)
	local birch, amber, coral = Biomes.list[1], Biomes.list[2], Biomes.list[3]

	-- AC1 ---------------------------------------------------------------------------------------------
	t.test("RV150-AC1 every gate is a whole count within its zone's unconditioned Common-Rare species", function()
		t.expect(ZoneGateLogic.need(birch.id)).toBe(0)
		t.expect(ZoneGateLogic.progress(profile({}), birch.id)).toBe(nil)
		t.expect(ZoneGateLogic.source(birch.id)).toBe(nil)
		for i = 2, #Biomes.list do
			local b = Biomes.list[i]
			local prev = Biomes.list[i - 1]
			local need = EconomyData.zoneGate.need[b.id]
			t.expect(`{b.id}:{need}`).toBe(`{b.id}:{NEED[b.id]}`)
			t.expect(ZoneGateLogic.need(b.id)).toBe(need)
			t.expect(ZoneGateLogic.source(b.id)).toBe(prev.id)
			local low = ZoneGateLogic.plainLow(prev.id)
			t.expect(`{b.id}:{need >= 1 and need <= low}`).toBe(`{b.id}:true`)
			local _, size = ZoneGateLogic.set(prev.id)
			t.expect(low <= size).toBe(true)
		end
		-- the first gate stays small for the first session (FTU-01: Amber at about 5 min)
		t.expect(ZoneGateLogic.need(amber.id) <= 4).toBe(true)
		-- garbage never makes a gate
		for _, z in { nil, 5, "", "lava", {} } :: { any } do
			t.expect(ZoneGateLogic.need(z)).toBe(0)
		end
	end)

	t.test("RV150-AC1 the live counts never need a conditioned, inner-only, event-only or Epic+ species", function()
		for i = 2, #Biomes.list do
			local prev = Biomes.list[i - 1]
			local set = ZoneGateLogic.set(prev.id)
			local plain = 0
			for _, sp in PetsConfig.list do
				if
					set[sp.id]
					and sp.conditions == nil
					and PetsConfig.CONDITIONS[sp.id] == nil
					and ZoneGateLogic.LOW[sp.rarity]
				then
					plain += 1
				end
				if sp.biome == prev.id and PetsConfig.CONDITIONS[sp.id] and PetsConfig.CONDITIONS[sp.id].area then
					t.expect(`{sp.id}:{set[sp.id] == true}`).toBe(`{sp.id}:false`)
				end
			end
			t.expect(`{prev.id}:{ZoneGateLogic.plainLow(prev.id)}`).toBe(`{prev.id}:{plain}`)
		end
	end)

	-- AC2 ---------------------------------------------------------------------------------------------
	t.test("RV150-AC2 synthetic catalogue: who counts towards a gate", function()
		local cat = {
			list = {
				{ id = "a1", biome = "birch", rarity = "common" },
				{ id = "a2", biome = "birch", rarity = "uncommon" },
				{ id = "a3", biome = "birch", rarity = "rare" },
				{ id = "a4", biome = "birch", rarity = "epic" },
				{ id = "n1", biome = "birch", rarity = "common" }, -- night only (conditions below)
				{ id = "i1", biome = "birch", rarity = "common" }, -- inner-only
				{ id = "e1", biome = "birch", rarity = "common", eventOnly = true },
				{ id = "o1", biome = "amber", rarity = "common" }, -- another zone
				{ id = "a1", biome = "birch", rarity = "common" }, -- a duplicate entry counts once
			},
			conditions = { n1 = { time = "night" }, i1 = { area = "inner" } },
		}
		local set, n = ZoneGateLogic.set("birch", cat)
		t.expect(n).toBe(5) -- a1 a2 a3 a4 n1
		t.expect(set.i1).toBe(nil)
		t.expect(set.e1).toBe(nil)
		t.expect(set.o1).toBe(nil)
		t.expect(set.n1).toBe(true)
		t.expect(ZoneGateLogic.plainLow("birch", cat)).toBe(3) -- a1 a2 a3: no night, no Epic
		-- found = the album's discovered flag, however it came (catch, trade, Ember: all set `d`)
		local album = {
			a1 = { d = true, c = 3 },
			a2 = { d = true, c = 0 }, -- traded in, never caught
			a3 = { d = false },
			n1 = { d = true },
			i1 = { d = true },
			e1 = { d = true },
			o1 = { d = true },
			a4 = "yes", -- garbage
		}
		t.expect(ZoneGateLogic.found(album, "birch", cat)).toBe(3) -- a1 a2 n1
		t.expect(ZoneGateLogic.found(nil, "birch", cat)).toBe(0)
		t.expect(ZoneGateLogic.found("x", "birch", cat)).toBe(0)
	end)

	-- AC3 ---------------------------------------------------------------------------------------------
	t.test("RV150-AC3 ZoneLogic: species after the order, before the price; nothing changes", function()
		local need = ZoneGateLogic.need(amber.id)
		local conds = ZoneLogic.conditions(amber)
		t.expect(conds[1].kind).toBe("zone")
		t.expect(conds[2].kind).toBe("species")
		t.expect(conds[2].zone).toBe(birch.id)
		t.expect(conds[2].count).toBe(need)
		t.expect(conds[#conds].kind).toBe("coins")
		-- one short: refused "species" with Coins to spare, the profile untouched
		local short = profile({ album = albumWith(birch.id, need - 1) })
		local before = snapshot(short)
		local ok, why, zoneId, price = ZoneLogic.request(short, "unlock", amber.id, 0)
		t.expect(`{ok}:{why}:{zoneId}:{price}`).toBe("false:species:nil:nil")
		t.expect(snapshot(short)).toBe(before)
		-- species of another zone and garbage entries do not count
		local other = albumWith(amber.id, 6)
		for id, e in albumWith(birch.id, need - 1) do
			other[id] = e
		end
		other.not_a_species = { d = true }
		t.expect(select(2, ZoneLogic.check(profile({ album = other }), amber.id))).toBe("species")
		-- met: accepted at the price
		local met = profile({ album = albumWith(birch.id, need) })
		local ok2, why2, price2 = ZoneLogic.check(met, amber.id)
		t.expect(`{ok2}:{why2}:{price2}`).toBe(`true:nil:{amber.unlock}`)
		-- order first: a locked chain still says "order"; Coins short with the gate met: "not enough coins"
		t.expect(select(2, ZoneLogic.check(profile({ album = {} }), coral.id))).toBe("order")
		t.expect(select(2, ZoneLogic.check(profile({ coins = 0, album = albumWith(birch.id, need) }), amber.id)))
			.toBe("not enough coins")
		-- both short: the reason is "species", and the card carries both lines for the toast
		local both = profile({ coins = 100, album = albumWith(birch.id, 1) })
		t.expect(select(2, ZoneLogic.check(both, amber.id))).toBe("species")
		local card = ZoneLogic.card(both, amber.id)
		t.expect(card.reason).toBe("species")
		t.expect(card.affordable).toBe(false)
		t.expect(card.gate.found).toBe(1)
		t.expect(card.gate.need).toBe(need)
		t.expect(card.speciesLine).toBe(string.format(UiText.zones.speciesShort, need - 1, birch.name))
		t.expect(card.need).toBe(string.format(UiText.zones.needMore, "900"))
		-- species short, Coins in hand: no Coins line
		t.expect(ZoneLogic.card(short, amber.id).need).toBe(nil)
		-- met: no species line, the count clamps at the need on the barrier
		local over = profile({ album = albumWith(birch.id, need + 2) })
		local cOver = ZoneLogic.card(over, amber.id)
		t.expect(cOver.speciesLine).toBe(nil)
		t.expect(ZoneGateLogic.shown(cOver.gate)).toBe(need)
		t.expect(string.format(UiText.zones.speciesCount, ZoneGateLogic.shown(cOver.gate), need))
			.toBe(`{need} / {need} species`)
		-- the client's synced state has the same `album`, so the prompt foresees the server's answer
		t.expect(UiText.reason.species ~= nil).toBe(true)
	end)

	t.test("RV150-AC3 UnlockLogic: the species condition kind", function()
		local c = { kind = "species", zone = "birch", count = 3 }
		t.expect((UnlockLogic.check(c, { speciesFound = { birch = 3 } }))).toBe(true)
		t.expect((UnlockLogic.check(c, { speciesFound = { birch = 5 } }))).toBe(true)
		local ok, why = UnlockLogic.check(c, { speciesFound = { birch = 2, amber = 9 } })
		t.expect(ok).toBe(false)
		t.expect(type(why)).toBe("string")
		t.expect((UnlockLogic.check(c, {}))).toBe(false)
		t.expect((UnlockLogic.check({ kind = "all", of = { c :: any, { kind = "coins", amount = 5 } :: any } }, {
			coins = 5,
			speciesFound = { birch = 3 },
		}))).toBe(true)
	end)

	-- AC4 ---------------------------------------------------------------------------------------------
	-- G2 judge 2026-12-10 (image 24): the count floated in the open gateway on the invisible seal
	-- B68 D6 (the phone audit): the cream count read poorly on the pale ice and the player's name tag covered it
	t.test("ZON-10-AC3 the count reads on a dark plate on every host, above the player's name tag", function()
		-- WCAG AA for text (4.5:1) between the count and its plate
		local ratio = ZoneGateLogic.contrast(ZoneGateLogic.COUNT_COLOR, ZoneGateLogic.PLATE_COLOR)
		t.expect(`contrast {math.floor(ratio * 10) / 10} >= 4.5: {ratio >= 4.5}`)
			.toBe(`contrast {math.floor(ratio * 10) / 10} >= 4.5: true`)
		-- the plate surrounds the count inside the face
		local c, p = ZoneGateLogic.COUNT_RECT, ZoneGateLogic.PLATE_RECT
		local around = p.x <= c.x and p.y <= c.y and p.x + p.w >= c.x + c.w and p.y + p.h >= c.y + c.h
		local inside = p.x >= 0 and p.y >= 0 and p.x + p.w <= 1 and p.y + p.h <= 1
		t.expect(around and inside).toBe(true)
		-- The player's name tag, seen on the sheet (world/Biome frostBarrier: 25.05 studs tall from 0.2 up):
		-- TitleController's tag (1.7 studs tall, 2.3 studs over a head about 4.5 studs up: top 7.65) seen
		-- from Roblox's default camera (12.5 studs from the head, pitched -5 to 30 degrees) by a player 2 to
		-- 10 studs from the sheet, facing it, lands on the sheet at most this high (the tag is nearer than
		-- the sheet, so it projects higher there when the camera is under it)
		local tagTop = 4.5 + 2.3 + 1.7 / 2
		local function onSheet(pitch: number, d: number): number
			local a = math.rad(pitch)
			local camY, back = 4.5 + 12.5 * math.sin(a), 12.5 * math.cos(a)
			return camY + (tagTop - camY) * (back + d) / back
		end
		local worst = 0
		for pitch = -5, 30, 5 do
			for d = 2, 10 do
				worst = math.max(worst, onSheet(pitch, d))
			end
		end
		local lo = ZoneGateLogic.countSpan(25.05) + 0.2
		t.expect(`count foot {lo} over the tag {worst}: {lo >= worst + 1}`)
			.toBe(`count foot {lo} over the tag {worst}: true`)
		-- the audit's overlap: the old count (from half way down, 0.11 tall) sat where the tag lands
		t.expect(25.05 * (1 - 0.5 - 0.11) + 0.2 < worst).toBe(true)
		-- the seal (33 studs from the ground; until the sheet streams in) puts it only higher
		t.expect(ZoneGateLogic.countSpan(33) >= lo).toBe(true)
		-- and keeps 4 studs under the sheet's top (the bridge's underside), readable from the walk-up
		local _, hi = ZoneGateLogic.countSpan(25.05)
		t.expect(hi + 0.2 <= 25.25 - 4).toBe(true)
	end)

	t.test("RV150-AC4 never re-locks: unlocked zones stay open with an empty album", function()
		local zones = {}
		for i = 1, 5 do
			zones[Biomes.list[i].id] = true
		end
		local p = profile({ zones = zones, album = {} })
		for i = 2, 5 do
			local b = Biomes.list[i]
			t.expect(`{b.id}:{select(2, ZoneLogic.check(p, b.id))}`).toBe(`{b.id}:stale`)
			t.expect(ZoneLogic.card(p, b.id).state).toBe("open")
			t.expect(ZoneLogic.allowed(HubLayout.zoneArrival(b.id).Position, p.zones, p.areas)).toBe(true)
		end
		-- the next zone waits on its own gate (zone 5's species)
		local sixth = Biomes.list[6]
		t.expect(select(2, ZoneLogic.check(p, sixth.id))).toBe("species")
	end)

	-- AC5 ---------------------------------------------------------------------------------------------
	t.test("RV150-AC5 analytics: ZoneGateBlocked and ActivePlay are known events", function()
		local loaded, Analytics = pcall(function()
			return require(ServerScriptService:WaitForChild("Server"):WaitForChild("Analytics")) :: any
		end)
		if not loaded then
			t.skip("Server/Analytics needs AnalyticsService (not emulated offline)")
		end
		t.expect(Analytics.CUSTOM.ZoneGateBlocked).toBe(true)
		t.expect(Analytics.CUSTOM.ActivePlay).toBe(true)
	end)

	t.test("RV150-AC5 server: a short gate is refused 'species' before range, nothing spent; logged once", function()
		local p = QaTarget.player()
		local c = p and p.Character
		if not RunService:IsRunning() or not p or not c or not c:FindFirstChild("HumanoidRootPart") then
			t.skip("needs Play with a player")
		end
		local Server = ServerScriptService:WaitForChild("Server")
		local Zones = require(Server.Systems.Zones) :: any
		local Wallet = require(Server.Systems.Wallet) :: any
		local Movement = require(Server.Systems.Movement) :: any
		local PlayerData = require(Server.Data.PlayerData) :: any
		local Analytics = require(Server.Analytics) :: any
		local player = p :: Player
		local prof = PlayerData.get(player)
		t.expect(prof ~= nil).toBe(true)
		local character = player.Character :: Model
		local saved =
			{ zones = table.clone(prof.zones), coins = prof.coins, album = prof.album, cf = character:GetPivot() }
		local got: { { name: string, value: number, fields: any } } = {}
		PlayerData.markQA(player)
		Analytics.setBackend({
			onboarding = function()
				return true
			end,
			economy = function() end,
			custom = function(_player: Player, name: string, value: number, fields: any)
				table.insert(got, { name = name, value = value, fields = fields })
			end,
		})
		local ok, err = pcall(function()
			local need = ZoneGateLogic.need(amber.id)
			prof.zones = { [birch.id] = true }
			prof.album = albumWith(birch.id, need - 1)
			Wallet.setForQA(player, 1e6)
			-- far from the barrier: "species" comes before "range" (no reason to walk there first)
			Zones.moveForQA(player, birch.id)
			task.wait(0.3)
			Movement.reset(player)
			local okFar, whyFar = Zones.handle(player, "unlock", amber.id)
			t.expect(`{okFar}:{whyFar}`).toBe("false:species")
			t.expect(prof.coins).toBe(1e6)
			t.expect(prof.zones[amber.id]).toBe(nil)
			local logged = 0
			for _, e in got do
				if e.name == "ZoneGateBlocked" then
					logged += 1
					t.expect(e.value).toBe(need - 1)
					t.expect(e.fields.CustomField01).toBe(amber.id)
					t.expect(e.fields.CustomField02).toBe("species")
				end
			end
			t.expect(logged <= 1).toBe(true) -- the 1 Hz barrier look may have logged it first
			-- once per zone and reason a session
			table.clear(got)
			t.expect(Zones.noteGate(player, amber.id)).toBe(false)
			Zones.handle(player, "unlock", amber.id)
			t.expect(#got).toBe(0)
			-- met at the barrier: accepted, spent once
			prof.album = albumWith(birch.id, need)
			character:PivotTo(CFrame.new(ZoneLogic.barrierFront(amber.index)))
			Movement.reset(player)
			local okNear, whyNear = Zones.handle(player, "unlock", amber.id)
			t.expect(`{okNear}:{whyNear}`).toBe("true:nil")
			t.expect(prof.coins).toBe(1e6 - amber.unlock)
			t.expect(Zones.state(player).nextZone).toBe(coral.id)
		end)
		Analytics.setBackend(nil)
		prof.zones = saved.zones
		prof.album = saved.album
		Wallet.setForQA(player, saved.coins)
		character:PivotTo(saved.cf)
		Movement.reset(player)
		if not ok then
			error(err, 0)
		end
	end)
end
