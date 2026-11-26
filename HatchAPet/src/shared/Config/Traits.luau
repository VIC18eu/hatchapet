--[[
	Category abilities ("traits") of fused pets, plus the powers of the weather mutations
	(Config/Modifiers: Electrified, Astral, Molten, Frozen, Shadow).

	A fused pet stores `fusion.traits = { [traitId] = level }`. Fusing two pets of the same
	category gives that category's trait at (best parent level + 1), up to MAX_LEVEL.
	Fusing different categories makes a Hybrid that keeps up to MAX_PER_PET traits from
	its parents at their level, but can never level them up (see FusionGenetics).

	Traits work while the pet is in the pen and its owner is in the zoo. Each pet rolls
	on its own every second: the chance is 1 / intervalSeconds[level], so on average it
	acts once per interval. Rewards in "income seconds" are seconds of THAT pet's income
	with the owner's multipliers (passes, boosts, events).

	  Digger (Primordial): buries a fossil somewhere in the pen. The owner walks over it to
	    dig it up. Rarely a Golden Fossil, announced to the server.
	  Stork  (Sky):        flies to an incubating DNA and cuts its time.
	  Pinata (Chaos):      a piñata appears in the pen. Anyone can hit it: visitors earn
	    seconds of their own income, the owner earns seconds of the pet's income per hit,
	    plus a bonus when it breaks.
	  Bottle (Ocean):      a message in a bottle washes up in the pen. The owner walks over
	    it to open it: money, crystals or a random DNA.
	  Wish   (Mystic):     a wishing star falls into the pen. The owner catches it for a
	    random wish: lucky boost, money boost, faster incubators or crystals.
	  Stampede (Wild):     the Wild pets run around the pen and pay seconds of income for
	    every different kind of pet in the pen, so a varied pen pays more.

	Weather mutations work the same way (MUTATIONS, one roll per second, EVENT_MULTIPLIER
	times more often while their own event runs), except Frozen, which fills an ice
	block in the pen over time (FROZEN).

	Bonus crystals (bottles, wishes, stardust, meteors) stop at DAILY_CRYSTAL_CAP per
	UTC day (CrystalService.grantCapped).
]]

local Rarities = require(script.Parent.Rarities)

export type Trait = {
	id: string,
	displayName: string,
	icon: string,
	categoryId: string,
	description: string,
	-- Average seconds between activations, by level (index = level).
	intervalSeconds: { number },
}

local MAX_LEVEL = 5

local TRAIT_LIST: { Trait } = {
	{
		id = "Digger",
		displayName = "Fossil Digger",
		icon = "🦴",
		categoryId = "Primordial",
		description = "Buries fossils in your pen. Walk over them to dig up money!",
		intervalSeconds = { 300, 250, 210, 170, 130 },
	},
	{
		id = "Stork",
		displayName = "Stork",
		icon = "🪶",
		categoryId = "Sky",
		description = "Flies to your incubators and makes DNA hatch sooner.",
		intervalSeconds = { 240, 210, 180, 150, 120 },
	},
	{
		id = "Pinata",
		displayName = "Piñata",
		icon = "🪅",
		categoryId = "Chaos",
		description = "Turns into a piñata anyone can hit. Visitors earn too!",
		intervalSeconds = { 900, 780, 660, 540, 420 },
	},
	{
		id = "Bottle",
		displayName = "Message in a Bottle",
		icon = "🍾",
		categoryId = "Ocean",
		description = "Bottles wash up in your pen with money, crystals or DNA inside!",
		intervalSeconds = { 360, 310, 260, 220, 180 },
	},
	{
		id = "Wish",
		displayName = "Wishing Star",
		icon = "🌠",
		categoryId = "Mystic",
		description = "Stars fall into your pen. Catch one to make a wish!",
		intervalSeconds = { 420, 360, 300, 250, 200 },
	},
	{
		id = "Stampede",
		displayName = "Stampede",
		icon = "🐾",
		categoryId = "Wild",
		description = "Runs wild around the pen. Pays more for every different pet you keep!",
		intervalSeconds = { 360, 300, 250, 210, 170 },
	},
}

