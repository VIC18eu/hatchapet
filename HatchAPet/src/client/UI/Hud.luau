--[[
	Always-visible HUD: menu buttons, money + income, held-DNA hint, and a right-hand
	column with the server event timer, playtime gift, music toggle and fusion timer.
	Where they go depends on the screen (wide PC vs compact touch layout, see below).

	The menu depends on the world: the zoo has the full menu plus a Trade button (trade
	here, or travel to the Trade Plaza); the Trade Plaza only shows what works there
	(pets, index, trading, booth, way home).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Events = require(Shared.Config.Events)
local NumberFormat = require(Shared.Util.NumberFormat)
local PetMath = require(Shared.PetMath)
local Pets = require(Shared.Config.Pets)
local Rewards = require(Shared.Config.Rewards)
local Worlds = require(Shared.Config.Worlds)

local Components = require(script.Parent.Components)
local Layout = require(script.Parent.Layout)
local ShopPanel = require(script.Parent.ShopPanel)
local SoundController = require(script.Parent.Parent.Controllers.SoundController)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Theme)
local UIManager = require(script.Parent.UIManager)

local TRADE_COLOR = Color3.fromRGB(255, 170, 30)

type MenuEntry = {
	key: string,
	text: string,
	icon: string,
	color: Color3,
	panel: string?, -- toggles this UIManager panel...
	onClick: (() -> ())?, -- ...or runs this instead
}

-- Panels of the other world are required lazily, only when their button is pressed.
local function openTravel(worldId: string)
	require(script.Parent.TravelDialog).open(worldId)
end

local MAIN_MENU: { MenuEntry } = {
	{ key = "Shop", panel = "Shop", text = "Shop", icon = "Shop", color = Theme.GREEN },
	{ key = "Index", panel = "Index", text = "Index", icon = "Index", color = Theme.CYAN },
	{ key = "Inventory", panel = "Inventory", text = "Pets", icon = "Pets", color = Theme.ORANGE },
	{ key = "Rewards", panel = "Rewards", text = "Daily", icon = "Rewards", color = Theme.PINK },
	{ key = "Quests", panel = "Quests", text = "Quests", icon = "Quests", color = Theme.YELLOW },
	{ key = "Codes", panel = "Codes", text = "Codes", icon = "Codes", color = Theme.PURPLE },
	-- Trade with players in this server; the list also leads to the Trade Plaza.
	{ key = "Trade", text = "Trade", icon = "Trade", color = TRADE_COLOR, onClick = function()
		require(script.Parent.TradePanel).openPlayersList()
	end },
}

local TRADE_MENU: { MenuEntry } = {
	{ key = "Inventory", panel = "Inventory", text = "Pets", icon = "Pets", color = Theme.ORANGE },
	{ key = "Index", panel = "Index", text = "Index", icon = "Index", color = Theme.CYAN },
	{ key = "Trade", text = "Trade", icon = "Trade", color = TRADE_COLOR, onClick = function()
		require(script.Parent.TradePanel).openPlayersList()
	end },
	{ key = "Booth", text = "Booth", icon = "Booth", color = Theme.PINK, onClick = function()
		require(script.Parent.BoothPanel).open()
	end },
	{ key = "Home", text = "Zoo", icon = "Home", color = Theme.GREEN, onClick = function()
		openTravel("Main")
	end },
}

local MENU_BUTTONS = if Worlds.isTradeWorld() then TRADE_MENU else MAIN_MENU

local Hud = {}

-- Layout -----------------------------------------------------------------------------
--[[
	Two arrangements (Layout.isCompact):
	  wide    (PC)            menu column centre-left, money bottom-left
	  compact (phones/tablets, small windows)
	          menu tiles top-left and money bottom-centre, so the touch thumbstick
	          (bottom-left) and jump button (bottom-right) never sit on top of the HUD
	Both keep the side column (event timer, gift, music, fusion timer) centre-right.
	Sizes are reference pixels (each piece's UIScale adapts them); EDGE is screen pixels.
]]
local EDGE = 12
local MENU_ROW_SIZE = Vector2.new(160, 56)
local MENU_TILE_SIZE = 84
local MENU_TILE_COLUMNS = 3
local MENU_GAP = 8
local MONEY_SIZE = Vector2.new(340, 100)
local SIDE_COLUMN_WIDTH = 380
local SIDE_GAP = 8
local EVENT_LABEL_HEIGHT = 44
local GIFT_SIZE = Vector2.new(150, 60)
local MUSIC_SIZE = Vector2.new(150, 52)
local FUSION_LABEL_SIZE = Vector2.new(240, 34)
local HELD_HINT_SIZE = Vector2.new(620, 32)

local screenGui: ScreenGui
local badges: { [string]: Frame } = {}
local menuFrame: Frame? = nil
local isCompactLayout: boolean? = nil
local moneyContainer: Frame
local moneyLabel: TextLabel
local incomeLabel: TextLabel
local sideColumn: Frame
local eventLabel: TextLabel
local giftButton: TextButton
local heldHint: TextLabel
local fusionLabel: TextLabel

local function onMenuEntryClicked(entry: MenuEntry)
	if entry.onClick then
		entry.onClick()
	elseif entry.panel then
		UIManager.toggle(entry.panel)
	end
end

-- Wide: one labelled button per row. Compact: a grid of square tiles (bigger touch targets).
local function buildMenu(isCompact: boolean): Frame
	local menuSize
	if isCompact then
		local rows = math.ceil(#MENU_BUTTONS / MENU_TILE_COLUMNS)
		menuSize = Vector2.new(
			MENU_TILE_COLUMNS * MENU_TILE_SIZE + (MENU_TILE_COLUMNS - 1) * MENU_GAP,
			rows * MENU_TILE_SIZE + (rows - 1) * MENU_GAP
		)
	else
		menuSize = Vector2.new(MENU_ROW_SIZE.X, #MENU_BUTTONS * MENU_ROW_SIZE.Y + (#MENU_BUTTONS - 1) * MENU_GAP)
	end
	local arrangement = if isCompact
		then Components.create("UIGridLayout", {
			CellSize = UDim2.fromOffset(MENU_TILE_SIZE, MENU_TILE_SIZE),
			CellPadding = UDim2.fromOffset(MENU_GAP, MENU_GAP),
			FillDirectionMaxCells = MENU_TILE_COLUMNS,
			SortOrder = Enum.SortOrder.LayoutOrder,
		})
		else Components.create("UIListLayout", { Padding = UDim.new(0, MENU_GAP), SortOrder = Enum.SortOrder.LayoutOrder })
	local frame = Components.create("Frame", {
		Name = "Menu",
		Size = UDim2.fromOffset(menuSize.X, menuSize.Y),
		Position = if isCompact then UDim2.fromOffset(EDGE, EDGE) else UDim2.new(0, 16, 0.48, 0),
		AnchorPoint = if isCompact then Vector2.zero else Vector2.new(0, 0.5),
		BackgroundTransparency = 1,
		Parent = screenGui,
	}, { arrangement })
	Components.adaptiveScale(frame)
	for order, entry in MENU_BUTTONS do
		local button = Components.button({
			text = entry.text,
			icon = entry.icon,
			color = entry.color,
			size = UDim2.fromOffset(MENU_ROW_SIZE.X, MENU_ROW_SIZE.Y),
			layoutOrder = order,
			isTile = isCompact,
			parent = frame,
			onClick = function()
				onMenuEntryClicked(entry)
			end,
		})
		badges[entry.key] = Components.badge(button)
	end
	return frame
end

local function buildMoney()
	moneyContainer = Components.create("Frame", {
		Name = "Money",
		Size = UDim2.fromOffset(MONEY_SIZE.X, MONEY_SIZE.Y),
		BackgroundTransparency = 1,
		Parent = screenGui,
	})
	Components.adaptiveScale(moneyContainer)
	Components.icon("Money", { Size = UDim2.fromOffset(64, 64), Position = UDim2.fromOffset(0, 0), Parent = moneyContainer })
	moneyLabel = Components.label({
		Name = "Amount",
		Text = "$0",
		Size = UDim2.fromOffset(270, 60),
		Position = UDim2.fromOffset(70, 2),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.MONEY,
		Parent = moneyContainer,
	})
	incomeLabel = Components.label({
		Name = "Income",
		Text = "+$0/s",
		Size = UDim2.fromOffset(270, 30),
		Position = UDim2.fromOffset(74, 64),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.YELLOW,
		Parent = moneyContainer,
	})
end

-- Event timer, gift, music and fusion timer stacked on the right, right-aligned.
local function buildSideColumn()
	local height = EVENT_LABEL_HEIGHT + GIFT_SIZE.Y + MUSIC_SIZE.Y + FUSION_LABEL_SIZE.Y + 3 * SIDE_GAP
	sideColumn = Components.create("Frame", {
		Name = "SideColumn",
		Size = UDim2.fromOffset(SIDE_COLUMN_WIDTH, height),
		Position = UDim2.new(1, -EDGE, 0.45, 0),
		AnchorPoint = Vector2.new(1, 0.5),
		BackgroundTransparency = 1,
		Parent = screenGui,
	}, {
		Components.create("UIListLayout", {
			Padding = UDim.new(0, SIDE_GAP),
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	Components.adaptiveScale(sideColumn)

	eventLabel = Components.label({
		Name = "EventTimer",
		Text = "",
		Size = UDim2.fromOffset(SIDE_COLUMN_WIDTH, EVENT_LABEL_HEIGHT),
		TextXAlignment = Enum.TextXAlignment.Right,
		LayoutOrder = 1,
		Parent = sideColumn,
	})

	giftButton = Components.button({
		text = "",
		icon = "Gift",
		color = Theme.CYAN,
		size = UDim2.fromOffset(GIFT_SIZE.X, GIFT_SIZE.Y),
		layoutOrder = 2,
		parent = sideColumn,
		onClick = function()
			UIManager.open("Rewards")
		end,
	})
	badges.Gift = Components.badge(giftButton)

	local musicButton = Components.button({
		text = "",
		color = Theme.PURPLE,
		size = UDim2.fromOffset(MUSIC_SIZE.X, MUSIC_SIZE.Y),
		layoutOrder = 3,
		parent = sideColumn,
		onClick = function()
			SoundController.setMusicEnabled(not SoundController.isMusicEnabled())
		end,
	})
	local function refreshMusic(isEnabled: boolean)
		Components.setButtonText(musicButton, if isEnabled then "🎵 Music ON" else "🔇 Music OFF")
		Components.setButtonColor(musicButton, if isEnabled then Theme.PURPLE else Theme.GREY)
	end
	SoundController.musicToggled:connect(refreshMusic)
	refreshMusic(SoundController.isMusicEnabled())

	fusionLabel = Components.label({
		Name = "FusionTimer",
		Text = "",
		Size = UDim2.fromOffset(FUSION_LABEL_SIZE.X, FUSION_LABEL_SIZE.Y),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Theme.FUSION,
		Visible = false,
		LayoutOrder = 4,
		Parent = sideColumn,
	})
end

local function updateFusionTimer()
	local state = StateController.get()
	local active = state and state.fusion and state.fusion.active
	fusionLabel.Visible = active ~= nil and active ~= false
	if not active then
		return
	end
	local remaining = active.readyAt - workspace:GetServerTimeNow()
	if remaining <= 0 then
		fusionLabel.Text = "🧪 Fusion READY!"
		fusionLabel.TextColor3 = Theme.GREEN
	else
		fusionLabel.Text = `🧪 Fusion {NumberFormat.duration(remaining)}`
		fusionLabel.TextColor3 = Theme.FUSION
	end
end

local function buildHeldHint()
	heldHint = Components.label({
		Name = "HeldHint",
		Text = "",
		Size = UDim2.fromOffset(HELD_HINT_SIZE.X, HELD_HINT_SIZE.Y),
		AnchorPoint = Vector2.new(0.5, 1),
		Visible = false,
		Parent = screenGui,
	})
	Components.adaptiveScale(heldHint)
end

-- Next playtime gift that is not claimed yet, with seconds remaining (<= 0 means ready).
local function getNextGift(state): (number?, number)
	local playtime = state and state.playtime
	if not playtime then
		return nil, 0
	end
	local elapsed = workspace:GetServerTimeNow() - playtime.sessionStartedAt
	for index, gift in Rewards.PLAYTIME_GIFTS do
		if not table.find(playtime.claimed, index) then
			return index, gift.seconds - elapsed
		end
	end
	return nil, 0
end

local function updateMoney()
	moneyLabel.Text = NumberFormat.money(StateController.getMoney())
	incomeLabel.Text = `+{NumberFormat.moneyPerSecond(StateController.getIncomePerSecond())}`
end

local function updateTimers()
	local now = workspace:GetServerTimeNow()
	local eventId = workspace:GetAttribute("EventId")
	local serverEvent = eventId and Events.ById[eventId]
	if serverEvent then
		local remaining = (workspace:GetAttribute("EventEndsAt") or now) - now
		eventLabel.Text = `🔥 {serverEvent.displayName} {NumberFormat.duration(remaining)}`
		eventLabel.TextColor3 = serverEvent.color
	else
		local remaining = (workspace:GetAttribute("NextEventAt") or now) - now
		eventLabel.Text = `🌙 Event in {NumberFormat.duration(remaining)}`
		eventLabel.TextColor3 = Theme.WHITE
	end

	updateFusionTimer()

	-- The shop badge follows the free shop gift timer, so refresh it here too.
	if badges.Shop then
		badges.Shop.Visible = ShopPanel.hasSomethingNew(StateController.get())
	end

	local giftIndex, giftRemaining = getNextGift(StateController.get())
	giftButton.Visible = giftIndex ~= nil
	if giftIndex then
		Components.setButtonText(giftButton, if giftRemaining <= 0 then "OPEN!" else NumberFormat.duration(giftRemaining))
		badges.Gift.Visible = giftRemaining <= 0
	end
end

local function updateBadges(state)
	local dailyInfo = state.dailyInfo
	local giftIndex, giftRemaining = getNextGift(state)
	local isGiftReady = giftIndex ~= nil and giftRemaining <= 0
	if badges.Rewards then
		badges.Rewards.Visible = (dailyInfo ~= nil and dailyInfo.canClaim) or isGiftReady
	end

	local hasClaimableQuest = false
	for _, entry in state.quests and state.quests.entries or {} do
		if not entry.isClaimed and entry.progress >= entry.target then
			hasClaimableQuest = true
		end
	end
	if badges.Quests then
		badges.Quests.Visible = hasClaimableQuest
	end
end

-- During the tutorial the Tutorial module gives all the directions instead.
local function updateHeldHint(state)
	local heldDna = state.heldDna
	if heldDna and state.tutorialCompleted then
		local rarity = PetMath.getRarityOf(heldDna.petId)
		heldHint.Text = `🧬 Holding <font color="#{rarity.color:ToHex()}">{Pets.get(heldDna.petId).displayName}</font> DNA - put it in an incubator!`
		heldHint.Visible = true
	else
		heldHint.Visible = false
	end
end

-- Places every HUD piece for the current screen; rebuilds the menu when the mode changes.
local function applyLayout()
	local isCompact = Layout.isCompact()
	if isCompact ~= isCompactLayout then
		isCompactLayout = isCompact
		if menuFrame then
			menuFrame:Destroy()
		end
		menuFrame = buildMenu(isCompact)
		local state = StateController.get()
		if state then
			updateBadges(state)
		end
	end

	if isCompact then
		moneyContainer.AnchorPoint = Vector2.new(0.5, 1)
		moneyContainer.Position = UDim2.new(0.5, 0, 1, -EDGE)
	else
		moneyContainer.AnchorPoint = Vector2.new(0, 1)
		moneyContainer.Position = UDim2.new(0, 16, 1, -16)
	end
	-- Compact: the hint sits right above the money (both bottom-centre).
	local moneyHeight = MONEY_SIZE.Y * Layout.fitScale(MONEY_SIZE, 8)
	local hintBottom = if isCompact then EDGE + moneyHeight + 4 else 96
	heldHint.Position = UDim2.new(0.5, 0, 1, -hintBottom)

	-- Compact screens: windows open beside the menu (so it stays usable) and cover the
	-- rest of the HUD, which is hidden meanwhile instead of peeking out behind them.
	local menu = menuFrame :: Frame
	local menuScale = menu:FindFirstChildOfClass("UIScale")
	local menuRight = EDGE + menu.Size.X.Offset * (if menuScale then menuScale.Scale else 1) + MENU_GAP
	Layout.setReserve("Left", "HudMenu", if isCompact then menuRight else 0)
	local isCoveredByWindow = isCompact and UIManager.isAnyOpen()
	sideColumn.Visible = not isCoveredByWindow
	moneyContainer.Visible = not isCoveredByWindow
end

function Hud.start()
	screenGui = Components.screenGui("Hud", 1)
	buildMoney()
	buildSideColumn()
	buildHeldHint()
	applyLayout()
	Layout.changed:connect(applyLayout)
	UIManager.changed:connect(applyLayout)

	StateController.moneyChanged:connect(updateMoney)
	StateController.observe(function(state)
		updateBadges(state)
		updateHeldHint(state)
	end)
	updateMoney()

	local elapsed = 0
	RunService.Heartbeat:Connect(function(deltaTime)
		elapsed += deltaTime
		if elapsed >= 0.5 then
			elapsed = 0
			updateTimers()
		end
	end)
	updateTimers()
end

return Hud
