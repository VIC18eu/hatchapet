--[[
	Pet abilities in the pen (zoo only): category traits of fused pets and the
	Electrified mutation's lightning. Tuning and the rules live in Config/Traits.

	Every second, each pen pet rolls once per trait it has (chance = 1 / interval for its
	level) and Electrified pets roll for a lightning strike (more often during a Storm):
	  Digger  - drops a fossil in the pen; the owner walks over it to collect the money
	  Stork   - cuts time off one incubating DNA
	  Pinata  - hangs a piñata in the pen that anyone can hit (owner + visitors earn)
	  Lightning (Electrified) - pays seconds of the pet's income on the spot

	Fossils and piñatas live in a "TraitDrops" folder of the owner's plot and are removed
	when they expire or the owner leaves. Visual effects (bolts, stork flights, popups)
	are drawn by every client from the "TraitEffect" event (TraitEffectsController).
]]

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Modifiers = require(Shared.Config.Modifiers)
local NumberFormat = require(Shared.Util.NumberFormat)
local PetInfo = require(Shared.PetInfo)
local Remotes = require(Shared.Remotes)
local Traits = require(Shared.Config.Traits)

local World = script.Parent.Parent.World
local TraitPropBuilder = require(World.TraitPropBuilder)
local WorldParts = require(World.WorldParts)

local TICK_SECONDS = 1
local DROPS_FOLDER_NAME = "TraitDrops"
local PINATA_PROMPT_NAME = "PinataPrompt"
local MAX_PINATAS_PER_PLOT = 2
local ELECTRIFIED_ID = "Electrified"
local GOLD_TEXT = Color3.fromRGB(255, 215, 70)

local DIGGER = Traits.DIGGER
local STORK = Traits.STORK
local PINATA = Traits.PINATA
local LIGHTNING = Traits.LIGHTNING

type Fossil = {
	model: Model,
	position: Vector3,
	amount: number,
	isGolden: boolean,
	petName: string,
	expiresAt: number,
	isCollected: boolean,
}

type Pinata = {
	model: Model,
	center: Vector3,
	petUid: string,
	petName: string,
	level: number,
	ownerAmountPerHit: number,
	breakBonus: number,
	hitsLeft: number,
	expiresAt: number,
	lastHitAt: { [Player]: number },
	label: TextLabel,
	isBroken: boolean,
}

type PlotDrops = {
	folder: Folder,
	fossils: { Fossil },
	pinatas: { Pinata },
}

local TraitService = {}

local services
local random = Random.new()
local dropsByPlayer: { [Player]: PlotDrops } = {}

-- Helpers ---------------------------------------------------------------------------------

local function fireEffect(payload: { [string]: any })
	Remotes.getEvent("TraitEffect"):FireAllClients(payload)
end

local function getPetIncome(player: Player, pet): number
	return services.EconomyService.getPetIncomePerSecond(player, pet)
end

local function pay(player: Player, amount: number): number
	local whole = math.floor(amount)
	if whole >= 1 then
		services.EconomyService.addMoney(player, whole)
	end
	return whole
end

local function getDrops(player: Player): PlotDrops?
	local existing = dropsByPlayer[player]
	if existing and existing.folder.Parent then
		return existing
	end
	local plot = services.PlotService.getPlot(player)
	if not plot then
		return nil
	end
	local folder = plot.model:FindFirstChild(DROPS_FOLDER_NAME) :: Folder?
	if folder then
		folder:ClearAllChildren()
	else
		folder = WorldParts.folder(DROPS_FOLDER_NAME, plot.model)
	end
	local drops = { folder = folder :: Folder, fossils = {}, pinatas = {} }
	dropsByPlayer[player] = drops
	return drops
end

