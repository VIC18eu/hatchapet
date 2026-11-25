--[[
	Trading UI (zoo and Trade Plaza):
	  - "TradePlayers" window: everyone in the server with a TRADE button (in the zoo
	    it also has a button to travel to the Trade Plaza);
	  - incoming request cards (Accept / Decline, with the time left);
	  - "Trade" window: both offers, your pets to add, money, READY and the countdown;
	  - a summary card when a trade completes.
	The server (TradeService) owns the trade; this module only shows its state and sends
	the player's actions. Any change un-readies both sides, which the UI makes obvious.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local NumberFormat = require(Shared.Util.NumberFormat)
local PetMath = require(Shared.PetMath)
local Remotes = require(Shared.Remotes)
local TradeConfig = require(Shared.Config.Trade)
local Worlds = require(Shared.Config.Worlds)

local Components = require(script.Parent.Components)
local Notifications = require(script.Parent.Notifications)
local PanelWidgets = require(script.Parent.PanelWidgets)
local PetCards = require(script.Parent.PetCards)
local SoundController = require(script.Parent.Parent.Controllers.SoundController)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Theme)
local TradeWorldController = require(script.Parent.Parent.Controllers.TradeWorldController)
local TravelDialog = require(script.Parent.TravelDialog)
local UIManager = require(script.Parent.UIManager)

local localPlayer = Players.LocalPlayer
local isZoo = not Worlds.isTradeWorld()

local TRADE_PANEL = "Trade"
local PLAYERS_PANEL = "TradePlayers"
local PLAZA_BUTTON_HEIGHT = 56
local MAX_INVENTORY_CARDS = 80
local CONFIRM_CANCEL_SECONDS = 3
local TRADE_COLOR = Color3.fromRGB(255, 170, 30)

local TradePanel = {}

local screenGui: ScreenGui
local requestList: Frame
local returnButton: TextButton
local playersList: ScrollingFrame

local tradeWindow
local titleLabel: TextLabel
local mineHeader: TextLabel
local theirsHeader: TextLabel
local mineMoneyLabel: TextLabel
local theirsMoneyLabel: TextLabel
local mineGrid: ScrollingFrame
local theirsGrid: ScrollingFrame
local statusLabel: TextLabel
local valueLabel: TextLabel
local inventoryGrid: ScrollingFrame
local moneyBox: TextBox
local readyButton: TextButton
local cancelButton: TextButton

local session = nil -- latest view from the server, or nil
local inventoryCards: { [string]: Frame } = {}
local inventorySignature = ""
local cancelConfirmUntil = 0
local isBusy = false

-- Helpers ---------------------------------------------------------------------------

local function invoke(remoteName: string, ...: any)
	if isBusy then
		return
	end
	isBusy = true
	local arguments = table.pack(...)
	task.spawn(function()
		local isOk, isAccepted, message = pcall(function()
			return Remotes.getFunction(remoteName):InvokeServer(table.unpack(arguments, 1, arguments.n))
		end)
		isBusy = false
		if not isOk then
			Notifications.toast("Something went wrong, try again!", "error")
		elseif not isAccepted and message then
			Notifications.toast(message, "error")
		end
	end)
end

local function sumIncome(pets: { any }): number
	local total = 0
	for _, pet in pets do
		total += PetMath.getPetIncome(pet)
	end
	return total
end

local function getOfferedUids(): { [string]: boolean }
	local offered = {}
	for _, pet in (if session then session.mine.pets else {}) do
		offered[pet.uid] = true
	end
	return offered
end

local function getListedUids(): { [string]: boolean }
	local listed = {}
	local state = StateController.get()
	local booth = state and state.booth
	for _, listing in (if booth then booth.listings else {}) do
		listed[listing.uid] = true
	end
	return listed
end

-- Requests ---------------------------------------------------------------------------

local function showRequest(payload)
	local card = Components.create("Frame", {
		Size = UDim2.fromOffset(320, 116),
		BackgroundColor3 = Theme.PANEL,
		Parent = requestList,
	}, { Components.corner(16), Components.stroke(3) })
	Components.label({ Text = `🤝 {payload.fromName}`, Size = UDim2.new(1, -20, 0, 30), Position = UDim2.fromOffset(10, 6), TextColor3 = TRADE_COLOR, Parent = card })
	Components.label({ Text = "wants to trade with you!", Size = UDim2.new(1, -20, 0, 20), Position = UDim2.fromOffset(10, 36), TextColor3 = Theme.TEXT_DARK, Parent = card })
	local fill = PanelWidgets.progressBar(card, { size = UDim2.new(1, -20, 0, 6), position = UDim2.fromOffset(10, 60), color = TRADE_COLOR, progress = 1 })

	local isAnswered = false
	local function answer(isAccepted: boolean)
		if isAnswered then
			return
		end
		isAnswered = true
		card:Destroy()
		invoke("RespondToTrade", payload.fromUserId, isAccepted)
	end
	Components.button({ text = "ACCEPT", color = Theme.GREEN, size = UDim2.fromOffset(140, 38), position = UDim2.new(0.5, -5, 1, -8), anchorPoint = Vector2.new(1, 1), parent = card, onClick = function()
		answer(true)
	end })
	Components.button({ text = "DECLINE", color = Theme.RED, size = UDim2.fromOffset(140, 38), position = UDim2.new(0.5, 5, 1, -8), anchorPoint = Vector2.new(0, 1), parent = card, onClick = function()
		answer(false)
	end })
	Components.popIn(card)
	SoundController.play("Click")

	local endsAt = os.clock() + (payload.expiresIn or TradeConfig.REQUEST_TIMEOUT_SECONDS)
	task.spawn(function()
		while card.Parent and not isAnswered do
			local remaining = endsAt - os.clock()
			if remaining <= 0 then
				card:Destroy()
				return
			end
			fill.Size = UDim2.fromScale(remaining / (payload.expiresIn or TradeConfig.REQUEST_TIMEOUT_SECONDS), 1)
			task.wait(0.1)
		end
	end)
end

function TradePanel.requestTrade(target: Player)
	if session then
		Notifications.toast("Finish your current trade first!", "info")
		return
	end
	invoke("RequestTrade", target.UserId)
end

-- Players list -------------------------------------------------------------------------

local function renderPlayersList()
	Components.clearChildren(playersList, { "UICorner", "UIPadding", "UIListLayout" })
	local others = {}
	for _, player in Players:GetPlayers() do
		if player ~= localPlayer then
			table.insert(others, player)
		end
	end
	table.sort(others, function(first, second)
		return first.DisplayName < second.DisplayName
	end)
	for order, player in others do
		local row = Components.create("Frame", { Size = UDim2.new(1, -8, 0, 64), BackgroundColor3 = Theme.WHITE, LayoutOrder = order, Parent = playersList }, { Components.corner(12), Components.stroke(2) })
		Components.create("ImageLabel", {
			Size = UDim2.fromOffset(52, 52),
			Position = UDim2.fromOffset(6, 6),
			BackgroundColor3 = Theme.PANEL_INNER,
			Image = `rbxthumb://type=AvatarHeadShot&id={player.UserId}&w=150&h=150`,
			Parent = row,
		}, { Components.corner(26) })
		Components.label({ Text = player.DisplayName, Size = UDim2.new(1, -220, 0, 26), Position = UDim2.fromOffset(66, 8), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Theme.TEXT_DARK, Parent = row })
		Components.label({ Text = `@{player.Name}`, Size = UDim2.new(1, -220, 0, 18), Position = UDim2.fromOffset(66, 36), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Theme.GREY, Parent = row })
		Components.button({ text = "TRADE", color = TRADE_COLOR, size = UDim2.fromOffset(130, 44), position = UDim2.new(1, -10, 0.5, 0), anchorPoint = Vector2.new(1, 0.5), parent = row, onClick = function()
			UIManager.close(PLAYERS_PANEL)
			TradePanel.requestTrade(player)
		end })
	end
	if #others == 0 then
		local emptyText = if isZoo
			then "Nobody else is in this server...\nVisit the Trade Plaza to meet more traders!"
			else "Nobody else is here yet...\nWait for more traders to arrive!"
		Components.label({ Text = emptyText, Size = UDim2.new(1, -20, 0, 60), TextColor3 = Theme.TEXT_DARK, Parent = playersList })
	end
end

-- Trade window ---------------------------------------------------------------------------

local function renderOfferGrid(grid: ScrollingFrame, pets: { any }, isMine: boolean)
	Components.clearChildren(grid, { "UICorner", "UIPadding", "UIGridLayout" })
	for order, pet in pets do
		PetCards.create(grid, pet, {
			layoutOrder = order,
			onClick = if isMine
				then function()
					invoke("UpdateTrade", "removePet", pet.uid)
				end
				else nil,
		})
	end
end

local function refreshInventoryShades()
	local offered, listed = getOfferedUids(), getListedUids()
	for uid, card in inventoryCards do
		PetCards.setShade(card, if offered[uid] then "OFFERED" elseif listed[uid] then "LISTED" else nil)
	end
end

local function renderInventory()
	local state = StateController.get()
	local pets = {}
	for _, pet in (state and state.pets or {}) do
		table.insert(pets, pet)
	end
	table.sort(pets, function(first, second)
		local firstIncome, secondIncome = PetMath.getPetIncome(first), PetMath.getPetIncome(second)
		if firstIncome ~= secondIncome then
			return firstIncome > secondIncome
		end
		return first.uid < second.uid
	end)
	local parts = {}
	for _, pet in pets do
		table.insert(parts, pet.uid)
	end
	local signature = table.concat(parts, ",")
	if signature ~= inventorySignature then
		inventorySignature = signature
		Components.clearChildren(inventoryGrid, { "UICorner", "UIPadding", "UIGridLayout" })
		table.clear(inventoryCards)
		for order, pet in pets do
			if order > MAX_INVENTORY_CARDS then
				break
			end
			inventoryCards[pet.uid] = PetCards.create(inventoryGrid, pet, {
				layoutOrder = order,
				tag = if pet.isInPen then "PEN" else nil,
				onClick = function()
					local offered, listed = getOfferedUids(), getListedUids()
					if offered[pet.uid] then
						invoke("UpdateTrade", "removePet", pet.uid)
					elseif listed[pet.uid] then
						Notifications.toast("That pet is listed in your booth - unlist it first", "info")
					else
						invoke("UpdateTrade", "addPet", pet.uid)
					end
				end,
			})
		end
	end
	refreshInventoryShades()
end

local function refreshStatus()
	if not session then
		return
	end
	local partnerName = session.partner.displayName
	local confirmEndsAt = session.confirmEndsAt
	if confirmEndsAt then
		local remaining = math.max(0, math.ceil(confirmEndsAt - workspace:GetServerTimeNow()))
		statusLabel.Text = `✅ Both ready! Trading in {remaining}...`
		statusLabel.TextColor3 = Theme.GREEN
	elseif session.myReady then
		statusLabel.Text = `Waiting for {partnerName} to press READY...`
		statusLabel.TextColor3 = Theme.TEXT_DARK
	elseif session.theirReady then
		statusLabel.Text = `{partnerName} is ready - check their offer and press READY!`
		statusLabel.TextColor3 = TRADE_COLOR
	else
		statusLabel.Text = "Add pets or money, then press READY. Any change un-readies both sides."
		statusLabel.TextColor3 = Theme.TEXT_DARK
	end

	local isConfirmingCancel = os.clock() < cancelConfirmUntil
	Components.setButtonText(cancelButton, if isConfirmingCancel then "SURE? CANCEL" else "CANCEL TRADE")
	Components.setButtonColor(cancelButton, if isConfirmingCancel then Theme.ORANGE else Theme.RED)
end

local function renderSession()
	if not session then
		return
	end
	titleLabel.Text = `TRADING WITH {string.upper(session.partner.displayName)}`
	mineHeader.Text = `YOUR OFFER{if session.myReady then "  ✅" else ""}`
	theirsHeader.Text = `{string.upper(session.partner.displayName)}'S OFFER{if session.theirReady then "  ✅" else ""}`
	mineMoneyLabel.Text = `💰 {NumberFormat.money(session.mine.money)}   •   {#session.mine.pets}/{TradeConfig.MAX_PETS_PER_SIDE} pets`
	theirsMoneyLabel.Text = `💰 {NumberFormat.money(session.theirs.money)}   •   {#session.theirs.pets}/{TradeConfig.MAX_PETS_PER_SIDE} pets`
	renderOfferGrid(mineGrid, session.mine.pets, true)
	renderOfferGrid(theirsGrid, session.theirs.pets, false)
	valueLabel.Text = `You give {NumberFormat.moneyPerSecond(sumIncome(session.mine.pets))} of pets   •   You get {NumberFormat.moneyPerSecond(sumIncome(session.theirs.pets))} of pets`

	Components.setButtonText(readyButton, if session.myReady then "NOT READY" else "READY!")
	Components.setButtonColor(readyButton, if session.myReady then Theme.ORANGE else Theme.GREEN)
	renderInventory()
	refreshStatus()
end

local function onCancelRequested()
	if not session then
		UIManager.close(TRADE_PANEL)
		return
	end
	if os.clock() < cancelConfirmUntil then
		cancelConfirmUntil = 0
		invoke("UpdateTrade", "cancel")
		return
	end
	cancelConfirmUntil = os.clock() + CONFIRM_CANCEL_SECONDS
	refreshStatus()
end

local function buildOfferColumn(content: Frame, x: number, title: string): (TextLabel, TextLabel, ScrollingFrame)
	local column = Components.create("Frame", { Size = UDim2.fromOffset(430, 238), Position = UDim2.fromOffset(x, 0), BackgroundTransparency = 1, Parent = content })
	local header = Components.label({ Text = title, Size = UDim2.new(1, 0, 0, 26), TextColor3 = Theme.TEXT_DARK, Parent = column })
	local money = Components.label({ Text = "", Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 27), TextColor3 = Theme.TEXT_DARK, Parent = column })
	local grid = PanelWidgets.scrollGrid(column, { cellSize = PetCards.CELL_SIZE, topOffset = 50, padding = 6 })
	return header, money, grid
