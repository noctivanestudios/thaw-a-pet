--!strict
-- Every player-facing UI string (GAME_SPEC §8). Plain text only: no emoji and no symbol glyphs above
-- U+2000 (the glyph lint in tests/Ui.spec.luau, CORE-08-AC2); icons are drawn from shapes instead.

local UiText = {}

-- Left rail (no Trade button since rev 11: trades start face to face; no Zones button since
-- 2026-12-04: zones unlock at their frost barrier; rev 111: Achievements in the place of rev 85's
-- Field Notes button).
UiText.RAIL_ORDER = { "Collection", "Album", "Upgrades", "Shop", "Items", "Achievements" }

-- Display names: the Collection panel shows "Pets" (same word as its caption); the Album key opens the
-- Bestiary (rev 14, ALB-01). Spec rev 158 (owner 2026-12-09: "why is it not consistent??"): one name per
-- rail button wherever the player sees it: the caption, the hover / selection tooltip, the panel title
-- and any toast naming the panel. The Achievements key reads "Trophies" (rev 111: "Achievements" does not
-- fit the 72 px captioned button); Upgrades reads "Upgrades" (the caption was "Upgrade"). Internal keys
-- stay ("Achievements", "Upgrades").
UiText.rail = {
	Collection = "Pets",
	Album = "Bestiary",
	Upgrades = "Upgrades",
	Shop = "Shop",
	Items = "Items",
	Achievements = "Trophies",
} :: { [string]: string }

-- Captions under the rail icons on large screens: the same words as UiText.rail (spec rev 158; the
-- caption spans the whole 72 px captioned button at 16 px, HudLayout.CAPTION_SIZE).
UiText.railShort = table.clone(UiText.rail)

-- Spec rev 168 (owner 2026-12-10): the Daily button, its card and their strings are removed.
UiText.top = {
	Home = "Home",
	Settings = "Settings",
} :: { [string]: string }

UiText.panel = {
	Collection = UiText.rail.Collection,
	Album = UiText.rail.Album,
	Upgrades = UiText.rail.Upgrades,
	Shop = UiText.rail.Shop,
	Items = UiText.rail.Items,
	Settings = "Settings",
	Builds = "Builds",
	-- STY-01: the Items card hosts the wardrobe.
	Style = "Style",
	-- ACH-02 (rev 111): the Achievements panel's segments are its card's header tabs; the first is the
	-- rail key (Logic/AchievementsLayout.SEGMENTS)
	Achievements = "Zones",
	AchievementsGeneral = "General",
	AchievementsSecrets = "Secrets",
} :: { [string]: string }

UiText.yourPen = "YOUR PEN"
UiText.close = "Close"
UiText.exit = "EXIT"
UiText.coins = "Coins"
-- the small top-strip chip while the first profile request keeps failing (client bootstrap, audit P3)
UiText.reconnecting = "Reconnecting..."

UiText.chip = {
	coreIce = "Core Ice",
	weather = "Weather",
} :: { [string]: string }

UiText.settings = {
	music = "Music",
	sfx = "Sound effects",
	ui = "Menu sounds",
	lowFx = "Low effects",
	cameraShake = "Camera shake",
	tradeRequests = "Trade requests",
	on = "On",
	off = "Off",
} :: { [string]: string }

-- Collection panel (PET-01): grid of owned pets, lock, follower and bulk release with a confirm step.
UiText.collection = {
	count = "%d / %d pets", -- spec rev 152: the toolbar's right end, the only count the panel shows
	filter = "Filter", -- spec rev 152: the toolbar button whose popover holds the rarity and zone
	empty = "No pets yet. Thaw a block to free one!",
	allRarities = "All rarities",
	allZones = "All zones",
	noMatches = "No matching pets. Clear a filter.",
	allVariants = "All variants",
	allTypes = "All types",
	sortBy = {
		off = "Sort\nOff",
		rarity = "Sort\nRarity",
		income = "Sort\nIncome",
		newest = "Sort\nNewest",
		type = "Sort\nType",
		size = "Sort\nSize",
		stars = "Sort\nStars",
		follow = "Sort\nFollow",
		base = "Sort\nBase",
	} :: { [string]: string },
	lock = "Lock",
	unlock = "Unlock",
	-- the place control (rev 60, R40): the pet's place, named by the action that moves it there
	follow = "Follow",
	base = "Base",
	store = "Store",
	release = "Release",
	releaseN = "Release %d",
	selectAll = "Select all",
	cancel = "Cancel",
	keep = "Keep",
	confirmTitle = "Release %d pets?",
	confirmTitleOne = "Release 1 pet?",
	confirmBody = "They leave for good. You get nothing back.",
	confirmPrecious = "Includes %d Epic or rarer!",
	-- QLT-02 (R7, R26): releasing Spark S or S+ warns like Epic and rarer; both: one count (short)
	confirmSpark = "Includes %d Spark S or S+!",
	confirmBoth = "%d are Epic+ or Spark S/S+!",
	released = "Released %d. Kept %d.",
	releasedAll = "Released %d.",
	maxSelect = "Up to %d pets at a time.",
	pickFirst = "Tap a pet first.",
	-- why a card cannot be selected for release (PetLogic.releaseBlock)
	blocked = {
		locked = "Locked pets stay. Unlock it first.",
		exhibit = "This pet is on your exhibit.",
		follower = "This pet is following you.",
		trade = "This pet is in a trade.",
	} :: { [string]: string },
	-- PET-02 evolution (R9): the Evolve button on the chosen card and its confirm step
	evolve = "Evolve",
	evolveN = "Evolve %d/%d",
	evolveTitle = "Evolve to %d stars?",
	evolveBody = "%d %s become one: income x%s, the best Spark stays.",
	evolveFairyBody = "%d %s become one and keep the best Spark.",
	evolveUsesUp = "Uses up an %s pet.", -- A, S or S+: all take "an"; a grade the result does not keep (R9, owner 2026-12-04)
	evolveTakesSlot = "It takes their place on your exhibit.",
	evolveBaseRisk = "Base income may drop.",
	evolveTakesFollow = "It follows you in their place.",
	evolved = "Evolved! Now %d stars.",
	evolveNeed = "Evolving needs %d of the same pet, variant and stars.",
	evolveLocked = "Matching pets locked: %d. Unlock them to evolve.",
	-- why the chosen pet cannot evolve (PetLogic.evolvePicks reason)
	evolveBlocked = {
		locked = "Locked pets can't evolve. Unlock it first.",
		bound = "Pets from purchases can't evolve.",
		["in trade"] = "This pet is in a trade.",
		["no match"] = "This pet can't evolve.",
	} :: { [string]: string },
	-- detail view (owner 2026-12-04: "I can't see the stats of caught pets"; Logic/PetInfo)
	back = "Back",
	pickPet = "Tap a pet to see its stats.",
	releaseHint = "Tap pets to pick them for release. Locked, shown and following pets stay.",
	-- Keep best (QLT-02, R26, R7): per pet and variant the K best by income stay, the rest are picked
	keepBest = "Keep best",
	keepTitle = "Keep best",
	keepN = "Keep %d",
	keepUpTo = "Up to %s",
	keepTop = "Include S and S+",
	keepPreview = "Best %d of each pet stay. %d to release.",
	keepNone = "Nothing to release with these choices.",
	keepSelect = "Select",
	cardIncome = "+%s/s",
	noIncome = "No income",
	-- spec rev 152: no count line ("4 / 500 pets, On show 4 / 4, Following 1 / 1"): the pet count sits on
	-- the toolbar, the strip's tiles show the follow slots and the base shows its own slots
	variants = {
		normal = "Normal",
		frost = "Frost",
		golden = "Golden",
		crystal = "Crystal",
		starfall = "Starfall", -- rev 110: comet-only
		radiant = "Radiant", -- rev 147 (SCAR-06): Great Ice only
	} :: { [string]: string },
	stat = {
		types = "Type",
		speciesSize = "Species size",
		size = "This pet's size",
		spark = "Spark", -- QLT-02: "Spark  B, +7% income" (Logic/SparkView.value)
		income = "Income",
		onShow = "On show",
		zone = "Zone",
		caught = "Caught",
		evolved = "Evolved",
		evolve = "Evolve",
		status = "Status",
	} :: { [string]: string },
	none = "—",
	sizeFallback = "Size",
	moreStats = "Details",
	actionJump = "Actions",
	lessStats = "Less",
	specimens = { small = "Small", regular = "Regular", large = "Large", huge = "Huge", giant = "Giant" },
	specimenRange = "%s – %s",
	sizes = { tiny = "Tiny", small = "Small", medium = "Medium", large = "Large", huge = "Huge", giant = "Giant" } :: { [string]: string },
	perSecond = "%s/s",
	withBonus = "%s/s with bonuses (x%s)",
	notEarning = "Slot locked: not earning",
	evolveMax = "Max stars",
	evolveReady = "%d/%d: ready",
	-- QA 2026-12-04: "1/3: 2 more Silverbirch Stags" wrapped and its second line was cut at the stat
	-- lines' bottom; "like this" (same pet, variant and stars, as the chips above it show) keeps one line
	evolveMore = "%d/%d: %d more like this",
	evolveLockedNote = " (%d locked)",
	statusShow = "On show (slot %d)",
	statusLocked = "Locked",
	statusFollowing = "Following",
	statusStored = "In storage",
	statusTrade = "In trade", -- offered in an open trade: the place row is disabled (rev 60, R40)
	-- TRD-01 hooks (rev 96): the header button that opens the trade history (shown once a trade is saved)
	trades = "Trades",
	-- Follow and Base build cards.
	builds = "Builds",
	buildSave = "Save",
	buildApply = "Apply",
	buildActive = "Active",
	buildEmpty = "Empty",
	buildClear = "Clear",
	buildConfirm = "Sure?",
	effects = "Effects",
	activeEffects = "Active effects",
	noEffects = "No active pet effects",
	afterBuild = "After applying",
	previewTitle = "%s %d",
	moreEffects = "+%d more",
	buildLocked = "Blocked",
	buildMissing = "Unavailable",
	buildReplace = "Update",
	buildSlot = "Build %d",
	-- the status line after Apply, and the build's pets left out (gone, in a trade, beyond the slots)
	buildDone = { follow = "Follow build %d is on", base = "Base build %d is on" } :: { [string]: string },
	buildLeft = "%s, %d left out",
}

