--[[
	Server-wide timed events. One event runs at a time, chosen at random,
	every INTERVAL_SECONDS, lasting its own duration.
]]

export type ServerEvent = {
	id: string,
	displayName: string,
	description: string,
	durationSeconds: number,
	color: Color3,
	luckBonus: number,
	incomeMultiplier: number,
	modifierChanceMultiplier: number,
	-- Incubators count down this many times faster while the event runs.
	hatchSpeedMultiplier: number,
	-- Client weather while the event runs (WeatherController), or nil for none.
	weather: string?,
}

local MINUTE = 60

local EVENT_LIST: { ServerEvent } = {
	{
		id = "LuckyHour",
		displayName = "LUCKY HOUR",
		description = "Rare pets are way more likely!",
		durationSeconds = 5 * MINUTE,
		color = Color3.fromRGB(82, 224, 46),
		luckBonus = 0.5,
		incomeMultiplier = 1,
		modifierChanceMultiplier = 1,
		hatchSpeedMultiplier = 1,
	},
	{
		id = "GoldenRush",
		displayName = "GOLDEN RUSH",
		description = "Modifiers are 5x more likely!",
		durationSeconds = 5 * MINUTE,
		color = Color3.fromRGB(255, 196, 0),
		luckBonus = 0,
		incomeMultiplier = 1,
		modifierChanceMultiplier = 5,
		hatchSpeedMultiplier = 1,
	},
	{
		id = "MoneyRain",
		displayName = "MONEY RAIN",
		description = "All pets make 2x money!",
		durationSeconds = 5 * MINUTE,
		color = Color3.fromRGB(30, 200, 255),
		luckBonus = 0,
		incomeMultiplier = 2,
		modifierChanceMultiplier = 1,
		hatchSpeedMultiplier = 1,
	},
	{
		id = "HatchRush",
		displayName = "HATCH RUSH",
		description = "Incubators hatch 2x faster!",
		durationSeconds = 10 * MINUTE,
		color = Color3.fromRGB(255, 130, 40),
		luckBonus = 0,
		incomeMultiplier = 1,
		modifierChanceMultiplier = 1,
		hatchSpeedMultiplier = 2,
	},
	{
		id = "Storm",
		displayName = "STORM",
		description = "Pets can hatch ELECTRIFIED! Lightning strikes way more often!",
		durationSeconds = 8 * MINUTE,
		color = Color3.fromRGB(255, 236, 70),
		luckBonus = 0,
		incomeMultiplier = 1,
		modifierChanceMultiplier = 1,
		hatchSpeedMultiplier = 1,
		weather = "Storm",
	},
}

local eventsById: { [string]: ServerEvent } = {}
for _, serverEvent in EVENT_LIST do
	eventsById[serverEvent.id] = serverEvent
end

return table.freeze({
	List = EVENT_LIST,
	ById = eventsById,
	INTERVAL_SECONDS = 20 * MINUTE,
})
