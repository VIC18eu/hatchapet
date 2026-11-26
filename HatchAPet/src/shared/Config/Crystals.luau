--[[
	Crystals 💎: the premium currency.

	Earned for free from quests, achievements, daily rewards and gifts, or bought with
	Robux (Config.Products, category "Crystals"). They only ever buy TIME and CONVENIENCE
	(speed-ups, fusion slots, timed boosts) or things that also exist for Robux at the
	same value, so a free player can reach everything by playing.
	Crystals can't be traded or sold (no real-money trading, no laundering).

	Value scale (what a crystal is worth): the smallest pack is ~5 💎 per Robux and an
	active free player earns ~100 💎 a day from quests and rewards. Prices are set
	against both: a cheap convenience costs less than a day of play, a big permanent
	upgrade (fusion slot) takes a couple of weeks for free or one mid-size pack.

	Speed-ups: price = ceil(base * remainingMinutes ^ exponent), at least 1. The exponent
	< 1 makes long timers cheaper per minute, and the price drops live as the timer runs,
	so waiting is always a fair option.
	  Incubator (cheap, early game):  1 min = 2 💎 · 7 min = 9 · 20 min = 19 · 1 h = 44
	  Fusion (late game, expensive):  10 min = 48 💎 · 30 min = 114 · 2 h = 346 · 6 h = 832
]]

local NumberFormat = require(script.Parent.Parent.Util.NumberFormat)
local Rarities = require(script.Parent.Rarities)

local MINUTE = 60
local HOUR = 3600
local DAY = 24 * HOUR

export type ShopItem = {
	key: string,
	kind: "Boost" | "Dna",
	displayName: string,
	description: string,
	icon: string,
	color: Color3,
	crystalPrice: number,
	-- Boosts: how long one purchase lasts (buying again extends it).
	durationSeconds: number?,
	incomeMultiplier: number?,
	luckBonus: number?,
	-- DNA: random DNA of at least this rarity order (odds disclosed, like crates).
	minimumRarityOrder: number?,
	-- Paid random items and probability boosts are hidden where PolicyService restricts them.
	isPaidRandom: boolean?,
}

export type FusionSlot = {
	crystalPrice: number?,
	productKey: string?, -- Robux alternative (Config.Products)
	color: Color3,
	colorName: string,
}

local SHOP_ITEMS: { ShopItem } = {
	{
		key = "MoneyRush",
		kind = "Boost",
		displayName = "Money Rush",
		description = "x2 money from all your pets!",
		icon = "⚡",
		color = Color3.fromRGB(70, 200, 60),
		crystalPrice = 120,
		durationSeconds = 30 * MINUTE,
		incomeMultiplier = 2,
	},
	{
		key = "LuckyHour",
		kind = "Boost",
		displayName = "Lucky Hour",
		description = "+50% luck on spins and hatches!",
		icon = "🍀",
		color = Color3.fromRGB(60, 210, 140),
		crystalPrice = 150,
		durationSeconds = 30 * MINUTE,
		luckBonus = 0.5,
		isPaidRandom = true,
	},
	{
		key = "CrystalDnaRare",
		kind = "Dna",
		displayName = "Rare DNA",
		description = "A DNA that is Rare or better!",
		icon = "💙",
		color = Color3.fromRGB(30, 144, 255),
		-- Same value as the R$49 Rare Crate at the smallest pack's rate.
		crystalPrice = 250,
		minimumRarityOrder = Rarities.getOrder("Rare"),
		isPaidRandom = true,
	},
	{
		key = "CrystalDnaEpic",
		kind = "Dna",
		displayName = "Epic DNA",
		description = "A DNA that is Epic or better!",
		icon = "💜",
		color = Color3.fromRGB(155, 77, 255),
		-- Same value as the R$129 Epic Crate at the smallest pack's rate.
		crystalPrice = 650,
		minimumRarityOrder = Rarities.getOrder("Epic"),
		isPaidRandom = true,
	},
}

