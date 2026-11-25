--[[
	Pet abilities in the pen (zoo only): category traits of fused pets and the powers of
	weather mutations. Tuning and the rules live in Config/Traits.

	Every second, each pen pet rolls once per trait it has (chance = 1 / interval for its
	level) and once per timed mutation it carries (Traits.MUTATIONS, more often while the
	mutation's own event runs):
	  Digger   - drops a fossil in the pen (money)
	  Bottle   - washes up a bottle in the pen (money, crystals or a random DNA)
	  Wish     - a wishing star falls into the pen (a random wish)
	  Stork    - cuts time off one incubating DNA
	  Pinata   - hangs a piñata in the pen that anyone can hit (owner + visitors earn)
	  Stampede - the Wild pets run and pay for every different kind of pet in the pen
	  Electrified - lightning pays seconds of the pet's income on the spot
	  Astral      - drops stardust (crystals)
	  Molten      - drips lava that cools into a gold nugget (money)
	  Shadow      - a shadow copy of another pen pet earns that pet's income for a while
	Frozen pets fill an ice block in the pen with money (Traits.FROZEN) until the owner
	smashes it.

	Fossils, bottles, stars, stardust, nuggets and ice blocks are "pickups": they sit in
	the pen until the owner walks into them or they expire. Pickups and piñatas live in a
	"TraitDrops" folder of the owner's plot and are removed when the owner leaves. Visual
	effects (bolts, stork flights, falling stars, shadows, popups) are drawn by every
	client from the "TraitEffect" event (TraitEffectsController).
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
local DROPS_FOLDER_NAME = "TraitDrops"
local PINATA_PROMPT_NAME = "PinataPrompt"
local MAX_PINATAS_PER_PLOT = 2
local FROZEN_ID = "Frozen"
local WILD_CATEGORY_ID = "Wild"
local CRYSTAL_SOURCE = "petAbility"
local GOLD_TEXT = Color3.fromRGB(255, 215, 70)
local ICE_TEXT = Color3.fromRGB(190, 235, 255)

local DIGGER = Traits.DIGGER
local BOTTLE = Traits.BOTTLE
local WISH = Traits.WISH
local STORK = Traits.STORK
local PINATA = Traits.PINATA
local STAMPEDE = Traits.STAMPEDE
local PICKUP = Traits.PICKUP
local MUTATIONS = Traits.MUTATIONS
local FROZEN = Traits.FROZEN

-- What a pickup gave, for the popup on the owner's screen.
type PickupResult = { text: string, tone: string }

type Pickup = {
	model: Model,
	position: Vector3,
	expiresAt: number,
	isCollected: boolean,
	-- Ice blocks don't take room from the other pickups.
	countsTowardCap: boolean,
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

-- One per Frozen pen pet: its current ice block (or the time the next one freezes).
type FrozenBank = {
	pickup: Pickup?,
	label: TextLabel?,
	startedAt: number,
	refreezeAt: number,
}

type PlotDrops = {
	folder: Folder,
	pickups: { Pickup },
	pinatas: { Pinata },
	frozenBanks: { [string]: FrozenBank },
	-- Shadow pets whose clone is still out (one clone per pet at a time).
	activeShadows: { [string]: boolean },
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

local function grantCrystals(player: Player, amount: number): number
	return services.CrystalService.grantCapped(player, amount, CRYSTAL_SOURCE)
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
	local drops: PlotDrops = { folder = folder :: Folder, pickups = {}, pinatas = {}, frozenBanks = {}, activeShadows = {} }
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

-- Pickups (fossils, bottles, stars, stardust, nuggets, ice blocks) -------------------------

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
	if not drops then
		return false
	end
	local count = 0
	for _, pickup in drops.pickups do
		if pickup.countsTowardCap then
			count += 1
		end
	end
	return count < PICKUP.MAX_PER_PLOT
end

type PickupOptions = {
	labelText: string?,
	labelColor: Color3?,
	lifetime: number?,
	countsTowardCap: boolean?,
}

-- Places a built pickup prop, with an optional billboard, and wires its touch box.
local function addPickup(owner: Player, drops: PlotDrops, model: Model, touchBox: BasePart, position: Vector3, options: PickupOptions, collect: (Player) -> PickupResult): (Pickup, TextLabel?)
	local label: TextLabel? = nil
	if options.labelText then
		label = WorldParts.billboardLabel(model.PrimaryPart :: BasePart, {
			text = options.labelText,
			size = UDim2.fromScale(5, 1.3),
			offset = Vector3.new(0, 2.2, 0),
			textColor = options.labelColor or Color3.new(1, 1, 1),
			maxDistance = 70,
		})
	end
	local pickup: Pickup = {
		model = model,
		position = position,
		expiresAt = os.clock() + (options.lifetime or PICKUP.LIFETIME_SECONDS),
		isCollected = false,
		countsTowardCap = options.countsTowardCap ~= false,
		collect = collect,
	}
	table.insert(drops.pickups, pickup)
	touchBox.Touched:Connect(function(hit)
		local character = hit:FindFirstAncestorOfClass("Model")
		if character and Players:GetPlayerFromCharacter(character) == owner then
			collectPickup(owner, pickup)
		end
	end)
	return pickup, label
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
	local icon = if isGolden then "🌟" else "🦴"
	addPickup(player, drops, model, touchBox, position, {
		labelText = `{icon} {NumberFormat.money(amount)}`,
		labelColor = if isGolden then GOLD_TEXT else nil,
	}, function(owner)
		local paid = pay(owner, amount)
		if isGolden then
			Remotes.getEvent("Announcement"):FireAllClients({
				kind = "trait",
				message = `🌟 {owner.DisplayName}'s {petName} dug up a GOLDEN FOSSIL worth {NumberFormat.money(paid)}!`,
			})
		end
		return { text = `+{NumberFormat.money(paid)} {icon}`, tone = if isGolden then "gold" else "money" }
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
	addPickup(player, drops, model, touchBox, position, { labelText = "🍾 ?", labelColor = Color3.fromRGB(150, 220, 255) }, function(owner)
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
		addPickup(player, drops, model, touchBox, position, { labelText = "🌠 Wish!", labelColor = Color3.fromRGB(255, 230, 110) }, function(owner)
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

local function strikeLightning(player: Player, pet, config): boolean
	local amount = pay(player, getPetIncome(player, pet) * config.INCOME_SECONDS)
	fireEffect({ kind = "Lightning", ownerUserId = player.UserId, uid = pet.uid, amount = amount })
	return true
end

-- Astral: stardust ---------------------------------------------------------------------------------

local function dropStardust(player: Player, pet, config): boolean
	local drops = getDrops(player)
	local position = getRandomPenPosition(player)
	if not drops or not position or not canDropPickup(drops) then
		return false
	end
	local fallbackAmount = getPetIncome(player, pet) * config.FALLBACK_INCOME_SECONDS
	local model, touchBox = TraitPropBuilder.buildStardust(position, drops.folder)
	addPickup(player, drops, model, touchBox, position, { labelText = "✨ Stardust", labelColor = Color3.fromRGB(190, 180, 255) }, function(owner)
		local granted = grantCrystals(owner, config.CRYSTALS)
		if granted > 0 then
			return { text = `+{Crystals.format(granted)} ✨`, tone = "crystal" }
		end
		return { text = `+{NumberFormat.money(pay(owner, fallbackAmount))} ✨`, tone = "money" }
	end)
	fireEffect({ kind = "Stardust", ownerUserId = player.UserId, uid = pet.uid, position = position })
	return true
end

-- Molten: lava that cools into gold ----------------------------------------------------------------

local function dripLava(player: Player, pet, config): boolean
	local drops = getDrops(player)
	local position = getRandomPenPosition(player)
	if not drops or not position or not canDropPickup(drops) then
		return false
	end
	local amount = getPetIncome(player, pet) * config.INCOME_SECONDS
	local puddle = TraitPropBuilder.buildLavaPuddle(position, drops.folder)
	fireEffect({ kind = "Lava", ownerUserId = player.UserId, uid = pet.uid, position = position })
	task.delay(config.COOL_SECONDS, function()
		puddle:Destroy()
		if dropsByPlayer[player] ~= drops or not canDropPickup(drops) then
			return
		end
		local model, touchBox = TraitPropBuilder.buildNugget(position, drops.folder)
		addPickup(player, drops, model, touchBox, position, { labelText = `🌋 {NumberFormat.money(amount)}`, labelColor = GOLD_TEXT }, function(owner)
			return { text = `+{NumberFormat.money(pay(owner, amount))} 🌋`, tone = "gold" }
		end)
		fireEffect({ kind = "LavaCooled", ownerUserId = player.UserId, position = position })
	end)
	return true
end

-- Shadow: a clone of another pen pet ------------------------------------------------------------------

local function summonShadow(player: Player, pet, config): boolean
	local data = services.DataService.get(player)
	local drops = getDrops(player)
	if not data or not drops or drops.activeShadows[pet.uid] then
		return false
	end
	local candidates = {}
	for uid, other in data.pets do
		if other.isInPen and uid ~= pet.uid then
			table.insert(candidates, uid)
		end
	end
	local targetUid = if #candidates > 0 then candidates[random:NextInteger(1, #candidates)] else pet.uid
	local targetName = PetInfo.getDisplayName(data.pets[targetUid])

	drops.activeShadows[pet.uid] = true
	fireEffect({ kind = "Shadow", ownerUserId = player.UserId, uid = pet.uid, targetUid = targetUid, seconds = config.SECONDS })
	notify(player, `🌑 {PetInfo.getDisplayName(pet)} summoned a shadow {targetName}!`, "info")
	task.delay(config.SECONDS, function()
		if dropsByPlayer[player] ~= drops then
			return
		end
		drops.activeShadows[pet.uid] = nil
		-- The copied pet may have been sold or traded meanwhile.
		local currentData = services.DataService.get(player)
		local target = currentData and currentData.pets[targetUid]
		if not target then
			return
		end
		local amount = pay(player, getPetIncome(player, target) * config.SECONDS)
		fireEffect({ kind = "ShadowPaid", ownerUserId = player.UserId, uid = pet.uid, targetUid = targetUid, amount = amount })
	end)
	return true
end

-- Frozen: ice block piggy banks -------------------------------------------------------------------------

local function getBankedSeconds(bank: FrozenBank): number
	return math.clamp(os.clock() - bank.startedAt, 0, FROZEN.CAP_SECONDS)
end

local function getBankValue(player: Player, pet, bank: FrozenBank): number
	return getPetIncome(player, pet) * FROZEN.BANK_INCOME_SHARE * getBankedSeconds(bank)
end

local function updateBankLabel(player: Player, pet, bank: FrozenBank)
	if not bank.label then
		return
	end
	local isFull = getBankedSeconds(bank) >= FROZEN.CAP_SECONDS
	local fullText = if isFull then "\n<font color=\"#FFD246\">FULL! Smash it!</font>" else ""
	bank.label.Text = `🧊 {NumberFormat.money(getBankValue(player, pet, bank))}{fullText}`
end

local function freezeBlock(player: Player, drops: PlotDrops, pet, bank: FrozenBank): boolean
	local position = getRandomPenPosition(player)
	if not position then
		return false
	end
	bank.startedAt = os.clock()
	local model, touchBox = TraitPropBuilder.buildIceBlock(position, drops.folder)
	local pickup, label = addPickup(player, drops, model, touchBox, position, {
		labelText = "🧊",
		labelColor = ICE_TEXT,
		lifetime = math.huge,
		countsTowardCap = false,
	}, function(owner)
		local currentData = services.DataService.get(owner)
		local currentPet = currentData and currentData.pets[pet.uid]
		local amount = if currentPet then getBankValue(owner, currentPet, bank) else 0
		bank.pickup = nil
		bank.label = nil
		bank.refreezeAt = os.clock() + FROZEN.REFREEZE_SECONDS
		return { text = `+{NumberFormat.money(pay(owner, amount))} 🧊`, tone = "ice" }
	end)
	bank.pickup = pickup
	bank.label = label
	updateBankLabel(player, pet, bank)
	fireEffect({ kind = "Freeze", ownerUserId = player.UserId, uid = pet.uid, position = position })
	return true
end

-- Keeps one ice block per Frozen pen pet and refreshes their values.
local function updateFrozenBanks(player: Player, data, drops: PlotDrops)
	for uid, bank in drops.frozenBanks do
		local pet = data.pets[uid]
		if not pet or not pet.isInPen or not pet.modifiers[FROZEN_ID] then
			if bank.pickup then
				removePickup(drops, bank.pickup)
			end
			drops.frozenBanks[uid] = nil
		end
	end
	local now = os.clock()
	for uid, pet in data.pets do
		if not pet.isInPen or not pet.modifiers[FROZEN_ID] then
			continue
		end
		local bank = drops.frozenBanks[uid]
		if not bank then
			bank = { pickup = nil, label = nil, startedAt = now, refreezeAt = now }
			drops.frozenBanks[uid] = bank
		end
		if bank.pickup then
			updateBankLabel(player, pet, bank)
		elseif now >= bank.refreezeAt then
			freezeBlock(player, drops, pet, bank)
		end
	end
end

-- Admin: fills every Frozen pet's ice block to the top.
local function fillFrozenBanks(player: Player, data): number
	local drops = getDrops(player)
	if not drops then
		return 0
	end
	updateFrozenBanks(player, data, drops)
	local count = 0
	for uid, bank in drops.frozenBanks do
		bank.refreezeAt = 0
		if not bank.pickup then
			freezeBlock(player, drops, data.pets[uid], bank)
		end
		bank.startedAt = os.clock() - FROZEN.CAP_SECONDS
		updateBankLabel(player, data.pets[uid], bank)
		count += 1
	end
	return count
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

-- Timed mutation powers, by modifier id (config = Traits.MUTATIONS[id]).
local MUTATION_ACTIVATORS: { [string]: (Player, any, any) -> boolean } = {
	Electrified = strikeLightning,
	Astral = dropStardust,
	Molten = dripLava,
	Shadow = summonShadow,
}

for _, trait in Traits.List do
	assert(ACTIVATORS[trait.id], `TraitService has no activator for trait {trait.id}`)
end
for modifierId in MUTATIONS do
	assert(MUTATION_ACTIVATORS[modifierId] and Modifiers.ById[modifierId], `TraitService has no mutation power for {modifierId}`)
end

-- Average seconds between activations of a mutation power right now.
local function getMutationInterval(modifierId: string): number
	local config = MUTATIONS[modifierId]
	local isOwnEvent = services.EventService.getActiveEventId() == Modifiers.ById[modifierId].eventId
	return config.INTERVAL_SECONDS / (if isOwnEvent then config.EVENT_MULTIPLIER else 1)
end

local function expireDrops(drops: PlotDrops)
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
	local mutationChances = {}
	for modifierId in MUTATIONS do
		mutationChances[modifierId] = TICK_SECONDS / getMutationInterval(modifierId)
	end
	for _, pet in data.pets do
		if not pet.isInPen then
			continue
		end
		for _, entry in PetInfo.getTraits(pet) do
			if random:NextNumber() < TICK_SECONDS / entry.trait.intervalSeconds[entry.level] then
				ACTIVATORS[entry.trait.id](player, pet, entry.level)
			end
		end
		for modifierId, chance in mutationChances do
			if pet.modifiers[modifierId] and random:NextNumber() < chance then
				MUTATION_ACTIVATORS[modifierId](player, pet, MUTATIONS[modifierId])
			end
		end
	end
	local drops = dropsByPlayer[player]
	if drops then
		updateFrozenBanks(player, data, drops)
		expireDrops(drops)
	else
		-- Creates the drops folder once a Frozen pet needs an ice block.
		for _, pet in data.pets do
			if pet.isInPen and pet.modifiers[FROZEN_ID] then
				local newDrops = getDrops(player)
				if newDrops then
					updateFrozenBanks(player, data, newDrops)
				end
				break
			end
		end
	end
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

-- Admin tool: every ability and mutation power of the player's pen pets fires once now,
-- and Frozen ice blocks are filled to the top.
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
		for modifierId, activate in MUTATION_ACTIVATORS do
			if pet.modifiers[modifierId] and activate(player, pet, MUTATIONS[modifierId]) then
				activatedCount += 1
			end
		end
	end
	return activatedCount + fillFrozenBanks(player, data)
end

return TraitService
