--[[
	FrozenBanks: the Frozen mutation (Config/Traits FROZEN).

	Every Frozen pet in the pen keeps one ice block in it. The block slowly fills with a
	share of that pet's income (up to CAP_SECONDS of it) until the owner walks into it
	and smashes it. A new block freezes REFREEZE_SECONDS later. Blocks live in memory
	only: leaving the server melts them.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local NumberFormat = require(Shared.Util.NumberFormat)
local Traits = require(Shared.Config.Traits)

local TraitPropBuilder = require(script.Parent.Parent.Parent.World.TraitPropBuilder)
local PlotDrops = require(script.Parent.PlotDrops)
local TraitContext = require(script.Parent.TraitContext)

type Drops = PlotDrops.Drops
type FrozenBank = PlotDrops.FrozenBank

local FROZEN = Traits.FROZEN
local FROZEN_MODIFIER_ID = "Frozen"
local ICE_TEXT_COLOR = Color3.fromRGB(190, 235, 255)

local FrozenBanks = {}

local function isFrozenPenPet(pet): boolean
	return pet ~= nil and pet.isInPen and pet.modifiers[FROZEN_MODIFIER_ID] == true
end

local function getBankedSeconds(bank: FrozenBank): number
	return math.clamp(os.clock() - bank.startedAt, 0, FROZEN.CAP_SECONDS)
end

local function getBankValue(player: Player, pet, bank: FrozenBank): number
	return TraitContext.getPetIncome(player, pet) * FROZEN.BANK_INCOME_SHARE * getBankedSeconds(bank)
end

local function updateLabel(player: Player, pet, bank: FrozenBank)
	if not bank.label then
		return
	end
	local isFull = getBankedSeconds(bank) >= FROZEN.CAP_SECONDS
	local fullText = if isFull then "\n<font color=\"#FFD246\">FULL! Smash it!</font>" else ""
	bank.label.Text = `🧊 {NumberFormat.money(getBankValue(player, pet, bank))}{fullText}`
end

-- Smashing the block pays what it banked (if the pet is still owned) and starts the refreeze.
local function smash(owner: Player, petUid: string, bank: FrozenBank): PlotDrops.PickupResult
	local data = TraitContext.services.DataService.get(owner)
	local pet = data and data.pets[petUid]
	local amount = if pet then getBankValue(owner, pet, bank) else 0
	bank.pickup = nil
	bank.label = nil
	bank.refreezeAt = os.clock() + FROZEN.REFREEZE_SECONDS
	return { text = `+{NumberFormat.money(TraitContext.pay(owner, amount))} 🧊`, tone = "ice" }
end

local function freezeBlock(player: Player, drops: Drops, pet, bank: FrozenBank): boolean
	local position = TraitContext.getRandomPenPosition(player)
	if not position then
		return false
	end
	bank.startedAt = os.clock()
	local model, touchBox = TraitPropBuilder.buildIceBlock(position, drops.folder)
	local pickup, label = PlotDrops.addPickup(player, drops, model, touchBox, position, {
		labelText = "🧊",
		labelColor = ICE_TEXT_COLOR,
		lifetime = math.huge,
		countsTowardCap = false,
	}, function(owner)
		return smash(owner, pet.uid, bank)
	end)
	bank.pickup = pickup
	bank.label = label
	updateLabel(player, pet, bank)
	TraitContext.fireEffect({ kind = "Freeze", ownerUserId = player.UserId, uid = pet.uid, position = position })
	return true
end

-- Melts the blocks of pets that left the pen or lost the Frozen mutation.
local function removeStaleBanks(data, drops: Drops)
	for uid, bank in drops.frozenBanks do
		if not isFrozenPenPet(data.pets[uid]) then
			if bank.pickup then
				PlotDrops.removePickup(drops, bank.pickup)
			end
			drops.frozenBanks[uid] = nil
		end
	end
end

function FrozenBanks.hasFrozenPenPet(data): boolean
	for _, pet in data.pets do
		if isFrozenPenPet(pet) then
			return true
		end
	end
	return false
end

-- Keeps one ice block per Frozen pen pet and refreshes their values (every tick).
function FrozenBanks.update(player: Player, data, drops: Drops)
	removeStaleBanks(data, drops)
	local now = os.clock()
	for uid, pet in data.pets do
		if not isFrozenPenPet(pet) then
			continue
		end
		local bank = drops.frozenBanks[uid]
		if not bank then
			bank = { pickup = nil, label = nil, startedAt = now, refreezeAt = now }
			drops.frozenBanks[uid] = bank
		end
		if bank.pickup then
			updateLabel(player, pet, bank)
		elseif now >= bank.refreezeAt then
			freezeBlock(player, drops, pet, bank)
		end
	end
end

-- Admin tool: fills every Frozen pet's ice block to the top. Returns how many blocks.
function FrozenBanks.fillAll(player: Player, data): number
	local drops = PlotDrops.get(player)
	if not drops then
		return 0
	end
	FrozenBanks.update(player, data, drops)
	local count = 0
	for uid, bank in drops.frozenBanks do
		local pet = data.pets[uid]
		bank.refreezeAt = 0
		if not bank.pickup then
			freezeBlock(player, drops, pet, bank)
		end
		bank.startedAt = os.clock() - FROZEN.CAP_SECONDS
		updateLabel(player, pet, bank)
		count += 1
	end
	return count
end

return FrozenBanks
