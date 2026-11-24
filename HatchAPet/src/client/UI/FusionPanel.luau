--[[
	Fusion Machine panel (opened at the machine in the hub).

	Pick view:   choose two pets (pen or inventory), see the EXACT pet they will become
	             (same shared maths as the server), its income, price and time, then fuse
	             with a two-step confirm.
	Fusing view: both parents, the pet being made, a progress bar and countdown, with
	             Cancel (pets back + partial refund) or Collect when it is ready.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local FusionConfig = require(Shared.Config.Fusion)
local FusionGenetics = require(Shared.FusionGenetics)
local Modifiers = require(Shared.Config.Modifiers)
local NumberFormat = require(Shared.Util.NumberFormat)
local PetInfo = require(Shared.PetInfo)
local PetMath = require(Shared.PetMath)
local Pets = require(Shared.Config.Pets)
local Rarities = require(Shared.Config.Rarities)
local Remotes = require(Shared.Remotes)

local Components = require(script.Parent.Components)
local FusionController = require(script.Parent.Parent.Controllers.FusionController)
local Notifications = require(script.Parent.Notifications)
local PanelWidgets = require(script.Parent.PanelWidgets)
local ShopPanel = require(script.Parent.ShopPanel)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Theme)
local UIManager = require(script.Parent.UIManager)

local PANEL_NAME = "Fusion"
local MAX_DISTANCE_FROM_MACHINE = 40
local MAX_PICK_CARDS = 80
local CONFIRM_WINDOW_SECONDS = 3
local TIMER_REFRESH_SECONDS = 0.5
local MAX_LINEAGE_NAMES = 6

local SLOT_SIZE = Vector2.new(170, 196)
local RESULT_SIZE = Vector2.new(420, 196)
local RESULT_X = 432
local GRID_TOP = 266
local PICK_CELL = Vector2.new(120, 150)

local FusionPanel = {}

local window
local pickView: Frame
local activeView: Frame
local slotsRow: Frame
local activeRow: Frame
local fuseButton: TextButton
local infoLabel: TextLabel
local pickGrid: ScrollingFrame
local emptyHint: TextLabel
local progressFill: Frame
local timerLabel: TextLabel
local actionButton: TextButton
local noteLabel: TextLabel

local selectedUids: { string } = {}
local pickCards: { [string]: Frame } = {}
local pickSignature = ""
local selectionSignature = ""
local activeSignature = ""
local confirmUntil = 0
local isBusy = false

-- Helpers ---------------------------------------------------------------------------------

local function getState()
	return StateController.get()
end

local function getActive()
	local state = getState()
	return if state and state.fusion and state.fusion.active then state.fusion.active else nil
end

local function getSelectedPets(state): (any?, any?)
	local pets = state and state.pets or {}
	return pets[selectedUids[1] or ""], pets[selectedUids[2] or ""]
end

local function asPetRecord(result)
	return {
		uid = "FusionPreview",
		petId = PetInfo.FUSION_PET_ID,
		weight = result.weight,
		modifiers = result.modifiers,
		isInPen = false,
		hatchedAt = 0,
		fusion = result.fusion,
	}
end

local function describeModifiers(modifiers: { [string]: boolean }): string
	local names = {}
	for _, modifier in Modifiers.List do
		if modifiers[modifier.id] then
			table.insert(names, `<font color="#{modifier.color:ToHex()}">{modifier.displayName}</font>`)
		end
	end
	return if #names > 0 then table.concat(names, " ") else "No modifiers"
end

local function describeMutations(modifiers: { [string]: boolean }, luckFactor: number): string
	local parts = {}
	for _, entry in FusionGenetics.getMutationChances(modifiers, luckFactor) do
		local modifier = Modifiers.get(entry.modifierId)
		local percent = entry.chance * 100
		local percentText = if percent >= 1 then string.format("%.0f%%", percent) else string.format("%.1f%%", percent)
		table.insert(parts, `{modifier.displayName} {percentText}`)
	end
	return if #parts > 0 then "🎲 Mutation: " .. table.concat(parts, " • ") else "🎲 Has every modifier!"
end

local function describeLineage(lineage: { string }): string
	local names = {}
	for index, petId in lineage do
		if index > MAX_LINEAGE_NAMES then
			table.insert(names, `+{#lineage - MAX_LINEAGE_NAMES}`)
			break
		end
		local species = Pets.ById[petId]
		table.insert(names, if species then species.displayName else petId)
	end
	return "🧬 " .. table.concat(names, ", ")
end

local function getMutationLuck(): number
	local state = getState()
	return state and state.fusion and state.fusion.mutationLuck or 1
end

local function invoke(remoteName: string, ...: any)
	if isBusy then
		return
	end
	isBusy = true
	local arguments = table.pack(...)
	task.spawn(function()
		-- Failures the player should know about come back as server toasts.
		local isOk, isAccepted = pcall(function()
			return Remotes.getFunction(remoteName):InvokeServer(table.unpack(arguments, 1, arguments.n))
		end)
		isBusy = false
		if not isOk then
			Notifications.toast("Something went wrong, try again!", "error")
		elseif isAccepted and remoteName == "StartFusion" then
			table.clear(selectedUids)
			FusionPanel.refresh()
		end
	end)
end

-- Cards ---------------------------------------------------------------------------------

local function overlayButton(parent: GuiObject, onClick: () -> ())
	local button = Components.create("TextButton", {
		Name = "Hitbox",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 5,
		Parent = parent,
	})
	button.Activated:Connect(onClick)
	return button
end

-- A parent pet card (or an empty "?" slot when pet is nil).
local function buildSlotCard(parent: GuiObject, x: number, pet, onClick: (() -> ())?)
	local rarity = if pet then PetInfo.getRarity(pet) else nil
	local card = PanelWidgets.card(parent, {
		color = if rarity then (if rarity.isRainbow then Theme.PURPLE else rarity.color) else Theme.GREY,
		size = UDim2.fromOffset(SLOT_SIZE.X, SLOT_SIZE.Y),
	})
	card.Position = UDim2.fromOffset(x, 0)

	if pet then
		local holder = Components.create("Frame", { Size = UDim2.new(1, -12, 0, 110), Position = UDim2.fromOffset(6, 6), BackgroundTransparency = 1, Parent = card })
		Components.petRecordViewport(holder, pet)
		Components.label({ Text = PetInfo.getFullName(pet), Size = UDim2.new(1, -10, 0, 22), Position = UDim2.fromOffset(5, 118), Parent = card })
		local rarityLabel = Components.label({ Text = rarity.displayName, Size = UDim2.new(1, -10, 0, 18), Position = UDim2.fromOffset(5, 140), Parent = card })
		Components.applyRarityColor(rarityLabel, rarity)
		Components.label({ Text = NumberFormat.moneyPerSecond(PetMath.getPetIncome(pet)), Size = UDim2.new(1, -10, 0, 18), Position = UDim2.fromOffset(5, 162), TextColor3 = Theme.MONEY, Parent = card })
	else
		Components.label({ Text = "?", Size = UDim2.new(1, 0, 0, 90), Position = UDim2.fromOffset(0, 20), Parent = card })
		Components.label({ Text = "Pick a pet below", Size = UDim2.new(1, -16, 0, 24), Position = UDim2.fromOffset(8, 130), Parent = card })
	end
	if onClick then
		overlayButton(card, onClick)
	end
	return card
end

local function buildResultCard(parent: GuiObject, result, parentPets: { any }?)
	local resultPet = if result then asPetRecord(result) else nil
	local rarity = if resultPet then PetInfo.getRarity(resultPet) else nil
	local card = PanelWidgets.card(parent, {
		color = if rarity then Theme.darken(rarity.color, 0.15) else Theme.FUSION,
		size = UDim2.fromOffset(RESULT_SIZE.X, RESULT_SIZE.Y),
	})
	card.Position = UDim2.fromOffset(RESULT_X, 0)

	local holder = Components.create("Frame", {
		Size = UDim2.fromOffset(170, 170),
		Position = UDim2.fromOffset(10, 13),
		BackgroundColor3 = Theme.OUTLINE,
		BackgroundTransparency = 0.35,
		Parent = card,
	}, { Components.corner(14) })

	if not resultPet or not rarity then
		Components.label({ Text = "?", Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Parent = holder })
		Components.label({ Text = "Pick two pets to see\nwhat they become!", Size = UDim2.fromOffset(220, 70), Position = UDim2.fromOffset(190, 63), Parent = card })
		return card
	end

	Components.petRecordViewport(holder, resultPet)
	local columnX = 190
	local columnWidth = RESULT_SIZE.X - columnX - 10
	Components.label({ Text = PetInfo.getDisplayName(resultPet), Size = UDim2.fromOffset(columnWidth, 32), Position = UDim2.fromOffset(columnX, 8), TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
	local tierLabel = Components.label({ Text = `{rarity.displayName}  •  ⚖️ {NumberFormat.weightKg(PetMath.getPetWeightKg(resultPet))}`, Size = UDim2.fromOffset(columnWidth, 20), Position = UDim2.fromOffset(columnX, 42), TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
	tierLabel.TextColor3 = Theme.lighten(rarity.color, 0.5)
	Components.label({ Text = `💰 {NumberFormat.moneyPerSecond(FusionGenetics.getResultIncome(result))}`, Size = UDim2.fromOffset(columnWidth, 28), Position = UDim2.fromOffset(columnX, 64), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Theme.MONEY, Parent = card })
	if parentPets then
		local parentsIncome = PetMath.getPetIncome(parentPets[1]) + PetMath.getPetIncome(parentPets[2])
		Components.label({ Text = `(both now: {NumberFormat.moneyPerSecond(parentsIncome)})`, Size = UDim2.fromOffset(columnWidth, 16), Position = UDim2.fromOffset(columnX, 93), TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
	end
	Components.label({ Text = describeModifiers(result.modifiers), Size = UDim2.fromOffset(columnWidth, 20), Position = UDim2.fromOffset(columnX, 112), TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
	Components.label({ Text = describeMutations(result.modifiers, getMutationLuck()), Size = UDim2.fromOffset(columnWidth, 32), Position = UDim2.fromOffset(columnX, 134), TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true, Parent = card })
	Components.label({ Text = describeLineage(result.fusion.lineage), Size = UDim2.fromOffset(columnWidth, 16), Position = UDim2.fromOffset(columnX, 170), TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
	return card
end

local function buildRowSymbols(row: Frame, firstSymbol: string, secondSymbol: string)
	Components.label({ Text = firstSymbol, Size = UDim2.fromOffset(46, 56), Position = UDim2.fromOffset(SLOT_SIZE.X - 5, 70), TextColor3 = Theme.FUSION, Parent = row })
	Components.label({ Text = secondSymbol, Size = UDim2.fromOffset(46, 56), Position = UDim2.fromOffset(SLOT_SIZE.X * 2 + 41, 70), TextColor3 = Theme.FUSION, Parent = row })
end

-- Pick view ---------------------------------------------------------------------------------

local function getPreview(state)
	local petA, petB = getSelectedPets(state)
	if not petA or not petB then
		return nil, nil, nil
	end
	return FusionGenetics.createResult(petA, petB), petA, petB
end

local function toggleSelection(uid: string)
	local index = table.find(selectedUids, uid)
	if index then
		table.remove(selectedUids, index)
	elseif #selectedUids < 2 then
		table.insert(selectedUids, uid)
	else
		selectedUids[2] = uid
	end
	confirmUntil = 0
	FusionPanel.refresh()
end

local function clearSlot(slotIndex: number)
	if selectedUids[slotIndex] then
		table.remove(selectedUids, slotIndex)
		confirmUntil = 0
		FusionPanel.refresh()
	end
end

local function updatePickHighlights()
	for uid, card in pickCards do
		local stroke = card:FindFirstChildOfClass("UIStroke") :: UIStroke
		local check = card:FindFirstChild("Check") :: TextLabel
		local slotIndex = table.find(selectedUids, uid)
		stroke.Color = if slotIndex then Theme.YELLOW else Theme.OUTLINE
		stroke.Thickness = if slotIndex then 6 else 3
		check.Visible = slotIndex ~= nil
		check.Text = if slotIndex == 1 then "A" else "B"
	end
end

local function getEligiblePets(state): { any }
	local list = {}
	for _, pet in state.pets do
		if FusionGenetics.isEligible(pet) then
			table.insert(list, pet)
		end
	end
	table.sort(list, function(first, second)
		local firstIncome, secondIncome = PetMath.getPetIncome(first), PetMath.getPetIncome(second)
		if firstIncome ~= secondIncome then
			return firstIncome > secondIncome
		end
		return first.uid < second.uid
	end)
	return list
end

local function renderPickGrid(state)
	local eligible = getEligiblePets(state)
	local parts = {}
	for _, pet in eligible do
		table.insert(parts, pet.uid .. (if pet.isInPen then "1" else "0"))
	end
	local signature = table.concat(parts, ",")
	if signature == pickSignature then
		updatePickHighlights()
		return
	end
	pickSignature = signature

	Components.clearChildren(pickGrid, { "UICorner", "UIPadding", "UIGridLayout" })
	table.clear(pickCards)
	for order, pet in eligible do
		if order > MAX_PICK_CARDS then
			break
		end
		local rarity = PetInfo.getRarity(pet)
		local card = PanelWidgets.card(pickGrid, { color = if rarity.isRainbow then Theme.PURPLE else rarity.color, layoutOrder = order })
		local holder = Components.create("Frame", { Size = UDim2.new(1, -12, 0, 84), Position = UDim2.fromOffset(6, 6), BackgroundTransparency = 1, Parent = card })
		Components.petRecordViewport(holder, pet)
		Components.label({ Text = PetInfo.getDisplayName(pet), Size = UDim2.new(1, -8, 0, 20), Position = UDim2.fromOffset(4, 92), Parent = card })
		Components.label({ Text = rarity.displayName, Size = UDim2.new(1, -8, 0, 14), Position = UDim2.fromOffset(4, 113), Parent = card })
		Components.label({ Text = NumberFormat.moneyPerSecond(PetMath.getPetIncome(pet)), Size = UDim2.new(1, -8, 0, 16), Position = UDim2.fromOffset(4, 129), TextColor3 = Theme.MONEY, Parent = card })
		if pet.isInPen then
			local tag = Components.create("Frame", { Size = UDim2.fromOffset(44, 18), Position = UDim2.fromOffset(6, 6), BackgroundColor3 = Theme.GREEN, ZIndex = 3, Parent = card }, { Components.corner(6), Components.stroke(2) })
			Components.label({ Text = "PEN", Size = UDim2.fromScale(0.9, 0.85), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 4, Parent = tag })
		end
		local check = Components.label({ Name = "Check", Text = "A", Size = UDim2.fromOffset(30, 30), Position = UDim2.new(1, -4, 0, 4), AnchorPoint = Vector2.new(1, 0), TextColor3 = Theme.YELLOW, ZIndex = 4, Visible = false, Parent = card })
		check.Visible = false
		overlayButton(card, function()
			toggleSelection(pet.uid)
		end)
		pickCards[pet.uid] = card
	end
	emptyHint.Visible = #eligible == 0
	updatePickHighlights()
end

local function renderSlots(state)
	local petA, petB = getSelectedPets(state)
	local signature = `{if petA then petA.uid else "-"}|{if petB then petB.uid else "-"}`
	if signature == selectionSignature then
		return
	end
	selectionSignature = signature

	Components.clearChildren(slotsRow)
	buildSlotCard(slotsRow, 0, petA, function()
		clearSlot(1)
	end)
	buildSlotCard(slotsRow, SLOT_SIZE.X + 46, petB, function()
		clearSlot(2)
	end)
	buildRowSymbols(slotsRow, "+", "=")
	local result = if petA and petB then FusionGenetics.createResult(petA, petB) else nil
	buildResultCard(slotsRow, result, if petA and petB then { petA, petB } else nil)
end

local function refreshFuseButton(state)
	local result, petA, petB = getPreview(state)
	if not result or not petA or not petB then
		Components.setButtonText(fuseButton, "PICK 2 PETS")
		Components.setButtonColor(fuseButton, Theme.GREY)
		local minimum = Rarities.List[FusionConfig.MIN_RARITY_ORDER]
		infoLabel.Text = `Fuse two {minimum and minimum.displayName or ""}+ pets (or fusions) into a brand new, stronger pet.\nIt keeps the looks and modifiers of both - and fusions can be fused again, forever!`
		return
	end
	local cost = FusionGenetics.getCost(petA, petB)
	local duration = FusionGenetics.getDurationSeconds(result.tier)
	local canAfford = StateController.getMoney() >= cost
	local isConfirming = os.clock() < confirmUntil
	Components.setButtonText(fuseButton, if isConfirming then `CONFIRM? {NumberFormat.money(cost)}` else `🧪 FUSE  {NumberFormat.money(cost)}`)
	Components.setButtonColor(fuseButton, if not canAfford then Theme.GREY elseif isConfirming then Theme.ORANGE else Theme.FUSION)
	infoLabel.Text = `⏳ Takes {NumberFormat.duration(duration)} (keeps going while you're offline)\nBoth pets stay inside the machine until it's done.`
end

local function onFuseClicked()
	local state = getState()
	local result, petA, petB = getPreview(state)
	if not result or not petA or not petB then
		Notifications.toast("Pick two pets first!", "info")
		return
	end
	local cost = FusionGenetics.getCost(petA, petB)
	if StateController.getMoney() < cost then
		Notifications.toast(`You need {NumberFormat.money(cost - StateController.getMoney())} more!`, "error")
		ShopPanel.openTab("Money")
		return
	end
	if os.clock() >= confirmUntil then
		confirmUntil = os.clock() + CONFIRM_WINDOW_SECONDS
		refreshFuseButton(state)
		return
	end
	confirmUntil = 0
	invoke("StartFusion", petA.uid, petB.uid)
end

-- Fusing view ---------------------------------------------------------------------------------

local function renderActive(active)
	local signature = `{active.startedAt}:{active.readyAt}`
	if signature == activeSignature then
		return
	end
	activeSignature = signature
	confirmUntil = 0

	Components.clearChildren(activeRow)
	buildSlotCard(activeRow, 0, active.parents[1], nil)
	buildSlotCard(activeRow, SLOT_SIZE.X + 46, active.parents[2], nil)
	buildRowSymbols(activeRow, "+", "➜")
	buildResultCard(activeRow, active.result, active.parents)
end

local function refreshActiveTimer()
	local active = getActive()
	if not active then
		return
	end
	local now = workspace:GetServerTimeNow()
	local total = math.max(1, active.readyAt - active.startedAt)
	local progress = math.clamp((now - active.startedAt) / total, 0, 1)
	local isReady = now >= active.readyAt
	progressFill.Size = UDim2.fromScale(progress, 1)
	progressFill.BackgroundColor3 = if isReady then Theme.GREEN else Theme.FUSION

	if isReady then
		timerLabel.Text = "✅ Your fusion is READY!"
		Components.setButtonText(actionButton, "COLLECT!")
		Components.setButtonColor(actionButton, Theme.GREEN)
		noteLabel.Text = "Collect it to meet your new pet!"
	else
		local refund = math.floor((active.cost or 0) * FusionConfig.CANCEL_REFUND_RATE)
		local isConfirming = os.clock() < confirmUntil
		timerLabel.Text = `⏳ {NumberFormat.duration(active.readyAt - now)} left  ({math.floor(progress * 100)}%)`
		Components.setButtonText(actionButton, if isConfirming then "SURE? CANCEL" else "CANCEL")
		Components.setButtonColor(actionButton, if isConfirming then Theme.ORANGE else Theme.RED)
		noteLabel.Text = `Cancelling gives your pets back and refunds {NumberFormat.money(refund)} ({math.floor(FusionConfig.CANCEL_REFUND_RATE * 100)}% of the price).`
	end
end

local function onActionClicked()
	local active = getActive()
	if not active then
		return
	end
	if workspace:GetServerTimeNow() >= active.readyAt then
		invoke("ClaimFusion")
		return
	end
	if os.clock() >= confirmUntil then
		confirmUntil = os.clock() + CONFIRM_WINDOW_SECONDS
		refreshActiveTimer()
		return
	end
	confirmUntil = 0
	invoke("CancelFusion")
end

-- Panel ---------------------------------------------------------------------------------------

function FusionPanel.refresh()
	if not UIManager.isOpen(PANEL_NAME) then
		return
	end
	local state = getState()
	if not state then
		return
	end
	local active = getActive()
	pickView.Visible = active == nil
	activeView.Visible = active ~= nil
	if active then
		selectionSignature = ""
		renderActive(active)
		refreshActiveTimer()
		return
	end
	activeSignature = ""

	-- Drop selections that are no longer valid (pet fused, deleted, ...).
	for index = #selectedUids, 1, -1 do
		local pet = state.pets[selectedUids[index]]
		if not pet or not FusionGenetics.isEligible(pet) then
			table.remove(selectedUids, index)
		end
	end
	renderSlots(state)
	renderPickGrid(state)
	refreshFuseButton(state)
end

local function buildPickView(content: Frame)
	pickView = Components.create("Frame", { Name = "Pick", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Parent = content })
	slotsRow = Components.create("Frame", { Name = "Slots", Size = UDim2.new(1, 0, 0, SLOT_SIZE.Y), BackgroundTransparency = 1, Parent = pickView })

	fuseButton = Components.button({
		text = "PICK 2 PETS",
		color = Theme.GREY,
		size = UDim2.fromOffset(320, 54),
		position = UDim2.fromOffset(0, SLOT_SIZE.Y + 8),
		parent = pickView,
		onClick = onFuseClicked,
	})
	infoLabel = Components.label({
		Text = "",
		Size = UDim2.new(1, -334, 0, 50),
		Position = UDim2.fromOffset(334, SLOT_SIZE.Y + 10),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.TEXT_DARK,
		Parent = pickView,
	})

	pickGrid = PanelWidgets.scrollGrid(pickView, { cellSize = PICK_CELL, topOffset = GRID_TOP, padding = 8 })
	local minimum = Rarities.List[FusionConfig.MIN_RARITY_ORDER]
	emptyHint = Components.label({
		Text = `You have no pets that can be fused yet.\nHatch {minimum and minimum.displayName or "rare"} or better pets first!`,
		Size = UDim2.new(1, -40, 0, 60),
		Position = UDim2.new(0.5, 0, 0, GRID_TOP + 80),
		AnchorPoint = Vector2.new(0.5, 0),
		TextColor3 = Theme.TEXT_DARK,
		Visible = false,
		Parent = pickView,
	})
end

local function buildActiveView(content: Frame)
	activeView = Components.create("Frame", { Name = "Fusing", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, Parent = content })
	activeRow = Components.create("Frame", { Name = "Row", Size = UDim2.new(1, 0, 0, SLOT_SIZE.Y), BackgroundTransparency = 1, Parent = activeView })
	progressFill = PanelWidgets.progressBar(activeView, {
		size = UDim2.new(1, 0, 0, 30),
		position = UDim2.fromOffset(0, SLOT_SIZE.Y + 16),
		color = Theme.FUSION,
		progress = 0,
	})
	timerLabel = Components.label({ Text = "", Size = UDim2.new(1, 0, 0, 36), Position = UDim2.fromOffset(0, SLOT_SIZE.Y + 54), TextColor3 = Theme.TEXT_DARK, Parent = activeView })
	actionButton = Components.button({
		text = "CANCEL",
		color = Theme.RED,
		size = UDim2.fromOffset(320, 66),
		position = UDim2.new(0.5, 0, 0, SLOT_SIZE.Y + 100),
		anchorPoint = Vector2.new(0.5, 0),
		parent = activeView,
		onClick = onActionClicked,
	})
	noteLabel = Components.label({ Text = "", Size = UDim2.new(1, -40, 0, 24), Position = UDim2.new(0.5, 0, 0, SLOT_SIZE.Y + 178), AnchorPoint = Vector2.new(0.5, 0), TextColor3 = Theme.TEXT_DARK, Parent = activeView })
end

local function closeWhenFarFromMachine()
	local character = Players.LocalPlayer.Character
	local machinePosition = FusionController.getMachinePosition()
	if not character or not machinePosition then
		return
	end
	if (character:GetPivot().Position - machinePosition).Magnitude > MAX_DISTANCE_FROM_MACHINE then
		UIManager.close(PANEL_NAME)
	end
end

function FusionPanel.start()
	window = UIManager.createWindow({ name = PANEL_NAME, title = "FUSION MACHINE", icon = "Fusion", color = Theme.FUSION, size = Vector2.new(880, 580) })
	buildPickView(window.content)
	buildActiveView(window.content)

	window.opened:connect(function()
		pickSignature, selectionSignature, activeSignature = "", "", ""
		confirmUntil = 0
		FusionPanel.refresh()
	end)
	FusionController.promptTriggered:connect(function()
		UIManager.open(PANEL_NAME)
	end)
	StateController.changed:connect(FusionPanel.refresh)
	StateController.moneyChanged:connect(function()
		local state = getState()
		if state and UIManager.isOpen(PANEL_NAME) and not getActive() then
			refreshFuseButton(state)
		end
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(deltaTime)
		if not UIManager.isOpen(PANEL_NAME) then
			return
		end
		elapsed += deltaTime
		if elapsed < TIMER_REFRESH_SECONDS then
			return
		end
		elapsed = 0
		local state = getState()
		if getActive() then
			refreshActiveTimer()
		elseif state then
			refreshFuseButton(state)
		end
		closeWhenFarFromMachine()
	end)
end

return FusionPanel