local function getRandomPenPosition(player: Player): Vector3?
	local plot = services.PlotService.getPlot(player)
	if not plot then
		return nil
	end
	local center = plot.petsFolder:GetAttribute("PenCenter")
	local halfSize = plot.petsFolder:GetAttribute("PenHalfSize")
	if typeof(center) ~= "Vector3" or type(halfSize) ~= "number" then
		return nil
	end
	return center + Vector3.new(random:NextNumber(-halfSize, halfSize), 0, random:NextNumber(-halfSize, halfSize))
end

local function getRootPosition(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

-- Digger: fossils ----------------------------------------------------------------------------

local function removeFossil(drops: PlotDrops, fossil: Fossil)
	local index = table.find(drops.fossils, fossil)
	if index then
		table.remove(drops.fossils, index)
	end
	fossil.model:Destroy()
end

local function collectFossil(owner: Player, fossil: Fossil)
	local drops = dropsByPlayer[owner]
	if fossil.isCollected or not drops then
		return
	end
	fossil.isCollected = true
	removeFossil(drops, fossil)
	local paid = pay(owner, fossil.amount)
	fireEffect({ kind = "FossilCollected", ownerUserId = owner.UserId, position = fossil.position, amount = paid, isGolden = fossil.isGolden })
	if fossil.isGolden then
		Remotes.getEvent("Announcement"):FireAllClients({
			kind = "trait",
			message = `🌟 {owner.DisplayName}'s {fossil.petName} dug up a GOLDEN FOSSIL worth {NumberFormat.money(paid)}!`,
		})
	end
end

local function onFossilTouched(owner: Player, fossil: Fossil, hit: BasePart)
	local character = hit:FindFirstAncestorOfClass("Model")
	if character and Players:GetPlayerFromCharacter(character) == owner then
		collectFossil(owner, fossil)
	end
end

local function digFossil(player: Player, pet, level: number): boolean
	local drops = getDrops(player)
	local position = getRandomPenPosition(player)
	if not drops or not position or #drops.fossils >= DIGGER.MAX_PER_PLOT then
		return false
	end
	local isGolden = random:NextNumber() < DIGGER.GOLDEN_CHANCE[level]
	local seconds = if isGolden then DIGGER.GOLDEN_INCOME_SECONDS else DIGGER.FOSSIL_INCOME_SECONDS
	local amount = math.floor(getPetIncome(player, pet) * seconds)
	if amount < 1 then
		return false
	end

	local model, touchBox = TraitPropBuilder.buildFossil(position, isGolden, drops.folder)
	WorldParts.billboardLabel(model.PrimaryPart :: BasePart, {
		text = `{if isGolden then "🌟" else "🦴"} {NumberFormat.money(amount)}`,
		size = UDim2.fromScale(5, 1.3),
		offset = Vector3.new(0, 2, 0),
		textColor = if isGolden then GOLD_TEXT else Color3.new(1, 1, 1),
		maxDistance = 70,
	})
	local fossil: Fossil = {
		model = model,
		position = position,
		amount = amount,
		isGolden = isGolden,
		petName = PetInfo.getDisplayName(pet),
		expiresAt = os.clock() + DIGGER.LIFETIME_SECONDS,
		isCollected = false,
	}
	table.insert(drops.fossils, fossil)
	touchBox.Touched:Connect(function(hit)
		onFossilTouched(player, fossil, hit)
	end)

	fireEffect({ kind = "Fossil", ownerUserId = player.UserId, uid = pet.uid, position = position, isGolden = isGolden })
	if isGolden then
		services.StateService.notify(player, `🌟 {fossil.petName} dug up a GOLDEN FOSSIL! Grab it in your pen!`, "rare")
	end
	return true
end

-- Stork ----------------------------------------------------------------------------------------

local function deliverStork(player: Player, pet, level: number): boolean
	local seconds = STORK.SECONDS_CUT[level]
	local incubatorNumber, target = services.IncubatorService.cutRandomIncubator(player, seconds)
	if not incubatorNumber then
		return false
	end
	fireEffect({ kind = "Stork", ownerUserId = player.UserId, uid = pet.uid, target = target, seconds = seconds })
	return true
end

-- Piñata -----------------------------------------------------------------------------------------

local function updatePinataLabel(pinata: Pinata)
	pinata.label.Text = `🪅 {pinata.petName}'s Piñata\n<font color="#FFD246">{pinata.hitsLeft} hits left!</font>`
end

local function removePinata(drops: PlotDrops, pinata: Pinata)
	local index = table.find(drops.pinatas, pinata)
	if index then
		table.remove(drops.pinatas, index)
	end
	pinata.isBroken = true
	pinata.model:Destroy()
end

local function breakPinata(owner: Player, drops: PlotDrops, pinata: Pinata)
	removePinata(drops, pinata)
	local bonus = pay(owner, pinata.breakBonus)
	fireEffect({ kind = "PinataBreak", ownerUserId = owner.UserId, position = pinata.center, amount = bonus })
	services.StateService.notify(owner, `🪅 {pinata.petName}'s piñata broke! +{NumberFormat.money(bonus)} bonus`, "success")
end

local function hitPinata(owner: Player, pinata: Pinata, hitter: Player)
	local drops = dropsByPlayer[owner]
	if pinata.isBroken or not drops or not services.DataService.get(hitter) then
		return
	end
	local now = os.clock()
	if (pinata.lastHitAt[hitter] or 0) + PINATA.HIT_COOLDOWN_SECONDS > now then
		return
	end
	local hitterPosition = getRootPosition(hitter)
	if not hitterPosition or (hitterPosition - pinata.center).Magnitude > PINATA.MAX_HIT_DISTANCE + 4 then
		return
	end
	pinata.lastHitAt[hitter] = now
	pinata.hitsLeft -= 1

	local ownerAmount = pay(owner, pinata.ownerAmountPerHit)
	local hitterAmount = 0
	if hitter ~= owner then
		local visitorIncome = services.EconomyService.getIncomePerSecond(hitter)
		hitterAmount = pay(hitter, math.max(PINATA.VISITOR_MINIMUM_PER_HIT, visitorIncome * PINATA.VISITOR_INCOME_SECONDS_PER_HIT))
	end
	fireEffect({
		kind = "PinataHit",
		ownerUserId = owner.UserId,
		hitterUserId = hitter.UserId,
		position = pinata.center,
		ownerAmount = ownerAmount,
		hitterAmount = hitterAmount,
	})

	if pinata.hitsLeft <= 0 then
		breakPinata(owner, drops, pinata)
	else
		updatePinataLabel(pinata)
	end
end

local function spawnPinata(player: Player, pet, level: number): boolean
	local drops = getDrops(player)
	local position = getRandomPenPosition(player)
	if not drops or not position or #drops.pinatas >= MAX_PINATAS_PER_PLOT then
		return false
	end
	for _, existing in drops.pinatas do
		if existing.petUid == pet.uid then
			return false
		end
	end

	local model, body = TraitPropBuilder.buildPinata(position, drops.folder)
	local petName = PetInfo.getDisplayName(pet)
	local petIncome = getPetIncome(player, pet)
	local prompt = WorldParts.prompt(body:FindFirstChild("PromptAttachment") :: Attachment, {
		name = PINATA_PROMPT_NAME,
		actionText = "Hit!",
		objectText = `{petName}'s Piñata`,
		holdDuration = 0,
		maxDistance = PINATA.MAX_HIT_DISTANCE,
	})
	local label = WorldParts.billboardLabel(body, {
		text = "",
		size = UDim2.fromScale(7, 2),
		offset = Vector3.new(0, 3.4, 0),
		maxDistance = 90,
	})
	local pinata: Pinata = {
		model = model,
		center = model:GetAttribute("BodyCenter") :: Vector3,
		petUid = pet.uid,
		petName = petName,
		level = level,
		ownerAmountPerHit = petIncome * PINATA.OWNER_INCOME_SECONDS_PER_HIT[level],
		breakBonus = petIncome * PINATA.OWNER_BREAK_BONUS_SECONDS[level],
		hitsLeft = PINATA.HITS,
		expiresAt = os.clock() + PINATA.LIFETIME_SECONDS,
		lastHitAt = {},
		label = label,
		isBroken = false,
	}
	updatePinataLabel(pinata)
	table.insert(drops.pinatas, pinata)
	prompt.Triggered:Connect(function(hitter)
		hitPinata(player, pinata, hitter)
	end)

	fireEffect({ kind = "Pinata", ownerUserId = player.UserId, uid = pet.uid, position = pinata.center })
	services.StateService.notify(player, `🪅 {petName} turned into a piñata! Hit it - visitors can too!`, "info")
	return true
end

-- Electrified: lightning ----------------------------------------------------------------------------

local function strikeLightning(player: Player, pet): boolean
	local amount = pay(player, getPetIncome(player, pet) * LIGHTNING.INCOME_SECONDS)
	fireEffect({ kind = "Lightning", ownerUserId = player.UserId, uid = pet.uid, amount = amount })
	return true
end

-- Loop -------------------------------------------------------------------------------------------

local ACTIVATORS: { [string]: (Player, any, number) -> boolean } = {
	Digger = digFossil,
	Stork = deliverStork,
	Pinata = spawnPinata,
}

local function isStormRunning(): boolean
	local electrified = Modifiers.ById[ELECTRIFIED_ID]
	return electrified ~= nil and services.EventService.getActiveEventId() == electrified.eventId
end

local function getLightningInterval(): number
	return LIGHTNING.INTERVAL_SECONDS / (if isStormRunning() then LIGHTNING.STORM_MULTIPLIER else 1)
end

local function expireDrops(player: Player)
	local drops = dropsByPlayer[player]
	if not drops then
		return
	end
	local now = os.clock()
	for index = #drops.fossils, 1, -1 do
		local fossil = drops.fossils[index]
		if now >= fossil.expiresAt then
			removeFossil(drops, fossil)
		end
	end
	for index = #drops.pinatas, 1, -1 do
		local pinata = drops.pinatas[index]
		if now >= pinata.expiresAt then
			removePinata(drops, pinata)
		end
	end
end

local function tickPlayer(player: Player, data)
	local lightningChance = TICK_SECONDS / getLightningInterval()
	for _, pet in data.pets do
		if not pet.isInPen then
			continue
		end
		for _, entry in PetInfo.getTraits(pet) do
			local activate = ACTIVATORS[entry.trait.id]
			if activate and random:NextNumber() < TICK_SECONDS / entry.trait.intervalSeconds[entry.level] then
				activate(player, pet, entry.level)
			end
		end
		if pet.modifiers[ELECTRIFIED_ID] and random:NextNumber() < lightningChance then
			strikeLightning(player, pet)
		end
	end
	expireDrops(player)
end

-- Lifecycle -----------------------------------------------------------------------------------------

function TraitService.init(registry)
	services = registry
end

function TraitService.start()
	task.spawn(function()
		while true do
			task.wait(TICK_SECONDS)
			for player, data in services.DataService.getAllLoaded() do
				if services.PlotService.getPlot(player) then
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
	local drops = dropsByPlayer[player]
	dropsByPlayer[player] = nil
	if drops then
		drops.folder:Destroy()
	end
end

-- Admin tool: every ability and lightning of the player's pen pets fires once now.
function TraitService.triggerAll(player: Player): number
	local data = services.DataService.get(player)
	if not data then
		return 0
	end
	local activatedCount = 0
	for _, pet in data.pets do
		if not pet.isInPen then
			continue
		end
		for _, entry in PetInfo.getTraits(pet) do
			local activate = ACTIVATORS[entry.trait.id]
			if activate and activate(player, pet, entry.level) then
				activatedCount += 1
			end
		end
		if pet.modifiers[ELECTRIFIED_ID] and strikeLightning(player, pet) then
			activatedCount += 1
		end
	end
	return activatedCount
end

return TraitService
