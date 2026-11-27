--[[
	AdminSession: what the admin panel's parts share - the open window, who may use which
	action, and the calls to the server (which re-checks every request).
]]

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local AdminConfig = require(Shared.Config.Admin)
local Remotes = require(Shared.Remotes)

local Notifications = require(script.Parent.Parent.Notifications)
local Theme = require(script.Parent.Parent.Theme)

-- Give the server a moment to apply an action before reading the tab again.
local REFRESH_AFTER_ACTION_SECONDS = 0.3

local TONE_COLORS = {
	danger = Theme.RED,
	good = Theme.GREEN,
	neutral = Theme.CYAN,
}

local localPlayer = Players.LocalPlayer

local AdminSession = {
	-- Set by AdminPanel.start: the panel window (action forms open over it).
	window = nil :: any,
	-- Set by AdminPanel.start: reloads the tab on screen.
	refreshCurrentTab = function() end,
}

function AdminSession.getMyLevel(): number
	return AdminConfig.getLevel(localPlayer:GetAttribute("AdminRole"))
end

function AdminSession.canUse(action): boolean
	return AdminSession.getMyLevel() >= AdminConfig.getLevel(action.minRole)
end

-- Red for dangerous actions, green for good ones, cyan otherwise.
function AdminSession.getToneColor(action): Color3
	return TONE_COLORS[action.tone or "neutral"]
end

-- Sends one admin request. Returns whether it succeeded and the server's answer.
function AdminSession.request(requestType: string, name: string, payload: { [string]: any }?): (boolean, any)
	local isDelivered, isSuccess, result = pcall(function()
		return Remotes.getFunction("AdminRequest"):InvokeServer(requestType, name, payload or {})
	end)
	if not isDelivered then
		return false, "Request failed"
	end
	return isSuccess == true, result
end

-- Runs a catalog action, shows the server's message and reloads the tab.
function AdminSession.runAction(action, targetUserId: number?, args: { [string]: any }): boolean
	local isSuccess, message = AdminSession.request("run", action.id, { targetUserId = targetUserId, args = args })
	Notifications.toast(tostring(message), if isSuccess then "success" else "error")
	task.delay(REFRESH_AFTER_ACTION_SECONDS, AdminSession.refreshCurrentTab)
	return isSuccess
end

return AdminSession
