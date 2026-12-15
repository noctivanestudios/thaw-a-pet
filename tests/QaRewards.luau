--!strict
-- Isolate a reward-granting Studio test from later tests in the same session.
-- markQA protects the original save at disconnect, not the in-memory profile.
-- Keep purchases, trading state, settings and the QA backup outside this scope.
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local QaTarget = require(script.Parent.QaTarget) :: any

local fields = {
	"pets",
	"exhibit",
	"followers",
	"stats",
	"ftue",
	"coins",
	"collector",
	"album",
	"speciesRecords",
	"milestones",
	"bestiaryLevel",
	"titles",
	"achievements",
	"boosts",
	"earnedItems",
	"earnedStats",
	"huddles",
	"style",
	"areas",
}

local function begin(player: Player): () -> ()
	-- A co-thaw grant can reach every explicitly requested participant.
	-- participants() resolves the allowlist again and fails closed on stale IDs.
	assert(RunService:IsStudio() and RunService:IsServer(), "Studio server only")
	assert(table.find(QaTarget.participants(), player), "QA participant only")
	local server = ServerScriptService:WaitForChild("Server")
	local data = require(server.Data.PlayerData) :: any
	local systems = server.Systems
	local exhibit = require(systems.Exhibit) :: any
	local sync = require(systems.Sync) :: any
	local achievements = require(systems.Achievements) :: any
	local bonuses = require(systems.Bonuses) :: any
	local perks = require(systems.Perks) :: any
	local profile = assert(data.get(player), "QA profile required")
	data.markQA(player)
	local saved: { [string]: any } = {}
	for _, key in fields do
		saved[key] = data.deepCopy(profile[key])
	end
	local warmth = perks.coreWarmthUntil(player)
	local stamps = player:GetAttributes()
	achievements.fixtureForQA(player, true)
	bonuses.quietForQA(player, true)
	return function()
		-- Let deferred discoveries and achievement checks settle before rollback.
		task.wait()
		if data.get(player) ~= profile then
			return
		end
		for _, key in fields do
			if key == "exhibit" then
				-- The pen holds the slot table by reference.
				table.clear(profile.exhibit)
				for slot, id in saved.exhibit do
					profile.exhibit[slot] = id
				end
			else
				profile[key] = saved[key]
			end
		end
		for name in player:GetAttributes() do
			if string.sub(name, 1, 6) == "FtueT_" then
				player:SetAttribute(name, stamps[name])
			end
		end
		if perks.coreWarmthUntil(player) ~= warmth then
			perks.setCoreWarmth(player, warmth)
		end
		bonuses.quietForQA(player, false)
		achievements.fixtureForQA(player, false)
		exhibit.refresh(player)
		bonuses.recompute(player)
		-- A profile snapshot alone cannot undo a PetsSync add delta.
		sync.petsFull(player)
		sync.markDirty(player)
	end
end

return { begin = begin }
