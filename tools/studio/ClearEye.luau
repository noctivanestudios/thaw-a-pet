--!strict
-- Clear camera eyes for the tools/studio views scripts (Studio review 2 2026-12-09: fixed cameras sat
-- inside geometry in Studio's layout, P04 `grotto.spring:source` in the crystal cluster and P14
-- `forge.drift:eye` in an ice case, because Studio's Random lays the world out differently from the
-- offline build). Every views script names its views as an eye, a target and (optionally) the instance it
-- looks at; `ClearEye.run` keeps a view's eye when the eye is in the open and sees the target, and
-- otherwise searches outward from the target, round it and up, for the nearest clear eye.
--
-- Synced by Rojo to ServerStorage.StudioTools.ClearEye (default.project.json). A views script loads a
-- fresh copy (Edit-mode require caches modules):
--
--   local ClearEye = (require :: any)(game:GetService("ServerStorage").StudioTools.ClearEye:Clone())
--
-- Read-only apart from the camera (`run` with a view name sets it). Edit datamodel, no characters.

local Workspace = game:GetService("Workspace")

local ClearEye = {}

-- A view: the camera's eye and the point it looks at; `accept` is what it looks at (a part or model:
-- a sight line may pass through it); `fixed` keeps the eye as given (an eye placed inside on purpose, a
-- hideout's standing head).
export type View = { eye: Vector3, target: Vector3, accept: Instance?, fixed: boolean? }

ClearEye.SEE_THROUGH = 0.6 -- parts at least this transparent do not block a view
ClearEye.MARGIN = 1.2 -- studs an eye keeps in front of the first surface behind it
ClearEye.NEAR = 0.6 -- studs round an eye kept free of other parts' boxes (the camera's near plane)
ClearEye.REACH = 1 -- a sight line that stops this close to the target counts as reaching it
ClearEye.MIN_SHARE = 0.4 -- a searched eye stays at least this share of the view's distance from the target
-- the search: yaw steps round the target (degrees, nearest first), then pitch steps (degrees up)
ClearEye.YAW = { 0, 20, -20, 40, -40, 60, -60, 90, -90, 120, -120, 150, -150, 180 }
ClearEye.PITCH = { 0, 12, 25, 40, -8, 55 }

local function blocks(p: Instance): boolean
	return not p:IsA("BasePart") or (p :: BasePart).Transparency < ClearEye.SEE_THROUGH
end

-- The first blocking hit from `from` along `dir` (its length is the distance), skipping see-through parts
-- and `accept`.
local function cast(from: Vector3, dir: Vector3, accept: Instance?): RaycastResult?
	local skip: { Instance } = {}
	if accept then
		table.insert(skip, accept)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	for _ = 1, 24 do
		params.FilterDescendantsInstances = skip
		local hit = Workspace:Raycast(from, dir, params)
		if not hit then
			return nil
		end
		if blocks(hit.Instance) then
			return hit
		end
		table.insert(skip, hit.Instance)
	end
	return nil
end

-- Whether `eye` sees `target`: no blocking part between them either way (a ray from inside a part does
-- not meet that part, so the eye inside a part shows in the cast from the target and the target inside one
-- in the cast from the eye), and (`roomy`) no blocking part's box within NEAR of the eye.
local function sees(eye: Vector3, target: Vector3, accept: Instance?, roomy: boolean): boolean
	local d = target - eye
	local len = d.Magnitude
	if len < 1e-3 then
		return false
	end
	local out = cast(eye, d, accept)
	if out and (out.Position - eye).Magnitude < len - ClearEye.REACH then
		return false
	end
	local back = cast(target, -d, accept)
	if back and (back.Position - target).Magnitude < len - 0.05 then
		return false
	end
	if roomy then
		for _, p in Workspace:GetPartBoundsInRadius(eye, ClearEye.NEAR) do
			if blocks(p) then
				return false
			end
		end
	end
	return true
end

