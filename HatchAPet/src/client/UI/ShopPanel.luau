--[[
	Shop: Robux offers (starter pack, crates, game passes, money packs), a free gift
	every few hours and the in-game money upgrades.

	Persuasion is kept honest (and within Roblox's rules on discounts and scarcity):
	  - every "+X% MORE" / "SAVE X%" / "BEST VALUE" tag is computed from real prices
	  - "ONLY ONCE" really is one purchase per player
	  - values are personalised ("your $/s -> doubled") instead of vague promises
	  - paid random items always show a DETAILS button with the exact odds, and are
	    hidden where PolicyService restricts them
	Attention comes from presentation: animated shine, bobbing icons, pulsing buy
	buttons on the best offers, and offers shown at the moment they are useful.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Config.Economy)
local NumberFormat = require(Shared.Util.NumberFormat)
local Products = require(Shared.Config.Products)
local Rarities = require(Shared.Config.Rarities)
local Remotes = require(Shared.Remotes)
local Rewards = require(Shared.Config.Rewards)

local Components = require(script.Parent.Components)
local Notifications = require(script.Parent.Notifications)
local OddsPanel = require(script.Parent.OddsPanel)
local PanelWidgets = require(script.Parent.PanelWidgets)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Theme)
local UIManager = require(script.Parent.UIManager)

local PANEL_NAME = "Shop"
local GRID_CARD_SIZE = Vector2.new(200, 280)
local TAB_BAR_HEIGHT = 54
-- Show the starter pack once per session, a little while after the tutorial.
local STARTER_POPUP_DELAY_SECONDS = 45

local SHINE_TWEEN = TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, -1, false, 2)
local BOB_TWEEN = TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
local PULSE_TWEEN = TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)

type Tag = { text: string, color: Color3 }

type OfferCard = {
	layoutOrder: number,
	size: UDim2,
	color: Color3,
	icon: string,
	title: string,
	lines: { string },
	ribbon: Tag?,
	cornerTag: Tag?,
	priceText: string,
	priceColor: Color3?,
	worthText: string?,
	isHighlighted: boolean?,
	onBuy: (() -> ())?,
	onDetails: (() -> ())?,
}

local ShopPanel = {}

local listView: ScrollingFrame
local gridView: ScrollingFrame
local activeTab = "Featured"
local selectTab: (string) -> ()
local hasShownStarterPopup = false
-- The free gift's countdown button, updated in place so the shop isn't rebuilt every second.
local giftButton: TextButton? = nil
-- Real Robux prices from the Creator Dashboard, fetched once per id.
local fetchedPrices: { [number]: number } = {}
local requestedPrices: { [number]: boolean } = {}
local render: () -> ()

-- Helpers -------------------------------------------------------------------------------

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
				render()
			end
		end)
	end
	return item.robuxPrice
end

local function productPrice(product: Products.DeveloperProduct): number
	return getRobuxPrice(product, Enum.InfoType.Product)
end

local function passPrice(gamePass: Products.GamePass): number
	return getRobuxPrice(gamePass, Enum.InfoType.GamePass)
end

local function robuxText(item: { id: number }, price: number): string
	return if item.id == 0 then "SOON" else `R$ {price}`
end

local function promptPurchase(key: string)
	Remotes.getEvent("PromptProduct"):FireServer(key)
end

local function invokeAndReport(remoteName: string)
	task.spawn(function()
		local isOk, message = Remotes.getFunction(remoteName):InvokeServer()
		if not isOk and message then
			Notifications.toast(message, "error")
		elseif isOk and message then
			Notifications.toast(message, "success")
		end
	end)
end

local function isRestricted(state): boolean
	-- Until the server answers, assume restricted (hiding is always allowed).
	return not state.shop or state.shop.isPaidRandomRestricted ~= false
end

local function isStarterPackAvailable(state): boolean
	local product = Products.DeveloperProductsByKey.StarterPack
	return not isRestricted(state) and not (state.shop and state.shop.purchasedOnce[product.key])
end

local function getGiftSecondsLeft(state): number
	return (state.nextShopGiftAt or 0) - workspace:GetServerTimeNow()
end

-- Money a pack gives this player right now (same formula as the server).
local function getMoneyPackAmount(product: Products.DeveloperProduct): number
	local income = StateController.getIncomePerSecond()
	return math.floor(math.max(product.minimumMoney or 0, income * (product.incomeMinutes or 0) * 60))
