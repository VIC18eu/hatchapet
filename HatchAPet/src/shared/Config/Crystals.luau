--[[
	Crystals 💎: the premium currency.

	Earned for free from quests, achievements, daily rewards and gifts, or bought with
	Robux (Config.Products, category "Crystals"). They only ever buy TIME and CONVENIENCE
	(speed-ups, fusion slots, timed boosts) or things that also exist for Robux at the
	same value, so a free player can reach everything by playing.
	Crystals can't be traded or sold (no real-money trading, no laundering).

	Speed-up price: ceil(SPEED_UP_BASE * remainingMinutes ^ SPEED_UP_EXPONENT), at least
	SPEED_UP_MIN. The exponent < 1 makes long timers cheaper per minute, and the price
	drops live as the timer runs, so waiting is always a fair option:
	  1 min = 1 💎 · 7 min = 5 · 20 min = 10 · 1 h = 22 · 2 h = 37 · 6 h = 83
]]

local NumberFormat = require(script.Parent.Parent.Util.NumberFormat)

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
		crystalPrice = 40,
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
		crystalPrice = 50,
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
		crystalPrice = 80,
		minimumRarityOrder = 3,
		isPaidRandom = true,
	},
	{
		key = "CrystalDnaEpic",
		kind = "Dna",
		displayName = "Epic DNA",
		description = "A DNA that is Epic or better!",
		icon = "💜",
		color = Color3.fromRGB(155, 77, 255),
		crystalPrice = 210,
		minimumRarityOrder = 4,
		isPaidRandom = true,
	},
}

local Crystals = {
	ICON = "💎",
	COLOR = Color3.fromRGB(90, 220, 255),

	-- Every player starts with a few, so the first speed-up is a free taste.
	STARTING_CRYSTALS = 15,
	-- Safety ceiling (DataStores reject infinity; nobody should get near this).
	MAX_BALANCE = 1e12,

	SPEED_UP_BASE = 1,
	SPEED_UP_EXPONENT = 0.75,
	SPEED_UP_MIN = 1,

	-- Fusion Machine slots: each one is a ring of orbs on the machine, in its own colour.
	-- Slot 1 is free; the others are bought with crystals OR Robux, in order.
	FUSION_SLOTS = {
		{ color = Color3.fromRGB(255, 60, 220), colorName = "Pink" },
		{ crystalPrice = 400, productKey = "FusionSlot2", color = Color3.fromRGB(60, 200, 255), colorName = "Blue" },
		{ crystalPrice = 1000, productKey = "FusionSlot3", color = Color3.fromRGB(255, 190, 40), colorName = "Gold" },
	} :: { FusionSlot },

	SHOP_ITEMS = SHOP_ITEMS,
	-- Boost timers stack up to this much time left.
	BOOST_MAX_SECONDS = 4 * HOUR,

	-- Deal of the Day: one shop item per UTC day at a real discount, once per player.
	DAILY_DEAL_DISCOUNT = 0.4,

	-- Crystal Mine (Robux): crystals now + a daily claim for a number of days.
	MINE_INSTANT_CRYSTALS = 100,
	MINE_DAILY_CRYSTALS = 30,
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

function Crystals.getSpeedUpCost(remainingSeconds: number): number
	if remainingSeconds <= 0 then
		return 0
	end
	local minutes = remainingSeconds / MINUTE
	return math.max(Crystals.SPEED_UP_MIN, math.ceil(Crystals.SPEED_UP_BASE * minutes ^ Crystals.SPEED_UP_EXPONENT))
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
