--[[
	Display information for any owned pet record, species or fusion.

	Use these helpers (not Pets.get(pet.petId)) wherever a pet the player owns is shown:
	fused pets have petId "Fusion" and carry their own name and tier.
]]

local Config = script.Parent.Config
local Categories = require(Config.Categories)
local FusionConfig = require(Config.Fusion)
local Pets = require(Config.Pets)
local Rarities = require(Config.Rarities)
local Traits = require(Config.Traits)
local PetMath = require(script.Parent.PetMath)

-- Rarity-shaped description used by the UI for both species rarities and fusion tiers.
export type DisplayRarity = {
	id: string,
	displayName: string,
	order: number,
	color: Color3,
	gradient: ColorSequence?,
	isRainbow: boolean,
	isAnnounced: boolean,
	isFusion: boolean,
}

export type TraitEntry = {
	trait: Traits.Trait,
	level: number,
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
		gradient = rarity.gradient,
		isRainbow = rarity.isRainbow,
		isAnnounced = rarity.isAnnounced,
		isFusion = false,
	}
end

-- Categories & traits ------------------------------------------------------------------

-- Fusions made before categories existed: the shared category of their whole lineage.
local function getLineageCategoryId(lineage: unknown): string | false
	local categoryId: string? = nil
	for _, petId in (if type(lineage) == "table" then lineage else {}) :: { any } do
		local species = Pets.ById[petId]
		if not species then
			continue
		end
		if categoryId and categoryId ~= species.categoryId then
			return false
		end
		categoryId = species.categoryId
	end
	return categoryId or false
end

--[[
	Category id of any pet: the species' category, a fusion's stored category, or false
	for a Hybrid (a fusion of two different categories).
]]
function PetInfo.getCategoryId(pet): string | false
	if PetInfo.isFusion(pet) then
		local stored = pet.fusion.category
		if type(stored) == "string" and Categories.ById[stored] then
			return stored
		elseif stored == false then
			return false
		end
		return getLineageCategoryId(pet.fusion.lineage)
	end
	local species = Pets.ById[pet.petId]
	return if species then species.categoryId else false
end

-- Display category (Hybrid included).
function PetInfo.getCategory(pet): Categories.Category
	local categoryId = PetInfo.getCategoryId(pet)
	return if categoryId then Categories.get(categoryId) else Categories.HYBRID
end

-- Known traits of a pet with their level, best first. Species pets have none.
function PetInfo.getTraits(pet): { TraitEntry }
	local entries = {}
	local stored = PetInfo.isFusion(pet) and pet.fusion.traits
	if type(stored) ~= "table" then
		return entries
	end
	for traitId, level in stored do
		local trait = Traits.ById[traitId]
		if trait then
			table.insert(entries, { trait = trait, level = Traits.clampLevel(level) })
		end
	end
	table.sort(entries, function(first, second)
		if first.level ~= second.level then
			return first.level > second.level
		end
		return first.trait.id < second.trait.id
	end)
	return entries
end

-- Short text such as "🦴 Fossil Digger Lv2  🪶 Stork Lv1", or "" without traits.
function PetInfo.describeTraits(pet): string
	local parts = {}
	for _, entry in PetInfo.getTraits(pet) do
		table.insert(parts, `{entry.trait.icon} {entry.trait.displayName} Lv{entry.level}`)
	end
	return table.concat(parts, "  ")
end

return table.freeze(PetInfo)
