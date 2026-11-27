--[[
	Account actions: session roles, saving and wiping data (online and offline).
]]

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local NumberFormat = require(Shared.Util.NumberFormat)

local ActionHelpers = require(script.Parent.ActionHelpers)

type Context = ActionHelpers.Context

local Handlers: { [string]: ActionHelpers.Handler } = {}

Handlers.setRole = function(context)
	local target = context.target :: Player
	if target == context.admin then
		return false, "You can't change your own role"
	end
	context.adminService.setSessionRole(target, context.args.role)
	ActionHelpers.notify(context, target, if context.args.role == "None" then "Your admin role was removed." else `You are now {context.args.role} in this server.`, "info")
	return true, `{target.Name} is now {context.args.role} in this server`
end

Handlers.saveData = function(context)
	local target = context.target :: Player
	context.services.DataService.save(target)
	return true, `Saved {target.Name}'s data`
end

Handlers.wipeData = function(context)
	local target = context.target :: Player
	context.services.DataService.reset(target)
	target:Kick("Your progress was reset by an admin. Please rejoin.")
	return true, `Wiped {target.Name}'s data`
end

-- Offline accounts

local function editOffline(context: Context, transform: (any) -> (), doneText: string): (boolean, string)
	local userId, name, failure = ActionHelpers.resolveUser(context)
	if not userId then
		return false, failure :: string
	end
	if Players:GetPlayerByUserId(userId) then
		return false, `{name} is in this server: use the Players tab instead`
	end
	local isOk, editError = context.services.DataService.updateOffline(userId, transform)
	if not isOk then
		return false, `Edit failed: {editError}`
	end
	return true, `{doneText} for {name} ({userId})`
end

Handlers.offlineSetMoney = function(context)
	return editOffline(context, function(data)
		data.money = context.args.amount
	end, `Money set to {NumberFormat.money(context.args.amount)}`)
end

Handlers.offlineWipe = function(context)
	local fresh = context.services.DataService.createDefaultData()
	return editOffline(context, function(data)
		table.clear(data)
		for key, value in fresh do
			data[key] = value
		end
	end, "Data wiped")
end

return Handlers
