--[[
	ShopValues: prices and what offers are worth to this player.

	Every number the shop shows comes from here and is computed from real prices, so the
	tags stay honest: "+X% MORE" compares value per Robux with the smallest pack, "SAVE X%"
	compares with buying the parts separately, and "covers it!" really covers the shortfall.
]]

local MarketplaceService = game:GetService("MarketplaceService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Crystals = require(Shared.Config.Crystals)
local NumberFormat = require(Shared.Util.NumberFormat)
local Products = require(Shared.Config.Products)

local StateController = require(script.Parent.Parent.Parent.Controllers.StateController)
local ShopSession = require(script.Parent.ShopSession)

-- The speed-up used to put crystal amounts in perspective ("= N instant hatches").
local VALUE_REFERENCE_SECONDS = 3600

local ShopValues = {}

-- Real Robux prices from the Creator Dashboard, fetched once per id.
local fetchedPrices: { [number]: number } = {}
local requestedPrices: { [number]: boolean } = {}

-- Robux prices --------------------------------------------------------------------------------

--[[
	The price set on the Creator Dashboard is the one Roblox charges, so show that.
	Until it arrives (or if the lookup fails) the config price is shown.
]]
local function getRobuxPrice(item: { id: number, robuxPrice: number }, infoType: Enum.InfoType): number
	local id = item.id
	if id == 0 then
		return item.robuxPrice
	end
	if fetchedPrices[id] then
		return fetchedPrices[id]
	end
	if not requestedPrices[id] then
		requestedPrices[id] = true
		task.spawn(function()
			local isOk, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, id, infoType)
			if isOk and info and type(info.PriceInRobux) == "number" then
				fetchedPrices[id] = info.PriceInRobux
				ShopSession.render()
			end
		end)
	end
	return item.robuxPrice
end

function ShopValues.productPrice(product: Products.DeveloperProduct): number
	return getRobuxPrice(product, Enum.InfoType.Product)
end

function ShopValues.passPrice(gamePass: Products.GamePass): number
	return getRobuxPrice(gamePass, Enum.InfoType.GamePass)
end

-- "R$ 29", or "SOON" while the product does not exist yet (id 0).
function ShopValues.robuxText(item: { id: number }, price: number): string
	return if item.id == 0 then "SOON" else `R$ {price}`
end

function ShopValues.productPriceText(product: Products.DeveloperProduct): string
	return ShopValues.robuxText(product, ShopValues.productPrice(product))
end

-- What this player may buy -------------------------------------------------------------------

-- Paid random items (crates, luck) are hidden where PolicyService restricts them.
function ShopValues.isRestricted(state): boolean
	-- Until the server answers, assume restricted (hiding is always allowed).
	return not state.shop or state.shop.isPaidRandomRestricted ~= false
end

local function hasPurchasedOnce(state, key: string): boolean
	return state.shop ~= nil and state.shop.purchasedOnce[key] == true
end

function ShopValues.isStarterPackAvailable(state): boolean
	return not ShopValues.isRestricted(state) and not hasPurchasedOnce(state, "StarterPack")
end

function ShopValues.isFirstBonusAvailable(state, product: Products.DeveloperProduct): boolean
	return state.shop ~= nil and not hasPurchasedOnce(state, `First:{product.key}`)
end

function ShopValues.getGiftSecondsLeft(state): number
	return (state.nextShopGiftAt or 0) - workspace:GetServerTimeNow()
end

-- Next fusion slot the player could buy, if any.
function ShopValues.getNextFusionSlot(state): (number?, Crystals.FusionSlot?)
	local unlocked = state.fusion and state.fusion.unlockedSlots or 1
	local nextIndex = unlocked + 1
	local slot = Crystals.FUSION_SLOTS[nextIndex]
	return if slot then nextIndex else nil, slot
end

-- Packs -----------------------------------------------------------------------------------------

function ShopValues.getProductsInCategory(category: string): { Products.DeveloperProduct }
	local products = {}
	for _, product in Products.DeveloperProducts do
		if product.category == category then
			table.insert(products, product)
		end
	end
	return products
end

function ShopValues.getCrystalPacks(): { Products.DeveloperProduct }
	return ShopValues.getProductsInCategory("Crystals")
end

-- Money a pack gives this player right now (same formula as the server).
function ShopValues.getMoneyPackAmount(product: Products.DeveloperProduct): number
	local income = StateController.getIncomePerSecond()
	return math.floor(math.max(product.minimumMoney or 0, income * (product.incomeMinutes or 0) * 60))
end

