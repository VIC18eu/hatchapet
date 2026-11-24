--[[
	Booth UI (Trade Plaza only):
	  - "Booth" window for the owner: booth title, what is on sale, list a pet with a
	    price, change a price, take a pet off sale, give the booth up;
	  - purchase card for customers: the exact pet and price, BUY / CANCEL. The buy
	    request repeats the pet and price shown, so the server refuses it if the seller
	    changed the listing in the meantime.
	Booth state comes from state.booth (BoothService provider).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Modifiers = require(Shared.Config.Modifiers)
local NumberFormat = require(Shared.Util.NumberFormat)
local PetInfo = require(Shared.PetInfo)
local PetMath = require(Shared.PetMath)
local Remotes = require(Shared.Remotes)
local TradeConfig = require(Shared.Config.Trade)

local Components = require(script.Parent.Components)
local Notifications = require(script.Parent.Notifications)
local PanelWidgets = require(script.Parent.PanelWidgets)
local PetCards = require(script.Parent.PetCards)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Theme)
local UIManager = require(script.Parent.UIManager)

local PANEL_NAME = "Booth"
local BOOTH_COLOR = Color3.fromRGB(255, 90, 140)
local MAX_INVENTORY_CARDS = 80

type Selection = { kind: "pet", uid: string } | { kind: "listing", slot: number, uid: string, price: number }

local BoothPanel = {}

local screenGui: ScreenGui
local titleBox: TextBox
local listingsHeader: TextLabel
local listingsGrid: ScrollingFrame
local inventoryGrid: ScrollingFrame
local selectedLabel: TextLabel
local priceBox: TextBox
local mainButton: TextButton
local unlistButton: TextButton
local purchaseCard: Frame? = nil

local selection: Selection? = nil
local inventoryCards: { [string]: Frame } = {}
local inventorySignature = ""
local listingsSignature = ""
local isBusy = false

local function getBooth()
	local state = StateController.get()
	return if state and state.booth then state.booth else nil
end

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
		elseif isAccepted and remoteName == "BoothAction" then
			selection = nil
			priceBox.Text = ""
			BoothPanel.refresh()
		end
	end)
end

local function getListedUids(booth): { [string]: boolean }
	local listed = {}
	for _, listing in (if booth then booth.listings else {}) do
		listed[listing.uid] = true
	end
	return listed
end

-- Owner window ---------------------------------------------------------------------------

local function refreshControls()
	local booth = getBooth()
	if not selection then
		selectedLabel.Text = "Pick a pet below to sell it,\nor a listing above to edit it."
		Components.setButtonText(mainButton, "LIST FOR SALE")
		Components.setButtonColor(mainButton, Theme.GREY)
		unlistButton.Visible = false
		return
	end
	local state = StateController.get()
	if selection.kind == "pet" then
		local pet = state and state.pets[selection.uid]
		selectedLabel.Text = if pet then `Sell <b>{PetInfo.getFullName(pet)}</b>\nfor how much?` else "Pet not found"
		Components.setButtonText(mainButton, "LIST FOR SALE")
		Components.setButtonColor(mainButton, Theme.GREEN)
		unlistButton.Visible = false
	else
		local pet = state and state.pets[selection.uid]
		selectedLabel.Text = `<b>{if pet then PetInfo.getFullName(pet) else "Listing"}</b>\nnow {NumberFormat.money(selection.price)}`
		Components.setButtonText(mainButton, "SET PRICE")
		Components.setButtonColor(mainButton, Theme.CYAN)
		unlistButton.Visible = true
	end
	local listingCount = if booth then #booth.listings else 0
	listingsHeader.Text = `ON SALE ({listingCount}/{if booth then booth.maxListings else TradeConfig.BOOTH_MAX_LISTINGS})`
end

local function renderListings(booth)
	local parts = {}
	for _, listing in booth.listings do
		table.insert(parts, `{listing.slot}:{listing.uid}:{listing.price}`)
	end
	local signature = table.concat(parts, ",")
	if signature == listingsSignature then
		return
	end
	listingsSignature = signature
	Components.clearChildren(listingsGrid, { "UICorner", "UIPadding", "UIGridLayout" })
	for order, listing in booth.listings do
		PetCards.create(listingsGrid, listing.pet, {
			layoutOrder = order,
			tag = NumberFormat.money(listing.price),
			tagColor = Theme.GREEN,
			onClick = function()
				selection = { kind = "listing", slot = listing.slot, uid = listing.uid, price = listing.price }
				priceBox.Text = NumberFormat.abbreviate(listing.price)
				refreshControls()
			end,
		})
	end
	if #booth.listings == 0 then
		Components.label({ Text = "Nothing on sale yet", Size = UDim2.fromOffset(300, 30), TextColor3 = Theme.GREY, Parent = listingsGrid })
	end
end

