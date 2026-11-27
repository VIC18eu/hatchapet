--[[
	FusionCards: the pet cards of the fusion panel.

	  parent card   one of the two pets going in (or an empty "?" slot)
	  result card   the pet they become: name, tier, weight, income, modifiers, mutation
	                chances, ability and lineage
	  pick card     a pet in the pick grid (with a PEN tag and an A / B check mark)

	A fusion row is: parent A + parent B = result (or ➜ while fusing).
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local FusionGenetics = require(Shared.FusionGenetics)
local NumberFormat = require(Shared.Util.NumberFormat)
local PetInfo = require(Shared.PetInfo)
local PetMath = require(Shared.PetMath)

local Components = require(script.Parent.Parent.Components)
local PanelWidgets = require(script.Parent.Parent.PanelWidgets)
local Theme = require(script.Parent.Parent.Theme)
local FusionSession = require(script.Parent.FusionSession)
local FusionText = require(script.Parent.FusionText)

local PARENT_CARD_SIZE = Vector2.new(170, 196)
local RESULT_CARD_SIZE = Vector2.new(420, 196)
local RESULT_CARD_X = 432
-- The result card's text column, right of the pet.
local RESULT_TEXT_X = 190
local RESULT_TEXT_WIDTH = RESULT_CARD_SIZE.X - RESULT_TEXT_X - 10
-- Space between the two parent cards, where the "+" goes.
local SYMBOL_GAP = 46
local TRAIT_COLOR = Color3.fromRGB(255, 226, 122)

local FusionCards = {
	ROW_HEIGHT = PARENT_CARD_SIZE.Y,
}

-- An invisible button over the whole card.
local function addHitbox(card: GuiObject, onClick: () -> ())
	local button = Components.create("TextButton", {
		Name = "Hitbox",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 5,
		Parent = card,
	})
	button.Activated:Connect(onClick)
end

-- Rainbow rarities have no single colour: their cards are purple.
local function getCardColor(rarity): Color3
	return if rarity.isRainbow then Theme.PURPLE else rarity.color
end

-- Parent card ---------------------------------------------------------------------------------

local function addParentDetails(card: Frame, pet)
	local rarity = PetInfo.getRarity(pet)
	local holder = Components.create("Frame", { Size = UDim2.new(1, -12, 0, 110), Position = UDim2.fromOffset(6, 6), BackgroundTransparency = 1, Parent = card })
	Components.petRecordViewport(holder, pet)
	Components.label({ Text = PetInfo.getFullName(pet), Size = UDim2.new(1, -10, 0, 22), Position = UDim2.fromOffset(5, 118), Parent = card })
	local rarityLabel = Components.label({ Text = `{PetInfo.getCategory(pet).icon} {rarity.displayName}`, Size = UDim2.new(1, -10, 0, 18), Position = UDim2.fromOffset(5, 140), Parent = card })
	Components.applyRarityColor(rarityLabel, rarity)
	Components.label({ Text = NumberFormat.moneyPerSecond(PetMath.getPetIncome(pet)), Size = UDim2.new(1, -10, 0, 18), Position = UDim2.fromOffset(5, 162), TextColor3 = Theme.MONEY, Parent = card })
end

local function addEmptyParent(card: Frame)
	Components.label({ Text = "?", Size = UDim2.new(1, 0, 0, 90), Position = UDim2.fromOffset(0, 20), Parent = card })
	Components.label({ Text = "Pick a pet below", Size = UDim2.new(1, -16, 0, 24), Position = UDim2.fromOffset(8, 130), Parent = card })
end

-- Parent `slot` (1 = A, 2 = B) of a fusion row; tapping it calls onClick when given.
local function buildParentCard(row: GuiObject, slot: number, pet, onClick: (() -> ())?)
	local card = PanelWidgets.card(row, {
		color = if pet then getCardColor(PetInfo.getRarity(pet)) else Theme.GREY,
		size = UDim2.fromOffset(PARENT_CARD_SIZE.X, PARENT_CARD_SIZE.Y),
	})
	card.Position = UDim2.fromOffset((slot - 1) * (PARENT_CARD_SIZE.X + SYMBOL_GAP), 0)
	if pet then
		addParentDetails(card, pet)
	else
		addEmptyParent(card)
	end
	if onClick then
		addHitbox(card, onClick)
	end
end

-- Result card ---------------------------------------------------------------------------------

local function addResultLine(card: Frame, text: string, top: number, height: number, properties: { [string]: any }?): TextLabel
	local label = Components.label({
		Text = text,
		Size = UDim2.fromOffset(RESULT_TEXT_WIDTH, height),
		Position = UDim2.fromOffset(RESULT_TEXT_X, top),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = card,
	})
	for key, value in properties or {} do
		(label :: any)[key] = value
	end
	return label
end

local function addResultPlaceholder(card: Frame, holder: Frame)
	Components.label({ Text = "?", Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Parent = holder })
	Components.label({ Text = "Pick two pets to see\nwhat they become!", Size = UDim2.fromOffset(220, 70), Position = UDim2.fromOffset(190, 63), Parent = card })
end

local function addResultDetails(card: Frame, result, resultPet, rarity, parentPets: { any }?)
	addResultLine(card, PetInfo.getDisplayName(resultPet), 8, 32)
	local tierLabel = addResultLine(card, `{rarity.displayName}  •  ⚖️ {NumberFormat.weightKg(PetMath.getPetWeightKg(resultPet))}`, 42, 20)
	tierLabel.TextColor3 = Theme.lighten(rarity.color, 0.5)
	addResultLine(card, `💰 {NumberFormat.moneyPerSecond(FusionGenetics.getResultIncome(result))}`, 64, 28, { TextColor3 = Theme.MONEY })
	if parentPets then
		local parentsIncome = PetMath.getPetIncome(parentPets[1]) + PetMath.getPetIncome(parentPets[2])
		addResultLine(card, `(both now: {NumberFormat.moneyPerSecond(parentsIncome)})`, 93, 16)
	end
	addResultLine(card, FusionText.describeModifiers(result.modifiers), 112, 18)
	addResultLine(card, FusionText.describeMutations(result.modifiers, FusionSession.getMutationLuck()), 131, 22, { TextWrapped = true })
	addResultLine(card, FusionText.describeAbility(resultPet), 154, 18, { TextColor3 = TRAIT_COLOR })
	addResultLine(card, FusionText.describeLineage(result.fusion.lineage), 174, 16)
end

-- The pet a fusion makes (a "?" until two pets are picked). `parentPets` adds their income.
local function buildResultCard(row: GuiObject, result, parentPets: { any }?)
	local resultPet = if result then FusionText.asPetRecord(result) else nil
	local rarity = if resultPet then PetInfo.getRarity(resultPet) else nil
	local card = PanelWidgets.card(row, {
		color = if rarity then Theme.darken(rarity.color, 0.15) else Theme.FUSION,
		size = UDim2.fromOffset(RESULT_CARD_SIZE.X, RESULT_CARD_SIZE.Y),
	})
	card.Position = UDim2.fromOffset(RESULT_CARD_X, 0)

	local holder = Components.create("Frame", {
		Size = UDim2.fromOffset(170, 170),
		Position = UDim2.fromOffset(10, 13),
		BackgroundColor3 = Theme.OUTLINE,
		BackgroundTransparency = 0.35,
		Parent = card,
	}, { Components.corner(14) })

	if not resultPet or not rarity then
		addResultPlaceholder(card, holder)
		return
	end
	Components.petRecordViewport(holder, resultPet)
	addResultDetails(card, result, resultPet, rarity, parentPets)
end

-- "+" between the parents and "=" (or "➜") before the result.
local function addRowSymbols(row: Frame, joinSymbol: string, resultSymbol: string)
	Components.label({ Text = joinSymbol, Size = UDim2.fromOffset(46, 56), Position = UDim2.fromOffset(PARENT_CARD_SIZE.X - 5, 70), TextColor3 = Theme.FUSION, Parent = row })
	Components.label({ Text = resultSymbol, Size = UDim2.fromOffset(46, 56), Position = UDim2.fromOffset(PARENT_CARD_SIZE.X * 2 + 41, 70), TextColor3 = Theme.FUSION, Parent = row })
end

export type RowOptions = {
	resultSymbol: string,
	-- Tapping a parent card (pick view: removes it from the selection).
	onParentClicked: ((slot: number) -> ())?,
}

-- Redraws a fusion row: parent A + parent B, then the result.
function FusionCards.buildRow(row: Frame, petA, petB, result, options: RowOptions)
	local onParentClicked = options.onParentClicked
	local function getParentClick(slot: number): (() -> ())?
		if not onParentClicked then
			return nil
		end
		return function()
			onParentClicked(slot)
		end
	end

	Components.clearChildren(row)
	buildParentCard(row, 1, petA, getParentClick(1))
	buildParentCard(row, 2, petB, getParentClick(2))
	addRowSymbols(row, "+", options.resultSymbol)
	buildResultCard(row, result, if petA and petB then { petA, petB } else nil)
end

-- Pick card -----------------------------------------------------------------------------------

local function addPenTag(card: Frame)
	local tag = Components.create("Frame", {
		Size = UDim2.fromOffset(44, 18),
		Position = UDim2.fromOffset(6, 6),
		BackgroundColor3 = Theme.GREEN,
		ZIndex = 3,
		Parent = card,
	}, { Components.corner(6), Components.stroke(2) })
	Components.label({ Text = "PEN", Size = UDim2.fromScale(0.9, 0.85), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 4, Parent = tag })
end

-- A pet of the pick grid; tapping it picks or unpicks it.
function FusionCards.buildPickCard(grid: Instance, pet, order: number, onClick: () -> ()): Frame
	local rarity = PetInfo.getRarity(pet)
	local card = PanelWidgets.card(grid, { color = getCardColor(rarity), layoutOrder = order })
	local holder = Components.create("Frame", { Size = UDim2.new(1, -12, 0, 84), Position = UDim2.fromOffset(6, 6), BackgroundTransparency = 1, Parent = card })
	Components.petRecordViewport(holder, pet)
	Components.label({ Text = PetInfo.getDisplayName(pet), Size = UDim2.new(1, -8, 0, 20), Position = UDim2.fromOffset(4, 92), Parent = card })
	Components.label({ Text = `{PetInfo.getCategory(pet).icon} {rarity.displayName}`, Size = UDim2.new(1, -8, 0, 14), Position = UDim2.fromOffset(4, 113), Parent = card })
	Components.label({ Text = NumberFormat.moneyPerSecond(PetMath.getPetIncome(pet)), Size = UDim2.new(1, -8, 0, 16), Position = UDim2.fromOffset(4, 129), TextColor3 = Theme.MONEY, Parent = card })
	if pet.isInPen then
		addPenTag(card)
	end
	Components.label({
		Name = "Check",
		Text = "A",
		Size = UDim2.fromOffset(30, 30),
		Position = UDim2.new(1, -4, 0, 4),
		AnchorPoint = Vector2.new(1, 0),
		TextColor3 = Theme.YELLOW,
		ZIndex = 4,
		Visible = false,
		Parent = card,
	})
	addHitbox(card, onClick)
	return card
end

-- Yellow outline and an "A" / "B" mark while the pet is picked as parent A / B.
function FusionCards.showPicked(card: Frame, pickedAs: number?)
	local stroke = card:FindFirstChildOfClass("UIStroke") :: UIStroke
	local check = card:FindFirstChild("Check") :: TextLabel
	stroke.Color = if pickedAs then Theme.YELLOW else Theme.OUTLINE
	stroke.Thickness = if pickedAs then 6 else 3
	check.Visible = pickedAs ~= nil
	check.Text = if pickedAs == 1 then "A" else "B"
end

return FusionCards
