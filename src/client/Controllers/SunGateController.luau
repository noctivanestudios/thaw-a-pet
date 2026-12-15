--!strict
-- The Sun Gate in the local player's own view (GAME_SPEC R34, ZON-09). The Sanctuary landmark's 8
-- rays (world/Landmarks, tag SunGateLogic.TAG, attribute SunRay = biome index) are built dim; ray k is
-- drawn lit while the player's Bestiary has every species of biome k discovered, read from the
-- replicated state snapshot's `album` (Logic/SunGateLogic). No remote: other players see their own
-- rays. The rays are repainted only when the lit set changes or a ray streams in.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SunGateLogic = require(Shared.Logic.SunGateLogic)
local ProfileController = require(script.Parent.ProfileController)

local SunGateController = {}
SunGateController.order = 70

local lit: { boolean } = table.create(SunGateLogic.RAYS, false)

local function paint(ray: Instance)
	if not ray:IsA("BasePart") then
		return
	end
	local k = ray:GetAttribute("SunRay")
	local on = type(k) == "number" and lit[k] == true
	ray.Color = if on then SunGateLogic.LIT_COLOR else SunGateLogic.DIM_COLOR
	ray.Material = if on then Enum.Material.Neon else Enum.Material.Foil
end

local function paintAll()
	for _, ray in CollectionService:GetTagged(SunGateLogic.TAG) do
		paint(ray)
	end
end

local function refresh()
	local now = SunGateLogic.lit(ProfileController.state.album)
	local changed = false
	for k = 1, SunGateLogic.RAYS do
		if now[k] ~= lit[k] then
			changed = true
			break
		end
	end
	if changed then
		lit = now
		paintAll()
	end
end

-- Lit rays now (QA, engine checks).
function SunGateController.lit(): { boolean }
	return table.clone(lit)
end

function SunGateController.init()
	CollectionService:GetInstanceAddedSignal(SunGateLogic.TAG):Connect(paint)
	ProfileController.onChanged(function(what)
		if what == "state" then
			refresh()
		end
	end)
end

function SunGateController.start(_snapshot: { [string]: any })
	refresh()
	paintAll()
end

return SunGateController