-- Crystals a pack gives this player (doubled the first time).
function ShopValues.getPackCrystals(state, product: Products.DeveloperProduct): number
	local amount = product.crystals or 0
	return if ShopValues.isFirstBonusAvailable(state, product) then amount * Crystals.FIRST_PURCHASE_MULTIPLIER else amount
end

--[[
	"+X% MORE" of every pack: its value per Robux against the pack with the lowest value.
	Returns { [productKey] = percent } and the key of the best value pack.
]]
local function getValueBonuses(
	products: { Products.DeveloperProduct },
	getAmount: (Products.DeveloperProduct) -> number
): ({ [string]: number }, string?)
	local valuePerRobux: { [string]: number } = {}
	local baseValue, bestKey, bestValue = math.huge, nil, 0
	for _, product in products do
		local value = getAmount(product) / ShopValues.productPrice(product)
		valuePerRobux[product.key] = value
		baseValue = math.min(baseValue, value)
		if value > bestValue then
			bestKey, bestValue = product.key, value
		end
	end
	local bonuses = {}
	for key, value in valuePerRobux do
		bonuses[key] = math.floor((value / baseValue - 1) * 100 + 0.5)
	end
	return bonuses, bestKey
end

function ShopValues.getCrystalPackValues(): ({ [string]: number }, string?)
	return getValueBonuses(ShopValues.getCrystalPacks(), function(product)
		return product.crystals or 0
	end)
end

function ShopValues.getMoneyPackValues(): ({ [string]: number }, string?)
	return getValueBonuses(ShopValues.getProductsInCategory("Money"), function(product)
		return product.incomeMinutes or 0
	end)
end

function ShopValues.getCheapestPack(): Products.DeveloperProduct?
	local cheapest = nil
	for _, product in ShopValues.getCrystalPacks() do
		if not cheapest or ShopValues.productPrice(product) < ShopValues.productPrice(cheapest) then
			cheapest = product
		end
	end
	return cheapest
end

-- The cheapest pack that covers `shortfall` crystals (or the biggest one).
function ShopValues.getCoveringPack(state, shortfall: number): Products.DeveloperProduct?
	local best: Products.DeveloperProduct? = nil
	local biggest: Products.DeveloperProduct? = nil
	for _, product in ShopValues.getCrystalPacks() do
		if not biggest or (product.crystals or 0) > (biggest.crystals or 0) then
			biggest = product
		end
		local isCheaper = not best or ShopValues.productPrice(product) < ShopValues.productPrice(best)
		if ShopValues.getPackCrystals(state, product) >= shortfall and isCheaper then
			best = product
		end
	end
	return best or biggest
end

-- The pack worth a spotlight: the one that unlocks the next fusion slot, else the best
-- value pack whose first-time bonus is still available.
function ShopValues.getSpotlightPack(state): Products.DeveloperProduct?
	local _, slot = ShopValues.getNextFusionSlot(state)
	local balance = StateController.getCrystals()
	if slot and slot.crystalPrice and balance < slot.crystalPrice then
		local pack = ShopValues.getCoveringPack(state, slot.crystalPrice - balance)
		if pack and ShopValues.isFirstBonusAvailable(state, pack) then
			return pack
		end
	end
	local _, bestKey = ShopValues.getCrystalPackValues()
	local best = bestKey and Products.DeveloperProductsByKey[bestKey]
	return if best and ShopValues.isFirstBonusAvailable(state, best) then best else nil
end

-- Personal value lines ------------------------------------------------------------------------

-- What a crystal pack means for this player, in game terms.
function ShopValues.describePackUse(state, amount: number): string
	local slotIndex, slot = ShopValues.getNextFusionSlot(state)
	local balance = StateController.getCrystals()
	if slotIndex and slot and slot.crystalPrice and balance < slot.crystalPrice and balance + amount >= slot.crystalPrice then
		return `Unlocks <b>Fusion Slot {slotIndex}</b>!`
	end
	local speedUps = math.floor(amount / Crystals.getIncubatorSpeedUpCost(VALUE_REFERENCE_SECONDS))
	return `= {speedUps} instant hatches`
end

-- "Your pets: $10/s -> $20/s"
function ShopValues.describeIncomeBoost(income: number, multiplier: number): string
	return `Your pets: <b>{NumberFormat.moneyPerSecond(income)}</b> -> <b>{NumberFormat.moneyPerSecond(income * multiplier)}</b>`
end

-- "Your luck: x1.00 -> x1.25"
function ShopValues.describeLuckBoost(state, luckBonus: number): string
	local luck = state.luckFactor or 1
	return `Your luck: <b>x{string.format("%.2f", luck)}</b> -> <b>x{string.format("%.2f", luck + luckBonus)}</b>`
end

return ShopValues
