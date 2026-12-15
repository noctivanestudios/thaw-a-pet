--!strict
-- A saved slot's ordered roster. Tapping a portrait inspects the pet without applying the build.
local Shared = game:GetService("ReplicatedStorage").Shared
local Kit = require(script.Parent.Kit)
local EffectsPanel = require(script.Parent.PetEffectsPanel)
local TextService = game:GetService("TextService")
local Layout = require(Shared.Logic.CollectionLayout)
local PetLook = require(Shared.Logic.PetLook)
local PetDisplay = require(Shared.PetDisplay)
local Pets = require(Shared.Config.Pets)
local Rarities = require(Shared.Config.Rarities)
local Theme = require(Shared.Theme)
local P = Theme.palette
local T = require(Shared.Config.UiText).collection
local BuildPreview = {}

type Tile = { button: TextButton, rim: UIStroke, key: string, text: string, look: PetLook.Look?, vp: ViewportFrame? }
export type Card = {
	frame: Frame,
	title: TextLabel,
	caption: TextLabel,
	effects: TextButton,
	effectName: string,
	lines: { string }?,
	clip: Frame,
	inView: boolean,
	elapsed: number,
	tiles: { Tile },
	summary: string,
}

function BuildPreview.new(body: ScrollingFrame, index: number, group: string): Card
	local frame = Kit.new("Frame", { Name = "Roster", BackgroundColor3 = P.panelLight, ZIndex = 21, Parent = body })
	Kit.corner(frame)
	Kit.frost(frame, Kit.ICE_RIM, true)
	local title = Kit.label({
		Name = "Slot",
		Text = string.format(T.buildSlot, index),
		FontFace = Theme.font.display,
		TextSize = Theme.size.textMin,
		TextWrapped = true,
		ZIndex = 22,
		Parent = body,
	})
	local clip = Kit.new("Frame", {
		Name = "NameWindow",
		BackgroundTransparency = 1,
		ClipsDescendants = true,
		ZIndex = 22,
		Parent = body,
	})
	local caption = Kit.label({
		Name = "Members",
		Text = "",
		TextSize = Theme.size.textMin,
		AutomaticSize = Enum.AutomaticSize.X,
		Size = UDim2.fromScale(0, 1),
		TextWrapped = false,
		ZIndex = 22,
		Parent = clip,
	})
	local name = string.format(T.previewTitle, group, index)
	local effects = Kit.textButton("AfterApplying", "", 0, 48, P.panel)
	effects.TextSize = Theme.size.textMin
	effects.TextColor3 = P.frost
	effects.TextTruncate = Enum.TextTruncate.AtEnd
	effects.Visible = false
	effects.ZIndex = 22
	effects.Parent = body
	effects.Activated:Connect(function()
		EffectsPanel.select(name)
	end)
	return {
		frame = frame,
		effects = effects,
		effectName = name,
		title = title,
		clip = clip,
		caption = caption,
		inView = false,
		elapsed = 0,
		tiles = {},
		summary = "",
	}
end

local function showNames(card: Card, text: string)
	card.elapsed = 0
	card.caption.Position = UDim2.fromOffset(2, 0)
	card.caption.Text = text
end

function BuildPreview.step(card: Card, dt: number)
	local clip = card.clip
	if not card.inView or not clip.Visible or clip.AbsoluteSize.X <= 0 then
		return
	end
	local width = clip.Size.X.Offset
	local overflow = (card.caption.AbsoluteSize.X / clip.AbsoluteSize.X - 1) * width + 4
	if overflow <= 0 then
		if card.elapsed > 0 then
			showNames(card, card.caption.Text)
		end
		return
	end
	card.elapsed += dt
	local x = 2 - Layout.buildNameOffset(overflow, card.elapsed)
	if card.caption.Position.X.Offset ~= math.round(x) then
		card.caption.Position = UDim2.fromOffset(math.round(x), 0)
	end
end

local function makeTile(card: Card): Tile
	local b = Kit.new("TextButton", {
		Name = "Member",
		Text = "",
		TextSize = Theme.size.textBody,
		TextColor3 = P.textMuted,
		BackgroundColor3 = P.panel,
		ZIndex = 22,
		Parent = card.frame,
	})
	Kit.corner(b)
	local rim = Kit.new("UIStroke", { ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Thickness = 2, Parent = b })
	local tile: Tile = { button = b, rim = rim, key = "", text = "", look = nil, vp = nil }
	local function inspect()
		if b.Active then
			showNames(card, tile.text)
		end
	end
	local function reset()
		if b.Active then
			showNames(card, card.summary)
		end
	end
	b.Activated:Connect(inspect)
	b.MouseEnter:Connect(inspect)
	b.MouseLeave:Connect(reset)
	b.SelectionGained:Connect(inspect)
	b.SelectionLost:Connect(reset)
	return tile
