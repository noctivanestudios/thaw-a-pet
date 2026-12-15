--!strict
-- Rank the crowd periodically, but test the current camera before each world pose.
-- Plane distances include the pet's bounds, with no extra screen-space padding.
local PetVisibility = {}

export type View = {
	cf: CFrame,
	tx: number,
	ty: number,
	nx: number,
	ny: number,
	valid: boolean,
}

function PetVisibility.new(): View
	return { cf = CFrame.identity, tx = 0, ty = 0, nx = 0, ny = 0, valid = false }
end

function PetVisibility.refresh(view: View, cf: CFrame, width: number, height: number, fov: number)
	view.valid = width > 0 and height > 0
	if not view.valid then
		return
	end
	view.cf = cf
	local ty = math.tan(math.rad(fov) * 0.5)
	local tx = ty * width / height
	view.tx, view.ty = tx, ty
	view.nx, view.ny = math.sqrt(1 + tx * tx), math.sqrt(1 + ty * ty)
end

function PetVisibility.test(view: View, center: Vector3, radius: number, limit: number): (boolean, number)
	if not view.valid then
		return false, math.huge
	end
	local p = view.cf:PointToObjectSpace(center)
	local d, z = p.Magnitude, -p.Z
	return d <= limit
		and z >= -radius
		and math.abs(p.X) <= z * view.tx + radius * view.nx
		and math.abs(p.Y) <= z * view.ty + radius * view.ny,
		d
end

return PetVisibility
