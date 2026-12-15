--!strict
-- How Spark is shown (QLT-02; GAME_SPEC R26, R2, R7, §8 Spark, §13). The one place for the display
-- choices, so a later owner decision changes one line here and nothing else:
-- * SHOW_ON_BLOCK: the grade plate on the block chip before any thaw. Off by owner decision (spec
--   rev 45: "Spark must not show while the wild pet is still frozen; only once you've caught it"):
--   the server never sets the block attribute `Spark` (no client can read the grade early) and the
--   chip shows no plate.
-- * SHOW_ON_REVEAL, SHOW_IN_WORLD, SHOW_IN_BESTIARY: off by owner decision (rev 45: "next to the
--   pet's name Spark shouldn't show either; it should be visible only in the Pets menu"). The grade
--   shows on the Pets panel's cards and detail only: not on the reveal card (no Best yet! either),
--   the follower and pen name tags, the pen's focus card, or the Bestiary list. ALB-02 separately
--   shows the personal species record in Collection, never the selected specimen's grade.
-- * The mark tier per grade, the plate colours (neutral: never a rarity colour, never a star; ★ is
--   evolution), the glint grades and budget, the release warning grades, the rare-find grade and the
--   Keep best choices.
-- Texts: Config/UiText `spark`; rules: Logic/SparkView; tests: tests/Qlt02.spec.

local SparkDisplay = {}

SparkDisplay.SHOW_ON_BLOCK = false
SparkDisplay.SHOW_ON_REVEAL = false
SparkDisplay.SHOW_IN_WORLD = false -- follower and pen tags, the pen's focus card
SparkDisplay.SHOW_IN_BESTIARY = false

export type Tier = "plain" | "small" | "bright" | "shimmer"

-- By grade 1..9 (F, D, C-, C, C+, B, A, S, S+), §8: F-C- plain, C-B a small mark, A and S a bright
-- mark, S+ a shimmer.
SparkDisplay.TIERS = {
	"plain",
	"plain",
	"plain",
	"small",
	"small",
	"small",
	"bright",
	"bright",
	"shimmer",
} :: { Tier }

SparkDisplay.GLINT_FROM = 8 -- S and S+ pets glint on exhibits and as followers (§11) ...
SparkDisplay.GLINT_MAX = 20 -- ... at most this many drawn, the nearest first; none with Low effects (§13)
SparkDisplay.GLINT_RANGE = 120 -- studs from the camera (other players' followers are culled there too)
SparkDisplay.WARN_FROM = 8 -- releasing S or S+ asks for the confirmation Epic and rarer get (R7)
-- An evolution that uses up an A or better (a grade the result does not keep) names it in the confirm
-- (R9, owner 2026-12-04: "merging pets must not unpredictably destroy a high Spark").
SparkDisplay.EVOLVE_WARN_FROM = 7
SparkDisplay.RARE_FIND_TIER = 6 -- Mythic and rarer (the rarity rule the banner had before)

-- Keep best (R26, R7): K per pet and variant, and the highest rarity it may select by default.
SparkDisplay.KEEP_CHOICES = { 1, 3, 6 }
SparkDisplay.KEEP_DEFAULT = 3
SparkDisplay.KEEP_RARITY = "rare"

local hex = Color3.fromHex

-- Plate colours. The fill is a dark slate (no rarity is that dark), the letter ice white on it
-- (contrast about 14:1), the rim and the mark brighten with the tier; S+ sweeps a white-frost
-- gradient over the rim and the mark (static with Low effects).
SparkDisplay.colors = {
	fill = hex("#182636"),
	text = hex("#F2F7FF"),
	rim = {
		plain = hex("#5A6274"),
		small = hex("#9FD4F5"),
		bright = hex("#FFFFFF"),
		shimmer = hex("#FFFFFF"),
	} :: { [string]: Color3 },
	mark = {
		small = hex("#9FD4F5"),
		bright = hex("#FFFFFF"),
		shimmer = hex("#FFFFFF"),
	} :: { [string]: Color3 },
	shimmer = { hex("#FFFFFF"), hex("#9FD4F5"), hex("#FFFFFF") },
	-- S+ only: the plate's fill runs from `fill` to this lighter slate and back across the plate (a static
	-- diagonal sheen, so S+ reads in a still too; G2 judge 2026-12-10)
	fillShimmer = hex("#34506E"),
	halo = hex("#FFFFFF"), -- the bright tiers' soft diamond behind the mark
	glint = hex("#FFFFFF"),
	glintTop = hex("#DFF3FF"),
}

-- The mark (a small diamond drawn from a frame) as a share of the plate's height, and the space
-- between the mark and the text.
-- G2 judge 2026-12-10 (detail plates C, C+, A and S+ looked almost the same): each tier steps up in more
-- than one cue a still shows. Small: a small frost-blue mark and rim. Bright: a big white mark on a soft
-- halo, a thicker white rim. Shimmer: a bigger mark and halo, the thickest rim and the diagonal sheen on
-- the fill, plus the moving sweep.
SparkDisplay.MARK = { plain = 0, small = 0.34, bright = 0.5, shimmer = 0.58 } :: { [string]: number }
-- the rim's thickness (px) per tier
SparkDisplay.RIM = { plain = 1.5, small = 2, bright = 2.5, shimmer = 3 } :: { [string]: number }
-- the halo behind the mark, as a share of the plate's height (0: none), and its transparency
SparkDisplay.HALO = { plain = 0, small = 0, bright = 0.72, shimmer = 0.8 } :: { [string]: number }
SparkDisplay.HALO_ALPHA = 0.6
SparkDisplay.MARK_GAP = 4
SparkDisplay.PAD = 6 -- each side of a plate's contents
-- World tags (pens, followers) are sized in studs: the plate is this many times as wide as tall and
-- fills this share of its text row's height.
SparkDisplay.WORLD_ASPECT = 1.75
SparkDisplay.WORLD_ROW = 0.86

return SparkDisplay
