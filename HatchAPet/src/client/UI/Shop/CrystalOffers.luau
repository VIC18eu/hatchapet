--[[
	CrystalOffers: the shop cards bought with crystals 💎.

	Deal of the Day (really changes every UTC day and really is cheaper), boosts, DNA and
	the fusion slots. Every crystal spend needs a second tap to confirm (ShopSession).
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Crystals = require(Shared.Config.Crystals)
local Products = require(Shared.Config.Products)

local Components = require(script.Parent.Parent.Components)
local OddsPanel = require(script.Parent.Parent.OddsPanel)
local StateController = require(script.Parent.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Parent.Theme)
local OfferCards = require(script.Parent.OfferCards)
local ShopSession = require(script.Parent.ShopSession)
local ShopValues = require(script.Parent.ShopValues)

local DEAL_CONFIRM_KEY = "Deal"

local CrystalOffers = {}

-- Paid random items (DNA) are hidden where PolicyService restricts them.
function CrystalOffers.isItemHidden(state, item: Crystals.ShopItem): boolean
	return item.isPaidRandom == true and ShopValues.isRestricted(state)
end

local function getItemLines(state, item: Crystals.ShopItem): { string }
	local lines = { item.description }
	if item.incomeMultiplier then
		local income = StateController.getIncomePerSecond()
		if income > 0 then
			table.insert(lines, ShopValues.describeIncomeBoost(income, item.incomeMultiplier))
		end
	elseif item.luckBonus then
		table.insert(lines, ShopValues.describeLuckBoost(state, item.luckBonus))
	end
	return lines
end

-- The odds of DNA and luck items.
local function getItemDetails(item: Crystals.ShopItem): OfferCards.SecondaryButton?
	if item.kind == "Dna" then
		return OfferCards.detailsButton(function()
			OddsPanel.showDnaOdds(item.displayName, item.minimumRarityOrder or 1)
		end)
	elseif item.luckBonus then
		return OfferCards.detailsButton(function()
			OddsPanel.showLuckBoost(item.displayName, item.luckBonus :: number)
		end)
	end
	return nil
end

local function getBoostEndsAt(state, item: Crystals.ShopItem): number
	local boosts = state.crystalShop and state.crystalShop.boosts
	return boosts and boosts[item.key] or 0
end

local function buyWithCrystals(confirmKey: string, price: number, remoteName: string, ...: any): () -> ()
	local arguments = table.pack(...)
	return function()
		ShopSession.crystalPurchase(confirmKey, price, function()
			ShopSession.invokeAndReport(remoteName, table.unpack(arguments, 1, arguments.n))
		end)
	end
end

-- Deal of the Day ------------------------------------------------------------------------------

-- "⏰ New deal in 3h 12m", in the free row under the card's text.
local function addDealTimer(card: Frame, lineCount: number): TextLabel
	local position, width = OfferCards.getWideRowBelowText(lineCount)
	return Components.label({
		Text = "",
		Size = width + UDim2.fromOffset(0, 24),
		Position = position,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.YELLOW,
		ZIndex = 3,
		Parent = card,
	})
end

function CrystalOffers.buildDailyDeal(parent: Instance, order: number, state)
	local deal = state.crystalShop and state.crystalShop.deal
	local item = deal and Crystals.ShopItemsByKey[deal.itemKey]
	if not deal or not item or CrystalOffers.isItemHidden(state, item) then
		return
	end
	local discountPercent = math.floor((1 - deal.price / item.crystalPrice) * 100 + 0.5)
	local lines = getItemLines(state, item)
	local buyDeal = buyWithCrystals(DEAL_CONFIRM_KEY, deal.price, "BuyDailyDeal")
	local card, button = OfferCards.build(parent, {
		layoutOrder = order,
		size = OfferCards.wideSize(),
		color = item.color,
		icon = item.icon,
		title = `DEAL OF THE DAY: {item.displayName}`,
		lines = lines,
		ribbon = if deal.isBought then { text = "✔ GOT IT", color = Theme.GREEN } else { text = "TODAY ONLY", color = Theme.RED },
		cornerTag = { text = `-{discountPercent}%`, color = Theme.YELLOW },
		priceText = if deal.isBought then "TOMORROW" else ShopSession.getCrystalButtonText(DEAL_CONFIRM_KEY, deal.price),
		priceColor = if deal.isBought then Theme.GREY else ShopSession.getCrystalButtonColor(DEAL_CONFIRM_KEY, deal.price),
		worthText = if deal.isBought then nil else `<s>{Crystals.format(item.crystalPrice)}</s>`,
		isHighlighted = not deal.isBought,
		onBuy = function()
			if not deal.isBought then
				buyDeal()
			end
		end,
		secondary = getItemDetails(item),
	})
	local timerLabel = addDealTimer(card, #lines)
	ShopSession.addCountdown(deal.endsAt, function(left)
		timerLabel.Text = `⏰ New deal in {ShopSession.formatDuration(left)}`
		if deal.isBought then
			Components.setButtonText(button, ShopSession.formatDuration(left))
		end
	end)
end

-- Boosts and DNA -------------------------------------------------------------------------------

local function getItemRibbon(item: Crystals.ShopItem, isActive: boolean): OfferCards.Tag?
	if isActive then
		return { text = "ACTIVE", color = Theme.GREEN }
	elseif item.kind == "Boost" then
		return { text = `{(item.durationSeconds or 0) // 60} MIN`, color = Theme.OUTLINE }
	end
	return nil
end

-- "⏳ 12m left (buy = +30 min)" on a boost that is running.
local function addBoostTimer(card: Frame, item: Crystals.ShopItem, endsAt: number)
	local timerLabel = Components.label({
		Text = "",
		Size = UDim2.new(1, -20, 0, 22),
		Position = UDim2.new(0.5, 0, 1, -112),
		AnchorPoint = Vector2.new(0.5, 0),
		TextColor3 = Theme.YELLOW,
		ZIndex = 4,
		Parent = card,
	})
	ShopSession.addCountdown(endsAt, function(left)
		timerLabel.Text = `⏳ {ShopSession.formatDuration(left)} left (buy = +{(item.durationSeconds or 0) // 60} min)`
	end)
end

function CrystalOffers.buildShopItemCard(parent: Instance, state, item: Crystals.ShopItem, order: number)
	local endsAt = getBoostEndsAt(state, item)
	local isActive = item.kind == "Boost" and endsAt > workspace:GetServerTimeNow()
	local card = OfferCards.build(parent, {
		layoutOrder = order,
		size = OfferCards.gridCardSize(),
		color = item.color,
		icon = item.icon,
		title = item.displayName,
		lines = { getItemLines(state, item)[1] },
		ribbon = getItemRibbon(item, isActive),
		priceText = ShopSession.getCrystalButtonText(item.key, item.crystalPrice),
		priceColor = ShopSession.getCrystalButtonColor(item.key, item.crystalPrice),
		onBuy = buyWithCrystals(item.key, item.crystalPrice, "BuyCrystalItem", item.key),
		secondary = getItemDetails(item),
	})
	if isActive then
		addBoostTimer(card, item, endsAt)
	end
end

-- Fusion slots ----------------------------------------------------------------------------------

local function buildMaxedFusionSlots(parent: Instance, order: number)
	OfferCards.build(parent, {
		layoutOrder = order,
		size = OfferCards.gridCardSize(),
		color = Theme.FUSION,
		icon = "🧪",
		title = "Fusion Slots",
		lines = { "All 3 slots unlocked!", "3 fusions at once." },
		ribbon = { text = "✔ MAXED", color = Theme.GREEN },
		priceText = "MAXED",
		priceColor = Theme.GREY,
	})
end

-- The next fusion slot: crystals, or Robux as the second button.
function CrystalOffers.buildFusionSlotCard(parent: Instance, state, order: number)
	local slotIndex, slot = ShopValues.getNextFusionSlot(state)
	if not slotIndex or not slot then
		buildMaxedFusionSlots(parent, order)
		return
	end
	local product = slot.productKey and Products.DeveloperProductsByKey[slot.productKey]
	local price = slot.crystalPrice or 0
	local confirmKey = `FusionSlot{slotIndex}`
	OfferCards.build(parent, {
		layoutOrder = order,
		size = OfferCards.gridCardSize(),
		color = slot.color,
		icon = "🧪",
		title = `Fusion Slot {slotIndex}`,
		lines = { `Run <b>{slotIndex} fusions</b> at once, forever!` },
		ribbon = { text = "FOREVER", color = Theme.PURPLE },
		priceText = ShopSession.getCrystalButtonText(confirmKey, price),
		priceColor = ShopSession.getCrystalButtonColor(confirmKey, price),
		onBuy = buyWithCrystals(confirmKey, price, "UnlockFusionSlot", slotIndex),
		secondary = if product then {
			text = `or {ShopValues.productPriceText(product)}`,
			color = Theme.GREEN,
			onClick = function()
				ShopSession.promptPurchase(product.key)
			end,
		} else nil,
	})
end

return CrystalOffers
