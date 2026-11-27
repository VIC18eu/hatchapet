--[[
	Pets & DNA actions: give DNA or pets, clear DNA, delete pets.
]]

local HttpService = game:GetService("HttpService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Economy = require(Shared.Config.Economy)
local Modifiers = require(Shared.Config.Modifiers)
local NumberFormat = require(Shared.Util.NumberFormat)
local PetMath = require(Shared.PetMath)
local Pets = require(Shared.Config.Pets)
local Rarities = require(Shared.Config.Rarities)

local ActionHelpers = require(script.Parent.ActionHelpers)

local Handlers: { [string]: ActionHelpers.Handler } = {}

local function createPetRecord(petId: string, weight: number, modifiers: { [string]: boolean })
	return {
		uid = HttpService:GenerateGUID(false),
		petId = petId,
		weight = math.floor(weight * 100 + 0.5) / 100,
		modifiers = modifiers,
		isInPen = false,
		hatchedAt = os.time(),
	}
end

local function markDiscovered(data, pet)
	local discovered = data.discovered[pet.petId] or {}
	discovered.Base = true
	for modifierId in pet.modifiers do
		discovered[modifierId] = true
	end
	data.discovered[pet.petId] = discovered
end

Handlers.giveDna = function(context)
	local target = context.target :: Player
	if not context.services.DnaService.grantDna(target, context.args.petId) then
		return false, "Could not give that DNA"
	end
	local species = Pets.get(context.args.petId)
	ActionHelpers.notify(context, target, `An admin gave you {species.displayName} DNA!`, "rare")
	return true, `Gave {species.displayName} DNA to {target.Name}`
end

Handlers.giveRandomDna = function(context)
	local target = context.target :: Player
	local rarity = Rarities.get(context.args.rarityId)
	context.services.DnaService.grantRandomDna(target, rarity.order, "admin")
	return true, `Gave {target.Name} a random {rarity.displayName}+ DNA`
end

Handlers.givePet = function(context)
	local target = context.target :: Player
	local data = context.services.DataService.get(target)
	if not data then
		return false, "Player data not loaded"
	end
	if ActionHelpers.countKeys(data.pets) >= Economy.PET_INVENTORY_CAP then
		return false, "Their pet inventory is full"
	end
	local pet = createPetRecord(context.args.petId, context.args.weight, context.args.modifiers)
	markDiscovered(data, pet)
	local isInPen = context.services.PenService.addNewPet(target, pet)
	local species = Pets.get(pet.petId)
	local modifierNames = {}
	for _, modifier in Modifiers.List do
		if pet.modifiers[modifier.id] then
			table.insert(modifierNames, modifier.displayName)
		end
	end
	local fullName = `{table.concat(modifierNames, " ")} {species.displayName}`
	ActionHelpers.notify(context, target, `An admin gave you a {fullName}!`, "rare")
	return true, `Gave {target.Name} a {fullName} ({NumberFormat.moneyPerSecond(PetMath.getPetIncome(pet))}){if isInPen then " in their pen" else ""}`
end

Handlers.clearDna = function(context)
	local target = context.target :: Player
	context.services.DnaService.clearDna(target)
	return true, `Cleared {target.Name}'s DNA`
end

Handlers.deleteAllPets = function(context)
	local target = context.target :: Player
	local removedCount = context.services.PenService.deleteAllPets(target)
	return true, `Deleted {removedCount} pets from {target.Name}`
end

return Handlers
