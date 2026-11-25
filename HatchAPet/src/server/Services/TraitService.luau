--[[
	Pet abilities in the pen (zoo only): category traits of fused pets and the
	Electrified mutation's lightning. Tuning and the rules live in Config/Traits.

	Every second, each pen pet rolls once per trait it has (chance = 1 / interval for its
	level) and Electrified pets roll for a lightning strike (more often during a Storm):
	  Digger   - drops a fossil in the pen (money)
	  Bottle   - washes up a bottle in the pen (money, crystals or a random DNA)
	  Wish     - a wishing star falls into the pen (a random wish)
	  Stork    - cuts time off one incubating DNA
	  Pinata   - hangs a piñata in the pen that anyone can hit (owner + visitors earn)
	  Stampede - the Wild pets run and pay for every different kind of pet in the pen
	  Lightning (Electrified) - pays seconds of the pet's income on the spot

	Fossils, bottles and stars are "pickups": they sit in the pen until the owner walks
	into them or they expire. Pickups and piñatas live in a "TraitDrops" folder of the
	owner's plot and are removed when the owner leaves. Visual effects (bolts, stork
	flights, falling stars, popups) are drawn by every client from the "TraitEffect"
	event (TraitEffectsController).
]]

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Crystals = require(Shared.Config.Crystals)
local Modifiers = require(Shared.Config.Modifiers)
local NumberFormat = require(Shared.Util.NumberFormat)
local PetInfo = require(Shared.PetInfo)
local Remotes = require(Shared.Remotes)
local Traits = require(Shared.Config.Traits)
local WeightedRandom = require(Shared.Util.WeightedRandom)

local World = script.Parent.Parent.World
local TraitPropBuilder = require(World.TraitPropBuilder)
local WorldParts = require(World.WorldParts)

local TICK_SECONDS = 1
local DAY_SECONDS = 86400
local DROPS_FOLDER_NAME = "TraitDrops"
local PINATA_PROMPT_NAME = "PinataPrompt"
local MAX_PINATAS_PER_PLOT = 2
local ELECTRIFIED_ID = "Electrified"
local WILD_CATEGORY_ID = "Wild"
local GOLD_TEXT = Color3.fromRGB(255, 215, 70)

local DIGGER = Traits.DIGGER
local BOTTLE = Traits.BOTTLE
local WISH = Traits.WISH
local STORK = Traits.STORK
local PINATA = Traits.PINATA
local STAMPEDE = Traits.STAMPEDE
local PICKUP = Traits.PICKUP
local LIGHTNING = Traits.LIGHTNING

-- What a pickup gave, for the popup on the owner's screen.
type PickupResult = { text: string, tone: string }

type Pickup = {
	model: Model,
	position: Vector3,
	expiresAt: number,
	isCollected: boolean,
	collect: (owner: Player) -> PickupResult,
}

