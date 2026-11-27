--[[
	AdminWidgets: the building blocks of the admin panel's pages - text paragraphs, text
	boxes, cards, section titles, button grids and scrolling lists.
]]

local Components = require(script.Parent.Parent.Components)
local Theme = require(script.Parent.Parent.Theme)

local DARK = Theme.TEXT_DARK
local SECTION_TITLE_SIZE = 22
local DEFAULT_GRID_CELL_WIDTH = 150
local GRID_CELL_HEIGHT = 42
-- What clearList keeps: the list's own look and layout.
local LIST_DECORATIONS = { "UICorner", "UIPadding", "UIListLayout" }

local AdminWidgets = {
	TEXT_SIZE = 18,
	SMALL_TEXT_SIZE = 15,
}

-- A wrapping rich-text label that grows with its text. `options` overrides any property.
function AdminWidgets.paragraph(parent: Instance, text: string, options: { [string]: any }?): TextLabel
	local label = Components.create("TextLabel", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Font = Theme.FONT,
		TextSize = AdminWidgets.TEXT_SIZE,
		TextColor3 = DARK,
		TextWrapped = true,
		RichText = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = text,
	})
	for key, value in options or {} do
		(label :: any)[key] = value
	end
	label.Parent = parent
	return label
end

function AdminWidgets.textBox(parent: Instance, placeholder: string, size: UDim2, position: UDim2?): TextBox
	return Components.create("TextBox", {
		Size = size,
		Position = position or UDim2.new(),
		BackgroundColor3 = Theme.WHITE,
		Font = Theme.FONT,
		TextSize = AdminWidgets.TEXT_SIZE,
		TextColor3 = DARK,
		PlaceholderText = placeholder,
		PlaceholderColor3 = Theme.GREY,
		Text = "",
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = parent,
	}, {
		Components.corner(10),
		Components.stroke(2),
		Components.create("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }),
	})
end

-- A rounded box whose children stack top to bottom.
function AdminWidgets.card(parent: Instance, order: number, color: Color3?): Frame
	return Components.create("Frame", {
		Size = UDim2.new(1, -6, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = color or Theme.WHITE,
		LayoutOrder = order,
		Parent = parent,
	}, {
		Components.corner(12),
		Components.stroke(2),
		Components.padding(10),
		Components.create("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
end

function AdminWidgets.sectionTitle(parent: Instance, text: string, order: number)
	AdminWidgets.paragraph(parent, text, { TextSize = SECTION_TITLE_SIZE, LayoutOrder = order, TextColor3 = DARK })
end

-- A frame that lays its buttons out in a grid of equal cells.
function AdminWidgets.buttonGrid(parent: Instance, order: number, cellWidth: number?): Frame
	return Components.create("Frame", {
		Size = UDim2.new(1, -6, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = parent,
	}, {
		Components.create("UIGridLayout", {
			CellSize = UDim2.fromOffset(cellWidth or DEFAULT_GRID_CELL_WIDTH, GRID_CELL_HEIGHT),
			CellPadding = UDim2.fromOffset(8, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
end

-- A vertical scrolling list that grows with its content.
function AdminWidgets.scrollList(parent: Instance, size: UDim2, position: UDim2?): ScrollingFrame
	return Components.create("ScrollingFrame", {
		Size = size,
		Position = position or UDim2.new(),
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
		Components.create("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
end

-- Removes a list's rows, keeping its corner, padding and layout.
function AdminWidgets.clearList(list: Instance)
	Components.clearChildren(list, LIST_DECORATIONS)
end

return table.freeze(AdminWidgets)
