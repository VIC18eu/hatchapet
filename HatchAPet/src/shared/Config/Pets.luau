--[[
	Pet species catalog (gameplay data only; visuals live in PetFactory/PetAppearances).

	baseIncome   - money per second at weight 1.0 with no modifiers.
	baseWeightKg - display weight at weight multiplier 1.0.
	categoryId   - Config/Categories; same-category fusions unlock that category's ability.
]]

local Categories = require(script.Parent.Categories)
local Rarities = require(script.Parent.Rarities)

export type PetSpecies = {
	id: string,
	displayName: string,
	rarityId: string,
	categoryId: string,
	baseIncome: number,
	baseWeightKg: number,
}

local SPECIES_LIST: { PetSpecies } = {
	-- Common
	{ id = "Bunny", displayName = "Bunny", rarityId = "Common", categoryId = "Wild", baseIncome = 1, baseWeightKg = 2 },
	{ id = "Chick", displayName = "Chick", rarityId = "Common", categoryId = "Sky", baseIncome = 1.5, baseWeightKg = 0.5 },
	{ id = "Piglet", displayName = "Piglet", rarityId = "Common", categoryId = "Chaos", baseIncome = 2.5, baseWeightKg = 20 },
	{ id = "Frog", displayName = "Frog", rarityId = "Common", categoryId = "Ocean", baseIncome = 3.5, baseWeightKg = 0.3 },
	{ id = "Hamster", displayName = "Hamster", rarityId = "Common", categoryId = "Chaos", baseIncome = 5, baseWeightKg = 0.2 },
	{ id = "Snail", displayName = "Speedy Snail", rarityId = "Common", categoryId = "Chaos", baseIncome = 7, baseWeightKg = 0.1 },

	-- Uncommon
	{ id = "Raccoon", displayName = "Raccoon", rarityId = "Uncommon", categoryId = "Wild", baseIncome = 15, baseWeightKg = 9 },
	{ id = "Fox", displayName = "Fox", rarityId = "Uncommon", categoryId = "Wild", baseIncome = 22, baseWeightKg = 7 },
	{ id = "Penguin", displayName = "Penguin", rarityId = "Uncommon", categoryId = "Ocean", baseIncome = 30, baseWeightKg = 25 },
	{ id = "Turtle", displayName = "Turtle", rarityId = "Uncommon", categoryId = "Ocean", baseIncome = 40, baseWeightKg = 30 },
	{ id = "ToastieCat", displayName = "Toastie Cat", rarityId = "Uncommon", categoryId = "Chaos", baseIncome = 50, baseWeightKg = 4 },
	{ id = "MushroomBlob", displayName = "Mushroom Blob", rarityId = "Uncommon", categoryId = "Mystic", baseIncome = 60, baseWeightKg = 3 },

	-- Rare
	{ id = "Panda", displayName = "Panda", rarityId = "Rare", categoryId = "Wild", baseIncome = 100, baseWeightKg = 110 },
	{ id = "Owl", displayName = "Owl", rarityId = "Rare", categoryId = "Sky", baseIncome = 150, baseWeightKg = 2 },
	{ id = "Capybara", displayName = "Capybara", rarityId = "Rare", categoryId = "Wild", baseIncome = 220, baseWeightKg = 55 },
	{ id = "Raptor", displayName = "Raptor", rarityId = "Rare", categoryId = "Primordial", baseIncome = 300, baseWeightKg = 15 },
	{ id = "SharkoSneakers", displayName = "Sharko Sneakers", rarityId = "Rare", categoryId = "Ocean", baseIncome = 400, baseWeightKg = 80 },

	-- Epic
	{ id = "Triceratops", displayName = "Triceratops", rarityId = "Epic", categoryId = "Primordial", baseIncome = 1000, baseWeightKg = 6000 },
	{ id = "Lion", displayName = "Lion", rarityId = "Epic", categoryId = "Wild", baseIncome = 1600, baseWeightKg = 190 },
	{ id = "Axolotl", displayName = "Axolotl", rarityId = "Epic", categoryId = "Ocean", baseIncome = 2400, baseWeightKg = 0.3 },
	{ id = "PolarBear", displayName = "Polar Bear", rarityId = "Epic", categoryId = "Wild", baseIncome = 3500, baseWeightKg = 450 },
	{ id = "JellySlime", displayName = "Jelly Slime", rarityId = "Epic", categoryId = "Chaos", baseIncome = 5000, baseWeightKg = 12 },

	-- Legendary
	{ id = "TRex", displayName = "T-Rex", rarityId = "Legendary", categoryId = "Primordial", baseIncome = 15000, baseWeightKg = 8000 },
	{ id = "Unicorn", displayName = "Unicorn", rarityId = "Legendary", categoryId = "Mystic", baseIncome = 22000, baseWeightKg = 500 },
	{ id = "Mammoth", displayName = "Mammoth", rarityId = "Legendary", categoryId = "Primordial", baseIncome = 32000, baseWeightKg = 6000 },
	{ id = "Phoenix", displayName = "Phoenix", rarityId = "Legendary", categoryId = "Sky", baseIncome = 45000, baseWeightKg = 40 },
	{ id = "BananaGorilla", displayName = "Banana Gorilla", rarityId = "Legendary", categoryId = "Chaos", baseIncome = 60000, baseWeightKg = 160 },
	{ id = "AlphaWolf", displayName = "Alpha Wolf", rarityId = "Legendary", categoryId = "Wild", baseIncome = 38000, baseWeightKg = 70 },

	-- Mythic
	{ id = "Dragon", displayName = "Dragon", rarityId = "Mythic", categoryId = "Mystic", baseIncome = 200000, baseWeightKg = 4984 },
	{ id = "Kraken", displayName = "Kraken", rarityId = "Mythic", categoryId = "Ocean", baseIncome = 300000, baseWeightKg = 9000 },
	{ id = "Griffin", displayName = "Griffin", rarityId = "Mythic", categoryId = "Sky", baseIncome = 420000, baseWeightKg = 700 },
	{ id = "Spinosaurus", displayName = "Spinosaurus", rarityId = "Mythic", categoryId = "Primordial", baseIncome = 580000, baseWeightKg = 7400 },
	{ id = "RocketCroc", displayName = "Rocket Croc", rarityId = "Mythic", categoryId = "Chaos", baseIncome = 800000, baseWeightKg = 1000 },
	{ id = "ThunderBison", displayName = "Thunder Bison", rarityId = "Mythic", categoryId = "Wild", baseIncome = 500000, baseWeightKg = 1200 },

	-- GOD
	{ id = "CosmicWhale", displayName = "Cosmic Whale", rarityId = "GOD", categoryId = "Ocean", baseIncome = 3000000, baseWeightKg = 150000 },
	{ id = "GalaxyKitsune", displayName = "Galaxy Kitsune", rarityId = "GOD", categoryId = "Mystic", baseIncome = 5500000, baseWeightKg = 99 },
	{ id = "OmegaRex", displayName = "Omega Rex", rarityId = "GOD", categoryId = "Primordial", baseIncome = 10000000, baseWeightKg = 20000 },
	{ id = "TitanElephant", displayName = "Titan Elephant", rarityId = "GOD", categoryId = "Wild", baseIncome = 7500000, baseWeightKg = 12000 },
}

