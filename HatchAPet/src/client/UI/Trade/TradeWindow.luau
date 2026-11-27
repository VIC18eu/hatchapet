--[[
	TradeWindow: the "Trade" window while trading.

	  top      both offers side by side (pets + money, ✅ when that side is ready)
	  middle   the status ("Both ready! Trading in 3...") and what each side's pets earn
	  bottom   my pets (TradeInventory), a money box, READY and CANCEL TRADE (two taps)

	It only shows the server's view (TradeSession.current) and sends my actions; the server
	un-readies both sides on any change.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local NumberFormat = require(Shared.Util.NumberFormat)
local TradeConfig = require(Shared.Config.Trade)

local Components = require(script.Parent.Parent.Components)
local Notifications = require(script.Parent.Parent.Notifications)
local PanelWidgets = require(script.Parent.Parent.PanelWidgets)
local PetCards = require(script.Parent.Parent.PetCards)
local Theme = require(script.Parent.Parent.Theme)
local UIManager = require(script.Parent.Parent.UIManager)
local TradeInventory = require(script.Parent.TradeInventory)
local TradeSession = require(script.Parent.TradeSession)

local PANEL_NAME = TradeSession.TRADE_PANEL
local WINDOW_SIZE = Vector2.new(900, 600)
local COLUMN_SIZE = Vector2.new(430, 238)
local THEIR_COLUMN_X = 442
local BOTTOM_TOP = 302
local BOTTOM_HEIGHT = 220

local TradeWindow = {}

type OfferColumn = { header: TextLabel, summary: TextLabel, grid: ScrollingFrame }

local titleLabel: TextLabel
local myColumn: OfferColumn
local theirColumn: OfferColumn
local statusLabel: TextLabel
local valueLabel: TextLabel
local moneyBox: TextBox
local readyButton: TextButton
local cancelButton: TextButton

-- Status ----------------------------------------------------------------------------------------

local function getStatus(current): (string, Color3)
	local partnerName = current.partner.displayName
	if current.confirmEndsAt then
		local remaining = math.max(0, math.ceil(current.confirmEndsAt - workspace:GetServerTimeNow()))
		return `✅ Both ready! Trading in {remaining}...`, Theme.GREEN
	elseif current.myReady then
		return `Waiting for {partnerName} to press READY...`, Theme.TEXT_DARK
	elseif current.theirReady then
		return `{partnerName} is ready - check their offer and press READY!`, TradeSession.COLOR
	end
	return "Add pets or money, then press READY. Any change un-readies both sides.", Theme.TEXT_DARK
end

-- The status line and the cancel button follow the clock (called every frame while open).
function TradeWindow.refreshStatus()
	local current = TradeSession.current
	if not current then
		return
	end
	statusLabel.Text, statusLabel.TextColor3 = getStatus(current)
	local isConfirmingCancel = TradeSession.isConfirmingCancel()
	Components.setButtonText(cancelButton, if isConfirmingCancel then "SURE? CANCEL" else "CANCEL TRADE")
	Components.setButtonColor(cancelButton, if isConfirmingCancel then Theme.ORANGE else Theme.RED)
end

-- Offers ----------------------------------------------------------------------------------------

-- My pets can be tapped to take them out of the offer; theirs are only shown.
local function renderOfferGrid(grid: ScrollingFrame, pets: { any }, isMine: boolean)
	Components.clearChildren(grid, { "UICorner", "UIPadding", "UIGridLayout" })
	for order, pet in pets do
		PetCards.create(grid, pet, {
			layoutOrder = order,
			onClick = if isMine
				then function()
					TradeSession.invoke("UpdateTrade", "removePet", pet.uid)
				end
				else nil,
		})
	end
end

local function getReadyMark(isReady: boolean): string
	return if isReady then "  ✅" else ""
end

-- "💰 $1.2K   •   2/8 pets"
local function describeOffer(offer): string
	return `💰 {NumberFormat.money(offer.money)}   •   {#offer.pets}/{TradeConfig.MAX_PETS_PER_SIDE} pets`
end

local function renderOffers(current)
	local partnerName = string.upper(current.partner.displayName)
	myColumn.header.Text = `YOUR OFFER{getReadyMark(current.myReady)}`
	theirColumn.header.Text = `{partnerName}'S OFFER{getReadyMark(current.theirReady)}`
	myColumn.summary.Text = describeOffer(current.mine)
	theirColumn.summary.Text = describeOffer(current.theirs)
	renderOfferGrid(myColumn.grid, current.mine.pets, true)
	renderOfferGrid(theirColumn.grid, current.theirs.pets, false)
	local given = NumberFormat.moneyPerSecond(TradeSession.sumIncome(current.mine.pets))
	local received = NumberFormat.moneyPerSecond(TradeSession.sumIncome(current.theirs.pets))
	valueLabel.Text = `You give {given} of pets   •   You get {received} of pets`
end

-- Redraws everything from the latest server view.
function TradeWindow.render()
	local current = TradeSession.current
	if not current then
		return
	end
	titleLabel.Text = `TRADING WITH {string.upper(current.partner.displayName)}`
	renderOffers(current)
	Components.setButtonText(readyButton, if current.myReady then "NOT READY" else "READY!")
	Components.setButtonColor(readyButton, if current.myReady then Theme.ORANGE else Theme.GREEN)
	TradeInventory.render()
	TradeWindow.refreshStatus()
end

-- A new trade starts with an empty money box and no pending cancel.
function TradeWindow.reset()
	TradeSession.disarmCancel()
	moneyBox.Text = ""
end

-- Buttons ---------------------------------------------------------------------------------------

-- Closing the window (X or CANCEL TRADE) cancels the trade, after a second tap.
local function onCancelRequested()
	if not TradeSession.current then
		UIManager.close(PANEL_NAME)
		return
	end
	if TradeSession.isConfirmingCancel() then
		TradeSession.disarmCancel()
		TradeSession.invoke("UpdateTrade", "cancel")
		return
	end
	TradeSession.armCancel()
	TradeWindow.refreshStatus()
end

local function onSetMoneyPressed()
	local amount = if moneyBox.Text == "" then 0 else NumberFormat.parse(moneyBox.Text)
	if not amount then
		Notifications.toast("Type an amount like 1500, 2.5M or 3B", "error")
		return
	end
	TradeSession.invoke("UpdateTrade", "setMoney", math.floor(amount))
end

local function onReadyPressed()
	local current = TradeSession.current
	if current then
		TradeSession.invoke("UpdateTrade", "setReady", not current.myReady)
	end
end

-- Building --------------------------------------------------------------------------------------

local function buildOfferColumn(content: Frame, x: number, title: string): OfferColumn
	local column = Components.create("Frame", { Size = UDim2.fromOffset(COLUMN_SIZE.X, COLUMN_SIZE.Y), Position = UDim2.fromOffset(x, 0), BackgroundTransparency = 1, Parent = content })
	return {
		header = Components.label({ Text = title, Size = UDim2.new(1, 0, 0, 26), TextColor3 = Theme.TEXT_DARK, Parent = column }),
		summary = Components.label({ Text = "", Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 27), TextColor3 = Theme.TEXT_DARK, Parent = column }),
		grid = PanelWidgets.scrollGrid(column, { cellSize = PetCards.CELL_SIZE, topOffset = 50, padding = 6 }),
	}
end

-- The window title label, renamed to "TRADING WITH BOB" during a trade.
local function findTitleLabel(window): TextLabel?
	local header = window.frame:FindFirstChild("Header")
	local found = nil
	for _, child in (if header then header:GetChildren() else {}) do
		if child:IsA("TextLabel") and child.Text == "TRADE" then
			found = child
		end
	end
	return found
end

local function buildControls(content: Frame)
	local controls = Components.create("Frame", { Size = UDim2.fromOffset(260, BOTTOM_HEIGHT), Position = UDim2.fromOffset(612, BOTTOM_TOP), BackgroundTransparency = 1, Parent = content })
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
	Components.button({ text = "SET MONEY", color = Theme.CYAN, size = UDim2.new(1, 0, 0, 40), position = UDim2.fromOffset(0, 50), parent = controls, onClick = onSetMoneyPressed })
	readyButton = Components.button({ text = "READY!", color = Theme.GREEN, size = UDim2.new(1, 0, 0, 64), position = UDim2.fromOffset(0, 100), parent = controls, onClick = onReadyPressed })
	cancelButton = Components.button({ text = "CANCEL TRADE", color = Theme.RED, size = UDim2.new(1, 0, 0, 44), position = UDim2.fromOffset(0, 174), parent = controls, onClick = onCancelRequested })
end

function TradeWindow.build()
	local window = UIManager.createWindow({ name = PANEL_NAME, title = "TRADE", icon = "Trade", color = TradeSession.COLOR, size = WINDOW_SIZE, onCloseRequested = onCancelRequested })
	titleLabel = findTitleLabel(window) :: TextLabel
	local content = window.content

	myColumn = buildOfferColumn(content, 0, "YOUR OFFER")
	theirColumn = buildOfferColumn(content, THEIR_COLUMN_X, "THEIR OFFER")
	-- Divider between the two offers.
	Components.create("Frame", { Size = UDim2.fromOffset(4, 230), Position = UDim2.fromOffset(435, 4), BackgroundColor3 = TradeSession.COLOR, BorderSizePixel = 0, Parent = content }, { Components.corner(2) })

	statusLabel = Components.label({ Text = "", Size = UDim2.new(1, 0, 0, 28), Position = UDim2.fromOffset(0, 244), TextColor3 = Theme.TEXT_DARK, Parent = content })
	valueLabel = Components.label({ Text = "", Size = UDim2.new(1, 0, 0, 20), Position = UDim2.fromOffset(0, 274), TextColor3 = Theme.TEXT_DARK, Parent = content })

	TradeInventory.build(content, UDim2.fromOffset(0, BOTTOM_TOP), UDim2.fromOffset(600, BOTTOM_HEIGHT))
	buildControls(content)
end

return TradeWindow
