--[[
	Shop: Robux offers (starter pack, crystal packs, crystal mine, crates, game passes,
	money packs), crystal offers (deal of the day, boosts, DNA, fusion slots), a free gift
	every few hours and the in-game money upgrades.

	Persuasion is kept honest (and within Roblox's rules on discounts and scarcity):
	  - every "+X% MORE" / "SAVE X%" / "BEST VALUE" / "-X%" tag is computed from real
	    prices, never typed by hand
	  - "ONLY ONCE" and "2x FIRST TIME" really are once per player (tracked on the server)
	  - the Deal of the Day really changes every UTC day and really is cheaper
	  - values are personalised ("your $/s -> doubled", "= 20 one-hour speed-ups",
	    "unlocks Fusion Slot 2") instead of vague promises
	  - paid random items (and luck boosts) always show a DETAILS button with the exact
	    odds, and are hidden where PolicyService restricts them
	  - free alternatives stay visible (free gift, quests give crystals)
	Attention comes from presentation and timing: animated shine, bobbing icons, pulsing
	buy buttons on the best offers, a "covers it!" pack when the player is a few crystals
	short, and a second tap to confirm every crystal spend (no accidental purchases).
]]

local MarketplaceService = game:GetService("MarketplaceService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Crystals = require(Shared.Config.Crystals)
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
local GRID_PADDING = 14
local TAB_BAR_HEIGHT = 54
local WIDE_CARD_HEIGHT = 160
-- Left edge of the text column on wide cards (icon + margins, see buildOfferCard).
local WIDE_TEXT_LEFT = 150
local CONFIRM_WINDOW_SECONDS = 3
-- Show the starter pack once per session, a little while after the tutorial.
local STARTER_POPUP_DELAY_SECONDS = 45
-- The speed-up used to put crystal amounts in perspective ("= N one-hour speed-ups").
local VALUE_REFERENCE_SECONDS = 3600

local SHINE_TWEEN = TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, -1, false, 2)
local BOB_TWEEN = TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
local PULSE_TWEEN = TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)

type Tag = { text: string, color: Color3 }

type SecondaryButton = { text: string, color: Color3, onClick: () -> () }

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
	-- A second button under the buy button (odds DETAILS, or the Robux alternative).
	secondary: SecondaryButton?,
}

type Countdown = { endsAt: number, update: (secondsLeft: number) -> () }

local ShopPanel = {}

local listView: ScrollingFrame
local activeTab = "Featured"
local selectTab: (string) -> ()
local hasShownStarterPopup = false
-- Timers on screen (gift, deal, mine, boosts) update in place every second; reaching zero
-- rebuilds the tab once so the right button appears.
local countdowns: { Countdown } = {}
-- Real Robux prices from the Creator Dashboard, fetched once per id.
local fetchedPrices: { [number]: number } = {}
local requestedPrices: { [number]: boolean } = {}
-- Crystals the player was short of when sent here; the pack that covers it is highlighted.
local crystalShortfall = 0
-- Second tap within CONFIRM_WINDOW_SECONDS confirms a crystal purchase.
local confirmingKey: string? = nil
local confirmUntil = 0
-- UTC day of the deal the player has already looked at (for the shop badge).
local seenDealDay = -1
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