-- Spark (QLT-02, GAME_SPEC R26, §8): one grade F..S+ per pet, shown everywhere a player looks. Owner
-- 2026-12-04: short and simple, no middle dot; the size line and the Spark line each give only their
-- own modifier ("Big, +30% income", "B, +7% income"). Logic/SparkView builds every text.
UiText.spark = {
	value = "%s, %s%d%% income", -- "B, +7% income" / "F, -15% income"; the letter alone for C (x1)
	line = "Spark %s", -- the reveal card: "Spark B, +7% income"
	chip = "Spark %s", -- the Pets detail chip: "Spark B"
	best = "Best Spark: %s", -- the Bestiary entry
	bestYet = "Best yet!", -- the reveal card, when a catch beats the player's best of that species
	tag = "%s  %s", -- pen and follower tags: "Birchling Fawn  B"
} :: { [string]: string }

-- Rare finds (JUI-01, GAME_SPEC §11): the server-wide banner for Mythic+ (and Spark S+) pets and
-- Mythic+ chases. It names who, the rarity and the species, never the Spark grade (rev 45).
-- Logic/RareFindLogic builds every line.
UiText.rareFind = {
	findHeader = "RARE FIND!",
	chaseHeader = "RARE CHASE!",
	found = "%s found %s %s!", -- "Ana found a Mythic Moon Owl!" (who, a/an, the pet)
	youFound = "You found %s %s!",
	chasing = "%s is chasing %s %s!", -- the chaser gets no chase banner
	pet = "%s %s", -- "Mythic Moon Owl" (rarity, species), drawn in the rarity colour
} :: { [string]: string }

-- Bestiary panel (ALB-01, GAME_SPEC §4 Bestiary, rev 35): one dex screen, a numbered list and the
-- selected entry. Research levels are bought in Upgrades; milestones show as toasts.
UiText.bestiary = {
	-- Species ranks use personal catches, independently of research and trades.
	mastery = { "I", "II", "III", "IV", "V" },
	firstCatch = "Catch one to start Mastery",
	masteryNext = "Mastery %s   %d / %d caught",
	masteryMax = "Mastery V   Species Master   %d caught",
	masteryUp = "%s | Mastery %s",
	masteryStarted = "Personal records started in the Bestiary!",
	masteryAdvanced = "Bestiary rank up! Catch %d more for Mastery %s.",
	masteryCompleted = "Species Master! Bestiary rank maxed.",
	recordSize = "Caught sizes | %s",
	speciesSize = "Species size | %s",
	sizeTitle = "Size",
	recordTitle = "Collection",
	notesTitle = "Field notes",
	habitatTitle = "Habitat",
	blockRate = "Blocks %s",
	cometRate = "Comets %s",
	greatRate = "Great Ice %s",
	recordSpark = "Best Spark %s",
	recordColors = "%d/%d colors",
	evolved = "5-star evolution",
	recordLargest = "Your largest yet!",
	recordSmallest = "Your smallest yet!",
	recordSpecimen = "Size | %s",
	recordSparkUp = "Best Spark! %s to %s",
	found = "%d / %d found",
	unknownName = "???",
	number = "#%03d",
	owned = "Owned x%d",
	looks = {
		normal = "Normal",
		frost = "Frost",
		golden = "Golden",
		crystal = "Crystal",
		starfall = "Starfall", -- rev 110: comet-only
		radiant = "Radiant", -- rev 147 (SCAR-06): Great Ice only
	} :: { [string]: string },
	lookUnknown = "?",
	desc = "%s",
	zones = "Lives in %s",
	-- when it appears (R25; rev 81: short, in the owner's words; ZON-04-AC3)
	anyTime = "Any time",
	dayOnly = "Day only",
	nightOnly = "Night only",
	weatherOnly = "%s only",
	-- rev 148 (R25 area): a species that spawns only in a part of its zone; rev 147 R46 names the part
	areaOnly = { inner = "Heartwood only" } :: { [string]: string },
	chanceWhere = { inner = "in the Heartwood" } :: { [string]: string },
	chance = "%s of new blocks in %s",
	-- the chance line's condition for a species with one (Studio 2026-12-05: a night species' share read
	-- as if it held all day); the fewest words, appended to `chance`
	chanceWhen = { night = "at night", day = "by day", weather = "during %s" } :: { [string]: string },
	-- rev 110 (comets): a species' chance in a comet of its zone, the Starfall chance per comet pet (L4),
	-- and the label under the Starfall swatch (its source, in place of a chance)
	cometChance = "%s of comets in %s",
	starfallChance = "Starfall %s",
	cometSource = "Comets",
	-- rev 147 (SCAR-06, R47): a Legendary-or-rarer Scar species' chance in a Great Ice reward, and the label
	-- under the Radiant swatch (its source)
	greatChance = "%s of Great Ice",
	greatSource = "Great Ice",
	abilities = "Abilities: %s",
	noAbilities = "Abilities: none known",
	-- header: the milestones' income bonus (text only, no buttons; rev 151: no Ember chips)
	bonus = "+%s%% income",
	-- header: the next milestone (§4, ALB-01-AC8; AlbumLogic.nextLine): a zone's or the found-in-all one
	nextZone = "Next: %s %d / %d, +%s%% income",
	nextFound = "Next: %d / %d found, Income x2 for %d min",
	back = "Back",
	-- toasts
	milestone = "Milestone! %s",
	milestoneZone = "%s: %d found",
	milestoneFound = "%d species found",
	toastIncome = "+%s%% income",
	toastCoins = "+%s Coins",
	toastBoost = "Income Rush %d min added to Items", -- rev 151: the 140-found milestone's Income Rush (was an Ember)
	loading = "Loading...",
} :: { [string]: any }
-- Exhibit (EXH-01, R7, R8): pedestal labels, the collector board and prompts, the Collection
-- panel's Show / Take off / Best pets controls and their status lines.
UiText.exhibit = {
	empty = "Empty",
	buySlot = "Buy slot",
	locked = "Locked",
	price = "%s Coins",
	passSlot = "Exhibit Pass",
	vipSlot = "VIP slot",
	coins = "%s Coins",
	rate = "+%s/s",
	rateCap = "+%s/s  max %s",
	full = "Full! Collect to keep earning",
	collect = "Collect",
	collected = "+%s Coins from your exhibit",
	nothing = "Nothing to collect yet.",
	petRate = "+%s Coins/s",
	petLine = "%s  +%s/s",
	-- Collection panel
	show = "Show",
	takeOff = "Take off",
	swapIn = "Swap in",
	best = "Show best", -- rev 45 (owner: "I don't quite understand this Best pets"): puts the best earners on show
	onShow = "On show %d / %d",
	placed = "On show in slot %d.",
	swapped = "On show in slot %d. %s went back to your pets.",
	removed = "Taken off show.",
	bestDone = "Your best pets are on show.",
	bestSame = "Your best pets are already on show.",
} :: { [string]: string }

