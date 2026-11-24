--[[
	Display information for any owned pet record, species or fusion.

	Use these helpers (not Pets.get(pet.petId)) wherever a pet the player owns is shown:
	fused pets have petId "Fusion" and carry their own name and tier.
]]

local Config = script.Parent.Config
local FusionConfig = require(Config.Fusion)
local Pets = require(Config.Pets)
local Rarities = require(Config.Rarities)
local PetMath = require(script.Parent.PetMath)

-- Rarity-shaped description used by the UI for both species rarities and fusion tiers.
export type DisplayRarity = {
	id: string,
	displayName: string,
	order: number,
	color: Color3,
	isRainbow: boolean,
	isAnnounced: boolean,
	isFusion: boolean,
}

local FUSION_PET_ID = "Fusion"
local highestSpeciesOrder = Rarities.List[#Rarities.List].order

local PetInfo = {
	FUSION_PET_ID = FUSION_PET_ID,
}

function PetInfo.isFusion(pet): boolean
	return pet.petId == FUSION_PET_ID and type(pet.fusion) == "table"
end

-- True when the record can be shown and built (unknown species ids are skipped safely).
function PetInfo.isKnown(pet): boolean
	if PetInfo.isFusion(pet) then
		return true
	end
	return Pets.ById[pet.petId] ~= nil
end

function PetInfo.getTier(pet): number
	if not PetInfo.isFusion(pet) then
		return 0
	end
	local tier = tonumber(pet.fusion.tier) or 1
	return math.max(1, math.floor(tier))
end

function PetInfo.getDisplayName(pet): string
	if PetInfo.isFusion(pet) then
		local name = pet.fusion.name
		return if type(name) == "string" and name ~= "" then name else "Fusion"
	end
	local species = Pets.ById[pet.petId]
	return if species then species.displayName else "???"
end

-- Name with the "HUGE" / "Big" prefix for heavy species pets.
function PetInfo.getFullName(pet): string
	local weightLabel = if PetInfo.isFusion(pet) then nil else PetMath.getWeightLabel(pet.weight)
	local name = PetInfo.getDisplayName(pet)
	return if weightLabel then `{weightLabel} {name}` else name
end

function PetInfo.getFusionTierColor(tier: number): Color3
	local hue = (FusionConfig.TIER_HUE_START + (tier - 1) * FusionConfig.TIER_HUE_STEP) % 1
	return Color3.fromHSV(hue, 0.78, 1)
end

function PetInfo.getFusionRarity(tier: number): DisplayRarity
	return {
		id = FUSION_PET_ID,
		displayName = `Fusion T{tier}`,
		order = highestSpeciesOrder + tier,
		color = PetInfo.getFusionTierColor(tier),
		isRainbow = false,
		isAnnounced = tier >= FusionConfig.ANNOUNCE_MIN_TIER,
		isFusion = true,
	}
end

function PetInfo.getRarity(pet): DisplayRarity
	if PetInfo.isFusion(pet) then
		return PetInfo.getFusionRarity(PetInfo.getTier(pet))
	end
	local species = Pets.ById[pet.petId]
	local rarity = Rarities.get(if species then species.rarityId else "Common")
	return {
		id = rarity.id,
		displayName = rarity.displayName,
		order = rarity.order,
		color = rarity.color,
		isRainbow = rarity.isRainbow,
		isAnnounced = rarity.isAnnounced,
		isFusion = false,
	}
end

return table.freeze(PetInfo)
