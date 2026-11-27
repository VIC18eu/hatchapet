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

	This module opens the shop and keeps it up to date; the rest lives in UI/Shop:
	  ShopTabs       what each tab shows
	  RobuxOffers    cards bought with Robux (packs, passes, crates, the free gift)
	  CrystalOffers  cards bought with crystals (deal of the day, boosts, fusion slots)
	  OfferCards     the offer card itself and the tab layout blocks
	  ShopValues     prices and what each offer is worth to this player
	  ShopSession    state shared while the shop is open (tab, confirmations, timers)
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Crystals = require(Shared.Config.Crystals)
local Products = require(Shared.Config.Products)

local Components = require(script.Parent.Components)
local Notifications = require(script.Parent.Notifications)
local PanelWidgets = require(script.Parent.PanelWidgets)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Theme)
local UIManager = require(script.Parent.UIManager)
local ShopSession = require(script.Parent.Shop.ShopSession)
local ShopTabs = require(script.Parent.Shop.ShopTabs)
local ShopValues = require(script.Parent.Shop.ShopValues)

local PANEL_NAME = "Shop"
local TAB_BAR_HEIGHT = 54
-- Show the starter pack once per session, a little while after the tutorial.
local STARTER_POPUP_DELAY_SECONDS = 45

local TABS = {
	{ key = "Featured", text = "⭐ DEALS", color = Theme.PINK },
	{ key = "Crystals", text = "💎 CRYSTALS", color = Theme.CRYSTAL },
	{ key = "Boosts", text = "⚡ BOOSTS", color = Theme.ORANGE },
	{ key = "Crates", text = "🧬 CRATES", color = Theme.PURPLE },
	{ key = "Passes", text = "🎫 PASSES", color = Theme.YELLOW },
	{ key = "Money", text = "💰 MONEY", color = Theme.GREEN },
	{ key = "Upgrades", text = "⬆️ UPGRADES", color = Theme.CYAN },
}

local ShopPanel = {}

local hasShownStarterPopup = false

-- Redraws the active tab (only while the shop is open).
local function render()
	local state = StateController.get()
	if not state or not UIManager.isOpen(PANEL_NAME) then
		return
	end
	ShopSession.clearCountdowns()
	Components.clearChildren(ShopSession.listView, { "UICorner", "UIPadding", "UIListLayout" })
	ShopTabs.renderActive(state)
end

local function onTabSelected(tabKey: string)
	if tabKey ~= ShopSession.activeTab then
		ShopSession.cancelConfirmation()
	end
	ShopSession.activeTab = tabKey
	render()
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
	return ShopValues.getGiftSecondsLeft(state) <= 0
		or ShopValues.isStarterPackAvailable(state)
		or (crystalShop ~= nil and crystalShop.mine.canClaim)
		or (crystalShop ~= nil and not crystalShop.deal.isBought and ShopSession.seenDealDay ~= today)
end

function ShopPanel.openTab(tabKey: string)
	if tabKey ~= "Crystals" then
		ShopSession.crystalShortfall = 0
	end
	UIManager.open(PANEL_NAME)
	ShopSession.selectTab(tabKey)
end

-- Opens the crystal packs, highlighting the cheapest one that covers `missing` crystals.
function ShopPanel.openCrystals(missing: number?)
	ShopSession.crystalShortfall = missing or 0
	if ShopSession.crystalShortfall > 0 then
		Notifications.toast(`You need {Crystals.format(ShopSession.crystalShortfall)} more!`, "info")
	end
	UIManager.open(PANEL_NAME)
	ShopSession.selectTab("Crystals")
end

-- "R$ 29" (dashboard price when known) or "SOON" for any product or game pass key.
function ShopPanel.getRobuxPriceText(key: string): string
	local product = Products.DeveloperProductsByKey[key]
	if product then
		return ShopValues.productPriceText(product)
	end
	local gamePass = Products.GamePassesByKey[key]
	if gamePass then
		return ShopValues.robuxText(gamePass, ShopValues.passPrice(gamePass))
	end
	return "SOON"
end

-- Lifecycle ----------------------------------------------------------------------------------

local function scheduleStarterPopup()
	task.delay(STARTER_POPUP_DELAY_SECONDS, function()
		local state = StateController.get()
		if hasShownStarterPopup or not state or not state.tutorialCompleted or not ShopValues.isStarterPackAvailable(state) then
			return
		end
		if UIManager.isAnyOpen() then
			return
		end
		hasShownStarterPopup = true
		ShopPanel.openTab("Featured")
	end)
end

-- Every second while open: tick the timers on screen, and redraw once when one reaches zero
-- (or when a crystal confirmation runs out, so its button goes back to normal).
local function runTimerLoop()
	while true do
		task.wait(1)
		if UIManager.isOpen(PANEL_NAME) then
			local hasConfirmationExpired = ShopSession.expireConfirmation()
			local hasCountdownExpired = ShopSession.tickCountdowns()
			if hasConfirmationExpired or hasCountdownExpired then
				render()
			end
		end
	end
end

function ShopPanel.start()
	local window = UIManager.createWindow({ name = PANEL_NAME, title = "SHOP", icon = "Shop", color = Theme.PINK, size = Vector2.new(920, 600) })
	ShopSession.render = render
	ShopSession.openCrystals = ShopPanel.openCrystals
	ShopSession.selectTab = PanelWidgets.tabs(window.content, TABS, onTabSelected)
	ShopSession.listView = PanelWidgets.scrollList(window.content, TAB_BAR_HEIGHT)

	window.opened:connect(render)
	window.closed:connect(function()
		ShopSession.crystalShortfall = 0
		ShopSession.cancelConfirmation()
	end)
	StateController.changed:connect(render)
	ShopSession.selectTab("Featured")

	task.spawn(runTimerLoop)
	scheduleStarterPopup()
end

return ShopPanel
