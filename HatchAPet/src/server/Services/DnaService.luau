--[[
	DNA machine: free spins, buy/decline offers, the DNA held in hand,
	the DNA inventory, luck upgrades, and DNA rewards (crates, daily, quests).

	A spin rolls one offer per spin pass level (2x / 3x Spin, see
	MonetizationService.getSpinOfferCount). The player may buy any of them; the
	ones left are dropped on skip or on the next spin.

	Spin settings (skip protection, auto spin stops) are saved in data.spinSettings
	and only change UI behaviour; the client drives auto spin (see SpinPanel).
]]

local HttpService = game:GetService("HttpService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Economy = require(Shared.Config.Economy)
local NumberFormat = require(Shared.Util.NumberFormat)
local Odds = require(Shared.Odds)
local PetMath = require(Shared.PetMath)
local Pets = require(Shared.Config.Pets)
local Rarities = require(Shared.Config.Rarities)
local Signal = require(Shared.Util.Signal)
local WeightedRandom = require(Shared.Util.WeightedRandom)

local RemoteGuard = require(script.Parent.Parent.Network.RemoteGuard)
local Validate = require(script.Parent.Parent.Network.Validate)

-- Anti-spam only; the client spin animation is the real pacing.
local MIN_SECONDS_BETWEEN_SPINS = 0.4
local DNA_TOOL_NAME = "DNA"

export type Dna = { uid: string, petId: string }
-- isBought marks offers already bought from the current spin.
type Offer = { petId: string, price: number, isBought: boolean? }

local DnaService = {
	spun = Signal.new(), -- (player)
	dnaBought = Signal.new(), -- (player, petId)
}

local services
local pendingOffers: { [Player]: { Offer } } = {}
local characterConnections: { [Player]: RBXScriptConnection } = {}
local random = Random.new()

local function createDna(petId: string): Dna
	return { uid = HttpService:GenerateGUID(false), petId = petId }
end

local function getDnaCount(data): number
	return #data.dnaInventory + (if data.heldDna then 1 else 0)
end

function DnaService.getLuckFactor(player: Player): number
	local data = services.DataService.get(player)
	local luckFactor = 1 + (if data then data.luckLevel else 0) * Economy.LUCK_BONUS_PER_LEVEL
	luckFactor += services.MonetizationService.getLuckBonus(player)
	luckFactor += services.CrystalService.getLuckBonus(player)
	return luckFactor + services.EventService.getLuckBonus()
end

-- Rolls with the same table the shop shows in its odds disclosure (Shared.Odds).
local function rollPetId(player: Player, minimumRarityOrder: number): string
	local entries = Odds.getDnaOdds(minimumRarityOrder, DnaService.getLuckFactor(player))
	local entry = WeightedRandom.pick(entries, function(candidate)
		return candidate.weight
	end, random)
	assert(entry, "No eligible rarity to roll")
	return entry.species[random:NextInteger(1, #entry.species)].id
end

-- Before the first purchase, only offer pets the player can afford so new players never get stuck.
local function rollStarterPetId(player: Player, budget: number): string
	local affordable = {}
	for _, species in Pets.List do
		if PetMath.getDnaPrice(species.id) <= budget then
			table.insert(affordable, species)
		end
	end
	if #affordable == 0 then
		return rollPetId(player, 1)
	end
	return affordable[random:NextInteger(1, #affordable)].id
end

local function removeDnaTool(player: Player)
	for _, container in { player:FindFirstChildOfClass("Backpack"), player.Character } do
		local tool = container and container:FindFirstChild(DNA_TOOL_NAME)
		if tool then
			tool:Destroy()
		end
	end
end

local function createDnaTool(dna: Dna): Tool
	local rarity = PetMath.getRarityOf(dna.petId)
	local tool = Instance.new("Tool")
	tool.Name = DNA_TOOL_NAME
	tool.ToolTip = `{Pets.get(dna.petId).displayName} DNA`
	tool.CanBeDropped = false
	tool.Grip = CFrame.new(0, -0.4, 0)

	local handle = Instance.new("Part")
	handle.Name = "Handle"
	handle.Size = Vector3.new(0.8, 1.6, 0.8)
	handle.Material = Enum.Material.Neon
	handle.Color = rarity.color
	handle.CanCollide = false
	handle.Massless = true
	handle.Parent = tool

	local glow = Instance.new("PointLight")
	glow.Color = rarity.color
	glow.Range = 6
	glow.Parent = handle
	return tool
end

-- Keeps the hand tool in sync with data.heldDna.
local function refreshHeldTool(player: Player)
	removeDnaTool(player)
	local data = services.DataService.get(player)
	if not data or not data.heldDna then
		return
	end
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not backpack then
		return
	end
	local tool = createDnaTool(data.heldDna)
	tool.Parent = backpack
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid:EquipTool(tool)
	end
end

local function holdDna(player: Player, data, dna: Dna)
	if data.heldDna then
		table.insert(data.dnaInventory, data.heldDna)
	end
	data.heldDna = dna
	refreshHeldTool(player)
end

local function rollOffer(player: Player, data): Offer
	local isFirstPurchase = data.stats.DnaBought == 0
	local petId = if isFirstPurchase then rollStarterPetId(player, data.money) else rollPetId(player, 1)
	return { petId = petId, price = PetMath.getDnaPrice(petId) }
end

local function onSpin(player: Player)
	local data = services.DataService.get(player)
	if not data then
		return nil
	end

	local offers: { Offer } = {}
	for _ = 1, services.MonetizationService.getSpinOfferCount(player) do
		table.insert(offers, rollOffer(player, data))
	end
	pendingOffers[player] = offers
	data.stats.Spins += 1
	DnaService.spun:fire(player)
	return offers
end

-- offerIndex: which offer of the last spin to buy, or false to skip them all.
local function onRespondToOffer(player: Player, offerIndex: unknown): (boolean, string?)
	local offers = pendingOffers[player]
	local data = services.DataService.get(player)
	if not offers or not data then
		return false, "No offer"
	end
	if offerIndex == false then
		pendingOffers[player] = nil
		return true
	end
	local offer = if Validate.isWholeNumber(offerIndex, 1, #offers) then offers[offerIndex :: number] else nil
	if not offer then
		return false, "No offer"
	end
	if offer.isBought then
		return false, "You already bought this DNA!"
	end
	if getDnaCount(data) >= Economy.DNA_INVENTORY_CAP then
		return false, "Your DNA inventory is full! Put some DNA in incubators first."
	end
	if not services.EconomyService.trySpend(player, offer.price) then
		return false, `You need {NumberFormat.money(offer.price)}!`
	end

	offer.isBought = true
	holdDna(player, data, createDna(offer.petId))
	data.stats.DnaBought += 1
	DnaService.dnaBought:fire(player, offer.petId)
	services.StateService.markDirty(player)
	return true
end

local function onHoldDna(player: Player, uid: unknown): boolean
	local data = services.DataService.get(player)
	if not data or not Validate.isUid(uid) then
		return false
	end
	for index, dna in data.dnaInventory do
		if dna.uid == uid then
			table.remove(data.dnaInventory, index)
			holdDna(player, data, dna)
			services.StateService.markDirty(player)
			return true
		end
	end
	return false
end

local function onBuyLuckUpgrade(player: Player): (boolean, string?)
	local data = services.DataService.get(player)
	if not data then
		return false
	end
	local cost = Economy.getLuckUpgradeCost(data.luckLevel)
	if not cost then
		return false, "Luck is maxed!"
	end
	if not services.EconomyService.trySpend(player, cost) then
		return false, `You need {NumberFormat.money(cost)}!`
	end
	data.luckLevel += 1
	services.StateService.markDirty(player)
	services.StateService.notify(player, `Luck upgraded to level {data.luckLevel}! 🍀`, "success")
	return true
end

local function onUpdateSpinSettings(player: Player, settingName: unknown, value: unknown, rarityId: unknown): boolean
	local data = services.DataService.get(player)
	if not data or type(value) ~= "boolean" then
		return false
	end
	local settings = data.spinSettings
	if settingName == "confirmRareSkip" then
		settings.confirmRareSkip = value
	elseif settingName == "autoSpinStopAt" and type(rarityId) == "string" and Rarities.ById[rarityId] then
		settings.autoSpinStopAt[rarityId] = value
	else
		return false
	end
	services.StateService.markDirty(player)
	return true
end

function DnaService.init(registry)
	services = registry
	RemoteGuard.onInvoke("RequestSpin", onSpin, { cooldownSeconds = MIN_SECONDS_BETWEEN_SPINS })
	RemoteGuard.onInvoke("RespondToOffer", onRespondToOffer)
	RemoteGuard.onInvoke("UpdateSpinSettings", onUpdateSpinSettings)
	RemoteGuard.onInvoke("HoldDna", onHoldDna)
	RemoteGuard.onInvoke("BuyLuckUpgrade", onBuyLuckUpgrade)

	services.StateService.registerProvider("luckFactor", DnaService.getLuckFactor)
	services.StateService.registerProvider("spin", function(player)
		local data = services.DataService.get(player)
		return {
			offerCount = services.MonetizationService.getSpinOfferCount(player),
			settings = if data then data.spinSettings else nil,
		}
	end)
end

function DnaService.loadPlayer(player: Player)
	characterConnections[player] = player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Humanoid", 10)
		refreshHeldTool(player)
	end)
	if player.Character then
		task.spawn(refreshHeldTool, player)
	end
end

function DnaService.unloadPlayer(player: Player)
	pendingOffers[player] = nil
	if characterConnections[player] then
		characterConnections[player]:Disconnect()
		characterConnections[player] = nil
	end
end

-- Removes and returns the DNA in the player's hand (for incubators).
function DnaService.takeHeldDna(player: Player): Dna?
	local data = services.DataService.get(player)
	if not data or not data.heldDna then
		return nil
	end
	local dna = data.heldDna
	data.heldDna = false
	refreshHeldTool(player)
	services.StateService.markDirty(player)
	return dna
end

-- Removes and returns one DNA by uid, from the inventory or the hand (e.g. when sold).
function DnaService.takeDna(player: Player, uid: string): Dna?
	local data = services.DataService.get(player)
	if not data then
		return nil
	end
	if data.heldDna and data.heldDna.uid == uid then
		return DnaService.takeHeldDna(player)
	end
	for index, dna in data.dnaInventory do
		if dna.uid == uid then
			table.remove(data.dnaInventory, index)
			services.StateService.markDirty(player)
			return dna
		end
	end
	return nil
end

-- Admin tool: gives the DNA of a specific pet (into the hand, or the inventory if busy).
function DnaService.grantDna(player: Player, petId: string): boolean
	local data = services.DataService.get(player)
	if not data or not Pets.ById[petId] then
		return false
	end
	local dna = createDna(petId)
	if data.heldDna then
		table.insert(data.dnaInventory, dna)
	else
		holdDna(player, data, dna)
	end
	services.StateService.markDirty(player)
	return true
end

-- Admin tool: deletes the held DNA and the whole DNA inventory.
function DnaService.clearDna(player: Player)
	local data = services.DataService.get(player)
	if not data then
		return
	end
	data.heldDna = false
	table.clear(data.dnaInventory)
	pendingOffers[player] = nil
	refreshHeldTool(player)
	services.StateService.markDirty(player)
end

--[[
	Rewards (crates, daily rewards, quests). Rewards always succeed even past the
	inventory cap: a paid crate must never be lost.
]]
function DnaService.grantRandomDna(player: Player, minimumRarityOrder: number, _source: string): boolean
	local data = services.DataService.get(player)
	if not data then
		return false
	end
	local dna = createDna(rollPetId(player, minimumRarityOrder))
	if data.heldDna then
		table.insert(data.dnaInventory, dna)
	else
		holdDna(player, data, dna)
	end
	local rarity = PetMath.getRarityOf(dna.petId)
	services.StateService.notify(player, `You got {rarity.displayName} DNA: {Pets.get(dna.petId).displayName}!`, "rare")
	services.StateService.markDirty(player)
	return true
end

return DnaService
