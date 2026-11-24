--[[
	Loads, holds and saves player data.

	NOTE: This is a deliberately small DataStore layer (retrying GetAsync/UpdateAsync,
	autosave, BindToClose). There is no trading, so cross-server duplication risk is low;
	if trading is added, switch to ProfileStore for session locking.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Economy = require(Shared.Config.Economy)

local STORE_NAME = "HatchAPet_PlayerData_v1"
local KEY_PREFIX = "Player_"
local MAX_ATTEMPTS = 4
local AUTOSAVE_INTERVAL_SECONDS = 60
local SCHEMA_VERSION = 1

local DataService = {}

local store: DataStore? = nil
local profiles: { [Player]: any } = {}
-- Players whose data must never be written back (Studio without API access).
local readOnlyPlayers: { [Player]: boolean } = {}

local function createDefaultData()
	return {
		schemaVersion = SCHEMA_VERSION,
		money = Economy.STARTING_MONEY,
		totalEarned = 0,
		penPending = 0,
		penCapacity = Economy.PEN_START_CAPACITY,
		incubatorCount = Economy.INCUBATOR_START_COUNT,
		unlockedIncubators = {}, -- ["N"] = true; filled on load (see ensureStarterIncubators)
		tutorialCompleted = false,
		luckLevel = 0,
		pets = {}, -- [uid] = PetRecord
		dnaInventory = {}, -- array of { uid, petId }
		heldDna = false, -- false or { uid, petId } (false because DataStores drop nil keys)
		incubators = {}, -- ["1".."7"] = { petId, startedAt, readyAt }
		discovered = {}, -- [petId] = { [modifierId] = true, Base = true }
		lastOnlineAt = 0,
		daily = { streak = 0, lastClaimAt = 0 },
		redeemedCodes = {},
		quests = { day = 0, entries = {} },
		stats = { Spins = 0, Hatches = 0, DnaBought = 0, RareHatches = 0, MoneyCollected = 0, Fusions = 0 },
		-- Fusion Machine: `active` is false or { parents, result, cost, startedAt, readyAt }.
		-- The parents live here (not in pets) while fusing, so nothing is lost on leave.
		fusion = { active = false, bestTier = 0 },
		processedReceipts = {},
		purchasedOnce = {}, -- [productKey] = true for one-time products (Starter Pack)
		lastShopGiftAt = 0,
	}
end

-- Fills keys added to the template after a player's data was first saved.
local function reconcile(data, template)
	for key, defaultValue in template do
		if data[key] == nil then
			data[key] = if type(defaultValue) == "table" then table.clone(defaultValue) else defaultValue
		elseif type(defaultValue) == "table" and type(data[key]) == "table" and next(defaultValue) ~= nil then
			reconcile(data[key], defaultValue)
		end
	end
end

--[[
	Incubators used to unlock in order, tracked only by incubatorCount. Players with
	such data keep incubators 1..incubatorCount; new players own incubator 1.
]]
local function ensureStarterIncubators(data)
	if next(data.unlockedIncubators) ~= nil then
		return
	end
	for number = 1, math.max(Economy.INCUBATOR_START_COUNT, data.incubatorCount) do
		data.unlockedIncubators[tostring(number)] = true
	end
end

local function getKey(player: Player): string
	return KEY_PREFIX .. player.UserId
end

local function retry<T>(operationName: string, operation: () -> T): (boolean, T?)
	local lastError
	-- Unpublished Studio places fail every call; don't make the tester wait 10 seconds.
	local attempts = if RunService:IsStudio() then 1 else MAX_ATTEMPTS
	for attempt = 1, attempts do
		local isOk, result = pcall(operation)
		if isOk then
			return true, result
		end
		lastError = result
		if attempt < attempts then
			task.wait(attempt)
		end
	end
	warn(`[DataService] {operationName} failed after {attempts} attempts: {lastError}`)
	return false, nil
end

function DataService.init()
	local isOk, result = pcall(DataStoreService.GetDataStore, DataStoreService, STORE_NAME)
	if isOk then
		store = result
	else
		warn(`[DataService] DataStores unavailable ({result}); progress will not be saved.`)
	end
end

function DataService.start()
	task.spawn(function()
		while true do
			task.wait(AUTOSAVE_INTERVAL_SECONDS)
			for player in profiles do
				task.spawn(DataService.save, player)
			end
		end
	end)

	game:BindToClose(function()
		local pending = 0
		for player in profiles do
			pending += 1
			task.spawn(function()
				DataService.save(player)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

--[[
	Loads data for a joining player. Returns nil (and kicks) if loading failed,
	so we never overwrite real progress with a blank profile.
]]
function DataService.load(player: Player): any?
	local data
	if store then
		local isOk, stored = retry("GetAsync", function()
			return (store :: DataStore):GetAsync(getKey(player))
		end)
		if isOk then
			data = stored or createDefaultData()
		elseif RunService:IsStudio() then
			warn("[DataService] Studio without DataStore access: using temporary data.")
			data = createDefaultData()
			readOnlyPlayers[player] = true
		else
			player:Kick("Could not load your data. Please rejoin in a moment!")
			return nil
		end
	else
		data = createDefaultData()
		readOnlyPlayers[player] = true
	end

	reconcile(data, createDefaultData())
	ensureStarterIncubators(data)
	if not player.Parent then
		return nil
	end
	profiles[player] = data
	return data
end

function DataService.get(player: Player): any?
	return profiles[player]
end

function DataService.save(player: Player)
	local data = profiles[player]
	if not data or not store or readOnlyPlayers[player] then
		return
	end
	data.lastOnlineAt = os.time()
	retry("UpdateAsync", function()
		return (store :: DataStore):UpdateAsync(getKey(player), function()
			return data
		end)
	end)
end

function DataService.unloadPlayer(player: Player)
	DataService.save(player)
	profiles[player] = nil
	readOnlyPlayers[player] = nil
end

-- Admin tool: replaces the player's data with a brand-new profile and saves it.
-- Callers should kick the player afterwards so every service reloads cleanly.
function DataService.reset(player: Player)
	if not profiles[player] then
		return
	end
	local data = createDefaultData()
	ensureStarterIncubators(data)
	profiles[player] = data
	DataService.save(player)
end

function DataService.isStoreAvailable(): boolean
	return store ~= nil
end

-- Admin tool: reads the saved data of any account (nil when none, error on failure).
function DataService.readOffline(userId: number): (boolean, any?)
	if not store then
		return false, "DataStores are not available here"
	end
	local isOk, result = pcall(function()
		return (store :: DataStore):GetAsync(KEY_PREFIX .. userId)
	end)
	return isOk, result
end

--[[
	Admin tool: edits the saved data of an account that is not in this server.
	`transform(data)` changes the table in place. If the player is online in another
	server, that server's next autosave overwrites this edit.
]]
function DataService.updateOffline(userId: number, transform: (any) -> ()): (boolean, string?)
	if not store then
		return false, "DataStores are not available here"
	end
	local isOk, failure = pcall(function()
		(store :: DataStore):UpdateAsync(KEY_PREFIX .. userId, function(stored)
			local data = stored or createDefaultData()
			reconcile(data, createDefaultData())
			transform(data)
			return data
		end)
	end)
	return isOk, if isOk then nil else tostring(failure)
end

-- A fresh profile, for offline wipes.
function DataService.createDefaultData(): any
	local data = createDefaultData()
	ensureStarterIncubators(data)
	return data
end

function DataService.getAllLoaded(): { [Player]: any }
	return profiles
end

function DataService.isLoaded(player: Player): boolean
	return profiles[player] ~= nil and player.Parent == Players
end

return DataService