end

local function buildTradeWindow()
	tradeWindow = UIManager.createWindow({ name = TRADE_PANEL, title = "TRADE", icon = "Trade", color = TRADE_COLOR, size = Vector2.new(900, 600), onCloseRequested = onCancelRequested })
	local header = tradeWindow.frame:FindFirstChild("Header")
	for _, child in (if header then header:GetChildren() else {}) do
		if child:IsA("TextLabel") and child.Text == "TRADE" then
			titleLabel = child
		end
	end
	local content = tradeWindow.content

	mineHeader, mineMoneyLabel, mineGrid = buildOfferColumn(content, 0, "YOUR OFFER")
	theirsHeader, theirsMoneyLabel, theirsGrid = buildOfferColumn(content, 442, "THEIR OFFER")
	Components.create("Frame", { Size = UDim2.fromOffset(4, 230), Position = UDim2.fromOffset(435, 4), BackgroundColor3 = TRADE_COLOR, BorderSizePixel = 0, Parent = content }, { Components.corner(2) })

	statusLabel = Components.label({ Text = "", Size = UDim2.new(1, 0, 0, 28), Position = UDim2.fromOffset(0, 244), TextColor3 = Theme.TEXT_DARK, Parent = content })
	valueLabel = Components.label({ Text = "", Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 274), TextColor3 = Theme.TEXT_DARK, Parent = content })

	local inventoryFrame = Components.create("Frame", { Size = UDim2.fromOffset(600, 220), Position = UDim2.fromOffset(0, 302), BackgroundTransparency = 1, Parent = content })
	Components.label({ Text = "YOUR PETS - click to add or remove", Size = UDim2.new(1, 0, 0, 20), TextColor3 = Theme.TEXT_DARK, Parent = inventoryFrame })
	inventoryGrid = PanelWidgets.scrollGrid(inventoryFrame, { cellSize = PetCards.CELL_SIZE, topOffset = 24, padding = 6 })

	local controls = Components.create("Frame", { Size = UDim2.fromOffset(260, 220), Position = UDim2.fromOffset(612, 302), BackgroundTransparency = 1, Parent = content })
	moneyBox = Components.create("TextBox", {
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundColor3 = Theme.WHITE,
		Font = Theme.FONT,
		TextScaled = true,
		TextColor3 = Theme.TEXT_DARK,
		PlaceholderText = "Money (e.g. 5B)",
		Text = "",
		ClearTextOnFocus = false,
		Parent = controls,
	}, { Components.corner(10), Components.stroke(3), Components.padding(6) })
	Components.button({ text = "SET MONEY", color = Theme.CYAN, size = UDim2.new(1, 0, 0, 40), position = UDim2.fromOffset(0, 50), parent = controls, onClick = function()
		local amount = if moneyBox.Text == "" then 0 else NumberFormat.parse(moneyBox.Text)
		if not amount then
			Notifications.toast("Type an amount like 1500, 2.5M or 3B", "error")
			return
		end
		invoke("UpdateTrade", "setMoney", math.floor(amount))
	end })
	readyButton = Components.button({ text = "READY!", color = Theme.GREEN, size = UDim2.new(1, 0, 0, 64), position = UDim2.fromOffset(0, 100), parent = controls, onClick = function()
		if session then
			invoke("UpdateTrade", "setReady", not session.myReady)
		end
	end })
	cancelButton = Components.button({ text = "CANCEL TRADE", color = Theme.RED, size = UDim2.new(1, 0, 0, 44), position = UDim2.fromOffset(0, 174), parent = controls, onClick = onCancelRequested })
