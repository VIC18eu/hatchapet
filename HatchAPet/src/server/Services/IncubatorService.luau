--[[
	Incubators: unlock, insert held DNA, count down (real time, so it keeps going
	offline), and hatch on collect. Hatching rolls weight + modifiers.

	Incubator 1 (the leftmost) is free. Any locked incubator can be bought, in any
	order; the price depends only on how many the player already owns.

	Other players visiting the plot can help an incubating DNA once ("HelpPrompt"):
	it cuts Economy.INCUBATOR_HELP_TIME_REDUCTION of its total incubation time. The
	helper is stored on the slot, so each DNA (each future pet) is helped at most once.

	The owner's prompt on an incubating DNA opens the speed-up dialog on their client
	("OpenSpeedUp"): finish now with crystals (price follows the time left) or Robux.

	While a server event speeds up hatching (Hatch Rush), every incubating DNA of the
	players in this server has its readyAt pulled in each second, so incubators run
	that many times faster (offline time is unaffected).

	data.unlockedIncubators["N"] = true
	data.incubators["N"] = { petId, startedAt, readyAt, helpedBy?, eventId?, potions? }   (unix seconds, UserId)

	`eventId` is the last weather event (Config/Modifiers eventId) that ran while the DNA
	was incubating: its mutation can still be rolled when the DNA is collected after the
	event ended (EventService.getRollEventId).

	`potions` = { [modifierId] = tier }: mutation potions used on the DNA (PotionService,
	Config/Potions). They multiply those mutations' chances when it hatches.
]]

