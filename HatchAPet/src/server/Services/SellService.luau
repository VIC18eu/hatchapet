--[[
	Selling pets and DNA back to the game (zoo only) for Economy.SELL_RATE of their value:
	  pet -> PetMath.getPetSellPrice (income over its rarity's payback time, halved)
	  DNA -> PetMath.getDnaSellPrice (the DNA machine price, halved)

	The client shows the price and asks for a confirmation; the server recomputes the
	price from the record it owns and refuses pets that sit in an open trade offer.
	Sold money is credited, not earned, so it never inflates leaderboards.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local NumberFormat = require(Shared.Util.NumberFormat)
local PetInfo = require(Shared.PetInfo)
local PetMath = require(Shared.PetMath)
local Pets = require(Shared.Config.Pets)
local Remotes = require(Shared.Remotes)

-- Anti-spam only; selling is a deliberate two-click action in the UI.
local MIN_SECONDS_BETWEEN_SALES = 0.15

local SellService = {}

local services
local lastSaleAt: { [Player]: number } = {}

local function isThrottled(player: Player): boolean
	local now = os.clock()
	if (lastSaleAt[player] or 0) + MIN_SECONDS_BETWEEN_SALES > now then
		return true
	end
	lastSaleAt[player] = now
	return false
end

function SellService.sellPet(player: Player, uid: string): (boolean, string?)
	local data = services.DataService.get(player)
	local pet = data and data.pets[uid]
	if not pet then
		return false, "Pet not found"
	end
	if services.TradeService and services.TradeService.isOffered(player, uid) then
		return false, "That pet is in your trade offer - remove it first"
	end
	local price = PetMath.getPetSellPrice(pet)
	if not services.PenService.takePet(player, uid) then
		return false, "Pet not found"
	end
	services.EconomyService.creditMoney(player, price)
	data.stats.PetsSold += 1
	services.StateService.markDirty(player)
	services.StateService.notify(player, `Sold {PetInfo.getFullName(pet)} for {NumberFormat.money(price)}!`, "success")
	return true
end

function SellService.sellDna(player: Player, uid: string): (boolean, string?)
	local data = services.DataService.get(player)
	if not data then
		return false
	end
	local dna = services.DnaService.takeDna(player, uid)
	if not dna then
		return false, "DNA not found"
	end
	local price = PetMath.getDnaSellPrice(dna.petId)
	services.EconomyService.creditMoney(player, price)
	data.stats.DnaSold += 1
	services.StateService.markDirty(player)
	services.StateService.notify(player, `Sold {Pets.get(dna.petId).displayName} DNA for {NumberFormat.money(price)}!`, "success")
	return true
end

function SellService.init(registry)
	services = registry
	Remotes.getFunction("SellPet").OnServerInvoke = function(player, uid)
		if type(uid) ~= "string" or isThrottled(player) then
			return false
		end
		return SellService.sellPet(player, uid)
	end
	Remotes.getFunction("SellDna").OnServerInvoke = function(player, uid)
		if type(uid) ~= "string" or isThrottled(player) then
			return false
		end
		return SellService.sellDna(player, uid)
	end
end

function SellService.unloadPlayer(player: Player)
	lastSaleAt[player] = nil
end

return SellService
