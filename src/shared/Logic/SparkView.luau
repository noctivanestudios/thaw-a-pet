--!strict
-- What Spark looks like on screen (QLT-02; GAME_SPEC R26, §8 Spark, §11, §13). Pure rules shared by
-- every view (block chip, reveal card, Pets cards and detail, Bestiary, pen and follower tags), the
-- glint budget and the server's rare-find check, so tests/Qlt02.spec pins them offline.
-- * Texts (owner 2026-12-04: short and simple, no middle dot): "B, +7% income" (only Spark's own
--   modifier; the size line gives only size's), "Spark B, +7% income", "Spark B", "Best Spark: B".
-- * Looks: a neutral plate (never a rarity colour, never a star) whose mark grows with the tier:
--   F-C- plain, C-B a small mark, A and S a bright mark, S+ a shimmer. Each step changes more than one
--   cue a still shows (mark size, mark and rim colour, rim thickness, halo, the S+ sheen; G2 judge
--   2026-12-10), so the tiers read apart in a screenshot too.
-- Choices that may change with an owner decision live in Config/SparkDisplay.

local SparkDisplay = require(script.Parent.Parent.Config.SparkDisplay)
local UiText = require(script.Parent.Parent.Config.UiText)
local SparkLogic = require(script.Parent.SparkLogic)

local T = UiText.spark

local SparkView = {}

export type Tier = SparkDisplay.Tier

export type Style = {
	tier: Tier,
	fill: Color3,
	text: Color3,
	rim: Color3,
	mark: Color3?, -- nil: no mark (plain)
	markShare: number, -- the mark's size as a share of the plate height (0: none)
	shimmer: boolean,
	rimThickness: number, -- px (SparkDisplay.RIM)
	haloShare: number, -- the soft diamond behind the mark, share of the plate height (0: none)
	fill2: Color3?, -- S+: the fill's diagonal sheen colour (nil: a flat fill)
}

export type GlintCandidate = { key: string, pos: Vector3, sk: any }

-- "F" .. "S+", or nil for a value that is not a grade (nothing is shown then).
function SparkView.letter(sk: any): string?
	return if SparkLogic.isGrade(sk) then SparkLogic.LETTERS[sk] else nil
end

-- What the grade does to income, in whole percent (-15 .. +25); 0 without a grade.
function SparkView.percent(sk: any): number
	if not SparkLogic.isGrade(sk) then
		return 0
	end
	return math.floor((SparkLogic.FACTORS[sk] - 1) * 100 + 0.5)
end

-- The detail line's value: "B, +7% income", "F, -15% income"; the letter alone when the grade
-- changes nothing (C, x1.00 or a fairy). "" without a grade.
function SparkView.value(sk: any, showIncome: boolean?): string
	local letter = SparkView.letter(sk)
	if not letter then
		return ""
	end
	if showIncome == false then
		return letter
	end
	local p = SparkView.percent(sk)
	if p == 0 then
		return letter
	end
	return string.format(T.value, letter, if p > 0 then "+" else "-", math.abs(p))
end

-- The reveal card's line: "Spark B, +7% income". "" without a grade.
function SparkView.line(sk: any, showIncome: boolean?): string
	return if SparkLogic.isGrade(sk) then string.format(T.line, SparkView.value(sk, showIncome)) else ""
end

-- The Pets detail chip: "Spark B". "" without a grade.
function SparkView.chip(sk: any): string
	local letter = SparkView.letter(sk)
	return if letter then string.format(T.chip, letter) else ""
end

-- The Bestiary entry: "Best Spark: B". "" without a best.
function SparkView.best(sk: any): string
	local letter = SparkView.letter(sk)
	return if letter then string.format(T.best, letter) else ""
end

-- Pen and follower tags: "Birchling Fawn  B"; the name alone without a grade.
function SparkView.tag(name: string, sk: any): string
	local letter = SparkView.letter(sk)
	return if letter then string.format(T.tag, name, letter) else name
end

function SparkView.tier(sk: any): Tier
	return if SparkLogic.isGrade(sk) then SparkDisplay.TIERS[sk] else "plain"
end

-- Colours and mark of a grade's plate (Config/SparkDisplay.colors).
function SparkView.style(sk: any): Style
	local tier: Tier = SparkView.tier(sk)
	local C = SparkDisplay.colors
	local style: Style = {
		tier = tier,
		fill = C.fill,
		text = C.text,
		rim = C.rim[tier],
		mark = C.mark[tier],
		markShare = SparkDisplay.MARK[tier] or 0,
		shimmer = tier == "shimmer",
		rimThickness = SparkDisplay.RIM[tier] or 2,
		haloShare = SparkDisplay.HALO[tier] or 0,
		fill2 = if tier == "shimmer" then C.fillShimmer else nil,
	}
	return style
end

-- The mark's size in px for a plate `height` px tall (0: plain, no mark).
function SparkView.markSize(sk: any, height: number): number
	local share = SparkView.style(sk).markShare
	return if share > 0 then math.floor(height * share + 0.5) else 0
end

-- A plate's width for its text measured `textWidth` px wide: padding, the mark and its gap, the text.
function SparkView.plateWidth(sk: any, textWidth: number, height: number): number
	local mark = SparkView.markSize(sk, height)
	local extra = if mark > 0 then mark + SparkDisplay.MARK_GAP else 0
	return 2 * SparkDisplay.PAD + extra + math.ceil(math.max(0, textWidth))
end

-- The extra width a plate needs besides its text and padding (the mark and its gap).
function SparkView.markExtra(sk: any, height: number): number
	local mark = SparkView.markSize(sk, height)
	return if mark > 0 then mark + SparkDisplay.MARK_GAP else 0
end

-- Which S / S+ pets glint (§11, §13): within GLINT_RANGE of `from`, the GLINT_MAX nearest (ties by
-- key, so every frame picks the same set), none with Low effects. Returns the chosen keys.
function SparkView.glints(list: { GlintCandidate }, from: Vector3, low: boolean): { [string]: boolean }
	local out: { [string]: boolean } = {}
	if low then
		return out
	end
	local near: { { key: string, d: number } } = {}
	for _, c in list do
		if SparkLogic.isGrade(c.sk) and c.sk >= SparkDisplay.GLINT_FROM then
			local d = (c.pos - from).Magnitude
			if d == d and d <= SparkDisplay.GLINT_RANGE then
				table.insert(near, { key = c.key, d = d })
			end
		end
	end
	table.sort(near, function(a, b)
		if a.d ~= b.d then
			return a.d < b.d
		end
		return a.key < b.key
	end)
	for i = 1, math.min(#near, SparkDisplay.GLINT_MAX) do
		out[near[i].key] = true
	end
	return out
end

-- Whether a catch gets the server-wide rare-find banner: Mythic and rarer as before, or Spark S+.
-- Rev 45 amendment (owner, 2026-12-04): rarity alone decides (Mythic and rarer). An S+ grade no
-- longer triggers it: the grade shows only in the Pets panel, and "RARE FIND!" on a Common read wrong.
-- `sk` is kept in the signature for the callers; it does not change the answer.
function SparkView.rareFind(rarityTier: number, _sk: any): boolean
	return rarityTier >= SparkDisplay.RARE_FIND_TIER
end

-- Whether releasing this grade asks for the Epic-and-rarer confirmation (S and S+).
function SparkView.warns(sk: any): boolean
	return SparkLogic.isGrade(sk) and sk >= SparkDisplay.WARN_FROM
end

return SparkView
