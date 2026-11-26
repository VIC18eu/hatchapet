--[[
	Rarity tiers, in ascending order.

	`order` drives sorting and every "X or better" rule (crates, quests, fusion).
	Prefer `Rarities.getOrder("Epic")` over hard-coded numbers so new tiers never shift
	those rules.

	Spin odds: each tier's chance is spinWeight * luckFactor ^ luckPower, normalised.
	luckPower grows slowly with the tier, so luck matters most for the top tiers but a
	maxed-out player still finds Mythic and above rare.

	Every tier has its own colour so it reads at a glance (grey, green, blue, teal, purple,
	gold, red, pink, orange, rainbow). The three top tiers also carry a `gradient` the UI
	paints on labels, chips and banners; `color` stays their solid stand-in.

	`paybackSeconds` sets the DNA price: price = species base income * paybackSeconds,
	so rarer pets cost more relative to what they earn.

	Base odds with no luck (see PetMath.getRarityChances), roughly:
	  Common 51%  Uncommon 28%  Rare 13%  Super Rare 5.6%  Epic 1 in 75
	  Legendary 1 in 450  Mythic 1 in 2,500  Celestial 1 in 16,000
	  Divine 1 in 82,000  GOD 1 in 545,000
	Tuned with a progression simulation (active play, ~12 spins a minute): first Epic
	~1.5 h, first Legendary ~3.5 h, first Mythic ~8 h, Celestial ~1-2 days of play,
	Divine and GOD are long-term chases.
]]

export type Rarity = {
	id: string,
	displayName: string,
	order: number,
	spinWeight: number,
	luckPower: number,
	color: Color3,
	gradient: ColorSequence?,
	incubationSeconds: number,
	paybackSeconds: number,
	isRainbow: boolean,
	isAnnounced: boolean,
}

local MINUTE = 60
local HOUR = 3600

local function gradient(...: Color3): ColorSequence
	local colors = { ... }
	local keypoints = {}
	for index, color in colors do
		table.insert(keypoints, ColorSequenceKeypoint.new((index - 1) / (#colors - 1), color))
	end
	return ColorSequence.new(keypoints)
end

local RARITY_LIST: { Rarity } = {
	{
		id = "Common",
		displayName = "Common",
		order = 1,
		spinWeight = 50,
		luckPower = 0,
		color = Color3.fromRGB(178, 186, 198),
		incubationSeconds = 30,
		paybackSeconds = 40,
		isRainbow = false,
		isAnnounced = false,
	},
	{
		id = "Uncommon",
		displayName = "Uncommon",
		order = 2,
		spinWeight = 28,
		luckPower = 0.25,
		color = Color3.fromRGB(82, 224, 46),
		incubationSeconds = 90,
		paybackSeconds = 60,
		isRainbow = false,
		isAnnounced = false,
	},
	{
		id = "Rare",
		displayName = "Rare",
		order = 3,
		spinWeight = 13,
		luckPower = 0.5,
		color = Color3.fromRGB(30, 144, 255),
		incubationSeconds = 4 * MINUTE,
		paybackSeconds = 110,
		isRainbow = false,
		isAnnounced = false,
	},
	{
		id = "SuperRare",
		displayName = "Super Rare",
		order = 4,
		spinWeight = 5.5,
		luckPower = 0.75,
		color = Color3.fromRGB(0, 222, 200),
		incubationSeconds = 10 * MINUTE,
		paybackSeconds = 250,
		isRainbow = false,
		isAnnounced = false,
	},
	{
		id = "Epic",
		displayName = "Epic",
		order = 5,
		spinWeight = 1.3,
		luckPower = 1,
		color = Color3.fromRGB(155, 77, 255),
		incubationSeconds = 25 * MINUTE,
		paybackSeconds = 500,
		isRainbow = false,
		isAnnounced = false,
	},
	{
		id = "Legendary",
		displayName = "Legendary",
		order = 6,
		spinWeight = 0.22,
		luckPower = 1.25,
		color = Color3.fromRGB(255, 204, 0),
		incubationSeconds = 50 * MINUTE,
		paybackSeconds = 1000,
		isRainbow = false,
		isAnnounced = true,
	},
	{
		id = "Mythic",
		displayName = "Mythic",
		order = 7,
		spinWeight = 0.04,
		luckPower = 1.5,
		color = Color3.fromRGB(255, 40, 70),
		incubationSeconds = 90 * MINUTE,
		paybackSeconds = 1800,
		isRainbow = false,
		isAnnounced = true,
	},
	{
		id = "Celestial",
		displayName = "Celestial",
		order = 8,
		spinWeight = 0.006,
		luckPower = 1.75,
		color = Color3.fromRGB(255, 95, 215),
		gradient = gradient(Color3.fromRGB(255, 120, 225), Color3.fromRGB(170, 110, 255), Color3.fromRGB(90, 220, 255)),
		incubationSeconds = 3 * HOUR,
		paybackSeconds = 3000,
		isRainbow = false,
		isAnnounced = true,
	},
	{
		id = "Divine",
		displayName = "Divine",
		order = 9,
		spinWeight = 0.0012,
		luckPower = 2,
		color = Color3.fromRGB(255, 140, 30),
		gradient = gradient(Color3.fromRGB(255, 250, 225), Color3.fromRGB(255, 205, 60), Color3.fromRGB(255, 120, 20)),
		incubationSeconds = 5 * HOUR,
		paybackSeconds = 5000,
		isRainbow = false,
		isAnnounced = true,
	},
	{
		id = "GOD",
		displayName = "GOD",
		order = 10,
		spinWeight = 0.00018,
		luckPower = 2.25,
		color = Color3.fromRGB(255, 255, 255),
		gradient = gradient(
			Color3.fromRGB(255, 70, 70),
			Color3.fromRGB(255, 170, 40),
			Color3.fromRGB(255, 240, 60),
			Color3.fromRGB(80, 230, 90),
			Color3.fromRGB(60, 170, 255),
			Color3.fromRGB(190, 90, 255)
		),
		incubationSeconds = 8 * HOUR,
		paybackSeconds = 8000,
		isRainbow = true,
		isAnnounced = true,
	},
}

local raritiesById: { [string]: Rarity } = {}
for index, rarity in RARITY_LIST do
	assert(rarity.order == index, `Rarity {rarity.id} must have order {index}`)
	raritiesById[rarity.id] = rarity
end

local Rarities = {
	List = RARITY_LIST,
	ById = raritiesById,
}

function Rarities.get(rarityId: string): Rarity
	local rarity = raritiesById[rarityId]
	assert(rarity, `Unknown rarity id: {rarityId}`)
	return rarity
end

-- Order of a rarity by id, for "this rarity or better" rules in other configs.
function Rarities.getOrder(rarityId: string): number
	return Rarities.get(rarityId).order
end

return table.freeze(Rarities)
