--[[
	Category abilities ("traits") of fused pets, plus the Electrified mutation's lightning.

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
]]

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
		-- Fossils left on the ground crumble after this long.
		LIFETIME_SECONDS = 180,
		MAX_PER_PLOT = 8,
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

	-- Electrified mutation (Config/Modifiers): lightning strikes the pet now and then.
	LIGHTNING = {
		INTERVAL_SECONDS = 180,
		-- Strikes come this many times more often while a Storm event runs.
		STORM_MULTIPLIER = 5,
		INCOME_SECONDS = 60,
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
