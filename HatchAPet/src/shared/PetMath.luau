--[[
	Pure game-math shared by server (authoritative) and client (display).
	No side effects and no Roblox services, so it is safe to call anywhere.
]]

local Config = script.Parent.Config
local Economy = require(Config.Economy)
local Modifiers = require(Config.Modifiers)
local Pets = require(Config.Pets)
local Rarities = require(Config.Rarities)
local FusionConfig = require(Config.Fusion)

local MAX_VALUE = FusionConfig.MAX_VALUE

export type PetRecord = {
	uid: string,
	petId: string,
	weight: number,
	modifiers: { [string]: boolean },
	isInPen: boolean,
	hatchedAt: number,
	-- Only on fused pets (petId == "Fusion"); see FusionGenetics.
	fusion: FusionData?,
}

export type FusionData = {
	name: string,
	tier: number,
	baseIncome: number,
	weightKg: number,
	look: { [string]: any },
	parentNames: { string },
	lineage: { string },
	-- Config/Categories id, or false for a Hybrid. Missing on fusions made before categories.
	category: (string | boolean)?,
	-- Config/Traits id -> level.
	traits: { [string]: number }?,
}

local PetMath = {}

function PetMath.getModifierMultiplier(modifiers: { [string]: boolean }): number
	local multiplier = 1
	for modifierId, isActive in modifiers do
		local modifier = Modifiers.ById[modifierId]
		if isActive and modifier then
			multiplier *= modifier.incomeMultiplier
		end
	end
	return multiplier
end

local function getSafeNumber(value: any): number
	if type(value) ~= "number" or value ~= value or value < 0 then
		return 0
	end
	return math.min(value, MAX_VALUE)
end

--[[
	Income of one pet before its modifiers. Species pets: base income * weight.
	Fusions carry their own base income (their parents' weights are already baked in).
]]
function PetMath.getPetRawIncome(pet: PetRecord): number
	local fusion = pet.fusion
	if type(fusion) == "table" then
		return getSafeNumber(fusion.baseIncome)
	end
	local species = Pets.ById[pet.petId]
	if not species then
		return 0
	end
	return species.baseIncome * pet.weight
end

-- Income of one pet before player-wide multipliers (game passes, events).
function PetMath.getPetIncome(pet: PetRecord): number
	return math.min(PetMath.getPetRawIncome(pet) * PetMath.getModifierMultiplier(pet.modifiers), MAX_VALUE)
end

function PetMath.getPetWeightKg(pet: PetRecord): number
	local fusion = pet.fusion
	if type(fusion) == "table" then
		return getSafeNumber(fusion.weightKg)
	end
	local species = Pets.ById[pet.petId]
	return if species then species.baseWeightKg * pet.weight else 0
end

-- Visual scale grows slower than weight so 3x pets are big but still fit the pen.
function PetMath.getVisualScale(weight: number): number
	return math.clamp(weight, 0.5, 3) ^ 0.6
end

function PetMath.getWeightLabel(weight: number): string?
	for _, tier in Economy.WEIGHT_TIERS do
		if weight >= tier.min and tier.label then
			return tier.label
		end
	end
	return nil
end

function PetMath.getDnaPrice(petId: string): number
	local species = Pets.get(petId)
	local rarity = Rarities.get(species.rarityId)
	return math.floor(species.baseIncome * rarity.paybackSeconds)
end

--[[
	What a hatched pet is worth: its income over its rarity's payback time, i.e. the DNA
	price scaled by weight and modifiers. Fusions have no rarity and use
	Fusion.VALUE_PAYBACK_SECONDS; fusing costs far more than this, so selling fusions can
	never be farmed.
]]
function PetMath.getPetValue(pet: PetRecord): number
	local species = Pets.ById[pet.petId]
	local paybackSeconds = if species and type(pet.fusion) ~= "table"
		then Rarities.get(species.rarityId).paybackSeconds
		else FusionConfig.VALUE_PAYBACK_SECONDS
	return math.min(PetMath.getPetIncome(pet) * paybackSeconds, MAX_VALUE)
end

function PetMath.getPetSellPrice(pet: PetRecord): number
	return math.floor(PetMath.getPetValue(pet) * Economy.SELL_RATE)
end

function PetMath.getDnaSellPrice(petId: string): number
	return math.floor(PetMath.getDnaPrice(petId) * Economy.SELL_RATE)
end

function PetMath.getIncubationSeconds(petId: string): number
	local species = Pets.get(petId)
	return Rarities.get(species.rarityId).incubationSeconds
end

function PetMath.getRarityOf(petId: string)
	return Rarities.get(Pets.get(petId).rarityId)
end

--[[
	Luck factor >= 1. Each rarity's spin weight is multiplied by luckFactor^luckPower
	(Config/Rarities), so luck barely touches Uncommon and boosts the top tiers most.
]]
function PetMath.getRarityWeights(luckFactor: number): { [string]: number }
	local weights = {}
	for _, rarity in Rarities.List do
		weights[rarity.id] = rarity.spinWeight * luckFactor ^ rarity.luckPower
	end
	return weights
end

-- Chance (0..1) of each rarity for UI display.
function PetMath.getRarityChances(luckFactor: number): { [string]: number }
	local weights = PetMath.getRarityWeights(luckFactor)
	local total = 0
	for _, weight in weights do
		total += weight
	end
	local chances = {}
	for rarityId, weight in weights do
		chances[rarityId] = weight / total
	end
	return chances
end

function PetMath.rollWeight(random: Random): number
	local roll = random:NextNumber()
	for _, tier in Economy.WEIGHT_TIERS do
		roll -= tier.chance
		if roll <= 0 then
			return PetMath.rollWithinTier(tier, random)
		end
	end
	local fallbackTier = Economy.WEIGHT_TIERS[#Economy.WEIGHT_TIERS]
	return PetMath.rollWithinTier(fallbackTier, random)
end

-- Triangular distribution inside the tier so values cluster around its middle.
function PetMath.rollWithinTier(tier: { min: number, max: number }, random: Random): number
	local blend = (random:NextNumber() + random:NextNumber()) / 2
	local weight = tier.min + (tier.max - tier.min) * blend
	return math.floor(weight * 100 + 0.5) / 100
end

--[[
	Chance of `modifier` on one hatch. `activeEventId` unlocks weather mutations
	(Config/Modifiers eventId) during their event; a potion on the DNA
	(`potionMultipliers[modifierId]`, Config/Potions) multiplies its chance and unlocks
	it even without its event.
]]
function PetMath.getHatchModifierChance(modifier, chanceMultiplier: number, activeEventId: string?, potionMultipliers: { [string]: number }?): number
	local potionMultiplier = potionMultipliers and potionMultipliers[modifier.id]
	if not potionMultiplier and not Modifiers.isAvailable(modifier, activeEventId) then
		return 0
	end
	return math.min(1, Modifiers.getChance(modifier, activeEventId) * chanceMultiplier * (potionMultiplier or 1))
end

function PetMath.rollModifiers(random: Random, chanceMultiplier: number, activeEventId: string?, potionMultipliers: { [string]: number }?): { [string]: boolean }
	local rolled = {}
	for _, modifier in Modifiers.List do
		if random:NextNumber() < PetMath.getHatchModifierChance(modifier, chanceMultiplier, activeEventId, potionMultipliers) then
			rolled[modifier.id] = true
		end
	end
	return rolled
end

return table.freeze(PetMath)
