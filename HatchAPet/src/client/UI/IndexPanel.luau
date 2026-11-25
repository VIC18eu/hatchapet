--[[
	Collection index: every species by rarity, silhouettes for undiscovered ones,
	and which modifiers the player has found for each.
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

local IndexPanel = {}

local grid: ScrollingFrame
local progressLabel: TextLabel
local lastDiscoveredSignature: string? = nil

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

	-- One dot per modifier: lit when found on this species.
	local dots = Components.create("Frame", {
		Size = UDim2.new(1, -10, 0, 18),
		Position = UDim2.new(0, 5, 1, -24),
		BackgroundTransparency = 1,
		Parent = card,
	}, {
		Components.create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 6) }),
	})
	for _, modifier in Modifiers.List do
		local isFound = found ~= nil and found[modifier.id] == true
		Components.create("Frame", {
			Size = UDim2.fromOffset(18, 18),
			BackgroundColor3 = if isFound then modifier.color else Theme.OUTLINE,
			BackgroundTransparency = if isFound then 0 else 0.5,
			Parent = dots,
		}, { Components.corner(9), Components.stroke(2) })
	end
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
	local modifierNames = {}
	for _, modifier in Modifiers.List do
		table.insert(modifierNames, modifier.displayName)
	end
	progressLabel.Text = `Discovered {discoveredCount}/{#Pets.List}   •   Dots = {table.concat(modifierNames, ", ")} found   •   Corner = category`

	Components.clearChildren(grid, { "UICorner", "UIPadding", "UIGridLayout" })
	for order, species in Pets.List do
		buildCard(species, order, discovered[species.id])
	end
end

function IndexPanel.start()
	local window = UIManager.createWindow({ name = PANEL_NAME, title = "INDEX", icon = "Index", color = Theme.CYAN, size = Vector2.new(820, 540) })
	progressLabel = Components.label({ Text = "", Size = UDim2.new(1, 0, 0, 28), TextColor3 = Theme.TEXT_DARK, Parent = window.content })
	grid = PanelWidgets.scrollGrid(window.content, { cellSize = Vector2.new(140, 196), topOffset = 36 })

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
