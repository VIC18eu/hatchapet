--[[
	Fusion Machine (late game): two pets go in, one new pet comes out.

	data.fusion = {
		active = false | {
			parents = { PetRecord, PetRecord }, -- removed from data.pets while fusing
			result = FusionResult,             -- the promised pet (see FusionGenetics)
			cost = number,
			startedAt = number, readyAt = number, -- unix seconds, keeps counting offline
		},
		bestTier = number,
	}

	Everything is validated here; the client only previews with the same shared maths.
	Each request validates first and changes data last, without yielding in between, so a
	request can never half-apply (pets taken but no fusion, money spent twice...).
]]

local HttpService = game:GetService("HttpService")

local Shared = game:GetService("ReplicatedStorage").Shared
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

local function buildClientState(player: Player)
	local data = services.DataService.get(player)
	local fusion = data.fusion
	local active = fusion.active
	return {
		active = if active
			then {
				parents = active.parents,
				result = active.result,
				cost = active.cost,
				startedAt = active.startedAt,
				readyAt = active.readyAt,
			}
			else false,
		bestTier = fusion.bestTier,
		totalFusions = data.stats.Fusions,
		mutationLuck = getMutationLuck(player),
	}
end

--[[
	Repairs a saved fusion that is not well-formed (old or corrupt data): parents are
	always kept, the promised result is recomputed if it is missing.
]]
local function sanitizeActiveFusion(data)
	local active = data.fusion.active
	if not active then
		return
	end
	local parents = type(active) == "table" and active.parents
	if type(parents) ~= "table" or not isValidPetRecord(parents[1]) or not isValidPetRecord(parents[2]) then
		warn("[FusionService] Dropping a malformed fusion")
		if type(parents) == "table" then
			for _, pet in parents do
				if isValidPetRecord(pet) then
					pet.isInPen = false
					data.pets[pet.uid] = pet
				end
			end
		end
		data.fusion.active = false
		return
	end
	if type(active.result) ~= "table" or type(active.result.fusion) ~= "table" then
		active.result = FusionGenetics.createResult(parents[1], parents[2])
	end
	active.cost = if type(active.cost) == "number" then active.cost else 0
	active.startedAt = if type(active.startedAt) == "number" then active.startedAt else os.time()
	active.readyAt = if type(active.readyAt) == "number" then active.readyAt else os.time()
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

function FusionService.init(registry)
	services = registry

	Remotes.getFunction("StartFusion").OnServerInvoke = function(player, uidA, uidB)
		if type(uidA) ~= "string" or type(uidB) ~= "string" then
			return false, "Pick two pets"
		end
		return FusionService.startFusion(player, uidA, uidB)
	end
	Remotes.getFunction("CancelFusion").OnServerInvoke = function(player)
		return FusionService.cancelFusion(player)
	end
	Remotes.getFunction("ClaimFusion").OnServerInvoke = function(player)
		return FusionService.claimFusion(player)
	end

	services.StateService.registerProvider("fusion", buildClientState)
end

function FusionService.loadPlayer(player: Player)
	local data = services.DataService.get(player)
	sanitizeActiveFusion(data)
end

function FusionService.startFusion(player: Player, uidA: string, uidB: string): (boolean, string?)
	local data = services.DataService.get(player)
	if not data then
		return false, "Not loaded"
	end
	if data.fusion.active then
		return fail(player, "The machine is already fusing your pets!")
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
	data.fusion.active = {
		parents = { takenA, takenB },
		result = result,
		cost = cost,
		startedAt = now,
		readyAt = now + duration,
	}
	services.StateService.markDirty(player)
	services.StateService.notify(player, `Fusion started! {result.fusion.name} will be ready in {NumberFormat.duration(duration)}`, "success")
	return true
end

function FusionService.cancelFusion(player: Player): (boolean, string?)
	local data = services.DataService.get(player)
	local active = data and data.fusion.active
	if not active then
		return false, "Nothing is fusing"
	end
	if os.time() >= active.readyAt then
		return fail(player, "Your fusion is done - collect it!")
	end

	data.fusion.active = false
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

function FusionService.claimFusion(player: Player): (boolean, string?)
	local data = services.DataService.get(player)
	local active = data and data.fusion.active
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
	local mutations = FusionGenetics.rollMutations(result.modifiers, getMutationLuck(player), random)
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

	data.fusion.active = false
	data.stats.Fusions += 1
	data.fusion.bestTier = math.max(data.fusion.bestTier, PetInfo.getTier(pet))

	local isInPen = services.PenService.addNewPet(player, pet)
	services.StateService.markDirty(player)
	Remotes.getEvent("FusionCompleted"):FireClient(player, pet, isInPen, mutations)
	announce(player, pet, mutations)
	FusionService.fused:fire(player, pet)
	return true
end

-- Admin tool: the running fusion becomes ready to collect now.
function FusionService.finishNow(player: Player): boolean
	local data = services.DataService.get(player)
	local active = data and data.fusion.active
	if not active then
		return false
	end
	active.readyAt = math.min(active.readyAt, os.time())
	services.StateService.markDirty(player)
	return true
end

return FusionService
