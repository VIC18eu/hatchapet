--[[
	Pet species catalog (gameplay data only; visuals live in PetFactory/PetAppearances).

	baseIncome   - money per second at weight 1.0 with no modifiers.
	baseWeightKg - display weight at weight multiplier 1.0.
]]

local Rarities = require(script.Parent.Rarities)

export type PetSpecies = {
	id: string,
	displayName: string,
	rarityId: string,
	baseIncome: number,
	baseWeightKg: number,
}

local SPECIES_LIST: { PetSpecies } = {
	-- Common
	{ id = "Bunny", displayName = "Bunny", rarityId = "Common", baseIncome = 1, baseWeightKg = 2 },
	{ id = "Chick", displayName = "Chick", rarityId = "Common", baseIncome = 1.5, baseWeightKg = 0.5 },
	{ id = "Piglet", displayName = "Piglet", rarityId = "Common", baseIncome = 2.5, baseWeightKg = 20 },
	{ id = "Frog", displayName = "Frog", rarityId = "Common", baseIncome = 3.5, baseWeightKg = 0.3 },
	{ id = "Hamster", displayName = "Hamster", rarityId = "Common", baseIncome = 5, baseWeightKg = 0.2 },
	{ id = "Snail", displayName = "Speedy Snail", rarityId = "Common", baseIncome = 7, baseWeightKg = 0.1 },

	-- Uncommon
	{ id = "Raccoon", displayName = "Raccoon", rarityId = "Uncommon", baseIncome = 15, baseWeightKg = 9 },
	{ id = "Fox", displayName = "Fox", rarityId = "Uncommon", baseIncome = 22, baseWeightKg = 7 },
	{ id = "Penguin", displayName = "Penguin", rarityId = "Uncommon", baseIncome = 30, baseWeightKg = 25 },
	{ id = "Turtle", displayName = "Turtle", rarityId = "Uncommon", baseIncome = 40, baseWeightKg = 30 },
	{ id = "ToastieCat", displayName = "Toastie Cat", rarityId = "Uncommon", baseIncome = 50, baseWeightKg = 4 },
	{ id = "MushroomBlob", displayName = "Mushroom Blob", rarityId = "Uncommon", baseIncome = 60, baseWeightKg = 3 },

	-- Rare
	{ id = "Panda", displayName = "Panda", rarityId = "Rare", baseIncome = 100, baseWeightKg = 110 },
	{ id = "Owl", displayName = "Owl", rarityId = "Rare", baseIncome = 150, baseWeightKg = 2 },
	{ id = "Capybara", displayName = "Capybara", rarityId = "Rare", baseIncome = 220, baseWeightKg = 55 },
	{ id = "Raptor", displayName = "Raptor", rarityId = "Rare", baseIncome = 300, baseWeightKg = 15 },
	{ id = "SharkoSneakers", displayName = "Sharko Sneakers", rarityId = "Rare", baseIncome = 400, baseWeightKg = 80 },

	-- Epic
	{ id = "Triceratops", displayName = "Triceratops", rarityId = "Epic", baseIncome = 1000, baseWeightKg = 6000 },
	{ id = "Lion", displayName = "Lion", rarityId = "Epic", baseIncome = 1600, baseWeightKg = 190 },
	{ id = "Axolotl", displayName = "Axolotl", rarityId = "Epic", baseIncome = 2400, baseWeightKg = 0.3 },
	{ id = "PolarBear", displayName = "Polar Bear", rarityId = "Epic", baseIncome = 3500, baseWeightKg = 450 },
	{ id = "JellySlime", displayName = "Jelly Slime", rarityId = "Epic", baseIncome = 5000, baseWeightKg = 12 },

	-- Legendary
	{ id = "TRex", displayName = "T-Rex", rarityId = "Legendary", baseIncome = 15000, baseWeightKg = 8000 },
	{ id = "Unicorn", displayName = "Unicorn", rarityId = "Legendary", baseIncome = 22000, baseWeightKg = 500 },
	{ id = "Mammoth", displayName = "Mammoth", rarityId = "Legendary", baseIncome = 32000, baseWeightKg = 6000 },
	{ id = "Phoenix", displayName = "Phoenix", rarityId = "Legendary", baseIncome = 45000, baseWeightKg = 40 },
	{ id = "BananaGorilla", displayName = "Banana Gorilla", rarityId = "Legendary", baseIncome = 60000, baseWeightKg = 160 },

	-- Mythic
	{ id = "Dragon", displayName = "Dragon", rarityId = "Mythic", baseIncome = 200000, baseWeightKg = 4984 },
	{ id = "Kraken", displayName = "Kraken", rarityId = "Mythic", baseIncome = 300000, baseWeightKg = 9000 },
	{ id = "Griffin", displayName = "Griffin", rarityId = "Mythic", baseIncome = 420000, baseWeightKg = 700 },
	{ id = "Spinosaurus", displayName = "Spinosaurus", rarityId = "Mythic", baseIncome = 580000, baseWeightKg = 7400 },
	{ id = "RocketCroc", displayName = "Rocket Croc", rarityId = "Mythic", baseIncome = 800000, baseWeightKg = 1000 },

	-- GOD
	{ id = "CosmicWhale", displayName = "Cosmic Whale", rarityId = "GOD", baseIncome = 3000000, baseWeightKg = 150000 },
	{ id = "GalaxyKitsune", displayName = "Galaxy Kitsune", rarityId = "GOD", baseIncome = 5500000, baseWeightKg = 99 },
	{ id = "OmegaRex", displayName = "Omega Rex", rarityId = "GOD", baseIncome = 10000000, baseWeightKg = 20000 },
}

local speciesById: { [string]: PetSpecies } = {}
local speciesByRarity: { [string]: { PetSpecies } } = {}

for _, rarity in Rarities.List do
	speciesByRarity[rarity.id] = {}
end

for _, species in SPECIES_LIST do
	assert(not speciesById[species.id], `Duplicate pet id: {species.id}`)
	assert(Rarities.ById[species.rarityId], `Pet {species.id} has unknown rarity {species.rarityId}`)
	speciesById[species.id] = species
	table.insert(speciesByRarity[species.rarityId], species)
end

local Pets = {
	List = SPECIES_LIST,
	ById = speciesById,
	ByRarity = speciesByRarity,
}

function Pets.get(petId: string): PetSpecies
	local species = speciesById[petId]
	assert(species, `Unknown pet id: {petId}`)
	return species
end

return table.freeze(Pets)