local traitsById: { [string]: Trait } = {}
for _, trait in TRAIT_LIST do
	assert(#trait.intervalSeconds == MAX_LEVEL, `Trait {trait.id} needs one interval per level`)
	traitsById[trait.id] = trait
end

local Traits = {
	List = TRAIT_LIST,
	ById = traitsById,
	MAX_LEVEL = MAX_LEVEL,
	-- Hybrids keep at most this many traits (the highest levels win).
	MAX_PER_PET = 2,

	DIGGER = {
		FOSSIL_INCOME_SECONDS = 60,
		GOLDEN_INCOME_SECONDS = 600,
		GOLDEN_CHANCE = { 0.03, 0.04, 0.05, 0.06, 0.08 },
	},

	STORK = {
		SECONDS_CUT = { 20, 25, 30, 40, 50 },
	},

	PINATA = {
		HITS = 12,
		LIFETIME_SECONDS = 90,
		HIT_COOLDOWN_SECONDS = 0.2,
		MAX_HIT_DISTANCE = 14,
		-- Seconds of the piñata pet's income the owner gets per hit (by anyone).
		OWNER_INCOME_SECONDS_PER_HIT = { 6, 8, 10, 12, 15 },
		-- Extra seconds of the pet's income for the owner when it breaks.
		OWNER_BREAK_BONUS_SECONDS = { 30, 40, 50, 60, 75 },
		-- Visitors earn seconds of their OWN income per hit, at least the minimum.
		VISITOR_INCOME_SECONDS_PER_HIT = 8,
		VISITOR_MINIMUM_PER_HIT = 100,
	},

	-- Shared by the pickups that sit in the pen until the owner walks over them.
	PICKUP = {
		LIFETIME_SECONDS = 180,
		MAX_PER_PLOT = 10,
	},

	-- Crystals all abilities together can give a player per UTC day.
	DAILY_CRYSTAL_CAP = 40,

	BOTTLE = {
		-- Weights of what is inside; DNA rarity and crystals grow with the level.
		CONTENT_WEIGHTS = { Money = 60, Crystals = 22, Dna = 18 },
		MONEY_INCOME_SECONDS = 180,
		CRYSTALS = { 2, 3, 4, 5, 6 },
		-- Minimum DNA rarity order per level (Config/Rarities).
		DNA_MIN_RARITY = {
			Rarities.getOrder("Rare"),
			Rarities.getOrder("SuperRare"),
			Rarities.getOrder("SuperRare"),
			Rarities.getOrder("Epic"),
			Rarities.getOrder("Legendary"),
		},
	},

	WISH = {
		-- Weights of the wishes a star can grant.
		WISH_WEIGHTS = { Lucky = 30, Rich = 30, Time = 25, Crystals = 15 },
		-- Lucky / Rich wishes run the crystal shop boosts (Config/Crystals) for this long.
		BOOST_SECONDS = { 60, 90, 120, 150, 180 },
		-- Time wish: every incubating DNA gets this much closer.
		INCUBATOR_SECONDS = { 60, 90, 120, 150, 180 },
		CRYSTALS = { 3, 4, 5, 6, 8 },
		-- Seconds between the star appearing in the sky and landing (client animation).
		FALL_SECONDS = 1,
	},

	STAMPEDE = {
		-- Seconds of the Wild pet's income per different kind of pet in the pen.
		INCOME_SECONDS_PER_KIND = { 3, 4, 5, 6, 8 },
		-- Kinds counted at most (a full, varied pen).
		MAX_KINDS = 20,
		-- How long the pets run on clients.
		RUN_SECONDS = 4,
	},

	-- Weather mutations that act on a timer, by modifier id. INTERVAL_SECONDS is the
	-- average time between activations, EVENT_MULTIPLIER speeds it up during the event
	-- that grants the mutation (Config/Modifiers eventId).
	MUTATIONS = {
		-- Lightning strikes the pet: seconds of its income.
		Electrified = { INTERVAL_SECONDS = 180, EVENT_MULTIPLIER = 5, INCOME_SECONDS = 60 },
		-- Stardust pickup: crystals, or seconds of income once the daily cap is reached.
		Astral = { INTERVAL_SECONDS = 300, EVENT_MULTIPLIER = 3, CRYSTALS = 2, FALLBACK_INCOME_SECONDS = 60 },
		-- A lava puddle that cools into a gold nugget pickup after COOL_SECONDS.
		Molten = { INTERVAL_SECONDS = 200, EVENT_MULTIPLIER = 3, COOL_SECONDS = 3, INCOME_SECONDS = 90 },
		-- A shadow copy of another pen pet earns that pet's income for SECONDS.
		Shadow = { INTERVAL_SECONDS = 300, EVENT_MULTIPLIER = 3, SECONDS = 60 },
	},

	-- Frozen: an ice block in the pen banks a share of the pet's income per second, up
	-- to CAP_SECONDS of banking. The owner walks into it to smash it and get the money;
	-- a new block freezes REFREEZE_SECONDS later. Banks live in memory (lost on leave).
	FROZEN = {
		BANK_INCOME_SHARE = 0.25,
		CAP_SECONDS = 1800,
		REFREEZE_SECONDS = 20,
	},
}

function Traits.get(traitId: string): Trait
	local trait = traitsById[traitId]
	assert(trait, `Unknown trait id: {traitId}`)
	return trait
end

-- Clamps any stored level to 1..MAX_LEVEL (data from older versions or edits).
function Traits.clampLevel(level: unknown): number
	local number = if type(level) == "number" and level == level then level else 1
	return math.clamp(math.floor(number), 1, MAX_LEVEL)
end

return table.freeze(Traits)
