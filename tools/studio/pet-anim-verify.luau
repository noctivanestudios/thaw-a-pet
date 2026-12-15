--!strict
-- ANM-01 engine check for the pivot fix (2026-12-04: every animated pet collapsed onto its pivot's
-- vertical axis in Studio; cause and fix: Logic/PetAnim "Model pivot", docs/LESSONS.md). Paste into
-- Studio MCP execute_luau on the CLIENT during Play, after Rojo has synced the fix.
--
-- PetAnimController.ENABLED stays false in source and start() reads it once at client start, so turn
-- the animation on for one Play session with the Studio-only switch (ignored outside Studio):
--   1. Edit:   execute_luau  workspace:SetAttribute("PetAnimTest", true)
--   2. Start Play. Walk for a few seconds so the followers draw, then stand still.
--   3. Client: run this script (it waits up to 10 s for the controller's PetAnimQA hook).
--   4. Stop.  Edit: execute_luau  workspace:SetAttribute("PetAnimTest", nil)   (never save it set)
--
-- For every pet the controller animates (attribute PetAnim = true) under Workspace.Followers,
-- Exhibits and Runners, the same measures as tests/PetAnim.spec "ANM-01 engine pivot":
--   shape  each part's offset in GetPivot() space against the same part of a fresh PetBuilder copy
--          of the species (scaled to the pet's Height attribute and Model:GetScale()): the posed
--          max |X| and max |Z| over the parts against the built ones (the collapse made them 0); the
--          worst part offset error after taking out the body's own move (hops, hover), as a share of
--          the pet's largest extent; the body's move
--   pivot  GetPivot() every frame for SAMPLE seconds: the worst orthonormality error of its rotation
--          (axis lengths off 1, axes off perpendicular; the collapse grew it every frame) and how far
--          it moved from the first sample (exhibit pets never move; followers only while you stand)
-- PASS per pet: spread >= SPREAD_MIN on both axes, offset error <= MOTION_MAX, body move <= LIFT_MAX
-- + 0.1 x height, rotation error <= ORTHO_MAX, and for exhibit pets sideways drift <= DRIFT_MAX studs.
assert(game.PlaceId == 91425961797923, "wrong place")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local SAMPLE = 5 -- seconds of GetPivot samples
local SPREAD_MIN = 0.5 -- as tests/PetAnim.spec (offline worst 0.66)
local MOTION_MAX = 0.5 -- as tests/PetAnim.spec (offline worst 0.33)
local LIFT_MAX = 1.6 -- PetAnim.LIFT_MAX (R28)
local ORTHO_MAX = 1e-4
local DRIFT_MAX = 1e-3

assert(RunService:IsClient() and RunService:IsRunning(), "run on the Client during Play")
local scripts = Players.LocalPlayer:WaitForChild("PlayerScripts")
local qa = scripts:WaitForChild("PetAnimQA", 10) :: BindableFunction?
if not qa then
	return "PetAnimQA missing: the controller did not start. Set the Workspace attribute PetAnimTest = true in Edit, then Play."
end

local PetBuilder = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("PetBuilder")) :: any

local function animated(): { Model }
	local out = {}
	for _, name in { "Followers", "Exhibits", "Runners" } do
		local folder = Workspace:FindFirstChild(name)
		if folder then
			for _, inst in folder:GetDescendants() do
				if inst:IsA("Model") and inst:GetAttribute("PetAnim") == true then
					table.insert(out, inst)
				end
			end
		end
	end
	return out
end

local function num(model: Model, name: string): number
	local v = model:GetAttribute(name)
	return if type(v) == "number" then v else 0
end

-- The built offsets of a species at the pet's size (part name -> pivot-space position).
local refs: { [string]: { h: number, at: { [string]: Vector3 } } } = {}
local function builtOf(model: Model): { [string]: Vector3 }?
	local sp = model:GetAttribute("Species")
	local h = num(model, "Height")
	if type(sp) ~= "string" or h <= 0 then
		return nil
	end
	local ref = refs[sp]
	if not ref then
		local m = PetBuilder.build(sp, "normal", {}) :: Model
		local body = m.PrimaryPart :: BasePart
		local pivot = body.CFrame * body.PivotOffset
		local at: { [string]: Vector3 } = {}
		for _, child in m:GetChildren() do
			if child:IsA("BasePart") then
				at[child.Name] = pivot:PointToObjectSpace(child.Position)
			end
		end
		ref = { h = math.max(num(m, "Height"), 1e-3), at = at }
		m:Destroy()
		refs[sp] = ref
	end
	local k = h / ref.h * model:GetScale()
	local scaled: { [string]: Vector3 } = {}
	for name, p in ref.at do
		scaled[name] = p * k
	end
	return scaled
end

local function orthoError(cf: CFrame): number
	local x, y, z = cf.RightVector, cf.UpVector, cf.LookVector
	return math.max(
		math.abs(x.Magnitude - 1),
		math.abs(y.Magnitude - 1),
		math.abs(z.Magnitude - 1),
		math.abs(x:Dot(y)),
		math.abs(y:Dot(z)),
		math.abs(z:Dot(x))
	)
end

local pets = animated()
if #pets == 0 then
	return "no animated pets yet (attribute PetAnim): walk until the followers draw, then run again"
end

-- GetPivot samples over SAMPLE seconds
local first: { [Model]: CFrame } = {}
local drift: { [Model]: number } = {}
local ortho: { [Model]: number } = {}
for _, m in pets do
	first[m] = m:GetPivot()
	drift[m] = 0
	ortho[m] = orthoError(first[m])
end
local t0 = os.clock()
local frames = 0
while os.clock() - t0 < SAMPLE do
	RunService.RenderStepped:Wait()
	frames += 1
	for _, m in pets do
		if m.Parent then
			local p = m:GetPivot()
			-- sideways only: an exhibit pet's idle bob moves the pivot up and down by design (gate 12: Y range 0.200,
			-- X and Z 0.000)
			local d = p.Position - first[m].Position
			drift[m] = math.max(drift[m], Vector3.new(d.X, 0, d.Z).Magnitude)
			ortho[m] = math.max(ortho[m], orthoError(p))
		end
	end