local function renderInventory(booth)
	local state = StateController.get()
	local listed = getListedUids(booth)
	local pets = {}
	for _, pet in (state and state.pets or {}) do
		if not listed[pet.uid] then
			table.insert(pets, pet)
		end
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
	if signature == inventorySignature then
		return
	end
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
				selection = { kind = "pet", uid = pet.uid }
				refreshControls()
			end,
		})
	end
end

function BoothPanel.refresh()
	if not UIManager.isOpen(PANEL_NAME) then
		return
	end
	local booth = getBooth()
	if not booth then
		UIManager.close(PANEL_NAME)
		return
	end
	if not titleBox:IsFocused() then
		titleBox.Text = booth.title
	end
	renderListings(booth)
	renderInventory(booth)
	-- A selected pet that got listed or sold is no longer selectable.
	if selection and selection.kind == "pet" and getListedUids(booth)[selection.uid] then
		selection = nil
	end
	refreshControls()
end

local function onMainClicked()
	if not selection then
		Notifications.toast("Pick a pet first!", "info")
		return
	end
	local price = NumberFormat.parse(priceBox.Text)
	if not price or price < TradeConfig.BOOTH_MIN_PRICE then
		Notifications.toast("Type a price like 1500, 2.5M or 3B", "error")
		return
	end
	if selection.kind == "pet" then
		invoke("BoothAction", "list", { uid = selection.uid, price = math.floor(price) })
	else
		invoke("BoothAction", "setPrice", { slot = selection.slot, price = math.floor(price) })
	end
end

local function textBox(properties: { [string]: any }): TextBox
	local box = Components.create("TextBox", {
		BackgroundColor3 = Theme.WHITE,
		Font = Theme.FONT,
		TextScaled = true,
		TextColor3 = Theme.TEXT_DARK,
		Text = "",
		ClearTextOnFocus = false,
	}, { Components.corner(10), Components.stroke(3), Components.padding(6) })
	for key, value in properties do
		(box :: any)[key] = value
	end
	return box
end

local function buildWindow()
	local window = UIManager.createWindow({ name = PANEL_NAME, title = "MY BOOTH", icon = "Booth", color = BOOTH_COLOR, size = Vector2.new(760, 560) })
	local content = window.content

	titleBox = textBox({ Size = UDim2.fromOffset(520, 44), PlaceholderText = "Booth title", Parent = content })
	Components.button({ text = "SAVE TITLE", color = Theme.CYAN, size = UDim2.fromOffset(200, 44), position = UDim2.new(1, 0, 0, 0), anchorPoint = Vector2.new(1, 0), parent = content, onClick = function()
		invoke("BoothAction", "setTitle", { text = string.sub(titleBox.Text, 1, TradeConfig.BOOTH_TITLE_MAX_LENGTH) })
	end })

	listingsHeader = Components.label({ Text = "ON SALE", Size = UDim2.new(1, 0, 0, 22), Position = UDim2.fromOffset(0, 52), TextColor3 = Theme.TEXT_DARK, Parent = content })
	local listingsFrame = Components.create("Frame", { Size = UDim2.new(1, 0, 0, 146), Position = UDim2.fromOffset(0, 76), BackgroundTransparency = 1, Parent = content })
	listingsGrid = PanelWidgets.scrollGrid(listingsFrame, { cellSize = PetCards.CELL_SIZE, padding = 6 })

	Components.label({ Text = "YOUR PETS - pick one to sell", Size = UDim2.fromOffset(470, 20), Position = UDim2.fromOffset(0, 230), TextColor3 = Theme.TEXT_DARK, Parent = content })
	local inventoryFrame = Components.create("Frame", { Size = UDim2.fromOffset(470, 228), Position = UDim2.fromOffset(0, 254), BackgroundTransparency = 1, Parent = content })
	inventoryGrid = PanelWidgets.scrollGrid(inventoryFrame, { cellSize = PetCards.CELL_SIZE, padding = 6 })

	local controls = Components.create("Frame", { Size = UDim2.fromOffset(250, 252), Position = UDim2.new(1, 0, 0, 230), AnchorPoint = Vector2.new(1, 0), BackgroundTransparency = 1, Parent = content })
	selectedLabel = Components.label({ Text = "", Size = UDim2.new(1, 0, 0, 44), TextColor3 = Theme.TEXT_DARK, Parent = controls })
	priceBox = textBox({ Size = UDim2.new(1, 0, 0, 44), Position = UDim2.fromOffset(0, 48), PlaceholderText = "Price (e.g. 5B)", Parent = controls })
	mainButton = Components.button({ text = "LIST FOR SALE", color = Theme.GREEN, size = UDim2.new(1, 0, 0, 52), position = UDim2.fromOffset(0, 98), parent = controls, onClick = onMainClicked })
	unlistButton = Components.button({ text = "TAKE OFF SALE", color = Theme.ORANGE, size = UDim2.new(1, 0, 0, 40), position = UDim2.fromOffset(0, 156), parent = controls, onClick = function()
		if selection and selection.kind == "listing" then
			invoke("BoothAction", "unlist", { slot = selection.slot })
		end
	end })
	Components.button({ text = "CLOSE BOOTH", color = Theme.RED, size = UDim2.new(1, 0, 0, 40), position = UDim2.fromOffset(0, 210), parent = controls, onClick = function()
		invoke("BoothAction", "release", {})
		UIManager.close(PANEL_NAME)
	end })

	window.opened:connect(function()
		selection = nil
		inventorySignature, listingsSignature = "", ""
		priceBox.Text = ""
		BoothPanel.refresh()
	end)