end

-- Card building ---------------------------------------------------------------------------

local function addTag(parent: GuiObject, tag: Tag, position: UDim2, anchor: Vector2, rotation: number)
	local frame = Components.create("Frame", {
		Size = UDim2.fromOffset(0, 30),
		AutomaticSize = Enum.AutomaticSize.X,
		Position = position,
		AnchorPoint = anchor,
		Rotation = rotation,
		BackgroundColor3 = tag.color,
		ZIndex = 6,
		Parent = parent,
	}, { Components.corner(10), Components.stroke(3), Components.padding(5) })
	Components.label({ Text = tag.text, Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, TextScaled = false, TextSize = 18, ZIndex = 7, Parent = frame })
end

local function addShine(card: Frame)
	local shine = Components.create("Frame", {
		Name = "Shine",
		Size = UDim2.new(0, 70, 2, 0),
		Position = UDim2.new(-0.3, 0, -0.5, 0),
		Rotation = 20,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.75,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = card,
	})
	TweenService:Create(shine, SHINE_TWEEN, { Position = UDim2.new(1.3, 0, -0.5, 0) }):Play()
end

local function pulse(guiObject: GuiObject)
	local scale = guiObject:FindFirstChild("PulseScale") or Components.create("UIScale", { Name = "PulseScale", Parent = guiObject })
	TweenService:Create(scale, PULSE_TWEEN, { Scale = 1.07 }):Play()
end

local function buildOfferCard(parent: Instance, options: OfferCard): (Frame, TextButton)
	local isWide = options.size.X.Scale > 0
	local card = Components.create("Frame", {
		Size = options.size,
		BackgroundColor3 = options.color,
		LayoutOrder = options.layoutOrder,
		ClipsDescendants = true,
		Parent = parent,
	}, {
		Components.corner(18),
		Components.stroke(4),
		Components.verticalGradient(Theme.lighten(options.color, 0.35), Theme.darken(options.color, 0.15)),
	})
	addShine(card)

	local iconSize = if isWide then 110 else 84
	local icon = Components.create("TextLabel", {
		Text = options.icon,
		BackgroundTransparency = 1,
		TextScaled = true,
		Size = UDim2.fromOffset(iconSize, iconSize),
		Position = if isWide then UDim2.new(0, 22, 0.5, 0) else UDim2.new(0.5, 0, 0, 34),
		AnchorPoint = if isWide then Vector2.new(0, 0.5) else Vector2.new(0.5, 0),
		ZIndex = 3,
		Parent = card,
	})
	TweenService:Create(icon, BOB_TWEEN, { Position = icon.Position - UDim2.fromOffset(0, 6) }):Play()

	local textLeft = if isWide then iconSize + 40 else 10
	local textWidth = if isWide then UDim2.new(0.62, -textLeft, 0, 0) else UDim2.new(1, -20, 0, 0)
	local titleTop = if isWide then 18 else 122
	Components.label({
		Text = options.title,
		Size = textWidth + UDim2.fromOffset(0, if isWide then 40 else 28),
		Position = UDim2.fromOffset(textLeft, titleTop),
		TextXAlignment = if isWide then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center,
		ZIndex = 3,
		Parent = card,
	})
	for index, line in options.lines do
		Components.label({
			Text = line,
			Size = textWidth + UDim2.fromOffset(0, if isWide then 26 else 22),
			Position = UDim2.fromOffset(textLeft, titleTop + (if isWide then 40 else 30) + (index - 1) * (if isWide then 28 else 24)),
			TextXAlignment = if isWide then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center,
			TextWrapped = true,
			ZIndex = 3,
			Parent = card,
		})
	end

	local buyButton = Components.button({
		text = options.priceText,
		color = options.priceColor or Theme.GREEN,
		size = if isWide then UDim2.fromOffset(190, 64) else UDim2.new(1, -24, 0, 50),
		position = if isWide then UDim2.new(1, -20, 0.5, if options.onDetails then -18 else 0) else UDim2.new(0.5, 0, 1, if options.onDetails then -48 else -12),
		anchorPoint = if isWide then Vector2.new(1, 0.5) else Vector2.new(0.5, 1),
		parent = card,
		onClick = options.onBuy,
	})
	buyButton.ZIndex = 4
	if options.isHighlighted then
		pulse(buyButton)
	end
	if options.worthText then
		-- Left of the buy button, so it never collides with the corner tag.
		Components.label({
			Text = options.worthText,
			Size = UDim2.fromOffset(130, 44),
			Position = if isWide
				then UDim2.new(1, -222, 0.5, if options.onDetails then -18 else 0)
				else UDim2.new(0.5, 0, 1, -106),
			AnchorPoint = if isWide then Vector2.new(1, 0.5) else Vector2.new(0.5, 0.5),
			TextXAlignment = if isWide then Enum.TextXAlignment.Right else Enum.TextXAlignment.Center,
			TextWrapped = true,
			ZIndex = 4,
			Parent = card,
		})
	end
	if options.onDetails then
		local detailsButton = Components.button({
			text = "📊 DETAILS",
			color = Theme.OUTLINE,
			size = if isWide then UDim2.fromOffset(190, 34) else UDim2.new(1, -24, 0, 30),
			position = if isWide then UDim2.new(1, -20, 0.5, 34) else UDim2.new(0.5, 0, 1, -12),
			anchorPoint = if isWide then Vector2.new(1, 0.5) else Vector2.new(0.5, 1),
			parent = card,
			onClick = options.onDetails,
		})
		detailsButton.ZIndex = 4
	end

	if options.ribbon then
		addTag(card, options.ribbon, UDim2.fromOffset(10, 8), Vector2.zero, -4)
	end
	if options.cornerTag then
		addTag(card, options.cornerTag, UDim2.new(1, -10, 0, 8), Vector2.new(1, 0), 4)
	end
	return card, buyButton
