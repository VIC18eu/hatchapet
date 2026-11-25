--[[
	Client mirror of the player's state.
	Snapshots arrive from StateService; money-like numbers come from player attributes.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)

local localPlayer = Players.LocalPlayer

local StateController = {
	changed = Signal.new(), -- (state) after every snapshot
	moneyChanged = Signal.new(), -- () when Money / PenPending / IncomePerSecond / Crystals / FriendsInServer change
}

local currentState: { [string]: any }? = nil

function StateController.start()
	Remotes.getEvent("StateUpdated").OnClientEvent:Connect(function(snapshot)
		currentState = snapshot
		StateController.changed:fire(snapshot)
	end)
	for _, attributeName in { "Money", "PenPending", "IncomePerSecond", "Crystals", "FriendsInServer" } do
		localPlayer:GetAttributeChangedSignal(attributeName):Connect(function()
			StateController.moneyChanged:fire()
		end)
	end
end

function StateController.get(): { [string]: any }?
	return currentState
end

-- Calls `callback(state)` now (if loaded) and on every future change.
function StateController.observe(callback: (state: { [string]: any }) -> ())
	if currentState then
		task.spawn(callback, currentState)
	end
	return StateController.changed:connect(callback)
end

function StateController.getMoney(): number
	return localPlayer:GetAttribute("Money") or 0
end

function StateController.getPenPending(): number
	return localPlayer:GetAttribute("PenPending") or 0
end

function StateController.getCrystals(): number
	return localPlayer:GetAttribute("Crystals") or 0
end

function StateController.getIncomePerSecond(): number
	return localPlayer:GetAttribute("IncomePerSecond") or 0
end

-- Roblox friends playing in this server (FriendService); any gives the friend income bonus.
function StateController.getFriendsInServer(): number
	return localPlayer:GetAttribute("FriendsInServer") or 0
end

function StateController.getPetCountInPen(): number
	local count = 0
	for _, pet in (currentState and currentState.pets) or {} do
		if pet.isInPen then
			count += 1
		end
	end
	return count
end

function StateController.hasPass(passKey: string): boolean
	return currentState ~= nil and currentState.ownedPasses ~= nil and currentState.ownedPasses[passKey] == true
end

return StateController