end

-- Purchase card ---------------------------------------------------------------------------

local function closePurchase()
	if purchaseCard then
		purchaseCard:Destroy()
		purchaseCard = nil
	end
end

local function describeModifiers(pet): string
	local names = {}
	for _, modifier in Modifiers.List do
		if pet.modifiers[modifier.id] then
			table.insert(names, `<font color="#{modifier.color:ToHex()}">{modifier.displayName}</font>`)
		end
	end
	return if #names > 0 then table.concat(names, " ") else "No modifiers"
end

local function showPurchase(offer)
	closePurchase()
	local pet = offer.pet
	local rarity = PetInfo.getRarity(pet)
	local card = Components.create("Frame", {
		Size = UDim2.fromOffset(440, 470),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.PANEL,
		Parent = screenGui,
	}, { Components.corner(24), Components.stroke(5) })
	Components.adaptiveScale(card)
	Components.label({ Text = `{offer.sellerName}'s booth`, Size = UDim2.new(1, -20, 0, 30), Position = UDim2.fromOffset(10, 12), TextColor3 = BOOTH_COLOR, Parent = card })
	local holder = Components.create("Frame", {
		Size = UDim2.fromOffset(200, 180),
		Position = UDim2.new(0.5, 0, 0, 48),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = Theme.darken(rarity.color, 0.5),
		Parent = card,
	}, { Components.corner(18), Components.stroke(4) })
	Components.petRecordViewport(holder, pet)
	Components.label({ Text = PetInfo.getFullName(pet), Size = UDim2.new(1, -20, 0, 32), Position = UDim2.fromOffset(10, 234), Parent = card })
	local rarityLabel = Components.label({ Text = rarity.displayName, Size = UDim2.new(1, -20, 0, 22), Position = UDim2.fromOffset(10, 266), Parent = card })
	Components.applyRarityColor(rarityLabel, rarity)
	Components.label({ Text = describeModifiers(pet), Size = UDim2.new(1, -20, 0, 20), Position = UDim2.fromOffset(10, 290), Parent = card })
	Components.label({ Text = `💰 {NumberFormat.moneyPerSecond(offer.income)}`, Size = UDim2.new(1, -20, 0, 24), Position = UDim2.fromOffset(10, 314), TextColor3 = Theme.MONEY, Parent = card })
	Components.label({ Text = `Price: {NumberFormat.money(offer.price)}`, Size = UDim2.new(1, -20, 0, 34), Position = UDim2.fromOffset(10, 342), TextColor3 = Theme.TEXT_DARK, Parent = card })

	local canAfford = StateController.getMoney() >= offer.price
	Components.button({
		text = if canAfford then "BUY" else `NEED {NumberFormat.money(offer.price - StateController.getMoney())}`,
		color = if canAfford then Theme.GREEN else Theme.GREY,
		size = UDim2.fromOffset(200, 60),
		position = UDim2.new(0.5, -6, 1, -14),
		anchorPoint = Vector2.new(1, 1),
		parent = card,
		onClick = function()
			if StateController.getMoney() < offer.price then
				Notifications.toast("You don't have enough money!", "error")
				return
			end
			closePurchase()
			invoke("BuyBoothListing", offer.boothId, offer.slot, offer.uid, offer.price)
		end,
	})
	Components.button({ text = "CANCEL", color = Theme.RED, size = UDim2.fromOffset(160, 60), position = UDim2.new(0.5, 6, 1, -14), anchorPoint = Vector2.new(0, 1), parent = card, onClick = closePurchase })
	Components.popIn(card)
	purchaseCard = card
end

-- Lifecycle -------------------------------------------------------------------------------

function BoothPanel.open()
	if getBooth() then
		UIManager.open(PANEL_NAME)
	else
		Notifications.toast("Claim a free booth in the plaza first!", "info")
	end
end

function BoothPanel.start()
	screenGui = Components.screenGui("BoothUI", 16)
	buildWindow()
	StateController.changed:connect(BoothPanel.refresh)
	Remotes.getEvent("BoothEvent").OnClientEvent:Connect(function(kind, payload)
		if kind == "openManage" then
			-- The booth state may land a moment after the event; open once it is there.
			task.delay(0.3, BoothPanel.open)
		elseif kind == "openPurchase" then
			showPurchase(payload)
		end
	end)
end

return BoothPanel
