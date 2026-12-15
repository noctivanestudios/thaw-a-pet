--!strict
-- Art-direction tokens (GAME_SPEC §3 rarities, §7 world, §8 UI). Every UI and effect colour, font and
-- spacing value comes from here so the look stays consistent. Rule (§7): nothing is brighter than
-- the ice white `#F2F7FF` except Neon effects and the Divine gold rim, which are listed in `GLOW`.

local Rarities = require(script.Parent.Config.Rarities)
local UiSizes = require(script.Parent.Logic.UiSizes)

local hex = Color3.fromHex

local Theme = {}

-- Ice white: the brightest colour allowed outside glow.
Theme.ICE_WHITE = hex("#F2F7FF")

-- Rarity colours by id (single source: Config/Rarities, which holds the §3 hex values).
Theme.rarity = {} :: { [string]: Color3 }
for _, r in Rarities.list do
	Theme.rarity[r.id] = r.color
end
-- Divine is shown with a gold rim (§3).
Theme.DIVINE_RIM = hex("#E8B33A")

-- UI palette (§8): frosted glacier-blue plates (rev: CORE-08 debt, the dark navy read as generic,
-- not as ice), ice-white text, warm accents for heat and coins. White text on panelLight is >= 4.3:1
-- at the plate's lightest band and ~7:1 at its middle (frost gradient, UI/Kit.frost).
Theme.palette = {
	panel = hex("#223F58"),
	panelLight = hex("#4A7FA8"),
	stroke = hex("#0E121B"),
	text = Theme.ICE_WHITE,
	textMuted = hex("#AEB8C9"),
	coins = hex("#FFC93C"),
	heat = hex("#FF8A2B"),
	frost = hex("#9FD4F5"),
	good = hex("#5DD16B"),
	bad = hex("#FF5A5A"),
	button = hex("#3FA2F6"),
	buttonWarm = hex("#FF9E3D"),
	buttonDisabled = hex("#5A6274"),
} :: { [string]: Color3 }

-- World palette (§7): the warm lobby against the frozen zones.
Theme.world = {
	lobbyGrass = hex("#7FC36A"),
	lobbyStone = hex("#D9D2C3"),
	snow = hex("#E4ECF6"),
	frost = hex("#EAF2FB"),
	iceDefault = hex("#A9D8F2"),
	silhouette = hex("#1C2230"),
	heatCore = hex("#FF8A2B"),
} :: { [string]: Color3 }

-- Colours allowed to be brighter than ICE_WHITE: Neon glow and the Divine rim only.
Theme.GLOW = {
	divine = Theme.rarity.divine,
	divineRim = Theme.DIVINE_RIM,
	coinsGlow = hex("#FFE27A"),
} :: { [string]: Color3 }

-- Fonts (§8): a rounded display face for titles and numbers, Builder Sans for body text.
Theme.font = {
	display = Font.new("rbxasset://fonts/families/FredokaOne.json"),
	body = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Medium),
	bodyBold = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.Bold),
}

-- Sizes in pixels at the phone reference size; UIScale adapts them to other screens (§8). Windows
-- (tiers, title / body / caption text, padding, close button) take theirs from Logic/UiSizes.
Theme.size = {
	textMin = 18, -- smallest text on a phone
	textBody = 20,
	textTitle = UiSizes.TEXT.compact.title, -- a window title on a phone (28; 32 on larger frames)
	touchMin = 48, -- smallest touch target
	railButton = 64,
	railGap = 14,
	corner = 12,
	stroke = 2,
	pad = 12,
}

-- The gap rule (§8): buttons are at least max(12 px, 0.2 x button size) apart.
function Theme.minGap(buttonSize: number): number
	return math.max(12, 0.2 * buttonSize)
end

-- Relative luminance (sRGB, 0..1), used to keep colours at or below ICE_WHITE.
function Theme.luminance(c: Color3): number
	local function lin(v: number): number
		return if v <= 0.04045 then v / 12.92 else ((v + 0.055) / 1.055) ^ 2.4
	end
	return 0.2126 * lin(c.R) + 0.7152 * lin(c.G) + 0.0722 * lin(c.B)
end

-- WCAG 2 contrast ratio of two colours (1 to 21); text needs at least 4.5.
function Theme.contrast(a: Color3, b: Color3): number
	local la, lb = Theme.luminance(a), Theme.luminance(b)
	return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05)
end

-- A block chip's mark tag (R2: "Shell" R29, "Rite" R34): ice-white text on the dark glacier plate,
-- about 10:1 (Studio round 5: the pale coral fill under white text read at 1.5:1).
Theme.chipMark = {
	fill = Theme.palette.panel,
	text = Theme.palette.text,
} :: { [string]: Color3 }

return Theme
