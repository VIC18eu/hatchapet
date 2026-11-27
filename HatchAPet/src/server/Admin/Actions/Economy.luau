--[[
	Economy actions: give or set money and crystals, collect a pen.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local NumberFormat = require(Shared.Util.NumberFormat)

local ActionHelpers = require(script.Parent.ActionHelpers)

local Handlers: { [string]: ActionHelpers.Handler } = {}

Handlers.giveMoney = function(context)
	local target = context.target :: Player
	context.services.EconomyService.addMoney(target, context.args.amount)
	ActionHelpers.notify(context, target, `An admin gave you {NumberFormat.money(context.args.amount)}!`, "success")
	return true, `Gave {NumberFormat.money(context.args.amount)} to {target.Name}`
end

Handlers.setMoney = function(context)
	local target = context.target :: Player
	context.services.EconomyService.setMoney(target, context.args.amount)
	return true, `Set {target.Name}'s money to {NumberFormat.money(context.args.amount)}`
end

Handlers.giveCrystals = function(context)
	local target = context.target :: Player
	local amount = math.floor(context.args.amount)
	context.services.CrystalService.add(target, amount, "admin")
	ActionHelpers.notify(context, target, `An admin gave you 💎 {amount}!`, "success")
	return true, `Gave 💎 {amount} to {target.Name}`
end

Handlers.setCrystals = function(context)
	local target = context.target :: Player
	context.services.CrystalService.set(target, context.args.amount)
	return true, `Set {target.Name}'s crystals to 💎 {math.floor(context.args.amount)}`
end

Handlers.collectPen = function(context)
	local target = context.target :: Player
	context.services.EconomyService.collectPen(target)
	return true, `Collected {target.Name}'s pen`
end

return Handlers
