--!strict
-- The secret catalogue (GAME_SPEC R28, §3 Achievements, secrets and style; spec rev 111; content in
-- the spoiler section of design/ACHIEVEMENTS.md). SERVER ONLY: it never replicates; the client sees a
-- secret only once found (its name and reward in the achievements view) and otherwise nothing but its
-- place in the list (Logic/AchievementLogic.view).
--
-- ACH-01 owns the ids, names, rewards and chain lengths (the done marks, sanitize, rewards and the
-- view need them). SEC-01 adds `Catalogue.places`: per secret one step (a chain: one per step, in
-- order) with its zone (nil = the hub), trigger (Logic/SecretLogic: place with a radius, prompt with
-- its verb and hold, dig) and condition; SEC-02 builds the props and writes each step's anchor to
-- ServerStorage (world/Secrets). `built` is true for every secret whose prop and trigger exist (all 14
-- since SEC-01 and SEC-02; 12 since owner 2026-12-09 removed the Forge's lava fall, "remove this thing
-- from the game entirely", and the Birch hollow log, "You call it a secret. It stood in literally the most
-- visible place in the zone": `sec.lavaFall` and `sec.hollowLog` have no prop, world/Secrets.UNHOSTED);
-- Config/Achievements MECHANICS.secrets and Config/Titles LIVE.secrets are on with them. A secret that is
-- not built is not listed and cannot be found. Ids are saved: never rename or reuse one (a player who found
-- one of the two keeps it and it still counts towards the secrets found). Their beam looks (Smoke Quartz,
-- Fern) went with them (owner 2026-12-09): an unbuilt secret may have no reward (`reward = nil`).

local Achievements = require(game:GetService("ReplicatedStorage").Shared.Config.Achievements)
local Style = require(game:GetService("ReplicatedStorage").Shared.Config.Style)
local Titles = require(game:GetService("ReplicatedStorage").Shared.Config.Titles)
local SecretLogic = require(game:GetService("ReplicatedStorage").Shared.Logic.SecretLogic)

export type Secret = {
	id: string, -- "sec." + a name (Logic/TitleLogic counts "sec." ids as secrets found)
	name: string,
	reward: Achievements.Reward?, -- a beam look, a decor item or a title (nil: an unbuilt secret's, removed)
	steps: number?, -- a chain: ordered steps saved in achievements.steps until found
	built: boolean, -- its prop and trigger exist (SEC-01, SEC-02)
}

local Catalogue = {}

local function beam(id: string): Achievements.Reward
	return { kind = "beam", id = id }
end
local function decor(id: string): Achievements.Reward
	return { kind = "decor", id = id }
end
local function title(id: string): Achievements.Reward
	return { kind = "title", id = id }
end
-- places (design/ACHIEVEMENTS.md spoiler section): zone nil = the hub
local function place(zone: string?, radius: number, cond: string?): SecretLogic.Step
	return { zone = zone, trigger = { kind = "place", radius = radius }, cond = cond }
end
local function prompt(zone: string?, verb: string, hold: number, cond: string?): SecretLogic.Step
	return { zone = zone, trigger = { kind = "prompt", verb = verb, hold = hold }, cond = cond }
end
local function dig(zone: string): SecretLogic.Step
	return { zone = zone, trigger = { kind = "dig" } }
end

-- In list order (the Secrets segment's "?" tiles keep this order).
Catalogue.list = {
	{ id = "sec.snowFriend", name = "Snow Friend", reward = decor("snowFriend"), built = true },
	{ id = "sec.wishingWell", name = "Wishing Well", reward = beam("wishwater"), built = true },
	{ id = "sec.hollowLog", name = "Hollow Log", reward = nil, built = false },
	{ id = "sec.lunchbox", name = "Miner's Lunchbox", reward = beam("oreGlint"), built = true },
	{ id = "sec.topTerrace", name = "Top Terrace", reward = beam("highNoon"), built = true },
	{ id = "sec.tideBell", name = "Tide Bell", reward = decor("tideBell"), built = true },
	{ id = "sec.owlHollow", name = "Owl's Hollow", reward = beam("nightSky"), built = true },
	{ id = "sec.lavaFall", name = "Behind the Lava Fall", reward = nil, built = false },
	{ id = "sec.toad", name = "Sleeping Toad", reward = decor("toadStatue"), built = true },
	{ id = "sec.echoCave", name = "Echo Cave", reward = beam("glowworm"), built = true },
	{ id = "sec.lostSled", name = "Lost Sled", reward = beam("glacier"), built = true },
	{ id = "sec.shrineBell", name = "Hidden Shrine", reward = beam("lotus"), built = true },
	{ id = "sec.lanternPath", name = "Lantern Path", reward = title("lanternKeeper"), steps = 4, built = true },
	{ id = "sec.starStones", name = "Star Stones", reward = title("starReader"), steps = 3, built = true },
} :: { Secret }

-- Where and how each is found (SEC-01): one place, or a chain's steps in order (#places == steps).
-- Kept beside the list so `Secret` stays the shape the achievements code reads.
Catalogue.places = {
	["sec.snowFriend"] = { place(nil, 6, "blizzard") },
	["sec.wishingWell"] = { prompt(nil, "Warm", 1.5) },
	["sec.hollowLog"] = { place("birch", 2.5) },
	["sec.lunchbox"] = { dig("amber") },
	["sec.topTerrace"] = { place("amber", 4) },
	["sec.tideBell"] = { prompt("coral", "Ring", 0) },
	["sec.owlHollow"] = { place("pine", 3, "night") },
	["sec.lavaFall"] = { place("forge", 3) },
	["sec.toad"] = { prompt("grotto", "Warm", 1.5, "night") },
	["sec.echoCave"] = { place("grotto", 3) },
	["sec.lostSled"] = { place("polar", 5, "snowfall") },
	["sec.shrineBell"] = { prompt("sanctum", "Ring", 0) },
	-- Birch by the pond, Coral by a tide pool, Grotto at the vault door, Sanctuary on the lowest terrace
	["sec.lanternPath"] = {
		prompt("birch", "Warm", 1),
		prompt("coral", "Warm", 1),
		prompt("grotto", "Warm", 1),
		prompt("sanctum", "Warm", 1),
	},
	-- the hub's Heat Tower green and a Pine cliff top at night, beside the Polar telescope dome on an
	-- Aurora Night
	["sec.starStones"] = { place(nil, 2.5, "night"), place("pine", 2.5, "night"), place("polar", 2.5, "aurora") },
} :: { [string]: { SecretLogic.Step } }

Catalogue.byId = {} :: { [string]: Secret }
-- title id -> the secret it rewards (Lantern Keeper, Star Reader)
Catalogue.byTitle = {} :: { [string]: Secret }

for _, s in Catalogue.list do
	assert(Catalogue.byId[s.id] == nil, `Secrets: duplicate id {s.id}`)
	assert(string.sub(s.id, 1, 4) == "sec.", `Secrets: {s.id} must start with "sec."`)
	assert(#s.id <= Achievements.MAX_ID and Achievements.byId[s.id] == nil, `Secrets: {s.id} id`)
	assert(s.steps == nil or (s.steps >= 2 and s.steps == math.floor(s.steps)), `Secrets: {s.id} steps`)
	local where = Catalogue.places[s.id]
	assert(where ~= nil and #where == (s.steps or 1), `Secrets: {s.id} places`)
	for _, step in where do
		assert(SecretLogic.KINDS[step.trigger.kind], `Secrets: {s.id} trigger`)
		assert(step.cond == nil or SecretLogic.CONDITIONS[step.cond], `Secrets: {s.id} condition`)
		assert(step.trigger.kind ~= "place" or (step.trigger.radius or 0) > 0, `Secrets: {s.id} radius`)
		assert(step.trigger.kind ~= "prompt" or step.trigger.verb ~= nil, `Secrets: {s.id} verb`)
	end
	local r = s.reward
	if r == nil then
		-- (owner 2026-12-09: the lava fall's and the hollow log's beams were removed with their places)
		assert(not s.built, `Secrets: {s.id} reward`)
	elseif r.kind == "beam" then
		assert(r.id ~= nil and Style.lookById[r.id] ~= nil, `Secrets: {s.id} look`)
	elseif r.kind == "decor" then
		assert(r.id ~= nil and Style.itemById[r.id] ~= nil, `Secrets: {s.id} item`)
	else
		assert(r.kind == "title" and r.id ~= nil and Titles.byId[r.id] ~= nil, `Secrets: {s.id} reward`)
		local t = Titles.byId[r.id]
		-- the title's rule is this secret found (Config/Titles rule kind "secret")
		assert(t.rule.kind == "secret" and t.rule.key == s.id, `Secrets: {s.id} title rule`)
		assert(Achievements.byTitle[r.id] == nil and Catalogue.byTitle[r.id] == nil, `Secrets: {s.id} title twice`)
		Catalogue.byTitle[r.id] = s
	end
	Catalogue.byId[s.id] = s
end

return Catalogue
