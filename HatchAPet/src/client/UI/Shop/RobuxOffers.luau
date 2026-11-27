--[[
	RobuxOffers: the shop cards bought with Robux (or claimed for free).

	Starter pack, free gift, crystal mine, crystal packs, game passes, DNA crates, money
	packs and the incubator skip. Paid random items always carry a DETAILS button with
	the exact odds, and "ONLY ONCE" / "2x FIRST TIME" really are once per player.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Crystals = require(Shared.Config.Crystals)
local NumberFormat = require(Shared.Util.NumberFormat)
local Products = require(Shared.Config.Products)
local Rarities = require(Shared.Config.Rarities)
local Rewards = require(Shared.Config.Rewards)

local Components = require(script.Parent.Parent.Components)
local OddsPanel = require(script.Parent.Parent.OddsPanel)
local StateController = require(script.Parent.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Parent.Theme)
local OfferCards = require(script.Parent.OfferCards)
local ShopSession = require(script.Parent.ShopSession)
local ShopValues = require(script.Parent.ShopValues)

type Tag = OfferCards.Tag

local RobuxOffers = {}

local function buyProduct(product: { key: string }): () -> ()
	return function()
		ShopSession.promptPurchase(product.key)
	end
end

local function dnaOddsButton(title: string, minimumRarityOrder: number?): OfferCards.SecondaryButton
	return OfferCards.detailsButton(function()
		OddsPanel.showDnaOdds(title, minimumRarityOrder or 1)
	end)
end

-- What the starter pack's parts cost when bought one by one.
local function getStarterPackWorth(product: Products.DeveloperProduct): number
	local worth = 0
	for _, partKey in product.bundleOf or {} do
		worth += ShopValues.productPrice(Products.DeveloperProductsByKey[partKey])
	end
	return worth
end

function RobuxOffers.buildStarterPack(parent: Instance, order: number)
	local product = Products.DeveloperProductsByKey.StarterPack
	local price = ShopValues.productPrice(product)
	local worth = getStarterPackWorth(product)
	local savePercent = if worth > 0 then math.floor((1 - price / worth) * 100) else 0
	local minimumRarity = Rarities.List[product.minimumRarityOrder or 1]
	OfferCards.build(parent, {
		layoutOrder = order,
		size = OfferCards.wideSize(200),
		color = product.color,
		icon = product.icon,
		title = "STARTER PACK",
		lines = {
			`🧬 1x <b>{minimumRarity.displayName} or better</b> DNA`,
			`💰 {(product.incomeMinutes or 0) // 60} hours of your income: <b>{NumberFormat.money(ShopValues.getMoneyPackAmount(product))}</b>`,
			`💎 <b>{product.crystals or 0} crystals</b> for speed-ups`,
			"Only once per player!",
		},
		ribbon = { text = "ONLY ONCE!", color = Theme.RED },
		cornerTag = if savePercent > 0 then { text = `SAVE {savePercent}%`, color = Theme.YELLOW } else nil,
		priceText = ShopValues.robuxText(product, price),
		worthText = if worth > price then `<s>R$ {worth}</s>\nif bought separately` else nil,
		isHighlighted = true,
		onBuy = buyProduct(product),
		secondary = dnaOddsButton("Starter Pack DNA", product.minimumRarityOrder),
	})
end

function RobuxOffers.buildFreeGift(parent: Instance, order: number, state)
	local secondsLeft = ShopValues.getGiftSecondsLeft(state)
	local isReady = secondsLeft <= 0
	local reward = Rewards.SHOP_GIFT.reward
	local crystalsText = if reward.crystals then ` + {Crystals.format(reward.crystals)}` else ""
	local _, button = OfferCards.build(parent, {
		layoutOrder = order,
		size = OfferCards.wideSize(130),
		color = Theme.CYAN,
		icon = "🎁",
		title = "FREE GIFT",
		lines = { `{reward.incomeMinutes} minutes of your income{crystalsText}, free every {Rewards.SHOP_GIFT.cooldownSeconds // 3600} hours!` },
		ribbon = if isReady then { text = "READY!", color = Theme.GREEN } else nil,
		priceText = if isReady then "CLAIM!" else ShopSession.formatDuration(secondsLeft),
		priceColor = if isReady then Theme.GREEN else Theme.GREY,
		isHighlighted = isReady,
		onBuy = function()
			if isReady then
				ShopSession.invokeAndReport("ClaimShopGift")
			end
		end,
	})
	if not isReady then
		ShopSession.addCountdown(state.nextShopGiftAt or 0, function(left)
			Components.setButtonText(button, ShopSession.formatDuration(left))
		end)
	end
end

-- Crystal mine ----------------------------------------------------------------------------------

local function getMineLines(mine, total: number, timesMore: number): { string }
	local lines = {
		`{Crystals.format(Crystals.MINE_INSTANT_CRYSTALS)} now + <b>{Crystals.format(Crystals.MINE_DAILY_CRYSTALS)} every day</b> for {Crystals.MINE_DAYS} days`,
		`= <b>{Crystals.format(total)}</b> in total` .. (if timesMore >= 1.5 then ` ({string.format("%.1f", timesMore)}x more per Robux)` else ""),
	}
	if mine and mine.isActive then
		local daysLeft = math.ceil((mine.endsAt - workspace:GetServerTimeNow()) / Crystals.DAY_SECONDS)
		table.insert(lines, `⛏️ Running: {daysLeft} day(s) left. Buying again adds {Crystals.MINE_DAYS} days.`)
	end
	return lines
end

--[[
	The crystal mine: some crystals now and a daily claim for a month. While it runs the
	buy button becomes the daily claim (or its countdown) and EXTEND buys more days.
]]
function RobuxOffers.buildCrystalMine(parent: Instance, order: number, state, cheapestPack: Products.DeveloperProduct?)
	local product = Products.DeveloperProductsByKey.CrystalMine
	local mine = state.crystalShop and state.crystalShop.mine
	local isRunning = mine ~= nil and mine.isActive
	local canClaim = mine ~= nil and mine.canClaim
	local total = Crystals.MINE_INSTANT_CRYSTALS + Crystals.MINE_DAILY_CRYSTALS * Crystals.MINE_DAYS
	local price = ShopValues.productPrice(product)
	-- Honest comparison: crystals per Robux against the cheapest pack (without its first bonus).
	local timesMore = if cheapestPack and cheapestPack.crystals
		then (total / price) / (cheapestPack.crystals / ShopValues.productPrice(cheapestPack))
		else 0

	local priceText = ShopValues.robuxText(product, price)
	if canClaim then
		priceText = `CLAIM {Crystals.format(Crystals.MINE_DAILY_CRYSTALS)}`
	elseif isRunning then
		priceText = ""
	end
	local _, button = OfferCards.build(parent, {
		layoutOrder = order,
		size = OfferCards.wideSize(),
		color = product.color,
		icon = product.icon,
		title = "CRYSTAL MINE",
		lines = getMineLines(mine, total, timesMore),
		ribbon = if canClaim then { text = "CLAIM TODAY!", color = Theme.GREEN } else { text = "BEST VALUE", color = Theme.RED },
		priceText = priceText,
		priceColor = if not canClaim and isRunning then Theme.GREY else Theme.GREEN,
		isHighlighted = canClaim,
		onBuy = function()
			if canClaim then
				ShopSession.invokeAndReport("ClaimCrystalMine")
			elseif not isRunning then
				ShopSession.promptPurchase(product.key)
			end
		end,
		secondary = if isRunning then {
			text = `EXTEND {ShopValues.robuxText(product, price)}`,
			color = Theme.OUTLINE,
			onClick = buyProduct(product),
		} else nil,
	})
	if isRunning and not canClaim then
		ShopSession.addCountdown(mine.nextClaimAt, function(left)
			Components.setButtonText(button, `Next: {ShopSession.formatDuration(left)}`)
		end)
	end
end

-- Crystal packs ---------------------------------------------------------------------------------

export type PackHighlight = { bonusPercent: number, isBest: boolean, isCovering: boolean }

local function getPackRibbon(highlight: PackHighlight, hasFirstBonus: boolean): Tag?
	if highlight.isCovering then
		return { text = "COVERS IT!", color = Theme.GREEN }
	elseif hasFirstBonus then
		return { text = `{Crystals.FIRST_PURCHASE_MULTIPLIER}x FIRST TIME!`, color = Theme.RED }
	elseif highlight.isBest then
		return { text = "BEST VALUE", color = Theme.RED }
	end
	return nil
end

function RobuxOffers.buildCrystalPackCard(parent: Instance, state, product: Products.DeveloperProduct, order: number, highlight: PackHighlight)
	local hasFirstBonus = ShopValues.isFirstBonusAvailable(state, product)
	local amount = ShopValues.getPackCrystals(state, product)
	local amountLine = if hasFirstBonus
		then `<s>{product.crystals}</s> <b>{Crystals.format(amount)}</b>`
		else `<b>{Crystals.format(amount)}</b>`
	OfferCards.build(parent, {
		layoutOrder = order,
		size = OfferCards.gridCardSize(),
		color = product.color,
		icon = product.icon,
		title = product.displayName,
		lines = { amountLine, ShopValues.describePackUse(state, amount) },
		ribbon = getPackRibbon(highlight, hasFirstBonus),
		cornerTag = if highlight.bonusPercent > 0 then { text = `+{highlight.bonusPercent}% MORE`, color = Theme.YELLOW } else nil,
		priceText = ShopValues.productPriceText(product),
		isHighlighted = highlight.isCovering or (ShopSession.crystalShortfall <= 0 and highlight.isBest),
		onBuy = buyProduct(product),
	})
end

-- The pack on the Deals tab: its first purchase gives double crystals.
function RobuxOffers.buildFirstBonusSpotlight(parent: Instance, order: number, state, pack: Products.DeveloperProduct)
	local amount = ShopValues.getPackCrystals(state, pack)
	OfferCards.build(parent, {
		layoutOrder = order,
		size = OfferCards.wideSize(),
		color = pack.color,
		icon = pack.icon,
		title = `{pack.displayName}: {Crystals.FIRST_PURCHASE_MULTIPLIER}x CRYSTALS!`,
		lines = {
			`Your first one gives <s>{pack.crystals}</s> <b>{Crystals.format(amount)}</b>`,
			ShopValues.describePackUse(state, amount),
		},
		ribbon = { text = "FIRST TIME BONUS", color = Theme.RED },
		priceText = ShopValues.productPriceText(pack),
		isHighlighted = true,
		onBuy = buyProduct(pack),
		secondary = {
			text = "ALL PACKS",
			color = Theme.OUTLINE,
			onClick = function()
				ShopSession.selectTab("Crystals")
			end,
		},
	})
end

-- Game passes -----------------------------------------------------------------------------------

local function getPassLines(gamePass: Products.GamePass, state): { string }
	local lines = { gamePass.description }
	local income = StateController.getIncomePerSecond()
	if gamePass.incomeMultiplier then
		if income > 0 then
			table.insert(lines, ShopValues.describeIncomeBoost(income, gamePass.incomeMultiplier))
		else
			table.insert(lines, `Every pet you ever hatch earns <b>x{gamePass.incomeMultiplier}</b>!`)
		end
	end
	if gamePass.luckBonus then
		table.insert(lines, ShopValues.describeLuckBoost(state, gamePass.luckBonus))
	end
	return lines
end

function RobuxOffers.buildPassCard(parent: Instance, gamePass: Products.GamePass, order: number, state, size: UDim2)
	local isOwned = StateController.hasPass(gamePass.key)
	OfferCards.build(parent, {
		layoutOrder = order,
		size = size,
		color = gamePass.color,
		icon = gamePass.icon,
		title = gamePass.displayName,
		lines = getPassLines(gamePass, state),
		ribbon = if isOwned then { text = "✔ OWNED", color = Theme.GREEN } else { text = "FOREVER", color = Theme.PURPLE },
		priceText = if isOwned then "OWNED" else ShopValues.robuxText(gamePass, ShopValues.passPrice(gamePass)),
		priceColor = if isOwned then Theme.GREY else Theme.GREEN,
		onBuy = if isOwned then nil else buyProduct(gamePass),
		secondary = if gamePass.luckBonus then OfferCards.detailsButton(function()
			OddsPanel.showLuckBoost(gamePass.displayName, gamePass.luckBonus :: number)
		end) else nil,
	})
end

-- Crates, money packs, skips --------------------------------------------------------------------

function RobuxOffers.buildCrateCard(parent: Instance, product: Products.DeveloperProduct, order: number)
	local minimumRarity = Rarities.List[product.minimumRarityOrder or 1]
	OfferCards.build(parent, {
		layoutOrder = order,
		size = OfferCards.gridCardSize(),
		color = if minimumRarity.isRainbow then Theme.PURPLE else minimumRarity.color,
		icon = product.icon,
		title = product.displayName,
		lines = { `Guaranteed <b>{minimumRarity.displayName}+</b> DNA` },
		ribbon = { text = `{minimumRarity.displayName}+`, color = Theme.OUTLINE },
		priceText = ShopValues.productPriceText(product),
		isHighlighted = product.minimumRarityOrder == Rarities.getOrder("Mythic"),
		onBuy = buyProduct(product),
		secondary = dnaOddsButton(product.displayName, product.minimumRarityOrder),
	})
end

-- The Mythic crate on the Deals tab.
function RobuxOffers.buildRarestCrate(parent: Instance, order: number)
	local product = Products.DeveloperProductsByKey.CrateMythic
	OfferCards.build(parent, {
		layoutOrder = order,
		size = OfferCards.wideSize(),
		color = product.color,
		icon = product.icon,
		title = product.displayName,
		lines = { "Guaranteed <b>Mythic or GOD</b> DNA!", "The rarest pets in the game." },
		ribbon = { text = "RAREST", color = Theme.OUTLINE },
		priceText = ShopValues.productPriceText(product),
		onBuy = buyProduct(product),
		secondary = dnaOddsButton(product.displayName, product.minimumRarityOrder),
	})
end

function RobuxOffers.buildMoneyCard(parent: Instance, product: Products.DeveloperProduct, order: number, bonusPercent: number, isBest: boolean)
	OfferCards.build(parent, {
		layoutOrder = order,
		size = OfferCards.gridCardSize(),
		color = product.color,
		icon = product.icon,
		title = product.displayName,
		lines = {
			`<b>{NumberFormat.money(ShopValues.getMoneyPackAmount(product))}</b>`,
			product.description,
		},
		ribbon = if isBest then { text = "BEST VALUE", color = Theme.RED } else nil,
		cornerTag = if bonusPercent > 0 then { text = `+{bonusPercent}% MORE`, color = Theme.YELLOW } else nil,
		priceText = ShopValues.productPriceText(product),
		isHighlighted = isBest,
		onBuy = buyProduct(product),
	})
end

function RobuxOffers.buildSkipIncubator(parent: Instance, order: number)
	local skip = Products.DeveloperProductsByKey.SkipIncubator
	OfferCards.build(parent, {
		layoutOrder = order,
		size = OfferCards.gridCardSize(),
		color = skip.color,
		icon = skip.icon,
		title = skip.displayName,
		lines = { "Hatches the incubator closest to done!", "(Or tap an incubator to use 💎.)" },
		priceText = ShopValues.productPriceText(skip),
		onBuy = buyProduct(skip),
	})
end

return RobuxOffers
