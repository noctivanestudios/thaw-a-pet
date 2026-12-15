--!nocheck
-- Lune. Exercise the real client's strip writes without a renderer or sound.
-- Run from the game root with lune run tools/sim/thaw_glaze.luau.
local env = require("./lune_env")
local rb = require("@lune/roblox")
local V, CF, Material = rb.Vector3, rb.CFrame, rb.Enum.Material
local glaze = env.require({ _file = "src/client/Effects/ThawGlaze.luau" })
local stroke = env.require(env.game:GetService("ReplicatedStorage").Shared.Logic.ThawStroke)

local function piece(normal, along)
	local frame = CF.fromMatrix(V.zero, along:Cross(normal), normal)
	return {
		round = false,
		rim = { CFrame = frame, Size = V.new(0.22, 0.03, 0.5) },
		core = { CFrame = frame + normal * (glaze.OUT_CORE - glaze.OUT_RIM), Size = V.new(0.11, 0.02, 0.5) },
	}
end

local trail, cuts = {}, {}
for _, n in { V.xAxis, -V.xAxis, V.zAxis, -V.zAxis } do
	local disc = CF.fromMatrix(V.zero, n, V.yAxis)
	local joint = {
		round = true,
		rim = { CFrame = disc, Size = V.new(0.04, 0.22, 0.22) },
		core = { CFrame = disc + n * (glaze.OUT_CORE - glaze.OUT_RIM), Size = V.new(0.02, 0.11, 0.11) },
	}
	for j = 1, 8 do
		local a = j * math.pi / 4
		local along = V.yAxis * math.sin(a) + n:Cross(V.yAxis) * math.cos(a)
		local st, reverse = piece(n, along), piece(n, -along)
		glaze.cut(trail, st, 0.22, nil)
		glaze.cut(trail, reverse, 0.22, nil)
		glaze.cut(trail, joint, 0.22, nil)
		for _, key in { "rim", "core" } do
			local cap, bar = joint[key], st[key]
			assert((cap.CFrame.Position - bar.CFrame.Position).Magnitude < 0.0001, "broken corner")
			assert(cap.Size.Y == bar.Size.X and cap.Size.Z == bar.Size.X and cap.Transparency == bar.Transparency)
		end
		glaze.cut(trail, joint, 0.22, j)
		glaze.undo(trail, joint, glaze.WATER, glaze.CORE)
		assert(trail[joint] == nil and joint.core.Material == Material.Neon)
		assert(joint.core.CFrame.Position == st.core.CFrame.Position)
		assert((st.core.CFrame.Position - reverse.core.CFrame.Position).Magnitude < 0.0001, "bank switched")
		table.insert(cuts, st)
	end
end
local width = 0.22
local color = rb.Color3.fromRGB(25, 61, 105)
for i = 1, 1000 do
	for _, st in cuts do
		glaze.cut(trail, st, width, i)
	end
	glaze.step(trail, width, i + 0.05, false)
	local count = 0
	for _ in trail do
		count += 1
	end
	assert(count == stroke.LIMIT)
	local rollback = cuts[i % #cuts + 1]
	glaze.undo(trail, rollback, color, glaze.CORE)
	assert(trail[rollback] == nil and rollback.core.Material == Material.Neon)
	local delta = rollback.core.CFrame.Position - rollback.rim.CFrame.Position
	assert((delta - rollback.rim.CFrame.UpVector * (glaze.OUT_CORE - glaze.OUT_RIM)).Magnitude < 0.0001)
	glaze.step(trail, width, i + 0.1, i % 2 == 0)
	if i % 2 == 0 then
		assert(next(trail) == nil, "quiet mode left a moving strip")
	end
	glaze.step(trail, width, i + stroke.LIFE + 0.01, false)
	assert(next(trail) == nil)
	for _, st in cuts do
		if st ~= rollback then
			assert(st.core.Material == Material.SmoothPlastic and st.core.Transparency < 0.25)
			assert(st.rim.Transparency == 0)
			assert(st.core.Size.X < st.rim.Size.X and st.core.Size.Z == 0.5)
		end
	end
end
print("PASS 1000 sweeps x 32 strips | four faces, reversed banks, cap, rollback, quiet mode, expiry")
