--[[
	Retention rewards: daily streak, session playtime gifts, promo codes and daily quests.

	Reward shapes:
	  { kind = "Money", incomeMinutes = n, minimum = m } -> max(m, current income * n minutes)
	  { kind = "Dna", minimumRarityOrder = r }            -> random DNA of rarity order >= r
]]

export type Reward = {
	kind: "Money" | "Dna",
	incomeMinutes: number?,
	minimum: number?,
	minimumRarityOrder: number?,
}

export type QuestDefinition = {
	id: string,
	stat: string,
	description: string,
	target: number?,
	targetIncomeMinutes: number?,
	targetMinimum: number?,
	reward: Reward,
}

local MINUTE = 60

local DAILY_REWARDS: { Reward } = {
	{ kind = "Money", incomeMinutes = 5, minimum = 500 },
	{ kind = "Money", incomeMinutes = 10, minimum = 1_000 },
	{ kind = "Dna", minimumRarityOrder = 3 },
	{ kind = "Money", incomeMinutes = 20, minimum = 2_500 },
	{ kind = "Dna", minimumRarityOrder = 4 },
	{ kind = "Money", incomeMinutes = 45, minimum = 10_000 },
	{ kind = "Dna", minimumRarityOrder = 5 },
}

local PLAYTIME_GIFTS: { { seconds: number, reward: Reward } } = {
	{ seconds = 5 * MINUTE, reward = { kind = "Money", incomeMinutes = 3, minimum = 300 } },
	{ seconds = 10 * MINUTE, reward = { kind = "Money", incomeMinutes = 5, minimum = 600 } },
	{ seconds = 20 * MINUTE, reward = { kind = "Dna", minimumRarityOrder = 3 } },
	{ seconds = 30 * MINUTE, reward = { kind = "Money", incomeMinutes = 10, minimum = 2_000 } },
	{ seconds = 45 * MINUTE, reward = { kind = "Money", incomeMinutes = 15, minimum = 5_000 } },
	{ seconds = 60 * MINUTE, reward = { kind = "Dna", minimumRarityOrder = 4 } },
}

-- Codes are case-insensitive; keys must be UPPERCASE.
local CODES: { [string]: Reward } = {
	RELEASE = { kind = "Money", incomeMinutes = 10, minimum = 1_000 },
	HATCH = { kind = "Dna", minimumRarityOrder = 3 },
}

local QUEST_POOL: { QuestDefinition } = {
	{ id = "Spin50", stat = "Spins", description = "Spin the DNA machine 50 times", target = 50,
		reward = { kind = "Money", incomeMinutes = 10, minimum = 1_000 } },
	{ id = "Spin150", stat = "Spins", description = "Spin the DNA machine 150 times", target = 150,
		reward = { kind = "Money", incomeMinutes = 20, minimum = 3_000 } },
	{ id = "Hatch3", stat = "Hatches", description = "Hatch 3 pets", target = 3,
		reward = { kind = "Money", incomeMinutes = 15, minimum = 2_000 } },
	{ id = "Hatch8", stat = "Hatches", description = "Hatch 8 pets", target = 8,
		reward = { kind = "Dna", minimumRarityOrder = 3 } },
	{ id = "BuyDna5", stat = "DnaBought", description = "Buy 5 DNA", target = 5,
		reward = { kind = "Money", incomeMinutes = 10, minimum = 1_000 } },
	{ id = "HatchRare", stat = "RareHatches", description = "Hatch a Rare or better pet", target = 1,
		reward = { kind = "Money", incomeMinutes = 20, minimum = 3_000 } },
	{ id = "Collect", stat = "MoneyCollected", description = "Collect money from your pen",
		targetIncomeMinutes = 15, targetMinimum = 2_000,
		reward = { kind = "Money", incomeMinutes = 10, minimum = 1_500 } },
}

-- Free gift in the shop every few hours: a reason to open the shop regularly.
local SHOP_GIFT = {
	cooldownSeconds = 4 * 3600,
	reward = { kind = "Money", incomeMinutes = 5, minimum = 300 } :: Reward,
}

return table.freeze({
	SHOP_GIFT = SHOP_GIFT,
	DAILY_REWARDS = DAILY_REWARDS,
	DAILY_RESET_SECONDS = 24 * 3600,
	DAILY_STREAK_BREAK_SECONDS = 48 * 3600,
	PLAYTIME_GIFTS = PLAYTIME_GIFTS,
	CODES = CODES,
	QUEST_POOL = QUEST_POOL,
	QUESTS_PER_DAY = 3,
})
