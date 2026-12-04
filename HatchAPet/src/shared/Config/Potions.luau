--[[
	Mutation potions: sold for money at the Potion Stall in the hub (PotionService) and
	used on a DNA that is incubating. When that DNA hatches, the potion's mutation is
	rolled with its chance multiplied by the potion tier.

	  - One potion per mutation, each in three tiers (TIERS). A DNA keeps the best tier
	    used of each mutation, so a Shiny and a Gold potion can both be on one DNA.
	  - Weather mutations (Electrified, Astral...) normally only roll during their event;
	    with a potion on the DNA they can roll any time.
	  - Price = minutes of the buyer's current income (never less than MIN_PRICE_PER_MINUTE per minute), so the
	    stall stays a money sink from the first pets to the late game.

	Owned potions: data.potions[Potions.getKey(modifierId, tier)] = count.
	On an incubating DNA: slot.potions[modifierId] = tier.
]]

local Modifiers = require(script.Parent.Modifiers)

export type Tier = {
	tier: number,
	displayName: string,
	-- The mutation's chance is multiplied by this on the DNA it is used on.
	chanceMultiplier: number,
	-- Price = the mutation's BASE_MINUTES x this, in minutes of the buyer's income.
	priceFactor: number,
}

local TIERS: { Tier } = {
	{ tier = 1, displayName = "Small", chanceMultiplier = 3, priceFactor = 1 },
	{ tier = 2, displayName = "Big", chanceMultiplier = 6, priceFactor = 3 },
	{ tier = 3, displayName = "Mega", chanceMultiplier = 12, priceFactor = 8 },
}

--[[
	Minutes of income a Small potion of each mutation costs. Rarer and stronger
	mutations cost more. Every modifier needs an entry (asserted below).
]]
local BASE_MINUTES: { [string]: number } = {
	Shiny = 3,
	Gold = 6,
	Rainbow = 12,
	Aura = 25,
	Electrified = 8,
	Astral = 8,
	Molten = 8,
	Frozen = 8,
	Shadow = 10,
}

local Potions = {
	TIERS = TIERS,
	BASE_MINUTES = BASE_MINUTES,
	-- Floor for low incomes: a potion never costs less than this per minute of its price,
	-- so rarer mutations stay pricier even for new players.
	MIN_PRICE_PER_MINUTE = 1_000,
	-- Most potions of one kind (mutation + tier) a player can hold.
	MAX_OWNED = 99,
	-- Stall sign and the alchemist who runs it (bottles use each mutation's colour).
	STALL_TITLE = "POTIONS",
	NPC_NAME = "Mira the Alchemist",
	-- Avatar catalog items the alchemist wears (HumanoidDescription properties). If one
	-- is taken off the catalog she is built without them (PotionStallNpc).
	NPC_OUTFIT = table.freeze({
		HatAccessory = "2463692069", -- Knit Witch Hat (Roblox)
		HairAccessory = "7193455510", -- Braided Hair - Red (Roblox)
		Shirt = 14723384928, -- Black and Purple Halloween Witch
		Pants = 14723387759, -- Black and Purple Halloween Witch
	}),
}

for _, modifier in Modifiers.List do
	assert(BASE_MINUTES[modifier.id], `Config.Potions: no BASE_MINUTES for modifier {modifier.id}`)
end

function Potions.getKey(modifierId: string, tier: number): string
	return `{modifierId}:{tier}`
end

function Potions.getTier(tier: number): Tier?
	return TIERS[tier]
end

function Potions.isValid(modifierId: unknown, tier: unknown): boolean
	return type(modifierId) == "string"
		and Modifiers.ById[modifierId] ~= nil
		and type(tier) == "number"
		and TIERS[tier] ~= nil
end

-- Money price of one potion for a player who earns `incomePerSecond`.
function Potions.getPrice(modifierId: string, tier: number, incomePerSecond: number): number
	local tierConfig = TIERS[tier]
	local minutes = BASE_MINUTES[modifierId] * tierConfig.priceFactor
	local minimum = Potions.MIN_PRICE_PER_MINUTE * minutes
	return math.floor(math.max(minimum, incomePerSecond * minutes * 60))
end

-- Chance multiplier per mutation for the potions on a DNA ({ [modifierId] = tier }).
function Potions.getChanceMultipliers(slotPotions: { [string]: number }?): { [string]: number }
	local multipliers = {}
	for modifierId, tier in slotPotions or {} do
		local tierConfig = TIERS[tier]
		if tierConfig then
			multipliers[modifierId] = tierConfig.chanceMultiplier
		end
	end
	return multipliers
end

return table.freeze(Potions)
