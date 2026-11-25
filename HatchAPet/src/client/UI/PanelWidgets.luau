--[[
	Layout helpers shared by the panels: tab bars, scrolling grids/lists and cards.
]]

local Components = require(script.Parent.Components)
local Theme = require(script.Parent.Theme)

local TAB_HEIGHT = 44
local TAB_MAX_WIDTH = 150
local TAB_GAP = 8

local PanelWidgets = {}

export type TabDefinition = { key: string, text: string, color: Color3 }

--[[
	Row of tab buttons. Calls onSelect(key) when a tab is chosen; returns a
	function to select a tab from code.
]]
function PanelWidgets.tabs(parent: GuiObject, tabs: { TabDefinition }, onSelect: (string) -> ()): (string) -> ()
	local row = Components.create("Frame", {
		Name = "Tabs",
		Size = UDim2.new(1, 0, 0, TAB_HEIGHT),
		BackgroundTransparency = 1,
		Parent = parent,
	}, {
		Components.create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, TAB_GAP), SortOrder = Enum.SortOrder.LayoutOrder }),
	})

	local buttons: { [string]: TextButton } = {}
	local colorsByKey: { [string]: Color3 } = {}
	local function selectTab(key: string)
		for tabKey, button in buttons do
			Components.setButtonColor(button, if tabKey == key then colorsByKey[tabKey] else Theme.GREY)
		end
		onSelect(key)
	end

	-- Tabs share the row evenly (so many tabs still fit), up to TAB_MAX_WIDTH each.
	local gapShare = TAB_GAP * (#tabs - 1) / #tabs
	for order, tab in tabs do
		colorsByKey[tab.key] = tab.color
		local button = Components.button({
			text = tab.text,
			color = Theme.GREY,
			size = UDim2.new(1 / #tabs, -gapShare, 0, TAB_HEIGHT),
			layoutOrder = order,
			parent = row,
			onClick = function()
				selectTab(tab.key)
			end,
		})
		Components.create("UISizeConstraint", { MaxSize = Vector2.new(TAB_MAX_WIDTH, TAB_HEIGHT), Parent = button })
		buttons[tab.key] = button
	end
	return selectTab
end

function PanelWidgets.scrollGrid(parent: GuiObject, options: {
	cellSize: Vector2,
	topOffset: number?,
	padding: number?,
}): ScrollingFrame
	local topOffset = options.topOffset or 0
	local scroller = Components.create("ScrollingFrame", {
		Name = "Grid",
		Size = UDim2.new(1, 0, 1, -topOffset),
		Position = UDim2.fromOffset(0, topOffset),
		BackgroundColor3 = Theme.PANEL_INNER,
		BorderSizePixel = 0,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.OUTLINE,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = parent,
	}, {
		Components.corner(14),
		Components.padding(10),
		Components.create("UIGridLayout", {
			CellSize = UDim2.fromOffset(options.cellSize.X, options.cellSize.Y),
			CellPadding = UDim2.fromOffset(options.padding or 10, options.padding or 10),
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
		}),
	})
	return scroller
end

function PanelWidgets.scrollList(parent: GuiObject, topOffset: number?): ScrollingFrame
	local offset = topOffset or 0
	return Components.create("ScrollingFrame", {
		Name = "List",
		Size = UDim2.new(1, 0, 1, -offset),
		Position = UDim2.fromOffset(0, offset),
		BackgroundColor3 = Theme.PANEL_INNER,
		BorderSizePixel = 0,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.OUTLINE,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = parent,
	}, {
		Components.corner(14),
		Components.padding(10),
		Components.create("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder, HorizontalAlignment = Enum.HorizontalAlignment.Center }),
	})
end

function PanelWidgets.card(parent: Instance, options: { color: Color3, layoutOrder: number?, size: UDim2? }): Frame
	return Components.create("Frame", {
		Size = options.size or UDim2.fromScale(1, 1),
		BackgroundColor3 = options.color,
		LayoutOrder = options.layoutOrder or 0,
		Parent = parent,
	}, {
		Components.corner(14),
		Components.stroke(3),
		Components.verticalGradient(Theme.lighten(options.color, 0.25), options.color),
	})
end

-- Horizontal progress bar; returns the fill frame so callers can resize it.
function PanelWidgets.progressBar(parent: Instance, options: { size: UDim2, position: UDim2, color: Color3, progress: number }): Frame
	local track = Components.create("Frame", {
		Size = options.size,
		Position = options.position,
		BackgroundColor3 = Theme.OUTLINE,
		Parent = parent,
	}, { Components.corner(10) })
	return Components.create("Frame", {
		Size = UDim2.fromScale(math.clamp(options.progress, 0, 1), 1),
		BackgroundColor3 = options.color,
		Parent = track,
	}, { Components.corner(10), Components.verticalGradient(Theme.lighten(options.color, 0.3), options.color) })
end

return table.freeze(PanelWidgets)
