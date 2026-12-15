--!strict
-- Seam mechanics' server events (build round 2026-12-05, Seams agent): the Field Note flags and events
-- of ZON-05 shell blocks (R29) and ZON-09 rite seams and the Sun Gate (R34). The thaw rules live in
-- Logic/IceLogic (rollShell, stages, isRite), Logic/TraceLogic (setLit, unlitOnly) and Systems/Ice;
-- this module only feeds Systems/Achievements (rev 111; Systems/Notes before). No remote.
--
-- * catch flags (Achievements.catchFlags): `shell` for a prize rolled as a shell block (roll.sh, fixed for the
--   prize; a re-frozen block's roll has none), `rite` for a prize from a rite block (IceLogic.isRite on
--   the block's zone and class).
-- * ray: after a grant without paid provenance (record.bd, as Systems/Titles), while the player's
--   "Light a Sun Gate ray" note is not done and at least one ray is lit for them (Logic/SunGateLogic:
--   a biome's Bestiary complete), Achievements.record{ kind = "ray" }. It counts only once the
--   Sanctuary is unlocked, so a player who completed a biome before then gets it on their next grant.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Biomes = require(ReplicatedStorage.Shared.Config.Biomes)
local IceClasses = require(ReplicatedStorage.Shared.Config.IceClasses)
local IceLogic = require(ReplicatedStorage.Shared.Logic.IceLogic)
local AchievementLogic = require(ReplicatedStorage.Shared.Logic.AchievementLogic)
local SunGateLogic = require(ReplicatedStorage.Shared.Logic.SunGateLogic)
local ZoneLogic = require(ReplicatedStorage.Shared.Logic.ZoneLogic)
local PlayerData = require(script.Parent.Parent.Data.PlayerData)
local Achievements = require(script.Parent.Achievements)
local Pets = require(script.Parent.Pets)
local Rewards = require(script.Parent.Rewards)
local Ice = require(script.Parent.Ice)
local QA = require(script.Parent.QA)

local Seams = {}

Seams.RAY_NOTE = "sanctum.ray"

-- The Field Note flags of a granted prize.
function Seams.flags(prize: Rewards.Prize): { [string]: boolean }?
	local roll = prize.roll
	local shell: boolean = type(roll) == "table" and roll.sh == true
	local rite: boolean = type(roll) == "table" and IceLogic.isRite(prize.biome, roll.cls)
	if not shell and not rite then
		return nil
	end
	local out: { [string]: boolean } = { shell = shell, rite = rite }
	return out
end

-- Sends the "ray" note event when the player has a lit ray and the note is not done. Returns the note
-- ids it completed.
function Seams.checkRay(player: Player): { string }
	local profile = PlayerData.get(player)
	if not profile or AchievementLogic.isDone(profile, Seams.RAY_NOTE) then
		return {}
	end
	if SunGateLogic.count(profile.album) < 1 then
		return {}
	end
	return Achievements.record(player, { kind = "ray", zone = "sanctum" })
end

-- QA (Studio + allowlist): a shell block of class `classId` (default medium) 7 studs in front of the
-- player, in the zone they stand in (Coral rolls them; elsewhere the block is a shell all the same, for
-- the look). A rite block needs no command: QA thawBlock(userId, "large") in the Sanctuary is one.
local function shellBlock(userId: unknown, classId: unknown): string?
	if type(userId) ~= "number" then
		return nil
	end
	local p = Players:GetPlayerByUserId(userId)
	local root = p and p.Character and p.Character:FindFirstChild("HumanoidRootPart")
	if not p or not QA.allowed(true, p.UserId) or not root or not root:IsA("BasePart") then
		return nil
	end
	local cls = if type(classId) == "string" and IceClasses.byId[classId] then classId else "medium"
	local zone = ZoneLogic.areaAt(root.Position)
	local biome = if zone and Biomes.byId[zone] then zone else "coral"
	local roll = IceLogic.rollClass(biome, cls, Random.new(), os.time())
	roll.sh = true
	local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	look = if look.Magnitude > 1e-3 then look.Unit else Vector3.new(0, 0, -1)
	local floor = root.Position + look * 7 - Vector3.new(0, 3, 0)
	local cf = CFrame.lookAt(floor, Vector3.new(root.Position.X, floor.Y, root.Position.Z))
	PlayerData.markQA(p)
	local block = Ice.spawnBlock(biome, "qa", roll, cf, `qa{p.UserId}#shell{os.clock()}`, p)
	return block and block.id
end

function Seams.start()
	table.insert(Achievements.catchFlags, Seams.flags)
	Pets.onGranted(function(player, record)
		if type(record) == "table" and record.bd ~= true then
			Seams.checkRay(player)
		end
	end)
	QA.register(
		"shellBlock",
		"shellBlock(userId, classId?) a ZON-05 shell block (default medium) in front of the player; returns its id",
		shellBlock
	)
end

return Seams