end

local budget = (qa :: BindableFunction):Invoke("budget")
local lines =
	{ `pets {#pets}, {frames} frames in {SAMPLE} s, PetAnim median {budget.medianMs} ms, p95 {budget.p95Ms} ms` }
local failed = 0
for _, m in pets do
	if not m.Parent then
		continue
	end
	local built = builtOf(m)
	local pivot = m:GetPivot()
	local k = m:GetScale()
	local height = num(m, "Height") * k
	local size = math.max(height, num(m, "Width") * k, num(m, "Length") * k)
	local body = m.PrimaryPart
	local moved = Vector3.zero
	if built and body and built[body.Name] then
		moved = pivot:PointToObjectSpace(body.Position) - built[body.Name]
	end
	local px, pz, bx, bz, worst = 0, 0, 0, 0, 0
	if built then
		for _, child in m:GetChildren() do
			local want = if child:IsA("BasePart") then built[child.Name] else nil
			if want then
				local at = pivot:PointToObjectSpace((child :: BasePart).Position)
				px, pz = math.max(px, math.abs(at.X)), math.max(pz, math.abs(at.Z))
				bx, bz = math.max(bx, math.abs(want.X)), math.max(bz, math.abs(want.Z))
				worst = math.max(worst, (at - moved - want).Magnitude)
			end
		end
	end
	local exhibit = m:FindFirstAncestor("Exhibits") ~= nil
	local spread = math.min(if bx > 0.01 then px / bx else 1, if bz > 0.01 then pz / bz else 1)
	local err = if size > 0 then worst / size else math.huge
	local ok = built ~= nil
		and spread >= SPREAD_MIN
		and err <= MOTION_MAX
		and moved.Magnitude <= LIFT_MAX + 0.1 * height
		and ortho[m] <= ORTHO_MAX
		and (not exhibit or drift[m] <= DRIFT_MAX)
	if not ok then
		failed += 1
	end
	table.insert(
		lines,
		string.format(
			"%s %s/%s (%s): |X| %.3f of %.3f, |Z| %.3f of %.3f, part err %.3f of size, body moved %.3f, ortho %.1e, drift %.4f",
			if ok then "PASS" else "FAIL",
			(m.Parent :: Instance).Name,
			m.Name,
			tostring(m:GetAttribute("Species")),
			px,
			bx,
			pz,
			bz,
			err,
			moved.Magnitude,
			ortho[m],
			drift[m]
		)
	)
end
table.insert(lines, 2, `{failed} of {#pets} failed`)
return table.concat(lines, "\n")
