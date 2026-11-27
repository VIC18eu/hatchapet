--[[
	HudMenu: the HUD's menu buttons and their badges.

	The menu depends on the world: the zoo has the full menu plus a Trade button (trade
	here, or travel to the Trade Plaza); the Trade Plaza only shows what works there
	(pets, index, trading, booth, way home).
	Wide screens get one labelled button per row (centre-left); compact screens a grid of
	square tiles in the top-left corner (bigger touch targets).
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Rewards = require(Shared.Config.Rewards)
local Worlds = require(Shared.Config.Worlds)

local Components = require(script.Parent.Parent.Components)
local ShopPanel = require(script.Parent.Parent.ShopPanel)
local StateController = require(script.Parent.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Parent.Theme)
local UIManager = require(script.Parent.Parent.UIManager)
local HudSession = require(script.Parent.HudSession)

local TRADE_COLOR = Color3.fromRGB(255, 170, 30)
local ROW_SIZE = Vector2.new(160, 56)
local TILE_SIZE = 84
local TILE_COLUMNS = 3

local HudMenu = {
	GAP = 8,
}

local GAP = HudMenu.GAP

type MenuEntry = {
	key: string,
	text: string,
	icon: string,
	color: Color3,
	panel: string?, -- toggles this UIManager panel...
	onClick: (() -> ())?, -- ...or runs this instead
}

-- Panels of the other world are required lazily, only when their button is pressed.
local UI = script.Parent.Parent

local function openTradePlayers()
	require(UI.TradePanel).openPlayersList()
end

local function openBooth()
	require(UI.BoothPanel).open()
end

local function travelHome()
	require(UI.TravelDialog).open("Main")
end

local MAIN_MENU: { MenuEntry } = {
	{ key = "Shop", panel = "Shop", text = "Shop", icon = "Shop", color = Theme.GREEN },
	{ key = "Index", panel = "Index", text = "Index", icon = "Index", color = Theme.CYAN },
	{ key = "Inventory", panel = "Inventory", text = "Pets", icon = "Pets", color = Theme.ORANGE },
	{ key = "Rewards", panel = "Rewards", text = "Daily", icon = "Rewards", color = Theme.PINK },
	{ key = "Quests", panel = "Quests", text = "Quests", icon = "Quests", color = Theme.YELLOW },
	{ key = "Codes", panel = "Codes", text = "Codes", icon = "Codes", color = Theme.PURPLE },
	-- Trade with players in this server; the list also leads to the Trade Plaza.
	{ key = "Trade", text = "Trade", icon = "Trade", color = TRADE_COLOR, onClick = openTradePlayers },
}

local TRADE_MENU: { MenuEntry } = {
	{ key = "Inventory", panel = "Inventory", text = "Pets", icon = "Pets", color = Theme.ORANGE },
	{ key = "Index", panel = "Index", text = "Index", icon = "Index", color = Theme.CYAN },
	{ key = "Trade", text = "Trade", icon = "Trade", color = TRADE_COLOR, onClick = openTradePlayers },
	{ key = "Booth", text = "Booth", icon = "Booth", color = Theme.PINK, onClick = openBooth },
	{ key = "Home", text = "Zoo", icon = "Home", color = Theme.GREEN, onClick = travelHome },
}

local MENU_BUTTONS = if Worlds.isTradeWorld() then TRADE_MENU else MAIN_MENU

local achievementsById = {}
for _, achievement in Rewards.ACHIEVEMENTS do
	achievementsById[achievement.id] = achievement
end

local function onEntryClicked(entry: MenuEntry)
	if entry.onClick then
		entry.onClick()
	elseif entry.panel then
		UIManager.toggle(entry.panel)
	end
end

-- Building --------------------------------------------------------------------------------------

local function getMenuSize(isCompact: boolean): Vector2
	local count = #MENU_BUTTONS
	if not isCompact then
		return Vector2.new(ROW_SIZE.X, count * ROW_SIZE.Y + (count - 1) * GAP)
	end
	local rows = math.ceil(count / TILE_COLUMNS)
	return Vector2.new(TILE_COLUMNS * TILE_SIZE + (TILE_COLUMNS - 1) * GAP, rows * TILE_SIZE + (rows - 1) * GAP)
end

local function createArrangement(isCompact: boolean): Instance
	if isCompact then
		return Components.create("UIGridLayout", {
			CellSize = UDim2.fromOffset(TILE_SIZE, TILE_SIZE),
			CellPadding = UDim2.fromOffset(GAP, GAP),
			FillDirectionMaxCells = TILE_COLUMNS,
			SortOrder = Enum.SortOrder.LayoutOrder,
		})
	end
	return Components.create("UIListLayout", { Padding = UDim.new(0, GAP), SortOrder = Enum.SortOrder.LayoutOrder })
end

-- Builds the menu for this kind of screen (the HUD rebuilds it when the kind changes).
function HudMenu.build(isCompact: boolean): Frame
	local menuSize = getMenuSize(isCompact)
	local frame = Components.create("Frame", {
		Name = "Menu",
		Size = UDim2.fromOffset(menuSize.X, menuSize.Y),
		Position = if isCompact then UDim2.fromOffset(HudSession.EDGE, HudSession.EDGE) else UDim2.new(0, 16, 0.48, 0),
		AnchorPoint = if isCompact then Vector2.zero else Vector2.new(0, 0.5),
		BackgroundTransparency = 1,
		Parent = HudSession.screenGui,
	}, { createArrangement(isCompact) })
	Components.adaptiveScale(frame)
	for order, entry in MENU_BUTTONS do
		local button = Components.button({
			text = entry.text,
			icon = entry.icon,
			color = entry.color,
			size = UDim2.fromOffset(ROW_SIZE.X, ROW_SIZE.Y),
			layoutOrder = order,
			isTile = isCompact,
			parent = frame,
			onClick = function()
				onEntryClicked(entry)
			end,
		})
		HudSession.badges[entry.key] = Components.badge(button)
	end
	return frame
end

-- Badges ----------------------------------------------------------------------------------------

local function hasClaimableQuest(quests): boolean
	for _, period in { quests and quests.daily, quests and quests.weekly } do
		if period.canClaimBonus then
			return true
		end
		for _, entry in period.entries do
			if not entry.isClaimed and entry.progress >= entry.target then
				return true
			end
		end
	end
	for achievementId, progress in quests and quests.achievements or {} do
		local achievement = achievementsById[achievementId]
		local nextTier = achievement and achievement.tiers[progress.claimedTiers + 1]
		if nextTier and progress.value >= nextTier.target then
			return true
		end
	end
	return false
end

-- Daily: a daily reward or playtime gift to claim. Quests: a quest, bonus or achievement.
function HudMenu.refreshBadges(state)
	local badges = HudSession.badges
	local giftIndex, giftRemaining = HudSession.getNextGift(state)
	local isGiftReady = giftIndex ~= nil and giftRemaining <= 0
	if badges.Rewards then
		badges.Rewards.Visible = (state.dailyInfo ~= nil and state.dailyInfo.canClaim) or isGiftReady
	end
	if badges.Quests then
		badges.Quests.Visible = hasClaimableQuest(state.quests)
	end
end

-- The shop badge follows the free shop gift timer, so it is refreshed with the timers.
function HudMenu.refreshShopBadge()
	local badge = HudSession.badges.Shop
	if badge then
		badge.Visible = ShopPanel.hasSomethingNew(StateController.get())
	end
end

return HudMenu
