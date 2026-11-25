--[[
	Pets inventory (place in / store from the pen) and DNA inventory (choose which DNA to hold).
	In the zoo both pets and DNA can be sold (SellService) with a two-click SELL button.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Config.Economy)
local Modifiers = require(Shared.Config.Modifiers)
local NumberFormat = require(Shared.Util.NumberFormat)
local PetInfo = require(Shared.PetInfo)
local PetMath = require(Shared.PetMath)
local Pets = require(Shared.Config.Pets)
local Remotes = require(Shared.Remotes)
local Worlds = require(Shared.Config.Worlds)

local Components = require(script.Parent.Components)
local Notifications = require(script.Parent.Notifications)
local PanelWidgets = require(script.Parent.PanelWidgets)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Theme)
local UIManager = require(script.Parent.UIManager)

local PANEL_NAME = "Inventory"
-- ViewportFrames are expensive; only the best pets get a card.
local MAX_PET_CARDS = 120
local GRID_TOP = 84
-- A SELL button waits this long for the confirming second click.
local SELL_CONFIRM_SECONDS = 3
local BUTTON_HEIGHT = 40
local TRAIT_COLOR = Color3.fromRGB(255, 226, 122)

local InventoryPanel = {}

local window
local summaryLabel: TextLabel
local petsGrid: ScrollingFrame
local dnaGrid: ScrollingFrame
local activeTab = "Pets"
local lastRenderSignature = ""

local function sortPets(pets): { any }
	local list = {}
	for _, pet in pets do
		table.insert(list, pet)
	end
	table.sort(list, function(first, second)
		if first.isInPen ~= second.isInPen then
			return first.isInPen
		end
		return PetMath.getPetIncome(first) > PetMath.getPetIncome(second)
	end)
	return list
end