local function invokeAndReport(remoteName: string, ...: any)
	local arguments = table.pack(...)
	task.spawn(function()
		local isOk, message = Remotes.getFunction(remoteName):InvokeServer(table.unpack(arguments, 1, arguments.n))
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

local function hasPurchasedOnce(state, key: string): boolean
	return state.shop ~= nil and state.shop.purchasedOnce[key] == true
end

local function isStarterPackAvailable(state): boolean
	return not isRestricted(state) and not hasPurchasedOnce(state, "StarterPack")
end

local function isFirstBonusAvailable(state, product: Products.DeveloperProduct): boolean
	return state.shop ~= nil and not hasPurchasedOnce(state, `First:{product.key}`)
end

local function getGiftSecondsLeft(state): number
	return (state.nextShopGiftAt or 0) - workspace:GetServerTimeNow()
end

-- Money a pack gives this player right now (same formula as the server).
local function getMoneyPackAmount(product: Products.DeveloperProduct): number
	local income = StateController.getIncomePerSecond()
	return math.floor(math.max(product.minimumMoney or 0, income * (product.incomeMinutes or 0) * 60))
end

local function getCrystalPacks(): { Products.DeveloperProduct }
	local packs = {}
	for _, product in Products.DeveloperProducts do
		if product.category == "Crystals" then
			table.insert(packs, product)
		end
	end
	return packs
end

-- Crystals a pack gives this player (doubled the first time).
local function getPackCrystals(state, product: Products.DeveloperProduct): number
	local amount = product.crystals or 0
	return if isFirstBonusAvailable(state, product) then amount * Crystals.FIRST_PURCHASE_MULTIPLIER else amount
end

-- Next fusion slot the player could buy, if any.
local function getNextFusionSlot(state): (number?, Crystals.FusionSlot?)
	local unlocked = state.fusion and state.fusion.unlockedSlots or 1
	local nextIndex = unlocked + 1
	local slot = Crystals.FUSION_SLOTS[nextIndex]
	return if slot then nextIndex else nil, slot
end

local function formatDuration(seconds: number): string
	return NumberFormat.duration(math.max(0, seconds))
end

local function addCountdown(endsAt: number, update: (secondsLeft: number) -> ())
	table.insert(countdowns, { endsAt = endsAt, update = update })
	update(endsAt - workspace:GetServerTimeNow())
end

--[[
	Crystal purchases: one tap arms, a second tap within a few seconds buys. Without
	enough crystals the tap leads to the crystal packs instead.
]]
local function crystalPurchase(key: string, price: number, onConfirmed: () -> ())
	local balance = StateController.getCrystals()
	if balance < price then
		ShopPanel.openCrystals(price - balance)
		return
	end
	if confirmingKey == key and os.clock() < confirmUntil then
		confirmingKey = nil
		onConfirmed()
		return
	end
	confirmingKey = key
	confirmUntil = os.clock() + CONFIRM_WINDOW_SECONDS
	render()
end

local function crystalButtonText(key: string, price: number): string
	if confirmingKey == key and os.clock() < confirmUntil then
		return `SURE? {Crystals.format(price)}`
	end
	return Crystals.format(price)
end

local function crystalButtonColor(key: string, price: number): Color3
	if confirmingKey == key and os.clock() < confirmUntil then
		return Theme.ORANGE
	end
	return if StateController.getCrystals() >= price then Theme.darken(Theme.CRYSTAL, 0.2) else Theme.PURPLE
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
	local hasSecondary = options.secondary ~= nil
	local card = Components.create("Frame", {
		Size = options.size,
		BackgroundColor3 = options.color,
		LayoutOrder = options.layoutOrder,
		ClipsDescendants = true,
		Parent = parent,
	}, {
		Components.corner(18),
		Components.stroke(if options.isHighlighted then 5 else 4, if options.isHighlighted then Theme.YELLOW else nil),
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

	local textLeft = if isWide then WIDE_TEXT_LEFT else 10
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
		position = if isWide then UDim2.new(1, -20, 0.5, if hasSecondary then -18 else 0) else UDim2.new(0.5, 0, 1, if hasSecondary then -48 else -12),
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
				then UDim2.new(1, -222, 0.5, if hasSecondary then -18 else 0)
				else UDim2.new(0.5, 0, 1, -106),
			AnchorPoint = if isWide then Vector2.new(1, 0.5) else Vector2.new(0.5, 0.5),
			TextXAlignment = if isWide then Enum.TextXAlignment.Right else Enum.TextXAlignment.Center,
			TextWrapped = true,
			ZIndex = 4,
			Parent = card,
		})
	end
	local secondary = options.secondary
	if secondary then
		local secondaryButton = Components.button({
			text = secondary.text,
			color = secondary.color,
			size = if isWide then UDim2.fromOffset(190, 34) else UDim2.new(1, -24, 0, 30),
			position = if isWide then UDim2.new(1, -20, 0.5, 34) else UDim2.new(0.5, 0, 1, -12),
			anchorPoint = if isWide then Vector2.new(1, 0.5) else Vector2.new(0.5, 1),
			parent = card,
			onClick = secondary.onClick,
		})
		secondaryButton.ZIndex = 4
	end

	if options.ribbon then
		addTag(card, options.ribbon, UDim2.fromOffset(10, 8), Vector2.zero, -4)
	end
	if options.cornerTag then
		-- Narrow grid cards have no room for two tags on one row: the corner tag becomes a
		-- sticker on the icon's lower corner instead.
		local cornerTop = if not isWide and options.ribbon then 86 else 8
		addTag(card, options.cornerTag, UDim2.new(1, -10, 0, cornerTop), Vector2.new(1, 0), 4)
	end
	return card, buyButton
end

local function detailsButton(onClick: () -> ()): SecondaryButton
	return { text = "📊 DETAILS", color = Theme.OUTLINE, onClick = onClick }
end

local function wideSize(height: number?): UDim2
	return UDim2.new(1, -10, 0, height or WIDE_CARD_HEIGHT)
end

local function gridCardSize(): UDim2
	return UDim2.fromOffset(GRID_CARD_SIZE.X, GRID_CARD_SIZE.Y)
end

-- A block of grid cards inside the scrolling list (it grows with its cards).
local function gridSection(order: number): Frame
	return Components.create("Frame", {
		Name = "Grid",
		Size = UDim2.new(1, -10, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = listView,
	}, {
		Components.create("UIGridLayout", {
			CellSize = UDim2.fromOffset(GRID_CARD_SIZE.X, GRID_CARD_SIZE.Y),
			CellPadding = UDim2.fromOffset(GRID_PADDING, GRID_PADDING),
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
		}),
	})
end

local function sectionTitle(order: number, text: string)
	Components.label({ Text = text, Size = UDim2.new(1, -10, 0, 32), TextColor3 = Theme.TEXT_DARK, LayoutOrder = order, Parent = listView })
end

-- "You have 💎 N" strip with a shortcut to earn crystals for free.
local function balanceBar(order: number)
	local bar = PanelWidgets.card(listView, { color = Theme.darken(Theme.CRYSTAL, 0.35), layoutOrder = order, size = wideSize(56) })
	Components.label({
		Text = `You have <b>{Crystals.format(StateController.getCrystals())}</b>`,
		Size = UDim2.new(0.55, 0, 0, 36),
		Position = UDim2.new(0, 16, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = bar,
	})
	Components.button({
		text = "📜 FREE 💎 FROM QUESTS",
		color = Theme.YELLOW,
		size = UDim2.fromOffset(290, 42),
		position = UDim2.new(1, -8, 0.5, 0),
		anchorPoint = Vector2.new(1, 0.5),
		parent = bar,
		onClick = function()
			UIManager.open("Quests")
		end,
	})
end

-- Offer builders: Robux ---------------------------------------------------------------------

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
		size = wideSize(200),
		color = product.color,
		icon = product.icon,
		title = "STARTER PACK",
		lines = {
			`🧬 1x <b>{minimumRarity.displayName} or better</b> DNA`,
			`💰 {(product.incomeMinutes or 0) // 60} hours of your income: <b>{NumberFormat.money(getMoneyPackAmount(product))}</b>`,
			`💎 <b>{product.crystals or 0} crystals</b> for speed-ups`,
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
		secondary = detailsButton(function()
			OddsPanel.showDnaOdds("Starter Pack DNA", product.minimumRarityOrder or 1)
		end),
	})
end

local function buildFreeGift(parent: Instance, order: number, state)
	local secondsLeft = getGiftSecondsLeft(state)
	local isReady = secondsLeft <= 0
	local reward = Rewards.SHOP_GIFT.reward
	local crystalsText = if reward.crystals then ` + {Crystals.format(reward.crystals)}` else ""
	local _, button = buildOfferCard(parent, {
		layoutOrder = order,
		size = wideSize(130),
		color = Theme.CYAN,
		icon = "🎁",
		title = "FREE GIFT",
		lines = { `{reward.incomeMinutes} minutes of your income{crystalsText}, free every {Rewards.SHOP_GIFT.cooldownSeconds // 3600} hours!` },
		ribbon = if isReady then { text = "READY!", color = Theme.GREEN } else nil,
		priceText = if isReady then "CLAIM!" else formatDuration(secondsLeft),
		priceColor = if isReady then Theme.GREEN else Theme.GREY,
		isHighlighted = isReady,
		onBuy = function()
			if isReady then
				invokeAndReport("ClaimShopGift")
			end
		end,
	})
	if not isReady then
		addCountdown(state.nextShopGiftAt or 0, function(left)
			Components.setButtonText(button, formatDuration(left))
		end)
	end
end

local function buildCrystalMine(parent: Instance, order: number, state, cheapestPack: Products.DeveloperProduct?)
	local product = Products.DeveloperProductsByKey.CrystalMine
	local mine = state.crystalShop and state.crystalShop.mine
	local total = Crystals.MINE_INSTANT_CRYSTALS + Crystals.MINE_DAILY_CRYSTALS * Crystals.MINE_DAYS
	local price = productPrice(product)
	-- Honest comparison: crystals per Robux against the cheapest pack (without its first bonus).
	local timesMore = if cheapestPack and cheapestPack.crystals
		then (total / price) / (cheapestPack.crystals / productPrice(cheapestPack))
		else 0
	local lines = {
		`{Crystals.format(Crystals.MINE_INSTANT_CRYSTALS)} now + <b>{Crystals.format(Crystals.MINE_DAILY_CRYSTALS)} every day</b> for {Crystals.MINE_DAYS} days`,
		`= <b>{Crystals.format(total)}</b> in total` .. (if timesMore >= 1.5 then ` ({string.format("%.1f", timesMore)}x more per Robux)` else ""),
	}
	if mine and mine.isActive then
		local daysLeft = math.ceil((mine.endsAt - workspace:GetServerTimeNow()) / Crystals.DAY_SECONDS)
		table.insert(lines, `⛏️ Running: {daysLeft} day(s) left. Buying again adds {Crystals.MINE_DAYS} days.`)
	end
	local canClaim = mine ~= nil and mine.canClaim
	local _, button = buildOfferCard(parent, {
		layoutOrder = order,
		size = wideSize(),
		color = product.color,
		icon = product.icon,
		title = "CRYSTAL MINE",
		lines = lines,
		ribbon = if canClaim then { text = "CLAIM TODAY!", color = Theme.GREEN } else { text = "BEST VALUE", color = Theme.RED },
		priceText = if canClaim then `CLAIM {Crystals.format(Crystals.MINE_DAILY_CRYSTALS)}` elseif mine and mine.isActive then "" else robuxText(product, price),
		priceColor = if canClaim then Theme.GREEN elseif mine and mine.isActive then Theme.GREY else Theme.GREEN,
		isHighlighted = canClaim,
		onBuy = function()
			if canClaim then
				invokeAndReport("ClaimCrystalMine")
			elseif not (mine and mine.isActive) then
				promptPurchase(product.key)
			end
		end,
		secondary = if mine and mine.isActive then {
			text = `EXTEND {robuxText(product, price)}`,
			color = Theme.OUTLINE,
			onClick = function()
				promptPurchase(product.key)
			end,
		} else nil,
	})
	if mine and mine.isActive and not canClaim then
		addCountdown(mine.nextClaimAt, function(left)
			Components.setButtonText(button, `Next: {formatDuration(left)}`)
		end)
	end
end

-- Crystal packs: value per Robux against the cheapest pack (honest "+X% MORE").
local function getCrystalPackValues(): ({ [string]: number }, string?)
	local valuePerRobux: { [string]: number } = {}
	local baseValue, bestKey, bestValue = math.huge, nil, 0
	for _, product in getCrystalPacks() do
		local value = (product.crystals or 0) / productPrice(product)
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

-- The cheapest pack that covers `shortfall` crystals (or the biggest one).
local function getCoveringPack(state, shortfall: number): Products.DeveloperProduct?
	local best: Products.DeveloperProduct? = nil
	local biggest: Products.DeveloperProduct? = nil
	for _, product in getCrystalPacks() do
		if not biggest or (product.crystals or 0) > (biggest.crystals or 0) then
			biggest = product
		end
		if getPackCrystals(state, product) >= shortfall and (not best or productPrice(product) < productPrice(best)) then
			best = product
		end
	end
	return best or biggest
end

-- What a pack means for this player, in game terms.
local function describePackUse(state, amount: number): string
	local slotIndex, slot = getNextFusionSlot(state)
	if slotIndex and slot and slot.crystalPrice and StateController.getCrystals() < slot.crystalPrice
		and StateController.getCrystals() + amount >= slot.crystalPrice then
		return `Unlocks <b>Fusion Slot {slotIndex}</b>!`
	end
	local speedUps = math.floor(amount / Crystals.getIncubatorSpeedUpCost(VALUE_REFERENCE_SECONDS))
	return `= {speedUps} instant hatches`
end

local function buildCrystalPackCard(parent: Instance, state, product: Products.DeveloperProduct, order: number, bonusPercent: number, isBest: boolean, isCovering: boolean)
	local hasFirstBonus = isFirstBonusAvailable(state, product)
	local amount = getPackCrystals(state, product)
	local amountLine = if hasFirstBonus
		then `<s>{product.crystals}</s> <b>{Crystals.format(amount)}</b>`
		else `<b>{Crystals.format(amount)}</b>`
	local ribbon: Tag? = nil
	if isCovering then
		ribbon = { text = "COVERS IT!", color = Theme.GREEN }
	elseif hasFirstBonus then
		ribbon = { text = `{Crystals.FIRST_PURCHASE_MULTIPLIER}x FIRST TIME!`, color = Theme.RED }
	elseif isBest then
		ribbon = { text = "BEST VALUE", color = Theme.RED }
	end
	buildOfferCard(parent, {
		layoutOrder = order,
		size = gridCardSize(),
		color = product.color,
		icon = product.icon,
		title = product.displayName,
		lines = { amountLine, describePackUse(state, amount) },
		ribbon = ribbon,
		cornerTag = if bonusPercent > 0 then { text = `+{bonusPercent}% MORE`, color = Theme.YELLOW } else nil,
		priceText = robuxText(product, productPrice(product)),
		isHighlighted = isCovering or (crystalShortfall <= 0 and isBest),
		onBuy = function()
			promptPurchase(product.key)
		end,
	})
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
		secondary = if gamePass.luckBonus then detailsButton(function()
			OddsPanel.showLuckBoost(gamePass.displayName, gamePass.luckBonus :: number)
		end) else nil,
	})
