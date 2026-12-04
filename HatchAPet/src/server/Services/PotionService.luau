--[[
	Mutation potions (zoo only, tuning in Config/Potions).

	  - BuyPotion(modifierId, tier): bought for money at the Potion Stall in the hub. The
	    price is minutes of the buyer's current income, so it stays a money sink all game.
	  - UsePotion(incubatorNumber, modifierId, tier): puts an owned potion on a DNA that is
	    incubating; IncubatorService multiplies that mutation's chance when it hatches.

	Potions raise the odds of a random outcome and money can be bought with Robux, so
	they follow the paid random item rules: refused where PolicyService restricts them,
	and the stall shows the odds they give.

	Owned potions live in data.potions[Potions.getKey(modifierId, tier)] = count.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Economy = require(Shared.Config.Economy)
local Modifiers = require(Shared.Config.Modifiers)
local NumberFormat = require(Shared.Util.NumberFormat)
local Potions = require(Shared.Config.Potions)

local RemoteGuard = require(script.Parent.Parent.Network.RemoteGuard)
local Validate = require(script.Parent.Parent.Network.Validate)

local PotionService = {}

local services

local function fail(player: Player, message: string): (boolean, string)
	services.StateService.notify(player, message, "error")
	return false, message
end

local function isValidPotion(modifierId: unknown, tier: unknown): boolean
	return Validate.isWholeNumber(tier, 1, #Potions.TIERS) and Potions.isValid(modifierId, tier)
end

local function getOwned(data, modifierId: string, tier: number): number
	return data.potions[Potions.getKey(modifierId, tier)] or 0
end

local function setOwned(data, modifierId: string, tier: number, count: number)
	-- Keys at 0 are removed so the saved table only holds potions the player has.
	data.potions[Potions.getKey(modifierId, tier)] = if count > 0 then count else nil
end

local function getPotionName(modifierId: string, tier: number): string
	local tierConfig = Potions.TIERS[tier]
	return `{tierConfig.displayName} {Modifiers.get(modifierId).displayName} Potion`
end

-- Money price of one potion for this player right now (same maths as the stall shows).
function PotionService.getPrice(player: Player, modifierId: string, tier: number): number
	return Potions.getPrice(modifierId, tier, services.EconomyService.getIncomePerSecond(player))
end

local function onBuyPotion(player: Player, modifierId: unknown, tier: unknown): (boolean, string?)
	if not isValidPotion(modifierId, tier) then
		return false, "Unknown potion"
	end
	local potionId, potionTier = modifierId :: string, tier :: number
	local data = services.DataService.get(player)
	if not data then
		return false
	end
	if services.MonetizationService.isPaidRandomRestricted(player) then
		return fail(player, "Sorry, potions are unavailable in your region.")
	end
	if getOwned(data, potionId, potionTier) >= Potions.MAX_OWNED then
		return fail(player, `You can only carry {Potions.MAX_OWNED} of those!`)
	end
	local price = PotionService.getPrice(player, potionId, potionTier)
	if not services.EconomyService.trySpend(player, price) then
		return fail(player, `You need {NumberFormat.money(price)}!`)
	end

	setOwned(data, potionId, potionTier, getOwned(data, potionId, potionTier) + 1)
	data.stats.PotionsBought += 1
	services.StateService.markDirty(player)
	services.StateService.notify(player, `🧪 Bought a {getPotionName(potionId, potionTier)}!`, "success")
	return true
end

local function onUsePotion(player: Player, incubatorNumber: unknown, modifierId: unknown, tier: unknown): (boolean, string?)
	if not Validate.isWholeNumber(incubatorNumber, 1, Economy.INCUBATOR_MAX_COUNT) or not isValidPotion(modifierId, tier) then
		return false, "Invalid potion"
	end
	local number, potionId, potionTier = incubatorNumber :: number, modifierId :: string, tier :: number
	local data = services.DataService.get(player)
	if not data then
		return false
	end
	if getOwned(data, potionId, potionTier) < 1 then
		return fail(player, "You don't have that potion! Buy it at the Potion Stall.")
	end
	local blockReason = services.IncubatorService.getPotionBlockReason(player, number, potionId, potionTier)
	if blockReason then
		return fail(player, blockReason)
	end

	setOwned(data, potionId, potionTier, getOwned(data, potionId, potionTier) - 1)
	data.stats.PotionsUsed += 1
	services.IncubatorService.applyPotion(player, number, potionId, potionTier)
	services.StateService.notify(player, `🧪 {getPotionName(potionId, potionTier)} used!`, "success")
	return true
end

local function buildClientState(player: Player)
	local data = services.DataService.get(player)
	return {
		owned = data.potions,
		isRestricted = services.MonetizationService.isPaidRandomRestricted(player),
	}
end

function PotionService.init(registry)
	services = registry
	RemoteGuard.onInvoke("BuyPotion", onBuyPotion)
	RemoteGuard.onInvoke("UsePotion", onUsePotion)
	services.StateService.registerProvider("potions", buildClientState)
end

return PotionService
