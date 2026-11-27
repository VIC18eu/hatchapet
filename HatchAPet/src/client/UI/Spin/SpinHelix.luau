--[[
	SpinHelix: the DNA helix turning inside the machine's capsule. It turns slowly while
	idle; during a spin it starts fast, slows down and flashes through rarity colours.
]]

local Components = require(script.Parent.Parent.Components)
local Theme = require(script.Parent.Parent.Theme)

local STEPS = 11
local RADIUS = 62
local IDLE_SPEED = 2
local SPIN_SPEED = 22
-- How far each step turns from the one above it (radians).
local STEP_TWIST = 0.55
local STRAND_COLORS = { Theme.CYAN, Theme.PINK }
-- Dots grow from MIN_DOT_SIZE (at the back) to MIN_DOT_SIZE + DOT_GROWTH (at the front).
local MIN_DOT_SIZE = 12
local DOT_GROWTH = 12

local SpinHelix = {}

local container: Frame
local dots: { { Frame } } = {}
local speed = IDLE_SPEED
local phase = 0
local flashColor: Color3? = nil

function SpinHelix.build(capsule: Frame)
	container = Components.create("Frame", {
		Name = "Helix",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = capsule,
	})
	for step = 1, STEPS do
		dots[step] = {}
		for strand = 1, 2 do
			dots[step][strand] = Components.create("Frame", {
				Size = UDim2.fromOffset(20, 20),
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundColor3 = STRAND_COLORS[strand],
				Parent = container,
			}, { Components.corner(10), Components.stroke(2) })
		end
	end
end

function SpinHelix.setVisible(isVisible: boolean)
	container.Visible = isVisible
end

-- progress goes from 0 (spin starts: full speed) to 1 (back to idle speed).
function SpinHelix.setSpinProgress(progress: number)
	speed = SPIN_SPEED * (1 - progress) + IDLE_SPEED
end

-- Paints both strands in `color` until settle().
function SpinHelix.flash(color: Color3)
	flashColor = color
end

-- Back to the idle speed and strand colours.
function SpinHelix.settle()
	speed = IDLE_SPEED
	flashColor = nil
end

-- Moves every dot around the helix; dots at the front are bigger and drawn on top.
function SpinHelix.update(deltaTime: number)
	phase += deltaTime * speed
	for step, pair in dots do
		local verticalScale = (step - 0.5) / STEPS
		for strand, dot in pair do
			local angle = phase + step * STEP_TWIST + (strand - 1) * math.pi
			local depth = (math.cos(angle) + 1) / 2
			local size = MIN_DOT_SIZE + depth * DOT_GROWTH
			dot.Position = UDim2.new(0.5, math.sin(angle) * RADIUS, verticalScale, 0)
			dot.Size = UDim2.fromOffset(size, size)
			dot.ZIndex = if depth > 0.5 then 3 else 2
			dot.BackgroundColor3 = flashColor or STRAND_COLORS[strand]
		end
	end
end

return SpinHelix
