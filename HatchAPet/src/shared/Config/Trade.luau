--[[
	Trading and Trade Plaza booth tuning.
]]

local Trade = {
	-- Trade window
	MAX_PETS_PER_SIDE = 12,
	REQUEST_TIMEOUT_SECONDS = 20,
	REQUEST_COOLDOWN_SECONDS = 3,
	-- Both players must stay ready this long before the trade goes through (anti-scam).
	CONFIRM_SECONDS = 5,
	HISTORY_SIZE = 25,

	-- Booths
	BOOTH_COUNT = 14,
	BOOTH_MAX_LISTINGS = 6,
	BOOTH_MIN_PRICE = 1,
	-- Share of every booth sale that disappears (money sink). 0 = sellers keep everything.
	BOOTH_SALE_TAX = 0,
	BOOTH_TITLE_MAX_LENGTH = 40,
	BOOTH_DEFAULT_TITLE = "Come check out my pets!",

	-- Travel
	TRAVEL_COOLDOWN_SECONDS = 8,
	-- How long a joining server waits for the previous server to release the player's data.
	DATA_LOCK_WAIT_SECONDS = 45,

	-- Trade Plaza servers hold more players than zoo servers (set it in the place settings too).
	TRADE_WORLD_MAX_PLAYERS = 24,

	-- Plaza matchmaking (zoo -> Trade Plaza, see PlazaMatchmaking / PlazaDirectoryService).
	-- Each plaza server republishes its player count and income level this often...
	PLAZA_DIRECTORY_PUBLISH_SECONDS = 10,
	-- ...and its entry disappears this long after the last publish (dead servers).
	PLAZA_DIRECTORY_ENTRY_TTL_SECONDS = 45,
	-- Slots kept free when picking a server (friends joining, players already on their way).
	PLAZA_RESERVED_SLOTS = 1,
	-- Server score = occupancy (0-1) * weight + income similarity (0-1) * weight.
	PLAZA_OCCUPANCY_WEIGHT = 1,
	PLAZA_INCOME_WEIGHT = 1.5,
	-- Income is compared in orders of magnitude (log10 of $/s): this many apart scores 0.
	PLAZA_INCOME_MAX_LEVEL_GAP = 3,
}

return table.freeze(Trade)