end

-- Offer builders ---------------------------------------------------------------------------

local function buildStarterPack(parent: Instance, order: number)
	local product = Products.DeveloperProductsByKey.StarterPack
	local price = productPrice(product)
	local worth = 0
	for _, partKey in product.bundleOf or {} do
		worth += productPrice(Products.DeveloperProductsByKey[partKey])
	end
	local savePercent = if worth > 0 then math.floor((1 - price / worth) * 100) else 0
	local minimumRarity = Rarities.List[product.minimumRarityOrder or 1]
	buildOfferCard(parent, {
		layoutOrder = order,
		size = UDim2.new(1, -10, 0, 190),
		color = product.color,
		icon = product.icon,
		title = "STARTER PACK",
		lines = {
			`🧬 1x <b>{minimumRarity.displayName} or better</b> DNA`,
			`💰 {product.incomeMinutes // 60} hours of your income: <b>{NumberFormat.money(getMoneyPackAmount(product))}</b>`,
			"Only once per player!",
		},
		ribbon = { text = "ONLY ONCE!", color = Theme.RED },
		cornerTag = if savePercent > 0 then { text = `SAVE {savePercent}%`, color = Theme.YELLOW } else nil,
		priceText = robuxText(product, price),
		worthText = if worth > price then `<s>R$ {worth}</s>\nif bought separately` else nil,
		isHighlighted = true,
		onBuy = function()
			promptPurchase(product.key)
		end,
		onDetails = function()
			OddsPanel.showDnaOdds("Starter Pack DNA", product.minimumRarityOrder or 1)
		end,
	})
end

local function buildFreeGift(parent: Instance, order: number, state)
	local secondsLeft = getGiftSecondsLeft(state)
	local isReady = secondsLeft <= 0
	local reward = Rewards.SHOP_GIFT.reward
	local _, button = buildOfferCard(parent, {
		layoutOrder = order,
		size = UDim2.new(1, -10, 0, 130),
		color = Theme.CYAN,
		icon = "🎁",
		title = "FREE GIFT",
		lines = { `{reward.incomeMinutes} minutes of your income, free every {Rewards.SHOP_GIFT.cooldownSeconds // 3600} hours!` },
		ribbon = if isReady then { text = "READY!", color = Theme.GREEN } else nil,
		priceText = if isReady then "CLAIM!" else NumberFormat.duration(secondsLeft),
		priceColor = if isReady then Theme.GREEN else Theme.GREY,
		isHighlighted = isReady,
		onBuy = function()
			if isReady then
				invokeAndReport("ClaimShopGift")
			end
		end,
	})
	giftButton = if isReady then nil else button
end

