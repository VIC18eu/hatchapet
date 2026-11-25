--[[
	Always-visible HUD: menu buttons (left), money + income (bottom-left),
	server event timer (bottom-right), playtime gift (right), held-DNA hint (bottom),
	running fusion timer (right).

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

local badges: { [string]: Frame } = {}
local moneyLabel: TextLabel
local incomeLabel: TextLabel
local eventLabel: TextLabel
local giftButton: TextButton
local heldHint: TextLabel
local fusionLabel: TextLabel

local function buildMenu(screenGui: ScreenGui)
	local column = Components.create("Frame", {
		Name = "Menu",
		Size = UDim2.fromOffset(160, #MENU_BUTTONS * 64),
		Position = UDim2.new(0, 16, 0.48, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		BackgroundTransparency = 1,
		Parent = screenGui,
	}, {
		Components.create("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	Components.adaptiveScale(column)
	for order, entry in MENU_BUTTONS do
		local button = Components.button({
			text = entry.text,
			icon = entry.icon,
			color = entry.color,
			size = UDim2.fromOffset(160, 56),
			layoutOrder = order,
			parent = column,
			onClick = function()
				if entry.onClick then
					entry.onClick()
				elseif entry.panel then
					UIManager.toggle(entry.panel)
				end
			end,
		})
		badges[entry.key] = Components.badge(button)
	end
end

local function buildMoney(screenGui: ScreenGui)
	local container = Components.create("Frame", {
		Name = "Money",
		Size = UDim2.fromOffset(340, 100),
		Position = UDim2.new(0, 16, 1, -16),
		AnchorPoint = Vector2.new(0, 1),
		BackgroundTransparency = 1,
		Parent = screenGui,
	})
	Components.adaptiveScale(container)
	Components.icon("Money", { Size = UDim2.fromOffset(64, 64), Position = UDim2.fromOffset(0, 0), Parent = container })
	moneyLabel = Components.label({
		Name = "Amount",
		Text = "$0",
		Size = UDim2.fromOffset(270, 60),
		Position = UDim2.fromOffset(70, 2),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.MONEY,
		Parent = container,
	})
	incomeLabel = Components.label({
		Name = "Income",
		Text = "+$0/s",
		Size = UDim2.fromOffset(270, 30),
		Position = UDim2.fromOffset(74, 64),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.YELLOW,
		Parent = container,
	})
end

local function buildEventTimer(screenGui: ScreenGui)
	eventLabel = Components.label({
		Name = "EventTimer",
		Text = "",
		Size = UDim2.fromOffset(380, 44),
		Position = UDim2.new(1, -16, 1, -16),
		AnchorPoint = Vector2.new(1, 1),
		TextXAlignment = Enum.TextXAlignment.Right,
		Parent = screenGui,
	})
	Components.adaptiveScale(eventLabel)
end

local function buildGiftButton(screenGui: ScreenGui)
	-- Wrapper carries the adaptive scale; the button's own UIScale is its press effect.
	local wrapper = Components.create("Frame", {
		Name = "GiftWrapper",
		Size = UDim2.fromOffset(150, 60),
		Position = UDim2.new(1, -16, 0.38, 0),
		AnchorPoint = Vector2.new(1, 0.5),
		BackgroundTransparency = 1,
		Parent = screenGui,
	})
	Components.adaptiveScale(wrapper)
	giftButton = Components.button({
		text = "",
		icon = "Gift",
		color = Theme.CYAN,
		size = UDim2.fromScale(1, 1),
		parent = wrapper,
		onClick = function()
			UIManager.open("Rewards")
		end,
	})
	badges.Gift = Components.badge(giftButton)
end

local function buildMusicButton(screenGui: ScreenGui)
	local wrapper = Components.create("Frame", {
		Name = "MusicWrapper",
		Size = UDim2.fromOffset(150, 52),
		Position = UDim2.new(1, -16, 0.38, 72),
		AnchorPoint = Vector2.new(1, 0.5),
		BackgroundTransparency = 1,
		Parent = screenGui,
	})
	Components.adaptiveScale(wrapper)
	local musicButton = Components.button({
		text = "",
		color = Theme.PURPLE,
		size = UDim2.fromScale(1, 1),
		parent = wrapper,
		onClick = function()
			SoundController.setMusicEnabled(not SoundController.isMusicEnabled())
		end,
	})
	local function refresh(isEnabled: boolean)
		Components.setButtonText(musicButton, if isEnabled then "🎵 Music ON" else "🔇 Music OFF")
		Components.setButtonColor(musicButton, if isEnabled then Theme.PURPLE else Theme.GREY)
	end
	SoundController.musicToggled:connect(refresh)
	refresh(SoundController.isMusicEnabled())
end

local function buildFusionTimer(screenGui: ScreenGui)
	fusionLabel = Components.label({
		Name = "FusionTimer",
		Text = "",
		Size = UDim2.fromOffset(240, 34),
		Position = UDim2.new(1, -16, 0.38, 124),
		AnchorPoint = Vector2.new(1, 0.5),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Theme.FUSION,
		Visible = false,
		Parent = screenGui,
	})
	Components.adaptiveScale(fusionLabel)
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

local function buildHeldHint(screenGui: ScreenGui)
	heldHint = Components.label({
		Name = "HeldHint",
		Text = "",
		Size = UDim2.fromOffset(620, 32),
		Position = UDim2.new(0.5, 0, 1, -96),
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

function Hud.start()
	local screenGui = Components.screenGui("Hud", 1)
	buildMenu(screenGui)
	buildMoney(screenGui)
	buildEventTimer(screenGui)
	buildGiftButton(screenGui)
	buildMusicButton(screenGui)
	buildHeldHint(screenGui)
	buildFusionTimer(screenGui)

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
