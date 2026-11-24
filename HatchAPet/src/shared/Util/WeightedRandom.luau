--[[
	Weighted random selection.
]]

local WeightedRandom = {}

function WeightedRandom.pick<T>(entries: { T }, getWeight: (T) -> number, random: Random): T?
	local totalWeight = 0
	for _, entry in entries do
		totalWeight += math.max(0, getWeight(entry))
	end
	if totalWeight <= 0 then
		return nil
	end

	local roll = random:NextNumber() * totalWeight
	for _, entry in entries do
		roll -= math.max(0, getWeight(entry))
		if roll <= 0 then
			return entry
		end
	end
	-- Floating point leftovers land on the last entry.
	return entries[#entries]
end

return table.freeze(WeightedRandom)