local function getPassLines(gamePass: Products.GamePass, state): { string }
	local lines = { gamePass.description }
	local income = StateController.getIncomePerSecond()
	if gamePass.incomeMultiplier then
		if income > 0 then
			local boosted = income * gamePass.incomeMultiplier
			table.insert(lines, `Your pets: <b>{NumberFormat.moneyPerSecond(income)}</b> -> <b>{NumberFormat.moneyPerSecond(boosted)}</b>`)
		else
			table.insert(lines, `Every pet you ever hatch earns <b>x{gamePass.incomeMultiplier}</b>!`)
		end
	end
	if gamePass.luckBonus then
		local luck = state.luckFactor or 1
		table.insert(lines, `Your luck: <b>x{string.format("%.2f", luck)}</b> -> <b>x{string.format("%.2f", luck + gamePass.luckBonus)}</b>`)
	end
	return lines
end

local function buildPassCard(parent: Instance, gamePass: Products.GamePass, order: number, state, size: UDim2)
	local isOwned = StateController.hasPass(gamePass.key)
	local price = passPrice(gamePass)
	buildOfferCard(parent, {
		layoutOrder = order,
		size = size,
		color = gamePass.color,
		icon = gamePass.icon,
		title = gamePass.displayName,
		lines = getPassLines(gamePass, state),
		ribbon = if isOwned then { text = "✔ OWNED", color = Theme.GREEN } else { text = "FOREVER", color = Theme.PURPLE },
		priceText = if isOwned then "OWNED" else robuxText(gamePass, price),
		priceColor = if isOwned then Theme.GREY else Theme.GREEN,
		onBuy = if isOwned then nil else function()
			promptPurchase(gamePass.key)
		end,
		onDetails = if gamePass.luckBonus then function()
			OddsPanel.showLuckBoost(gamePass.displayName, gamePass.luckBonus :: number)
		end else nil,
	})
end

local function buildCrateCard(parent: Instance, product: Products.DeveloperProduct, order: number)
	local minimumRarity = Rarities.List[product.minimumRarityOrder or 1]
	buildOfferCard(parent, {
		layoutOrder = order,
		size = UDim2.fromOffset(GRID_CARD_SIZE.X, GRID_CARD_SIZE.Y),
		color = if minimumRarity.isRainbow then Theme.PURPLE else minimumRarity.color,
		icon = product.icon,
		title = product.displayName,
		lines = { `Guaranteed <b>{minimumRarity.displayName}+</b> DNA` },
		ribbon = { text = `{minimumRarity.displayName}+`, color = Theme.OUTLINE },
		priceText = robuxText(product, productPrice(product)),
		isHighlighted = product.minimumRarityOrder == 6,
		onBuy = function()
			promptPurchase(product.key)
		end,
		onDetails = function()
			OddsPanel.showDnaOdds(product.displayName, product.minimumRarityOrder or 1)
		end,
	})
end

-- Value of a money pack per Robux, relative to the smallest pack (honest "+X% MORE").
local function getMoneyPackValues(): ({ [string]: number }, string?)
	local valuePerRobux: { [string]: number } = {}
	local baseValue, bestKey, bestValue = math.huge, nil, 0
	for _, product in Products.DeveloperProducts do
		if product.category == "Money" then
			local value = (product.incomeMinutes or 0) / productPrice(product)
			valuePerRobux[product.key] = value
			baseValue = math.min(baseValue, value)
			if value > bestValue then
				bestKey, bestValue = product.key, value
			end
		end
	end
	local bonuses = {}
	for key, value in valuePerRobux do
		bonuses[key] = math.floor((value / baseValue - 1) * 100 + 0.5)
	end
	return bonuses, bestKey
end

local function buildMoneyCard(parent: Instance, product: Products.DeveloperProduct, order: number, bonusPercent: number, isBest: boolean)
	buildOfferCard(parent, {
		layoutOrder = order,
		size = UDim2.fromOffset(GRID_CARD_SIZE.X, GRID_CARD_SIZE.Y),
		color = product.color,
		icon = product.icon,
		title = product.displayName,
		lines = {
			`<b>{NumberFormat.money(getMoneyPackAmount(product))}</b>`,
			product.description,
		},
		ribbon = if isBest then { text = "BEST VALUE", color = Theme.RED } else nil,
		cornerTag = if bonusPercent > 0 then { text = `+{bonusPercent}% MORE`, color = Theme.YELLOW } else nil,
		priceText = robuxText(product, productPrice(product)),
		isHighlighted = isBest,
		onBuy = function()
			promptPurchase(product.key)
		end,
	})
