--[[
	Modifiers are rolled independently when a pet hatches, so a single pet can carry
	several of them. Income multipliers stack multiplicatively (Shiny to Aura = x2000).

	Weather mutations (`eventId` set) can only appear while that server event runs, on a
	hatch or when a fusion is collected. Their power is an ability, not income: the
	Electrified mutation calls lightning on the pet (Config/Traits LIGHTNING).
]]

export type Modifier = {
	id: string,
	displayName: string,
	chance: number,
	incomeMultiplier: number,
	color: Color3,
	isAnnounced: boolean,
	-- Only rolled while this server event (Config/Events) is running.
	eventId: string?,
	description: string?,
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
	{
		id = "Electrified",
		displayName = "Electrified",
		chance = 1 / 40,
		incomeMultiplier = 1,
		color = Color3.fromRGB(255, 236, 70),
		isAnnounced = true,
		eventId = "Storm",
		description = "Lightning strikes it now and then for 1 min of its income. Way more during Storms!",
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

-- Whether `modifier` can be rolled right now (weather mutations need their event).
function Modifiers.isAvailable(modifier: Modifier, activeEventId: string?): boolean
	return modifier.eventId == nil or modifier.eventId == activeEventId
end

function Modifiers.get(modifierId: string): Modifier
	local modifier = modifiersById[modifierId]
	assert(modifier, `Unknown modifier id: {modifierId}`)
	return modifier
end

return table.freeze(Modifiers)
