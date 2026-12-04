--[[
	The alchemist who runs the Potion Stall: a real Roblox R15 character
	(Players:CreateHumanoidModelFromDescription) dressed in avatar catalog items
	(Potions.NPC_OUTFIT), scaled up, with an idle animation.

	`build` yields (the rig is created from a HumanoidDescription), so the stall builder
	runs it in its own thread. `startIdle` plays the idle animation; it only works at
	runtime (an Animator needs a running game), so WorldBuilder also calls it for a
	stall that was saved into the place.
]]

local Players = game:GetService("Players")

local Potions = require(game:GetService("ReplicatedStorage").Shared.Config.Potions)

local SKIN = Color3.fromRGB(255, 205, 160)
-- Roblox's default R15 idle, used when the rig has no Animate script to read it from.
local DEFAULT_IDLE_ANIMATION = "rbxassetid://507766388"
-- A default R15 is ~5 studs tall; scaled up she shows well above the counter.
local RIG_SCALE = 1.4

local PotionStallNpc = {
	MODEL_NAME = "Alchemist",
}

-- Skin on every body part (the outfit covers torso and legs); with `outfit`, its items.
local function createDescription(outfit: { [string]: any }?): HumanoidDescription
	local description = Instance.new("HumanoidDescription")
	description.HeadColor = SKIN
	description.LeftArmColor = SKIN
	description.RightArmColor = SKIN
	description.TorsoColor = SKIN
	description.LeftLegColor = SKIN
	description.RightLegColor = SKIN
	for property, value in outfit or {} do
		(description :: any)[property] = value
	end
	return description
end

local function createRig(outfit: { [string]: any }?): (boolean, any)
	return pcall(function()
		return Players:CreateHumanoidModelFromDescription(createDescription(outfit), Enum.HumanoidRigType.R15)
	end)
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
	local isOk, rig = createRig(Potions.NPC_OUTFIT)
	if not isOk or not rig then
		-- An outfit item can be taken off the catalog: she still shows up, plainly dressed.
		warn(`[PotionStallNpc] Outfit failed, building the alchemist without it: {rig}`)
		isOk, rig = createRig(nil)
	end
	if not isOk or not rig then
		warn(`[PotionStallNpc] Could not create the alchemist: {rig}`)
		return nil
	end
	local humanoid = rig:FindFirstChildOfClass("Humanoid") :: Humanoid
	rig.Name = PotionStallNpc.MODEL_NAME
	configureHumanoid(humanoid)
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
