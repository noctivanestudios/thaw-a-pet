--!strict
-- Bonus companions are supplied to this PlayerGui only. They never enter
-- the regular pet grid, profile, capacity, selection or trade flows.
local Players = game:GetService("Players")
local Shared = game:GetService("ReplicatedStorage").Shared
local Net = require(Shared.Net)
local PetDisplay = require(Shared.PetDisplay)
local Layout = require(Shared.Logic.CollectionLayout)
local Theme = require(Shared.Theme)
local T = require(Shared.Config.UiText).collection
local Kit = require(script.Parent.Kit)

local P = Theme.palette
local PrivateCard = {}
export type Place = (grid: Layout.Rect, visible: boolean) -> number

local function preview(view: ViewportFrame, model: Model)
	view:ClearAllChildren()
	if not model.Archivable then
		return
	end
	local copy = model:Clone()
	if not copy:FindFirstChildWhichIsA("BasePart", true) then
		copy:Destroy()
		return
	end
	local camera = Instance.new("Camera")
	camera.FieldOfView = 40
	PetDisplay.frame(camera, copy, Vector3.new(0.52, 0.34, -1), 1)
	camera.Parent = view
	view.CurrentCamera = camera
	copy.Parent = view
end

type Row = {
	model: Model,
	place: (number, number, number, boolean) -> number,
	destroy: () -> (),
}

local function makeRow(parent: ScrollingFrame, model: Model, canToggle: () -> boolean): Row
	local row: Frame = Kit.new("Frame", {
		Name = "BonusCompanion",
		BackgroundColor3 = P.panel,
		Visible = false,
		Parent = parent,
	})
	Kit.corner(row)
	local rim = Kit.stroke(row, P.frost, 2)
	local view: ViewportFrame = Kit.new("ViewportFrame", {
		Name = "Preview",
		BackgroundTransparency = 1,
		LightDirection = Vector3.new(-0.4, -1, -0.6),
		Ambient = Color3.fromRGB(170, 180, 200),
		LightColor = Color3.new(1, 1, 1),
		Parent = row,
	})
	local title = Kit.label({
		Name = "Title",
		FontFace = Theme.font.display,
		TextTruncate = Enum.TextTruncate.AtEnd,
		AutoLocalize = false,
		Parent = row,
	})
	local detail = Kit.label({
		Name = "Detail",
		TextColor3 = P.frost,
		TextSize = Theme.size.textMin,
		TextTruncate = Enum.TextTruncate.AtEnd,
		AutoLocalize = false,
		Parent = row,
	})
	local toggle = Kit.textButton("Toggle", T.follow, 100, Layout.BUTTON)
	toggle.Parent = row

	local function update()
		local active = model:GetAttribute("Active") == true
		local name = model:GetAttribute("Title")
		local info = model:GetAttribute("Detail")
		title.Text = if type(name) == "string" then name else ""
		detail.Text = if type(info) == "string" then info else ""
		rim.Color = if active then P.good else P.frost
		toggle.Text = if active then T.store else T.follow
		toggle.BackgroundColor3 = if active then P.panelLight else P.button
	end
	update()
	toggle.Activated:Connect(function()
		local folder = model.Parent
		local player = Players.LocalPlayer
		if
			not folder
			or not folder:IsA("Folder")
			or folder.Name ~= "PrivateCards"
			or folder.Parent ~= player:FindFirstChildOfClass("PlayerGui")
			or not canToggle()
		then
			return
		end
		Net.event("StaffCommand"):FireServer("companion", player.UserId, { value = model.Name }, "")
	end)

	-- The folder can replicate before its parts. Coalesce a burst of new
	-- descendants into one snapshot. A change to Active only repaints the row.
	local pending = false
	local function redraw()
		if pending then
			return
		end
		pending = true
		task.defer(function()
			pending = false
			if row.Parent and model.Parent then
				preview(view, model)
			end
		end)
	end
	local connections = {
		model:GetAttributeChangedSignal("Title"):Connect(update),
		model:GetAttributeChangedSignal("Detail"):Connect(update),
		model:GetAttributeChangedSignal("Active"):Connect(update),
		model.DescendantAdded:Connect(redraw),
		model.DescendantRemoving:Connect(redraw),
	}
	redraw()
	local function destroy()
		for _, connection in connections do
			connection:Disconnect()
		end
		row:Destroy()
	end
	local function place(x: number, y: number, width: number, visible: boolean): number
		row.Visible = visible
		if not visible then
			return 0
		end
		-- A one-column pane can be as narrow as one regular card.
		local narrow = width < 224
		local stack = width < 350
		local art = if narrow then 68 else 56
		local textX = if narrow then 8 else art + 12
		local textY = if narrow then art + 6 else 8
		local textW = width - textX - (if stack then 8 else 116)
		local height = if stack then textY + 58 + Layout.BUTTON + 8 else 68
		row.Position = UDim2.fromOffset(x, y)
		row.Size = UDim2.fromOffset(width, height)
		view.Position = UDim2.fromOffset(if narrow then math.floor((width - art) / 2) else 6, 6)
		view.Size = UDim2.fromOffset(art, art)
		title.Position = UDim2.fromOffset(textX, textY)
		title.Size = UDim2.fromOffset(textW, 26)
		detail.Position = UDim2.fromOffset(textX, textY + 26)
		detail.Size = UDim2.fromOffset(textW, 24)
		toggle.Position = if stack then UDim2.fromOffset(8, textY + 58) else UDim2.fromOffset(width - 108, 10)
		toggle.Size = UDim2.fromOffset(if stack then width - 16 else 100, Layout.BUTTON)
		return height + Layout.GAP
	end
	return { model = model, place = place, destroy = destroy }
