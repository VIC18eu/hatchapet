--[[
	Always-visible HUD: menu buttons, money + income, the crystal balance (tap it to buy
	more), held-DNA hint, and a right-hand column with the server event timer, playtime
	gift, music toggle and fusion timer. Hovering the event timer (or tapping it on touch
	screens) shows what the event does. The income line shows the friend bonus.
	Where they go depends on the screen (wide PC vs compact touch layout, see below).

	The menu depends on the world: the zoo has the full menu plus a Trade button (trade
	here, or travel to the Trade Plaza); the Trade Plaza only shows what works there
	(pets, index, trading, booth, way home).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Crystals = require(Shared.Config.Crystals)
local Economy = require(Shared.Config.Economy)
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

local achievementsById = {}
for _, achievement in Rewards.ACHIEVEMENTS do
	achievementsById[achievement.id] = achievement
end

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
	  wide    (PC)            menu column centre-left, wallet bottom-right
	  compact (phones/tablets, small windows)
	          menu tiles top-left, wallet bottom-right just left of the touch jump
	          button, so neither touch control (thumbstick bottom-left, jump
	          bottom-right) ever sits on top of the HUD
	The wallet is the money with the crystal balance right above it, right-aligned.
	Both keep the side column (event timer, gift, music, fusion timer) centre-right.
	Sizes are reference pixels (each piece's UIScale adapts them); EDGE is screen pixels.
]]
local EDGE = 12
local MENU_ROW_SIZE = Vector2.new(160, 56)
local MENU_TILE_SIZE = 84
local MENU_TILE_COLUMNS = 3
local MENU_GAP = 8
local MONEY_SIZE = Vector2.new(340, 100)
local CRYSTAL_SIZE = Vector2.new(210, 50)
local CRYSTAL_GAP = 4
-- Roblox's touch jump button (TouchGui): its width from the right edge, small and normal.
local SMALL_TOUCH_SCREEN = 500
local JUMP_BUTTON_RESERVE_SMALL = 100
local JUMP_BUTTON_RESERVE = 180
local SIDE_COLUMN_WIDTH = 380
local SIDE_GAP = 8
local EVENT_LABEL_HEIGHT = 44
local EVENT_TOOLTIP_WIDTH = 320
local EVENT_TOOLTIP_TOUCH_SECONDS = 4
local NEXT_EVENT_DESCRIPTION = "A random server event starts soon: more luck, more money, faster hatching or wild weather with new mutations!"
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
local crystalContainer: Frame
local crystalButton: TextButton
local sideColumn: Frame
local eventLabel: TextLabel
local eventTooltip: Frame
local eventTooltipTitle: TextLabel
local eventTooltipText: TextLabel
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
	-- Right-aligned (it lives in the bottom-right corner): amount, then the icon.
	Components.icon("Money", { Size = UDim2.fromOffset(64, 64), Position = UDim2.new(1, -64, 0, 0), Parent = moneyContainer })
	moneyLabel = Components.label({
		Name = "Amount",
		Text = "$0",
		Size = UDim2.fromOffset(270, 60),
		Position = UDim2.new(1, -340, 0, 2),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Theme.MONEY,
		Parent = moneyContainer,
	})
	incomeLabel = Components.label({
		Name = "Income",
		Text = "+$0/s",
		Size = UDim2.fromOffset(270, 30),
		Position = UDim2.new(1, -344, 0, 64),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Theme.YELLOW,
		Parent = moneyContainer,
	})
end

-- Crystal balance: tapping it opens the crystal packs (in the zoo, where the shop is).
local function buildCrystals()
	crystalContainer = Components.create("Frame", {
		Name = "Crystals",
		Size = UDim2.fromOffset(CRYSTAL_SIZE.X, CRYSTAL_SIZE.Y),
		BackgroundTransparency = 1,
		Parent = screenGui,
	})
	Components.adaptiveScale(crystalContainer)
	crystalButton = Components.button({
		text = "0",
		icon = "Crystal",
		color = Theme.darken(Theme.CRYSTAL, 0.25),
		size = UDim2.fromScale(1, 1),
		parent = crystalContainer,
		onClick = function()
			if not Worlds.isTradeWorld() then
				ShopPanel.openTab("Crystals")
			end
		end,
	})
end

local function wrappedText(properties: { [string]: any }): TextLabel
	local label = Components.label(properties)
	label.TextScaled = false
	label.TextWrapped = true
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.TextXAlignment = Enum.TextXAlignment.Left
	return label
end

-- Card under the event timer describing the running (or next) event.
-- Mouse: shown while hovering the timer. Touch: a tap shows it for a few seconds.
local function buildEventTooltip()
	eventTooltip = Components.create("Frame", {
		Name = "EventTooltip",
		Size = UDim2.fromOffset(EVENT_TOOLTIP_WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.new(1, 0, 1, 4),
		AnchorPoint = Vector2.new(1, 0),
		BackgroundColor3 = Theme.PANEL,
		Visible = false,
		Parent = eventLabel,
	}, {
		Components.corner(10),
		Components.stroke(3),
		Components.padding(10),
		Components.create("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	eventTooltipTitle = wrappedText({ Size = UDim2.fromScale(1, 0), TextSize = 24, LayoutOrder = 1, Parent = eventTooltip })
	eventTooltipText = wrappedText({
		Size = UDim2.fromScale(1, 0),
		TextSize = 20,
		TextColor3 = Theme.TEXT_DARK,
		LayoutOrder = 2,
		Parent = eventTooltip,
	})

	local touchToken = 0
	eventLabel.MouseEnter:Connect(function()
		eventTooltip.Visible = true
	end)
	eventLabel.MouseLeave:Connect(function()
		eventTooltip.Visible = false
	end)
	eventLabel.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		touchToken += 1
		local token = touchToken
		eventTooltip.Visible = not eventTooltip.Visible
		task.delay(EVENT_TOOLTIP_TOUCH_SECONDS, function()
			if touchToken == token then
				eventTooltip.Visible = false
			end
		end)
	end)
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
		-- Above the gift button, so the tooltip hanging below the label covers it.
		ZIndex = 2,
		Parent = sideColumn,
	})
	buildEventTooltip()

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

-- One line for every fusion slot: how many are ready, else the next one to finish
-- (in that slot's colour, the same as its ring on the machine).
local function updateFusionTimer()
	local state = StateController.get()
	local slots = state and state.fusion and state.fusion.slots or {}
	local now = workspace:GetServerTimeNow()
	local readyCount, runningCount = 0, 0
	local soonestReadyAt, soonestSlot = math.huge, nil
	for index, active in slots do
		if active then
			if now >= active.readyAt then
				readyCount += 1
			else
				runningCount += 1
				if active.readyAt < soonestReadyAt then
					soonestReadyAt, soonestSlot = active.readyAt, index
				end
			end
		end
	end
	fusionLabel.Visible = readyCount + runningCount > 0
	if readyCount > 0 then
		fusionLabel.Text = if readyCount == 1 then "🧪 Fusion READY!" else `🧪 {readyCount} fusions READY!`
		fusionLabel.TextColor3 = Theme.GREEN
	elseif soonestSlot then
		local extra = if runningCount > 1 then ` (+{runningCount - 1})` else ""
		fusionLabel.Text = `🧪 Fusion {NumberFormat.duration(soonestReadyAt - now)}{extra}`
		local slotConfig = Crystals.FUSION_SLOTS[soonestSlot]
		fusionLabel.TextColor3 = if slotConfig then slotConfig.color else Theme.FUSION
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
	local crystalsText = Crystals.formatAmount(StateController.getCrystals())
	Components.setButtonText(crystalButton, if Worlds.isTradeWorld() then crystalsText else `{crystalsText}  ➕`)
	local incomeText = `+{NumberFormat.moneyPerSecond(StateController.getIncomePerSecond())}`
	if StateController.getFriendsInServer() > 0 then
		local percent = math.round(Economy.FRIEND_INCOME_BONUS * 100)
		incomeText ..= ` <font color="#{Theme.CYAN:ToHex()}">👥+{percent}%</font>`
	end
	incomeLabel.Text = incomeText
end

local function updateTimers()
	local now = workspace:GetServerTimeNow()
	local eventId = workspace:GetAttribute("EventId")
	local serverEvent = eventId and Events.ById[eventId]
	if serverEvent then
		local remaining = (workspace:GetAttribute("EventEndsAt") or now) - now
		eventLabel.Text = `🔥 {serverEvent.displayName} {NumberFormat.duration(remaining)}`
		eventLabel.TextColor3 = serverEvent.color
		eventTooltipTitle.Text = serverEvent.displayName
		eventTooltipTitle.TextColor3 = serverEvent.color
		eventTooltipText.Text = serverEvent.description
	else
		local remaining = (workspace:GetAttribute("NextEventAt") or now) - now
		eventLabel.Text = `🌙 Event in {NumberFormat.duration(remaining)}`
		eventLabel.TextColor3 = Theme.WHITE
		eventTooltipTitle.Text = "NEXT EVENT"
		eventTooltipTitle.TextColor3 = Theme.CYAN
		eventTooltipText.Text = NEXT_EVENT_DESCRIPTION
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
	local quests = state.quests
	for _, period in { quests and quests.daily, quests and quests.weekly } do
		if period.canClaimBonus then
			hasClaimableQuest = true
		end
		for _, entry in period.entries do
			if not entry.isClaimed and entry.progress >= entry.target then
				hasClaimableQuest = true
			end
		end
	end
	for achievementId, progress in quests and quests.achievements or {} do
		local achievement = achievementsById[achievementId]
		local nextTier = achievement and achievement.tiers[progress.claimedTiers + 1]
		if nextTier and progress.value >= nextTier.target then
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

	-- Wallet in the bottom-right corner: money, with the crystal balance on top of it.
	local moneyScale = Layout.fitScale(MONEY_SIZE, 8)
	local moneyHeight = MONEY_SIZE.Y * moneyScale
	local crystalHeight = CRYSTAL_SIZE.Y * Layout.fitScale(CRYSTAL_SIZE, 8)
	local walletRight = 16
	local walletBottom = 16
	if isCompact then
		local screenSize = Layout.getSafeSize()
		local isSmallScreen = math.min(screenSize.X, screenSize.Y) <= SMALL_TOUCH_SCREEN
		walletRight = if Layout.isTouchPrimary()
			then (if isSmallScreen then JUMP_BUTTON_RESERVE_SMALL else JUMP_BUTTON_RESERVE)
			else EDGE
		walletBottom = EDGE
	end
	moneyContainer.AnchorPoint = Vector2.new(1, 1)
	moneyContainer.Position = UDim2.new(1, -walletRight, 1, -walletBottom)
	crystalContainer.AnchorPoint = Vector2.new(1, 1)
	crystalContainer.Position = UDim2.new(1, -walletRight, 1, -(walletBottom + moneyHeight + CRYSTAL_GAP))
	-- The held-DNA hint (bottom-centre) stays above the wallet's height, clear of it.
	local hintBottom = walletBottom + moneyHeight + CRYSTAL_GAP + crystalHeight + 4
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
	crystalContainer.Visible = not isCoveredByWindow
end

function Hud.start()
	screenGui = Components.screenGui("Hud", 1)
	buildMoney()
	buildCrystals()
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
