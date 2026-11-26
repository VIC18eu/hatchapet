--[[
	Fusion Machine tuning (late game, endless loop).

	Two pets go into the machine and come out as one new pet that keeps the looks,
	the modifiers and (boosted) the income of both. Fusions can be fused again
	forever: every generation adds a tier, costs more and earns more.

	Formulas (see FusionGenetics):
	  tier        = max(tier A, tier B) + 1                      (normal pets are tier 0)
	  base income = (raw income A + raw income B) * incomeBonus(tier)
	                raw income = income before modifiers (species base * weight,
	                or a fusion's own base income)
	  modifiers   = union of both parents, plus a chance to mutate a missing one
	  income      = base income * modifier multiplier  (always >= 1.5x both parents together)
	  cost        = (income A + income B) * COST_INCOME_SECONDS * COST_TIER_GROWTH^(tier - 1)
	                income here already includes rarity, weight and modifiers
	  duration    = min(BASE_DURATION + (tier - 1) * DURATION_PER_TIER, MAX_DURATION)
]]

local Rarities = require(script.Parent.Rarities)

local HOUR = 3600
local MINUTE = 60

local Fusion = {
	-- Super Rare-or-better pets (and fusions) can be fused, so fusing starts in the mid game
	-- and keeps lower-tier pets worth keeping.
	MIN_RARITY_ORDER = Rarities.getOrder("SuperRare"),

	INCOME_BONUS_BASE = 1.5,
	INCOME_BONUS_PER_TIER = 0.05,
	INCOME_BONUS_MAX = 2.5,

	COST_INCOME_SECONDS = 2 * HOUR,
	COST_TIER_GROWTH = 1.1,
	MIN_COST = 25_000,

	BASE_DURATION_SECONDS = 1 * HOUR,
	DURATION_PER_TIER_SECONDS = 20 * MINUTE,
	MAX_DURATION_SECONDS = 6 * HOUR,

	-- What a fused pet is worth (selling, see PetMath.getPetValue): its income over this
	-- many seconds. Far below the fusion cost, so fusing to sell can never be farmed.
	VALUE_PAYBACK_SECONDS = 1 * HOUR,

	-- Cancelling gives the pets back and refunds this share of the price.
	CANCEL_REFUND_RATE = 0.5,

	-- Missing modifiers can appear on the result: chance = modifier chance * this * luck.
	MUTATION_CHANCE_MULTIPLIER = 30,
	MUTATION_MAX_CHANCE = 0.5,

	-- Fusions of this tier or higher are announced to the whole server.
	ANNOUNCE_MIN_TIER = 1,

	-- Safety ceiling so endless fusing never reaches infinity (DataStores reject it).
	MAX_VALUE = 1e290,

	-- Visual size of the result (weight multiplier, also clamped by PetMath.getVisualScale).
	WEIGHT_MIN = 0.5,
	WEIGHT_MAX = 3,
	WEIGHT_BONUS = 0.1,

	-- Rarity colour of each tier walks around the colour wheel, starting at magenta.
	TIER_HUE_START = 0.86,
	TIER_HUE_STEP = 0.11,

	MAX_NAME_LENGTH = 14,
}

return table.freeze(Fusion)
