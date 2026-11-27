--[[
	TraitService: pet abilities in the pen (zoo only).

	Every second, each pet in a pen gets a chance to use:
	  - each category trait it has (fused pets, Config/Traits): chance = 1 / interval
	    of its level. The abilities live in PetAbilities and Pinatas.
	  - each timed weather mutation it carries (Traits.MUTATIONS): more often while that
	    mutation's own weather event runs. The powers live in MutationPowers.
	Frozen pets keep an ice block in the pen that banks their income (FrozenBanks).

	What abilities leave in the pen (pickups, piñatas, ice blocks) is tracked by
	PlotDrops. Visuals (bolts, stork flights, falling stars, shadows, popups) are drawn
	by every client from the "TraitEffect" event (TraitEffectsController).

	Adding a trait or a mutation power: write its function, then add it to ACTIVATORS
	or MUTATION_ACTIVATORS below (the asserts make sure none is forgotten).
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Modifiers = require(Shared.Config.Modifiers)
local PetInfo = require(Shared.PetInfo)
local Traits = require(Shared.Config.Traits)

local FrozenBanks = require(script.FrozenBanks)
local MutationPowers = require(script.MutationPowers)
local PetAbilities = require(script.PetAbilities)
local Pinatas = require(script.Pinatas)
local PlotDrops = require(script.PlotDrops)
local TraitContext = require(script.TraitContext)

local TICK_SECONDS = 1
local MUTATIONS = Traits.MUTATIONS

-- Category traits, by trait id: (player, pet, level) -> did something.
local ACTIVATORS: { [string]: (Player, any, number) -> boolean } = {
	Digger = PetAbilities.digFossil,
	Bottle = PetAbilities.washUpBottle,
	Wish = PetAbilities.dropWishingStar,
	Stork = PetAbilities.deliverStork,
	Stampede = PetAbilities.runStampede,
	Pinata = Pinatas.spawn,
}

-- Timed mutation powers, by modifier id: (player, pet, Traits.MUTATIONS[id]) -> did something.
local MUTATION_ACTIVATORS: { [string]: (Player, any, any) -> boolean } = {
	Electrified = MutationPowers.strikeLightning,
	Astral = MutationPowers.dropStardust,
	Molten = MutationPowers.dripLava,
	Shadow = MutationPowers.summonShadow,
}

for _, trait in Traits.List do
	assert(ACTIVATORS[trait.id], `TraitService has no activator for trait {trait.id}`)
end
for modifierId in MUTATIONS do
	assert(MUTATION_ACTIVATORS[modifierId] and Modifiers.ById[modifierId], `TraitService has no mutation power for {modifierId}`)
end

local TraitService = {}

-- Average seconds between two uses of a mutation power right now.
local function getMutationInterval(modifierId: string): number
	local config = MUTATIONS[modifierId]
	local isOwnEventRunning = TraitContext.services.EventService.getActiveEventId() == Modifiers.ById[modifierId].eventId
	return config.INTERVAL_SECONDS / (if isOwnEventRunning then config.EVENT_MULTIPLIER else 1)
end

local function rollsSuccess(chance: number): boolean
	return TraitContext.random:NextNumber() < chance
end

local function rollPetAbilities(player: Player, pet, mutationChances: { [string]: number })
	for _, entry in PetInfo.getTraits(pet) do
		if rollsSuccess(TICK_SECONDS / entry.trait.intervalSeconds[entry.level]) then
			ACTIVATORS[entry.trait.id](player, pet, entry.level)
		end
	end
	for modifierId, chance in mutationChances do
		if pet.modifiers[modifierId] and rollsSuccess(chance) then
			MUTATION_ACTIVATORS[modifierId](player, pet, MUTATIONS[modifierId])
		end
	end
end

local function updateDrops(player: Player, data)
	-- The drops folder is only created once something needs it (here: an ice block).
	local drops = PlotDrops.find(player)
	if not drops and FrozenBanks.hasFrozenPenPet(data) then
		drops = PlotDrops.get(player)
	end
	if not drops then
		return
	end
	FrozenBanks.update(player, data, drops)
	PlotDrops.expirePickups(drops)
	Pinatas.expire(drops)
end

local function tickPlayer(player: Player, data)
	local mutationChances = {}
	for modifierId in MUTATIONS do
		mutationChances[modifierId] = TICK_SECONDS / getMutationInterval(modifierId)
	end
	for _, pet in data.pets do
		if pet.isInPen then
			rollPetAbilities(player, pet, mutationChances)
		end
	end
	updateDrops(player, data)
end

-- Lifecycle ---------------------------------------------------------------------------------

function TraitService.init(registry)
	TraitContext.services = registry
end

function TraitService.start()
	task.spawn(function()
		while true do
			task.wait(TICK_SECONDS)
			for player, data in TraitContext.services.DataService.getAllLoaded() do
				if TraitContext.services.PlotService.getPlot(player) then
					local isOk, failure = pcall(tickPlayer, player, data)
					if not isOk then
						warn(`[TraitService] {player.Name}: {failure}`)
					end
				end
			end
		end
	end)
end

function TraitService.unloadPlayer(player: Player)
	PlotDrops.release(player)
end

--[[
	Admin tool: every ability and mutation power of the player's pen pets fires once now,
	and Frozen ice blocks are filled to the top. Returns how many things happened.
]]
function TraitService.triggerAll(player: Player): number
	local data = TraitContext.services.DataService.get(player)
	if not data then
		return 0
	end
	local activatedCount = 0
	for _, pet in data.pets do
		if not pet.isInPen then
			continue
		end
		for _, entry in PetInfo.getTraits(pet) do
			if ACTIVATORS[entry.trait.id](player, pet, entry.level) then
				activatedCount += 1
			end
		end
		for modifierId, activate in MUTATION_ACTIVATORS do
			if pet.modifiers[modifierId] and activate(player, pet, MUTATIONS[modifierId]) then
				activatedCount += 1
			end
		end
	end
	return activatedCount + FrozenBanks.fillAll(player, data)
end

return TraitService
