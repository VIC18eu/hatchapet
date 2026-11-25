--[[
	Server-wide timed events. One event runs at a time, chosen at random (by `weight`)
	every INTERVAL_SECONDS, lasting its own duration.

	Weather events change the sky on clients (WeatherController, `weather`) and unlock
	their mutation (Config/Modifiers `eventId`) on hatches and fusion collects:
	  Storm -> Electrified, StarryNight -> Astral (and Shiny x3), Heatwave -> Molten,
	  Blizzard -> Frozen, Eclipse -> Shadow. MeteorShower has no mutation: meteors land
	  in the hub and anyone can mine them (MeteorService, METEORS below).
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
	-- Relative chance of being picked by the automatic scheduler.
	weight: number,
	-- Extra chance multipliers for single modifiers, e.g. { Shiny = 3 }.
	modifierBoosts: { [string]: number }?,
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
		weight = 1,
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
		weight = 1,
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
		weight = 1,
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
		weight = 1,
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
		weight = 1,
	},
	{
		id = "StarryNight",
		displayName = "STARRY NIGHT",
		description = "Shiny pets are 3x more likely and pets can hatch ASTRAL!",
		durationSeconds = 8 * MINUTE,
		color = Color3.fromRGB(150, 140, 255),
		luckBonus = 0,
		incomeMultiplier = 1,
		modifierChanceMultiplier = 1,
		hatchSpeedMultiplier = 1,
		weather = "Night",
		weight = 1,
		modifierBoosts = { Shiny = 3 },
	},
	{
		id = "Heatwave",
		displayName = "HEATWAVE",
		description = "It's scorching! Pets can hatch MOLTEN and drip gold!",
		durationSeconds = 8 * MINUTE,
		color = Color3.fromRGB(255, 120, 40),
		luckBonus = 0,
		incomeMultiplier = 1,
		modifierChanceMultiplier = 1,
		hatchSpeedMultiplier = 1,
		weather = "Heat",
		weight = 1,
	},
	{
		id = "Blizzard",
		displayName = "BLIZZARD",
		description = "Snow everywhere! Pets can hatch FROZEN: living piggy banks!",
		durationSeconds = 8 * MINUTE,
		color = Color3.fromRGB(150, 220, 255),
		luckBonus = 0,
		incomeMultiplier = 1,
		modifierChanceMultiplier = 1,
		hatchSpeedMultiplier = 1,
		weather = "Snow",
		weight = 1,
	},
	{
		id = "MeteorShower",
		displayName = "METEOR SHOWER",
		description = "Meteors are crashing into the hub! Mine them for cash and crystals!",
		durationSeconds = 6 * MINUTE,
		color = Color3.fromRGB(255, 150, 90),
		luckBonus = 0,
		incomeMultiplier = 1,
		modifierChanceMultiplier = 1,
		hatchSpeedMultiplier = 1,
		weather = "Meteors",
		weight = 1,
	},
	{
		id = "Eclipse",
		displayName = "ECLIPSE",
		description = "The sun goes dark... Pets can hatch SHADOW and copy their friends!",
		durationSeconds = 5 * MINUTE,
		color = Color3.fromRGB(170, 90, 255),
		luckBonus = 0,
		incomeMultiplier = 1,
		modifierChanceMultiplier = 1,
		hatchSpeedMultiplier = 1,
		weather = "Eclipse",
		-- Rare: about a third as likely as the other events.
		weight = 0.35,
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

	-- Meteor Shower: meteors land on the hub floor; every hit pays the hitter and the
	-- players who helped break one share a bonus (MeteorService).
	METEORS = {
		EVENT_ID = "MeteorShower",
		SPAWN_INTERVAL_SECONDS = 14,
		MAX_ALIVE = 4,
		-- Ring of the hub floor where meteors land (studs from the hub centre).
		LAND_MIN_RADIUS = 18,
		LAND_MAX_RADIUS = 46,
		-- Seconds the meteor streaks across the sky before it lands (client animation).
		FALL_SECONDS = 1.4,
		LIFETIME_SECONDS = 90,
		HITS = 25,
		HIT_COOLDOWN_SECONDS = 0.25,
		MAX_HIT_DISTANCE = 14,
		-- Seconds of the hitter's own income per hit, at least the minimum.
		INCOME_SECONDS_PER_HIT = 5,
		MINIMUM_PER_HIT = 150,
		-- Everyone who hit it when it breaks: seconds of their own income + crystals.
		BREAK_INCOME_SECONDS = 45,
		BREAK_CRYSTALS = 3,
	},
})
