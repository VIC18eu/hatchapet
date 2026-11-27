--[[
	TraitContext: the small toolbox every pet ability shares (TraitService modules).

	TraitService.init stores the service registry in `TraitContext.services`; the
	helpers below use it to pay money, give crystals, show toasts and fire the
	"TraitEffect" visuals that every client draws (TraitEffectsController).
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Remotes = require(Shared.Remotes)
local WeightedRandom = require(Shared.Util.WeightedRandom)

-- Crystals from abilities count towards Traits.DAILY_CRYSTAL_CAP under this source.
local CRYSTAL_SOURCE = "petAbility"

local TraitContext = {
	services = nil :: any,
	random = Random.new(),
}

-- Sends a visual effect to every client (they all see abilities in other pens too).
function TraitContext.fireEffect(payload: { [string]: any })
	Remotes.getEvent("TraitEffect"):FireAllClients(payload)
end

-- Server-wide announcement banner, e.g. a golden fossil.
function TraitContext.announce(message: string)
	Remotes.getEvent("Announcement"):FireAllClients({ kind = "trait", message = message })
end

function TraitContext.notify(player: Player, message: string, kind: string)
	TraitContext.services.StateService.notify(player, message, kind)
end

-- A pet's money per second, with the player's multipliers (passes, boosts, events).
function TraitContext.getPetIncome(player: Player, pet): number
	return TraitContext.services.EconomyService.getPetIncomePerSecond(player, pet)
end

-- Pays a whole amount of money (fractions are dropped) and returns what was paid.
function TraitContext.pay(player: Player, amount: number): number
	local wholeAmount = math.floor(amount)
	if wholeAmount >= 1 then
		TraitContext.services.EconomyService.addMoney(player, wholeAmount)
	end
	return wholeAmount
end

-- Gives crystals within today's ability cap and returns how many were given.
function TraitContext.grantCrystals(player: Player, amount: number): number
	return TraitContext.services.CrystalService.grantCapped(player, amount, CRYSTAL_SOURCE)
end

-- A random spot on the floor of the player's pen, or nil when they have no plot.
function TraitContext.getRandomPenPosition(player: Player): Vector3?
	local plot = TraitContext.services.PlotService.getPlot(player)
	if not plot then
		return nil
	end
	local center = plot.petsFolder:GetAttribute("PenCenter")
	local halfSize = plot.petsFolder:GetAttribute("PenHalfSize")
	if typeof(center) ~= "Vector3" or type(halfSize) ~= "number" then
		return nil
	end
	local random = TraitContext.random
	return center + Vector3.new(random:NextNumber(-halfSize, halfSize), 0, random:NextNumber(-halfSize, halfSize))
end

function TraitContext.getCharacterPosition(player: Player): Vector3?
	local character = player.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	return if rootPart and rootPart:IsA("BasePart") then rootPart.Position else nil
end

-- Picks one key of a { [key] = weight } config table.
function TraitContext.pickWeighted(weights: { [string]: number }): string
	local keys = {}
	for key in weights do
		table.insert(keys, key)
	end
	-- Sorted so the same random number always gives the same key.
	table.sort(keys)
	return WeightedRandom.pick(keys, function(key)
		return weights[key]
	end, TraitContext.random) :: string
end

return TraitContext
