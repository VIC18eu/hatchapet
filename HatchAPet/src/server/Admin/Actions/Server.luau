--[[
	Server actions: announcements, events and boosts, gifts for everyone, lock and shutdown.
]]

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Events = require(Shared.Config.Events)
local NumberFormat = require(Shared.Util.NumberFormat)
local Rarities = require(Shared.Config.Rarities)

local ActionHelpers = require(script.Parent.ActionHelpers)

local Handlers: { [string]: ActionHelpers.Handler } = {}

Handlers.announce = function(context)
	context.adminService.announce(`📢 {context.admin.DisplayName}`, context.args.message)
	return true, "Announced to this server"
end

Handlers.announceGlobal = function(context)
	context.adminService.announceGlobal(context.admin, context.args.message)
	return true, "Announced to every server"
end

-- Server: events & boosts

Handlers.startEvent = function(context)
	local duration = ActionHelpers.capDuration(context.args.duration)
	context.services.EventService.startEvent(context.args.eventId, duration)
	return true, `Started {Events.ById[context.args.eventId].displayName} for {NumberFormat.duration(duration)}`
end

Handlers.startEventGlobal = function(context)
	local duration = ActionHelpers.capDuration(context.args.duration)
	context.adminService.startEventGlobal(context.args.eventId, duration)
	return true, `Started {Events.ById[context.args.eventId].displayName} in every server`
end

Handlers.stopEvent = function(context)
	if not context.services.EventService.stopEvent() then
		return false, "No event is running"
	end
	return true, "Event stopped"
end

Handlers.setAutoEvents = function(context)
	context.services.EventService.setAutoEvents(context.args.enabled)
	return true, `Automatic events {if context.args.enabled then "on" else "off"}`
end

Handlers.setBoost = function(context)
	local args = context.args
	local duration = ActionHelpers.capDuration(args.duration)
	context.services.EventService.setBoost(args.luck, args.income, args.modifiers, duration)
	local parts = {}
	if args.luck > 0 then
		table.insert(parts, `+{math.floor(args.luck * 100)}% luck`)
	end
	if args.income > 1 then
		table.insert(parts, `{args.income}x money`)
	end
	if args.modifiers > 1 then
		table.insert(parts, `{args.modifiers}x modifiers`)
	end
	local summary = if #parts > 0 then table.concat(parts, ", ") else "no bonus"
	context.adminService.announce("🚀 SERVER BOOST!", `{summary} for {NumberFormat.duration(duration)}`)
	return true, `Boost on: {summary}`
end

Handlers.clearBoost = function(context)
	context.services.EventService.clearBoost()
	return true, "Boost removed"
end

-- Server: everyone

Handlers.giveAllMoney = function(context)
	local count = 0
	for player in context.services.DataService.getAllLoaded() do
		context.services.EconomyService.addMoney(player, context.args.amount)
		ActionHelpers.notify(context, player, `An admin gave everyone {NumberFormat.money(context.args.amount)}!`, "success")
		count += 1
	end
	return true, `Gave {NumberFormat.money(context.args.amount)} to {count} players`
end

Handlers.giveAllDna = function(context)
	local rarity = Rarities.get(context.args.rarityId)
	local count = 0
	for player in context.services.DataService.getAllLoaded() do
		context.services.DnaService.grantRandomDna(player, rarity.order, "admin")
		count += 1
	end
	return true, `Gave {count} players a {rarity.displayName}+ DNA`
end

Handlers.respawnAll = function(_context)
	for _, player in Players:GetPlayers() do
		task.spawn(player.LoadCharacter, player)
	end
	return true, "Respawned everyone"
end

-- Server: control

Handlers.lockServer = function(context)
	context.adminService.setServerLocked(context.args.enabled)
	return true, if context.args.enabled then "Server locked: only admins can join" else "Server unlocked"
end

Handlers.shutdownServer = function(context)
	-- Defer so the admin's request returns before they are kicked.
	task.delay(1, context.adminService.shutdownServer, context.args.reason)
	return true, "Shutting down this server..."
end

Handlers.shutdownAll = function(context)
	task.delay(1, context.adminService.shutdownAllServers, context.args.reason)
	return true, "Shutting down every server..."
end

return Handlers