type Pinata = {
	model: Model,
	center: Vector3,
	petUid: string,
	petName: string,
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
	pickups: { Pickup },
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

local function notify(player: Player, message: string, kind: string)
	services.StateService.notify(player, message, kind)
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

-- Gives up to `amount` crystals, within today's DAILY_CRYSTAL_CAP. Returns what was given.
local function grantCrystals(player: Player, amount: number): number
	local data = services.DataService.get(player)
	if not data then
		return 0
	end
	local today = math.floor(os.time() / DAY_SECONDS)
	local rewards = data.traitRewards
	if rewards.day ~= today then
		rewards.day = today
		rewards.crystals = 0
	end
	local granted = math.max(0, math.min(amount, Traits.DAILY_CRYSTAL_CAP - rewards.crystals))
	if granted > 0 then
		rewards.crystals += granted
		services.CrystalService.add(player, granted, "petAbility")
	end
	return granted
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
	local drops = { folder = folder :: Folder, pickups = {}, pinatas = {} }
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

-- Picks a key of a { [key] = weight } config table.
local function pickWeighted(weights: { [string]: number }): string
	local keys = {}
	for key in weights do
		table.insert(keys, key)
	end
	table.sort(keys)
	return WeightedRandom.pick(keys, function(key)
		return weights[key]
	end, random) :: string
end

-- Pickups (fossils, bottles, stars) ---------------------------------------------------------

local function removePickup(drops: PlotDrops, pickup: Pickup)
	local index = table.find(drops.pickups, pickup)
	if index then
		table.remove(drops.pickups, index)
	end
	pickup.model:Destroy()
end

local function collectPickup(owner: Player, pickup: Pickup)
	local drops = dropsByPlayer[owner]
	if pickup.isCollected or not drops then
		return
	end
	pickup.isCollected = true
	removePickup(drops, pickup)
	local result = pickup.collect(owner)
	fireEffect({ kind = "PickupCollected", ownerUserId = owner.UserId, position = pickup.position, text = result.text, tone = result.tone })
end

local function canDropPickup(drops: PlotDrops?): boolean
	return drops ~= nil and #drops.pickups < PICKUP.MAX_PER_PLOT
end

-- Places a built pickup prop, with an optional billboard, and wires its touch box.
local function addPickup(owner: Player, drops: PlotDrops, model: Model, touchBox: BasePart, position: Vector3, labelText: string?, labelColor: Color3?, collect: (Player) -> PickupResult)
	if labelText then
		WorldParts.billboardLabel(model.PrimaryPart :: BasePart, {
			text = labelText,
			size = UDim2.fromScale(5, 1.3),
			offset = Vector3.new(0, 2.2, 0),
			textColor = labelColor or Color3.new(1, 1, 1),
			maxDistance = 70,
		})
	end
	local pickup: Pickup = {
		model = model,
		position = position,
		expiresAt = os.clock() + PICKUP.LIFETIME_SECONDS,
		isCollected = false,
		collect = collect,
	}
	table.insert(drops.pickups, pickup)
	touchBox.Touched:Connect(function(hit)
		local character = hit:FindFirstAncestorOfClass("Model")
		if character and Players:GetPlayerFromCharacter(character) == owner then
			collectPickup(owner, pickup)
		end
	end)
end

-- Digger --------------------------------------------------------------------------------------

local function digFossil(player: Player, pet, level: number): boolean
	local drops = getDrops(player)
	local position = getRandomPenPosition(player)
	if not drops or not position or not canDropPickup(drops) then
		return false
	end
	local isGolden = random:NextNumber() < DIGGER.GOLDEN_CHANCE[level]
	local seconds = if isGolden then DIGGER.GOLDEN_INCOME_SECONDS else DIGGER.FOSSIL_INCOME_SECONDS
	local amount = math.floor(getPetIncome(player, pet) * seconds)
	if amount < 1 then
		return false
	end
	local petName = PetInfo.getDisplayName(pet)
	local model, touchBox = TraitPropBuilder.buildFossil(position, isGolden, drops.folder)
	local labelText = `{if isGolden then "🌟" else "🦴"} {NumberFormat.money(amount)}`
	addPickup(player, drops, model, touchBox, position, labelText, if isGolden then GOLD_TEXT else nil, function(owner)
		local paid = pay(owner, amount)
		if isGolden then
			Remotes.getEvent("Announcement"):FireAllClients({
				kind = "trait",
				message = `🌟 {owner.DisplayName}'s {petName} dug up a GOLDEN FOSSIL worth {NumberFormat.money(paid)}!`,
			})
		end
		return { text = `+{NumberFormat.money(paid)} {if isGolden then "🌟" else "🦴"}`, tone = if isGolden then "gold" else "money" }
	end)

	fireEffect({ kind = "Fossil", ownerUserId = player.UserId, uid = pet.uid, position = position, isGolden = isGolden })
	if isGolden then
		notify(player, `🌟 {petName} dug up a GOLDEN FOSSIL! Grab it in your pen!`, "rare")
	end
	return true
end

-- Bottle -------------------------------------------------------------------------------------

local function openBottle(owner: Player, level: number, moneyAmount: number): PickupResult
	local content = pickWeighted(BOTTLE.CONTENT_WEIGHTS)
	if content == "Crystals" then
		local granted = grantCrystals(owner, BOTTLE.CRYSTALS[level])
		if granted > 0 then
			return { text = `+{Crystals.format(granted)} 🍾`, tone = "crystal" }
		end
	elseif content == "Dna" then
		-- DnaService shows its own "You got ... DNA" toast.
		services.DnaService.grantRandomDna(owner, BOTTLE.DNA_MIN_RARITY[level], "bottle")
		return { text = "🧬 DNA! 🍾", tone = "ocean" }
	end
	-- Money, or crystals once today's cap is reached.
	return { text = `+{NumberFormat.money(pay(owner, moneyAmount))} 🍾`, tone = "money" }
end

local function washUpBottle(player: Player, pet, level: number): boolean
	local drops = getDrops(player)
	local position = getRandomPenPosition(player)
	if not drops or not position or not canDropPickup(drops) then
		return false
	end
	local moneyAmount = getPetIncome(player, pet) * BOTTLE.MONEY_INCOME_SECONDS
	local model, touchBox = TraitPropBuilder.buildBottle(position, drops.folder)
	addPickup(player, drops, model, touchBox, position, "🍾 ?", Color3.fromRGB(150, 220, 255), function(owner)
		return openBottle(owner, level, moneyAmount)
	end)
	fireEffect({ kind = "Bottle", ownerUserId = player.UserId, uid = pet.uid, position = position })
	notify(player, `🍾 {PetInfo.getDisplayName(pet)} found a bottle! Open it in your pen.`, "info")
	return true
end

-- Wishing star -----------------------------------------------------------------------------------

local function grantWish(owner: Player, level: number): PickupResult
	local wish = pickWeighted(WISH.WISH_WEIGHTS)
	if wish == "Time" then
		local seconds = WISH.INCUBATOR_SECONDS[level]
		if services.IncubatorService.advanceAll(owner, seconds) > 0 then
			notify(owner, `🌠 Time Wish! Your incubators skipped {NumberFormat.duration(seconds)}.`, "rare")
			return { text = `⏩ -{NumberFormat.duration(seconds)}`, tone = "star" }
		end
		wish = "Rich" -- nothing incubating: grant a wish that always helps
	elseif wish == "Crystals" then
		local granted = grantCrystals(owner, WISH.CRYSTALS[level])
		if granted > 0 then
			notify(owner, `🌠 Crystal Wish! +{Crystals.format(granted)}`, "rare")
			return { text = `+{Crystals.format(granted)} 🌠`, tone = "crystal" }
		end
		wish = "Lucky"
	end

	local seconds = WISH.BOOST_SECONDS[level]
	local boostKey = if wish == "Lucky" then "LuckyHour" else "MoneyRush"
	services.CrystalService.grantBoost(owner, boostKey, seconds)
	local wishName = if wish == "Lucky" then "🍀 Lucky Wish" else "💰 Rich Wish"
	local effectText = if wish == "Lucky" then "better spin luck" else "2x money"
	notify(owner, `🌠 {wishName}! {effectText} for {NumberFormat.duration(seconds)}.`, "rare")
	return { text = wishName, tone = "star" }
end

local function dropWishingStar(player: Player, pet, level: number): boolean
	local drops = getDrops(player)
	local position = getRandomPenPosition(player)
	if not drops or not position or not canDropPickup(drops) then
		return false
	end
	fireEffect({ kind = "StarFall", ownerUserId = player.UserId, uid = pet.uid, position = position, seconds = WISH.FALL_SECONDS })
	notify(player, `🌠 A wishing star is falling into your pen! Catch it!`, "info")
	-- The prop appears when the star lands on clients.
	task.delay(WISH.FALL_SECONDS, function()
		if dropsByPlayer[player] ~= drops or not canDropPickup(drops) then
			return
		end
		local model, touchBox = TraitPropBuilder.buildStar(position, drops.folder)
		addPickup(player, drops, model, touchBox, position, "🌠 Wish!", Color3.fromRGB(255, 230, 110), function(owner)
			return grantWish(owner, level)
		end)
	end)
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

-- Stampede -------------------------------------------------------------------------------------

-- Different kinds of pets in the pen: every species counts once, every fusion is unique.
local function countPenKinds(data): number
	local kinds = {}
	local count = 0
	for _, pet in data.pets do
		if pet.isInPen then
			local key = if PetInfo.isFusion(pet) then "Fusion:" .. pet.uid else pet.petId
			if not kinds[key] then
				kinds[key] = true
				count += 1
			end
		end
	end
	return math.min(count, STAMPEDE.MAX_KINDS)
end

local function runStampede(player: Player, pet, level: number): boolean
	local data = services.DataService.get(player)
	if not data then
		return false
	end
	local kinds = countPenKinds(data)
	local paid = pay(player, getPetIncome(player, pet) * STAMPEDE.INCOME_SECONDS_PER_KIND[level] * kinds)
	local runners = {}
	for uid, other in data.pets do
		if other.isInPen and PetInfo.getCategoryId(other) == WILD_CATEGORY_ID then
			table.insert(runners, uid)
		end
	end
	if not table.find(runners, pet.uid) then
		table.insert(runners, pet.uid)
	end
	fireEffect({
		kind = "Stampede",
		ownerUserId = player.UserId,
		uid = pet.uid,
		runners = runners,
		amount = paid,
		kinds = kinds,
		seconds = STAMPEDE.RUN_SECONDS,
	})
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
	notify(owner, `🪅 {pinata.petName}'s piñata broke! +{NumberFormat.money(bonus)} bonus`, "success")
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
	notify(player, `🪅 {petName} turned into a piñata! Hit it - visitors can too!`, "info")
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
	Bottle = washUpBottle,
	Wish = dropWishingStar,
	Stork = deliverStork,
	Pinata = spawnPinata,
	Stampede = runStampede,
}

for _, trait in Traits.List do
	assert(ACTIVATORS[trait.id], `TraitService has no activator for trait {trait.id}`)
end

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
	for index = #drops.pickups, 1, -1 do
		local pickup = drops.pickups[index]
		if now >= pickup.expiresAt then
			removePickup(drops, pickup)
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
			if random:NextNumber() < TICK_SECONDS / entry.trait.intervalSeconds[entry.level] then
				ACTIVATORS[entry.trait.id](player, pet, entry.level)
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
			if ACTIVATORS[entry.trait.id](player, pet, entry.level) then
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
