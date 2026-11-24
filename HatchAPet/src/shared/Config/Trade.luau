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
}

return table.freeze(Trade)
