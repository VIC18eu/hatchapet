--[[
	Pet categories. Every species belongs to one (Config/Pets `categoryId`).

	Fusing two pets of the same category guarantees that category's ability (see
	Config/Traits) and levels it up when a parent already had it. Fusing two different
	categories makes a Hybrid: it keeps the parents' abilities but never levels them.

	Every category has a `traitId`; only the HYBRID pseudo-category has none.
]]

export type Category = {
	id: string,
	displayName: string,
	icon: string,
	color: Color3,
	traitId: string?,
}

local CATEGORY_LIST: { Category } = {
	{ id = "Primordial", displayName = "Primordial", icon = "🦴", color = Color3.fromRGB(214, 160, 92), traitId = "Digger" },
	{ id = "Ocean", displayName = "Ocean", icon = "🌊", color = Color3.fromRGB(60, 170, 255), traitId = "Bottle" },
	{ id = "Sky", displayName = "Sky", icon = "☁️", color = Color3.fromRGB(170, 225, 255), traitId = "Stork" },
	{ id = "Mystic", displayName = "Mystic", icon = "✨", color = Color3.fromRGB(200, 120, 255), traitId = "Wish" },
	{ id = "Wild", displayName = "Wild", icon = "🐾", color = Color3.fromRGB(110, 200, 80), traitId = "Stampede" },
	{ id = "Chaos", displayName = "Chaos", icon = "🤪", color = Color3.fromRGB(255, 110, 170), traitId = "Pinata" },
}

-- Shown for fusions of two different categories.
local HYBRID: Category = {
	id = "Hybrid",
	displayName = "Hybrid",
	icon = "🧬",
	color = Color3.fromRGB(190, 190, 210),
	traitId = nil,
}

local categoriesById: { [string]: Category } = {}
for _, category in CATEGORY_LIST do
	categoriesById[category.id] = category
end

local Categories = {
	List = CATEGORY_LIST,
	ById = categoriesById,
	HYBRID = HYBRID,
}

function Categories.get(categoryId: string): Category
	local category = categoriesById[categoryId]
	assert(category, `Unknown category id: {categoryId}`)
	return category
end

return table.freeze(Categories)