-- A clear eye for `view`: its own when it sees the target with room round it; else the first eye of the
-- search (yaw round the target nearest first, then pitch up) at the view's distance, pulled in to MARGIN
-- in front of the first surface behind it, that sees the target (first pass with room round it, second
-- without); else its own. Returns the eye and how it was found: "kept", "moved" or "blocked".
function ClearEye.pick(view: View): (Vector3, string)
	local eye, target, accept = view.eye, view.target, view.accept
	if view.fixed or sees(eye, target, accept, true) then
		return eye, "kept"
	end
	local offset = eye - target
	local dist = offset.Magnitude
	if dist < 1e-3 then
		return eye, "blocked"
	end
	local yaw0 = math.atan2(offset.X, offset.Z)
	local pitch0 = math.asin(math.clamp(offset.Y / dist, -1, 1))
	local least = dist * ClearEye.MIN_SHARE
	for _, roomy in { true, false } do
		for _, dp in ClearEye.PITCH do
			local pitch = math.clamp(pitch0 + math.rad(dp), math.rad(-15), math.rad(80))
			for _, dy in ClearEye.YAW do
				local yaw = yaw0 + math.rad(dy)
				local dir =
					Vector3.new(math.cos(pitch) * math.sin(yaw), math.sin(pitch), math.cos(pitch) * math.cos(yaw))
				local reach = dist
				local hit = cast(target, dir * dist, accept)
				if hit then
					reach = (hit.Position - target).Magnitude - ClearEye.MARGIN
				end
				if reach >= least then
					local e = target + dir * reach
					if sees(e, target, accept, roomy) then
						return e, "moved"
					end
				end
			end
		end
	end
	return eye, "blocked"
end

-- The views script's tail: `name` "" lists every view (its eye after the pick, the look direction and
-- how the eye was found; `header` first) and changes nothing; a view's name sets the camera to it.
function ClearEye.run(views: { [string]: View }, name: string, header: string?): string
	if name == "" then
		local names = {}
		for n in views do
			table.insert(names, n)
		end
		table.sort(names)
		local lines = if header and header ~= "" then { header } else {}
		for _, n in names do
			local v = views[n]
			local eye, how = ClearEye.pick(v)
			local l = (v.target - eye).Unit
			table.insert(
				lines,
				string.format(
					"%-24s at (%.1f, %.1f, %.1f) look (%.2f, %.2f, %.2f) %s",
					n,
					eye.X,
					eye.Y,
					eye.Z,
					l.X,
					l.Y,
					l.Z,
					how
				)
			)
		end
		return table.concat(lines, "\n")
	end
	local v = views[name]
	assert(v, `unknown view {name}`)
	local eye, how = ClearEye.pick(v)
	local cf = CFrame.lookAt(eye, v.target)
	local camera = Workspace.CurrentCamera
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = cf
	camera.Focus = CFrame.new(v.target)
	local moved = (eye - v.eye).Magnitude
	return string.format(
		"camera set to %s (eye %s%s)",
		name,
		how,
		if moved > 0.01 then string.format(", %.1f studs off the fixed one", moved) else ""
	)
end

-- A view from a frame: the eye and the target at `eyeAt` and `lookAt` in `from`.
function ClearEye.inFrame(from: CFrame, eyeAt: Vector3, lookAt: Vector3, accept: Instance?): View
	return { eye = (from * CFrame.new(eyeAt)).Position, target = (from * CFrame.new(lookAt)).Position, accept = accept }
end

-- A view `offset` (world axes) from `x`'s centre (a part's position, a model's box centre), raised by `lift`,
-- looking at it; nil without `x`.
function ClearEye.around(x: Instance?, offset: Vector3, lift: number?): View?
	if not x then
		return nil
	end
	local c = if x:IsA("BasePart") then x.Position else (x :: Model):GetBoundingBox().Position
	c += Vector3.new(0, lift or 0, 0)
	return { eye = c + offset, target = c, accept = x }
end

return ClearEye
