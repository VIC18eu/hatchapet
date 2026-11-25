--[[
	Collection index: every species from the lowest to the highest base income,
	silhouettes for undiscovered ones, and which modifiers the player has found for each.

	Modifiers are split in rows: classic ones (Shiny, Gold, ...) and weather mutations
	(`eventId` set). The legend at the top and the dots on every card use the same rows
	and order, so a dot is identified by its position as well as its colour. Dot sizes
	shrink to fit when a row gets more modifiers, so cards never overflow. The window is
	scaled as a whole by UIManager, so everything here is laid out in design pixels.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Categories = require(Shared.Config.Categories)
local Modifiers = require(Shared.Config.Modifiers)
local NumberFormat = require(Shared.Util.NumberFormat)
local Pets = require(Shared.Config.Pets)
local Rarities = require(Shared.Config.Rarities)

local Components = require(script.Parent.Components)
local PanelWidgets = require(script.Parent.PanelWidgets)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Theme)
local UIManager = require(script.Parent.UIManager)

local PANEL_NAME = "Index"
local WINDOW_SIZE = Vector2.new(820, 540)

-- Header above the grid: a summary line, then the legend across the full width so
-- its text stays readable once the window is scaled down on phones.
local CONTENT_WIDTH = WINDOW_SIZE.X - 28 -- UIManager insets the content by 14 px per side
local SUMMARY_HEIGHT = 26
local SUMMARY_GAP = 4
local HEADER_GAP = 8
local LEGEND_ROW_HEIGHT = 24
local LEGEND_ROW_GAP = 2
local LEGEND_DOT_SIZE = 18
local LEGEND_MAX_TEXT_SIZE = 22
local LEGEND_MAX_CHIP_WIDTH = 170

-- Cards.
local CARD_WIDTH = 140
local CARD_INNER_WIDTH = CARD_WIDTH - 10
local CARD_DOTS_TOP = 168
local CARD_BOTTOM_PADDING = 8
local DOT_MAX_SIZE = 20
local DOT_GAP = 5
local DOT_ROW_GAP = 4

type Modifier = Modifiers.Modifier

local IndexPanel = {}

local grid: ScrollingFrame
local discoveredLabel: TextLabel
local lastDiscoveredSignature: string? = nil

-- Classic modifiers first, then weather mutations; empty rows are left out.
local function getModifierRows(): { { Modifier } }
	local classic, weather = {}, {}
	for _, modifier in Modifiers.List do
		table.insert(if modifier.eventId then weather else classic, modifier)
	end
	local rows = {}
	for _, row in { classic, weather } do
		if #row > 0 then
			table.insert(rows, row)
		end
	end
	return rows
end

local MODIFIER_ROWS = getModifierRows()

-- Species from the lowest to the highest base income (ties keep the config order).
local function getSpeciesByIncome(): { Pets.PetSpecies }
	local configOrder = {}
	for index, species in Pets.List do
		configOrder[species] = index
	end
	local sorted = table.clone(Pets.List)
	table.sort(sorted, function(a, b)
		if a.baseIncome ~= b.baseIncome then
			return a.baseIncome < b.baseIncome
		end
		return configOrder[a] < configOrder[b]
	end)
	return sorted
end

local SPECIES_BY_INCOME = getSpeciesByIncome()

local function getLongestRowLength(): number
	local longest = 0
	for _, row in MODIFIER_ROWS do
		longest = math.max(longest, #row)
	end
	return longest
end

-- Largest dot that lets the longest row fit inside a card.
local DOT_SIZE = math.min(DOT_MAX_SIZE, math.floor((CARD_INNER_WIDTH - (getLongestRowLength() - 1) * DOT_GAP) / getLongestRowLength()))
local CARD_HEIGHT = CARD_DOTS_TOP + #MODIFIER_ROWS * (DOT_SIZE + DOT_ROW_GAP) - DOT_ROW_GAP + CARD_BOTTOM_PADDING
local LEGEND_HEIGHT = #MODIFIER_ROWS * (LEGEND_ROW_HEIGHT + LEGEND_ROW_GAP) - LEGEND_ROW_GAP
local HEADER_HEIGHT = SUMMARY_HEIGHT + SUMMARY_GAP + LEGEND_HEIGHT

local function getDiscoveredSignature(discovered): string
	local parts = {}
	for petId, found in discovered do
		for modifierId in found do
			table.insert(parts, petId .. modifierId)
		end
	end
	table.sort(parts)
	return table.concat(parts, ",")
end

local function horizontalList(padding: number, alignment: Enum.HorizontalAlignment): UIListLayout
	return Components.create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = alignment,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, padding),
	})