local HttpService = game:GetService("HttpService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Crystals = require(Shared.Config.Crystals)
local Economy = require(Shared.Config.Economy)
local Modifiers = require(Shared.Config.Modifiers)
local NumberFormat = require(Shared.Util.NumberFormat)
local PetMath = require(Shared.PetMath)
local Pets = require(Shared.Config.Pets)
local Potions = require(Shared.Config.Potions)
local Rarities = require(Shared.Config.Rarities)
local Remotes = require(Shared.Remotes)
local Signal = require(Shared.Util.Signal)

local RemoteGuard = require(script.Parent.Parent.Network.RemoteGuard)
local Validate = require(script.Parent.Parent.Network.Validate)

local VISUAL_REFRESH_SECONDS = 1
local LOCKED_COLOR = Color3.fromRGB(120, 120, 135)

local IncubatorService = {
	hatched = Signal.new(), -- (player, pet)
}

local services
local random = Random.new()

type IncubatorState = "Locked" | "Purchasable" | "Empty" | "Incubating" | "Ready"

local function isValidIncubatorNumber(number: unknown): boolean
	return Validate.isWholeNumber(number, 1, Economy.INCUBATOR_MAX_COUNT)
end

local function getSlot(data, number: number)
	return data.incubators[tostring(number)]
end

local function isUnlocked(data, number: number): boolean
	return data.unlockedIncubators[tostring(number)] == true
end

local function countUnlocked(data): number
	local count = 0
	for _, isOwned in data.unlockedIncubators do
		if isOwned then
			count += 1
		end
	end
	return count
end

local function countPets(data): number
	local count = 0
	for _ in data.pets do
		count += 1
	end
	return count
end

local function getState(data, number: number): IncubatorState
	if not isUnlocked(data, number) then
		return if Economy.getIncubatorCost(countUnlocked(data)) then "Purchasable" else "Locked"
	end
	local slot = getSlot(data, number)
	if not slot then
		return "Empty"
	end
	return if os.time() >= slot.readyAt then "Ready" else "Incubating"
end

local function renderIncubator(handle, data, plotColor: Color3)
	local state = getState(data, handle.number)
	local slot = getSlot(data, handle.number)
	local isOwned = isUnlocked(data, handle.number)

	handle.pad.Color = if isOwned then plotColor else LOCKED_COLOR
	handle.dome.Transparency = if isOwned then 0.55 else 0.8
	handle.capsule.Transparency = if slot then 0 else 1

	if slot then
		local rarity = PetMath.getRarityOf(slot.petId)
		handle.capsule.Color = rarity.color
	end

	if state == "Locked" then
		handle.label.Text = "🔒"
		handle.prompt.ActionText = "Locked"
	elseif state == "Purchasable" then
		local cost = Economy.getIncubatorCost(countUnlocked(data)) or 0
		handle.label.Text = `🔒 Unlock\n<font color="#78FF5A">{NumberFormat.money(cost)}</font>`
		handle.prompt.ActionText = `Unlock ({NumberFormat.money(cost)})`
	elseif state == "Empty" then
		handle.label.Text = "Empty\n<font color=\"#BDEBFF\">Hold DNA here</font>"
		handle.prompt.ActionText = "Insert DNA"
	elseif state == "Incubating" then
		local species = Pets.get(slot.petId)
		local rarity = PetMath.getRarityOf(slot.petId)
		local remaining = slot.readyAt - os.time()
		local helpedMark = if slot.helpedBy then " 🤝" else ""
		local potionMark = if slot.potions and next(slot.potions) then " 🧪" else ""
		handle.label.Text = `<font color="#{rarity.color:ToHex()}">{species.displayName}</font>\n⏳ {NumberFormat.duration(remaining)}{helpedMark}{potionMark}`
		handle.prompt.ActionText = "⚡ Hatch now"
	else
		local species = Pets.get(slot.petId)
		handle.label.Text = `{species.displayName}\n<font color="#78FF5A">READY!</font>`
		handle.prompt.ActionText = "Hatch!"
	end
	handle.model:SetAttribute("State", state)
	handle.model:SetAttribute("ReadyAt", if slot then slot.readyAt else 0)
	-- Visitors only see the help prompt while this is false (WorldController).
	handle.model:SetAttribute("Helped", slot ~= nil and slot.helpedBy ~= nil)
end

local function renderPlayer(player: Player)
	local plot = services.PlotService.getPlot(player)
	local data = services.DataService.get(player)
	if not plot or not data then
		return
	end
	for _, handle in plot.incubators do
		renderIncubator(handle, data, plot.color)
	end
end

local function resetPlotVisuals(plot)
	for _, handle in plot.incubators do
		handle.pad.Color = LOCKED_COLOR
		handle.capsule.Transparency = 1
		handle.label.Text = ""
		handle.prompt.ActionText = "Locked"
		handle.model:SetAttribute("State", "Locked")
		handle.model:SetAttribute("Helped", false)
	end
end

local function announceIfRare(player: Player, pet)
	local rarity = PetMath.getRarityOf(pet.petId)
	local isAnnounced = rarity.isAnnounced
	for modifierId in pet.modifiers do
		if Modifiers.ById[modifierId] and Modifiers.ById[modifierId].isAnnounced then
			isAnnounced = true
		end
	end
	if not isAnnounced then
		return
	end
	Remotes.getEvent("Announcement"):FireAllClients({
		kind = "hatch",
		playerName = player.DisplayName,
		petId = pet.petId,
		modifiers = pet.modifiers,
		weight = pet.weight,
	})
end

local function hatch(player: Player, number: number)
	local data = services.DataService.get(player)
	local slot = getSlot(data, number)
	if not slot or os.time() < slot.readyAt then
		return
	end
	if countPets(data) >= Economy.PET_INVENTORY_CAP then
		services.StateService.notify(player, "Your pet inventory is full!", "error")
		return
	end

	local luckFactor = services.DnaService.getLuckFactor(player)
	local pet = {
		uid = HttpService:GenerateGUID(false),
		petId = slot.petId,
		weight = PetMath.rollWeight(random),
		modifiers = PetMath.rollModifiers(
			random,
			luckFactor * services.EventService.getModifierChanceMultiplier(),
			services.EventService.getRollEventId(slot.eventId),
			Potions.getChanceMultipliers(slot.potions)
		),
		isInPen = false,
		hatchedAt = os.time(),
	}
	data.incubators[tostring(number)] = nil

	local discovered = data.discovered[pet.petId] or {}
	discovered.Base = true
	for modifierId in pet.modifiers do
		discovered[modifierId] = true
	end
	data.discovered[pet.petId] = discovered

	data.stats.Hatches += 1
	local rarityOrder = PetMath.getRarityOf(pet.petId).order
	if rarityOrder >= Rarities.getOrder("Rare") then
		data.stats.RareHatches += 1
	end
	if rarityOrder >= Rarities.getOrder("Epic") then
		data.stats.EpicHatches += 1
	end
	if next(pet.modifiers) ~= nil then
		data.stats.ModifierHatches += 1
	end

	local isInPen = services.PenService.addNewPet(player, pet)
	Remotes.getEvent("PetHatched"):FireClient(player, pet, isInPen)
	announceIfRare(player, pet)
	IncubatorService.hatched:fire(player, pet)
	renderPlayer(player)
end

-- The very first DNA a player incubates hatches fast so the tutorial shows the whole loop.
local function getIncubationSeconds(data, petId: string): number
	local isFirstEver = data.stats.Hatches == 0 and next(data.incubators) == nil
	if isFirstEver then
		return math.min(Economy.FIRST_HATCH_SECONDS, PetMath.getIncubationSeconds(petId))
	end
	return PetMath.getIncubationSeconds(petId)
end

local function insertDna(player: Player, number: number)
	local data = services.DataService.get(player)
	if not data.heldDna then
		services.StateService.notify(player, "Hold a DNA first! Buy one at the DNA machine.", "error")
		return
	end
	local incubationSeconds = getIncubationSeconds(data, data.heldDna.petId)
	local dna = services.DnaService.takeHeldDna(player)
	local now = os.time()
	data.incubators[tostring(number)] = {
		petId = dna.petId,
		startedAt = now,
		readyAt = now + incubationSeconds,
		eventId = services.EventService.getActiveWeatherEventId(),
	}
	services.StateService.markDirty(player)
	renderPlayer(player)
end

local function onPromptTriggered(plot, number: number, player: Player)
	if services.PlotService.getOwner(plot) ~= player then
		return
	end
	local data = services.DataService.get(player)
	local state = getState(data, number)
	if state == "Purchasable" then
		IncubatorService.unlock(player, number)
	elseif state == "Empty" then
		insertDna(player, number)
	elseif state == "Incubating" then
		Remotes.getEvent("OpenSpeedUp"):FireClient(player, "Incubator", number)
	elseif state == "Ready" then
		hatch(player, number)
	end
end

local function isNearIncubator(player: Player, handle): boolean
	local character = player.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	if not rootPart or not rootPart:IsA("BasePart") then
		return false
	end
	return (rootPart.Position - handle.base.Position).Magnitude <= Economy.INCUBATOR_HELP_MAX_DISTANCE
end

-- A visitor helps the plot owner's incubating DNA: once per DNA, never by the owner.
local function help(plot, handle, helper: Player)
	local owner = services.PlotService.getOwner(plot)
	if not owner or owner == helper then
		return
	end
	local ownerData = services.DataService.get(owner)
	local helperData = services.DataService.get(helper)
	if not ownerData or not helperData or getState(ownerData, handle.number) ~= "Incubating" then
		return
	end
	local slot = getSlot(ownerData, handle.number)
	if slot.helpedBy then
		services.StateService.notify(helper, "This incubator was already helped!", "info")
		return
	end
	if not isNearIncubator(helper, handle) then
		return
	end

	local totalSeconds = slot.readyAt - slot.startedAt
	local savedSeconds = math.max(1, math.floor(totalSeconds * Economy.INCUBATOR_HELP_TIME_REDUCTION))
	slot.helpedBy = helper.UserId
	slot.readyAt = math.max(os.time(), slot.readyAt - savedSeconds)
	helperData.stats.IncubatorHelps += 1

	local savedText = NumberFormat.duration(savedSeconds)
	services.StateService.notify(helper, `You helped {owner.DisplayName}'s incubator! (-{savedText}) 🤝`, "success")
	services.StateService.notify(owner, `{helper.DisplayName} helped your incubator! (-{savedText}) 🤝`, "success")
	services.StateService.markDirty(owner)
	renderPlayer(owner)
end

-- Pulls every incubating DNA `seconds` closer to ready (hatch speed events).
local function advanceIncubators(player: Player, seconds: number)
	local data = services.DataService.get(player)
	if not data then
		return
	end
	local now = os.time()
	for _, slot in data.incubators do
		if slot.readyAt > now then
			slot.readyAt = math.max(now, slot.readyAt - seconds)
		end
	end
end

--[[
	Cuts `seconds` off one random incubating DNA of the player (Stork ability).
	Returns the incubator number and its capsule position for the visual, or nil
	when nothing is incubating.
]]
function IncubatorService.cutRandomIncubator(player: Player, seconds: number): (number?, Vector3?)
	local data = services.DataService.get(player)
	local plot = services.PlotService.getPlot(player)
	if not data or not plot then
		return nil, nil
	end
	local incubating = {}
	for _, handle in plot.incubators do
		if getState(data, handle.number) == "Incubating" then
			table.insert(incubating, handle)
		end
	end
	if #incubating == 0 then
		return nil, nil
	end
	local handle = incubating[random:NextInteger(1, #incubating)]
	local slot = getSlot(data, handle.number)
	slot.readyAt = math.max(os.time(), slot.readyAt - seconds)
	renderPlayer(player)
	services.StateService.markDirty(player)
	return handle.number, handle.capsule.Position
end

-- A weather event started: every DNA still incubating in this server remembers it.
function IncubatorService.noteWeatherEvent(eventId: string)
	for player in services.DataService.getAllLoaded() do
		local data = services.DataService.get(player)
		for _, slot in (data and data.incubators) or {} do
			if os.time() < slot.readyAt then
				slot.eventId = eventId
			end
		end
	end
end

-- Pulls every incubating DNA of the player `seconds` closer (Wishing Star). Returns how many.
function IncubatorService.advanceAll(player: Player, seconds: number): number
	local data = services.DataService.get(player)
	if not data then
		return 0
	end
	local count = 0
	for _, slot in data.incubators do
		if slot.readyAt > os.time() then
			count += 1
		end
	end
	advanceIncubators(player, seconds)
	renderPlayer(player)
	services.StateService.markDirty(player)
	return count
end

-- Why a potion of `modifierId` / `tier` can't go on incubator `number` right now, or nil.
function IncubatorService.getPotionBlockReason(player: Player, number: number, modifierId: string, tier: number): string?
	local data = services.DataService.get(player)
	if not data or getState(data, number) ~= "Incubating" then
		return "Use potions on a DNA that is incubating!"
	end
	local usedPotions = getSlot(data, number).potions
	local usedTier = usedPotions and usedPotions[modifierId]
	if usedTier and usedTier >= tier then
		return "This DNA already has that potion (or a stronger one)!"
	end
	return nil
end

-- Puts a potion on incubating DNA `number` (PotionService checked and took it first).
function IncubatorService.applyPotion(player: Player, number: number, modifierId: string, tier: number)
	local data = services.DataService.get(player)
	local slot = getSlot(data, number)
	slot.potions = slot.potions or {}
	slot.potions[modifierId] = tier
	services.StateService.markDirty(player)
	renderPlayer(player)
end

-- Crystals finish an incubating DNA now; the price follows the time left.
function IncubatorService.speedUp(player: Player, number: number): (boolean, string?)
	local data = services.DataService.get(player)
	if not data or getState(data, number) ~= "Incubating" then
		return false, "Nothing is incubating there"
	end
	if countPets(data) >= Economy.PET_INVENTORY_CAP then
		services.StateService.notify(player, "Your pet inventory is full!", "error")
		return false, "Inventory full"
	end
	local slot = getSlot(data, number)
	local price = Crystals.getIncubatorSpeedUpCost(slot.readyAt - os.time())
	if not services.CrystalService.trySpend(player, price, "incubatorSpeedUp") then
		return services.CrystalService.notEnough(player, price)
	end
	slot.readyAt = os.time()
	data.stats.SpeedUps += 1
	hatch(player, number)
	return true
end

function IncubatorService.init(registry)
	services = registry
	-- Without a number the Shop button buys the leftmost locked incubator.
	RemoteGuard.onInvoke("BuyIncubator", function(player, number)
		if number ~= nil and not isValidIncubatorNumber(number) then
			return false, "Invalid incubator"
		end
		return IncubatorService.unlock(player, number)
	end)
	RemoteGuard.onInvoke("SpeedUpIncubator", function(player, number)
		if not isValidIncubatorNumber(number) then
			return false, "Invalid incubator"
		end
		return IncubatorService.speedUp(player, number)
	end)
end

function IncubatorService.start()
	for _, plot in services.PlotService.getAllPlots() do
		resetPlotVisuals(plot)
		for _, handle in plot.incubators do
			handle.prompt.Triggered:Connect(function(player)
				onPromptTriggered(plot, handle.number, player)
			end)
			handle.helpPrompt.Triggered:Connect(function(player)
				help(plot, handle, player)
			end)
		end
	end

	task.spawn(function()
		local boostedSeconds = 0
		while true do
			local elapsed = task.wait(VISUAL_REFRESH_SECONDS)
			boostedSeconds += elapsed * (services.EventService.getHatchSpeedMultiplier() - 1)
			local wholeSeconds = math.floor(boostedSeconds)
			boostedSeconds -= wholeSeconds
			for player in services.DataService.getAllLoaded() do
				if wholeSeconds > 0 then
					advanceIncubators(player, wholeSeconds)
				end
				renderPlayer(player)
			end
		end
	end)
end

function IncubatorService.loadPlayer(player: Player)
	renderPlayer(player)
end

function IncubatorService.unloadPlayer(player: Player)
	local plot = services.PlotService.getPlot(player)
	if plot then
		resetPlotVisuals(plot)
	end
end

--[[
	Buys incubator `number`, or the leftmost locked one when no number is given
	(the Shop button). The price only depends on how many incubators are owned.
]]
function IncubatorService.unlock(player: Player, number: number?): (boolean, string?)
	local data = services.DataService.get(player)
	if not data then
		return false
	end
	local targetNumber = number
	if not targetNumber then
		for candidate = 1, Economy.INCUBATOR_MAX_COUNT do
			if not isUnlocked(data, candidate) then
				targetNumber = candidate
				break
			end
		end
	end
	if not targetNumber or targetNumber < 1 or targetNumber > Economy.INCUBATOR_MAX_COUNT then
		return false, "All incubators unlocked!"
	end
	if isUnlocked(data, targetNumber) then
		return false, "Already unlocked"
	end

	local cost = Economy.getIncubatorCost(countUnlocked(data))
	if not cost then
		return false, "All incubators unlocked!"
	end
	if not services.EconomyService.trySpend(player, cost) then
		services.StateService.notify(player, `You need {NumberFormat.money(cost)}!`, "error")
		return false, "Not enough money"
	end
	data.unlockedIncubators[tostring(targetNumber)] = true
	data.incubatorCount = countUnlocked(data)
	services.StateService.markDirty(player)
	services.StateService.notify(player, `Incubator unlocked! ({data.incubatorCount}/{Economy.INCUBATOR_MAX_COUNT})`, "success")
	renderPlayer(player)
	return true
end

-- Admin tool: unlocks every incubator for free.
function IncubatorService.unlockAll(player: Player)
	local data = services.DataService.get(player)
	if not data then
		return
	end
	for number = 1, Economy.INCUBATOR_MAX_COUNT do
		data.unlockedIncubators[tostring(number)] = true
	end
	data.incubatorCount = countUnlocked(data)
	services.StateService.markDirty(player)
	renderPlayer(player)
end

-- Admin tool: every incubating DNA becomes ready to hatch (the player still collects it).
function IncubatorService.finishAll(player: Player): number
	local data = services.DataService.get(player)
	if not data then
		return 0
	end
	local now = os.time()
	local finishedCount = 0
	for _, slot in data.incubators do
		if slot.readyAt > now then
			slot.readyAt = now
			finishedCount += 1
		end
	end
	services.StateService.markDirty(player)
	renderPlayer(player)
	return finishedCount
end

-- Robux skip. Without a specific number, finishes the incubator closest to done.
function IncubatorService.finishInstantly(player: Player, incubatorNumber: number?): boolean
	local data = services.DataService.get(player)
	if not data then
		return false
	end
	local targetNumber = if isValidIncubatorNumber(incubatorNumber) then incubatorNumber else nil
	if not targetNumber or getState(data, targetNumber) ~= "Incubating" then
		targetNumber = nil
		local soonestReadyAt = math.huge
		for key, slot in data.incubators do
			local number = tonumber(key)
			if number and getState(data, number) == "Incubating" and slot.readyAt < soonestReadyAt then
				soonestReadyAt = slot.readyAt
				targetNumber = number
			end
		end
	end
	if not targetNumber then
		-- Everything finished before the purchase went through; never waste a paid product.
		return services.DnaService.grantRandomDna(player, 2, "skipCompensation")
	end
	getSlot(data, targetNumber).readyAt = os.time()
	hatch(player, targetNumber)
	return true
end

return IncubatorService
