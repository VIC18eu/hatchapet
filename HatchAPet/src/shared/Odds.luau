--[[
	Single source of truth for every random outcome a player can pay for, used both
	by the server to roll and by the UI to disclose odds (Roblox paid random items
	policy). Because both sides use this module, the odds shown are exactly the odds
	rolled.

	  getDnaOdds       - which pet a crate / reward DNA gives
	  getModifierOdds  - modifiers rolled on every hatch
	  getWeightOdds    - size tiers rolled on every hatch
]]

local Config = script.Parent.Config
local Economy = require(Config.Economy)
local Modifiers = require(Config.Modifiers)
local Pets = require(Config.Pets)
local Rarities = require(Config.Rarities)
local PetMath = require(script.Parent.PetMath)

export type RarityOdds = {
	rarity: Rarities.Rarity,
	weight: number,
	chance: number,
	-- Every species inside a rarity is equally likely.
	speciesChance: number,
	species: { Pets.PetSpecies },
}

local Odds = {}

-- Rarity table for a DNA roll of at least `minimumRarityOrder`, with the player's luck applied.
function Odds.getDnaOdds(minimumRarityOrder: number, luckFactor: number): { RarityOdds }
	local weights = PetMath.getRarityWeights(luckFactor)
	local entries = {}
	local totalWeight = 0
	for _, rarity in Rarities.List do
		local species = Pets.ByRarity[rarity.id]
		if rarity.order >= minimumRarityOrder and #species > 0 then
			totalWeight += weights[rarity.id]
			table.insert(entries, { rarity = rarity, weight = weights[rarity.id], chance = 0, speciesChance = 0, species = species })
		end
	end
	for _, entry in entries do
		entry.chance = if totalWeight > 0 then entry.weight / totalWeight else 0
		entry.speciesChance = entry.chance / #entry.species
	end
	return entries
end

-- Chance of each modifier on one hatch (modifiers are rolled independently). Weather
-- mutations are 0 unless their event is `activeEventId` or a potion is on the DNA
-- (`potionMultipliers`, Config/Potions).
function Odds.getModifierOdds(chanceMultiplier: number, activeEventId: string?, potionMultipliers: { [string]: number }?): { { modifier: Modifiers.Modifier, chance: number } }
	local entries = {}
	for _, modifier in Modifiers.List do
		local chance = PetMath.getHatchModifierChance(modifier, chanceMultiplier, activeEventId, potionMultipliers)
		table.insert(entries, { modifier = modifier, chance = chance })
	end
	return entries
end

function Odds.getWeightOdds(): { { label: string, chance: number, min: number, max: number } }
	local entries = {}
	for _, tier in Economy.WEIGHT_TIERS do
		table.insert(entries, { label = tier.label or "Normal", chance = tier.chance, min = tier.min, max = tier.max })
	end
	return entries
end

--[[
	Percent text with enough precision for tiny odds: 5 significant digits, which is
	more than the "4 decimal places below the first non-zero digit" the policy asks for.
]]
function Odds.formatPercent(chance: number): string
	return string.format("%.5g%%", chance * 100)
end

return table.freeze(Odds)
