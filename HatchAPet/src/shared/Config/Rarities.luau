--[[
	Rarity tiers, in ascending order.

	`order` drives luck scaling (higher tiers benefit more from luck) and sorting.
	`paybackSeconds` sets the DNA price: price = species base income * paybackSeconds,
	so rarer pets cost more relative to what they earn.
]]

export type Rarity = {
	id: string,
	displayName: string,
	order: number,
	spinWeight: number,
	color: Color3,
	incubationSeconds: number,
	paybackSeconds: number,
	isRainbow: boolean,
	isAnnounced: boolean,
}

local MINUTE = 60

local RARITY_LIST: { Rarity } = {
	{
		id = "Common",
		displayName = "Common",
		order = 1,
		spinWeight = 55,
		color = Color3.fromRGB(184, 192, 204),
		incubationSeconds = 30,
		paybackSeconds = 30,
		isRainbow = false,
		isAnnounced = false,
	},
	{
		id = "Uncommon",
		displayName = "Uncommon",
		order = 2,
		spinWeight = 25,
		color = Color3.fromRGB(82, 224, 46),
		incubationSeconds = 2 * MINUTE,
		paybackSeconds = 45,
		isRainbow = false,
		isAnnounced = false,
	},
	{
		id = "Rare",
		displayName = "Rare",
		order = 3,
		spinWeight = 12,
		color = Color3.fromRGB(30, 144, 255),
		incubationSeconds = 7 * MINUTE,
		paybackSeconds = 75,
		isRainbow = false,
		isAnnounced = false,
	},
	{
		id = "Epic",
		displayName = "Epic",
		order = 4,
		spinWeight = 5,
		color = Color3.fromRGB(155, 77, 255),
		incubationSeconds = 20 * MINUTE,
		paybackSeconds = 120,
		isRainbow = false,
		isAnnounced = false,
	},
	{
		id = "Legendary",
		displayName = "Legendary",
		order = 5,
		spinWeight = 2.2,
		color = Color3.fromRGB(255, 196, 0),
		incubationSeconds = 30 * MINUTE,
		paybackSeconds = 200,
		isRainbow = false,
		isAnnounced = false,
	},
	{
		id = "Mythic",
		displayName = "Mythic",
		order = 6,
		spinWeight = 0.7,
		color = Color3.fromRGB(255, 46, 99),
		incubationSeconds = 45 * MINUTE,
		paybackSeconds = 330,
		isRainbow = false,
		isAnnounced = true,
	},
	{
		id = "GOD",
		displayName = "GOD",
		order = 7,
		spinWeight = 0.1,
		color = Color3.fromRGB(255, 255, 255),
		incubationSeconds = 60 * MINUTE,
		paybackSeconds = 600,
		isRainbow = true,
		isAnnounced = true,
	},
}

local raritiesById: { [string]: Rarity } = {}
for _, rarity in RARITY_LIST do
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

return table.freeze(Rarities)
