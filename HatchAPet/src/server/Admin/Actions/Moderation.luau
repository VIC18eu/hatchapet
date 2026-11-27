--[[
	Moderation actions: kick, warn, mute, ban (online players and offline accounts).
]]

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local AdminConfig = require(Shared.Config.Admin)

local ActionHelpers = require(script.Parent.ActionHelpers)

local Handlers: { [string]: ActionHelpers.Handler } = {}

Handlers.kick = function(context)
	local target = context.target :: Player
	target:Kick(`You were kicked by an admin.\nReason: {context.args.reason}`)
	return true, `Kicked {target.Name}`
end

Handlers.warn = function(context)
	local target = context.target :: Player
	context.adminService.sendToClient(target, { type = "warn", message = context.args.message, from = context.admin.DisplayName })
	return true, `Warned {target.Name}`
end

Handlers.mute = function(context)
	local target = context.target :: Player
	context.adminService.mute(target.UserId, context.args.duration)
	ActionHelpers.notify(context, target, `You were muted {ActionHelpers.describeDuration(context.args.duration)}.`, "error")
	return true, `Muted {target.Name} {ActionHelpers.describeDuration(context.args.duration)}`
end

Handlers.unmute = function(context)
	local target = context.target :: Player
	context.adminService.unmute(target.UserId)
	ActionHelpers.notify(context, target, "You can chat again.", "success")
	return true, `Unmuted {target.Name}`
end

Handlers.ban = function(context)
	local target = context.target :: Player
	local limitError = ActionHelpers.getBanDurationError(context, context.args.duration)
	if limitError then
		return false, limitError
	end
	local isOk, failure = context.adminService.ban(context.admin, target.UserId, target.Name, context.args.duration, context.args.reason)
	if not isOk then
		return false, `Ban failed: {failure}`
	end
	return true, `Banned {target.Name} {ActionHelpers.describeDuration(context.args.duration)}`
end

-- Offline accounts

Handlers.banUser = function(context)
	local limitError = ActionHelpers.getBanDurationError(context, context.args.duration)
	if limitError then
		return false, limitError
	end
	local userId, name, failure = ActionHelpers.resolveUser(context)
	if not userId then
		return false, failure :: string
	end
	local online = Players:GetPlayerByUserId(userId)
	if online and not context.adminService.canTarget(context.admin, online) then
		return false, "You can't ban someone with a role equal to or above yours"
	end
	if AdminConfig.getLevel(AdminConfig.USERS[userId]) >= context.adminService.getLevel(context.admin) then
		return false, "You can't ban someone with a role equal to or above yours"
	end
	local isOk, banError = context.adminService.ban(context.admin, userId, name :: string, context.args.duration, context.args.reason)
	if not isOk then
		return false, `Ban failed: {banError}`
	end
	return true, `Banned {name} ({userId}) {ActionHelpers.describeDuration(context.args.duration)}`
end

Handlers.unbanUser = function(context)
	local userId, name, failure = ActionHelpers.resolveUser(context)
	if not userId then
		return false, failure :: string
	end
	local isOk, unbanError = context.adminService.unban(userId)
	if not isOk then
		return false, `Unban failed: {unbanError}`
	end
	return true, `Unbanned {name} ({userId})`
end

return Handlers
