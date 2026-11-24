--[[
	Replicates player state to the owning client.

	- Structural state (pets, incubators, inventory, quests...) is sent as a full
	  snapshot, batched: any number of markDirty calls in one frame -> one send.
	- Fast-changing numbers (money, pen pending, income) use player attributes
	  instead (see EconomyService), so they never trigger snapshots.

	Other services add derived fields through registerProvider.
]]

local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Remotes = require(Shared.Remotes)

local FLUSH_INTERVAL_SECONDS = 0.15

local StateService = {}

local services
local dirtyPlayers: { [Player]: boolean } = {}
local providers: { [string]: (Player) -> any } = {}
local stateUpdatedEvent: RemoteEvent
local notifyEvent: RemoteEvent

export type NotificationKind = "success" | "error" | "info" | "rare"

local function buildSnapshot(player: Player, data): { [string]: any }
	local snapshot = {
		penCapacity = data.penCapacity,
		incubatorCount = data.incubatorCount,
		unlockedIncubators = data.unlockedIncubators,
		tutorialCompleted = data.tutorialCompleted,
		luckLevel = data.luckLevel,
		pets = data.pets,
		dnaInventory = data.dnaInventory,
		heldDna = data.heldDna,
		incubators = data.incubators,
		discovered = data.discovered,
		daily = data.daily,
		quests = data.quests,
		stats = data.stats,
		serverTime = os.time(),
	}
	for key, provider in providers do
		local isOk, value = pcall(provider, player)
		if isOk then
			snapshot[key] = value
		else
			warn(`[StateService] provider "{key}" failed: {value}`)
		end
	end
	return snapshot
end

local function flush()
	for player in dirtyPlayers do
		dirtyPlayers[player] = nil
		local data = services.DataService.get(player)
		if data and player.Parent then
			stateUpdatedEvent:FireClient(player, buildSnapshot(player, data))
		end
	end
end

function StateService.init(registry)
	services = registry
	stateUpdatedEvent = Remotes.getEvent("StateUpdated")
	notifyEvent = Remotes.getEvent("Notify")
end

function StateService.start()
	local elapsed = 0
	RunService.Heartbeat:Connect(function(deltaTime)
		elapsed += deltaTime
		if elapsed >= FLUSH_INTERVAL_SECONDS then
			elapsed = 0
			flush()
		end
	end)
end

function StateService.registerProvider(key: string, provider: (Player) -> any)
	assert(providers[key] == nil, `State provider already registered: {key}`)
	providers[key] = provider
end

function StateService.markDirty(player: Player)
	dirtyPlayers[player] = true
end

function StateService.notify(player: Player, message: string, kind: NotificationKind?)
	notifyEvent:FireClient(player, message, kind or "info")
end

function StateService.loadPlayer(player: Player)
	StateService.markDirty(player)
end

function StateService.unloadPlayer(player: Player)
	dirtyPlayers[player] = nil
end

return StateService
