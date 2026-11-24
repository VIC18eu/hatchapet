--[[
	Client side of the admin tools that must run on the player's own machine:

	- Fly / noclip: the client owns its character's physics, so the server only sets
	  the "AdminFly" / "AdminNoclip" attributes and this controller does the work.
	- Spectate: moves only this admin's camera.
	- AdminEvent messages: warning popups (for any player) and command replies in chat.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)

local FLY_SPEED = 70
local FLY_FAST_MULTIPLIER = 2.5
local SUCCESS_HEX = "#78FF5A"
local ERROR_HEX = "#FF5A5A"

local localPlayer = Players.LocalPlayer

local AdminController = {
	warned = Signal.new(), -- (message, fromName)
	spectateChanged = Signal.new(), -- (Player?)
}

local flyConnection: RBXScriptConnection? = nil
local flyInstances: { Instance } = {}
local noclipConnection: RBXScriptConnection? = nil
local originalCollisions: { [BasePart]: boolean } = {}
local spectating: Player? = nil

local function getCharacterParts(): (Model?, Humanoid?, BasePart?)
	local character = localPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return character, humanoid, if root and root:IsA("BasePart") then root else nil
end

-- Fly ------------------------------------------------------------------------

local function stopFlying()
	if flyConnection then
		flyConnection:Disconnect()
		flyConnection = nil
	end
	for _, instance in flyInstances do
		instance:Destroy()
	end
	table.clear(flyInstances)
	local _, humanoid = getCharacterParts()
	if humanoid then
		humanoid.PlatformStand = false
		humanoid:ChangeState(Enum.HumanoidStateType.GettingUp)
	end
end

local function startFlying()
	stopFlying()
	local _, humanoid, root = getCharacterParts()
	if not humanoid or not root then
		return
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "AdminFlyAttachment"
	attachment.Parent = root

	local velocity = Instance.new("LinearVelocity")
	velocity.Attachment0 = attachment
	velocity.RelativeTo = Enum.ActuatorRelativeTo.World
	velocity.MaxForce = math.huge
	velocity.VectorVelocity = Vector3.zero
	velocity.Parent = root

	local orientation = Instance.new("AlignOrientation")
	orientation.Mode = Enum.OrientationAlignmentMode.OneAttachment
	orientation.Attachment0 = attachment
	orientation.RigidityEnabled = true
	orientation.Parent = root

	flyInstances = { attachment, velocity, orientation }
	humanoid.PlatformStand = true

	flyConnection = RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		local direction = humanoid.MoveDirection
		local isFocusedOnText = UserInputService:GetFocusedTextBox() ~= nil
		if not isFocusedOnText then
			if UserInputService:IsKeyDown(Enum.KeyCode.Space) or humanoid.Jump then
				direction += Vector3.yAxis
			end
			if UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.Q) then
				direction -= Vector3.yAxis
			end
		end
		local speed = if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then FLY_SPEED * FLY_FAST_MULTIPLIER else FLY_SPEED
		velocity.VectorVelocity = if direction.Magnitude > 0 then direction.Unit * speed else Vector3.zero
		local look = camera.CFrame.LookVector
		orientation.CFrame = CFrame.lookAt(Vector3.zero, Vector3.new(look.X, 0, look.Z))
	end)
end

-- Noclip ---------------------------------------------------------------------

local function stopNoclip()
	if noclipConnection then
		noclipConnection:Disconnect()
		noclipConnection = nil
	end
	for part, canCollide in originalCollisions do
		if part.Parent then
			part.CanCollide = canCollide
		end
	end
	table.clear(originalCollisions)
end

local function startNoclip()
	stopNoclip()
	noclipConnection = RunService.Stepped:Connect(function()
		local character = localPlayer.Character
		if not character then
			return
		end
		for _, descendant in character:GetDescendants() do
			if descendant:IsA("BasePart") then
				if originalCollisions[descendant] == nil then
					originalCollisions[descendant] = descendant.CanCollide
				end
				descendant.CanCollide = false
			end
		end
	end)
end

local function applyMovementAttributes()
	if localPlayer:GetAttribute("AdminFly") == true then
		startFlying()
	else
		stopFlying()
	end
	if localPlayer:GetAttribute("AdminNoclip") == true then
		startNoclip()
	else
		stopNoclip()
	end
end

-- Spectate -------------------------------------------------------------------

function AdminController.spectate(target: Player?)
	local camera = workspace.CurrentCamera
	local character = target and target.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if target and humanoid and target ~= localPlayer then
		spectating = target
		camera.CameraSubject = humanoid
	else
		spectating = nil
		local _, ownHumanoid = getCharacterParts()
		if ownHumanoid then
			camera.CameraSubject = ownHumanoid
		end
	end
	AdminController.spectateChanged:fire(spectating)
end

function AdminController.getSpectating(): Player?
	return spectating
end

-- Server messages ------------------------------------------------------------

local function postChat(text: string, isSuccess: boolean)
	local channels = TextChatService:FindFirstChild("TextChannels")
	local general = channels and channels:FindFirstChild("RBXGeneral")
	if general and general:IsA("TextChannel") then
		local color = if isSuccess then SUCCESS_HEX else ERROR_HEX
		local escaped = string.gsub(string.gsub(text, "<", "&lt;"), ">", "&gt;")
		general:DisplaySystemMessage(`<font color="{color}">[Admin] {escaped}</font>`)
	end
end

local function onAdminEvent(payload)
	if type(payload) ~= "table" then
		return
	end
	if payload.type == "warn" then
		AdminController.warned:fire(tostring(payload.message), tostring(payload.from))
	elseif payload.type == "chat" then
		postChat(tostring(payload.text), payload.isSuccess ~= false)
	end
end

function AdminController.start()
	Remotes.getEvent("AdminEvent").OnClientEvent:Connect(onAdminEvent)
	localPlayer:GetAttributeChangedSignal("AdminFly"):Connect(applyMovementAttributes)
	localPlayer:GetAttributeChangedSignal("AdminNoclip"):Connect(applyMovementAttributes)
	localPlayer.CharacterAdded:Connect(function(character)
		character:WaitForChild("HumanoidRootPart", 10)
		table.clear(originalCollisions)
		applyMovementAttributes()
	end)
	-- Stop spectating someone who left.
	Players.PlayerRemoving:Connect(function(player)
		if player == spectating then
			AdminController.spectate(nil)
		end
	end)
	applyMovementAttributes()
end

return AdminController