end

local function buildCrateCard(parent: Instance, product: Products.DeveloperProduct, order: number)
	local minimumRarity = Rarities.List[product.minimumRarityOrder or 1]
	buildOfferCard(parent, {
		layoutOrder = order,
		size = gridCardSize(),
		color = if minimumRarity.isRainbow then Theme.PURPLE else minimumRarity.color,
		icon = product.icon,
		title = product.displayName,
		lines = { `Guaranteed <b>{minimumRarity.displayName}+</b> DNA` },
		ribbon = { text = `{minimumRarity.displayName}+`, color = Theme.OUTLINE },
		priceText = robuxText(product, productPrice(product)),
		isHighlighted = product.minimumRarityOrder == Rarities.getOrder("Mythic"),
		onBuy = function()
			promptPurchase(product.key)
		end,
		secondary = detailsButton(function()
			OddsPanel.showDnaOdds(product.displayName, product.minimumRarityOrder or 1)
		end),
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
		size = gridCardSize(),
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

-- Offer builders: crystals ---------------------------------------------------------------------

local function isItemHidden(state, item: Crystals.ShopItem): boolean
	return item.isPaidRandom == true and isRestricted(state)
end

local function getItemLines(state, item: Crystals.ShopItem): { string }
	local lines = { item.description }
	if item.incomeMultiplier then
		local income = StateController.getIncomePerSecond()
		if income > 0 then
			table.insert(lines, `Your pets: <b>{NumberFormat.moneyPerSecond(income)}</b> -> <b>{NumberFormat.moneyPerSecond(income * item.incomeMultiplier)}</b>`)
		end
	elseif item.luckBonus then
		local luck = state.luckFactor or 1
		table.insert(lines, `Your luck: <b>x{string.format("%.2f", luck)}</b> -> <b>x{string.format("%.2f", luck + item.luckBonus)}</b>`)
	end
	return lines
end

local function getItemDetails(item: Crystals.ShopItem): SecondaryButton?
	if item.kind == "Dna" then
		return detailsButton(function()
			OddsPanel.showDnaOdds(item.displayName, item.minimumRarityOrder or 1)
		end)
	elseif item.luckBonus then
		return detailsButton(function()
			OddsPanel.showLuckBoost(item.displayName, item.luckBonus :: number)
		end)
	end
	return nil
end

local function getBoostEndsAt(state, item: Crystals.ShopItem): number
	local boosts = state.crystalShop and state.crystalShop.boosts
	return boosts and boosts[item.key] or 0
end

local function buildDailyDeal(parent: Instance, order: number, state)
	local deal = state.crystalShop and state.crystalShop.deal
	local item = deal and Crystals.ShopItemsByKey[deal.itemKey]
	if not deal or not item or isItemHidden(state, item) then
		return
	end
	local discountPercent = math.floor((1 - deal.price / item.crystalPrice) * 100 + 0.5)
	local confirmKey = "Deal"
	local lines = getItemLines(state, item)
	local card, button = buildOfferCard(parent, {
		layoutOrder = order,
		size = wideSize(),
		color = item.color,
		icon = item.icon,
		title = `DEAL OF THE DAY: {item.displayName}`,
		lines = lines,
		ribbon = if deal.isBought then { text = "✔ GOT IT", color = Theme.GREEN } else { text = "TODAY ONLY", color = Theme.RED },
		cornerTag = { text = `-{discountPercent}%`, color = Theme.YELLOW },
		priceText = if deal.isBought then "TOMORROW" else crystalButtonText(confirmKey, deal.price),
		priceColor = if deal.isBought then Theme.GREY else crystalButtonColor(confirmKey, deal.price),
		worthText = if deal.isBought then nil else `<s>{Crystals.format(item.crystalPrice)}</s>`,
		isHighlighted = not deal.isBought,
		onBuy = function()
			if not deal.isBought then
				crystalPurchase(confirmKey, deal.price, function()
					invokeAndReport("BuyDailyDeal")
				end)
			end
		end,
		secondary = getItemDetails(item),
	})
	-- Under the text lines (same column as buildOfferCard's wide layout): when it changes.
	local timerLabel = Components.label({
		Text = "",
		Size = UDim2.new(0.62, -WIDE_TEXT_LEFT, 0, 24),
		Position = UDim2.fromOffset(WIDE_TEXT_LEFT, 58 + #lines * 28),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.YELLOW,
		ZIndex = 3,
		Parent = card,
	})
	addCountdown(deal.endsAt, function(left)
		timerLabel.Text = `⏰ New deal in {formatDuration(left)}`
		if deal.isBought then
			Components.setButtonText(button, formatDuration(left))
		end
	end)
end

local function buildShopItemCard(parent: Instance, state, item: Crystals.ShopItem, order: number)
	local endsAt = getBoostEndsAt(state, item)
	local isActive = item.kind == "Boost" and endsAt > workspace:GetServerTimeNow()
	local lines = getItemLines(state, item)
	local card = buildOfferCard(parent, {
		layoutOrder = order,
		size = gridCardSize(),
		color = item.color,
		icon = item.icon,
		title = item.displayName,
		lines = { lines[1] },
		ribbon = if isActive then { text = "ACTIVE", color = Theme.GREEN } elseif item.kind == "Boost" then { text = `{(item.durationSeconds or 0) // 60} MIN`, color = Theme.OUTLINE } else nil,
		priceText = crystalButtonText(item.key, item.crystalPrice),
		priceColor = crystalButtonColor(item.key, item.crystalPrice),
		onBuy = function()
			crystalPurchase(item.key, item.crystalPrice, function()
				invokeAndReport("BuyCrystalItem", item.key)
			end)
		end,
		secondary = getItemDetails(item),
	})
	if isActive then
		local timerLabel = Components.label({
			Text = "",
			Size = UDim2.new(1, -20, 0, 22),
			Position = UDim2.new(0.5, 0, 1, -112),
			AnchorPoint = Vector2.new(0.5, 0),
			TextColor3 = Theme.YELLOW,
			ZIndex = 4,
			Parent = card,
		})
		addCountdown(endsAt, function(left)
			timerLabel.Text = `⏳ {formatDuration(left)} left (buy = +{(item.durationSeconds or 0) // 60} min)`
		end)
	end
end

local function buildFusionSlotCard(parent: Instance, state, order: number)
	local slotIndex, slot = getNextFusionSlot(state)
	if not slotIndex or not slot then
		buildOfferCard(parent, {
			layoutOrder = order,
			size = gridCardSize(),
			color = Theme.FUSION,
			icon = "🧪",
			title = "Fusion Slots",
			lines = { "All 3 slots unlocked!", "3 fusions at once." },
			ribbon = { text = "✔ MAXED", color = Theme.GREEN },
			priceText = "MAXED",
			priceColor = Theme.GREY,
		})
		return
	end
	local product = slot.productKey and Products.DeveloperProductsByKey[slot.productKey]
	local price = slot.crystalPrice or 0
	local key = `FusionSlot{slotIndex}`
	buildOfferCard(parent, {
		layoutOrder = order,
		size = gridCardSize(),
		color = slot.color,
		icon = "🧪",
		title = `Fusion Slot {slotIndex}`,
		lines = { `Run <b>{slotIndex} fusions</b> at once, forever!` },
		ribbon = { text = "FOREVER", color = Theme.PURPLE },
		priceText = crystalButtonText(key, price),
		priceColor = crystalButtonColor(key, price),
		onBuy = function()
			crystalPurchase(key, price, function()
				invokeAndReport("UnlockFusionSlot", slotIndex)
			end)
		end,
		secondary = if product then {
			text = `or {robuxText(product, productPrice(product))}`,
			color = Theme.GREEN,
			onClick = function()
				promptPurchase(product.key)
			end,
		} else nil,
	})
end

local function buildUnavailableNote(parent: Instance, order: number, text: string)
	buildOfferCard(parent, {
		layoutOrder = order,
		size = wideSize(110),
		color = Theme.GREY,
		icon = "🌍",
		title = "Not available",
		lines = { text },
		priceText = "-",
		priceColor = Theme.GREY,
	})
end

-- Tabs ---------------------------------------------------------------------------------------

local function getCheapestPack(): Products.DeveloperProduct?
	local cheapest = nil
	for _, product in getCrystalPacks() do
		if not cheapest or productPrice(product) < productPrice(cheapest) then
			cheapest = product
		end
	end
	return cheapest
end

-- The pack worth a spotlight: the one that unlocks the next fusion slot, else the best
-- value pack whose first-time bonus is still available.
local function getSpotlightPack(state): Products.DeveloperProduct?
	local _, slot = getNextFusionSlot(state)
	if slot and slot.crystalPrice and StateController.getCrystals() < slot.crystalPrice then
		local pack = getCoveringPack(state, slot.crystalPrice - StateController.getCrystals())
		if pack and isFirstBonusAvailable(state, pack) then
			return pack
		end
	end
	local _, bestKey = getCrystalPackValues()
	local best = bestKey and Products.DeveloperProductsByKey[bestKey]
	return if best and isFirstBonusAvailable(state, best) then best else nil
end

local function renderFeatured(state)
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end
	seenDealDay = workspace:GetServerTimeNow() // Crystals.DAY_SECONDS
	if isStarterPackAvailable(state) then
		buildStarterPack(listView, nextOrder())
	end
	buildFreeGift(listView, nextOrder(), state)
	buildDailyDeal(listView, nextOrder(), state)
	buildCrystalMine(listView, nextOrder(), state, getCheapestPack())

	local spotlight = getSpotlightPack(state)
	if spotlight then
		local amount = getPackCrystals(state, spotlight)
		buildOfferCard(listView, {
			layoutOrder = nextOrder(),
			size = wideSize(),
			color = spotlight.color,
			icon = spotlight.icon,
			title = `{spotlight.displayName}: {Crystals.FIRST_PURCHASE_MULTIPLIER}x CRYSTALS!`,
			lines = {
				`Your first one gives <s>{spotlight.crystals}</s> <b>{Crystals.format(amount)}</b>`,
				describePackUse(state, amount),
			},
			ribbon = { text = "FIRST TIME BONUS", color = Theme.RED },
			priceText = robuxText(spotlight, productPrice(spotlight)),
			isHighlighted = true,
			onBuy = function()
				promptPurchase(spotlight.key)
			end,
			secondary = {
				text = "ALL PACKS",
				color = Theme.OUTLINE,
				onClick = function()
					selectTab("Crystals")
				end,
			},
		})
	end

	-- Personal pick: the first money pass the player doesn't own yet.
	for _, key in { "DoubleMoney", "VIP" } do
		if not StateController.hasPass(key) then
			buildPassCard(listView, Products.GamePassesByKey[key], nextOrder(), state, wideSize())
			break
		end
	end
	if not isRestricted(state) then
		local product = Products.DeveloperProductsByKey.CrateMythic
		buildOfferCard(listView, {
			layoutOrder = nextOrder(),
			size = wideSize(),
			color = product.color,
			icon = product.icon,
			title = product.displayName,
			lines = { "Guaranteed <b>Mythic or GOD</b> DNA!", "The rarest pets in the game." },
			ribbon = { text = "RAREST", color = Theme.OUTLINE },
			priceText = robuxText(product, productPrice(product)),
			onBuy = function()
				promptPurchase(product.key)
			end,
			secondary = detailsButton(function()
				OddsPanel.showDnaOdds(product.displayName, product.minimumRarityOrder or 1)
			end),
		})
	end
end

local function renderCrystals(state)
	balanceBar(1)
	buildCrystalMine(listView, 2, state, getCheapestPack())
	sectionTitle(3, "💎 CRYSTAL PACKS  ·  your first of each pack is DOUBLED")
	local grid = gridSection(4)
	local bonuses, bestKey = getCrystalPackValues()
	local covering = if crystalShortfall > 0 then getCoveringPack(state, crystalShortfall) else nil
	for order, product in getCrystalPacks() do
		local isCovering = covering ~= nil and covering.key == product.key
		buildCrystalPackCard(grid, state, product, order, bonuses[product.key] or 0, product.key == bestKey, isCovering)
	end
	sectionTitle(5, "Crystals speed up incubators & fusions, unlock fusion slots and buy boosts.")
end

local function renderBoosts(state)
	balanceBar(1)
	buildDailyDeal(listView, 2, state)
	sectionTitle(3, "⚡ SPEND CRYSTALS")
	local grid = gridSection(4)
	local order = 0
	for _, item in Crystals.SHOP_ITEMS do
		if not isItemHidden(state, item) then
			order += 1
			buildShopItemCard(grid, state, item, order)
		end
	end
	buildFusionSlotCard(grid, state, order + 1)
end

local function renderCrates(state)
	if isRestricted(state) then
		buildUnavailableNote(listView, 1, "Crates are not available in your region.")
		return
	end
	local grid = gridSection(1)
	-- Most expensive first: the big crates set the reference for the smaller ones.
	for order, product in Products.DeveloperProducts do
		if product.category == "Crate" then
			buildCrateCard(grid, product, order)
		end
	end
end

local function renderPasses(state)
	local grid = gridSection(1)
	for order, gamePass in Products.GamePasses do
		if not (gamePass.luckBonus and isRestricted(state)) then
			buildPassCard(grid, gamePass, order, state, gridCardSize())
		end
	end
end

local function renderMoney()
	local grid = gridSection(1)
	local bonuses, bestKey = getMoneyPackValues()
	for order, product in Products.DeveloperProducts do
		if product.category == "Money" then
			buildMoneyCard(grid, product, order, bonuses[product.key] or 0, product.key == bestKey)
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
	local grid = gridSection(1)
	local cardSize = gridCardSize()
	local luckText, luckColor = upgradeButton(Economy.getLuckUpgradeCost(state.luckLevel))
	buildOfferCard(grid, {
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
	buildOfferCard(grid, {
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
	buildOfferCard(grid, {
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
	buildFusionSlotCard(grid, state, 4)
	local skip = Products.DeveloperProductsByKey.SkipIncubator
	buildOfferCard(grid, {
		layoutOrder = 5,
		size = cardSize,
		color = skip.color,
		icon = skip.icon,
		title = skip.displayName,
		lines = { "Hatches the incubator closest to done!", "(Or tap an incubator to use 💎.)" },
		priceText = robuxText(skip, productPrice(skip)),
		onBuy = function()
			promptPurchase(skip.key)
		end,
	})
end

local RENDERERS: { [string]: (state: any) -> () } = {
	Featured = renderFeatured,
	Crystals = renderCrystals,
	Boosts = renderBoosts,
	Crates = renderCrates,
	Passes = renderPasses,
	Money = renderMoney,
	Upgrades = renderUpgrades,
}

function render()
	local state = StateController.get()
	if not state or not UIManager.isOpen(PANEL_NAME) then
		return
	end
	table.clear(countdowns)
	Components.clearChildren(listView, { "UICorner", "UIPadding", "UIListLayout" })
	RENDERERS[activeTab](state)
end

-- Public -------------------------------------------------------------------------------------

-- True when the shop has something worth a badge: a free gift or crystal mine claim, the
-- starter pack, or a deal of the day not looked at yet.
function ShopPanel.hasSomethingNew(state): boolean
	if not state then
		return false
	end
	local crystalShop = state.crystalShop
	local today = workspace:GetServerTimeNow() // Crystals.DAY_SECONDS
	return getGiftSecondsLeft(state) <= 0
		or isStarterPackAvailable(state)
		or (crystalShop ~= nil and crystalShop.mine.canClaim)
		or (crystalShop ~= nil and not crystalShop.deal.isBought and seenDealDay ~= today)
end

function ShopPanel.openTab(tabKey: string)
	if tabKey ~= "Crystals" then
		crystalShortfall = 0
	end
	UIManager.open(PANEL_NAME)
	selectTab(tabKey)
end

-- Opens the crystal packs, highlighting the cheapest one that covers `missing` crystals.
function ShopPanel.openCrystals(missing: number?)
	crystalShortfall = missing or 0
	if crystalShortfall > 0 then
		Notifications.toast(`You need {Crystals.format(crystalShortfall)} more!`, "info")
	end
	UIManager.open(PANEL_NAME)
	selectTab("Crystals")
end

-- "R$ 29" (dashboard price when known) or "SOON" for any product or game pass key.
function ShopPanel.getRobuxPriceText(key: string): string
	local product = Products.DeveloperProductsByKey[key]
	if product then
		return robuxText(product, productPrice(product))
	end
	local gamePass = Products.GamePassesByKey[key]
	if gamePass then
		return robuxText(gamePass, passPrice(gamePass))
	end
	return "SOON"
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
	local window = UIManager.createWindow({ name = PANEL_NAME, title = "SHOP", icon = "Shop", color = Theme.PINK, size = Vector2.new(920, 600) })
	selectTab = PanelWidgets.tabs(window.content, {
		{ key = "Featured", text = "⭐ DEALS", color = Theme.PINK },
		{ key = "Crystals", text = "💎 CRYSTALS", color = Theme.CRYSTAL },
		{ key = "Boosts", text = "⚡ BOOSTS", color = Theme.ORANGE },
		{ key = "Crates", text = "🧬 CRATES", color = Theme.PURPLE },
		{ key = "Passes", text = "🎫 PASSES", color = Theme.YELLOW },
		{ key = "Money", text = "💰 MONEY", color = Theme.GREEN },
		{ key = "Upgrades", text = "⬆️ UPGRADES", color = Theme.CYAN },
	}, function(key)
		if key ~= activeTab then
			confirmingKey = nil
		end
		activeTab = key
		render()
	end)
	listView = PanelWidgets.scrollList(window.content, TAB_BAR_HEIGHT)

	window.opened:connect(render)
	window.closed:connect(function()
		crystalShortfall = 0
		confirmingKey = nil
	end)
	StateController.changed:connect(render)
	selectTab("Featured")

	-- Tick the timers on screen; rebuild once when one reaches zero (and when a crystal
	-- confirmation runs out, so its button goes back to normal).
	task.spawn(function()
		while true do
			task.wait(1)
			if UIManager.isOpen(PANEL_NAME) then
				local now = workspace:GetServerTimeNow()
				local needsRender = confirmingKey ~= nil and os.clock() >= confirmUntil
				if needsRender then
					confirmingKey = nil
				end
				for _, countdown in countdowns do
					local secondsLeft = countdown.endsAt - now
					if secondsLeft <= 0 then
						needsRender = true
					else
						countdown.update(secondsLeft)
					end
				end
				if needsRender then
					render()
				end
			end
		end
	end)
	scheduleStarterPopup()
end

return ShopPanel