end

local function drop(tile: Tile)
	if tile.vp then
		tile.vp:Destroy()
		tile.vp = nil
	end
end

function BuildPreview.fill(
	card: Card,
	ids: { string },
	pets: { [string]: any },
	names: { [string]: string },
	capacity: number,
	lines: { string }?
)
	card.lines = lines
	EffectsPanel.preview(card.effectName, lines)
	local labels = {}
	for i = 1, capacity do
		local uid = ids[i]
		local tile = card.tiles[i] or makeTile(card)
		card.tiles[i] = tile
		local occupied = uid ~= nil
		tile.button.Active = occupied
		tile.button.Selectable = occupied
		tile.button.AutoButtonColor = false
		tile.button.BackgroundTransparency = if occupied then 0 else 0.42
		tile.rim.Transparency = if occupied then 0 else 0.65
		if not occupied then
			drop(tile)
			tile.key, tile.text, tile.look = "", "", nil
			tile.button.Text = ""
			tile.rim.Color = P.frost
			continue
		end
		local rec = pets[uid]
		local look = if rec then PetLook.describe(rec, "card") else nil
		local key = if look then `{uid}|{look.sp}|{look.variant}|{look.stars}|{look.sz}` else ""
		if tile.key ~= key then
			drop(tile)
			tile.key = key
		end
		tile.look = look
		tile.button.Text = if look then "" else "?"
		tile.rim.Color = P.textMuted
		tile.text = T.buildMissing
		local label = T.buildMissing
		if look then
			local sp = Pets.byId[look.sp]
			tile.rim.Color = Rarities.get(sp.rarity).color
			label = names[uid] or sp.name
			tile.text = `{label} | {T.variants[look.variant]} | {look.stars}★`
		end
		table.insert(labels, label)
	end
	local summary = table.concat(labels, ", ")
	if summary ~= card.summary then
		card.summary = summary
		showNames(card, summary)
	end
end

local function place(obj: GuiObject, box: Layout.Rect)
	obj.Position = UDim2.fromOffset(box.x, box.y)
	obj.Size = UDim2.fromOffset(box.w, box.h)
end

function BuildPreview.layout(card: Card, layout: Layout.BuildCard)
	place(card.frame, layout.box)
	place(card.title, layout.title)
	place(card.effects, layout.effects)
	local lines = card.lines
	card.effects.Visible = lines ~= nil
	if lines then
		local summary = lines[1] or T.noEffects
		for i = #lines, 1, -1 do
			local text = table.concat(lines, " | ", 1, i)
			if i < #lines then
				text ..= " | " .. string.format(T.moreEffects, #lines - i)
			end
			if
				i == 1
				or TextService:GetTextSize(
						text,
						Theme.size.textMin,
						Enum.Font.BuilderSansBold,
						Vector2.new(5000, 100)
					).X
					<= layout.effects.w - 16
			then
				summary = text
				break
			end
		end
		card.effects.Text = T.afterBuild .. "\n" .. summary
	end
	if card.clip.Size.X.Offset ~= layout.caption.w then
		showNames(card, card.summary)
	end
	place(card.clip, layout.caption)
	card.clip.Visible = card.summary ~= ""
	for i, tile in card.tiles do
		local r = layout.tiles[i]
		tile.button.Position = UDim2.fromOffset(r.x - layout.box.x, r.y - layout.box.y)
		tile.button.Size = UDim2.fromOffset(r.w, r.h)
	end
end

-- Keep models only on visible rows. Release them when leaving Builds.
function BuildPreview.show(card: Card, body: ScrollingFrame?)
	local clip = card.clip
	local visible = body ~= nil
		and card.summary ~= ""
		and clip.AbsolutePosition.Y + clip.AbsoluteSize.Y > body.AbsolutePosition.Y
		and clip.AbsolutePosition.Y < body.AbsolutePosition.Y + body.AbsoluteSize.Y
	if not visible and card.inView then
		showNames(card, card.summary)
	end
	card.inView = visible
	for _, tile in card.tiles do
		local look = tile.look
		local b = tile.button
		if
			not body
			or not look
			or b.AbsolutePosition.Y + b.AbsoluteSize.Y <= body.AbsolutePosition.Y
			or b.AbsolutePosition.Y >= body.AbsolutePosition.Y + body.AbsoluteSize.Y
		then
			drop(tile)
		elseif not tile.vp then
			local vp = PetDisplay.viewport(look, 1)
			vp.ZIndex = 23
			vp.Position = UDim2.fromOffset(2, 2)
			vp.Size = UDim2.new(1, -4, 1, -4)
			vp.Parent = b
			tile.vp = vp
		end
	end
end

return BuildPreview
