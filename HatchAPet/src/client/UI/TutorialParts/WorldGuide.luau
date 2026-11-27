--[[
	WorldGuide: the tutorial's guide in the world (client-only, never replicated) - a moving
	trail of glowing dots from the player to the target, a big bouncing "⬇ HERE!" arrow
	above it and a highlight around its model.
]]

local Players = game:GetService("Players")

local Components = require(script.Parent.Parent.Components)

local localPlayer = Players.LocalPlayer

local GUIDE_COLOR = Color3.fromRGB(255, 220, 40)
local TRAIL_DOT_COUNT = 12
local TRAIL_SPACING = 3.2
local TRAIL_SPEED = 9
local TRAIL_STOP_DISTANCE = 5
-- The trail runs along the ground, this far below the character's root.
local TRAIL_DROP = 2.4
local ARROW_HEIGHT = 7
local ARROW_BOB = 1.2

local WorldGuide = {
	COLOR = GUIDE_COLOR,
}

local guideFolder: Folder
local trailDots: { BasePart } = {}
local arrowAnchor: BasePart
local arrowBillboard: BillboardGui
local highlight: Highlight

-- Building ---------------------------------------------------------------------------------------

local function createGuidePart(name: string, size: Vector3, shape: Enum.PartType): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Shape = shape
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = GUIDE_COLOR
	part.Transparency = 1
	part.Parent = guideFolder
	return part
end

local function buildArrow()
	arrowAnchor = createGuidePart("ArrowAnchor", Vector3.new(0.2, 0.2, 0.2), Enum.PartType.Block)
	arrowBillboard = Components.create("BillboardGui", {
		Name = "Arrow",
		Size = UDim2.fromOffset(110, 130),
		AlwaysOnTop = true,
		LightInfluence = 0,
		Enabled = false,
		Adornee = arrowAnchor,
		Parent = arrowAnchor,
	})
	Components.label({ Text = "⬇", Size = UDim2.fromScale(1, 0.8), TextColor3 = GUIDE_COLOR, Parent = arrowBillboard })
	Components.label({ Text = "HERE!", Size = UDim2.new(1, 0, 0.22, 0), Position = UDim2.fromScale(0, 0.78), Parent = arrowBillboard })
end

local function buildHighlight()
	highlight = Instance.new("Highlight")
	highlight.Name = "TutorialHighlight"
	highlight.FillColor = GUIDE_COLOR
	highlight.FillTransparency = 0.75
	highlight.OutlineColor = GUIDE_COLOR
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Enabled = false
	highlight.Parent = guideFolder
end

function WorldGuide.build()
	guideFolder = Instance.new("Folder")
	guideFolder.Name = "TutorialGuide"
	guideFolder.Parent = workspace
	for index = 1, TRAIL_DOT_COUNT do
		trailDots[index] = createGuidePart("TrailDot", Vector3.new(0.9, 0.9, 0.9), Enum.PartType.Ball)
	end
	buildArrow()
	buildHighlight()
end

-- Showing ----------------------------------------------------------------------------------------

local function hideTrail()
	for _, dot in trailDots do
		dot.Transparency = 1
	end
end

function WorldGuide.hide()
	hideTrail()
	arrowBillboard.Enabled = false
	highlight.Enabled = false
end

-- Bouncing arrow above the target, and a glow around its whole model.
local function showArrowAndGlow(target: BasePart, now: number)
	local topY = target.Position.Y + target.Size.Y / 2
	arrowAnchor.Position = Vector3.new(target.Position.X, topY + ARROW_HEIGHT + math.sin(now * 4) * ARROW_BOB, target.Position.Z)
	arrowBillboard.Enabled = true
	local targetModel = target.Parent
	highlight.Adornee = if targetModel and targetModel:IsA("Model") then targetModel else target
	highlight.FillTransparency = 0.7 + math.sin(now * 5) * 0.15
	highlight.Enabled = true
end

-- Dots flow along the ground from the player towards the target (none when already there).
local function showTrail(rootPart: BasePart, target: BasePart, now: number)
	local from = rootPart.Position - Vector3.new(0, TRAIL_DROP, 0)
	local to = Vector3.new(target.Position.X, from.Y, target.Position.Z)
	local delta = to - from
	local trailLength = math.min(delta.Magnitude - TRAIL_STOP_DISTANCE, TRAIL_DOT_COUNT * TRAIL_SPACING)
	if trailLength <= 1 then
		hideTrail()
		return
	end
	local direction = delta.Unit
	for index, dot in trailDots do
		local distance = (now * TRAIL_SPEED + (index - 1) * TRAIL_SPACING) % trailLength
		dot.Position = from + direction * distance
		-- Fade in at the player and out at the end of the trail.
		local edgeFade = math.min(distance, trailLength - distance) / 2
		dot.Transparency = 1 - math.clamp(edgeFade, 0, 1) * 0.85
	end
end

-- Points at `target` (called every frame); hides everything without a target or character.
function WorldGuide.update(target: BasePart?, now: number)
	local character = localPlayer.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not target or not target.Parent or not rootPart then
		WorldGuide.hide()
		return
	end
	showArrowAndGlow(target, now)
	showTrail(rootPart, target, now)
end

return table.freeze(WorldGuide)
