--[[
	Fusion Machine (late game): two pets go in, one new pet comes out.

	The machine has one slot per ring of orbs (Config.Crystals.FUSION_SLOTS): slot 1 is
	free, slots 2 and 3 are bought with crystals or Robux, in order. Each slot runs its
	own fusion, so up to three fusions can run at the same time.

	data.fusion = {
		slots = { [index] = false | {
			parents = { PetRecord, PetRecord }, -- removed from data.pets while fusing
			result = FusionResult,             -- the promised pet (see FusionGenetics)
			cost = number,
			startedAt = number, readyAt = number, -- unix seconds, keeps counting offline
			eventId = string?, -- last weather event that ran while fusing (its mutation can still roll)
		} },
		unlockedSlots = number,
		bestTier = number,
	}

	Everything is validated here; the client only previews with the same shared maths.
	Each request validates first and changes data last, without yielding in between, so a
	request can never half-apply (pets taken but no fusion, money spent twice...).
]]

local HttpService = game:GetService("HttpService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Crystals = require(Shared.Config.Crystals)
local Economy = require(Shared.Config.Economy)
local FusionConfig = require(Shared.Config.Fusion)
local FusionGenetics = require(Shared.FusionGenetics)
local NumberFormat = require(Shared.Util.NumberFormat)
local PetInfo = require(Shared.PetInfo)
local Remotes = require(Shared.Remotes)
local Signal = require(Shared.Util.Signal)

local FusionService = {
	fused = Signal.new(), -- (player, pet)
}

local services
local random = Random.new()

local function countPets(data): number
	local count = 0
	for _ in data.pets do
		count += 1
	end
	return count
end

local function getMutationLuck(player: Player): number
	return services.DnaService.getLuckFactor(player) * services.EventService.getModifierChanceMultiplier()
end

local function isValidPetRecord(pet): boolean
	return type(pet) == "table"
		and type(pet.uid) == "string"
		and type(pet.petId) == "string"
		and type(pet.weight) == "number"
		and type(pet.modifiers) == "table"
		and PetInfo.isKnown(pet)
end

local function fail(player: Player, message: string): (boolean, string)
	services.StateService.notify(player, message, "error")
	return false, message
end

local function getSlotCount(): number
	return #Crystals.FUSION_SLOTS
end

local function isValidSlotIndex(slotIndex: unknown): boolean
	return type(slotIndex) == "number"
		and slotIndex == math.floor(slotIndex)
		and slotIndex >= 1
		and slotIndex <= getSlotCount()
end

local function isSlotUnlocked(data, slotIndex: number): boolean
	return slotIndex <= data.fusion.unlockedSlots
end

local function getSlot(data, slotIndex: number)
	local slot = data.fusion.slots[slotIndex]
	return if type(slot) == "table" then slot else nil
end

local function getFreeSlot(data): number?
	for index = 1, data.fusion.unlockedSlots do
		if not getSlot(data, index) then
			return index
		end
	end
	return nil
end

local function buildClientState(player: Player)
	local data = services.DataService.get(player)
	local slots = {}
	for index = 1, getSlotCount() do
		local active = getSlot(data, index)
		slots[index] = if active
			then {
				parents = active.parents,
				result = active.result,
				cost = active.cost,
				startedAt = active.startedAt,
				readyAt = active.readyAt,
			}
			else false
	end
	return {
		slots = slots,
		unlockedSlots = data.fusion.unlockedSlots,
		bestTier = data.fusion.bestTier,
		totalFusions = data.stats.Fusions,
		mutationLuck = getMutationLuck(player),
	}
end

-- Data repair ---------------------------------------------------------------------------

-- Gives the parents of a broken fusion back to the inventory.
local function returnParents(data, parents)
	if type(parents) ~= "table" then
		return
	end
	for _, pet in parents do
		if isValidPetRecord(pet) then
			pet.isInPen = false
			data.pets[pet.uid] = pet
		end
	end
end

--[[
	Repairs a saved fusion that is not well-formed (old or corrupt data): parents are
	always kept, the promised result is recomputed if it is missing. Returns the fusion
	to keep, or false.
]]
local function sanitizeFusion(data, active)
	if not active then
		return false
	end
	local parents = type(active) == "table" and active.parents
	if type(parents) ~= "table" or not isValidPetRecord(parents[1]) or not isValidPetRecord(parents[2]) then
		warn("[FusionService] Dropping a malformed fusion")
		returnParents(data, parents)
		return false
	end
	if type(active.result) ~= "table" or type(active.result.fusion) ~= "table" then
		active.result = FusionGenetics.createResult(parents[1], parents[2])
	end
	active.cost = if type(active.cost) == "number" then active.cost else 0
	active.startedAt = if type(active.startedAt) == "number" then active.startedAt else os.time()
	active.readyAt = if type(active.readyAt) == "number" then active.readyAt else os.time()
	return active
end

-- Older data had a single `fusion.active`: it becomes slot 1. Every slot is repaired.
local function migrateAndSanitize(data)
	local fusion = data.fusion
	fusion.unlockedSlots = math.clamp(math.floor(tonumber(fusion.unlockedSlots) or 1), 1, getSlotCount())
	if type(fusion.slots) ~= "table" then
		fusion.slots = {}
	end
	if fusion.active ~= nil then
		if fusion.active and not getSlot(data, 1) then
			fusion.slots[1] = fusion.active
		elseif type(fusion.active) == "table" then
			returnParents(data, fusion.active.parents)
		end
		fusion.active = nil
	end
	for index = 1, getSlotCount() do
		local active = sanitizeFusion(data, fusion.slots[index])
		-- A fusion in a slot the player doesn't own (edited data): give the pets back.
		if active and not isSlotUnlocked(data, index) then
			returnParents(data, active.parents)
			active = false
		end
		fusion.slots[index] = active
	end
end

local function announce(player: Player, pet, mutations: { string })
	if PetInfo.getTier(pet) < FusionConfig.ANNOUNCE_MIN_TIER then
		return
	end
	Remotes.getEvent("Announcement"):FireAllClients({
		kind = "fusion",
		playerName = player.DisplayName,
		name = PetInfo.getDisplayName(pet),
		tier = PetInfo.getTier(pet),
		modifiers = pet.modifiers,
		mutations = mutations,
	})
end

-- Lifecycle -------------------------------------------------------------------------------

local function withSlot(handler: (Player, number) -> (boolean, string?))
	return function(player: Player, slotIndex: unknown)
		if not isValidSlotIndex(slotIndex) then
			return false, "Invalid slot"
		end
		return handler(player, slotIndex :: number)
	end
end

function FusionService.init(registry)
	services = registry

	Remotes.getFunction("StartFusion").OnServerInvoke = function(player, uidA, uidB, slotIndex)
		if type(uidA) ~= "string" or type(uidB) ~= "string" then
			return false, "Pick two pets"
		end
		if slotIndex ~= nil and not isValidSlotIndex(slotIndex) then
			return false, "Invalid slot"
		end
		return FusionService.startFusion(player, uidA, uidB, slotIndex)
	end
	Remotes.getFunction("CancelFusion").OnServerInvoke = withSlot(FusionService.cancelFusion)
	Remotes.getFunction("ClaimFusion").OnServerInvoke = withSlot(FusionService.claimFusion)
	Remotes.getFunction("SpeedUpFusion").OnServerInvoke = withSlot(FusionService.speedUp)
	Remotes.getFunction("UnlockFusionSlot").OnServerInvoke = withSlot(FusionService.unlockSlotWithCrystals)

	services.StateService.registerProvider("fusion", buildClientState)
end

function FusionService.loadPlayer(player: Player)
	migrateAndSanitize(services.DataService.get(player))
end

-- Fusions ---------------------------------------------------------------------------------

-- Starts a fusion in `requestedSlot`, or in the first free slot when none is given.
function FusionService.startFusion(player: Player, uidA: string, uidB: string, requestedSlot: number?): (boolean, string?)
	local data = services.DataService.get(player)
	if not data then
		return false, "Not loaded"
	end
	local slotIndex = requestedSlot or getFreeSlot(data)
	if not slotIndex then
		return fail(player, "Every fusion slot is busy!")
	end
	if not isSlotUnlocked(data, slotIndex) then
		return fail(player, "Unlock this fusion slot first!")
	end
	if getSlot(data, slotIndex) then
		return fail(player, "This slot is already fusing!")
	end
	if uidA == uidB then
		return fail(player, "Pick two different pets")
	end
	local petA, petB = data.pets[uidA], data.pets[uidB]
	if not petA or not petB then
		return fail(player, "Pet not found")
	end
	for _, pet in { petA, petB } do
		local isEligible, reason = FusionGenetics.isEligible(pet)
		if not isEligible then
			return fail(player, reason or "This pet can't be fused")
		end
	end

	local cost = FusionGenetics.getCost(petA, petB)
	local result = FusionGenetics.createResult(petA, petB)
	local duration = FusionGenetics.getDurationSeconds(result.tier)
	if not services.EconomyService.trySpend(player, cost) then
		return fail(player, `You need {NumberFormat.money(cost)} to fuse these pets!`)
	end

	local takenA = services.PenService.takePet(player, uidA)
	local takenB = services.PenService.takePet(player, uidB)
	local now = os.time()
	data.fusion.slots[slotIndex] = {
		parents = { takenA, takenB },
		result = result,
		cost = cost,
		startedAt = now,
		readyAt = now + duration,
		eventId = services.EventService.getActiveWeatherEventId(),
	}
	services.StateService.markDirty(player)
	services.StateService.notify(player, `Fusion started! {result.fusion.name} will be ready in {NumberFormat.duration(duration)}`, "success")
	return true
end

-- A weather event started: every fusion still running in this server remembers it.
function FusionService.noteWeatherEvent(eventId: string)
	for player in services.DataService.getAllLoaded() do
		local data = services.DataService.get(player)
		for index = 1, getSlotCount() do
			local active = data and getSlot(data, index)
			if active and os.time() < active.readyAt then
				active.eventId = eventId
			end
		end
	end
end

function FusionService.cancelFusion(player: Player, slotIndex: number): (boolean, string?)
	local data = services.DataService.get(player)
	local active = data and getSlot(data, slotIndex)
	if not active then
		return false, "Nothing is fusing"
	end
	if os.time() >= active.readyAt then
		return fail(player, "Your fusion is done - collect it!")
	end

	data.fusion.slots[slotIndex] = false
	for _, pet in active.parents do
		pet.isInPen = false
		services.PenService.addNewPet(player, pet)
	end
	local refund = math.floor(active.cost * FusionConfig.CANCEL_REFUND_RATE)
	services.EconomyService.creditMoney(player, refund)
	services.StateService.markDirty(player)
	services.StateService.notify(player, `Fusion cancelled. Your pets are back and you got {NumberFormat.money(refund)} back.`, "info")
	return true
end

function FusionService.claimFusion(player: Player, slotIndex: number): (boolean, string?)
	local data = services.DataService.get(player)
	local active = data and getSlot(data, slotIndex)
	if not active then
		return false, "Nothing is fusing"
	end
	if os.time() < active.readyAt then
		return fail(player, `Still fusing: {NumberFormat.duration(active.readyAt - os.time())} left`)
	end
	if countPets(data) >= Economy.PET_INVENTORY_CAP then
		return fail(player, "Your pet inventory is full!")
	end

	local result = active.result
	local mutations = FusionGenetics.rollMutations(result.modifiers, getMutationLuck(player), random, services.EventService.getRollEventId(active.eventId))
	local modifiers = table.clone(result.modifiers)
	for _, modifierId in mutations do
		modifiers[modifierId] = true
	end
	local pet = {
		uid = HttpService:GenerateGUID(false),
		petId = PetInfo.FUSION_PET_ID,
		weight = result.weight,
		modifiers = modifiers,
		isInPen = false,
		hatchedAt = os.time(),
		fusion = result.fusion,
	}

	data.fusion.slots[slotIndex] = false
	data.stats.Fusions += 1
	data.fusion.bestTier = math.max(data.fusion.bestTier, PetInfo.getTier(pet))

	local isInPen = services.PenService.addNewPet(player, pet)
	services.StateService.markDirty(player)
	Remotes.getEvent("FusionCompleted"):FireClient(player, pet, isInPen, mutations)
	announce(player, pet, mutations)
	FusionService.fused:fire(player, pet)
	return true
end

-- Crystals finish a running fusion now; the price follows the time left (Config.Crystals).
function FusionService.speedUp(player: Player, slotIndex: number): (boolean, string?)
	local data = services.DataService.get(player)
	local active = data and getSlot(data, slotIndex)
	if not active then
		return false, "Nothing is fusing"
	end
	local remaining = active.readyAt - os.time()
	if remaining <= 0 then
		return false, "Already done - collect it!"
	end
	local price = Crystals.getFusionSpeedUpCost(remaining)
	if not services.CrystalService.trySpend(player, price, "fusionSpeedUp") then
		return services.CrystalService.notEnough(player, price)
	end
	active.readyAt = os.time()
	data.stats.SpeedUps += 1
	services.StateService.markDirty(player)
	services.StateService.notify(player, `⚡ {active.result.fusion.name} is ready to collect!`, "success")
	return true
end

-- Fusion slots ------------------------------------------------------------------------------

-- Why `slotIndex` can't be bought right now (crystals or Robux), or nil if it can.
function FusionService.getSlotUnlockBlockReason(player: Player, slotIndex: number): string?
	local data = services.DataService.get(player)
	if not data or not isValidSlotIndex(slotIndex) then
		return "Unknown fusion slot"
	end
	if isSlotUnlocked(data, slotIndex) then
		return "You already own this fusion slot!"
	end
	if slotIndex ~= data.fusion.unlockedSlots + 1 then
		return `Unlock fusion slot {data.fusion.unlockedSlots + 1} first!`
	end
	return nil
end

local function unlockSlot(player: Player, data, slotIndex: number)
	data.fusion.unlockedSlots = slotIndex
	services.StateService.markDirty(player)
	services.StateService.notify(player, `🧪 Fusion slot {slotIndex} unlocked! You can run {slotIndex} fusions at once.`, "rare")
end

function FusionService.unlockSlotWithCrystals(player: Player, slotIndex: number): (boolean, string?)
	local data = services.DataService.get(player)
	if not data then
		return false
	end
	local blockReason = FusionService.getSlotUnlockBlockReason(player, slotIndex)
	if blockReason then
		return fail(player, blockReason)
	end
	local price = Crystals.FUSION_SLOTS[slotIndex].crystalPrice or 0
	if not services.CrystalService.trySpend(player, price, "fusionSlot") then
		return services.CrystalService.notEnough(player, price)
	end
	unlockSlot(player, data, slotIndex)
	return true
end

--[[
	Robux purchase. The Robux are already spent, so this always grants something: if the
	slot was meanwhile unlocked with crystals, the player gets its crystal price instead.
]]
function FusionService.grantSlotFromPurchase(player: Player, slotIndex: number): boolean
	local data = services.DataService.get(player)
	if not data or not isValidSlotIndex(slotIndex) then
		return false
	end
	if FusionService.getSlotUnlockBlockReason(player, slotIndex) == nil then
		unlockSlot(player, data, slotIndex)
	else
		local compensation = Crystals.FUSION_SLOTS[slotIndex].crystalPrice or 0
		services.CrystalService.add(player, compensation, "fusionSlotCompensation")
		services.StateService.notify(player, `You already had that slot, so you got {Crystals.format(compensation)} instead!`, "info")
	end
	return true
end

-- Admin tool: unlocks every fusion slot for free.
function FusionService.unlockAllSlots(player: Player): boolean
	local data = services.DataService.get(player)
	if not data then
		return false
	end
	data.fusion.unlockedSlots = getSlotCount()
	services.StateService.markDirty(player)
	return true
end

-- Admin tool: every running fusion becomes ready to collect now.
function FusionService.finishNow(player: Player): boolean
	local data = services.DataService.get(player)
	if not data then
		return false
	end
	local hasFinished = false
	for index = 1, getSlotCount() do
		local active = getSlot(data, index)
		if active then
			active.readyAt = math.min(active.readyAt, os.time())
			hasFinished = true
		end
	end
	services.StateService.markDirty(player)
	return hasFinished
end

return FusionService