local Crystals = {
	ICON = "💎",
	COLOR = Color3.fromRGB(90, 220, 255),

	-- Every player starts with a few, so the first incubator speed-up is a free taste.
	STARTING_CRYSTALS = 50,
	-- Safety ceiling (DataStores reject infinity; nobody should get near this).
	MAX_BALANCE = 1e12,

	INCUBATOR_SPEED_UP = { base = 2, exponent = 0.75 },
	FUSION_SPEED_UP = { base = 7.5, exponent = 0.8 },

	-- Fusion Machine slots: each one is a ring of orbs on the machine, in its own colour.
	-- Slot 1 is free; the others are bought with crystals OR Robux, in order.
	FUSION_SLOTS = {
		{ color = Color3.fromRGB(255, 60, 220), colorName = "Pink" },
		{ crystalPrice = 1500, productKey = "FusionSlot2", color = Color3.fromRGB(60, 200, 255), colorName = "Blue" },
		{ crystalPrice = 4000, productKey = "FusionSlot3", color = Color3.fromRGB(255, 190, 40), colorName = "Gold" },
	} :: { FusionSlot },

	SHOP_ITEMS = SHOP_ITEMS,
	-- Boost timers stack up to this much time left.
	BOOST_MAX_SECONDS = 4 * HOUR,

	-- Deal of the Day: one shop item per UTC day at a real discount, once per player.
	DAILY_DEAL_DISCOUNT = 0.4,

	-- Crystal Mine (Robux): crystals now + a daily claim for a number of days. The best
	-- value in the shop, paid out over time so it rewards coming back.
	MINE_INSTANT_CRYSTALS = 400,
	MINE_DAILY_CRYSTALS = 100,
	MINE_DAYS = 30,

	-- Robux crystal packs grant this multiplier the first time each pack is bought.
	FIRST_PURCHASE_MULTIPLIER = 2,

	DAY_SECONDS = DAY,
}

local itemsByKey: { [string]: ShopItem } = {}
for _, item in SHOP_ITEMS do
	itemsByKey[item.key] = item
end
Crystals.ShopItemsByKey = itemsByKey

local function getSpeedUpCost(curve: { base: number, exponent: number }, remainingSeconds: number): number
	if remainingSeconds <= 0 then
		return 0
	end
	local minutes = remainingSeconds / MINUTE
	return math.max(1, math.ceil(curve.base * minutes ^ curve.exponent))
end

-- Crystals to hatch an incubating DNA right now.
function Crystals.getIncubatorSpeedUpCost(remainingSeconds: number): number
	return getSpeedUpCost(Crystals.INCUBATOR_SPEED_UP, remainingSeconds)
end

-- Crystals to finish a fusion right now.
function Crystals.getFusionSpeedUpCost(remainingSeconds: number): number
	return getSpeedUpCost(Crystals.FUSION_SPEED_UP, remainingSeconds)
end

function Crystals.getUtcDay(unixSeconds: number): number
	return unixSeconds // DAY
end

-- The deal rotates through the shop items, one per UTC day. Players where paid random
-- items are restricted only get items they can see.
function Crystals.getDailyDeal(day: number, isPaidRandomRestricted: boolean): (ShopItem, number)
	local pool = {}
	for _, item in SHOP_ITEMS do
		if not (isPaidRandomRestricted and item.isPaidRandom) then
			table.insert(pool, item)
		end
	end
	local item = pool[day % #pool + 1]
	return item, Crystals.getDealPrice(item)
end

function Crystals.getDealPrice(item: ShopItem): number
	return math.max(1, math.floor(item.crystalPrice * (1 - Crystals.DAILY_DEAL_DISCOUNT) + 0.5))
end

-- "1234" / "12.3K": the number alone (for buttons that already show the 💎 icon).
function Crystals.formatAmount(amount: number): string
	return if amount >= 10_000 then NumberFormat.abbreviate(amount) else tostring(math.floor(amount))
end

function Crystals.format(amount: number): string
	return `💎 {Crystals.formatAmount(amount)}`
end

return table.freeze(Crystals)
