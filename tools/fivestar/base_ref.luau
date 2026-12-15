--!nocheck
-- (Lune script, not Roblox code.) Dumps the live base form (★1, normal coat, scale 1) of every species,
-- as PetBuilder builds it from src/shared, so tools/fivestar/build.py can check that the Blender Base
-- scenes the five-star art was drawn on still match the game. With a stars count (5) it dumps that form
-- instead (offline renders of the imported five-star forms). From the repository root:
--
--   lune run tools/fivestar/base_ref.luau <out.json> [id,id,...|all] [stars]

local fs = require("@lune/fs")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")
local env = require("../sim/lune_env")

for _, k in { "Instance", "Enum", "ColorSequence", "ColorSequenceKeypoint", "NumberSequence", "NumberSequenceKeypoint", "NumberRange", "UDim", "UDim2" } do
	env.globals[k] = roblox[k]
end

local out = process.args[1]
assert(out, "usage: lune run tools/fivestar/base_ref.luau <out.json> [ids]")
local wanted = nil
local stars = tonumber(process.args[3] or "")
if process.args[2] and process.args[2] ~= "" and process.args[2] ~= "all" then
	wanted = {}
	for id in string.gmatch(process.args[2], "[^,]+") do
		wanted[id] = true
	end
end

local Shared = env.game:GetService("ReplicatedStorage").Shared
local Pets = env.require(Shared.Config.Pets)
local PetBuilder = env.require(Shared.PetBuilder)

local function v3(v)
	return { v.X, v.Y, v.Z }
end

local species = {}
for _, sp in Pets.list do
	if wanted == nil or wanted[sp.id] then
		local m = PetBuilder.build(sp.id, "normal", { sparkle = false, stars = stars })
		local parts = {}
		for _, p in m:GetChildren() do
			if p:IsA("BasePart") then
				table.insert(parts, {
					name = p.Name,
					shape = p.Shape.Name,
					size = v3(p.Size),
					cframe = { p.CFrame:GetComponents() },
					color = string.upper(p.Color:ToHex()),
					rgb = { p.Color.R, p.Color.G, p.Color.B },
					material = p.Material.Name,
					transparency = p.Transparency,
					reflectance = p.Reflectance,
					castShadow = p.CastShadow,
					rig = p:GetAttribute("Rig"),
					oneSided = p:GetAttribute("OneSided"),
					detached = p:GetAttribute("Detached"),
				})
			end
		end
		local attrs = {}
		for k, v in m:GetAttributes() do
			attrs[k] = if typeof(v) == "Vector3" then v3(v) else v
		end
		table.insert(species, {
			id = sp.id,
			rarity = sp.rarity,
			plan = sp.plan,
			scale = PetBuilder.speciesScale(sp.id),
			palette = sp.c,
			attributes = attrs,
			parts = parts,
		})
		m:Destroy()
	end
end
fs.writeFile(out, serde.encode("json", { species = species }, false))
print(`[fivestar] base reference: {#species} species -> {out}`)