local speciesById: { [string]: PetSpecies } = {}
local speciesByRarity: { [string]: { PetSpecies } } = {}

for _, rarity in Rarities.List do
	speciesByRarity[rarity.id] = {}
end

for _, species in SPECIES_LIST do
	assert(not speciesById[species.id], `Duplicate pet id: {species.id}`)
	assert(Rarities.ById[species.rarityId], `Pet {species.id} has unknown rarity {species.rarityId}`)
	assert(Categories.ById[species.categoryId], `Pet {species.id} has unknown category {species.categoryId}`)
	speciesById[species.id] = species
	table.insert(speciesByRarity[species.rarityId], species)
end

-- Lowest to highest base income; ties keep the config order.
local configOrder: { [PetSpecies]: number } = {}
for index, species in SPECIES_LIST do
	configOrder[species] = index
end
local function sortByIncome(list: { PetSpecies })
	table.sort(list, function(a, b)
		if a.baseIncome ~= b.baseIncome then
			return a.baseIncome < b.baseIncome
		end
		return configOrder[a] < configOrder[b]
	end)
end

local speciesByIncome = table.clone(SPECIES_LIST)
sortByIncome(speciesByIncome)
for _, list in speciesByRarity do
	sortByIncome(list)
end

local Pets = {
	List = SPECIES_LIST,
	ById = speciesById,
	-- Every species from the lowest to the highest base income (Index order).
	ByIncome = speciesByIncome,
	-- Species of each rarity, lowest to highest base income (odds lists).
	ByRarity = speciesByRarity,
}

function Pets.get(petId: string): PetSpecies
	local species = speciesById[petId]
	assert(species, `Unknown pet id: {petId}`)
	return species
end

return table.freeze(Pets)
