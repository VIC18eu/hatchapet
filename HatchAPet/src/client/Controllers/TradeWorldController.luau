--[[
	Client-side trading helpers (cosmetic / local only):
	  - a "Trade" prompt on every other player's character (created locally, never
	    replicated), so walking up to someone is enough to send a request. Runs in the
	    zoo and in the Trade Plaza;
	  - Trade Plaza only: booth "Manage" prompts are hidden on booths that are not yours.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Signal = require(Shared.Util.Signal)
local Worlds = require(Shared.Config.Worlds)

local localPlayer = Players.LocalPlayer

local PROMPT_NAME = "TradeWithPlayer"
local PROMPT_DISTANCE = 12
local CHARACTER_WAIT_SECONDS = 10

local TradeWorldController = {
	tradePromptTriggered = Signal.new(), -- (player)
}

local promptOwners: { [ProximityPrompt]: Player } = {}

local function addTradePrompt(player: Player, character: Model)
	local rootPart = character:WaitForChild("HumanoidRootPart", CHARACTER_WAIT_SECONDS)
	if not rootPart then
		return
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.ActionText = "Trade"
	prompt.ObjectText = player.DisplayName
	prompt.KeyboardKeyCode = Enum.KeyCode.T
	prompt.HoldDuration = 0.25
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = rootPart
	promptOwners[prompt] = player
	prompt.Destroying:Connect(function()
		promptOwners[prompt] = nil
	end)
end

local function watchPlayer(player: Player)
	if player == localPlayer then
		return
	end
	player.CharacterAdded:Connect(function(character)
		addTradePrompt(player, character)
	end)
	if player.Character then
		task.spawn(addTradePrompt, player, player.Character)
	end
end

local function refreshBooth(booth: Instance)
	local anchor = booth:FindFirstChild("PromptAnchor")
	local managePrompt = anchor and anchor:FindFirstChild("ManagePrompt")
	if managePrompt and managePrompt:IsA("ProximityPrompt") then
		local isMine = booth:GetAttribute("OwnerUserId") == localPlayer.UserId
		-- The server enables it whenever the booth has an owner; only its owner may see it.
		managePrompt.Enabled = isMine
	end
end

local function watchBooth(booth: Instance)
	if not booth:IsA("Model") or not booth:GetAttribute("BoothId") then
		return
	end
	refreshBooth(booth)
	booth:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
		-- Wait one step so the server's Enabled change (same frame) lands first.
		task.defer(refreshBooth, booth)
	end)
	local anchor = booth:WaitForChild("PromptAnchor", CHARACTER_WAIT_SECONDS)
	local managePrompt = anchor and anchor:WaitForChild("ManagePrompt", CHARACTER_WAIT_SECONDS)
	if managePrompt then
		managePrompt:GetPropertyChangedSignal("Enabled"):Connect(function()
			local isMine = booth:GetAttribute("OwnerUserId") == localPlayer.UserId
			if managePrompt.Enabled and not isMine then
				managePrompt.Enabled = false
			end
		end)
	end
end

function TradeWorldController.start()
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerAdded:Connect(watchPlayer)

	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		local target = promptOwners[prompt]
		if target and target.Parent then
			TradeWorldController.tradePromptTriggered:fire(target)
		end
	end)

	if not Worlds.isTradeWorld() then
		return
	end
	-- Booths stream in and out, so watch them as they arrive.
	task.spawn(function()
		local world = workspace:WaitForChild("TradeWorld", 60)
		local boothsFolder = world and world:WaitForChild("Booths", 60)
		if not boothsFolder then
			return
		end
		for _, booth in boothsFolder:GetChildren() do
			task.spawn(watchBooth, booth)
		end
		boothsFolder.ChildAdded:Connect(watchBooth)
	end)
end

return TradeWorldController
