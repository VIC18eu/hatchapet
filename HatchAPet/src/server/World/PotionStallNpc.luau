--[[
	The alchemist who runs the Potion Stall: a real Roblox R15 character
	(Players:CreateHumanoidModelFromDescription) in alchemist colours, scaled up, with a
	chunky witch hat welded to its head and an idle animation.

	`build` yields (the rig is created from a HumanoidDescription), so the stall builder
	runs it in its own thread. `startIdle` plays the idle animation; it only works at
	runtime (an Animator needs a running game), so WorldBuilder also calls it for a
	stall that was saved into the place.
]]

local Players = game:GetService("Players")

local Potions = require(game:GetService("ReplicatedStorage").Shared.Config.Potions)

local SKIN = Color3.fromRGB(255, 205, 160)
local ROBE = Color3.fromRGB(110, 60, 200)
local ROBE_DARK = Color3.fromRGB(70, 35, 140)
local HAT = Color3.fromRGB(95, 45, 180)
local HAT_TRIM = Color3.fromRGB(255, 210, 60)
-- Roblox's default R15 idle, used when the rig has no Animate script to read it from.
local DEFAULT_IDLE_ANIMATION = "rbxassetid://507766388"
-- A default R15 is ~5 studs tall; scaled up she shows well above the counter.
local RIG_SCALE = 1.4

local PotionStallNpc = {
	MODEL_NAME = "Alchemist",
}

local function createDescription(): HumanoidDescription
	local description = Instance.new("HumanoidDescription")
	description.HeadColor = SKIN
	description.LeftArmColor = SKIN
	description.RightArmColor = SKIN
	description.TorsoColor = ROBE
	description.LeftLegColor = ROBE_DARK
	description.RightLegColor = ROBE_DARK
	return description
end

-- One hat block, placed in the head's local space and welded to it.
local function hatPart(head: BasePart, name: string, size: Vector3, offset: Vector3, color: Color3, material: Enum.Material?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = head.CFrame * CFrame.new(offset)
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CanCollide = false
	part.CanQuery = false
	part.Massless = true
	part.Anchored = false
	part.Parent = head

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = head
	weld.Part1 = part
	weld.Parent = part
	return part
end

-- Witch hat: a brim on the head and a stepped cone, each step resting on the one below.
local function addHat(head: BasePart)
	local top = head.Size.Y / 2
	local width = head.Size.X
	hatPart(head, "HatBrim", Vector3.new(width * 2, 0.2, width * 2), Vector3.new(0, top, 0), HAT)
	hatPart(head, "HatBand", Vector3.new(width * 1.15, 0.3, width * 1.15), Vector3.new(0, top + 0.25, 0), HAT_TRIM)
	hatPart(head, "HatCone", Vector3.new(width * 1.05, 0.7, width * 1.05), Vector3.new(0, top + 0.75, 0), HAT)
	hatPart(head, "HatCone", Vector3.new(width * 0.7, 0.6, width * 0.7), Vector3.new(0.1, top + 1.4, 0.1), HAT)
	hatPart(head, "HatTip", Vector3.new(width * 0.35, 0.5, width * 0.35), Vector3.new(0.25, top + 1.95, 0.25), HAT)
	hatPart(head, "HatStar", Vector3.new(0.3, 0.3, 0.1), Vector3.new(0, top + 0.75, -width * 0.53), HAT_TRIM, Enum.Material.Neon)
end

-- Puts the rig's feet on `floorCFrame` (facing its -Z) and pins it in place.
local function placeRig(rig: Model, humanoid: Humanoid, floorCFrame: CFrame)
	local root = rig:FindFirstChild("HumanoidRootPart") :: BasePart
	local rootHeight = humanoid.HipHeight + root.Size.Y / 2
	rig:PivotTo(floorCFrame * CFrame.new(0, rootHeight, 0))
	root.Anchored = true
end

-- The stall sign shows her name (the awning would hide a Humanoid name tag).
local function configureHumanoid(humanoid: Humanoid)
	humanoid.DisplayName = Potions.NPC_NAME
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	humanoid.BreakJointsOnDeath = false
end

-- Builds the alchemist standing on `floorCFrame`. Yields; returns nil if the rig can't be made.
function PotionStallNpc.build(parent: Instance, floorCFrame: CFrame): Model?
	local isOk, rig = pcall(function()
		return Players:CreateHumanoidModelFromDescription(createDescription(), Enum.HumanoidRigType.R15)
	end)
	if not isOk or not rig then
		warn(`[PotionStallNpc] Could not create the alchemist: {rig}`)
		return nil
	end
	local humanoid = rig:FindFirstChildOfClass("Humanoid") :: Humanoid
	rig.Name = PotionStallNpc.MODEL_NAME
	configureHumanoid(humanoid)
	addHat(rig:FindFirstChild("Head") :: BasePart)
	rig:ScaleTo(RIG_SCALE)
	placeRig(rig, humanoid, floorCFrame)
	rig.Parent = parent
	PotionStallNpc.startIdle(rig)
	return rig
end

local function getIdleAnimationId(rig: Model): string
	local animate = rig:FindFirstChild("Animate")
	local idle = animate and animate:FindFirstChild("idle")
	local animation = idle and idle:FindFirstChildOfClass("Animation")
	return if animation then animation.AnimationId else DEFAULT_IDLE_ANIMATION
end

-- Loops the idle animation (runtime only; does nothing in Edit mode).
function PotionStallNpc.startIdle(rig: Model)
	if not game:GetService("RunService"):IsRunning() then
		return
	end
	local humanoid = rig:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local animator = humanoid:FindFirstChildOfClass("Animator") or Instance.new("Animator")
	animator.Parent = humanoid
	local animation = Instance.new("Animation")
	animation.AnimationId = getIdleAnimationId(rig)
	local isOk, track = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	if isOk and track then
		track.Looped = true
		track:Play()
	end
end

return table.freeze(PotionStallNpc)
