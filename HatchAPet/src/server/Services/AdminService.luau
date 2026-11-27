--[[
	Admin system core: who is an admin, the one remote the panel talks to, and the
	moderation state shared by actions and chat commands.

	- Roles come from Shared.Config.Admin (UserIds, group ranks, the creator) plus
	  temporary per-server roles. The role is mirrored in the "AdminRole" player
	  attribute so the client knows to show the panel (the server never trusts it).
	- Every request is checked here: role, rate limit, argument schema, and the
	  role hierarchy (nobody can act on someone of equal or higher rank).
	- Bans live in a DataStore (every server checks them on join) and, when the
	  Roblox Ban API is available, in Players:BanAsync too.
	- Mutes, server lock and the audit log are kept here; cross-server messages
	  (global announcements, events, shutdowns, ban kicks) use MessagingService.

	Action handlers live in Server.Admin.AdminActions; chat parsing in AdminCommands.
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Stats = game:GetService("Stats")
local TextChatService = game:GetService("TextChatService")

local Shared = game:GetService("ReplicatedStorage").Shared
local AdminCatalog = require(Shared.Admin.AdminCatalog)
local AdminConfig = require(Shared.Config.Admin)
local AdminParse = require(Shared.Admin.AdminParse)
local NumberFormat = require(Shared.Util.NumberFormat)
local Remotes = require(Shared.Remotes)

local AdminFolder = script.Parent.Parent.Admin
local AdminActions = require(AdminFolder.AdminActions)
local AdminCommands = require(AdminFolder.AdminCommands)
local RemoteGuard = require(script.Parent.Parent.Network.RemoteGuard)
local Validate = require(script.Parent.Parent.Network.Validate)

local STORE_NAME = "HatchAPet_Admin_v1"
local BANS_KEY = "Bans"
local LOG_KEY = "AuditLog"
local MESSAGING_TOPIC = "HatchAPetAdmin"
local BAN_REFRESH_SECONDS = 60
local LOG_FLUSH_SECONDS = 30
local MUTE_CHECK_SECONDS = 5
local MAX_REQUEST_NAME_LENGTH = 64

export type Role = AdminConfig.RoleName

export type BanEntry = {
	userId: number,
	name: string,
	reason: string,
	byUserId: number,
	byName: string,
	at: number,
	expiresAt: number, -- 0 = permanent
}

export type LogEntry = {
	at: number,
	adminName: string,
	adminUserId: number,
	actionId: string,
	target: string,
	details: string,
	isSuccess: boolean,
}

local AdminService = {}

local services
local store: DataStore? = nil
local adminEvent: RemoteEvent
local serverStartedAt = os.time()
local isServerLocked = false

local sessionRoles: { [number]: Role } = {}
local groupRoles: { [number]: Role? } = {}
local bans: { [string]: BanEntry } = {}
local mutes: { [number]: number } = {} -- userId -> expiresAt (0 = until unmuted)
local joinedAt: { [Player]: number } = {}
local auditLog: { LogEntry } = {}
local isLogDirty = false

-- Roles ----------------------------------------------------------------------

local function getCreatorUserId(): number?
	if game.CreatorType == Enum.CreatorType.User then
		return game.CreatorId
	end
	return nil
end

local function highestRole(roles: { Role? }): Role?
	local best: Role? = nil
	for _, role in roles do
		if role and AdminConfig.getLevel(role) > AdminConfig.getLevel(best) then
			best = role
		end
	end
	return best
end

local function loadGroupRole(player: Player)
	local groupId = AdminConfig.GROUP.id
	if groupId == 0 then
		return
	end
	local isOk, rank = pcall(player.GetRankInGroup, player, groupId)
	if not isOk then
		return
	end
	local bestRole: Role? = nil
	for minimumRank, role in AdminConfig.GROUP.ranks do
		if rank >= minimumRank and AdminConfig.getLevel(role) > AdminConfig.getLevel(bestRole) then
			bestRole = role
		end
	end
	-- The group owner (rank 255) always owns a group game.
	if game.CreatorType == Enum.CreatorType.Group and game.CreatorId == groupId and rank == 255 then
		bestRole = "Owner"
	end
	groupRoles[player.UserId] = bestRole
end

function AdminService.getRole(player: Player): Role?
	local userId = player.UserId
	local creatorRole: Role? = if getCreatorUserId() == userId then "Owner" else nil
	return highestRole({ AdminConfig.USERS[userId], groupRoles[userId], sessionRoles[userId], creatorRole })
end

function AdminService.getLevel(player: Player): number
	return AdminConfig.getLevel(AdminService.getRole(player))
end

local function refreshRoleAttribute(player: Player)
	player:SetAttribute("AdminRole", AdminService.getRole(player))
end

-- Owner-only: a role for this server session ("None" removes it).
function AdminService.setSessionRole(player: Player, role: string)
	sessionRoles[player.UserId] = if role == "None" then nil else role :: Role
	refreshRoleAttribute(player)
end

-- Audit log ------------------------------------------------------------------

function AdminService.log(admin: Player?, actionId: string, target: string, details: string, isSuccess: boolean)
	table.insert(auditLog, {
		at = os.time(),
		adminName = if admin then admin.Name else "Server",
		adminUserId = if admin then admin.UserId else 0,
		actionId = actionId,
		target = target,
		details = string.sub(details, 1, 200),
		isSuccess = isSuccess,
	})
	while #auditLog > AdminConfig.LOG_SIZE do
		table.remove(auditLog, 1)
	end
	isLogDirty = true
end

local function flushLog()
	if not store or not isLogDirty then
		return
	end
	isLogDirty = false
	local localEntries = table.clone(auditLog)
	pcall(function()
		(store :: DataStore):UpdateAsync(LOG_KEY, function(stored)
			-- Merge with entries other servers wrote, newest last, without duplicates.
			local merged = {}
			local seen = {}
			for _, entry in (stored or {}) :: { LogEntry } do
				local key = `{entry.at}|{entry.adminUserId}|{entry.actionId}|{entry.target}`
				seen[key] = true
				table.insert(merged, entry)
			end
			for _, entry in localEntries do
				local key = `{entry.at}|{entry.adminUserId}|{entry.actionId}|{entry.target}`
				if not seen[key] then
					table.insert(merged, entry)
				end
			end
			table.sort(merged, function(first, second)
				return first.at < second.at
			end)
			while #merged > AdminConfig.LOG_SIZE do
				table.remove(merged, 1)
			end
			return merged
		end)
	end)
end

local function loadLog()
	if not store then
		return
	end
	local isOk, stored = pcall(function()
		return (store :: DataStore):GetAsync(LOG_KEY)
	end)
	if isOk and type(stored) == "table" then
		for _, entry in stored do
			table.insert(auditLog, entry)
		end
	end
end

-- Cross-server messages ------------------------------------------------------

local function publish(message: { [string]: any })
	task.spawn(function()
		local isOk, failure = pcall(MessagingService.PublishAsync, MessagingService, MESSAGING_TOPIC, HttpService:JSONEncode(message))
		if not isOk then
			warn(`[AdminService] MessagingService publish failed: {failure}`)
		end
	end)
end

function AdminService.announce(title: string, message: string)
	Remotes.getEvent("Announcement"):FireAllClients({ kind = "admin", title = title, message = message })
end

local function kickEveryone(message: string)
	for _, player in Players:GetPlayers() do
		player:Kick(message)
	end
end

-- Bans -----------------------------------------------------------------------

local function isBanActive(entry: BanEntry): boolean
	return entry.expiresAt == 0 or entry.expiresAt > os.time()
end

local function formatBanMessage(entry: BanEntry): string
	local untilText = if entry.expiresAt == 0
		then "permanently"
		else `for {NumberFormat.duration(entry.expiresAt - os.time())}`
	return `You are banned {untilText}.\nReason: {entry.reason}`
end

local function refreshBans()
	if not store then
		return
	end
	local isOk, stored = pcall(function()
		return (store :: DataStore):GetAsync(BANS_KEY)
	end)
	if isOk and type(stored) == "table" then
		bans = stored
	end
end

local function updateBans(transform: ({ [string]: BanEntry }) -> ()): (boolean, string?)
	transform(bans)
	if not store then
		return true, nil -- Studio without API access: this server only.
	end
	local isOk, failure = pcall(function()
		(store :: DataStore):UpdateAsync(BANS_KEY, function(stored)
			local current = if type(stored) == "table" then stored else {}
			transform(current)
			-- Drop expired bans so the key never grows without bound.
			for key, entry in current do
				if not isBanActive(entry) then
					current[key] = nil
				end
			end
			bans = current
			return current
		end)
	end)
	return isOk, if isOk then nil else tostring(failure)
end

function AdminService.getBan(userId: number): BanEntry?
	local entry = bans[tostring(userId)]
	return if entry and isBanActive(entry) then entry else nil
end

function AdminService.ban(admin: Player, userId: number, name: string, durationSeconds: number, reason: string): (boolean, string?)
	local entry: BanEntry = {
		userId = userId,
		name = name,
		reason = reason,
		byUserId = admin.UserId,
		byName = admin.Name,
		at = os.time(),
		expiresAt = if durationSeconds == 0 then 0 else os.time() + durationSeconds,
	}
	local isOk, failure = updateBans(function(current)
		current[tostring(userId)] = entry
	end)
	if not isOk then
		return false, failure
	end
	-- Roblox's own ban also catches alt accounts; it is unavailable in Studio.
	pcall(Players.BanAsync, Players, {
		UserIds = { userId },
		ApplyToUniverse = true,
		Duration = if durationSeconds == 0 then -1 else math.floor(durationSeconds),
		DisplayReason = reason,
		PrivateReason = `Banned by {admin.Name} ({admin.UserId}) via admin panel`,
		ExcludeAltAccounts = false,
	})
	local online = Players:GetPlayerByUserId(userId)
	if online then
		online:Kick(formatBanMessage(entry))
	end
	publish({ type = "ban", userId = userId })
	return true, nil
end

function AdminService.unban(userId: number): (boolean, string?)
	local isOk, failure = updateBans(function(current)
		current[tostring(userId)] = nil
	end)
	if not isOk then
		return false, failure
	end
	pcall(Players.UnbanAsync, Players, { UserIds = { userId }, ApplyToUniverse = true })
	publish({ type = "bansChanged" })
	return true, nil
end

-- Mutes ----------------------------------------------------------------------

local function applyMuteToSources(userId: number, isMuted: boolean)
	local channels = TextChatService:FindFirstChild("TextChannels")
	if not channels then
		return
	end
	for _, descendant in channels:GetDescendants() do
		if descendant:IsA("TextSource") and descendant.UserId == userId then
			descendant.CanSend = not isMuted
		end
	end
end

function AdminService.isMuted(userId: number): boolean
	local expiresAt = mutes[userId]
	return expiresAt ~= nil and (expiresAt == 0 or expiresAt > os.time())
end

function AdminService.mute(userId: number, durationSeconds: number)
	mutes[userId] = if durationSeconds == 0 then 0 else os.time() + durationSeconds
	applyMuteToSources(userId, true)
end

function AdminService.unmute(userId: number)
	mutes[userId] = nil
	applyMuteToSources(userId, false)
end

local function watchTextSources()
	local channels = TextChatService:WaitForChild("TextChannels", 30)
	if not channels then
		return
	end
	-- New channels / sources (e.g. a muted player respawning) inherit the mute.
	channels.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("TextSource") and AdminService.isMuted(descendant.UserId) then
			descendant.CanSend = false
		end
	end)
	-- Admin command messages are hidden from everyone else.
	local general = channels:WaitForChild("RBXGeneral", 30)
	if general and general:IsA("TextChannel") then
		general.ShouldDeliverCallback = function(message: TextChatMessage, recipient: TextSource)
			local sender = message.TextSource
			if not sender or sender.UserId == recipient.UserId then
				return true
			end
			if string.sub(message.Text, 1, #AdminConfig.COMMAND_PREFIX) ~= AdminConfig.COMMAND_PREFIX then
				return true
			end
			local senderPlayer = Players:GetPlayerByUserId(sender.UserId)
			return not (senderPlayer and AdminService.getLevel(senderPlayer) > 0)
		end
	end
end

-- Server state ---------------------------------------------------------------

function AdminService.setServerLocked(isLocked: boolean)
	isServerLocked = isLocked
	workspace:SetAttribute("ServerLocked", isLocked)
end

function AdminService.shutdownServer(message: string)
	isServerLocked = true
	kickEveryone(`This server was shut down by an admin.\n{message}`)
end

function AdminService.shutdownAllServers(message: string)
	publish({ type = "shutdown", message = message })
	AdminService.shutdownServer(message)
end

function AdminService.announceGlobal(admin: Player, message: string)
	publish({ type = "announce", title = `📢 {admin.DisplayName}`, message = message })
	AdminService.announce(`📢 {admin.DisplayName}`, message)
end

function AdminService.startEventGlobal(eventId: string, durationSeconds: number)
	publish({ type = "event", eventId = eventId, duration = durationSeconds })
	services.EventService.startEvent(eventId, durationSeconds)
end

local function onMessage(packet)
	local isOk, message = pcall(HttpService.JSONDecode, HttpService, packet.Data)
	if not isOk or type(message) ~= "table" then
		return
	end
	if message.type == "announce" then
		AdminService.announce(tostring(message.title), tostring(message.message))
	elseif message.type == "event" then
		services.EventService.startEvent(tostring(message.eventId), tonumber(message.duration) or 300)
	elseif message.type == "shutdown" then
		AdminService.shutdownServer(tostring(message.message))
	elseif message.type == "ban" then
		task.spawn(function()
			refreshBans()
			local banned = Players:GetPlayerByUserId(tonumber(message.userId) or 0)
			local entry = banned and AdminService.getBan(banned.UserId)
			if banned and entry then
				banned:Kick(formatBanMessage(entry))
			end
		end)
	elseif message.type == "bansChanged" then
		task.spawn(refreshBans)
	end
end

-- Helpers used by actions ----------------------------------------------------

function AdminService.sendToClient(player: Player, payload: { [string]: any })
	adminEvent:FireClient(player, payload)
end

function AdminService.getJoinedAt(player: Player): number
	return joinedAt[player] or os.time()
end

-- Username or UserId -> (userId, name), using Roblox's lookup (yields).
function AdminService.resolveUser(raw: number | string): (number?, string?)
	if type(raw) == "number" then
		local isOk, name = pcall(Players.GetNameFromUserIdAsync, Players, raw)
		return raw, if isOk then name else `User {raw}`
	end
	for _, player in Players:GetPlayers() do
		if string.lower(player.Name) == string.lower(raw) then
			return player.UserId, player.Name
		end
	end
	local isOk, userId = pcall(Players.GetUserIdFromNameAsync, Players, raw)
	if not isOk then
		return nil, nil
	end
	return userId, raw
end

-- Request handling -----------------------------------------------------------

-- Can `admin` use a player-scope action on `target`? Self is always allowed.
function AdminService.canTarget(admin: Player, target: Player): boolean
	return admin == target or AdminService.getLevel(admin) > AdminService.getLevel(target)
end

-- Why `admin` can't use a player-scope `action` on `target`, or nil when they can.
local function getTargetError(admin: Player, action, target: Player?): string?
	if not target or target.Parent ~= Players then
		return "That player is not in this server"
	end
	if not AdminService.canTarget(admin, target) then
		return `You can't use {action.label} on someone with a role equal to or above yours`
	end
	return nil
end

-- Audit log text: who the action was aimed at.
local function describeTarget(target: Player?, args): string
	if target then
		return `{target.Name} ({target.UserId})`
	end
	return if args.user then tostring(args.user) else "server"
end

-- Audit log text: "amount=500, reason=spam" (tables such as modifier sets are left out).
local function describeArgs(args): string
	local parts = {}
	for key, value in args do
		if typeof(value) ~= "table" then
			table.insert(parts, `{key}={value}`)
		end
	end
	return table.concat(parts, ", ")
end

--[[
	Runs one catalog action for `admin`. `target` is required for player-scope
	actions. Returns success + a message for the admin.
]]
function AdminService.runAction(admin: Player, actionId: string, target: Player?, rawArgs: { [string]: any }?): (boolean, string)
	local action = AdminCatalog.ById[actionId]
	if not action then
		return false, "Unknown action"
	end
	if AdminService.getLevel(admin) < AdminConfig.getLevel(action.minRole) then
		return false, `{action.label} needs the {action.minRole} role`
	end
	local args, failure = AdminParse.parseArgs(action.params, rawArgs)
	if not args then
		return false, failure or "Invalid arguments"
	end
	local targetError = if action.scope == "player" then getTargetError(admin, action, target) else nil
	if targetError then
		return false, targetError
	end

	local isOk, isSuccess, message = pcall(AdminActions.run, action, {
		admin = admin,
		target = target,
		args = args,
		services = services,
		adminService = AdminService,
	})
	if not isOk then
		warn(`[AdminService] {actionId} failed: {isSuccess}`)
		message = "Something went wrong (see the server output)"
		isSuccess = false
	end
	AdminService.log(admin, actionId, describeTarget(target, args), `{describeArgs(args)} -> {message}`, isSuccess == true)
	return isSuccess == true, tostring(message or "")
end

local QUERIES = {}

function QUERIES.overview(admin: Player)
	local playerList = {}
	for _, player in Players:GetPlayers() do
		table.insert(playerList, {
			userId = player.UserId,
			name = player.Name,
			displayName = player.DisplayName,
			role = AdminService.getRole(player),
			income = player:GetAttribute("IncomePerSecond") or 0,
			canTarget = AdminService.canTarget(admin, player),
		})
	end
	table.sort(playerList, function(first, second)
		return first.income > second.income
	end)
	local eventStatus = services.EventService.getStatus()
	return {
		players = playerList,
		myRole = AdminService.getRole(admin),
		server = {
			jobId = if game.JobId ~= "" then game.JobId else "Studio",
			placeVersion = game.PlaceVersion,
			isPrivate = game.PrivateServerId ~= "",
			isStudio = RunService:IsStudio(),
			uptime = os.time() - serverStartedAt,
			playerCount = #Players:GetPlayers(),
			maxPlayers = Players.MaxPlayers,
			memoryMb = math.floor(Stats:GetTotalMemoryUsageMb()),
			physicsFps = math.floor(workspace:GetRealPhysicsFPS()),
			isLocked = isServerLocked,
			hasDataStores = store ~= nil and services.DataService.isStoreAvailable(),
			event = eventStatus,
			now = os.time(),
		},
	}
end

function QUERIES.player(admin: Player, args)
	local target = Players:GetPlayerByUserId(tonumber(args and args.userId) or 0)
	if not target then
		return nil
	end
	return AdminActions.describePlayer(target, services, AdminService, admin)
end

function QUERIES.bans()
	local list = {}
	for _, entry in bans do
		if isBanActive(entry) then
			table.insert(list, entry)
		end
	end
	table.sort(list, function(first, second)
		return first.at > second.at
	end)
	local muted = {}
	for userId, expiresAt in mutes do
		if AdminService.isMuted(userId) then
			local player = Players:GetPlayerByUserId(userId)
			table.insert(muted, { userId = userId, name = if player then player.Name else tostring(userId), expiresAt = expiresAt })
		end
	end
	return { bans = list, mutes = muted, now = os.time() }
end

function QUERIES.logs()
	local newestFirst = {}
	for index = #auditLog, 1, -1 do
		table.insert(newestFirst, auditLog[index])
	end
	return { entries = newestFirst, now = os.time() }
end

function QUERIES.lookup(_admin: Player, args)
	local raw = args and args.user
	if type(raw) ~= "string" and type(raw) ~= "number" then
		return { error = "Type a username or UserId" }
	end
	local userId, name = AdminService.resolveUser(tonumber(raw) or raw)
	if not userId then
		return { error = "No Roblox account with that name" }
	end
	local isOk, data = services.DataService.readOffline(userId)
	return {
		userId = userId,
		name = name,
		isOnlineHere = Players:GetPlayerByUserId(userId) ~= nil,
		ban = AdminService.getBan(userId),
		error = if isOk then nil else tostring(data),
		summary = if isOk and data then AdminActions.summarizeData(data) else nil,
		hasData = isOk and data ~= nil,
	}
end

local function onAdminRequest(player: Player, requestType: unknown, name: unknown, payload: unknown): (boolean, any)
	if AdminService.getLevel(player) <= 0 then
		return false, "Not an admin"
	end
	if not Validate.isText(name, MAX_REQUEST_NAME_LENGTH) then
		return false, "Bad request"
	end
	local body = if type(payload) == "table" then payload :: any else {}

	if requestType == "query" then
		local query = QUERIES[name]
		if not query then
			return false, "Unknown query"
		end
		local isOk, result = pcall(query, player, body)
		if not isOk then
			warn(`[AdminService] query {name} failed: {result}`)
			return false, "Query failed"
		end
		return true, result
	elseif requestType == "run" then
		local targetUserId = tonumber(body.targetUserId)
		local target = if targetUserId then Players:GetPlayerByUserId(targetUserId) else nil
		local rawArgs = if type(body.args) == "table" then body.args else {}
		local isSuccess, message = AdminService.runAction(player, name, target, rawArgs)
		return isSuccess, message
	end
	return false, "Bad request"
end

-- Lifecycle ------------------------------------------------------------------

local function checkJoin(player: Player)
	local entry = AdminService.getBan(player.UserId)
	if entry then
		player:Kick(formatBanMessage(entry))
		return
	end
	loadGroupRole(player)
	refreshRoleAttribute(player)
	if isServerLocked and AdminService.getLevel(player) <= 0 then
		player:Kick("This server is locked by an admin. Please join another server!")
	end
end

function AdminService.init(registry)
	services = registry
	local isOk, result = pcall(DataStoreService.GetDataStore, DataStoreService, STORE_NAME)
	store = if isOk then result else nil
	adminEvent = Remotes.getEvent("AdminEvent")
	RemoteGuard.onInvoke("AdminRequest", onAdminRequest, {
		maxPerSecond = AdminConfig.MAX_REQUESTS_PER_SECOND,
		burst = AdminConfig.MAX_REQUESTS_PER_SECOND,
	})
	AdminActions.validateCatalog(AdminCatalog)
	AdminCommands.init(AdminService)
end

-- A failing store (Studio without API access) behaves like no store: memory only.
local function dropStoreIfUnavailable()
	if not store then
		return
	end
	local isOk = pcall(function()
		(store :: DataStore):GetAsync(BANS_KEY)
	end)
	if not isOk then
		store = nil
	end
end

local function unmuteExpired()
	for userId, expiresAt in mutes do
		if expiresAt ~= 0 and expiresAt <= os.time() then
			AdminService.unmute(userId)
		end
	end
end

-- Every few seconds: lift expired mutes; less often: reload bans and save the log.
local function runMaintenanceLoop()
	local secondsSinceBanRefresh, secondsSinceLogFlush = 0, 0
	while true do
		task.wait(MUTE_CHECK_SECONDS)
		secondsSinceBanRefresh += MUTE_CHECK_SECONDS
		secondsSinceLogFlush += MUTE_CHECK_SECONDS
		unmuteExpired()
		if secondsSinceBanRefresh >= BAN_REFRESH_SECONDS then
			secondsSinceBanRefresh = 0
			refreshBans()
		end
		if secondsSinceLogFlush >= LOG_FLUSH_SECONDS then
			secondsSinceLogFlush = 0
			flushLog()
		end
	end
end

local function subscribeToOtherServers()
	local isOk, failure = pcall(MessagingService.SubscribeAsync, MessagingService, MESSAGING_TOPIC, onMessage)
	if not isOk then
		warn(`[AdminService] Cross-server admin messages unavailable: {failure}`)
	end
end

function AdminService.start()
	dropStoreIfUnavailable()
	refreshBans()
	loadLog()
	workspace:SetAttribute("ServerLocked", false)

	Players.PlayerAdded:Connect(checkJoin)
	for _, player in Players:GetPlayers() do
		task.spawn(checkJoin, player)
	end
	task.spawn(watchTextSources)
	task.spawn(subscribeToOtherServers)
	task.spawn(runMaintenanceLoop)
	game:BindToClose(flushLog)
end

function AdminService.loadPlayer(player: Player)
	joinedAt[player] = os.time()
	refreshRoleAttribute(player)
	AdminCommands.attach(player)
end

function AdminService.unloadPlayer(player: Player)
	joinedAt[player] = nil
	groupRoles[player.UserId] = nil
	AdminCommands.detach(player)
end

return AdminService
