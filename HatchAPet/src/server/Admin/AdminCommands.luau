--[[
	Chat commands for admins, e.g.:
	  ;money me 1.5M        ;pet bob Dragon 3 shiny,gold     ;kick bob being rude
	  ;fly me               ;fly me off                      ;event LuckyHour 10m
	  ;ban bob 2d spamming  ;announce Update in 5 minutes!   ;cmds

	Words map, in order, onto the action's parameters from AdminCatalog; the last
	text parameter (a reason or message) takes every remaining word. Player actions
	take a target first: me, all, others, or the start of a name / display name.
	Every command runs through AdminService.runAction, so it has exactly the same
	permission checks as the panel.
]]

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local AdminCatalog = require(Shared.Admin.AdminCatalog)
local AdminConfig = require(Shared.Config.Admin)

local HELP_ALIASES = { cmds = true, commands = true, help = true }

local AdminCommands = {}

local adminService
local chatConnections: { [Player]: RBXScriptConnection } = {}

local function reply(player: Player, text: string, isSuccess: boolean?)
	adminService.sendToClient(player, { type = "chat", text = text, isSuccess = isSuccess ~= false })
end

local function findPlayers(admin: Player, selector: string): { Player }
	local lowered = string.lower(selector)
	if lowered == "me" then
		return { admin }
	elseif lowered == "all" then
		return Players:GetPlayers()
	elseif lowered == "others" then
		local others = {}
		for _, player in Players:GetPlayers() do
			if player ~= admin then
				table.insert(others, player)
			end
		end
		return others
	end
	for _, player in Players:GetPlayers() do
		if string.lower(player.Name) == lowered or string.lower(player.DisplayName) == lowered then
			return { player }
		end
	end
	local matches = {}
	for _, player in Players:GetPlayers() do
		local name, displayName = string.lower(player.Name), string.lower(player.DisplayName)
		if string.sub(name, 1, #lowered) == lowered or string.sub(displayName, 1, #lowered) == lowered then
			table.insert(matches, player)
		end
	end
	return matches
end

-- Pairs chat words with the action's params; the rest-param takes what is left.
local function mapWords(action, words: { string }): { [string]: any }
	local rawArgs = {}
	local wordIndex = 1
	for _, param in action.params do
		if wordIndex > #words then
			break
		end
		if param.isRest then
			rawArgs[param.key] = table.concat(words, " ", wordIndex)
			wordIndex = #words + 1
		else
			rawArgs[param.key] = words[wordIndex]
			wordIndex += 1
		end
	end
	return rawArgs
end

local function describeUsage(action): string
	local parts = { AdminConfig.COMMAND_PREFIX .. action.aliases[1] }
	if action.scope == "player" then
		table.insert(parts, "<player>")
	end
	for _, param in action.params do
		local isOptional = param.default ~= nil or param.isOptional
		table.insert(parts, if isOptional then `[{param.key}]` else `<{param.key}>`)
	end
	return table.concat(parts, " ")
end

-- One chat line per panel section, so the list stays readable.
local function sendHelp(admin: Player)
	local level = adminService.getLevel(admin)
	for _, scope in { "player", "server", "offline" } do
		for _, category in AdminCatalog.CATEGORY_ORDER[scope] do
			local usages = {}
			for _, action in AdminCatalog.getActions(scope :: any, category) do
				if level >= AdminConfig.getLevel(action.minRole) then
					table.insert(usages, describeUsage(action))
				end
			end
			if #usages > 0 then
				reply(admin, `{category}: {table.concat(usages, "  |  ")}`)
			end
		end
	end
	reply(admin, "Targets: me, all, others or part of a name. Amounts: 1.5M, 2B, 1e12. Durations: 30s, 10m, 2h, 7d, perm.")
end

local function runCommand(admin: Player, message: string)
	local body = string.sub(message, #AdminConfig.COMMAND_PREFIX + 1)
	local words = {}
	for word in string.gmatch(body, "%S+") do
		table.insert(words, word)
	end
	local commandName = string.lower(table.remove(words, 1) or "")
	if HELP_ALIASES[commandName] then
		sendHelp(admin)
		return
	end
	local action = AdminCatalog.ByAlias[commandName]
	if not action then
		reply(admin, `Unknown command "{commandName}". Type {AdminConfig.COMMAND_PREFIX}cmds for the list.`, false)
		return
	end

	if action.scope ~= "player" then
		local isSuccess, result = adminService.runAction(admin, action.id, nil, mapWords(action, words))
		reply(admin, result, isSuccess)
		return
	end

	local selector = table.remove(words, 1)
	if not selector then
		reply(admin, `Usage: {describeUsage(action)}`, false)
		return
	end
	local targets = findPlayers(admin, selector)
	if #targets == 0 then
		reply(admin, `No player matches "{selector}"`, false)
		return
	end
	local rawArgs = mapWords(action, words)
	local successCount, lastMessage = 0, ""
	for _, target in targets do
		local isSuccess, result = adminService.runAction(admin, action.id, target, rawArgs)
		lastMessage = result
		if isSuccess then
			successCount += 1
		elseif #targets == 1 then
			reply(admin, result, false)
			return
		end
	end
	if #targets == 1 then
		reply(admin, lastMessage, true)
	else
		reply(admin, `{action.label}: done for {successCount}/{#targets} players`, successCount > 0)
	end
end

function AdminCommands.init(service)
	adminService = service
end

function AdminCommands.attach(player: Player)
	chatConnections[player] = player.Chatted:Connect(function(message)
		if string.sub(message, 1, #AdminConfig.COMMAND_PREFIX) ~= AdminConfig.COMMAND_PREFIX then
			return
		end
		if adminService.getLevel(player) <= 0 then
			return
		end
		local isOk, failure = pcall(runCommand, player, message)
		if not isOk then
			warn(`[AdminCommands] {failure}`)
			reply(player, "That command failed (see the server output)", false)
		end
	end)
end

function AdminCommands.detach(player: Player)
	local connection = chatConnections[player]
	if connection then
		connection:Disconnect()
		chatConnections[player] = nil
	end
end

return AdminCommands
