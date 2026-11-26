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
	-- Common ($1-3)
	{ id = "Bunny", displayName = "Bunny", rarityId = "Common", categoryId = "Wild", baseIncome = 1, baseWeightKg = 2 },
	{ id = "Chick", displayName = "Chick", rarityId = "Common", categoryId = "Sky", baseIncome = 1.3, baseWeightKg = 0.5 },
	{ id = "Piglet", displayName = "Piglet", rarityId = "Common", categoryId = "Chaos", baseIncome = 1.6, baseWeightKg = 20 },
	{ id = "Frog", displayName = "Frog", rarityId = "Common", categoryId = "Ocean", baseIncome = 2, baseWeightKg = 0.3 },
	{ id = "Hamster", displayName = "Hamster", rarityId = "Common", categoryId = "Chaos", baseIncome = 2.4, baseWeightKg = 0.2 },
	{ id = "Snail", displayName = "Speedy Snail", rarityId = "Common", categoryId = "Chaos", baseIncome = 3, baseWeightKg = 0.1 },

	-- Uncommon ($5-12)
	{ id = "Raccoon", displayName = "Raccoon", rarityId = "Uncommon", categoryId = "Wild", baseIncome = 5, baseWeightKg = 9 },
	{ id = "Fox", displayName = "Fox", rarityId = "Uncommon", categoryId = "Wild", baseIncome = 6.5, baseWeightKg = 7 },
	{ id = "Penguin", displayName = "Penguin", rarityId = "Uncommon", categoryId = "Ocean", baseIncome = 8, baseWeightKg = 25 },
	{ id = "Turtle", displayName = "Turtle", rarityId = "Uncommon", categoryId = "Ocean", baseIncome = 9.5, baseWeightKg = 30 },
	{ id = "ToastieCat", displayName = "Toastie Cat", rarityId = "Uncommon", categoryId = "Chaos", baseIncome = 11, baseWeightKg = 4 },
	{ id = "MushroomBlob", displayName = "Mushroom Blob", rarityId = "Uncommon", categoryId = "Mystic", baseIncome = 12, baseWeightKg = 3 },

	-- Rare ($25-60)
	{ id = "Panda", displayName = "Panda", rarityId = "Rare", categoryId = "Wild", baseIncome = 25, baseWeightKg = 110 },
	{ id = "Owl", displayName = "Owl", rarityId = "Rare", categoryId = "Sky", baseIncome = 32, baseWeightKg = 2 },
	{ id = "Capybara", displayName = "Capybara", rarityId = "Rare", categoryId = "Wild", baseIncome = 38, baseWeightKg = 55 },
	{ id = "LuckyCat", displayName = "Lucky Cat", rarityId = "Rare", categoryId = "Mystic", baseIncome = 45, baseWeightKg = 4 },
	{ id = "Raptor", displayName = "Raptor", rarityId = "Rare", categoryId = "Primordial", baseIncome = 52, baseWeightKg = 15 },
	{ id = "SharkoSneakers", displayName = "Sharko Sneakers", rarityId = "Rare", categoryId = "Ocean", baseIncome = 60, baseWeightKg = 80 },

	-- Super Rare ($120-300)
	{ id = "Axolotl", displayName = "Axolotl", rarityId = "SuperRare", categoryId = "Ocean", baseIncome = 120, baseWeightKg = 0.3 },
	{ id = "PolarBear", displayName = "Polar Bear", rarityId = "SuperRare", categoryId = "Wild", baseIncome = 150, baseWeightKg = 450 },
	{ id = "Flamingo", displayName = "Flamingo", rarityId = "SuperRare", categoryId = "Sky", baseIncome = 180, baseWeightKg = 3 },
	{ id = "WitchCat", displayName = "Witch Cat", rarityId = "SuperRare", categoryId = "Mystic", baseIncome = 215, baseWeightKg = 5 },
	{ id = "Stegosaurus", displayName = "Stegosaurus", rarityId = "SuperRare", categoryId = "Primordial", baseIncome = 255, baseWeightKg = 5000 },
	{ id = "JellySlime", displayName = "Jelly Slime", rarityId = "SuperRare", categoryId = "Chaos", baseIncome = 300, baseWeightKg = 12 },

	-- Epic ($600-1.5K)
	{ id = "Lion", displayName = "Lion", rarityId = "Epic", categoryId = "Wild", baseIncome = 600, baseWeightKg = 190 },
	{ id = "Narwhal", displayName = "Narwhal", rarityId = "Epic", categoryId = "Ocean", baseIncome = 750, baseWeightKg = 1500 },
	{ id = "Peacock", displayName = "Peacock", rarityId = "Epic", categoryId = "Sky", baseIncome = 900, baseWeightKg = 5 },
	{ id = "Triceratops", displayName = "Triceratops", rarityId = "Epic", categoryId = "Primordial", baseIncome = 1100, baseWeightKg = 6000 },
	{ id = "SpiritStag", displayName = "Spirit Stag", rarityId = "Epic", categoryId = "Mystic", baseIncome = 1300, baseWeightKg = 250 },
	{ id = "DiscoLlama", displayName = "Disco Llama", rarityId = "Epic", categoryId = "Chaos", baseIncome = 1500, baseWeightKg = 150 },

	-- Legendary ($3.5K-8K)
	{ id = "AlphaWolf", displayName = "Alpha Wolf", rarityId = "Legendary", categoryId = "Wild", baseIncome = 3500, baseWeightKg = 70 },
	{ id = "Orca", displayName = "Orca", rarityId = "Legendary", categoryId = "Ocean", baseIncome = 4200, baseWeightKg = 5500 },
	{ id = "Mammoth", displayName = "Mammoth", rarityId = "Legendary", categoryId = "Primordial", baseIncome = 5000, baseWeightKg = 6000 },
	{ id = "Unicorn", displayName = "Unicorn", rarityId = "Legendary", categoryId = "Mystic", baseIncome = 5800, baseWeightKg = 500 },
	{ id = "Phoenix", displayName = "Phoenix", rarityId = "Legendary", categoryId = "Sky", baseIncome = 6600, baseWeightKg = 40 },
	{ id = "TRex", displayName = "T-Rex", rarityId = "Legendary", categoryId = "Primordial", baseIncome = 7300, baseWeightKg = 8000 },
	{ id = "BananaGorilla", displayName = "Banana Gorilla", rarityId = "Legendary", categoryId = "Chaos", baseIncome = 8000, baseWeightKg = 160 },

	-- Mythic ($20K-45K)
	{ id = "ThunderBison", displayName = "Thunder Bison", rarityId = "Mythic", categoryId = "Wild", baseIncome = 20000, baseWeightKg = 1200 },
	{ id = "Kraken", displayName = "Kraken", rarityId = "Mythic", categoryId = "Ocean", baseIncome = 24000, baseWeightKg = 9000 },
	{ id = "Griffin", displayName = "Griffin", rarityId = "Mythic", categoryId = "Sky", baseIncome = 28000, baseWeightKg = 700 },
	{ id = "Spinosaurus", displayName = "Spinosaurus", rarityId = "Mythic", categoryId = "Primordial", baseIncome = 33000, baseWeightKg = 7400 },
	{ id = "Dragon", displayName = "Dragon", rarityId = "Mythic", categoryId = "Mystic", baseIncome = 39000, baseWeightKg = 4984 },
	{ id = "RocketCroc", displayName = "Rocket Croc", rarityId = "Mythic", categoryId = "Chaos", baseIncome = 45000, baseWeightKg = 1000 },

	-- Celestial ($120K-280K)
	{ id = "StarPegasus", displayName = "Star Pegasus", rarityId = "Celestial", categoryId = "Sky", baseIncome = 120000, baseWeightKg = 600 },
	{ id = "AstroCorgi", displayName = "Astro Corgi", rarityId = "Celestial", categoryId = "Chaos", baseIncome = 145000, baseWeightKg = 12 },
	{ id = "SolarLion", displayName = "Solar Lion", rarityId = "Celestial", categoryId = "Wild", baseIncome = 170000, baseWeightKg = 400 },
	{ id = "MeteorAnkylo", displayName = "Meteor Ankylo", rarityId = "Celestial", categoryId = "Primordial", baseIncome = 200000, baseWeightKg = 7000 },
	{ id = "CosmicWhale", displayName = "Cosmic Whale", rarityId = "Celestial", categoryId = "Ocean", baseIncome = 235000, baseWeightKg = 150000 },
	{ id = "MoonRabbit", displayName = "Moon Rabbit", rarityId = "Celestial", categoryId = "Mystic", baseIncome = 280000, baseWeightKg = 8 },

	-- Divine ($700K-1.6M)
	{ id = "SeraphEagle", displayName = "Seraph Eagle", rarityId = "Divine", categoryId = "Sky", baseIncome = 700000, baseWeightKg = 90 },
	{ id = "MechaShark", displayName = "Mecha Shark", rarityId = "Divine", categoryId = "Chaos", baseIncome = 900000, baseWeightKg = 3000 },
	{ id = "Leviathan", displayName = "Leviathan", rarityId = "Divine", categoryId = "Ocean", baseIncome = 1100000, baseWeightKg = 40000 },
	{ id = "TitanElephant", displayName = "Titan Elephant", rarityId = "Divine", categoryId = "Wild", baseIncome = 1350000, baseWeightKg = 12000 },
	{ id = "GalaxyKitsune", displayName = "Galaxy Kitsune", rarityId = "Divine", categoryId = "Mystic", baseIncome = 1600000, baseWeightKg = 99 },

	-- GOD ($5M-12M)
	{ id = "GlitchCat", displayName = "Glitch Cat", rarityId = "GOD", categoryId = "Chaos", baseIncome = 5000000, baseWeightKg = 404 },
	{ id = "WorldTurtle", displayName = "World Turtle", rarityId = "GOD", categoryId = "Ocean", baseIncome = 7000000, baseWeightKg = 900000 },
	{ id = "InfinityDragon", displayName = "Infinity Dragon", rarityId = "GOD", categoryId = "Mystic", baseIncome = 9000000, baseWeightKg = 9999 },
	{ id = "OmegaRex", displayName = "Omega Rex", rarityId = "GOD", categoryId = "Primordial", baseIncome = 12000000, baseWeightKg = 20000 },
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
