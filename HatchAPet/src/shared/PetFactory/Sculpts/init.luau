--[[
	Hand-sculpted species models, one module per rarity tier. Each entry is
	`(sculpt) -> ()` and builds the whole pet with the Sculpt toolkit. Species without a
	sculpt use their PetAppearances voxel model.

	Size guide (height at weight 1, ears/horns included), so tiers grow together:
	  Epic ~5-6   Legendary ~6-7   Mythic ~7-8   Celestial ~8-9   Divine ~9-10   GOD ~10-12
]]

local TIER_MODULES = {
	require(script.Epic),
	require(script.Legendary),
	require(script.Mythic),
	require(script.Celestial),
	require(script.Divine),
	require(script.GOD),
}

local sculptsById: { [string]: (any) -> () } = {}
for _, tier in TIER_MODULES do
	for petId, build in tier do
		assert(not sculptsById[petId], `Duplicate sculpt for {petId}`)
		sculptsById[petId] = build
	end
end

return table.freeze(sculptsById)
