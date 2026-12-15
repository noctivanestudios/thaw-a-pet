--!strict
-- Comet blocks on the server (GAME_SPEC §11 Social and retention, SOC-02; R35 comet obedience).
--
-- * Timer: every Comets.EVERY seconds (uniform, counted from the last comet's end) one comet block
--   lands in one zone that at least one player on the server has unlocked (Logic/CometLogic). At most
--   one comet is out at a time. No player or no free place: it tries again in Comets.RETRY seconds.
-- * Fall (rev 110): `Ice.holdComet` finds the place (the zone's placement rules), rolls the prize
--   (RareRest.roll with the comet odds: one tier up, never below Rare, Starfall; it obeys and starts the
--   zone's rests) and holds the place. Every client gets WorldFx "comet" { state = "falling", zone,
--   from, to, at }: the sky point, the impact point and the server time of the impact
--   (Workspace:GetServerTimeNow() + Comets.FALL), so every client plays the same fall and lands it
--   together (Controllers/CometController, Effects/CometFall). At that time the block spawns
--   (`Ice.spawnComet`): nothing can be traced or reserved before the impact.
-- * Announcement: { state = "landed", zone } at the impact, { state = "claimed", name } when it cracks,
--   { state = "faded" } (one toast each on the client).
-- * Spec rev 158 (owner 2026-12-09: no info about events from zones the player has not unlocked): every
--   send (the fall too) goes only to the players who have the comet's zone (Logic/EventGate.sees); the
--   others get nothing, so they see no fall, hear no BOOM and get no toast. A zone unlocked mid-session
--   hears of the next send.
-- * Reservation: a comet is a shared block; the first valid trace reserves it (R5) as for any shared
--   block (Systems/Ice). Unclaimed and unreserved FADE seconds after the impact, it fades; a reserved
--   one waits for its reservation to end.
-- * Grant (Rewards.onGranted, prize src "comet"): Coins come as the economy source `Comet`
--   (Systems/Rewards); here +1 `stats.comets`, analytics `CometClaimed` (value tier; zone, rarity,
--   variant) and the comet titles (R23).
-- * QA (Studio + allowlist): `comet [zone] [starfall]` drops a comet now (starfall: its pet is
--   Starfall); `rare open|roll|state <zone>` drives the rare rest (Systems/RareRest.qa).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Net = require(ReplicatedStorage.Shared.Net)
local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local Rarities = require(ReplicatedStorage.Shared.Config.Rarities)
local CometsConfig = require(ReplicatedStorage.Shared.Config.Comets)
local CometLogic = require(ReplicatedStorage.Shared.Logic.CometLogic)
local CometFallLogic = require(ReplicatedStorage.Shared.Logic.CometFallLogic)
local EventGate = require(ReplicatedStorage.Shared.Logic.EventGate)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Analytics = require(script.Parent.Parent.Analytics)
local Ice = require(script.Parent.Ice)
local Rewards = require(script.Parent.Rewards)
local RareRest = require(script.Parent.RareRest)
local Titles = require(script.Parent.Titles)
local QA = require(script.Parent.QA)

local Comets = {}

-- The block owns the impact timestamp so reservations and the fade use the same clock.
type Live = { block: any?, hold: Ice.CometHold?, zone: string, fallEnds: number }

export type LandOptions = {
	instant: boolean?, -- no fall: the block spawns now (engine tests)
	starfall: boolean?, -- QA: the comet's pet is Starfall
}

local rng = Random.new()
local live: Live? = nil
local nextAt = 0
local LOG_MAX = 10
local sent: { { [string]: any } } = {} -- the last LOG_MAX announcements (engine tests)

-- One send to every player who has the comet's `zone` (spec rev 158; was FireAllClients). The log keeps the
-- user ids it went to (`sentTo`).
local function announce(payload: { [string]: any }, zone: string)
	local to: { number } = {}
	for _, p in Players:GetPlayers() do
		if EventGate.sees(PlayerData.get(p), zone) then
			Net.event("WorldFx"):FireClient(p, "comet", payload)
			table.insert(to, p.UserId)
		end
	end
	local entry = table.clone(payload)
	entry.sentTo = to
	table.insert(sent, entry)
	if #sent > LOG_MAX then
		table.remove(sent, 1)
	end
end

-- The last announcements, oldest first, each with `sentTo` (engine tests).
function Comets.sent(): { { [string]: any } }
	return table.clone(sent)
end

-- The zones of the players on the server (any of them unlocked), chain order.
local function openZones(): { string }
	local sets: { { [string]: boolean } } = {}
	for _, p in Players:GetPlayers() do
		local profile = PlayerData.get(p)
		if profile and type(profile.zones) == "table" then
			table.insert(sets, profile.zones)
		end
	end
	return CometLogic.zones(sets)
end

local function ended(now: number)
	live = nil
	nextAt = now + CometLogic.nextIn(rng)
end

-- The impact: the held place becomes the comet block (claimable from now on).
local function impact(c: Live): any
	local hold = c.hold
	if live ~= c or not hold then
		return nil
	end
	c.hold = nil
	local block = Ice.spawnComet(hold)
	if not block then
		ended(os.clock())
		return nil
	end
	c.block = block
	announce({ state = "landed", zone = c.zone }, c.zone)
	return block
end

-- Drops a comet into `zone` (or a zone picked from the players' unlocked zones). It falls for
-- Comets.FALL seconds and lands; `opts.instant` lands it now and returns the block. Otherwise returns
-- the held comet (zone, class, ground CFrame, roll). Nil and why not when no comet can come.
function Comets.land(zone: string?, opts: LandOptions?): (any, string?)
	if live then
		return nil, "a comet is out"
	end
	local id = zone or CometLogic.pick(openZones(), rng)
	if not id then
		return nil, "nobody has a zone"
	end
	local cls = CometLogic.classFor(id)
	if not cls then
		return nil, `no comet class in {id}`
	end
	local hold = Ice.holdComet(id, cls, { starfall = opts and opts.starfall })
	if not hold then
		return nil, "no free place"
	end
	local c: Live = { zone = id, hold = hold, fallEnds = os.clock() + CometsConfig.FALL }
	live = c
	if opts and opts.instant then
		return impact(c), nil
	end
	local to = hold.cf.Position
	announce({
		state = "falling",
		zone = id,
		from = CometFallLogic.skyPoint(to, rng),
		to = to,
		at = Workspace:GetServerTimeNow() + CometsConfig.FALL,
	}, id)
	task.delay(CometsConfig.FALL, impact, c)
	return hold, nil
end

-- One second of the timer: the live comet's claim or fade, else the next landing.
function Comets.step(now: number)
	local c = live
	if c then
		local block = c.block
		if not block then
			-- falling; the impact is a task.delay (a second late at most if it ever missed)
			if c.hold and now >= c.fallEnds + 1 then
				impact(c)
			end
			return
		end
		-- Ice reserves the crack before resolving the reward. A release
		-- can still fail, and the winner can leave before this tick.
		if block.cracked and block.cometClaimName then
			announce({ state = "claimed", name = block.cometClaimName }, c.zone)
			ended(now)
		elseif Ice.get(block.id) ~= block then
			ended(now) -- removed by something else (QA reset)
		elseif not block.cracked and Ice.expired(block, now) then
			Ice.remove(block)
			announce({ state = "faded" }, c.zone)
			ended(now)
		end
		return
	end
	if now < nextAt then
		return
	end
	local out = Comets.land(nil)
	if not out then
		nextAt = now + CometsConfig.RETRY
	end
end

-- The comet out now (QA and tests): zone, class, rarity, variant, whether it still falls, seconds
-- since the impact; nil when none.
function Comets.current(): { [string]: any }?
	local c = live
	if not c then
		return nil
	end
	local block = c.block
	if not block then
		local hold = c.hold
		return {
			zone = c.zone,
			falling = true,
			cls = if hold then hold.cls else nil,
			rarity = if hold then hold.roll.rarity else nil,
			variant = if hold then hold.roll.va else nil,
		}
	end
	return {
		zone = c.zone,
		id = block.id,
		cls = block.cls,
		rarity = block.roll.rarity,
		variant = block.roll.va,
		age = os.clock() - block.cometLandedAt,
		reserved = block.reservedBy ~= nil,
	}
end

local function onGranted(prize: any)
	if prize.src ~= "comet" then
		return
	end
	local player = prize.owner
	local profile = PlayerData.get(player)
	if profile then
		profile.stats.comets = (tonumber(profile.stats.comets) or 0) + 1
	end
	Analytics.custom(
		player,
		"CometClaimed",
		Rarities.get(prize.roll.rarity).tier,
		{ prize.biome or "", prize.roll.rarity, prize.roll.va or "normal" }
	)
	Titles.check(player, { kind = "comet" })
end

function Comets.start()
	Rewards.onGranted(onGranted)
	nextAt = os.clock() + CometLogic.nextIn(rng)
	QA.register(
		"comet",
		"comet [zoneId] [starfall]: drop a comet now (one at a time); starfall: its pet is Starfall",
		function(zone: any, flag: any): any
			if zone == "starfall" and flag == nil then
				zone, flag = nil, "starfall"
			end
			if zone ~= nil and (type(zone) ~= "string" or not Biomes.byId[zone]) then
				return "zone must be a biome id"
			end
			if flag ~= nil and flag ~= "starfall" then
				return "the second word must be starfall"
			end
			local out, why = Comets.land(zone, { starfall = flag == "starfall" })
			if not out then
				return why
			end
			return Comets.current()
		end
	)
	QA.register(
		"rare",
		"rare open|roll|state <zoneId>: end the zone's rare rests, force its next refill to a Large Legendary, or list its open tiers",
		function(action: any, zone: any): any
			return RareRest.qa(action, zone)
		end
	)
	task.spawn(function()
		while true do
			task.wait(1)
			Comets.step(os.clock())
		end
	end)
end

return Comets
