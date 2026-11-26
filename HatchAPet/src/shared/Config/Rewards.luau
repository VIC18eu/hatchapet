--[[
	Retention rewards: daily streak, session playtime gifts, promo codes, daily and
	weekly quests, and achievements.

	Reward shapes (any reward can also carry `crystals = n` on top):
	  { kind = "Money", incomeMinutes = n, minimum = m } -> max(m, current income * n minutes)
	  { kind = "Dna", minimumRarityOrder = r }            -> random DNA of rarity order >= r
	  { kind = "Crystals", crystals = n }                  -> n crystals only

	Quests measure a stat from data.stats (or a derived value, see QuestService): progress
	is "stat now - stat when the quest was given", so every stat the game already counts
	can drive a quest without extra wiring.

	Free crystal income for an engaged player is roughly 50-70 💎 a day (quests ~40,
	daily streak ~10, gifts ~10) plus one-off achievements: Fusion Slot 2 (400 💎) is
	about a week of play, Slot 3 (1000 💎) a few weeks. Robux only makes it faster.
]]

local Rarities = require(script.Parent.Rarities)

export type Reward = {
	kind: "Money" | "Dna" | "Crystals",
	incomeMinutes: number?,
	minimum: number?,
	minimumRarityOrder: number?,
	crystals: number?,
}

-- "fusion": only offered once the player has fused before; "trade": once they have traded.
export type QuestRequirement = "fusion" | "trade"

export type QuestDefinition = {
	id: string,
	stat: string,
	description: string,
	target: number?,
	targetIncomeMinutes: number?,
	targetMinimum: number?,
	requires: QuestRequirement?,
	reward: Reward,
}

export type AchievementDefinition = {
	id: string,
	-- data.stats key, or a derived value: "SpeciesDiscovered", "TotalEarned", "BestFusionTier".
	stat: string,
	icon: string,
	title: string,
	-- `{n}` is replaced by the tier's target.
	description: string,
	tiers: { { target: number, crystals: number } },
}

local MINUTE = 60
local HOUR = 3600

local ORDER_RARE = Rarities.getOrder("Rare")
local ORDER_EPIC = Rarities.getOrder("Epic")
local ORDER_LEGENDARY = Rarities.getOrder("Legendary")

local DAILY_REWARDS: { Reward } = {
	{ kind = "Money", incomeMinutes = 5, minimum = 500 },
	{ kind = "Money", incomeMinutes = 10, minimum = 1_000, crystals = 5 },
	{ kind = "Dna", minimumRarityOrder = ORDER_RARE },
	{ kind = "Money", incomeMinutes = 20, minimum = 2_500, crystals = 10 },
	{ kind = "Dna", minimumRarityOrder = ORDER_EPIC },
	{ kind = "Money", incomeMinutes = 45, minimum = 10_000, crystals = 15 },
	{ kind = "Dna", minimumRarityOrder = ORDER_LEGENDARY, crystals = 40 },
}

local PLAYTIME_GIFTS: { { seconds: number, reward: Reward } } = {
	{ seconds = 5 * MINUTE, reward = { kind = "Money", incomeMinutes = 3, minimum = 300 } },
	{ seconds = 10 * MINUTE, reward = { kind = "Money", incomeMinutes = 5, minimum = 600 } },
	{ seconds = 20 * MINUTE, reward = { kind = "Dna", minimumRarityOrder = ORDER_RARE } },
	{ seconds = 30 * MINUTE, reward = { kind = "Money", incomeMinutes = 10, minimum = 2_000, crystals = 5 } },
	{ seconds = 45 * MINUTE, reward = { kind = "Money", incomeMinutes = 15, minimum = 5_000 } },
	{ seconds = 60 * MINUTE, reward = { kind = "Dna", minimumRarityOrder = ORDER_EPIC, crystals = 10 } },
}

-- Codes are case-insensitive; keys must be UPPERCASE.
local CODES: { [string]: Reward } = {
	RELEASE = { kind = "Money", incomeMinutes = 10, minimum = 1_000 },
	HATCH = { kind = "Dna", minimumRarityOrder = ORDER_RARE },
	CRYSTALS = { kind = "Crystals", crystals = 50 },
}

