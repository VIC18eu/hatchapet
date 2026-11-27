--[[
	PickView: the fusion panel's view of a free slot.

	Pick two pets (pen or inventory) in the grid and see the EXACT pet they will become
	(same shared maths as the server), its income, price and time, then fuse with a
	two-tap confirm. Tapping a picked parent card removes it again.
	The row and the grid are only rebuilt when the picked pets or the pet list change.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local FusionConfig = require(Shared.Config.Fusion)
local FusionGenetics = require(Shared.FusionGenetics)
local NumberFormat = require(Shared.Util.NumberFormat)
local PetMath = require(Shared.PetMath)
local Rarities = require(Shared.Config.Rarities)

local Components = require(script.Parent.Parent.Components)
local Notifications = require(script.Parent.Parent.Notifications)
local PanelWidgets = require(script.Parent.Parent.PanelWidgets)
local ShopPanel = require(script.Parent.Parent.ShopPanel)
local StateController = require(script.Parent.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Parent.Theme)
local FusionCards = require(script.Parent.FusionCards)
local FusionSession = require(script.Parent.FusionSession)

local MAX_PICK_CARDS = 80
local GRID_TOP = 266
local PICK_CELL = Vector2.new(120, 150)

local PickView = {}

local selectionRow: Frame
local fuseButton: TextButton
local infoLabel: TextLabel
local pickGrid: ScrollingFrame
local emptyHint: TextLabel
local pickCards: { [string]: Frame } = {}
-- What is drawn now, to skip rebuilding the same row / grid.
local gridSignature = ""
local selectionSignature = ""

local function getMinimumRarityName(): string?
	local minimum = Rarities.List[FusionConfig.MIN_RARITY_ORDER]
	return minimum and minimum.displayName
end

-- The fusion the picked pets would make, and the pets (nil while fewer than two are picked).
local function getPreview(state)
	local petA, petB = FusionSession.getSelectedPets(state)
	if not petA or not petB then
		return nil, nil, nil
	end
	return FusionGenetics.createResult(petA, petB), petA, petB
end

-- Selection -------------------------------------------------------------------------------------

-- Picks the pet (as A, then B; a third pick replaces B) or unpicks it.
local function toggleSelection(uid: string)
	local selectedUids = FusionSession.selectedUids
	local index = table.find(selectedUids, uid)
	if index then
		table.remove(selectedUids, index)
	elseif #selectedUids < 2 then
		table.insert(selectedUids, uid)
	else
		selectedUids[2] = uid
	end
	FusionSession.actionConfirm:reset()
	FusionSession.refresh()
end

local function unpickParent(slot: number)
	if FusionSession.selectedUids[slot] then
		table.remove(FusionSession.selectedUids, slot)
		FusionSession.actionConfirm:reset()
		FusionSession.refresh()
	end
end

-- Drops picks that are no longer valid (pet fused, sold, traded...).
local function dropInvalidSelections(state)
	local selectedUids = FusionSession.selectedUids
	for index = #selectedUids, 1, -1 do
		local pet = state.pets[selectedUids[index]]
		if not pet or not FusionGenetics.isEligible(pet) then
			table.remove(selectedUids, index)
		end
	end
end

-- Drawing ---------------------------------------------------------------------------------------

local function renderSelectionRow(state)
	local petA, petB = FusionSession.getSelectedPets(state)
	local signature = `{if petA then petA.uid else "-"}|{if petB then petB.uid else "-"}`
	if signature == selectionSignature then
		return
	end
	selectionSignature = signature
	local result = if petA and petB then FusionGenetics.createResult(petA, petB) else nil
	FusionCards.buildRow(selectionRow, petA, petB, result, { resultSymbol = "=", onParentClicked = unpickParent })
end

-- Eligible pets, best income first (uid breaks ties so the order never jumps).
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

local function getGridSignature(pets: { any }): string
	local parts = {}
	for _, pet in pets do
		table.insert(parts, pet.uid .. (if pet.isInPen then "1" else "0"))
	end
	return table.concat(parts, ",")
end

local function showPicks()
	for uid, card in pickCards do
		FusionCards.showPicked(card, table.find(FusionSession.selectedUids, uid))
	end
end

local function renderPickGrid(state)
	local eligible = getEligiblePets(state)
	local signature = getGridSignature(eligible)
	if signature == gridSignature then
		showPicks()
		return
	end
	gridSignature = signature

	Components.clearChildren(pickGrid, { "UICorner", "UIPadding", "UIGridLayout" })
	table.clear(pickCards)
	for order, pet in eligible do
		if order > MAX_PICK_CARDS then
			break
		end
		pickCards[pet.uid] = FusionCards.buildPickCard(pickGrid, pet, order, function()
			toggleSelection(pet.uid)
		end)
	end
	emptyHint.Visible = #eligible == 0
	showPicks()
end

-- Fuse button -----------------------------------------------------------------------------------

-- "🧪 FUSE $1.2M" (orange "CONFIRM?" once tapped, grey when not affordable), and what fusing means.
function PickView.refreshFuseButton(state)
	local result, petA, petB = getPreview(state)
	if not result or not petA or not petB then
		Components.setButtonText(fuseButton, "PICK 2 PETS")
		Components.setButtonColor(fuseButton, Theme.GREY)
		infoLabel.Text = `Fuse two {getMinimumRarityName() or ""}+ pets (or fusions) into a brand new, stronger pet.\nSame category (🦴+🦴) = a special ability that levels up! Mixed = Hybrid.`
		return
	end
	local cost = FusionGenetics.getCost(petA, petB)
	local duration = FusionGenetics.getDurationSeconds(result.tier)
	local canAfford = StateController.getMoney() >= cost
	local isConfirming = FusionSession.actionConfirm:isArmed()
	Components.setButtonText(fuseButton, if isConfirming then `CONFIRM? {NumberFormat.money(cost)}` else `🧪 FUSE  {NumberFormat.money(cost)}`)
	Components.setButtonColor(fuseButton, if not canAfford then Theme.GREY elseif isConfirming then Theme.ORANGE else Theme.FUSION)
	infoLabel.Text = `⏳ Takes {NumberFormat.duration(duration)} (keeps going while you're offline)\nBoth pets stay inside the machine until it's done.`
end

local function onFusePressed()
	local state = StateController.get()
	local result, petA, petB = getPreview(state)
	if not result or not petA or not petB then
		Notifications.toast("Pick two pets first!", "info")
		return
	end
	local cost = FusionGenetics.getCost(petA, petB)
	local missing = cost - StateController.getMoney()
	if missing > 0 then
		Notifications.toast(`You need {NumberFormat.money(missing)} more!`, "error")
		ShopPanel.openTab("Money")
		return
	end
	FusionSession.runAfterConfirm(FusionSession.actionConfirm, function()
		PickView.refreshFuseButton(state)
	end, function()
		FusionSession.invoke("StartFusion", petA.uid, petB.uid, FusionSession.selectedSlot)
	end)
end

-- Public ----------------------------------------------------------------------------------------

function PickView.build(view: Frame)
	selectionRow = Components.create("Frame", { Name = "Slots", Size = UDim2.new(1, 0, 0, FusionCards.ROW_HEIGHT), BackgroundTransparency = 1, Parent = view })
	fuseButton = Components.button({
		text = "PICK 2 PETS",
		color = Theme.GREY,
		size = UDim2.fromOffset(320, 54),
		position = UDim2.fromOffset(0, FusionCards.ROW_HEIGHT + 8),
		parent = view,
		onClick = onFusePressed,
	})
	infoLabel = Components.label({
		Text = "",
		Size = UDim2.new(1, -334, 0, 50),
		Position = UDim2.fromOffset(334, FusionCards.ROW_HEIGHT + 10),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.TEXT_DARK,
		Parent = view,
	})

	pickGrid = PanelWidgets.scrollGrid(view, { cellSize = PICK_CELL, topOffset = GRID_TOP, padding = 8 })
	emptyHint = Components.label({
		Text = `You have no pets that can be fused yet.\nHatch {getMinimumRarityName() or "rare"} or better pets first!`,
		Size = UDim2.new(1, -40, 0, 60),
		Position = UDim2.new(0.5, 0, 0, GRID_TOP + 80),
		AnchorPoint = Vector2.new(0.5, 0),
		TextColor3 = Theme.TEXT_DARK,
		Visible = false,
		Parent = view,
	})
end

function PickView.render(state)
	dropInvalidSelections(state)
	renderSelectionRow(state)
	renderPickGrid(state)
	PickView.refreshFuseButton(state)
end

-- Forget what is drawn so the next render rebuilds it (the grid only when asked).
function PickView.invalidate(shouldRebuildGrid: boolean?)
	selectionSignature = ""
	if shouldRebuildGrid then
		gridSignature = ""
	end
end

return PickView
