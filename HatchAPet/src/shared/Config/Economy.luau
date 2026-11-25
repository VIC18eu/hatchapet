--[[
	Economy tuning. Every price curve in the game is defined here so balancing
	never requires touching gameplay code.
]]

local HOUR = 3600

local Economy = {
	STARTING_MONEY = 100,

	-- Twice Roblox's default (16): plots and the plaza are big, so normal walking feels
	-- slow. The Fast Feet pass multiplies it (see Products).
	CHARACTER_WALK_SPEED = 32,

	-- Extra pen income while at least one Roblox friend is in the same server (FriendService).
	FRIEND_INCOME_BONUS = 0.1,

	OFFLINE_INCOME_RATE = 0.25,
	OFFLINE_CAP_SECONDS = 8 * HOUR,

	PEN_START_CAPACITY = 5,
	PEN_MAX_CAPACITY = 30,
	PEN_BASE_EXPANSION_COST = 30_000,
	PEN_EXPANSION_COST_GROWTH = 1.7,

	INCUBATOR_START_COUNT = 1,
	INCUBATOR_MAX_COUNT = 7,
	-- Cost of owning N incubators: any locked incubator can be bought, and the
	-- price depends only on how many the player already owns (index = new count).
	INCUBATOR_COSTS = {
		[2] = 1_000,
		[3] = 25_000,
		[4] = 500_000,
		[5] = 10_000_000,
		[6] = 250_000_000,
		[7] = 5_000_000_000,
	},
	-- Other players can help an incubating DNA once, cutting this share of its total time.
	INCUBATOR_HELP_TIME_REDUCTION = 0.25,
	-- The helper must stand this close to the incubator (server-side check).
	INCUBATOR_HELP_MAX_DISTANCE = 20,

	LUCK_MAX_LEVEL = 10,
	LUCK_BASE_COST = 2_500,
	LUCK_COST_GROWTH = 6,
	LUCK_BONUS_PER_LEVEL = 0.05,

	DNA_INVENTORY_CAP = 25,
	PET_INVENTORY_CAP = 300,

	-- Pets and DNA sell back for this share of their value (see PetMath.getPetValue).
	SELL_RATE = 0.5,

	-- Weight multiplier rolled per pet at hatch. Most pets land near 1x; "Huge" pets are rare.
	-- Size and income both scale with the weight multiplier.
	WEIGHT_TIERS = {
		{ chance = 0.005, min = 2.5, max = 3.0, label = "HUGE" },
		{ chance = 0.045, min = 1.5, max = 2.5, label = "Big" },
		{ chance = 0.950, min = 0.5, max = 1.5, label = nil },
	},
	HUGE_WEIGHT_THRESHOLD = 2.5,
	-- Game pass money / luck boosts live with each pass in Config.Products.

	-- Onboarding: the very first DNA hatches fast so the tutorial shows the whole loop.
	FIRST_HATCH_SECONDS = 20,
	TUTORIAL_REWARD_MONEY = 500,
}

function Economy.getPenExpansionCost(currentCapacity: number): number?
	if currentCapacity >= Economy.PEN_MAX_CAPACITY then
		return nil
	end
	local expansionsDone = currentCapacity - Economy.PEN_START_CAPACITY
	local cost = Economy.PEN_BASE_EXPANSION_COST * Economy.PEN_EXPANSION_COST_GROWTH ^ expansionsDone
	return math.floor(cost)
end

-- Price of the next incubator for a player who owns `ownedCount` of them.
function Economy.getIncubatorCost(ownedCount: number): number?
	return Economy.INCUBATOR_COSTS[ownedCount + 1]
end

function Economy.getLuckUpgradeCost(currentLevel: number): number?
	if currentLevel >= Economy.LUCK_MAX_LEVEL then
		return nil
	end
	return math.floor(Economy.LUCK_BASE_COST * Economy.LUCK_COST_GROWTH ^ currentLevel)
end

return table.freeze(Economy)
