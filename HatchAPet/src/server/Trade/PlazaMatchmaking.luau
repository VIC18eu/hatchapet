--[[
	Pure maths for choosing which Trade Plaza server a travelling player joins
	(no services, no yielding).

	Every plaza server publishes a ServerEntry (see PlazaDirectoryService). A player coming
	from the zoo goes to the entry with the best score:
	  occupancy - how full the server already is (busier is better)
	  income    - how close the server's median income is to the player's, compared in
	              orders of magnitude, so $10/s vs $100/s counts like $1M/s vs $10M/s
	Servers without room (keeping Trade.PLAZA_RESERVED_SLOTS free) and empty servers are
	never picked: then Roblox chooses the server as usual.
]]

local Trade = require(game:GetService("ReplicatedStorage").Shared.Config.Trade)

export type ServerEntry = {
	jobId: string,
	players: number,
	capacity: number,
	incomeLevel: number,
}

local PlazaMatchmaking = {}

-- Income on a log scale: 0 for $0/s, 1 for ~$10/s, 6 for ~$1M/s.
function PlazaMatchmaking.getIncomeLevel(incomePerSecond: number): number
	return math.log10(1 + math.max(incomePerSecond, 0))
end

function PlazaMatchmaking.getMedian(values: { number }): number
	if #values == 0 then
		return 0
	end
	local sorted = table.clone(values)
	table.sort(sorted)
	local middle = (#sorted + 1) / 2
	return (sorted[math.floor(middle)] + sorted[math.ceil(middle)]) / 2
end

-- True when one more player fits while still keeping the reserved slots free.
function PlazaMatchmaking.hasRoom(entry: ServerEntry): boolean
	return entry.players + Trade.PLAZA_RESERVED_SLOTS < entry.capacity
end

function PlazaMatchmaking.scoreServer(entry: ServerEntry, playerIncomeLevel: number): number
	if entry.players <= 0 or entry.capacity <= 0 then
		return 0
	end
	local occupancy = math.clamp(entry.players / entry.capacity, 0, 1)
	local levelGap = math.abs(entry.incomeLevel - playerIncomeLevel)
	local incomeSimilarity = 1 - math.min(levelGap / Trade.PLAZA_INCOME_MAX_LEVEL_GAP, 1)
	return occupancy * Trade.PLAZA_OCCUPANCY_WEIGHT + incomeSimilarity * Trade.PLAZA_INCOME_WEIGHT
end

-- The best server for a player with `playerIncomeLevel`, or nil when none is worth it.
function PlazaMatchmaking.pickServer(entries: { ServerEntry }, playerIncomeLevel: number): ServerEntry?
	local bestEntry: ServerEntry? = nil
	local bestScore = 0
	for _, entry in entries do
		if PlazaMatchmaking.hasRoom(entry) then
			local score = PlazaMatchmaking.scoreServer(entry, playerIncomeLevel)
			if score > bestScore then
				bestEntry = entry
				bestScore = score
			end
		end
	end
	return bestEntry
end

return table.freeze(PlazaMatchmaking)