-- Weather (R22): name, effect in words and icon for the HUD chip and the change toast; no timer
-- and no forecast (rev 13, owner). `nightIcon` replaces the icon while it is night.
UiText.stormName = { light = "Light Storm", heavy = "Severe Storm" }
UiText.weather = {
	clear = { name = "Clear Skies", effect = "No bonus", icon = "Sun", nightIcon = "Moon" },
	snowfall = { name = "Snowfall", effect = "Ice respawns faster", icon = "Snow" },
	warmFront = { name = "Warm Front", effect = "Thaw +15%", icon = "WarmFront" },
	thundershow = { name = "Thunderstorm", effect = "Danger outside!", icon = "Thundershow" },
	blizzard = { name = "Blizzard", effect = "Coins x1.4, thaw -10%", icon = "Blizzard" },
	aurora = { name = "Aurora Night", effect = "Rare variants x2", icon = "Aurora" },
} :: { [string]: { name: string, effect: string, icon: string, nightIcon: string? } }

-- Ice block class names (GAME_SPEC §3; heat badges, Upgrades notes).
UiText.iceClass = {
	small = "Small",
	medium = "Medium",
	large = "Large",
	titan = "Titan",
	core = "Core",
} :: { [string]: string }

-- Heat (spec rev 90, R18, Logic/HeatLogic): the block badge and the Bestiary's research line. One
-- meaning everywhere: the player's Heat, heater heat x (1 + bonus).
UiText.heat = {
	thawable = "%s: Thawable",
	needs = "%s: Needs %s Heat", -- "Medium: Needs 15 Heat"
	research = "Heat +%s%%", -- the Bestiary header: research's part of the bonus
} :: { [string]: string }

-- Upgrades panel (GAME_SPEC §8, UPG-01): one card per track, "before -> after" lines. Format strings
-- take the values from Logic/UpgradeLogic.card. Boots is shown to players as Speed (rev 12).
UiText.upgrades = {
	title = {
		heater = "Heater",
		beam = "Thaw Speed", -- rev 90 (was "Beam Width"; the profile field stays `beam`)
		boots = "Speed",
		net = "Net",
		slot = "Exhibit Slots",
		bestiary = "Bestiary Research",
		follow = "Follow Slots", -- FOL-02 (rev 60)
		-- rev 106 (R44, OVH-03): the tool rows (rev 109: "Overheat Limit", the id stays `capacity`)
		cooling = "Cooling",
		capacity = "Overheat Limit",
	} :: { [string]: string },
	line = {
		heater = { next = "Heat %s -> %s", max = "Heat %s (max)" },
		beam = { next = "Thaw speed %s -> %s", max = "Thaw speed %s (max)" }, -- rev 90: "+0% -> +4%"
		boots = { next = "Walk speed %s -> %s studs/s", max = "Walk speed %s studs/s (max)" },
		net = { next = "Net radius %s -> %s studs", max = "Net radius %s studs (max)" },
		slot = { next = "Slots %s -> %s", max = "Slots %s (max)" },
		bestiary = { next = "Heat %s -> %s", max = "Heat %s (max)" }, -- rev 90: research's Heat bonus
		follow = { next = "Follow slots %s -> %s", max = "Follow slots %s (max)" },
		-- rev 106 (§3 Overheat and tool power, Text): "Cooling +0% -> +5%", "Cooling +35% (max)"
		cooling = { next = "Cooling %s -> %s", max = "Cooling %s (max)" },
		capacity = { next = "Overheat limit %s -> %s", max = "Overheat limit %s (max)" },
	} :: { [string]: { next: string, max: string } },
	heaterTitle = "Heater: %s",
	heaterNext = " (%s)",
	heaterOpens = "Opens %s ice in %s",
	more = " (+%d more)",
	bootsNote = "Walk faster and catch pets sooner",
	netNote = "Bigger net, catch ring +%d%% -> +%d%% faster", -- 2026-12-06 owner: show the change
	slotNote = "One more pet earning Coins",
	followNote = "One more pet follows you",
	opensIn = "Opens in %s", -- a follow slot or tool row level whose zone is locked (§8 rev 60: no price)
	-- what the next Bestiary research level shows (index = that level; rev 81: research reveals hints
	-- about the pets not found yet, L4 also every pet's variant chances)
	bestiaryNotes = {
		"Unfound pets: shape and zone",
		"Unfound pets: when they appear",
		"Unfound pets: chance per zone",
		"Abilities and variant chances",
	} :: { string },
	maxNote = "Maximum level reached",
	needMore = "Need %s more",
	max = "MAX",
	bought = "%s upgraded!",
	equipped = "%s equipped!",
} :: { [string]: any }

-- Frost barriers, their unlock prompts and the Home guide (GAME_SPEC R13, §4 Zones, ZON-01). No
-- travel (rev 12): Home draws a trail; it never moves the character. No Zones screen (2026-12-04).
UiText.zones = {
	unlocked = "Unlocked",
	price = "Unlock for %s Coins",
	first = "Unlock %s first",
	needMore = "Need %s more",
	promptAction = "Unlock",
	promptObject = "%s: %s Coins",
	unlockedToast = "%s unlocked! Walk on in.",
	returned = "That zone is locked. Unlock it at its frost barrier.",
	guideHome = "Follow the arrows to your pen.",
	arrived = "You're here!",
	already = "You're already here.",
	-- spec rev 150 (R13 species gate): the barrier's count (the Heartwood gate's style) and the prompt's toast
	speciesCount = "%d / %d species",
	speciesShort = "Find %d more %s species first.",
} :: { [string]: string }

