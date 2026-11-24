--[[
	Directory of live Trade Plaza servers, kept in MemoryStore so zoo servers can send
	travellers to a busy plaza with players of a similar income (see PlazaMatchmaking).

	Trade Plaza servers publish their entry (player count, capacity, median income level)
	every few seconds and shortly after someone joins or leaves. Entries expire on their
	own when a server dies without removing them. Zoo servers read the directory when a
	player travels to the plaza (TravelService).

	Nothing is published or read in Studio (teleports don't work there anyway).
]]

local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Trade = require(Shared.Config.Trade)
local Worlds = require(Shared.Config.Worlds)
local PlazaMatchmaking = require(script.Parent.Parent.Trade.PlazaMatchmaking)

local DIRECTORY_NAME = "TradePlazaServers"
-- GetRangeAsync returns at most 200 items per call.
local MAX_DIRECTORY_ENTRIES = 200
-- Joins/leaves arriving together are published once, after this delay.
local PUBLISH_DEBOUNCE_SECONDS = 2

local PlazaDirectoryService = {}

local services
local directory: MemoryStoreSortedMap
local isPublishQueued = false
local isClosing = false

local function isEnabled(): boolean
	return not RunService:IsStudio() and Worlds.getPlaceId("Trade") ~= 0
end

local function getIncomeLevel(player: Player): number
	return PlazaMatchmaking.getIncomeLevel(services.EconomyService.getIncomePerSecond(player))
end

-- Entries are only written by our own servers, but MemoryStore data is still untrusted input.
local function readEntry(value: any): PlazaMatchmaking.ServerEntry?
	if type(value) ~= "table" then
		return nil
	end
	if type(value.jobId) ~= "string" or value.jobId == "" then
		return nil
	end
	for _, field in { "players", "capacity", "incomeLevel" } do
		if type(value[field]) ~= "number" or value[field] ~= value[field] then
			return nil
		end
	end
	return {
		jobId = value.jobId,
		players = value.players,
		capacity = value.capacity,
		incomeLevel = value.incomeLevel,
	}
end

local function buildOwnEntry(): PlazaMatchmaking.ServerEntry
	local incomeLevels = {}
	for player in services.DataService.getAllLoaded() do
		table.insert(incomeLevels, getIncomeLevel(player))
	end
	return {
		jobId = game.JobId,
		players = #Players:GetPlayers(),
		capacity = Players.MaxPlayers,
		incomeLevel = PlazaMatchmaking.getMedian(incomeLevels),
	}
end

local function publishOwnEntry()
	if isClosing then
		return
	end
	local entry = buildOwnEntry()
	local isOk, failure = pcall(function()
		directory:SetAsync(game.JobId, entry, Trade.PLAZA_DIRECTORY_ENTRY_TTL_SECONDS)
	end)
	if not isOk then
		warn(`[PlazaDirectoryService] Publishing this server failed: {failure}`)
	end
end

local function queuePublish()
	if isPublishQueued or not isEnabled() or not Worlds.isTradeWorld() then
		return
	end
	isPublishQueued = true
	task.delay(PUBLISH_DEBOUNCE_SECONDS, function()
		isPublishQueued = false
		publishOwnEntry()
	end)
end

local function removeOwnEntry()
	isClosing = true
	pcall(function()
		directory:RemoveAsync(game.JobId)
	end)
end

function PlazaDirectoryService.init(registry)
	services = registry
	directory = MemoryStoreService:GetSortedMap(DIRECTORY_NAME)
end

function PlazaDirectoryService.start()
	if not isEnabled() or not Worlds.isTradeWorld() then
		return
	end
	game:BindToClose(removeOwnEntry)
	while not isClosing do
		publishOwnEntry()
		task.wait(Trade.PLAZA_DIRECTORY_PUBLISH_SECONDS)
	end
end

function PlazaDirectoryService.loadPlayer(_player: Player)
	queuePublish()
end

function PlazaDirectoryService.unloadPlayer(_player: Player)
	queuePublish()
end

--[[
	JobId of the Trade Plaza server `player` should join, or nil to let Roblox choose
	(directory empty or unreachable, no server with room, Studio). Yields.
]]
function PlazaDirectoryService.findTradeServerFor(player: Player): string?
	if not isEnabled() or Worlds.isTradeWorld() then
		return nil
	end
	local isOk, items = pcall(function()
		return directory:GetRangeAsync(Enum.SortDirection.Ascending, MAX_DIRECTORY_ENTRIES)
	end)
	if not isOk then
		warn(`[PlazaDirectoryService] Reading the plaza directory failed: {items}`)
		return nil
	end
	local entries = {}
	for _, item in items do
		local entry = readEntry(item.value)
		if entry then
			table.insert(entries, entry)
		end
	end
	local bestEntry = PlazaMatchmaking.pickServer(entries, getIncomeLevel(player))
	return if bestEntry then bestEntry.jobId else nil
end

return PlazaDirectoryService