end

local function modifierDot(parent: Instance, size: number, color: Color3, isLit: boolean, order: number): Frame
	return Components.create("Frame", {
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = if isLit then color else Theme.OUTLINE,
		BackgroundTransparency = if isLit then 0 else 0.5,
		LayoutOrder = order,
		Parent = parent,
	}, { Components.corner(size // 2), Components.stroke(2) })
end

-- Legend: one row per modifier group, each entry a lit dot and the modifier's name.
local function buildLegend(parent: GuiObject)
	local legend = Components.create("Frame", {
		Name = "Legend",
		Size = UDim2.new(1, 0, 0, LEGEND_HEIGHT),
		Position = UDim2.fromOffset(0, SUMMARY_HEIGHT + SUMMARY_GAP),
		BackgroundTransparency = 1,
		Parent = parent,
	}, {
		Components.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Vertical,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, LEGEND_ROW_GAP),
		}),
	})

	local chipWidth = math.min(LEGEND_MAX_CHIP_WIDTH, math.floor(CONTENT_WIDTH / getLongestRowLength()))
	for rowIndex, row in MODIFIER_ROWS do
		local rowFrame = Components.create("Frame", {
			Size = UDim2.new(1, 0, 0, LEGEND_ROW_HEIGHT),
			BackgroundTransparency = 1,
			LayoutOrder = rowIndex,
			Parent = legend,
		}, { horizontalList(0, Enum.HorizontalAlignment.Left) })
		for order, modifier in row do
			local chip = Components.create("Frame", {
				Size = UDim2.new(0, chipWidth, 1, 0),
				BackgroundTransparency = 1,
				LayoutOrder = order,
				Parent = rowFrame,
			}, { horizontalList(4, Enum.HorizontalAlignment.Left) })
			modifierDot(chip, LEGEND_DOT_SIZE, modifier.color, true, 1)
			-- Scaled text capped at a common size: long names shrink instead of clipping.
			local nameLabel = Components.label({
				Text = modifier.displayName,
				Size = UDim2.new(1, -(LEGEND_DOT_SIZE + 6), 1, 0),
				TextXAlignment = Enum.TextXAlignment.Left,
				TextColor3 = modifier.color,
				LayoutOrder = 2,
				Parent = chip,
			})
			Components.create("UITextSizeConstraint", { MaxTextSize = LEGEND_MAX_TEXT_SIZE, Parent = nameLabel })
		end
	end
end

local function buildHeader(parent: GuiObject)
	local header = Components.create("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, HEADER_HEIGHT),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	discoveredLabel = Components.label({
		Text = "",
		Size = UDim2.new(0.5, 0, 0, SUMMARY_HEIGHT),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.TEXT_DARK,
		Parent = header,
	})
	Components.label({
		Text = "Corner icon = category",
		Size = UDim2.new(0.5, 0, 0, SUMMARY_HEIGHT - 4),
		Position = UDim2.new(1, 0, 0, 2),
		AnchorPoint = Vector2.new(1, 0),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Theme.TEXT_DARK,
		TextTransparency = 0.35,
		Parent = header,
	})
	buildLegend(header)
end

