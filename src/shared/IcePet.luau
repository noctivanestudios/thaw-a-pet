--!strict
-- The pet inside an ice block (GAME_SPEC R2, §4 Ice client): the species' own PetBuilder model as a
-- dark silhouette in the variant's ice tint, with the variant sparkle (Logic/PetLook "ice",
-- Shared/PetDisplay), at its class size (PetLogic.iceScale), standing side-on in the block (Logic/IceLodLogic.face).
--
-- Spec rev 127 (owner 2026-12-06: "І коли здалеку я підбігав до криги, то силует пета в ній
-- змінився", when I ran up to the ice from far away, the pet's silhouette in it changed): this is the
-- only shape a block's pet has. It takes no camera or distance, so the pet is the same model at every
-- distance (rev 48 drew a generic body-plan Shared/Silhouette beyond 90 studs and swapped this one in
-- on approach). IceController draws every block's pet with it; tests/IceSilhouette.spec checks it.

local IceLogic = require(script.Parent.Logic.IceLogic)
local IceLodLogic = require(script.Parent.Logic.IceLodLogic)
local PetLook = require(script.Parent.Logic.PetLook)
local PetDisplay = require(script.Parent.PetDisplay)

local IcePet = {}

-- What a block carries about its pet: its attributes Species, Size and Variant as replicated
-- (PetLook.describe falls back to size 1 and the normal look for a missing or bad value).
export type Prize = { sp: string, sz: any, va: any }

-- The pet of a block at `block` (its CFrame) of `size`, named "Pet", not parented, and its part count
-- (PetBuilder's PartCount); nil for an unknown species.
function IcePet.build(block: CFrame, size: Vector3, prize: Prize): (Model?, number)
	local look = PetLook.describe({ sp = prize.sp, sz = prize.sz, va = prize.va, stars = 1 }, "ice")
	if not look then
		return nil, 0
	end
	-- (a moth hangs mid-block, IceLogic.MIDAIR)
	local face = IceLodLogic.face(block, size, IceLogic.petLift(prize.sp, prize.sz, size))
	local pet = PetDisplay.model(look, { cframe = face, name = "Pet", castShadow = false })
	return pet, tonumber(pet:GetAttribute("PartCount")) or IceLodLogic.FULL_ESTIMATE
end

return IcePet
