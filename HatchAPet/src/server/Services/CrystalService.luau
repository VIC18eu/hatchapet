--[[
	Crystals 💎 (premium currency): the wallet, and everything bought with crystals that
	is not a speed-up or a fusion slot (those live in IncubatorService / FusionService).

	  - Wallet: data.crystals, published as the "Crystals" player attribute.
	  - Crystal shop: timed boosts (Money Rush, Lucky Hour) and DNA, at Config prices.
	  - Deal of the Day: one shop item per UTC day at a real discount, once per player.
	  - Crystal packs (Robux): granted from MonetizationService; the first purchase of each
	    pack is doubled (data.purchasedOnce["First:<key>"]).
	  - Crystal Mine (Robux): instant crystals + one claim per UTC day for MINE_DAYS days.

	Paid random items (DNA) and probability boosts (Lucky Hour) bought with crystals follow
	the same rules as Robux crates: odds are shown in the shop and they are refused where
	PolicyService restricts paid random items.

	Runs in both places so the wallet shows everywhere; only the zoo sells anything.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Crystals = require(Shared.Config.Crystals)
local Products = require(Shared.Config.Products)
local Remotes = require(Shared.Remotes)
local Signal = require(Shared.Util.Signal)
local Traits = require(Shared.Config.Traits)
local Worlds = require(Shared.Config.Worlds)

local CrystalService = {
	-- (player, amount, reason) after crystals are spent.
	spent = Signal.new(),
}

local services

local function getData(player: Player)
	return services.DataService.get(player)
end

local function syncAttribute(player: Player, data)
	player:SetAttribute("Crystals", data.crystals)
end

local function getToday(): number
	return Crystals.getUtcDay(os.time())
end

local function isRestrictedFor(player: Player, item: Crystals.ShopItem): boolean
	return item.isPaidRandom == true and services.MonetizationService.isPaidRandomRestricted(player)
end

local function fail(player: Player, message: string): (boolean, string)
	services.StateService.notify(player, message, "error")
	return false, message
end

-- Wallet -------------------------------------------------------------------------------

function CrystalService.get(player: Player): number
	local data = getData(player)
	return if data then data.crystals else 0
end

-- Gives crystals (rewards, purchases). They count as earned for stats/achievements.
function CrystalService.add(player: Player, amount: number, _source: string)
	local data = getData(player)
	if not data or amount <= 0 then
		return
	end
	local granted = math.floor(amount)
	data.crystals = math.min(Crystals.MAX_BALANCE, data.crystals + granted)
	data.stats.CrystalsEarned += granted
	syncAttribute(player, data)
	services.StateService.markDirty(player)
end

-- Spends crystals if the player has enough. Never yields.
function CrystalService.trySpend(player: Player, amount: number, reason: string): boolean
	local data = getData(player)
	if not data or amount < 0 or amount ~= math.floor(amount) or data.crystals < amount then
		return false
	end
	data.crystals -= amount
	data.stats.CrystalsSpent += amount
	syncAttribute(player, data)
	services.StateService.markDirty(player)
	CrystalService.spent:fire(player, amount, reason)
	return true
end

-- Admin tool: sets the balance to an exact amount.
function CrystalService.set(player: Player, amount: number)
	local data = getData(player)
	if not data or amount < 0 then
		return
	end
	data.crystals = math.min(Crystals.MAX_BALANCE, math.floor(amount))
	syncAttribute(player, data)
	services.StateService.markDirty(player)
end

-- "You need N more crystals" message used by every crystal purchase.
function CrystalService.notEnough(player: Player, price: number): (boolean, string)
	local missing = price - CrystalService.get(player)
	return fail(player, `You need {Crystals.format(missing)} more!`)
end

-- Boosts --------------------------------------------------------------------------------

local function getBoostSecondsLeft(data, key: string): number
	return math.max(0, (data.boosts[key] or 0) - os.time())
end

function CrystalService.getIncomeMultiplier(player: Player): number
	local data = getData(player)
	local multiplier = 1
	if not data then
		return multiplier
	end
	for _, item in Crystals.SHOP_ITEMS do
		if item.incomeMultiplier and getBoostSecondsLeft(data, item.key) > 0 then
			multiplier *= item.incomeMultiplier
		end
	end
	return multiplier
end

function CrystalService.getLuckBonus(player: Player): number
	local data = getData(player)
	local bonus = 0
	if not data then
		return bonus
	end
	for _, item in Crystals.SHOP_ITEMS do
		if item.luckBonus and getBoostSecondsLeft(data, item.key) > 0 then
			bonus += item.luckBonus
		end
	end
	return bonus
end

-- Checks whether `item` can be given right now (before any crystals are spent).
--[[
	Free boost time from a pet ability (Wishing Star): extends the crystal shop boost
	`boostKey` by `seconds`, never past Crystals.BOOST_MAX_SECONDS left.
]]
function CrystalService.grantBoost(player: Player, boostKey: string, seconds: number): boolean
	local data = getData(player)
	if not data or type(data.boosts[boostKey]) ~= "number" then
		return false
	end
	local startAt = math.max(os.time(), data.boosts[boostKey])
	data.boosts[boostKey] = math.min(startAt + seconds, os.time() + Crystals.BOOST_MAX_SECONDS)
	services.EconomyService.refresh(player)
	services.StateService.markDirty(player)
	return true
end

--[[
	Bonus crystals from pet abilities, mutations and world events: gives up to `amount`
	within today's Traits.DAILY_CRYSTAL_CAP (UTC day, `data.traitRewards`). Returns what
	was given, so callers can give something else once the cap is reached.
]]
function CrystalService.grantCapped(player: Player, amount: number, source: string): number
	local data = getData(player)
	if not data then
		return 0
	end
	local today = getToday()
	local rewards = data.traitRewards
	if rewards.day ~= today then
		rewards.day = today
		rewards.crystals = 0
	end
	local granted = math.max(0, math.min(math.floor(amount), Traits.DAILY_CRYSTAL_CAP - rewards.crystals))
	if granted > 0 then
		rewards.crystals += granted
		CrystalService.add(player, granted, source)
	end
	return granted
end

local function getGrantBlockReason(player: Player, data, item: Crystals.ShopItem): string?
	if Worlds.isTradeWorld() then
		return "The crystal shop is in your zoo!"
	end
	if isRestrictedFor(player, item) then
		return "Sorry, this item is unavailable in your region."
	end
	if item.kind == "Boost" then
		local secondsLeft = getBoostSecondsLeft(data, item.key)
		if secondsLeft + (item.durationSeconds or 0) > Crystals.BOOST_MAX_SECONDS then
			return `{item.displayName} is already stacked to the max!`
		end
	end
	return nil
end

local function grantItem(player: Player, data, item: Crystals.ShopItem)
	if item.kind == "Boost" then
		local startAt = math.max(os.time(), data.boosts[item.key] or 0)
		data.boosts[item.key] = startAt + (item.durationSeconds or 0)
		services.EconomyService.refresh(player)
		services.StateService.notify(player, `{item.icon} {item.displayName} active!`, "success")
	else
		services.DnaService.grantRandomDna(player, item.minimumRarityOrder or 1, "crystals")
	end
	services.StateService.markDirty(player)
end

local function buyItem(player: Player, item: Crystals.ShopItem, price: number, reason: string): (boolean, string?)
	local data = getData(player)
	if not data then
		return false
	end
	local blockReason = getGrantBlockReason(player, data, item)
	if blockReason then
		return fail(player, blockReason)
	end
	if not CrystalService.trySpend(player, price, reason) then
		return CrystalService.notEnough(player, price)
	end
	grantItem(player, data, item)
	return true
end

local function onBuyItem(player: Player, itemKey: unknown): (boolean, string?)
	local item = type(itemKey) == "string" and Crystals.ShopItemsByKey[itemKey]
	if not item then
		return false, "Unknown item"
	end
	return buyItem(player, item, item.crystalPrice, item.key)
end

-- Deal of the Day ------------------------------------------------------------------------

local function getDeal(player: Player)
	return Crystals.getDailyDeal(getToday(), services.MonetizationService.isPaidRandomRestricted(player))
end

local function onBuyDailyDeal(player: Player): (boolean, string?)
	local data = getData(player)
	if not data then
		return false
	end
	if data.dailyDeal.day == getToday() then
		return fail(player, "You already got today's deal! A new one comes tomorrow.")
	end
	local item, price = getDeal(player)
	local isOk, message = buyItem(player, item, price, "dailyDeal")
	if isOk then
		data.dailyDeal.day = getToday()
		services.StateService.markDirty(player)
	end
	return isOk, message
end

-- Crystal Mine ------------------------------------------------------------------------------

local function isMineActive(data): boolean
	return data.crystalMine.endsAt > os.time()
end

local function canClaimMine(data): boolean
	return isMineActive(data) and data.crystalMine.lastClaimDay ~= getToday()
end

local function onClaimMine(player: Player): (boolean, string?)
	local data = getData(player)
	if not data then
		return false
	end
	if not isMineActive(data) then
		return fail(player, "Your Crystal Mine isn't running.")
	end
	if not canClaimMine(data) then
		return fail(player, "Already claimed today - come back tomorrow!")
	end
	data.crystalMine.lastClaimDay = getToday()
	CrystalService.add(player, Crystals.MINE_DAILY_CRYSTALS, "mine")
	return true, `Crystal Mine: +{Crystals.format(Crystals.MINE_DAILY_CRYSTALS)}!`
end

-- Robux purchases (called from MonetizationService.processReceipt) -------------------------

-- Grants a crystal pack; the first purchase of each pack is multiplied.
function CrystalService.grantPack(player: Player, product: Products.DeveloperProduct): boolean
	local data = getData(player)
	if not data or not product.crystals then
		return false
	end
	local firstKey = `First:{product.key}`
	local amount = product.crystals
	if not data.purchasedOnce[firstKey] then
		data.purchasedOnce[firstKey] = true
		amount *= Crystals.FIRST_PURCHASE_MULTIPLIER
	end
	CrystalService.add(player, amount, "pack")
	services.StateService.notify(player, `+{Crystals.format(amount)}!`, "rare")
	return true
end

-- Starts (or extends) the Crystal Mine and pays its instant crystals.
function CrystalService.activateMine(player: Player): boolean
	local data = getData(player)
	if not data then
		return false
	end
	local now = os.time()
	local duration = Crystals.MINE_DAYS * Crystals.DAY_SECONDS
	data.crystalMine.endsAt = math.max(now, data.crystalMine.endsAt) + duration
	CrystalService.add(player, Crystals.MINE_INSTANT_CRYSTALS, "mine")
	return true
end

-- State ---------------------------------------------------------------------------------------

local function buildClientState(player: Player)
	local data = getData(player)
	local dealItem, dealPrice = getDeal(player)
	local today = getToday()
	return {
		boosts = data.boosts,
		deal = {
			itemKey = dealItem.key,
			price = dealPrice,
			isBought = data.dailyDeal.day == today,
			endsAt = (today + 1) * Crystals.DAY_SECONDS,
		},
		mine = {
			endsAt = data.crystalMine.endsAt,
			isActive = isMineActive(data),
			canClaim = canClaimMine(data),
			nextClaimAt = (today + 1) * Crystals.DAY_SECONDS,
		},
	}
end

function CrystalService.init(registry)
	services = registry
	if not Worlds.isTradeWorld() then
		Remotes.getFunction("BuyCrystalItem").OnServerInvoke = onBuyItem
		Remotes.getFunction("BuyDailyDeal").OnServerInvoke = onBuyDailyDeal
		Remotes.getFunction("ClaimCrystalMine").OnServerInvoke = onClaimMine
	end
	services.StateService.registerProvider("crystalShop", buildClientState)
end

function CrystalService.loadPlayer(player: Player)
	local data = getData(player)
	if data then
		syncAttribute(player, data)
	end
end

return CrystalService
