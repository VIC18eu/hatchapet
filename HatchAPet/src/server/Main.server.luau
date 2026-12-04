--[[
	Server entry point.

	Services are plain modules with optional hooks:
	  init(services)  - wire remotes / references (no yielding)
	  start()         - begin loops and connections
	  loadPlayer(p)   - called in SERVICE_ORDER once the player's data is loaded
	  unloadPlayer(p) - called in reverse order when the player leaves
]]

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local PetModelLibrary = require(Shared.PetFactory.PetModelLibrary)
local Remotes = require(Shared.Remotes)
local Worlds = require(Shared.Config.Worlds)

-- Order matters: later services rely on earlier ones being loaded for the player
-- (e.g. PenService needs the plot from PlotService).
local MAIN_WORLD_SERVICES = {
	"DataService",
	"StateService",
	"MonetizationService",
	"EventService",
	-- +income while a friend is in the same server (zoo only: the plaza has no pens).
	"FriendService",
	"PlotService",
	"EconomyService",
	"CrystalService",
	"PenService",
	"IncubatorService",
	-- Mutation potions: bought at the hub's Potion Stall, used on incubating DNA.
	"PotionService",
	"DnaService",
	"FusionService",
	-- Pet abilities and weather mutation powers in the pen.
	"TraitService",
	-- Meteor Shower event: meteors in the hub anyone can mine.
	"MeteorService",
	"SellService",
	-- Player trades also work in the zoo (booths stay in the Trade Plaza).
	"TradeService",
	"RewardService",
	"QuestService",
	"LeaderboardService",
	"PlazaDirectoryService",
	"TravelService",
	"AdminService",
}

-- The Trade Plaza has no plots, pens or incubators: only what trading needs.
local TRADE_WORLD_SERVICES = {
	"DataService",
	"StateService",
	"MonetizationService",
	"EventService",
	"EconomyService",
	"CrystalService",
	"TradeWorldService",
	"TradeService",
	"BoothService",
	"PlazaDirectoryService",
	"TravelService",
	"AdminService",
}

local SERVICE_ORDER = if Worlds.isTradeWorld() then TRADE_WORLD_SERVICES else MAIN_WORLD_SERVICES

local services = {}
local loadedPlayers: { [Player]: boolean } = {}

local function callHook(serviceName: string, hookName: string, ...: any)
	local service = services[serviceName]
	local hook = service[hookName]
	if not hook then
		return
	end
	local isOk, failure = pcall(hook, ...)
	if not isOk then
		warn(`[Main] {serviceName}.{hookName} failed: {failure}`)
	end
end

local function onPlayerAdded(player: Player)
	local data = services.DataService.load(player)
	if not data or not player.Parent then
		return
	end
	for _, serviceName in SERVICE_ORDER do
		if serviceName ~= "DataService" then
			callHook(serviceName, "loadPlayer", player)
		end
		if not player.Parent then
			return
		end
	end
	loadedPlayers[player] = true
	-- Some load hooks yield (game pass checks), so send one final complete snapshot.
	services.StateService.markDirty(player)
end

local function onPlayerRemoving(player: Player)
	if not services.DataService.get(player) then
		return
	end
	for index = #SERVICE_ORDER, 1, -1 do
		local serviceName = SERVICE_ORDER[index]
		if serviceName ~= "DataService" then
			callHook(serviceName, "unloadPlayer", player)
		end
	end
	loadedPlayers[player] = nil
	services.DataService.unloadPlayer(player)
end

-- The pet models edited in Studio (Workspace.PetGallery) move into ReplicatedStorage
-- before anything builds a pet.
PetModelLibrary.publishGallery()
Remotes.createAll()

local servicesFolder = script.Parent.Services
for _, serviceName in SERVICE_ORDER do
	services[serviceName] = require(servicesFolder:WaitForChild(serviceName))
end
for _, serviceName in SERVICE_ORDER do
	local init = services[serviceName].init
	if init then
		init(services)
	end
end
for _, serviceName in SERVICE_ORDER do
	local start = services[serviceName].start
	if start then
		task.spawn(start)
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, player in Players:GetPlayers() do
	task.spawn(onPlayerAdded, player)
end