-- Pet nicknames (spec rev 50): the Rename step in the Pets panel (Logic/RenameLayout).
UiText.rename = {
	button = "Rename", -- the pencil button's tooltip / accessible name
	title = "Rename %s",
	save = "Save",
	cancel = "Cancel",
	count = "%d / %d characters",
	saving = "Checking the name...",
	renamed = "Renamed to %s.",
	cleared = "Name cleared.",
} :: { [string]: string }

-- Titles (TTL-01, GAME_SPEC R23, §4 Titles): Collection -> Titles tab, the unlock toast. Names and
-- how-to lines per title id (Config/Titles reads them); short, plain text.
UiText.titles = {
	count = "%d / %d titles earned",
	notEarned = "Not earned yet",
	earned = "Earned",
	wearing = "Wearing",
	progress = "%s / %s",
	wear = "Wear",
	takeOff = "Take off",
	unlocked = "Title unlocked: %s",
	unlockedMany = "%d titles unlocked",
	tag = "[%s]", -- the chat prefix: "[Ice Breaker] Name:"
} :: { [string]: string }

-- STY-01 Style wardrobe (GAME_SPEC §8, rev 111): the Items card's Style tab, its segments and the
-- card states. Minimal text: names and one state line.
UiText.style = {
	noTitles = "Your earned titles will appear here.",
	noDecor = "Your pen decorations will appear here.",
	titles = "Titles",
	beams = "Beams",
	decor = "Decor",
	heater = "Heater", -- the default look: the held heater's own colour
	wearing = "Wearing",
	shown = "Selected",
} :: { [string]: string }

UiText.titleName = {
	firstThaw = "First Thaw",
	thawApprentice = "Thaw Apprentice",
	iceBreaker = "Ice Breaker",
	frostMelter = "Frost Melter",
	glacierMover = "Glacier Mover",
	endlessSpring = "Endless Spring",
	luckyFind = "Lucky Find",
	epicEye = "Epic Eye",
	legendSeeker = "Legend Seeker",
	mythHunter = "Myth Hunter",
	starCatcher = "Star Catcher",
	beyondTheIce = "Beyond the Ice",
	frostbitten = "Frostbitten",
	goldenTouch = "Golden Touch",
	crystalClear = "Crystal Clear",
	prismKeeper = "Prism Keeper",
	explorer = "Explorer",
	trailblazer = "Trailblazer",
	worldThawer = "World Thawer",
	naturalist = "Naturalist",
	fieldScholar = "Field Scholar",
	livingAtlas = "Living Atlas",
	albumKeeper = "Album Keeper",
	grandCurator = "Grand Curator",
	sunkeeper = "Starkeeper", -- spec rev 147 (SCAR-01): the id stays sunkeeper
	evolver = "Evolver",
	fiveStar = "Five Star",
	warmedUp = "Warmed Up",
	heatSeeker = "Heat Seeker",
	furnaceHeart = "Furnace Heart",
	livingSun = "Living Sun",
	fairTrader = "Fair Trader",
	marketRegular = "Market Regular",
	coreBreaker = "Core Breaker",
	coreCrew = "Core Crew",
	stargazer = "Stargazer",
	cometChaser = "Comet Chaser",
	snowAngel = "Snow Angel",
	meltwater = "Meltwater",
	blizzardWalker = "Blizzard Walker",
	nightLight = "Night Light",
	helpingHand = "Helping Hand",
	warmHands = "Warm Hands",
	brightEye = "Bright Eye",
	sparkScholar = "Spark Scholar",
	pristineFinder = "Pristine Finder",
	sheWasAFairy = "She was a fairy",
	-- ACH-01 (rev 111): the four titles for finding secrets (R23, R28)
	wanderer = "Wanderer",
	secretKeeper = "Secret Keeper",
	lanternKeeper = "Lantern Keeper",
	starReader = "Star Reader",
	starstruck = "Starstruck", -- rev 110
} :: { [string]: string }

UiText.titleHow = {
	firstThaw = "Free your first pet.",
	thawApprentice = "Free 25 pets.",
	iceBreaker = "Free 100 pets.",
	frostMelter = "Free 500 pets.",
	glacierMover = "Free 2,500 pets.",
	endlessSpring = "Free 10,000 pets.",
	luckyFind = "Catch a Rare pet or rarer.",
	epicEye = "Catch an Epic pet or rarer.",
	legendSeeker = "Catch a Legendary pet or rarer.",
	mythHunter = "Catch a Mythic pet or rarer.",
	starCatcher = "Catch a Celestial pet or rarer.",
	beyondTheIce = "Catch a Divine pet.",
	frostbitten = "Catch a Frost pet.",
	goldenTouch = "Catch a Golden pet.",
	crystalClear = "Catch a Crystal pet.",
	prismKeeper = "Catch 10 Crystal pets.",
	explorer = "Unlock a second zone.",
	trailblazer = "Unlock 5 zones.",
	worldThawer = "Unlock all 8 zones.",
	naturalist = "Discover 10 species.",
	fieldScholar = "Discover 40 species.",
	livingAtlas = "Discover 80 species.",
	albumKeeper = "Find every species of a zone.", -- rev 145: the Grotto has 16
	grandCurator = "Find all species of 4 zones.",
	sunkeeper = "Find all species of all 8 zones.",
	evolver = "Evolve a pet.",
	fiveStar = "Evolve a pet to 5 stars.",
	warmedUp = "Get heater tier 3.",
	heatSeeker = "Get heater tier 6.",
	furnaceHeart = "Get heater tier 9.",
	livingSun = "Get heater tier 12.",
	fairTrader = "Complete a trade.",
	marketRegular = "Complete 25 trades.",
	coreBreaker = "Join a Core Ice thaw.",
	coreCrew = "Join 25 Core Ice thaws.",
	stargazer = "Claim a comet.",
	cometChaser = "Claim 25 comets.",
	snowAngel = "Free 25 pets in Snowfall.",
	meltwater = "Free 25 pets in a Warm Front.",
	blizzardWalker = "Free 25 pets in a Blizzard.",
	nightLight = "Free 10 pets in Aurora Night.",
	helpingHand = "Help thaw another player's block.",
	warmHands = "Help thaw 25 blocks.",
	brightEye = "Catch 10 pets with Spark S or better.",
	sparkScholar = "Catch Spark A or better of 30 species.",
	pristineFinder = "Catch a pet with Spark S+.",
	sheWasAFairy = "Catch a fairy.",
	-- ACH-01 (rev 111): no hint where a secret is (design/ACHIEVEMENTS.md spoiler rule)
	wanderer = "Find 5 secrets.",
	secretKeeper = "Find all 12 secrets.",
	lanternKeeper = "Find a hidden secret.",
	starReader = "Find a hidden secret.",
	starstruck = "Catch a Starfall pet.", -- rev 110
} :: { [string]: string }

-- Toasts for refused actions (server reason codes, Net/Guard). Unknown codes use `default`.
-- PetFollow refusals (rev 60, R40; Systems/Pets.follow): its reasons are short words that other remotes
-- use with other meanings ("owned" is a shop refusal), so they have their own texts.
UiText.followReason = {
	owned = "That pet is not in your collection.",
	trade = "That pet is in a trade.",
	slots = "Follow slots full",
	cooldown = "Wait a moment and try again.",
	swap = "That pet no longer follows.", -- rev 126: the swap's follower left the strip first
} :: { [string]: string }

