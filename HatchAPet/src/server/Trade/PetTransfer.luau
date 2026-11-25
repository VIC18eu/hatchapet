--[[
	Moves pet records between two players' data (trades and booth sales).

	A pet that changes owner always lands in the new owner's inventory (isInPen = false)
	and the new owner discovers its species in the Index. Only data moves here: in the
	zoo the caller removes the giver's pen models afterwards (PenService.syncModels).
	Nothing here yields, so a caller can validate and transfer in one uninterrupted step.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Economy = require(Shared.Config.Economy)
local PetInfo = require(Shared.PetInfo)

local PetTransfer = {}

function PetTransfer.countPets(data): number
	local count = 0
	for _ in data.pets do
		count += 1
	end
	return count
end

-- Whether `data` can take `incoming` pets after giving away `outgoing` ones.
function PetTransfer.hasRoom(data, incoming: number, outgoing: number): boolean
	return PetTransfer.countPets(data) - outgoing + incoming <= Economy.PET_INVENTORY_CAP
end

local function markDiscovered(data, pet)
	if PetInfo.isFusion(pet) then
		return
	end
	local discovered = data.discovered[pet.petId] or {}
	discovered.Base = true
	for modifierId in pet.modifiers do
		discovered[modifierId] = true
	end
	data.discovered[pet.petId] = discovered
end

-- Moves one pet; returns its record, or nil if `fromData` does not own it.
function PetTransfer.move(fromData, toData, uid: string)
	local pet = fromData.pets[uid]
	if not pet then
		return nil
	end
	fromData.pets[uid] = nil
	pet.isInPen = false
	toData.pets[uid] = pet
	markDiscovered(toData, pet)
	return pet
end

return table.freeze(PetTransfer)
