--[[
	Modifiers are rolled independently when a pet hatches, so a single pet can carry
	several of them. Income multipliers stack multiplicatively (all four = x2000).
]]

export type Modifier = {
	id: string,
	displayName: string,
	chance: number,
	incomeMultiplier: number,
	color: Color3,
	isAnnounced: boolean,
}

local MODIFIER_LIST: { Modifier } = {
	{
		id = "Shiny",
		displayName = "Shiny",
		chance = 1 / 100,
		incomeMultiplier = 2,
		color = Color3.fromRGB(170, 240, 255),
		isAnnounced = false,
	},
	{
		id = "Gold",
		displayName = "Gold",
		chance = 1 / 400,
		incomeMultiplier = 4,
		color = Color3.fromRGB(255, 200, 40),
		isAnnounced = false,
	},
	{
		id = "Rainbow",
		displayName = "Rainbow",
		chance = 1 / 1500,
		incomeMultiplier = 10,
		color = Color3.fromRGB(255, 90, 200),
		isAnnounced = true,
	},
	{
		id = "Aura",
		displayName = "AURA",
		chance = 1 / 5000,
		incomeMultiplier = 25,
		color = Color3.fromRGB(120, 255, 240),
		isAnnounced = true,
	},
}

local modifiersById: { [string]: Modifier } = {}
for _, modifier in MODIFIER_LIST do
	modifiersById[modifier.id] = modifier
end

local Modifiers = {
	List = MODIFIER_LIST,
	ById = modifiersById,
}

function Modifiers.get(modifierId: string): Modifier
	local modifier = modifiersById[modifierId]
	assert(modifier, `Unknown modifier id: {modifierId}`)
	return modifier
end

return table.freeze(Modifiers)