-- Dots of one card, laid out exactly like the legend rows.
local function buildCardDots(card: Frame, found: { [string]: boolean }?)
	local dots = Components.create("Frame", {
		Name = "Modifiers",
		Size = UDim2.fromOffset(CARD_INNER_WIDTH, #MODIFIER_ROWS * (DOT_SIZE + DOT_ROW_GAP) - DOT_ROW_GAP),
		Position = UDim2.fromOffset(5, CARD_DOTS_TOP),
		BackgroundTransparency = 1,
		Parent = card,
	}, {
		Components.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Vertical,
			SortOrder = Enum.SortOrder.LayoutOrder,
			Padding = UDim.new(0, DOT_ROW_GAP),
		}),
	})
	for rowIndex, row in MODIFIER_ROWS do
		local rowFrame = Components.create("Frame", {
			Size = UDim2.new(1, 0, 0, DOT_SIZE),
			BackgroundTransparency = 1,
			LayoutOrder = rowIndex,
			Parent = dots,
		}, { horizontalList(DOT_GAP, Enum.HorizontalAlignment.Center) })
		for order, modifier in row do
			local isFound = found ~= nil and found[modifier.id] == true
			modifierDot(rowFrame, DOT_SIZE, modifier.color, isFound, order)
		end
	end
end

local function buildCard(species, order: number, found: { [string]: boolean }?)
	local rarity = Rarities.get(species.rarityId)
	local isDiscovered = found ~= nil and found.Base == true
	local card = PanelWidgets.card(grid, {
		color = if isDiscovered then (if rarity.isRainbow then Theme.PURPLE else rarity.color) else Theme.GREY,
		layoutOrder = order,
	})

	local viewportHolder = Components.create("Frame", { Size = UDim2.new(1, -12, 0, 96), Position = UDim2.fromOffset(6, 6), BackgroundTransparency = 1, Parent = card })
	Components.petViewport(viewportHolder, species.id, { isSilhouette = not isDiscovered })
	-- The category is always shown so players can plan same-category fusions.
	local category = Categories.get(species.categoryId)
	Components.label({ Text = category.icon, Size = UDim2.fromOffset(24, 24), Position = UDim2.new(1, -4, 0, 4), AnchorPoint = Vector2.new(1, 0), ZIndex = 3, Parent = card })

	Components.label({ Text = if isDiscovered then species.displayName else "???", Size = UDim2.new(1, -10, 0, 22), Position = UDim2.fromOffset(5, 104), Parent = card })
	local rarityLabel = Components.label({ Text = rarity.displayName, Size = UDim2.new(1, -10, 0, 18), Position = UDim2.fromOffset(5, 128), Parent = card })
	Components.applyRarityColor(rarityLabel, rarity)
	Components.label({
		Text = if isDiscovered then NumberFormat.moneyPerSecond(species.baseIncome) else "",
		Size = UDim2.new(1, -10, 0, 16),
		Position = UDim2.fromOffset(5, 148),
		TextColor3 = Theme.MONEY,
		Parent = card,
	})

	buildCardDots(card, found)
end

local function render(state)
	local discovered = state.discovered or {}
	local signature = getDiscoveredSignature(discovered)
	if signature == lastDiscoveredSignature then
		return
	end
	lastDiscoveredSignature = signature

	local discoveredCount = 0
	for _, found in discovered do
		if found.Base then
			discoveredCount += 1
		end
	end
	discoveredLabel.Text = `Discovered {discoveredCount}/{#Pets.List}`

	Components.clearChildren(grid, { "UICorner", "UIPadding", "UIGridLayout" })
	for order, species in SPECIES_BY_INCOME do
		buildCard(species, order, discovered[species.id])
	end
end

function IndexPanel.start()
	local window = UIManager.createWindow({ name = PANEL_NAME, title = "INDEX", icon = "Index", color = Theme.CYAN, size = WINDOW_SIZE })
	buildHeader(window.content)
	grid = PanelWidgets.scrollGrid(window.content, { cellSize = Vector2.new(CARD_WIDTH, CARD_HEIGHT), topOffset = HEADER_HEIGHT + HEADER_GAP })

	window.opened:connect(function()
		local state = StateController.get()
		if state then
			render(state)
		end
	end)
	StateController.changed:connect(function(state)
		if UIManager.isOpen(PANEL_NAME) then
			render(state)
		end
	end)
end

return IndexPanel