end

-- Keep the bonus rows in the list's coordinate space. A player with no
-- private folder gets no extra UI instances and no reserved space.
function PrivateCard.bind(scroller: ScrollingFrame, changed: () -> (), canToggle: () -> boolean): Place
	local gui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local rows: { Row } = {}
	local folder: Folder? = nil
	local folderConnections: { RBXScriptConnection } = {}
	local function clear()
		for _, connection in folderConnections do
			connection:Disconnect()
		end
		table.clear(folderConnections)
		for _, row in rows do
			row.destroy()
		end
		table.clear(rows)
		folder = nil
	end
	local function sync()
		local source = folder
		if source then
			for i = #rows, 1, -1 do
				if rows[i].model.Parent ~= source then
					rows[i].destroy()
					table.remove(rows, i)
				end
			end
			local seen: { [Model]: boolean } = {}
			for _, row in rows do
				seen[row.model] = true
			end
			for _, model in source:GetChildren() do
				if model:IsA("Model") and not seen[model] then
					table.insert(rows, makeRow(scroller, model, canToggle))
				end
			end
		end
		changed()
	end
	local function watch(child: Instance)
		if child.Name ~= "PrivateCards" then
			return
		end
		local nextFolder = gui:FindFirstChild("PrivateCards")
		if nextFolder == folder then
			return
		end
		clear()
		if nextFolder and nextFolder:IsA("Folder") then
			folder = nextFolder
			table.insert(folderConnections, nextFolder.ChildAdded:Connect(sync))
			table.insert(folderConnections, nextFolder.ChildRemoved:Connect(sync))
		end
		sync()
	end
	local added = gui.ChildAdded:Connect(watch)
	local removed = gui.ChildRemoved:Connect(watch)
	scroller.Destroying:Connect(function()
		added:Disconnect()
		removed:Disconnect()
		clear()
	end)
	local existing = gui:FindFirstChild("PrivateCards")
	if existing then
		watch(existing)
	end
	return function(grid, visible)
		local offset = 0
		for _, row in rows do
			offset += row.place(grid.x, grid.y + offset, grid.w, visible)
		end
		return offset
	end
end

return PrivateCard