UiText.reason = {
	default = "That didn't work. Try again.",
	cooldown = "Wait a moment and try again.",
	locked = "That pet is locked.",
	range = "Move a little closer.",
	reserved = "Someone else is thawing that block.",
	heat = "Not enough Heat for this ice.", -- rev 90: Heat is heater heat x (1 + bonus)
	busy = "Please try again in a moment.",
	["locked zone"] = "Unlock this zone to thaw its ice.",
	["too far"] = "Move a little closer.",
	["not yours"] = "That block belongs to someone else.",
	["Collection full"] = "Collection full! Release some pets to make room.", -- R6, ICE-04-AC3
	option = "That option isn't available.",
	-- PET-01 (PetAction lock / release)
	["not owned"] = "That pet is not in your collection.",
	["too many"] = "Up to 100 pets at a time.",
	duplicate = "That didn't work. Try again.",
	["nothing to release"] = "Those pets are locked, on show or following you.",
	["in trade"] = "That pet is in a trade.",
	["not enough coins"] = "Not enough Coins.",
	["max level"] = "Already at the maximum level.",
	zone = "Unlock that zone first.", -- FOL-02: a follow slot whose zone is locked
	-- ZON-01 (ZoneAction)
	order = "Unlock the zones in order.",
	species = "Find more species in this zone first.", -- spec rev 150 (R13): the species gate is short
	["no travel"] = "No teleports here: walk there.",
	-- PET-02 (PetAction evolve)
	bound = "Pets from purchases can't evolve.",
	["no match"] = "Evolving needs 3 of the same pet, variant and stars.",
	["max stars"] = "That pet has the most stars already.",
	-- SHP-01 (ShopAction buy, receipts)
	restricted = "Not available for your account", -- R16
	owned = "You already own this.",
	unavailable = "Not available yet.",
	["Trade in progress"] = "Trade in progress.",
	["Under review"] = "Under review.",
	["Not available for your account"] = "Not available for your account.",
	["Already yours"] = "Already yours.",
	["Boost full (4 h max)"] = "Boost full (4 h max).",
	["Amount changed"] = "Amount changed.",
	["Coins full"] = "Coins full.",
	["Festival full"] = "Festival full.",
	["invalid state"] = "Item unavailable. Please rejoin.",
	["collection full"] = "Your collection is full. Release some pets first.",
	["vouchers full"] = "You already have 999 of this voucher.",
	["boost full"] = "That boost is already at its time limit.",
	["grant waiting"] = "Your purchase is saved and arrives as soon as it can.",
	-- spec rev 128: a receipt of a retired product (Starter Pack, Thaw Charge) grants nothing
	retired = "That offer is no longer sold. Nothing was added.",
	["in progress"] = "That purchase is already in progress.",
	-- EXH-01 (ExhibitAction)
	["slot locked"] = "Buy more exhibit slots first.",
	-- spec rev 133 (PetLoadout, FOL-06): nothing follows / is on show to save; none of the build's pets can
	-- move (gone or in a trade)
	["build none"] = "Nothing there to save yet.",
	["build empty"] = "None of that build's pets can go there now.",
	-- TTL-01 (TitleEquip)
	["not earned"] = "You haven't earned that title yet.",
	["unknown title"] = "That title doesn't exist.",
	-- rev 50 (PetRename; Logic/PetNameLogic, Systems/PetNames)
	["name long"] = "Names can be up to 20 characters.",
	["name invalid"] = "That name has characters you can't use.",
	["name blank"] = "Type a name, or leave it empty for the species name.",
	["name filter"] = "Couldn't check that name right now. Try again.",
	renaming = "Still checking your last name. One moment.",
	-- TRD-01 (trade remotes; Logic/TradeLogic reason codes)
	self = "You can't trade with yourself.",
	absent = "That player isn't here any more.",
	["trade off"] = "That player has trade requests off.",
	["your trade off"] = "Turn on Trade requests in Settings first.",
	["trade policy"] = "Trading isn't available for this account.",
	["trade far"] = "Move a little closer.",
	trading = "That player is already trading.",
	["you trading"] = "Finish your trade first.",
	["invite pending"] = "Your request is waiting for an answer.",
	["invite limit"] = "Too many requests waiting.",
	["invite cooldown"] = "Wait a moment and try again.",
	["invite gone"] = "That request is closed.",
	["invite expired"] = "That request expired.",
	["invite not yours"] = "That didn't work. Try again.",
	["no trade"] = "That trade is closed.",
	["trade closing"] = "The trade is finishing.",
	["offer full"] = "Up to 6 pets and voucher types per side.",
	["unknown voucher"] = "Unknown voucher.",
	["voucher count"] = "Choose 1 to 99 vouchers.",
	["voucher policy"] = "Voucher trades are unavailable for this pair.",
	["not enough vouchers"] = "Not enough free paid vouchers.",
	["their vouchers full"] = "Your partner would exceed 999 vouchers of this type.",
	["trade bound"] = "Pets from purchases can't be traded.",
	shelved = "That pet can't be traded.", -- spec rev 159 (a shelved species; none exists at release)
	["not ready"] = "Both players press Ready first.",
	empty = "Add a pet first.",
	["partner full"] = "Their collection is full.",
	-- trade security audit 2026-12-04 (M1, M2, L5)
	changed = "The offer changed. Check it again.",
	["trade cooldown"] = "Wait a moment before the next trade.",
	["trade limit"] = "That's a lot of trades. Try again later.",
	["partner cooldown"] = "They need a moment before the next trade.",
	["trade focus"] = "That player is busy right now.", -- thawing or chasing (audit L5, #5)
	["you focus"] = "Finish your catch first.", -- accepting or inviting while thawing or chasing (#5)
	-- SHP-03 (ShopAction vipDaily; Systems/VipDaily)
	["vip claimed"] = "Today's VIP reward is claimed. Come back tomorrow!",
	["not vip"] = "VIP pass needed.",
	-- spec rev 166 (SAFE-05): kill switches (UiText.paused names the mechanic for some remotes)
	paused = "That's paused right now.",
	starting = "Trading is starting up.",
} :: { [string]: string }

-- Spec rev 166 (SAFE-05, owner rule: minimal text): what a player sees on a paused path. `remote`: a refusal
-- "paused" of these remotes (HudController); `income`: once per pause when a Coin reward was withheld.
UiText.paused = {
	remote = {
		TradeInvite = "Trading is paused right now.",
		TradeRespond = "Trading is paused right now.",
		TradeSetOffer = "Trading is paused right now.",
		TradeReady = "Trading is paused right now.",
		TradeConfirm = "Trading is paused right now.",
		PetRename = "Renaming is paused right now.",
		StaffCommand = "Staff tools are paused right now.",
	} :: { [string]: string },
	income = "Some Coin rewards are paused right now.",
}

-- Pet meta (spec rev 55/56/57/60: R36 talents, R37 huddles, R38 follower skills; §8 "Talents, skills,
-- huddles"; TAL-01, SKL-01, HDL-01, HDL-02). Minimal text: one bonus line per Epic-or-rarer pet (at most
-- 40 characters, Logic/BonusText), action-named buttons, no counts of hidden huddles.
UiText.petMeta = {
	-- talent kinds (Config/Talents), as the lines and the Huddles tab name them
	kind = {
		income = "Income",
		thaw = "Thaw speed",
		catch = "Catch speed",
		coins = "Catch Coins",
		collector = "Collector",
		heat = "Heat", -- rev 90: "On show: Heat +5%" (counts toward the player's Heat, R18)
		-- rev 106 (R44, OVH-03): the tool kinds ("On show: Cooling +5%")
		cooling = "Cooling",
		capacity = "Overheat limit",
		emergency = "Emergency cooling",
		mastery = "Overdrive mastery",
	} :: { [string]: string },
	-- kinds whose value is a share, shown without a sign ("Emergency cooling 40%")
	plain = { emergency = true, mastery = true } :: { [string]: boolean },
	onShow = "On show: %s", -- "On show: Thaw speed +8%"
	following = "Following: %s", -- "Following: Sure-foot, walk +3%"
	max = " (max)",
	minutes = "+%s min", -- Collector: "Collector +10 min"
	-- skills (Config/Abilities pet entries): the name and what it does now
	skill = {
		magnet = "Magnet, every %s min",
		sureFoot = "Sure-foot, walk %s",
		wideNet = "Wide net, net %s",
		hearth = "Hearth, thaw %s",
		keenNose = "Keen nose, %s studs",
		steady = "Steady, drain %s",
		frostAura = "Frost aura, cooling %s", -- rev 106: "Following: Frost aura, cooling +4%"
	} :: { [string]: string },
	statLabel = "Ability",
}

-- The Synergies tab and the "Synergy unlocked!" card (HDL-02; Controllers/HuddlesController). Spec rev
-- 115 (owner 2026-12-05/06: "we agreed on the name synergy"): the player-facing name is Synergy (code
-- ids, profile keys, remote and analytics names keep "huddle"); the card's title names its state (every
-- pet owned: unlocked, not "complete"; every pet following: active) and one plain line says what it is
-- and what to do (on the card and atop the tab).
-- Spec rev 129 (owner 2026-12-06: two kinds, "those when pets follow you, and those when pets stand on
-- the base"): each synergy is a follow or a base one; the row and the card mark it with a paw (follow)
-- or a house (base) icon (Kit.icons Collection / Home, no text) and use the matching button and count.
UiText.huddles = {
	tab = "Synergies", -- the Collection card tab (rev 115; fits three tabs on the 320 px phone since rev 117's 4 px tab pad)
	active = "Active",
	following = "%d/%d following", -- rev 60 (was "n/m on show"); a follow synergy
	onBase = "%d/%d on base", -- rev 129: a base synergy
	missingOne = "Catch 1 missing pet",
	missingMany = "Catch %d missing pets",
	followSpace = "Need %d follow slots",
	baseSpace = "Need %d base slots",
	followFull = "Free follow slots first",
	baseFull = "Free base slots first",
	inTrade = "Pet in trade",
	wait = "Try again shortly",
	followThem = "Follow them", -- rev 60 (was "Show them")
	putOnBase = "Put on base", -- rev 129: a base synergy's button (HuddleBase)
	close = "Close",
	unlocked = "Synergy unlocked!", -- rev 115 (was "Huddle complete!": owning every pet only unlocks it)
	activeTitle = "Synergy active!", -- rev 115: every pet of it is already in its place (rev 129: following or on base)
	cardAbout = "On while all of them follow you.", -- rev 115: under a follow synergy card's bonus line
	cardAboutBase = "On while all of them are on your base.", -- rev 129: a base synergy's card
	unknown = "?", -- a member never found: the plain silhouette's mark
} :: { [string]: string }

-- HuddleFollow refusals (Systems/Bonuses.follow; HudController picks this table for that remote).
UiText.huddleReason = {
	hidden = "That synergy is not available.",
	members = "Catch every pet of this synergy first.",
	slots = "Follow slots full",
	trade = "A pet of this synergy is in a trade.",
	place = "That didn't work. Try again.", -- rev 129: a base synergy (only a forged request)
	stale = "That didn't work. Try again.",
} :: { [string]: string }

-- HuddleBase refusals (spec rev 129, Systems/Bonuses.base; Put on base).
UiText.huddleBaseReason = {
	hidden = "That synergy is not available.",
	members = "Catch every pet of this synergy first.",
	slots = "No room on your base",
	trade = "A pet of this synergy is in a trade.",
	place = "That didn't work. Try again.", -- a follow synergy (only a forged request)
	stale = "That didn't work. Try again.",
} :: { [string]: string }

UiText.panel.Huddles = UiText.huddles.tab -- the Collection card's tab (rev 111: "Pets | Synergies | Builds")
UiText.bestiary.abilities = "%s" -- rev 55: "On show: Thaw speed" / "Following: Sure-foot" (Logic/AlbumLogic)
UiText.bestiary.noAbilities = "Abilities: none" -- rev 55: Common to Rare
-- SHP-02 / SHP-03 (Shop agent block): the Shop panel, contextual offers, the festival banner and the
-- VIP daily reward. Offer names and effect texts live in shared/Products.luau (one place); prices are
-- the platform's live prices (GetProductInfoAsync), never typed here.
UiText.shop = {
	passes = "Permanent unlocks",
	boosts = "Boosts",
	coins = "Coins",
	price = "R$ %d", -- the live Robux price on a buy button
	buy = "Buy", -- a registered offer whose live price has not arrived (the Roblox prompt shows it)
	soon = "Soon", -- no Roblox id yet, or not for sale
	owned = "Owned",
	max = "Max", -- a timed boost at its stored-time cap
	wait = "...",
	active = "Active: %s left",
	festivalBy = "Festival by %s: %s left",
	gives = "Gives %s Coins",
	vipReward = "Daily reward: %s Coins",
	vipNext = "Next reward in %s",
	claim = "Claim",
	claimed = "Claimed",
	thanks = "%s is yours!",
	vipClaimed = "VIP reward: +%s Coins",
	-- the boost chips under the Coins pill and the festival banner
	chipHeat = "Heat Rush %s",
	chipIncome = "Income Rush %s",
	chipFestival = "Festival by %s %s",
	festivalStarted = "%s started a Festival: x2 Coins for everyone!",
	kiosk = "Festival",
	kioskAction = "Shop",
} :: { [string]: string }

-- TRD-01 trade window and request (GAME_SPEC §8 Trade window; minimal text, action-named buttons).
UiText.trade = {
	prompt = "Trade",
	request = "%s wants to trade",
	accept = "Accept",
	decline = "Decline",
	title = "Trade with %s",
	handle = "%s (@%s)", -- display name and username (audit L5)
	theyChanged = "Their offer changed", -- the status line while Ready and Confirm wait (audit M1)
	you = "You",
	add = "Add pets",
	done = "Done",
	ready = "Ready",
	unready = "Not ready",
	confirm = "Confirm",
	cancel = "Cancel",
	waiting = "Waiting",
	isReady = "Ready",
	confirmed = "Confirmed",
	countdown = "Trading in %d",
	committing = "Saving...",
	pickTitle = "Your pets",
	none = "No pets to offer",
	sent = "Trade request sent to %s",
	declined = "%s declined",
	expired = "No answer from %s",
	tradedToast = "Trade done!",
	history = "Trades",
	historyEmpty = "No trades yet",
	gave = "Gave",
	got = "Got",
	closed = {
		cancelled = "Trade cancelled",
		left = "Trade cancelled: %s left",
		changed = "Trade cancelled: an offer changed",
		full = "Trade cancelled: a collection is full",
		save = "Trade cancelled: saving failed, nothing changed",
		ledger = "Trade cancelled, nothing changed",
		busy = "Trade cancelled. Try again in a moment.",
		index = "Trade cancelled. Try again in a moment.", -- the trade index write failed (Codex audit M1)
		["trade policy"] = "Trade cancelled",
		paused = "Trading is paused right now.", -- spec rev 166 (SAFE-05): the trade kill switch
		checking = "Saving the trade. Those pets stay locked until it's done.",
		default = "Trade cancelled",
	} :: { [string]: string },
}

-- Co-thaw and Core Ice (ZON-07, COR-01; spec rev 93; Co-thaw agent block)
UiText.settings.helpers = "Helpers on my blocks"
UiText.reason.helpers = "No room to help on this block."
UiText.coreIce = {
	complete = "Cracked!",
	name = "Core Ice", -- the HUD chip and the block's chip
	live = "Now", -- the chip's second line while one stands in the crater
	rewarded = "Core Ice reward! +%s", -- toast with the Coins
	full = "Core Ice | Collection full",
	-- COR-02 (spec rev 147, R12)
	soon = "Soon", -- the chip's second line during the 20 s announcement
	warmth = "Core Warmth %s", -- the boost chip with the time left
	count = "%s %d/%d", -- the counter toast after a reward: the next Core Ice title, rewards, its goal
	-- spec rev 156: a tracer on the per-account cooldown (one toast; no explainer, owner's minimal text)
	rested = "No Core Ice reward this round",
}
-- COR-02 (spec rev 147, R12; Core Ice rework block): the announcement toast and the third Core Ice title
UiText.coreIceSoon = "Core Ice rising" -- one toast to everyone 20 s before the rise
UiText.titleName.coreWarden = "Core Warden"
UiText.titleHow.coreWarden = "Join 100 Core Ice thaws."
-- Seams block (build round 2026-12-05): block marks on the chip (R2: ZON-05 shell R29, ZON-09 rite R34)
UiText.seams = {
	shell = "Shell",
	rite = "Rite",
}
-- Spawns agent (2026-12-05): RAR-01 rare rest (the Bestiary chance line's rest, §3 Rare rest) and SOC-02
-- comet blocks (the server-wide banner, §11).
UiText.rare = {
	rest = "at most 1 per zone every %s",
	minutes = "%d-%d min",
	hours = "%d-%d h",
}
UiText.comet = {
	landed = "A comet landed in %s!",
	faded = "The comet faded",
	claimed = "%s claimed the comet!",
}
-- OVH-02 power modes (GAME_SPEC §8 Overheat and power): the mode buttons have no captions; these names
-- are only the buttons' accessible names (gamepad selection, screen readers), never drawn. The single
-- overheat toast (OVH-01's Notify "overheat"; the only text of an overheat).
UiText.power = {
	low = "Low power",
	normal = "Normal power",
	overdrive = "Overdrive",
	overheated = "Overheated",
}

-- ACH-01 / ZON-03 (GAME_SPEC R28, rev 111; content design/ACHIEVEMENTS.md): achievement names and how-to
-- lines by row id (Config/Achievements reads them; a title tier's how-to is UiText.titleHow), plus the
-- panel's fixed strings for ACH-02. Plain ASCII, minimal text.
UiText.achievements = {
	-- spec rev 158: the rail's one name for the panel (UiText.rail.Achievements)
	title = UiText.rail.Achievements,
	caption = UiText.rail.Achievements,
	zones = "Zones",
	general = "General",
	secrets = "Secrets",
	locked = "??????",
	hidden = "?",
	progress = "%s / %s",
	done = "%s",
	doneWithTitle = "%d trophies: title %s",
	doneWithPair = "%d trophies | %s | %s",
	doneMany = "%d trophies", -- spec rev 158: the panel's one name (was "%d achievements")
	coins = "+%s Coins",
	boost = "Income Rush %d min",
	boostTile = "%dm", -- the Income Rush reward tile's minutes
	-- ACH-02 toast (§8): one per completion, several merged into doneMany
	toastCoins = "%s: +%s Coins",
	toastBeam = "%s: new beam look",
	toastDecor = "%s: pen decor",
	toastBoost = "%s: Income x2 for %d min",
	toastEarned = "Income Rush %d min added to Items",
	toastTitle = "%s: title %s",
	toastSecret = "Secret found: %s",
	names = {
		["birch.catch5"] = "Five Friends",
		["birch.medium"] = "Bigger Block",
		["birch.sparkB"] = "Bright Spark",
		["birch.show4"] = "Open House",
		["birch.night"] = "Moonlit Pond",
		["birch.found12"] = "Birch Naturalist",
		["amber.dig"] = "Dig Deep",
		["amber.large"] = "Quarry Chunk",
		["amber.star2"] = "Two Stars",
		["amber.titan"] = "Titan Tamer",
		["amber.calm"] = "Cool Head",
		["amber.low"] = "Gentle Flame",
		["amber.found12"] = "Quarry Naturalist",
		["coral.shell"] = "Shell Shock",
		["coral.vanish"] = "Now You See It",
		["coral.large"] = "Reef Slab",
		["coral.rare3"] = "Rare Reef",
		["coral.shell5"] = "Shell Collector",
		["coral.titan"] = "Tide Titan",
		["coral.found12"] = "Reef Naturalist",
		["pine.night"] = "Night Shift",
		["pine.large"] = "Gorge Boulder",
		["pine.sparkA"] = "Star Spark",
		["pine.catch25"] = "Gorge Regular",
		["pine.od"] = "Full Power",
		["pine.nightAll"] = "Night Owl",
		["pine.found12"] = "Gorge Naturalist",
		["forge.overdrive"] = "Overdrive Burst",
		["forge.warm"] = "Warm Welcome",
		["forge.large"] = "Black Slab",
		["forge.epic"] = "Forge Find",
		["forge.catch40"] = "Forge Regular",
		["forge.warm5"] = "Vent Hopper",
		["forge.core"] = "Core Melt",
		["forge.found12"] = "Forge Naturalist",
		["grotto.large"] = "Cave Slab",
		["grotto.epic2"] = "Glow Pair",
		["grotto.variant"] = "Cave Shine",
		["grotto.catch50"] = "Grotto Regular",
		["grotto.star3"] = "Three Stars",
		["grotto.legend"] = "Lantern in the Dark",
		["grotto.core"] = "Deep Core",
		["grotto.found12"] = "Grotto Naturalist",
		["polar.slide"] = "Slip Slide",
		["polar.slick"] = "Skate Catch",
		["polar.large"] = "Ice Slab",
		["polar.epic3"] = "Polar Trio",
		["polar.night"] = "Polar Night",
		["polar.catch60"] = "Polar Regular",
		["polar.aurora"] = "Aurora Catch",
		["polar.titan"] = "Observatory Titan",
		["polar.found12"] = "Polar Naturalist",
		["sanctum.rite"] = "Rite of Thaw",
		["sanctum.legendary"] = "Radiant Treasure",
		["sanctum.sparkS"] = "Pure Spark",
		["sanctum.large5"] = "Crater Five",
		["sanctum.catch80"] = "Scar Regular",
		["sanctum.ray"] = "First Shard",
		["sanctum.rite5"] = "Rite Keeper",
		["sanctum.core"] = "Heart of the Star",
		["sanctum.found12"] = "Scar Naturalist",
		["gen.freed"] = "Pet Rescuer",
		["gen.rarity"] = "Rare Finds",
		["gen.divine"] = "Beyond the Ice",
		["gen.looks"] = "Rare Looks",
		["gen.zones"] = "Explorer",
		["gen.species"] = "Naturalist",
		["gen.albums"] = "Album Keeper",
		["gen.evolve"] = "Evolver",
		["gen.heater"] = "Heat Seeker",
		["gen.trades"] = "Trader",
		["gen.cores"] = "Core Crew",
		["gen.comets"] = "Comet Chaser",
		["gen.helped"] = "Helping Hand",
		["gen.snowfall"] = "Snow Angel",
		["gen.warmFront"] = "Meltwater",
		["gen.blizzard"] = "Blizzard Walker",
		["gen.aurora"] = "Night Light",
		["gen.brightEye"] = "Bright Eye",
		["gen.sparkScholar"] = "Spark Scholar",
		["gen.pristine"] = "Pristine Finder",
		["gen.fairy"] = "She was a fairy",
		["gen.gallery"] = "Full Gallery",
		["gen.pack"] = "Pack Leader",
		["gen.huddle"] = "Best Buddies",
		["gen.research"] = "Deep Research",
		["gen.secrets"] = "Wanderer",
	} :: { [string]: string },
	how = {
		["birch.catch5"] = "Catch 5 pets in Birch",
		["birch.medium"] = "Thaw a Medium block",
		["birch.sparkB"] = "Catch a pet with Spark B or better",
		["birch.show4"] = "Show 4 pets at your pen",
		["birch.night"] = "Catch a pet at night in Birch",
		["birch.found12"] = "Find 12 Birch species",
		["amber.dig"] = "Catch a digging pet",
		["amber.large"] = "Thaw a Large block in Amber",
		["amber.star2"] = "Evolve a pet to 2 stars",
		["amber.titan"] = "Thaw a Titan block in Amber",
		["amber.calm"] = "Thaw 5 blocks in Amber, heat under half",
		["amber.low"] = "Thaw a block in Low mode",
		["amber.found12"] = "Find 12 Amber species",
		["coral.shell"] = "Crack a shell block",
		["coral.vanish"] = "Catch a pet that vanishes",
		["coral.large"] = "Thaw a Large block in Coral",
		["coral.rare3"] = "Catch 3 Rare or better pets in Coral",
		["coral.shell5"] = "Crack 5 shell blocks",
		["coral.titan"] = "Thaw a Titan block in Coral",
		["coral.found12"] = "Find 12 Coral species",
		["pine.night"] = "Catch a night species",
		["pine.large"] = "Thaw a Large block in Pine",
		["pine.sparkA"] = "Catch a pet with Spark A or better",
		["pine.catch25"] = "Catch 25 pets in Pine",
		["pine.od"] = "Thaw a block in Overdrive in Pine",
		["pine.nightAll"] = "Find all 5 night species", -- rev 148: + Will-o'-Wisp
		["pine.found12"] = "Find 12 Pine species",
		["forge.overdrive"] = "Burst a layer in Overdrive",
		["forge.warm"] = "Thaw a warm block",
		["forge.large"] = "Thaw a Large block in Forge",
		["forge.epic"] = "Catch an Epic or better pet in Forge",
		["forge.catch40"] = "Catch 40 pets in Forge",
		["forge.warm5"] = "Thaw 5 warm blocks",
		["forge.core"] = "Thaw a Core block in Forge",
		["forge.found12"] = "Find 12 Forge species",
		["grotto.large"] = "Thaw a Large block in Grotto",
		["grotto.epic2"] = "Catch 2 Epic or better pets in Grotto",
		["grotto.variant"] = "Catch a Frost, Golden or Crystal pet in Grotto",
		["grotto.catch50"] = "Catch 50 pets in Grotto",
		["grotto.star3"] = "Evolve a pet to 3 stars",
		["grotto.legend"] = "Catch a Legendary or better pet in Grotto",
		["grotto.core"] = "Thaw a Core block in Grotto",
		["grotto.found12"] = "Find 12 Grotto species",
		["polar.slide"] = "Catch a sliding pet",
		["polar.slick"] = "Catch a pet on slick ice",
		["polar.large"] = "Thaw a Large block in Polar",
		["polar.epic3"] = "Catch 3 Epic or better pets in Polar",
		["polar.night"] = "Catch a pet at night in Polar",
		["polar.catch60"] = "Catch 60 pets in Polar",
		["polar.aurora"] = "Catch a pet that comes with the aurora",
		["polar.titan"] = "Thaw a Titan block in Polar",
		["polar.found12"] = "Find 12 Polar species",
		["sanctum.rite"] = "Thaw a rite block",
		["sanctum.legendary"] = "Catch a Legendary or better pet in the Radiant Scar",
		["sanctum.sparkS"] = "Catch a pet with Spark S or better",
		["sanctum.large5"] = "Thaw 5 Large blocks in the Radiant Scar",
		["sanctum.catch80"] = "Catch 80 pets in the Radiant Scar",
		["sanctum.ray"] = "Light a star shard",
		["sanctum.rite5"] = "Thaw 5 rite blocks",
		["sanctum.core"] = "Thaw a Core block in the Radiant Scar",
		["sanctum.found12"] = "Find 12 Radiant Scar species",
		["gen.gallery"] = "Show 10 pets at your pen",
		["gen.pack"] = "Own 5 follow slots",
		["gen.huddle"] = "Unlock a synergy",
		["gen.research"] = "Reach Bestiary research level 4",
	} :: { [string]: string },
}

-- SCAR-04 (R46, spec rev 147; Heartwood gate agent block): the Heartwood gate's SurfaceGui (its name, and
-- the player's own Overworld count until it opens) and the one toast when it opens.
UiText.heartwood = {
	name = "The Heartwood",
	count = "%d / %d species",
	opened = "The Heartwood is open",
} :: { [string]: string }

-- SCAR-06 (R47, spec rev 147; Great Ice block): the announcement toast (only players whose Heartwood is
-- open), the event block's chip name and the reward toasts. Minimal text: no timer, no schedule.
UiText.greatIce = {
	name = "Great Ice", -- the block's chip
	soon = "The Great Ice is rising", -- one toast at the announcement
	rewarded = "Great Ice reward! +%s", -- a full reward (the pet's reveal card shows the pet)
	coins = "Great Ice +%s", -- a melter without a full reward (half the Coins)
	full = "Great Ice | Collection full",
} :: { [string]: string }

-- Spec rev 150 (R8 active play): the boost chip while exhibit income runs faster after a catch (no timer and no
-- number: owner 2026-12-08, minimal text).
UiText.activity = {
	chip = "Active bonus",
} :: { [string]: string }

-- Spec rev 158 (owner 2026-12-09, on the "Core Warmth 3:42" chip: "I don't understand what it gives"): the
-- one-line tip under a boost chip, shown on hover, tap or gamepad selection (HudController, Logic/ChipTip).
-- The number is the applied one (ShopLogic.boostTip: Config/Modifiers, ActivityLogic), never typed here.
-- Spec rev 164 (OPS-02): server-wide live-ops boosts (Systems/LiveOps): the chip ("Coins x2 14:59", or the
-- boost's own short name), its tip and the start toast. Numbers come from the live record, never typed here.
UiText.liveOps = {
	chip = {
		coins = "Coins x%s %s",
		thaw = "Thaw x%s %s",
		catch = "Catch x%s %s",
		income = "Income x%s %s",
	} :: { [string]: string },
	named = "%s %s", -- a named boost: "Weekend Rush 14:59"
	tip = {
		coins = "Event: Coins x%s for everyone",
		thaw = "Event: Thaw speed x%s for everyone",
		catch = "Event: Catch ring x%s for everyone",
		income = "Income x%s | x24 cap",
	} :: { [string]: string },
	-- the start toast's line: "Event started: Coins x2 for everyone" (the tip's "Event:" prefix is not repeated)
	line = {
		coins = "Coins x%s for everyone",
		thaw = "Thaw speed x%s for everyone",
		catch = "Catch ring x%s for everyone",
		income = "Income x%s | x24 cap",
	} :: { [string]: string },
	started = "Event started: %s",
}

UiText.boostTip = {
	heatRush = "Thaw speed x%s",
	incomeRush = "Income x%s | x24 cap",
	festival = "Coins x%s for everyone",
	coreWarmth = "Thaw speed x%s",
	active = "Exhibit income x%s",
} :: { [string]: string }

return UiText