end

local function showCompleted(payload)
	local card = Components.create("Frame", {
		Size = UDim2.fromOffset(560, 380),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.PANEL,
		ZIndex = 5,
		Parent = screenGui,
	}, { Components.corner(24), Components.stroke(5) })
	Components.adaptiveScale(card)
	Components.label({ Text = "TRADE COMPLETE!", Size = UDim2.new(1, -20, 0, 46), Position = UDim2.fromOffset(10, 10), TextColor3 = TRADE_COLOR, Parent = card })
	Components.label({ Text = `with {payload.partnerName}  •  you gave {payload.gaveCount} pet(s)`, Size = UDim2.new(1, -20, 0, 22), Position = UDim2.fromOffset(10, 56), TextColor3 = Theme.TEXT_DARK, Parent = card })
	local row = Components.create("Frame", { Size = UDim2.new(1, -30, 0, 140), Position = UDim2.fromOffset(15, 86), BackgroundTransparency = 1, Parent = card }, {
		Components.create("UIGridLayout", { CellSize = UDim2.fromOffset(PetCards.CELL_SIZE.X, PetCards.CELL_SIZE.Y), CellPadding = UDim2.fromOffset(6, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center }),
	})
	for index, pet in payload.got do
		if index > 4 then
			break
		end
		PetCards.create(row, pet, { layoutOrder = index })
	end
	local gotText = `You got {#payload.got} pet(s)`
	if payload.moneyGot > 0 then
		gotText ..= ` + {NumberFormat.money(payload.moneyGot)}`
	end
	if #payload.got > 4 then
		gotText ..= ` (+{#payload.got - 4} more in your Pets)`
	end
	Components.label({ Text = gotText, Size = UDim2.new(1, -20, 0, 28), Position = UDim2.fromOffset(10, 236), TextColor3 = Theme.MONEY, Parent = card })
	Components.button({ text = "AWESOME!", color = Theme.GREEN, size = UDim2.fromOffset(240, 60), position = UDim2.new(0.5, 0, 1, -16), anchorPoint = Vector2.new(0.5, 1), parent = card, onClick = function()
		card:Destroy()
	end })
	Components.popIn(card)
	SoundController.play("HatchRare")
end

local CLOSE_REASONS = {
	cancelled = "cancelled the trade",
	left = "left the trade",
}

local function onTradeEvent(kind: string, payload)
	if kind == "request" then
		showRequest(payload)
	elseif kind == "session" then
		local isNew = session == nil or session.id ~= payload.id
		session = payload
		if isNew then
			cancelConfirmUntil = 0
			moneyBox.Text = ""
			UIManager.open(TRADE_PANEL)
		end
		renderSession()
	elseif kind == "closed" then
		session = nil
		UIManager.close(TRADE_PANEL)
		local byName = if payload.byName then payload.byName else "Someone"
		Notifications.toast(`Trade closed: {byName} {CLOSE_REASONS[payload.reason] or "ended it"}`, "info")
	elseif kind == "completed" then
		session = nil
		UIManager.close(TRADE_PANEL)
		showCompleted(payload)
	end
end

function TradePanel.start()
	screenGui = Components.screenGui("TradeUI", 15)
	-- Top-centre, clear of the HUD menu (left) and side column (right) on every screen.
	requestList = Components.create("Frame", {
		Size = UDim2.fromOffset(320, 400),
		Position = UDim2.fromScale(0.5, 0.2),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		Parent = screenGui,
	}, { Components.create("UIListLayout", { Padding = UDim.new(0, 8) }) })
	Components.adaptiveScale(requestList)

	-- Wrapper carries the adaptive scale; the button's own UIScale is its press effect.
	local returnWrapper = Components.create("Frame", {
		Name = "ReturnWrapper",
		Size = UDim2.fromOffset(260, 54),
		Position = UDim2.new(0.5, 0, 0, 12),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		Parent = screenGui,
	})
	Components.adaptiveScale(returnWrapper)
	returnButton = Components.button({
		text = "🤝 BACK TO TRADE",
		color = TRADE_COLOR,
		size = UDim2.fromScale(1, 1),
		parent = returnWrapper,
		onClick = function()
			UIManager.open(TRADE_PANEL)
		end,
	})
	returnButton.Visible = false

	local playersWindow = UIManager.createWindow({ name = PLAYERS_PANEL, title = "TRADE WITH...", icon = "Trade", color = TRADE_COLOR, size = Vector2.new(480, 480) })
	playersList = PanelWidgets.scrollList(playersWindow.content)
	if isZoo then
		playersList.Size = UDim2.new(1, 0, 1, -(PLAZA_BUTTON_HEIGHT + 10))
		Components.button({
			text = "🏪 GO TO TRADE PLAZA",
			color = Theme.PINK,
			size = UDim2.new(1, 0, 0, PLAZA_BUTTON_HEIGHT),
			position = UDim2.fromScale(0, 1),
			anchorPoint = Vector2.new(0, 1),
			parent = playersWindow.content,
			onClick = function()
				UIManager.close(PLAYERS_PANEL)
				TravelDialog.open("Trade")
			end,
		})
	end
	playersWindow.opened:connect(renderPlayersList)
	Players.PlayerAdded:Connect(function()
		if UIManager.isOpen(PLAYERS_PANEL) then
			renderPlayersList()
		end
	end)
	Players.PlayerRemoving:Connect(function()
		task.defer(function()
			if UIManager.isOpen(PLAYERS_PANEL) then
				renderPlayersList()
			end
		end)
	end)

	buildTradeWindow()
	Remotes.getEvent("TradeEvent").OnClientEvent:Connect(onTradeEvent)
	TradeWorldController.tradePromptTriggered:connect(TradePanel.requestTrade)
	StateController.changed:connect(function()
		if session and UIManager.isOpen(TRADE_PANEL) then
			renderInventory()
		end
	end)

	RunService.Heartbeat:Connect(function()
		returnButton.Visible = session ~= nil and not UIManager.isOpen(TRADE_PANEL)
		if session and UIManager.isOpen(TRADE_PANEL) then
			refreshStatus()
		end
	end)
end

function TradePanel.openPlayersList()
	UIManager.open(PLAYERS_PANEL)
end

return TradePanel
