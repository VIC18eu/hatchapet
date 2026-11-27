--[[
	ShopTabs: what each shop tab shows, top to bottom.

	  Featured  - starter pack, free gift, deal of the day, crystal mine, a spotlight
	              pack, the next money pass and the rarest crate
	  Crystals  - crystal packs (the one that covers a shortfall is highlighted)
	  Boosts    - crystal items and the next fusion slot
	  Crates    - DNA crates (hidden where paid random items are restricted)
	  Passes    - game passes
	  Money     - money packs
	  Upgrades  - in-game money upgrades (luck, incubators, pen) and skips
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Crystals = require(Shared.Config.Crystals)
local Economy = require(Shared.Config.Economy)
local NumberFormat = require(Shared.Util.NumberFormat)
local Products = require(Shared.Config.Products)

local StateController = require(script.Parent.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Parent.Theme)
local CrystalOffers = require(script.Parent.CrystalOffers)
local OfferCards = require(script.Parent.OfferCards)
local RobuxOffers = require(script.Parent.RobuxOffers)
local ShopSession = require(script.Parent.ShopSession)
local ShopValues = require(script.Parent.ShopValues)

-- The Featured tab offers the first of these money passes the player doesn't own yet.
local FEATURED_PASS_KEYS = { "DoubleMoney", "VIP" }

local ShopTabs = {}

-- Featured --------------------------------------------------------------------------------------

local function renderFeatured(state)
	local listView = ShopSession.listView
	local order = 0
	local function nextOrder(): number
		order += 1
		return order
	end
	ShopSession.seenDealDay = workspace:GetServerTimeNow() // Crystals.DAY_SECONDS

	if ShopValues.isStarterPackAvailable(state) then
		RobuxOffers.buildStarterPack(listView, nextOrder())
	end
	RobuxOffers.buildFreeGift(listView, nextOrder(), state)
	CrystalOffers.buildDailyDeal(listView, nextOrder(), state)
	RobuxOffers.buildCrystalMine(listView, nextOrder(), state, ShopValues.getCheapestPack())

	local spotlight = ShopValues.getSpotlightPack(state)
	if spotlight then
		RobuxOffers.buildFirstBonusSpotlight(listView, nextOrder(), state, spotlight)
	end
	for _, key in FEATURED_PASS_KEYS do
		if not StateController.hasPass(key) then
			RobuxOffers.buildPassCard(listView, Products.GamePassesByKey[key], nextOrder(), state, OfferCards.wideSize())
			break
		end
	end
	if not ShopValues.isRestricted(state) then
		RobuxOffers.buildRarestCrate(listView, nextOrder())
	end
end

-- Crystals and Boosts ---------------------------------------------------------------------------

local function renderCrystals(state)
	OfferCards.balanceBar(1)
	RobuxOffers.buildCrystalMine(ShopSession.listView, 2, state, ShopValues.getCheapestPack())
	OfferCards.sectionTitle(3, "💎 CRYSTAL PACKS  ·  your first of each pack is DOUBLED")
	local grid = OfferCards.gridSection(4)
	local bonuses, bestKey = ShopValues.getCrystalPackValues()
	local shortfall = ShopSession.crystalShortfall
	local covering = if shortfall > 0 then ShopValues.getCoveringPack(state, shortfall) else nil
	for order, product in ShopValues.getCrystalPacks() do
		RobuxOffers.buildCrystalPackCard(grid, state, product, order, {
			bonusPercent = bonuses[product.key] or 0,
			isBest = product.key == bestKey,
			isCovering = covering ~= nil and covering.key == product.key,
		})
	end
	OfferCards.sectionTitle(5, "Crystals speed up incubators & fusions, unlock fusion slots and buy boosts.")
end

local function renderBoosts(state)
	OfferCards.balanceBar(1)
	CrystalOffers.buildDailyDeal(ShopSession.listView, 2, state)
	OfferCards.sectionTitle(3, "⚡ SPEND CRYSTALS")
	local grid = OfferCards.gridSection(4)
	local order = 0
	for _, item in Crystals.SHOP_ITEMS do
		if not CrystalOffers.isItemHidden(state, item) then
			order += 1
			CrystalOffers.buildShopItemCard(grid, state, item, order)
		end
	end
	CrystalOffers.buildFusionSlotCard(grid, state, order + 1)
end

-- Robux catalogues ------------------------------------------------------------------------------

local function renderCrates(state)
	if ShopValues.isRestricted(state) then
		OfferCards.unavailableNote(1, "Crates are not available in your region.")
		return
	end
	local grid = OfferCards.gridSection(1)
	-- Config order (most expensive first): the big crates set the reference for the smaller ones.
	for order, product in Products.DeveloperProducts do
		if product.category == "Crate" then
			RobuxOffers.buildCrateCard(grid, product, order)
		end
	end
end

local function renderPasses(state)
	local grid = OfferCards.gridSection(1)
	for order, gamePass in Products.GamePasses do
		local isHiddenLuckPass = gamePass.luckBonus ~= nil and ShopValues.isRestricted(state)
		if not isHiddenLuckPass then
			RobuxOffers.buildPassCard(grid, gamePass, order, state, OfferCards.gridCardSize())
		end
	end
end

local function renderMoney()
	local grid = OfferCards.gridSection(1)
	local bonuses, bestKey = ShopValues.getMoneyPackValues()
	for order, product in Products.DeveloperProducts do
		if product.category == "Money" then
			RobuxOffers.buildMoneyCard(grid, product, order, bonuses[product.key] or 0, product.key == bestKey)
		end
	end
end

-- Upgrades --------------------------------------------------------------------------------------

type Upgrade = {
	color: Color3,
	icon: string,
	title: string,
	lines: { string },
	cost: number?, -- nil once maxed
	remoteName: string,
}

-- An in-game upgrade bought with money: green when affordable, grey otherwise or when maxed.
local function buildUpgradeCard(grid: Instance, order: number, upgrade: Upgrade)
	local cost = upgrade.cost
	local priceText = if cost then NumberFormat.money(cost) else "MAXED"
	local canAfford = cost ~= nil and StateController.getMoney() >= cost
	OfferCards.build(grid, {
		layoutOrder = order,
		size = OfferCards.gridCardSize(),
		color = upgrade.color,
		icon = upgrade.icon,
		title = upgrade.title,
		lines = upgrade.lines,
		priceText = priceText,
		priceColor = if canAfford then Theme.GREEN else Theme.GREY,
		onBuy = function()
			ShopSession.invokeAndReport(upgrade.remoteName)
		end,
	})
end

local function renderUpgrades(state)
	local grid = OfferCards.gridSection(1)
	buildUpgradeCard(grid, 1, {
		color = Theme.GREEN,
		icon = "🍀",
		title = `Luck Lv {state.luckLevel}/{Economy.LUCK_MAX_LEVEL}`,
		lines = { "Rarer DNA from every spin!", `Now x{string.format("%.2f", state.luckFactor or 1)}` },
		cost = Economy.getLuckUpgradeCost(state.luckLevel),
		remoteName = "BuyLuckUpgrade",
	})
	buildUpgradeCard(grid, 2, {
		color = Theme.PINK,
		icon = "🥚",
		title = `Incubators {state.incubatorCount}/{Economy.INCUBATOR_MAX_COUNT}`,
		lines = { "Hatch more pets at once!", "Or buy any one at your plot." },
		cost = Economy.getIncubatorCost(state.incubatorCount),
		remoteName = "BuyIncubator",
	})
	buildUpgradeCard(grid, 3, {
		color = Theme.ORANGE,
		icon = "🐾",
		title = `Pen {state.penCapacity}/{Economy.PEN_MAX_CAPACITY}`,
		lines = { "+1 pet slot in your pen.", "More pets = more money!" },
		cost = Economy.getPenExpansionCost(state.penCapacity),
		remoteName = "BuyPenExpansion",
	})
	CrystalOffers.buildFusionSlotCard(grid, state, 4)
	RobuxOffers.buildSkipIncubator(grid, 5)
end

-- Public ----------------------------------------------------------------------------------------

local RENDERERS: { [string]: (state: any) -> () } = {
	Featured = renderFeatured,
	Crystals = renderCrystals,
	Boosts = renderBoosts,
	Crates = renderCrates,
	Passes = renderPasses,
	Money = renderMoney,
	Upgrades = renderUpgrades,
}

-- Draws the active tab's cards into the (already cleared) list.
function ShopTabs.renderActive(state)
	RENDERERS[ShopSession.activeTab](state)
end

return ShopTabs
