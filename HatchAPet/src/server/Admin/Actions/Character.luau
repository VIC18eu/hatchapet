--[[
	Character actions: teleport, bring, freeze, heal, god mode, speed, fly, noclip...

	Fly and noclip run on the target's client (it owns its character's physics):
	AdminController watches the AdminFly / AdminNoclip attributes.
]]

local ActionHelpers = require(script.Parent.ActionHelpers)

local BRING_DISTANCE = 4
local DEFAULT_WALK_SPEED = 32
local DEFAULT_JUMP_POWER = 50
local GOD_FIELD_NAME = "AdminGodField"

local Handlers: { [string]: ActionHelpers.Handler } = {}

-- Hides or shows every visible piece of a character (and its name tag).
local function setCharacterVisible(player: Player, isVisible: boolean)
	local character = player.Character
	if not character then
		return
	end
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") or descendant:IsA("Decal") then
			if isVisible then
				local original = descendant:GetAttribute("AdminOriginalTransparency")
				if original ~= nil then
					descendant.Transparency = original
					descendant:SetAttribute("AdminOriginalTransparency", nil)
				end
			elseif descendant:GetAttribute("AdminOriginalTransparency") == nil then
				descendant:SetAttribute("AdminOriginalTransparency", descendant.Transparency)
				descendant.Transparency = 1
			end
		end
	end
	local humanoid = ActionHelpers.getHumanoid(player)
	if humanoid then
		humanoid.DisplayDistanceType = if isVisible then Enum.HumanoidDisplayDistanceType.Viewer else Enum.HumanoidDisplayDistanceType.None
	end
end

Handlers.teleportTo = function(context)
	local adminRoot, targetRoot = ActionHelpers.getRootPart(context.admin), ActionHelpers.getRootPart(context.target :: Player)
	if not adminRoot or not targetRoot then
		return false, "Both characters must be spawned"
	end
	(context.admin.Character :: Model):PivotTo(targetRoot.CFrame * CFrame.new(0, 0, BRING_DISTANCE))
	return true, `Teleported to {(context.target :: Player).Name}`
end

Handlers.bring = function(context)
	local target = context.target :: Player
	local adminRoot, targetRoot = ActionHelpers.getRootPart(context.admin), ActionHelpers.getRootPart(target)
	if not adminRoot or not targetRoot then
		return false, "Both characters must be spawned"
	end
	(target.Character :: Model):PivotTo(adminRoot.CFrame * CFrame.new(0, 0, -BRING_DISTANCE))
	return true, `Brought {target.Name}`
end

Handlers.sendHome = function(context)
	local target = context.target :: Player
	local plot = context.services.PlotService.getPlot(target)
	if not plot or not target.Character then
		return false, "Player has no plot or character"
	end
	target.Character:PivotTo(plot.spawnCFrame)
	return true, `Sent {target.Name} to their plot`
end

Handlers.freeze = function(context)
	local target = context.target :: Player
	local root = ActionHelpers.getRootPart(target)
	if not root then
		return false, "Character not spawned"
	end
	root.Anchored = context.args.enabled
	return true, `{if context.args.enabled then "Froze" else "Unfroze"} {target.Name}`
end

Handlers.respawn = function(context)
	local target = context.target :: Player
	target:LoadCharacter()
	return true, `Respawned {target.Name}`
end

Handlers.heal = function(context)
	local humanoid = ActionHelpers.getHumanoid(context.target :: Player)
	if not humanoid then
		return false, "Character not spawned"
	end
	humanoid.Health = humanoid.MaxHealth
	return true, `Healed {(context.target :: Player).Name}`
end

Handlers.kill = function(context)
	local humanoid = ActionHelpers.getHumanoid(context.target :: Player)
	if not humanoid then
		return false, "Character not spawned"
	end
	local forceField = humanoid.Parent and humanoid.Parent:FindFirstChild(GOD_FIELD_NAME)
	if forceField then
		forceField:Destroy()
	end
	humanoid.Health = 0
	return true, `Killed {(context.target :: Player).Name}`
end

Handlers.god = function(context)
	local target = context.target :: Player
	local humanoid = ActionHelpers.getHumanoid(target)
	local character = target.Character
	if not humanoid or not character then
		return false, "Character not spawned"
	end
	local existing = character:FindFirstChild(GOD_FIELD_NAME)
	if context.args.enabled then
		if not existing then
			local forceField = Instance.new("ForceField")
			forceField.Name = GOD_FIELD_NAME
			forceField.Visible = false
			forceField.Parent = character
		end
		humanoid.Health = humanoid.MaxHealth
	elseif existing then
		existing:Destroy()
	end
	return true, `God mode {if context.args.enabled then "on" else "off"} for {target.Name}`
end

Handlers.speed = function(context)
	local humanoid = ActionHelpers.getHumanoid(context.target :: Player)
	if not humanoid then
		return false, "Character not spawned"
	end
	humanoid.WalkSpeed = context.args.value
	return true, `Walk speed {context.args.value} for {(context.target :: Player).Name} (normal: {DEFAULT_WALK_SPEED})`
end

Handlers.jump = function(context)
	local humanoid = ActionHelpers.getHumanoid(context.target :: Player)
	if not humanoid then
		return false, "Character not spawned"
	end
	humanoid.UseJumpPower = true
	humanoid.JumpPower = context.args.value
	return true, `Jump power {context.args.value} for {(context.target :: Player).Name} (normal: {DEFAULT_JUMP_POWER})`
end


Handlers.fly = function(context)
	local target = context.target :: Player
	target:SetAttribute("AdminFly", context.args.enabled)
	return true, `Fly {if context.args.enabled then "on" else "off"} for {target.Name}`
end

Handlers.noclip = function(context)
	local target = context.target :: Player
	target:SetAttribute("AdminNoclip", context.args.enabled)
	return true, `Noclip {if context.args.enabled then "on" else "off"} for {target.Name}`
end

Handlers.invisible = function(context)
	local target = context.target :: Player
	setCharacterVisible(target, not context.args.enabled)
	return true, `{if context.args.enabled then "Hid" else "Showed"} {target.Name}`
end

return Handlers
