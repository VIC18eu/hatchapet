--[[
	Loads, holds and saves player data, with session locking.

	Players move between two places (the zoo and the Trade Plaza), so the same data can
	be wanted by two servers at once. To make duplication impossible, each saved profile
	carries a session lock { jobId, placeId, updatedAt }:
	  - load takes the lock in one UpdateAsync; if another live server holds it, it waits
	    (retrying) until that server saves and releases it, or kicks after a timeout;
	  - every save checks the lock is still ours (a server that lost it never overwrites);
	  - leaving / shutting down saves and releases the lock in the same write;
	  - a lock not refreshed for SESSION_LOCK_TIMEOUT_SECONDS belongs to a dead server
	    and can be taken over.

	Progress resets: raising PROGRESS_RESET_VERSION wipes every profile's progress the next
	time it is loaded or edited (used after economy / rarity reworks). Purchases survive:
	game passes are read from Roblox, and KEPT_ON_RESET keeps the receipts and the
	Crystal Mine plus a few preferences.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Crystals = require(Shared.Config.Crystals)
local Economy = require(Shared.Config.Economy)
local Spin = require(Shared.Config.Spin)
local TradeConfig = require(Shared.Config.Trade)

local STORE_NAME = "HatchAPet_PlayerData_v1"
local KEY_PREFIX = "Player_"
local MAX_ATTEMPTS = 4
local AUTOSAVE_INTERVAL_SECONDS = 60
local SCHEMA_VERSION = 1
-- 1: rarity ladder rework (10 tiers, new economy).
local PROGRESS_RESET_VERSION = 1
local KEPT_ON_RESET = { "processedReceipts", "crystalMine", "tutorialCompleted", "spinSettings" }
-- Autosaves refresh the lock every minute, so a lock older than this is abandoned.
local SESSION_LOCK_TIMEOUT_SECONDS = 180
local LOCK_RETRY_SECONDS = 3

local DataService = {}

local store: DataStore? = nil
local profiles: { [Player]: any } = {}
-- Players whose data must never be written back (Studio without API access).
local readOnlyPlayers: { [Player]: boolean } = {}
-- Final saves still running in this server, so a quick rejoin waits for them.
local pendingReleases: { [number]: boolean } = {}

local function createDefaultBoosts(): { [string]: number }
	local boosts = {}
	for _, item in Crystals.SHOP_ITEMS do
		if item.kind == "Boost" then
			boosts[item.key] = 0 -- unix time the boost ends at
		end
	end
	return boosts
end

local function createDefaultData()
	local fusionSlots = {}
	for index = 1, #Crystals.FUSION_SLOTS do
		fusionSlots[index] = false
	end
	return {
		schemaVersion = SCHEMA_VERSION,
		progressResetVersion = PROGRESS_RESET_VERSION,
		money = Economy.STARTING_MONEY,
		crystals = Crystals.STARTING_CRYSTALS, -- premium currency, never tradeable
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
		-- Quest entries: { id, baseline, target, isClaimed, isNotified } (see QuestService).
		quests = { day = 0, entries = {}, bonusClaimed = false },
		weeklyQuests = { week = 0, entries = {}, bonusClaimed = false },
		achievements = {}, -- [achievementId] = number of tiers claimed
		stats = {
			Spins = 0, Hatches = 0, DnaBought = 0, RareHatches = 0, EpicHatches = 0, ModifierHatches = 0,
			MoneyCollected = 0, Fusions = 0, Trades = 0, BoothSales = 0, IncubatorHelps = 0, PetsSold = 0,
			DnaSold = 0, PlaySeconds = 0, SpeedUps = 0, CrystalsEarned = 0, CrystalsSpent = 0,
			PotionsBought = 0, PotionsUsed = 0,
		},
		potions = {}, -- [Potions.getKey(modifierId, tier)] = count owned (Config/Potions)
		-- Fusion Machine: each slot is false or { parents, result, cost, startedAt, readyAt }.
		-- The parents live here (not in pets) while fusing, so nothing is lost on leave.
		-- Slots 1..unlockedSlots can be used (the rest are bought with crystals or Robux).
		fusion = { slots = fusionSlots, unlockedSlots = 1, bestTier = 0 },
		boosts = createDefaultBoosts(), -- [boostKey] = unix end time (crystal boosts)
		dailyDeal = { day = 0 }, -- UTC day the Deal of the Day was last bought
		crystalMine = { endsAt = 0, lastClaimDay = 0 },
		processedReceipts = {},
		-- [productKey] = true for one-time products (Starter Pack), and
		-- ["First:" .. packKey] = true once a crystal pack's first-purchase bonus is used.
		purchasedOnce = {},
		lastShopGiftAt = 0,
		-- Crystals pet abilities gave today (Config/Traits DAILY_CRYSTAL_CAP), by UTC day.
		traitRewards = { day = 0, crystals = 0 },
		spinSettings = Spin.createDefaultSettings(), -- skip protection + auto spin (Config.Spin)
		tradeHistory = {}, -- newest first, see TradeService
		session = false, -- session lock, see the header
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

--[[
	Replaces outdated progress with a fresh profile, in place, keeping KEPT_ON_RESET and
	the session lock. Must run before reconcile (which would stamp the current version).
]]
local function resetProgressIfOutdated(data): boolean
	local version = if type(data.progressResetVersion) == "number" then data.progressResetVersion else 0
	if version >= PROGRESS_RESET_VERSION then
		return false
	end
	local fresh = createDefaultData()
	for _, key in KEPT_ON_RESET do
		if data[key] ~= nil then
			fresh[key] = data[key]
		end
	end
	fresh.session = data.session
	table.clear(data)
	for key, value in fresh do
		data[key] = value
	end
	return true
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
				DataService.save(player, true)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

local function createSession()
	return { jobId = game.JobId, placeId = game.PlaceId, updatedAt = os.time() }
end

local function isLockedByOtherServer(session): boolean
	return type(session) == "table"
		and session.jobId ~= game.JobId
		and os.time() - (tonumber(session.updatedAt) or 0) < SESSION_LOCK_TIMEOUT_SECONDS
end

--[[
	One attempt to read the profile and take its lock.
	Returns (true, data) on success, (true, nil) when another server holds the lock,
	and (false) when the DataStore call failed.
]]
local function tryTakeLock(player: Player): (boolean, any?)
	local taken = nil
	local isOk = retry("UpdateAsync (load)", function()
		taken = nil
		return (store :: DataStore):UpdateAsync(getKey(player), function(stored)
			if stored and isLockedByOtherServer(stored.session) then
				taken = nil
				return nil -- leave it untouched; the other server still owns it
			end
			local data = stored or createDefaultData()
			data.session = createSession()
			taken = data
			return data
		end)
	end)
	return isOk, taken
end

--[[
	Loads data for a joining player, waiting for another server to release it if needed.
	Returns nil (and kicks) if loading failed, so we never overwrite real progress with
	a blank profile.
]]
function DataService.load(player: Player): any?
	while pendingReleases[player.UserId] and player.Parent do
		task.wait(0.2)
	end

	local data
	if store then
		local deadline = os.clock() + TradeConfig.DATA_LOCK_WAIT_SECONDS
		while true do
			local isOk, taken = tryTakeLock(player)
			if not isOk then
				if RunService:IsStudio() then
					warn("[DataService] Studio without DataStore access: using temporary data.")
					data = createDefaultData()
					readOnlyPlayers[player] = true
					break
				end
				player:Kick("Could not load your data. Please rejoin in a moment!")
				return nil
			end
			if taken then
				data = taken
				break
			end
			if os.clock() >= deadline or not player.Parent then
				player:Kick("Your pets are still being saved in another server. Please rejoin in a moment!")
				return nil
			end
			task.wait(LOCK_RETRY_SECONDS)
		end
	else
		data = createDefaultData()
		readOnlyPlayers[player] = true
	end

	if resetProgressIfOutdated(data) then
		print(`[DataService] Reset {player.Name}'s progress (reset version {PROGRESS_RESET_VERSION}).`)
	end
	reconcile(data, createDefaultData())
	ensureStarterIncubators(data)
	if not player.Parent then
		-- Left while loading: give the lock back so the next server can load at once.
		if store and not readOnlyPlayers[player] then
			profiles[player] = data
			DataService.save(player, true)
			profiles[player] = nil
		end
		readOnlyPlayers[player] = nil
		return nil
	end
	profiles[player] = data
	return data
end

function DataService.get(player: Player): any?
	return profiles[player]
end

--[[
	Saves the player's data. `shouldRelease` also gives up the session lock (leaving or
	shutting down). If another server took the lock, nothing is written and the player
	is kicked, because this server's copy is no longer the real one.
]]
function DataService.save(player: Player, shouldRelease: boolean?)
	local data = profiles[player]
	if not data or not store or readOnlyPlayers[player] then
		return
	end
	data.lastOnlineAt = os.time()
	local hasLostLock = false
	retry("UpdateAsync (save)", function()
		hasLostLock = false
		return (store :: DataStore):UpdateAsync(getKey(player), function(stored)
			if stored and isLockedByOtherServer(stored.session) then
				hasLostLock = true
				return nil
			end
			data.session = if shouldRelease then false else createSession()
			return data
		end)
	end)
	if hasLostLock then
		warn(`[DataService] {player.Name}'s data is locked by another server; not saving here.`)
		readOnlyPlayers[player] = true
		if player.Parent then
			player:Kick("Your data was opened in another server. Please rejoin!")
		end
	end
end

function DataService.unloadPlayer(player: Player)
	local userId = player.UserId
	pendingReleases[userId] = true
	DataService.save(player, true)
	pendingReleases[userId] = nil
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
	`transform(data)` changes the table in place. Refused while another server holds the
	player's session lock (they are online there), so the edit can never be lost.
]]
function DataService.updateOffline(userId: number, transform: (any) -> ()): (boolean, string?)
	if not store then
		return false, "DataStores are not available here"
	end
	local isPlayerOnline = false
	local isOk, failure = pcall(function()
		(store :: DataStore):UpdateAsync(KEY_PREFIX .. userId, function(stored)
			isPlayerOnline = false
			if stored and isLockedByOtherServer(stored.session) then
				isPlayerOnline = true
				return nil
			end
			local data = stored or createDefaultData()
			resetProgressIfOutdated(data)
			reconcile(data, createDefaultData())
			transform(data)
			return data
		end)
	end)
	if isOk and isPlayerOnline then
		return false, "That player is online in another server right now"
	end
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