-- Daily quests: QUESTS_PER_DAY of these each UTC day, never two on the same stat.
local QUEST_POOL: { QuestDefinition } = {
	{ id = "Spin60", stat = "Spins", description = "Spin the DNA machine 60 times", target = 60,
		reward = { kind = "Money", incomeMinutes = 10, minimum = 1_000, crystals = 5 } },
	{ id = "Spin150", stat = "Spins", description = "Spin the DNA machine 150 times", target = 150,
		reward = { kind = "Money", incomeMinutes = 20, minimum = 3_000, crystals = 8 } },
	{ id = "Hatch4", stat = "Hatches", description = "Hatch 4 pets", target = 4,
		reward = { kind = "Money", incomeMinutes = 15, minimum = 2_000, crystals = 5 } },
	{ id = "Hatch10", stat = "Hatches", description = "Hatch 10 pets", target = 10,
		reward = { kind = "Dna", minimumRarityOrder = ORDER_RARE, crystals = 8 } },
	{ id = "BuyDna6", stat = "DnaBought", description = "Buy 6 DNA", target = 6,
		reward = { kind = "Money", incomeMinutes = 10, minimum = 1_000, crystals = 5 } },
	{ id = "HatchRare2", stat = "RareHatches", description = "Hatch 2 Rare or better pets", target = 2,
		reward = { kind = "Money", incomeMinutes = 20, minimum = 3_000, crystals = 6 } },
	{ id = "HatchEpic", stat = "EpicHatches", description = "Hatch an Epic or better pet", target = 1,
		reward = { kind = "Money", incomeMinutes = 30, minimum = 5_000, crystals = 10 } },
	{ id = "HatchModifier", stat = "ModifierHatches", description = "Hatch a Shiny, Gold, Rainbow or Aura pet", target = 1,
		reward = { kind = "Crystals", crystals = 10 } },
	{ id = "Collect", stat = "MoneyCollected", description = "Collect money from your pen",
		targetIncomeMinutes = 15, targetMinimum = 2_000,
		reward = { kind = "Money", incomeMinutes = 10, minimum = 1_500, crystals = 5 } },
	{ id = "Help2", stat = "IncubatorHelps", description = "Help 2 other players' incubators", target = 2,
		reward = { kind = "Money", incomeMinutes = 10, minimum = 1_500, crystals = 8 } },
	{ id = "Play20", stat = "PlaySeconds", description = "Play for 20 minutes", target = 20 * MINUTE,
		reward = { kind = "Money", incomeMinutes = 10, minimum = 1_000, crystals = 6 } },
	{ id = "Fuse1", stat = "Fusions", description = "Collect a fusion", target = 1, requires = "fusion",
		reward = { kind = "Money", incomeMinutes = 30, minimum = 50_000, crystals = 12 } },
}

-- Weekly quests: WEEKLY_QUESTS_COUNT of these each week (weeks start on Monday, UTC).
local WEEKLY_POOL: { QuestDefinition } = {
	{ id = "WeekHatch40", stat = "Hatches", description = "Hatch 40 pets", target = 40,
		reward = { kind = "Dna", minimumRarityOrder = ORDER_EPIC, crystals = 30 } },
	{ id = "WeekSpin600", stat = "Spins", description = "Spin the DNA machine 600 times", target = 600,
		reward = { kind = "Money", incomeMinutes = 60, minimum = 10_000, crystals = 25 } },
	{ id = "WeekRare12", stat = "RareHatches", description = "Hatch 12 Rare or better pets", target = 12,
		reward = { kind = "Money", incomeMinutes = 45, minimum = 10_000, crystals = 30 } },
	{ id = "WeekEpic4", stat = "EpicHatches", description = "Hatch 4 Epic or better pets", target = 4,
		reward = { kind = "Dna", minimumRarityOrder = ORDER_EPIC, crystals = 30 } },
	{ id = "WeekHelp10", stat = "IncubatorHelps", description = "Help 10 other players' incubators", target = 10,
		reward = { kind = "Money", incomeMinutes = 30, minimum = 5_000, crystals = 25 } },
	{ id = "WeekPlay3h", stat = "PlaySeconds", description = "Play for 3 hours", target = 3 * HOUR,
		reward = { kind = "Money", incomeMinutes = 60, minimum = 10_000, crystals = 30 } },
	{ id = "WeekCollect", stat = "MoneyCollected", description = "Collect lots of money from your pen",
		targetIncomeMinutes = 3 * 60, targetMinimum = 50_000,
		reward = { kind = "Money", incomeMinutes = 60, minimum = 10_000, crystals = 25 } },
	{ id = "WeekFuse3", stat = "Fusions", description = "Collect 3 fusions", target = 3, requires = "fusion",
		reward = { kind = "Dna", minimumRarityOrder = ORDER_LEGENDARY, crystals = 40 } },
	{ id = "WeekTrade3", stat = "Trades", description = "Complete 3 trades", target = 3, requires = "trade",
		reward = { kind = "Money", incomeMinutes = 30, minimum = 5_000, crystals = 25 } },
}

-- Claimed once all of the day's / week's quests are claimed.
local DAILY_BONUS: Reward = { kind = "Money", incomeMinutes = 15, minimum = 2_000, crystals = 25 }
local WEEKLY_BONUS: Reward = { kind = "Dna", minimumRarityOrder = ORDER_LEGENDARY, crystals = 100 }