end

local function buildUnavailableNote(parent: Instance, order: number, text: string)
	buildOfferCard(parent, {
		layoutOrder = order,
		size = UDim2.new(1, -10, 0, 110),
		color = Theme.GREY,
		icon = "🌍",
		title = "Not available",
		lines = { text },
		priceText = "-",
		priceColor = Theme.GREY,
	})
end

-- Tabs ---------------------------------------------------------------------------------------

local function renderFeatured(state)
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end
	if isStarterPackAvailable(state) then
		buildStarterPack(listView, nextOrder())
	end
	buildFreeGift(listView, nextOrder(), state)
	-- Personal pick: the first money pass the player doesn't own yet.
	for _, key in { "DoubleMoney", "VIP" } do
		if not StateController.hasPass(key) then
			buildPassCard(listView, Products.GamePassesByKey[key], nextOrder(), state, UDim2.new(1, -10, 0, 160))
			break
		end
	end
	if not isRestricted(state) then
		local product = Products.DeveloperProductsByKey.CrateMythic
		buildOfferCard(listView, {
			layoutOrder = nextOrder(),
			size = UDim2.new(1, -10, 0, 160),
			color = product.color,
			icon = product.icon,
			title = product.displayName,
			lines = { "Guaranteed <b>Mythic or GOD</b> DNA!", "The rarest pets in the game." },
			ribbon = { text = "RAREST", color = Theme.OUTLINE },
			priceText = robuxText(product, productPrice(product)),
			onBuy = function()
				promptPurchase(product.key)
			end,
			onDetails = function()
				OddsPanel.showDnaOdds(product.displayName, product.minimumRarityOrder or 1)
			end,
		})
	end
end

local function renderCrates(state)
	if isRestricted(state) then
		buildUnavailableNote(gridView, 1, "Crates are not available in your region.")
		return
	end
	-- Most expensive first: the big crates set the reference for the smaller ones.
	for order, product in Products.DeveloperProducts do
		if product.category == "Crate" then
			buildCrateCard(gridView, product, order)
		end
	end
end

local function renderPasses(state)
	for order, gamePass in Products.GamePasses do
		if not (gamePass.luckBonus and isRestricted(state)) then
			buildPassCard(gridView, gamePass, order, state, UDim2.fromOffset(GRID_CARD_SIZE.X, GRID_CARD_SIZE.Y))
		end
	end
end

local function renderMoney()
	local bonuses, bestKey = getMoneyPackValues()
	for order, product in Products.DeveloperProducts do
		if product.category == "Money" then
			buildMoneyCard(gridView, product, order, bonuses[product.key] or 0, product.key == bestKey)
		end
	end
end

local function upgradeButton(cost: number?): (string, Color3)
	if not cost then
		return "MAXED", Theme.GREY
	end
	return NumberFormat.money(cost), if StateController.getMoney() >= cost then Theme.GREEN else Theme.GREY
end

local function renderUpgrades(state)
	local cardSize = UDim2.fromOffset(GRID_CARD_SIZE.X, GRID_CARD_SIZE.Y)
	local luckText, luckColor = upgradeButton(Economy.getLuckUpgradeCost(state.luckLevel))
	buildOfferCard(gridView, {
		layoutOrder = 1,
		size = cardSize,
		color = Theme.GREEN,
		icon = "🍀",
		title = `Luck Lv {state.luckLevel}/{Economy.LUCK_MAX_LEVEL}`,
		lines = { "Rarer DNA from every spin!", `Now x{string.format("%.2f", state.luckFactor or 1)}` },
		priceText = luckText,
		priceColor = luckColor,
		onBuy = function()
			invokeAndReport("BuyLuckUpgrade")
		end,
	})
	local incubatorText, incubatorColor = upgradeButton(Economy.getIncubatorCost(state.incubatorCount))
	buildOfferCard(gridView, {
		layoutOrder = 2,
		size = cardSize,
		color = Theme.PINK,
		icon = "🥚",
		title = `Incubators {state.incubatorCount}/{Economy.INCUBATOR_MAX_COUNT}`,
		lines = { "Hatch more pets at once!", "Or buy any one at your plot." },
		priceText = incubatorText,
		priceColor = incubatorColor,
		onBuy = function()
			invokeAndReport("BuyIncubator")
		end,
	})
	local penText, penColor = upgradeButton(Economy.getPenExpansionCost(state.penCapacity))
	buildOfferCard(gridView, {
		layoutOrder = 3,
		size = cardSize,
		color = Theme.ORANGE,
		icon = "🐾",
		title = `Pen {state.penCapacity}/{Economy.PEN_MAX_CAPACITY}`,
		lines = { "+1 pet slot in your pen.", "More pets = more money!" },
		priceText = penText,
		priceColor = penColor,
		onBuy = function()
			invokeAndReport("BuyPenExpansion")
		end,
	})
	local skip = Products.DeveloperProductsByKey.SkipIncubator
	buildOfferCard(gridView, {
		layoutOrder = 4,
		size = cardSize,
		color = skip.color,
		icon = skip.icon,
		title = skip.displayName,
		lines = { "Hatches the incubator closest to done, right now!" },
		priceText = robuxText(skip, productPrice(skip)),
		onBuy = function()
			promptPurchase(skip.key)
		end,
	})