local function addModifierTags(card: Frame, pet)
	local row = Components.create("Frame", {
		Size = UDim2.new(1, -40, 0, 20),
		Position = UDim2.fromOffset(6, 6),
		BackgroundTransparency = 1,
		ZIndex = 3,
		Parent = card,
	}, {
		Components.create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 3) }),
	})
	for _, modifier in Modifiers.List do
		if pet.modifiers[modifier.id] then
			local tagWidth = math.max(44, 8 + #modifier.displayName * 6)
			local tag = Components.create("Frame", { Size = UDim2.fromOffset(tagWidth, 20), BackgroundColor3 = modifier.color, ZIndex = 3, Parent = row }, { Components.corner(6), Components.stroke(2) })
			Components.label({ Text = modifier.displayName, Size = UDim2.fromScale(0.9, 0.85), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 4, Parent = tag })
		end
	end
end

local function togglePen(pet)
	local remoteName = if pet.isInPen then "RemovePetFromPen" else "PlacePetInPen"
	task.spawn(function()
		local isOk, message = Remotes.getFunction(remoteName):InvokeServer(pet.uid)
		if not isOk and message then
			Notifications.toast(message, "error")
		end
	end)
end

local function invokeSell(remoteName: string, uid: string)
	task.spawn(function()
		local isOk, isSold, message = pcall(function()
			return Remotes.getFunction(remoteName):InvokeServer(uid)
		end)
		if not isOk then
			Notifications.toast("Something went wrong, try again!", "error")
		elseif not isSold and message then
			Notifications.toast(message, "error")
		end
	end)
end

--[[
	Two-click sell button in the bottom-right corner of a card: the first click shows
	the price, the second (within SELL_CONFIRM_SECONDS) sells.
]]
local function addSellButton(card: Frame, options: { itemName: string, price: number, onConfirm: () -> () })
	local button = Components.button({
		text = "SELL",
		color = Theme.RED,
		size = UDim2.new(0.4, -10, 0, BUTTON_HEIGHT),
		position = UDim2.new(1, -8, 1, -8),
		anchorPoint = Vector2.new(1, 1),
		parent = card,
	})
	local confirmUntil = 0
	local function reset()
		confirmUntil = 0
		Components.setButtonText(button, "SELL")
		Components.setButtonColor(button, Theme.RED)
	end
	button.Activated:Connect(function()
		if os.clock() < confirmUntil then
			reset()
			options.onConfirm()
			return
		end
		confirmUntil = os.clock() + SELL_CONFIRM_SECONDS
		Components.setButtonText(button, `{NumberFormat.money(options.price)}?`)
		Components.setButtonColor(button, Theme.ORANGE)
		Notifications.toast(`Click again to sell {options.itemName} for {NumberFormat.money(options.price)}`, "info")
		task.delay(SELL_CONFIRM_SECONDS, function()
			if button.Parent and confirmUntil ~= 0 and os.clock() >= confirmUntil then
				reset()
			end
		end)
	end)
end

local function buildPetCard(pet, order: number)
	local rarity = PetInfo.getRarity(pet)
	local card = PanelWidgets.card(petsGrid, { color = if rarity.isRainbow then Theme.PURPLE else rarity.color, layoutOrder = order })
	if pet.isInPen then
		local stroke = card:FindFirstChildOfClass("UIStroke") :: UIStroke
		stroke.Color = Theme.GREEN
		stroke.Thickness = 5
	end

	local viewportHolder = Components.create("Frame", { Size = UDim2.new(1, -12, 0, 100), Position = UDim2.fromOffset(6, 6), BackgroundTransparency = 1, Parent = card })
	Components.petRecordViewport(viewportHolder, pet)
	addModifierTags(card, pet)
	local category = PetInfo.getCategory(pet)
	Components.label({ Text = category.icon, Size = UDim2.fromOffset(26, 26), Position = UDim2.new(1, -6, 0, 4), AnchorPoint = Vector2.new(1, 0), ZIndex = 3, Parent = card })
	if rarity.isFusion then
		Components.label({ Text = `🧬 T{PetInfo.getTier(pet)}`, Size = UDim2.fromOffset(56, 20), Position = UDim2.new(1, -6, 0, 84), AnchorPoint = Vector2.new(1, 0), ZIndex = 3, Parent = card })
	end

	Components.label({ Text = PetInfo.getFullName(pet), Size = UDim2.new(1, -10, 0, 22), Position = UDim2.fromOffset(5, 108), Parent = card })
	Components.label({
		Text = `{NumberFormat.moneyPerSecond(PetMath.getPetIncome(pet))}  •  {NumberFormat.weightKg(PetMath.getPetWeightKg(pet))}`,
		Size = UDim2.new(1, -10, 0, 20),
		Position = UDim2.fromOffset(5, 132),
		TextColor3 = Theme.MONEY,
		Parent = card,
	})
	-- Abilities of fused pets, or the category of everything else.
	local traitText = PetInfo.describeTraits(pet)
	Components.label({
		Text = if traitText ~= "" then traitText else `{category.icon} {category.displayName}`,
		Size = UDim2.new(1, -10, 0, 18),
		Position = UDim2.fromOffset(5, 154),
		TextColor3 = if traitText ~= "" then TRAIT_COLOR else Theme.lighten(category.color, 0.3),
		Parent = card,
	})
	-- The Trade Plaza has no pen: just show where the pet lives in the zoo.
	if Worlds.isTradeWorld() then
		Components.label({
			Text = if pet.isInPen then "🐾 In your pen" else "📦 Stored",
			Size = UDim2.new(1, -16, 0, 30),
			Position = UDim2.new(0.5, 0, 1, -12),
			AnchorPoint = Vector2.new(0.5, 1),
			Parent = card,
		})
		return
	end
	Components.button({
		text = if pet.isInPen then "STORE" else "PLACE",
		color = if pet.isInPen then Theme.ORANGE else Theme.GREEN,
		size = UDim2.new(0.6, -10, 0, BUTTON_HEIGHT),
		position = UDim2.new(0, 8, 1, -8),
		anchorPoint = Vector2.new(0, 1),
		parent = card,
		onClick = function()
			togglePen(pet)
		end,
	})
	addSellButton(card, {
		itemName = PetInfo.getFullName(pet),
		price = PetMath.getPetSellPrice(pet),
		onConfirm = function()
			invokeSell("SellPet", pet.uid)
		end,
	})
end

local function buildDnaCard(dna, order: number, isHeld: boolean)
	local species = Pets.get(dna.petId)
	local rarity = PetMath.getRarityOf(dna.petId)
	local card = PanelWidgets.card(dnaGrid, { color = if rarity.isRainbow then Theme.PURPLE else rarity.color, layoutOrder = order })
	Components.icon("Dna", { Size = UDim2.fromOffset(70, 70), Position = UDim2.new(0.5, 0, 0, 8), AnchorPoint = Vector2.new(0.5, 0), Parent = card })
	Components.label({ Text = species.displayName, Size = UDim2.new(1, -10, 0, 24), Position = UDim2.fromOffset(5, 80), Parent = card })
	Components.label({ Text = `{rarity.displayName}  •  ⏳ {NumberFormat.duration(PetMath.getIncubationSeconds(dna.petId))}`, Size = UDim2.new(1, -10, 0, 18), Position = UDim2.fromOffset(5, 106), Parent = card })
	-- DNA can only be held and sold in the zoo (there are no incubators in the Trade Plaza).
	local isZoo = not Worlds.isTradeWorld()
	local canHold = not isHeld and isZoo
	local button = Components.button({
		text = if isHeld then "IN HAND" elseif canHold then "HOLD" else "IN ZOO",
		color = if canHold then Theme.CYAN else Theme.GREY,
		size = if isZoo then UDim2.new(0.6, -10, 0, BUTTON_HEIGHT) else UDim2.new(1, -16, 0, BUTTON_HEIGHT),
		position = if isZoo then UDim2.new(0, 8, 1, -8) else UDim2.new(0.5, 0, 1, -8),
		anchorPoint = if isZoo then Vector2.new(0, 1) else Vector2.new(0.5, 1),
		parent = card,
	})
	if canHold then
		button.Activated:Connect(function()
			task.spawn(function()
				Remotes.getFunction("HoldDna"):InvokeServer(dna.uid)
			end)
		end)
	end
	if isZoo then
		addSellButton(card, {
			itemName = `{species.displayName} DNA`,
			price = PetMath.getDnaSellPrice(dna.petId),
			onConfirm = function()
				invokeSell("SellDna", dna.uid)
			end,
		})
	end
end

local function getRenderSignature(state): string
	local parts = { activeTab }
	for uid, pet in state.pets do
		table.insert(parts, uid .. (if pet.isInPen then "1" else "0"))
	end
	table.sort(parts)
	table.insert(parts, if state.heldDna then state.heldDna.uid else "-")
	for _, dna in state.dnaInventory do
		table.insert(parts, dna.uid)
	end
	return table.concat(parts, ",")
end

local function render(state)
	local petCount = 0
	for _ in state.pets do
		petCount += 1
	end
	summaryLabel.Text = `🐾 Pen {StateController.getPetCountInPen()}/{state.penCapacity}   •   Pets {petCount}/{Economy.PET_INVENTORY_CAP}   •   🧬 DNA {#state.dnaInventory + (if state.heldDna then 1 else 0)}/{Economy.DNA_INVENTORY_CAP}`

	local signature = getRenderSignature(state)
	if signature == lastRenderSignature then
		return
	end
	lastRenderSignature = signature

	petsGrid.Visible = activeTab == "Pets"
	dnaGrid.Visible = activeTab == "Dna"
	if activeTab == "Pets" then
		Components.clearChildren(petsGrid, { "UICorner", "UIPadding", "UIGridLayout" })
		for order, pet in sortPets(state.pets) do
			if order > MAX_PET_CARDS then
				break
			end
			buildPetCard(pet, order)
		end
	else
		Components.clearChildren(dnaGrid, { "UICorner", "UIPadding", "UIGridLayout" })
		if state.heldDna then
			buildDnaCard(state.heldDna, 0, true)
		end
		for order, dna in state.dnaInventory do
			buildDnaCard(dna, order, false)
		end
	end
end

local function renderIfOpen()
	local state = StateController.get()
	if state and UIManager.isOpen(PANEL_NAME) then
		render(state)
	end
end

function InventoryPanel.start()
	window = UIManager.createWindow({ name = PANEL_NAME, title = "MY PETS", icon = "Pets", color = Theme.ORANGE, size = Vector2.new(820, 540) })
	local content = window.content

	local selectTab = PanelWidgets.tabs(content, {
		{ key = "Pets", text = "PETS", color = Theme.ORANGE },
		{ key = "Dna", text = "DNA", color = Theme.CYAN },
	}, function(key)
		activeTab = key
		lastRenderSignature = ""
		renderIfOpen()
	end)

	summaryLabel = Components.label({ Text = "", Size = UDim2.new(1, 0, 0, 26), Position = UDim2.fromOffset(0, 50), TextColor3 = Theme.TEXT_DARK, Parent = content })
	petsGrid = PanelWidgets.scrollGrid(content, { cellSize = Vector2.new(170, 230), topOffset = GRID_TOP })
	dnaGrid = PanelWidgets.scrollGrid(content, { cellSize = Vector2.new(170, 170), topOffset = GRID_TOP })
	dnaGrid.Visible = false

	window.opened:connect(function()
		lastRenderSignature = ""
		renderIfOpen()
	end)
	StateController.changed:connect(renderIfOpen)
	selectTab("Pets")
end

return InventoryPanel
