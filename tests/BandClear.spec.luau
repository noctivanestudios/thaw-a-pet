--!strict
-- Codex audit 2026-12-04 (3.5): UI/BandClear scanned every Workspace descendant on each Thaw focus
-- entry and walked every billboard each frame. It now keeps a registry (one scan per root, then
-- DescendantAdded / DescendantRemoving) and runs a pass only when the band, the framing, the
-- viewport or the registry changed, or RECHECK seconds passed. Runs against a QA folder with the
-- server's copy of the client module (no LocalPlayer there, so it never hides anything).

local RunService = game:GetService("RunService")

local function bandClear(): any?
	local scripts = game:GetService("StarterPlayer"):FindFirstChild("StarterPlayerScripts")
	local client = scripts and scripts:FindFirstChild("Client")
	local ui = client and client:FindFirstChild("UI")
	local m = ui and ui:FindFirstChild("BandClear")
	return if m and m:IsA("ModuleScript") then require(m) :: any else nil
end

local function billboard(parent: Instance): BillboardGui
	local g = Instance.new("BillboardGui")
	g.Size = UDim2.fromOffset(100, 30)
	g.Parent = parent
	return g
end

return function(t: any)
	t.test("audit 3.5 BandClear: one scan per root, a registry kept by events, a pass only on change", function()
		if not RunService:IsStudio() then
			t.skip("needs Studio with the client modules")
		end
		local Workspace = game:GetService("Workspace")
		local BandClear = bandClear()
		if not BandClear or not Workspace.CurrentCamera then
			t.skip("needs Studio with the client modules")
		end
		local B = BandClear :: any
		local folder = Instance.new("Folder")
		folder.Name = "QA_BandClear"
		local ok, err = pcall(function()
			local part = Instance.new("Part")
			part.Anchored = true
			part.Parent = folder
			billboard(part)
			local model = Instance.new("Model")
			model.Parent = folder
			local inner = Instance.new("Part")
			inner.Anchored = true
			inner.Parent = model
			billboard(inner)
			Instance.new("SurfaceGui").Parent = part -- not a billboard: not tracked
			folder.Parent = Workspace

			local s0 = B.stats()
			B.start(folder)
			local s1 = B.stats()
			t.expect(s1.scans).toBe(s0.scans + 1)
			t.expect(s1.tracked).toBe(2)
			-- leaving and re-entering focus reuses the registry: no second scan
			B.stop()
			B.start(folder)
			t.expect(B.stats().scans).toBe(s1.scans)
			t.expect(B.stats().tracked).toBe(2)

			-- a pass on entry, none while nothing changes, one per change of band or framing
			local view = CFrame.lookAt(Vector3.new(0, 10, 20), Vector3.zero)
			local p0 = B.stats().passes
			B.update(100, view)
			t.expect(B.stats().passes).toBe(p0 + 1)
			for _ = 1, 5 do
				B.update(100, view)
			end
			t.expect(B.stats().passes).toBe(p0 + 1)
			B.update(120, view)
			t.expect(B.stats().passes).toBe(p0 + 2)
			B.update(120, view * CFrame.new(0, 0, 1))
			t.expect(B.stats().passes).toBe(p0 + 3)

			-- a billboard added or removed: filed by the events, the next update runs a pass
			local extra = billboard(folder)
			task.wait()
			t.expect(B.stats().tracked).toBe(3)
			t.expect(B.stats().scans).toBe(s1.scans)
			B.update(120, view * CFrame.new(0, 0, 1))
			t.expect(B.stats().passes).toBe(p0 + 4)
			model:Destroy() -- its billboard leaves with it
			task.wait()
			t.expect(B.stats().tracked).toBe(2)
			extra.Parent = nil
			task.wait()
			t.expect(B.stats().tracked).toBe(1)
			B.update(120, view * CFrame.new(0, 0, 1))
			t.expect(B.stats().passes).toBe(p0 + 5)

			-- moving adornees and Enabled toggled elsewhere: a pass at least every RECHECK seconds
			B.update(120, view * CFrame.new(0, 0, 1))
			t.expect(B.stats().passes).toBe(p0 + 5)
			task.wait(B.RECHECK + 0.05)
			B.update(120, view * CFrame.new(0, 0, 1))
			t.expect(B.stats().passes).toBe(p0 + 6)

			-- Ice chips beyond the face used to stack against one another in
			-- the background. Select by role and Adornee, even after streaming.
			local first = billboard(part)
			first.Adornee = part
			first:SetAttribute("IceBlockChip", true)
			B.start(folder, part)
			B.update(0, view)
			t.expect(B.stats().otherIce).toBe(0)
			local other = Instance.new("Part")
			other.Anchored = true
			other.Parent = folder
			local late = billboard(other)
			late.Adornee = other
			late:SetAttribute("IceBlockChip", true)
			local unrelated = billboard(other)
			unrelated.Name = "Chip"
			unrelated.Adornee = other
			task.wait()
			B.update(0, view)
			t.expect(B.stats().otherIce).toBe(1)
			t.expect(late.Enabled).toBe(true)
			B.start(folder, other)
			B.update(0, view)
			t.expect(B.stats().otherIce).toBe(1)
			local beforeStop = B.stats().passes
			-- out of focus no pass runs
			B.stop()
			B.update(130, view)
			t.expect(B.stats().passes).toBe(beforeStop)
			t.expect(B.stats().otherIce).toBe(0)
			t.expect(B.stats().hidden).toBe(0)
		end)
		B.stop()
		folder:Destroy()
		if not ok then
			error(err, 0)
		end
	end)
end
