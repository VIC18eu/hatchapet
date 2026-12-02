--[[
	DNA machine tuning: multi-offer spins, the skip protection and auto spin.

	- Each spin shows `offers` DNA, where offers is the best `spinOffers` of the game
	  passes the player owns (1 without any, see Products).
	- Skipping an offer of rarity order >= CONFIRM_SKIP_MIN_RARITY_ORDER asks for a
	  confirmation first, unless the player turned it off in the spin settings.
	- Auto spin keeps spinning and skipping until an offer matches one of the rarities
	  the player marked in the spin settings. It is unlocked by joining the game's
	  Roblox group (GROUP_ID; 0 means "no group yet" and keeps auto spin locked).

	Player settings are saved in data.spinSettings (see DataService):
	  { confirmRareSkip: boolean, autoSpinStopAt: { [rarityId]: boolean } }
]]

local Rarities = require(script.Parent.Rarities)

local MAX_OFFERS = 3
-- Legendary and up are protected from an accidental skip.
local CONFIRM_SKIP_MIN_RARITY_ORDER = Rarities.getOrder("Legendary")
-- Auto spin stops on Epic and up until the player chooses otherwise.
local DEFAULT_AUTO_STOP_MIN_RARITY_ORDER = Rarities.getOrder("Epic")

local function createDefaultSettings()
	local autoSpinStopAt = {}
	for _, rarity in Rarities.List do
		autoSpinStopAt[rarity.id] = rarity.order >= DEFAULT_AUTO_STOP_MIN_RARITY_ORDER
	end
	return {
		confirmRareSkip = true,
		autoSpinStopAt = autoSpinStopAt,
	}
end

return table.freeze({
	MAX_OFFERS = MAX_OFFERS,
	CONFIRM_SKIP_MIN_RARITY_ORDER = CONFIRM_SKIP_MIN_RARITY_ORDER,

	-- Roblox community (group) that unlocks auto spin: the Hatch a Pet community.
	GROUP_ID = 1011960836,
	-- Pause between an auto skip and the next spin, so the player can follow it.
	AUTO_SPIN_PAUSE_SECONDS = 0.35,

	createDefaultSettings = createDefaultSettings,
})
