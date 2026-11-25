--[[
	Modifiers are rolled independently when a pet hatches, so a single pet can carry
	several of them. Income multipliers stack multiplicatively (Shiny to Aura = x2000).

	Weather mutations (`eventId` set) can only appear while that server event runs, on a
	hatch or when a fusion is collected. Their power is an ability, not income
	(TraitService, tuning in Config/Traits MUTATIONS / FROZEN):
	  Electrified - lightning strikes the pet for income
	  Astral      - drops stardust (crystals)
	  Molten      - drips lava that cools into gold nuggets
	  Frozen      - fills an ice block in the pen with money until the owner smashes it
	  Shadow      - summons a shadow clone of another pen pet that earns its income
	Events can also boost single modifiers (Config/Events `modifierBoosts`), see getChance.
]]

local Events = require(script.Parent.Events)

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
	{
		id = "Astral",
		displayName = "Astral",
		chance = 1 / 40,
		incomeMultiplier = 1,
		color = Color3.fromRGB(150, 140, 255),
		isAnnounced = true,
		eventId = "StarryNight",
		description = "Drops stardust worth crystals. More during Starry Nights!",
	},
	{
		id = "Molten",
		displayName = "Molten",
		chance = 1 / 40,
		incomeMultiplier = 1,
		color = Color3.fromRGB(255, 120, 40),
		isAnnounced = true,
		eventId = "Heatwave",
		description = "Drips lava that cools into gold nuggets. More during Heatwaves!",
	},
	{
		id = "Frozen",
		displayName = "Frozen",
		chance = 1 / 40,
		incomeMultiplier = 1,
		color = Color3.fromRGB(150, 220, 255),
		isAnnounced = true,
		eventId = "Blizzard",
		description = "Fills an ice block with money. Smash it when it's full!",
	},
	{
		id = "Shadow",
		displayName = "Shadow",
		chance = 1 / 60,
		incomeMultiplier = 1,
		color = Color3.fromRGB(120, 70, 200),
		isAnnounced = true,
		eventId = "Eclipse",
		description = "Summons a shadow copy of another pen pet that earns like it. More during Eclipses!",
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

-- Whether `eventId` unlocks a weather mutation (so it is worth remembering on a DNA / fusion).
function Modifiers.isMutationEvent(eventId: string?): boolean
	if not eventId then
		return false
	end
	for _, modifier in MODIFIER_LIST do
		if modifier.eventId == eventId then
			return true
		end
	end
	return false
end

-- Base chance of `modifier`, boosted when the running event favours it (Starry Night Shiny).
function Modifiers.getChance(modifier: Modifier, activeEventId: string?): number
	local serverEvent = if activeEventId then Events.ById[activeEventId] else nil
	local boosts = serverEvent and serverEvent.modifierBoosts
	return modifier.chance * (if boosts and boosts[modifier.id] then boosts[modifier.id] else 1)
end

function Modifiers.get(modifierId: string): Modifier
	local modifier = modifiersById[modifierId]
	assert(modifier, `Unknown modifier id: {modifierId}`)
	return modifier
end

return table.freeze(Modifiers)