end

function render()
	local state = StateController.get()
	if not state or not UIManager.isOpen(PANEL_NAME) then
		return
	end
	local isList = activeTab == "Featured"
	giftButton = nil
	listView.Visible = isList
	gridView.Visible = not isList
	Components.clearChildren(listView, { "UICorner", "UIPadding", "UIListLayout" })
	Components.clearChildren(gridView, { "UICorner", "UIPadding", "UIGridLayout" })
	if activeTab == "Featured" then
		renderFeatured(state)
	elseif activeTab == "Crates" then
		renderCrates(state)
	elseif activeTab == "Passes" then
		renderPasses(state)
	elseif activeTab == "Money" then
		renderMoney()
	else
		renderUpgrades(state)
	end
end

-- Public -------------------------------------------------------------------------------------

-- True when the shop has something worth a badge: an unclaimed free gift or the starter pack.
function ShopPanel.hasSomethingNew(state): boolean
	if not state then
		return false
	end
	return getGiftSecondsLeft(state) <= 0 or isStarterPackAvailable(state)
end

function ShopPanel.openTab(tabKey: string)
	UIManager.open(PANEL_NAME)
	selectTab(tabKey)
end

local function scheduleStarterPopup()
	task.delay(STARTER_POPUP_DELAY_SECONDS, function()
		local state = StateController.get()
		if hasShownStarterPopup or not state or not state.tutorialCompleted or not isStarterPackAvailable(state) then
			return
		end
		if UIManager.isAnyOpen() then
			return
		end
		hasShownStarterPopup = true
		ShopPanel.openTab("Featured")
	end)
end

function ShopPanel.start()
	local window = UIManager.createWindow({ name = PANEL_NAME, title = "SHOP", icon = "Shop", color = Theme.PINK, size = Vector2.new(900, 590) })
	selectTab = PanelWidgets.tabs(window.content, {
		{ key = "Featured", text = "⭐ FEATURED", color = Theme.PINK },
		{ key = "Crates", text = "🧬 CRATES", color = Theme.PURPLE },
		{ key = "Passes", text = "🎫 PASSES", color = Theme.YELLOW },
		{ key = "Money", text = "💰 MONEY", color = Theme.GREEN },
		{ key = "Upgrades", text = "⬆️ UPGRADES", color = Theme.CYAN },
	}, function(key)
		activeTab = key
		render()
	end)
	listView = PanelWidgets.scrollList(window.content, TAB_BAR_HEIGHT)
	gridView = PanelWidgets.scrollGrid(window.content, { cellSize = GRID_CARD_SIZE, topOffset = TAB_BAR_HEIGHT, padding = 14 })

	window.opened:connect(render)
	StateController.changed:connect(render)
	selectTab("Featured")

	-- Tick the free gift countdown; rebuild once when it reaches zero so CLAIM appears.
	task.spawn(function()
		while true do
			task.wait(1)
			local state = StateController.get()
			local button = giftButton
			if state and button and button.Parent and UIManager.isOpen(PANEL_NAME) then
				local secondsLeft = getGiftSecondsLeft(state)
				if secondsLeft <= 0 then
					render()
				else
					Components.setButtonText(button, NumberFormat.duration(secondsLeft))
				end
			end
		end
	end)
	scheduleStarterPopup()
end

return ShopPanel
