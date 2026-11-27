--[[
	PetAbilities: the category traits of fused pets (Config/Traits), one function each.

	  Digger   - digs a fossil up in the pen (money; sometimes a golden one)
	  Bottle   - washes up a bottle in the pen (money, crystals or a random DNA)
	  Wish     - a wishing star falls into the pen (a random wish)
	  Stork    - cuts time off one incubating DNA
	  Stampede - the Wild pets run and pay for every different kind of pet in the pen

	The piñata ability lives in Pinatas. Each function returns true when the ability
	actually did something (the admin "trigger traits" tool counts them).
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Crystals = require(Shared.Config.Crystals)
local NumberFormat = require(Shared.Util.NumberFormat)
local PetInfo = require(Shared.PetInfo)
local Traits = require(Shared.Config.Traits)

local TraitPropBuilder = require(script.Parent.Parent.Parent.World.TraitPropBuilder)
local PlotDrops = require(script.Parent.PlotDrops)
local TraitContext = require(script.Parent.TraitContext)

type PickupResult = PlotDrops.PickupResult

local DIGGER = Traits.DIGGER
local BOTTLE = Traits.BOTTLE
local WISH = Traits.WISH
local STORK = Traits.STORK
local STAMPEDE = Traits.STAMPEDE

local WILD_CATEGORY_ID = "Wild"
local GOLD_TEXT_COLOR = Color3.fromRGB(255, 215, 70)
local BOTTLE_TEXT_COLOR = Color3.fromRGB(150, 220, 255)
local STAR_TEXT_COLOR = Color3.fromRGB(255, 230, 110)

local PetAbilities = {}

-- Digger ---------------------------------------------------------------------------------

function PetAbilities.digFossil(player: Player, pet, level: number): boolean
	local drops = PlotDrops.get(player)
	local position = TraitContext.getRandomPenPosition(player)
	if not drops or not position or not PlotDrops.hasRoomForPickup(drops) then
		return false
	end
	local isGolden = TraitContext.random:NextNumber() < DIGGER.GOLDEN_CHANCE[level]
	local incomeSeconds = if isGolden then DIGGER.GOLDEN_INCOME_SECONDS else DIGGER.FOSSIL_INCOME_SECONDS
	local amount = math.floor(TraitContext.getPetIncome(player, pet) * incomeSeconds)
	if amount < 1 then
		return false
	end

	local petName = PetInfo.getDisplayName(pet)
	local icon = if isGolden then "🌟" else "🦴"
	local model, touchBox = TraitPropBuilder.buildFossil(position, isGolden, drops.folder)
	PlotDrops.addPickup(player, drops, model, touchBox, position, {
		labelText = `{icon} {NumberFormat.money(amount)}`,
		labelColor = if isGolden then GOLD_TEXT_COLOR else nil,
	}, function(owner)
		local paid = TraitContext.pay(owner, amount)
		if isGolden then
			TraitContext.announce(`🌟 {owner.DisplayName}'s {petName} dug up a GOLDEN FOSSIL worth {NumberFormat.money(paid)}!`)
		end
		return { text = `+{NumberFormat.money(paid)} {icon}`, tone = if isGolden then "gold" else "money" }
	end)

	TraitContext.fireEffect({ kind = "Fossil", ownerUserId = player.UserId, uid = pet.uid, position = position, isGolden = isGolden })
	if isGolden then
		TraitContext.notify(player, `🌟 {petName} dug up a GOLDEN FOSSIL! Grab it in your pen!`, "rare")
	end
	return true
end

-- Bottle ---------------------------------------------------------------------------------

local function openBottle(owner: Player, level: number, moneyAmount: number): PickupResult
	local content = TraitContext.pickWeighted(BOTTLE.CONTENT_WEIGHTS)
	if content == "Crystals" then
		local granted = TraitContext.grantCrystals(owner, BOTTLE.CRYSTALS[level])
		if granted > 0 then
			return { text = `+{Crystals.format(granted)} 🍾`, tone = "crystal" }
		end
	elseif content == "Dna" then
		-- DnaService shows its own "You got ... DNA" toast.
		TraitContext.services.DnaService.grantRandomDna(owner, BOTTLE.DNA_MIN_RARITY[level], "bottle")
		return { text = "🧬 DNA! 🍾", tone = "ocean" }
	end
	-- Money, or crystals once today's cap is reached.
	return { text = `+{NumberFormat.money(TraitContext.pay(owner, moneyAmount))} 🍾`, tone = "money" }
end

function PetAbilities.washUpBottle(player: Player, pet, level: number): boolean
	local drops = PlotDrops.get(player)
	local position = TraitContext.getRandomPenPosition(player)
	if not drops or not position or not PlotDrops.hasRoomForPickup(drops) then
		return false
	end
	local moneyAmount = TraitContext.getPetIncome(player, pet) * BOTTLE.MONEY_INCOME_SECONDS
	local model, touchBox = TraitPropBuilder.buildBottle(position, drops.folder)
	PlotDrops.addPickup(player, drops, model, touchBox, position, {
		labelText = "🍾 ?",
		labelColor = BOTTLE_TEXT_COLOR,
	}, function(owner)
		return openBottle(owner, level, moneyAmount)
	end)
	TraitContext.fireEffect({ kind = "Bottle", ownerUserId = player.UserId, uid = pet.uid, position = position })
	TraitContext.notify(player, `🍾 {PetInfo.getDisplayName(pet)} found a bottle! Open it in your pen.`, "info")
	return true
end

-- Wishing star -----------------------------------------------------------------------------

-- Time and Crystal wishes can fall flat (nothing incubating, crystal cap reached):
-- then the star grants a boost wish instead, so a wish is never wasted.
local function grantBoostWish(owner: Player, wish: string, level: number): PickupResult
	local seconds = WISH.BOOST_SECONDS[level]
	local isLucky = wish == "Lucky"
	TraitContext.services.CrystalService.grantBoost(owner, if isLucky then "LuckyHour" else "MoneyRush", seconds)
	local wishName = if isLucky then "🍀 Lucky Wish" else "💰 Rich Wish"
	local effectText = if isLucky then "better spin luck" else "2x money"
	TraitContext.notify(owner, `🌠 {wishName}! {effectText} for {NumberFormat.duration(seconds)}.`, "rare")
	return { text = wishName, tone = "star" }
end

local function grantWish(owner: Player, level: number): PickupResult
	local wish = TraitContext.pickWeighted(WISH.WISH_WEIGHTS)
	if wish == "Time" then
		local seconds = WISH.INCUBATOR_SECONDS[level]
		if TraitContext.services.IncubatorService.advanceAll(owner, seconds) > 0 then
			TraitContext.notify(owner, `🌠 Time Wish! Your incubators skipped {NumberFormat.duration(seconds)}.`, "rare")
			return { text = `⏩ -{NumberFormat.duration(seconds)}`, tone = "star" }
		end
		return grantBoostWish(owner, "Rich", level)
	elseif wish == "Crystals" then
		local granted = TraitContext.grantCrystals(owner, WISH.CRYSTALS[level])
		if granted > 0 then
			TraitContext.notify(owner, `🌠 Crystal Wish! +{Crystals.format(granted)}`, "rare")
			return { text = `+{Crystals.format(granted)} 🌠`, tone = "crystal" }
		end
		return grantBoostWish(owner, "Lucky", level)
	end
	return grantBoostWish(owner, wish, level)
end

function PetAbilities.dropWishingStar(player: Player, pet, level: number): boolean
	local drops = PlotDrops.get(player)
	local position = TraitContext.getRandomPenPosition(player)
	if not drops or not position or not PlotDrops.hasRoomForPickup(drops) then
		return false
	end
	TraitContext.fireEffect({
		kind = "StarFall",
		ownerUserId = player.UserId,
		uid = pet.uid,
		position = position,
		seconds = WISH.FALL_SECONDS,
	})
	TraitContext.notify(player, `🌠 A wishing star is falling into your pen! Catch it!`, "info")

	-- The prop appears when the star lands on clients.
	task.delay(WISH.FALL_SECONDS, function()
		if not PlotDrops.isStillCurrent(player, drops) or not PlotDrops.hasRoomForPickup(drops) then
			return
		end
		local model, touchBox = TraitPropBuilder.buildStar(position, drops.folder)
		PlotDrops.addPickup(player, drops, model, touchBox, position, {
			labelText = "🌠 Wish!",
			labelColor = STAR_TEXT_COLOR,
		}, function(owner)
			return grantWish(owner, level)
		end)
	end)
	return true
end

-- Stork ------------------------------------------------------------------------------------

function PetAbilities.deliverStork(player: Player, pet, level: number): boolean
	local seconds = STORK.SECONDS_CUT[level]
	local incubatorNumber, capsulePosition = TraitContext.services.IncubatorService.cutRandomIncubator(player, seconds)
	if not incubatorNumber then
		return false
	end
	TraitContext.fireEffect({
		kind = "Stork",
		ownerUserId = player.UserId,
		uid = pet.uid,
		target = capsulePosition,
		seconds = seconds,
	})
	return true
end

-- Stampede ---------------------------------------------------------------------------------

-- Different kinds of pets in the pen: every species counts once, every fusion is unique.
local function countPenKinds(data): number
	local seenKinds = {}
	local count = 0
	for _, pet in data.pets do
		if pet.isInPen then
			local kind = if PetInfo.isFusion(pet) then "Fusion:" .. pet.uid else pet.petId
			if not seenKinds[kind] then
				seenKinds[kind] = true
				count += 1
			end
		end
	end
	return math.min(count, STAMPEDE.MAX_KINDS)
end

-- Every Wild pet in the pen runs along with the pet that started the stampede.
local function getRunnerUids(data, leader): { string }
	local runners = {}
	for uid, pet in data.pets do
		if pet.isInPen and PetInfo.getCategoryId(pet) == WILD_CATEGORY_ID then
			table.insert(runners, uid)
		end
	end
	if not table.find(runners, leader.uid) then
		table.insert(runners, leader.uid)
	end
	return runners
end

function PetAbilities.runStampede(player: Player, pet, level: number): boolean
	local data = TraitContext.services.DataService.get(player)
	if not data then
		return false
	end
	local kinds = countPenKinds(data)
	local incomeSeconds = STAMPEDE.INCOME_SECONDS_PER_KIND[level] * kinds
	local paid = TraitContext.pay(player, TraitContext.getPetIncome(player, pet) * incomeSeconds)
	TraitContext.fireEffect({
		kind = "Stampede",
		ownerUserId = player.UserId,
		uid = pet.uid,
		runners = getRunnerUids(data, pet),
		amount = paid,
		kinds = kinds,
		seconds = STAMPEDE.RUN_SECONDS,
	})
	return true
end

return PetAbilities
