--[[
	Plot layout in plot-local space. The plot's -Z axis faces the central hub,
	so "front" (machine, collect pad, spawn) has negative Z.
]]

local Economy = require(game:GetService("ReplicatedStorage").Shared.Config.Economy)

local PEN_MIN_SIDE = 26
local PEN_SIDE_PER_SLOT = 1.4

local PlotLayout = {
	PLOT_COUNT = 6,
	PLOT_SIZE = 130,
	-- Neighbouring square plots on a hexagon ring need ~1.37x their size between centres to not overlap.
	HUB_DISTANCE = 190,
	GROUND_HEIGHT = 0,

	PEN_CENTER = Vector3.new(0, 0, 8),
	MACHINE_POSITION = Vector3.new(0, 0, -38),
	COLLECT_PAD_POSITION = Vector3.new(-16, 0, -38),
	EXPAND_SIGN_POSITION = Vector3.new(16, 0, -38),
	SPAWN_POSITION = Vector3.new(0, 3, -54),
	SIGN_POSITION = Vector3.new(0, 0, -62),

	--[[
		Incubator positions relative to the plot origin, ordered left to right as seen
		from the spawn (the player faces +Z, so their left is +X). Incubator 1, the
		leftmost, is the free starter one; the rest can be bought in any order.
	]]
	INCUBATOR_POSITIONS = {
		Vector3.new(46, 0, -10),
		Vector3.new(46, 0, 18),
		Vector3.new(30, 0, 46),
		Vector3.new(0, 0, 52),
		Vector3.new(-30, 0, 46),
		Vector3.new(-46, 0, 18),
		Vector3.new(-46, 0, -10),
	},

	PLOT_COLORS = {
		Color3.fromRGB(255, 70, 90),
		Color3.fromRGB(30, 170, 255),
		Color3.fromRGB(255, 200, 30),
		Color3.fromRGB(155, 77, 255),
		Color3.fromRGB(255, 140, 30),
		Color3.fromRGB(40, 220, 160),
	},
}

assert(#PlotLayout.INCUBATOR_POSITIONS >= Economy.INCUBATOR_MAX_COUNT, "Not enough incubator positions")

function PlotLayout.getPenSide(capacity: number): number
	return PEN_MIN_SIDE + math.max(0, capacity - Economy.PEN_START_CAPACITY) * PEN_SIDE_PER_SLOT
end

-- World CFrame of plot N: evenly spaced on a ring around the hub, -Z facing the hub.
function PlotLayout.getPlotCFrame(plotIndex: number): CFrame
	local angle = (plotIndex - 1) / PlotLayout.PLOT_COUNT * math.pi * 2
	local position = Vector3.new(math.sin(angle) * PlotLayout.HUB_DISTANCE, PlotLayout.GROUND_HEIGHT, math.cos(angle) * PlotLayout.HUB_DISTANCE)
	return CFrame.lookAt(position, Vector3.new(0, PlotLayout.GROUND_HEIGHT, 0))
end

return table.freeze(PlotLayout)
