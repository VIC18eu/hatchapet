--[[
	SpinOverlay: a hidden panel drawn over the spin window's content (the settings and the
	skip confirmation).
]]

local Components = require(script.Parent.Parent.Components)
local Theme = require(script.Parent.Parent.Theme)

local OVERLAY_Z_INDEX = 20

local SpinOverlay = {}

function SpinOverlay.create(content: Frame, name: string, size: UDim2): Frame
	return Components.create("Frame", {
		Name = name,
		Size = size,
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.PANEL,
		ZIndex = OVERLAY_Z_INDEX,
		Visible = false,
		Parent = content,
	}, { Components.corner(20), Components.stroke(4) })
end

return table.freeze(SpinOverlay)
