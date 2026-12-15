--!strict
-- A gamepad button glyph (PAD-02, GAME_SPEC §8 Input map rev 120): the connected pad's own button art
-- (UserInputService:GetImageForKeyCode: Xbox or PlayStation art, built into the client, no upload) on a
-- small dark plate, or, where no image comes back, the engine's name for the button shortened by
-- Logic/PadHints.label ("Y", "RB", "R2"). Never a caption or a sentence. The plate takes no input.
--
--   PadGlyph.new(key, name?) -> Frame   sized GLYPH tall (an image or one character square, two
--                                        characters GLYPH_WIDE); the caller places and parents it
--   PadGlyph.refresh(plate, key)        re-reads the art (another pad was connected)
--   PadGlyph.width(plate) -> number

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Theme = require(ReplicatedStorage.Shared.Theme)
local PadHints = require(ReplicatedStorage.Shared.Logic.PadHints)
local Kit = require(script.Parent.Kit)

local P = Theme.palette

local PadGlyph = {}

local function imageFor(key: Enum.KeyCode): string
	local ok, image = pcall(function(): any
		return UserInputService:GetImageForKeyCode(key)
	end)
	if ok and type(image) == "string" then
		return image
	end
	return ""
end

local function textFor(key: Enum.KeyCode): string
	local ok, text = pcall(function(): any
		return UserInputService:GetStringForKeyCode(key)
	end)
	return PadHints.label(key.Name, if ok and type(text) == "string" then text else nil)
end

function PadGlyph.refresh(plate: Frame, key: Enum.KeyCode)
	for _, c in plate:GetChildren() do
		if c.Name == "Art" then
			c:Destroy()
		end
	end
	local g = PadHints.GLYPH
	local image = imageFor(key)
	if image ~= "" then
		plate.Size = UDim2.fromOffset(g, g)
		Kit.new("ImageLabel", {
			Name = "Art",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, -2, 1, -2),
			BackgroundTransparency = 1,
			Image = image,
			ScaleType = Enum.ScaleType.Fit,
			ZIndex = plate.ZIndex,
			Parent = plate,
		})
	else
		local text = textFor(key)
		plate.Size = UDim2.fromOffset(PadHints.width(text), g)
		local label = Kit.label({
			Name = "Art",
			Size = UDim2.fromScale(1, 1),
			Text = text,
			TextSize = PadHints.TEXT,
			TextXAlignment = Enum.TextXAlignment.Center,
			FontFace = Theme.font.bodyBold,
			ZIndex = plate.ZIndex,
			Parent = plate,
		})
		label.Active = false
	end
end

function PadGlyph.new(key: Enum.KeyCode, name: string?): Frame
	local plate = Kit.new("Frame", {
		Name = name or `Glyph{key.Name}`,
		BackgroundColor3 = P.stroke,
		BackgroundTransparency = 0.35,
		BorderSizePixel = 0,
		Active = false,
		ZIndex = 6,
	}) :: Frame
	plate:SetAttribute("PadKey", key.Name)
	Kit.corner(plate, UDim.new(0, 6))
	PadGlyph.refresh(plate, key)
	return plate
end

function PadGlyph.width(plate: Frame): number
	return plate.Size.X.Offset
end

return PadGlyph