-- Achievements: permanent goals with tiers; each tier pays crystals once.
local ACHIEVEMENTS: { AchievementDefinition } = {
	{ id = "Hatcher", stat = "Hatches", icon = "🥚", title = "Hatcher", description = "Hatch {n} pets",
		tiers = { { target = 10, crystals = 10 }, { target = 50, crystals = 20 }, { target = 200, crystals = 40 }, { target = 1_000, crystals = 80 }, { target = 5_000, crystals = 150 } } },
	{ id = "Spinner", stat = "Spins", icon = "🧬", title = "DNA Spinner", description = "Spin the DNA machine {n} times",
		tiers = { { target = 100, crystals = 10 }, { target = 500, crystals = 20 }, { target = 2_500, crystals = 40 }, { target = 10_000, crystals = 80 } } },
	{ id = "LuckyFinds", stat = "RareHatches", icon = "💙", title = "Lucky Finds", description = "Hatch {n} Rare or better pets",
		tiers = { { target = 5, crystals = 10 }, { target = 50, crystals = 25 }, { target = 250, crystals = 50 }, { target = 1_000, crystals = 100 } } },
	{ id = "EpicHunter", stat = "EpicHatches", icon = "💜", title = "Epic Hunter", description = "Hatch {n} Epic or better pets",
		tiers = { { target = 3, crystals = 15 }, { target = 25, crystals = 30 }, { target = 100, crystals = 60 }, { target = 500, crystals = 120 } } },
	{ id = "Collector", stat = "SpeciesDiscovered", icon = "📖", title = "Collector", description = "Discover {n} species in the Index",
		tiers = { { target = 5, crystals = 10 }, { target = 15, crystals = 25 }, { target = 30, crystals = 50 }, { target = 45, crystals = 100 }, { target = 55, crystals = 200 } } },
	{ id = "Tycoon", stat = "TotalEarned", icon = "💰", title = "Tycoon", description = "Earn {n} in total",
		tiers = { { target = 1e4, crystals = 10 }, { target = 1e6, crystals = 20 }, { target = 1e8, crystals = 40 }, { target = 1e10, crystals = 80 }, { target = 1e12, crystals = 150 } } },
	{ id = "MadScientist", stat = "Fusions", icon = "🧪", title = "Mad Scientist", description = "Collect {n} fusions",
		tiers = { { target = 1, crystals = 25 }, { target = 5, crystals = 50 }, { target = 25, crystals = 100 }, { target = 100, crystals = 200 } } },
	{ id = "FusionTier", stat = "BestFusionTier", icon = "🌀", title = "Next Generation", description = "Create a tier {n} fusion",
		tiers = { { target = 1, crystals = 25 }, { target = 3, crystals = 50 }, { target = 5, crystals = 100 }, { target = 10, crystals = 200 } } },
	{ id = "HelpingHand", stat = "IncubatorHelps", icon = "🤝", title = "Helping Hand", description = "Help {n} other players' incubators",
		tiers = { { target = 5, crystals = 10 }, { target = 25, crystals = 25 }, { target = 100, crystals = 50 }, { target = 500, crystals = 100 } } },
	{ id = "Trader", stat = "Trades", icon = "🔁", title = "Trader", description = "Complete {n} trades",
		tiers = { { target = 1, crystals = 10 }, { target = 10, crystals = 25 }, { target = 50, crystals = 50 } } },
	{ id = "Dedicated", stat = "PlaySeconds", icon = "⏰", title = "Dedicated", description = "Play for {n}",
		tiers = { { target = 1 * HOUR, crystals = 10 }, { target = 10 * HOUR, crystals = 30 }, { target = 50 * HOUR, crystals = 75 }, { target = 200 * HOUR, crystals = 150 } } },
}

-- Free gift in the shop every few hours: a reason to open the shop regularly.
local SHOP_GIFT = {
	cooldownSeconds = 4 * 3600,
	reward = { kind = "Money", incomeMinutes = 5, minimum = 300, crystals = 3 } :: Reward,
}

return table.freeze({
	SHOP_GIFT = SHOP_GIFT,
	DAILY_REWARDS = DAILY_REWARDS,
	DAILY_RESET_SECONDS = 24 * 3600,
	DAILY_STREAK_BREAK_SECONDS = 48 * 3600,
	PLAYTIME_GIFTS = PLAYTIME_GIFTS,
	CODES = CODES,
	QUEST_POOL = QUEST_POOL,
	QUESTS_PER_DAY = 4,
	WEEKLY_POOL = WEEKLY_POOL,
	WEEKLY_QUESTS_COUNT = 4,
	DAILY_BONUS = DAILY_BONUS,
	WEEKLY_BONUS = WEEKLY_BONUS,
	ACHIEVEMENTS = ACHIEVEMENTS,
	-- Unix time 0 was a Thursday; shifting by 3 days makes weeks start on Monday.
	WEEK_OFFSET_SECONDS = 3 * 24 * 3600,
	WEEK_SECONDS = 7 * 24 * 3600,
})
