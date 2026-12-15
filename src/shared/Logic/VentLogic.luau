--!strict
-- Forge warm vents (GAME_SPEC R30, rev 39; ZON-06 "Forge warm vents" since spec rev 106). Pure: no
-- Instances, no services. The world builder tags the vent props `WarmVent` (world/Vents); the server
-- (Systems/Vents) judges each block once at placement: a block whose centre is within RADIUS studs
-- (horizontal) of a vent of its own zone is warm and thaws x MULT (Config/Modifiers `warmVent`, inside
-- the R14 x40 cap). Vents never change the overheat meter, a capacity or the R45 band, and are never
-- sold. Numbers: EconomyData `vents` (moved from the retired `overdrive` block, OVH-02).

local EconomyData = require(script.Parent.Parent.Config.EconomyData) :: any

local VentLogic = {}

VentLogic.TAG = "WarmVent"
VentLogic.RADIUS = EconomyData.vents.radius :: number
VentLogic.MULT = EconomyData.vents.mult :: number

-- Whether a block centred at `pos` is warm: within RADIUS studs (horizontal) of any vent centre.
function VentLogic.warmAt(pos: Vector3, vents: { Vector3 }): boolean
	local r2 = VentLogic.RADIUS * VentLogic.RADIUS
	for _, v in vents do
		local dx, dz = pos.X - v.X, pos.Z - v.Z
		if dx * dx + dz * dz <= r2 then
			return true
		end
	end
	return false
end

return VentLogic
