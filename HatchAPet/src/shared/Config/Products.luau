--[[
	Robux catalogue. Ids are 0 until the game passes / developer products exist on
	Roblox; an id of 0 shows as "Coming soon" and cannot be bought.

	`robuxPrice` is the fallback shown before the real price loads; Roblox always
	charges the price set on the Creator Dashboard.

	Paid random items (crates, the Starter Pack's DNA) and luck boosts follow Roblox's
	paid random items policy: their odds are shown before purchase, and they are hidden
	for players where PolicyService reports ArePaidRandomItemsRestricted.

	Shop honesty rules used everywhere in the UI:
	  - "+X% MORE" on money packs and "SAVE X%" on bundles are computed from these
	    numbers, never typed by hand.
	  - "ONLY ONCE" items really are one per player (tracked in data.purchasedOnce).
]]

local Rarities = require(script.Parent.Rarities)

export type GamePass = {
	key: string,
	id: number,
	displayName: string,
	description: string,
	robuxPrice: number,
	icon: string,
	color: Color3,
	-- Multiplies all pen income (stacks multiplicatively with other passes).
	incomeMultiplier: number?,
	-- Added to the luck factor; makes this a probability modifier (odds disclosed).
	luckBonus: number?,
	-- DNA offers shown per spin (the best owned pass wins; 1 without any).
	spinOffers: number?,
	-- Pen money goes straight into the wallet (no collect pad).
	autoCollect: boolean?,
	-- Multiplies the character's walking speed (Economy.CHARACTER_WALK_SPEED).
	walkSpeedMultiplier: number?,
}

export type DeveloperProduct = {
	key: string,
	id: number,
	displayName: string,
	description: string,
	robuxPrice: number,
	icon: string,
	color: Color3,
	category: "Bundle" | "Crate" | "Money" | "Utility" | "Crystals" | "FusionSlot" | "CrystalMine",
	-- Crates and bundles: random DNA of at least this rarity order.
	minimumRarityOrder: number?,
	-- Money: minutes of the buyer's current income (never less than minimumMoney).
	incomeMinutes: number?,
	minimumMoney: number?,
	-- Crystals packs and bundles: crystals granted (packs double the first time, see
	-- Config.Crystals.FIRST_PURCHASE_MULTIPLIER).
	crystals: number?,
	-- FusionSlot: which Fusion Machine slot this unlocks (Robux alternative to crystals).
	fusionSlot: number?,
	-- One purchase per player.
	isOneTime: boolean?,
	-- Bundles: products whose separate prices add up to the "worth" price.
	bundleOf: { string }?,
	isPaidRandom: boolean?,
}

local GAME_PASSES: { GamePass } = {
	{
		key = "DoubleMoney",
		id = 2098750345,
		displayName = "2x Money",
		description = "Double ALL money your pets make. Forever!",
		robuxPrice = 299,
		icon = "💰",
		color = Color3.fromRGB(70, 200, 60),
		incomeMultiplier = 2,
	},
	{
		key = "VIP",
		id = 2100142319,
		displayName = "VIP",
		description = "+10% money, money auto-collects into your wallet, and a gold [VIP] chat tag!",
		robuxPrice = 399,
		icon = "👑",
		color = Color3.fromRGB(255, 190, 30),
		incomeMultiplier = 1.1,
		autoCollect = true,
	},
	{
		key = "Lucky",
		id = 2098564358,
		displayName = "Lucky DNA",
		description = "+25% luck on every spin and every hatch modifier.",
		robuxPrice = 249,
		icon = "🍀",
		color = Color3.fromRGB(60, 210, 120),
		luckBonus = 0.25,
	},
	{
		key = "SuperLucky",
		id = 2101048312,
		displayName = "Super Lucky",
		description = "+60% luck on every spin and hatch. Stacks with Lucky DNA!",
		robuxPrice = 699,
		icon = "🌟",
		color = Color3.fromRGB(150, 90, 255),
		luckBonus = 0.6,
	},
	{
		key = "SpinX2",
		id = 2098721700,
		displayName = "2x Spin",
		description = "Every spin shows 2 DNA at once. Buy the one you like!",
		robuxPrice = 299,
		icon = "🧬",
		color = Color3.fromRGB(255, 90, 200),
		spinOffers = 2,
	},
	{
		key = "SpinX3",
		id = 2101990854,
		displayName = "3x Spin",
		description = "Every spin shows 3 DNA at once. Buy the ones you like!",
		robuxPrice = 499,
		icon = "🎰",
		color = Color3.fromRGB(255, 60, 120),
		spinOffers = 3,
	},
	{
		key = "AutoCollect",
		id = 2099297654,
		displayName = "Auto Collect",
		description = "Your pets' money goes straight into your wallet. No more collecting!",
		robuxPrice = 79,
		icon = "🧲",
		color = Color3.fromRGB(40, 200, 160),
		autoCollect = true,
	},
	{
		key = "Speed",
		id = 2102146849,
		displayName = "Fast Feet",
		description = "Walk 50% faster, forever!",
		robuxPrice = 49,
		icon = "👟",
		color = Color3.fromRGB(70, 170, 255),
		walkSpeedMultiplier = 1.5,
	},
}

local DEVELOPER_PRODUCTS: { DeveloperProduct } = {
	{
		key = "StarterPack",
		id = 3735467824,
		displayName = "Starter Pack",
		description = "An Epic-or-better DNA + 2 hours of your income + 250 crystals. Only once!",
		robuxPrice = 99,
		icon = "🎁",
		color = Color3.fromRGB(255, 80, 170),
		category = "Bundle",
		minimumRarityOrder = Rarities.getOrder("Epic"),
		incomeMinutes = 120,
		minimumMoney = 10_000,
		crystals = 250,
		isOneTime = true,
		bundleOf = { "CrateEpic", "MoneyMedium", "CrystalsSmall" },
		isPaidRandom = true,
	},
	{
		key = "SkipIncubator",
		id = 3735467843,
		displayName = "Instant Hatch",
		description = "Finish an incubator right now!",
		robuxPrice = 29,
		icon = "⚡",
		color = Color3.fromRGB(255, 200, 40),
		category = "Utility",
	},
	{
		key = "FusionSlot2",
		id = 3735976400,
		displayName = "Fusion Slot 2",
		description = "Run 2 fusions at the same time, forever!",
		robuxPrice = 249,
		icon = "🧪",
		color = Color3.fromRGB(60, 200, 255),
		category = "FusionSlot",
		fusionSlot = 2,
	},
	{
		key = "FusionSlot3",
		id = 3735976478,
		displayName = "Fusion Slot 3",
		description = "Run 3 fusions at the same time, forever!",
		robuxPrice = 499,
		icon = "🧪",
		color = Color3.fromRGB(255, 190, 40),
		category = "FusionSlot",
		fusionSlot = 3,
	},
	{
		key = "CrystalMine",
		id = 3735976486,
		displayName = "Crystal Mine",
		description = "400 crystals now + 100 crystals every day for 30 days!",
		robuxPrice = 199,
		icon = "⛏️",
		color = Color3.fromRGB(70, 120, 255),
		category = "CrystalMine",
	},
	-- Crystal packs: biggest first (the big pack anchors the value of the small ones).
	{
		key = "CrystalsMega",
		id = 3735976498,
		displayName = "Crystal Hoard",
		description = "A mountain of crystals!",
		robuxPrice = 899,
		icon = "🏔️",
		color = Color3.fromRGB(150, 90, 255),
		category = "Crystals",
		crystals = 6500,
	},
	{
		key = "CrystalsHuge",
		id = 3735976511,
		displayName = "Crystal Vault",
		description = "A vault full of crystals!",
		robuxPrice = 449,
		icon = "🏦",
		color = Color3.fromRGB(110, 110, 255),
		category = "Crystals",
		crystals = 3000,
	},
	{
		key = "CrystalsLarge",
		id = 3735976522,
		displayName = "Crystal Chest",
		description = "A chest of crystals!",
		robuxPrice = 199,
		icon = "🧰",
		color = Color3.fromRGB(60, 150, 255),
		category = "Crystals",
		crystals = 1200,
	},
	{
		key = "CrystalsMedium",
		id = 3735976537,
		displayName = "Crystal Pouch",
		description = "A pouch of crystals!",
		robuxPrice = 99,
		icon = "👝",
		color = Color3.fromRGB(40, 190, 240),
		category = "Crystals",
		crystals = 550,
	},
	{
		key = "CrystalsSmall",
		id = 3735976543,
		displayName = "Crystal Handful",
		description = "A handful of crystals!",
		robuxPrice = 49,
		icon = "💎",
		color = Color3.fromRGB(60, 220, 230),
		category = "Crystals",
		crystals = 250,
	},
	{
		key = "CrateMythic",
		id = 3735467857,
		displayName = "Mythic Crate",
		description = "A DNA that is Mythic or better!",
		robuxPrice = 999,
		icon = "🔥",
		color = Color3.fromRGB(255, 46, 99),
		category = "Crate",
		minimumRarityOrder = Rarities.getOrder("Mythic"),
		isPaidRandom = true,
	},
	{
		key = "CrateLegendary",
		id = 3735467965,
		displayName = "Legendary Crate",
		description = "A DNA that is Legendary or better!",
		robuxPrice = 399,
		icon = "👑",
		color = Color3.fromRGB(255, 196, 0),
		category = "Crate",
		minimumRarityOrder = Rarities.getOrder("Legendary"),
		isPaidRandom = true,
	},
	{
		key = "CrateEpic",
		id = 3735467993,
		displayName = "Epic Crate",
		description = "A DNA that is Epic or better!",
		robuxPrice = 129,
		icon = "💜",
		color = Color3.fromRGB(155, 77, 255),
		category = "Crate",
		minimumRarityOrder = Rarities.getOrder("Epic"),
		isPaidRandom = true,
	},
	{
		key = "CrateRare",
		id = 3735468015,
		displayName = "Rare Crate",
		description = "A DNA that is Rare or better!",
		robuxPrice = 49,
		icon = "💙",
		color = Color3.fromRGB(30, 144, 255),
		category = "Crate",
		minimumRarityOrder = Rarities.getOrder("Rare"),
		isPaidRandom = true,
	},
	{
		key = "MoneyHuge",
		id = 3735468130,
		displayName = "Money Treasury",
		description = "24 hours of your income, instantly!",
		robuxPrice = 699,
		icon = "🏰",
		color = Color3.fromRGB(255, 190, 30),
		category = "Money",
		incomeMinutes = 24 * 60,
		minimumMoney = 300_000,
	},
	{
		key = "MoneyLarge",
		id = 3735468148,
		displayName = "Money Vault",
		description = "6 hours of your income, instantly!",
		robuxPrice = 249,
		icon = "🏦",
		color = Color3.fromRGB(40, 200, 120),
		category = "Money",
		incomeMinutes = 6 * 60,
		minimumMoney = 75_000,
	},
	{
		key = "MoneyMedium",
		id = 3735468167,
		displayName = "Money Bag",
		description = "2 hours of your income, instantly!",
		robuxPrice = 99,
		icon = "💰",
		color = Color3.fromRGB(60, 190, 80),
		category = "Money",
		incomeMinutes = 2 * 60,
		minimumMoney = 20_000,
	},
	{
		key = "MoneySmall",
		id = 3735468232,
		displayName = "Money Pouch",
		description = "30 minutes of your income, instantly!",
		robuxPrice = 39,
		icon = "💵",
		color = Color3.fromRGB(90, 200, 90),
		category = "Money",
		incomeMinutes = 30,
		minimumMoney = 5_000,
	},
}

local gamePassesByKey: { [string]: GamePass } = {}
for _, gamePass in GAME_PASSES do
	gamePassesByKey[gamePass.key] = gamePass
end

local productsByKey: { [string]: DeveloperProduct } = {}
local productsById: { [number]: DeveloperProduct } = {}
for _, product in DEVELOPER_PRODUCTS do
	productsByKey[product.key] = product
	if product.id ~= 0 then
		productsById[product.id] = product
	end
end

for _, product in DEVELOPER_PRODUCTS do
	for _, partKey in product.bundleOf or {} do
		assert(productsByKey[partKey], `Bundle {product.key} lists unknown product {partKey}`)
	end
end

return table.freeze({
	GamePasses = GAME_PASSES,
	GamePassesByKey = gamePassesByKey,
	DeveloperProducts = DEVELOPER_PRODUCTS,
	DeveloperProductsByKey = productsByKey,
	DeveloperProductsById = productsById,
})
