--[[
	Daily quests: three random quests per UTC day, progress driven by gameplay signals.
	data.quests = { day = <utc day number>, entries = { { id, progress, target, isClaimed } } }
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local PetMath = require(Shared.PetMath)
local Remotes = require(Shared.Remotes)
local Rewards = require(Shared.Config.Rewards)

local SECONDS_PER_DAY = 86400
local DAY_CHECK_INTERVAL_SECONDS = 60

local QuestService = {}

local services
local random = Random.new()
local questsById: { [string]: Rewards.QuestDefinition } = {}
for _, quest in Rewards.QUEST_POOL do
	questsById[quest.id] = quest
end

local function getUtcDay(): number
	return os.time() // SECONDS_PER_DAY
end

local function getQuestTarget(player: Player, quest: Rewards.QuestDefinition): number
	if quest.target then
		return quest.target
	end
	local income = services.EconomyService.getIncomePerSecond(player)
	return math.floor(math.max(quest.targetMinimum or 1, income * (quest.targetIncomeMinutes or 1) * 60))
end

local function assignQuests(player: Player, data)
	local pool = table.clone(Rewards.QUEST_POOL)
	local entries = {}
	local usedStats = {}
	while #entries < Rewards.QUESTS_PER_DAY and #pool > 0 do
		local quest = table.remove(pool, random:NextInteger(1, #pool))
		-- One quest per stat keeps the daily set varied.
		if not usedStats[quest.stat] then
			usedStats[quest.stat] = true
			table.insert(entries, {
				id = quest.id,
				progress = 0,
				target = getQuestTarget(player, quest),
				isClaimed = false,
			})
		end
	end
	data.quests = { day = getUtcDay(), entries = entries }
end

local function ensureCurrentQuests(player: Player)
	local data = services.DataService.get(player)
	if data and data.quests.day ~= getUtcDay() then
		assignQuests(player, data)
		services.StateService.markDirty(player)
	end
end

local function addProgress(player: Player, stat: string, amount: number)
	local data = services.DataService.get(player)
	if not data then
		return
	end
	local hasChanged = false
	for _, entry in data.quests.entries do
		local quest = questsById[entry.id]
		if quest and quest.stat == stat and not entry.isClaimed and entry.progress < entry.target then
			entry.progress = math.min(entry.target, entry.progress + amount)
			hasChanged = true
			if entry.progress >= entry.target then
				services.StateService.notify(player, `Quest complete: {quest.description}!`, "success")
			end
		end
	end
	if hasChanged then
		services.StateService.markDirty(player)
	end
end

local function onClaimQuest(player: Player, entryIndex: unknown): (boolean, string?)
	local data = services.DataService.get(player)
	local entry = data and type(entryIndex) == "number" and data.quests.entries[entryIndex]
	if not entry then
		return false
	end
	local quest = questsById[entry.id]
	if entry.isClaimed or entry.progress < entry.target or not quest then
		return false, "Not complete yet"
	end
	entry.isClaimed = true
	local description = services.RewardService.grant(player, quest.reward, "quest")
	services.StateService.markDirty(player)
	services.StateService.notify(player, `Quest reward: {description}!`, "success")
	return true
end

function QuestService.init(registry)
	services = registry
	Remotes.getFunction("ClaimQuest").OnServerInvoke = onClaimQuest
end

function QuestService.start()
	services.DnaService.spun:connect(function(player)
		addProgress(player, "Spins", 1)
	end)
	services.DnaService.dnaBought:connect(function(player)
		addProgress(player, "DnaBought", 1)
	end)
	services.IncubatorService.hatched:connect(function(player, pet)
		addProgress(player, "Hatches", 1)
		if PetMath.getRarityOf(pet.petId).order >= 3 then
			addProgress(player, "RareHatches", 1)
		end
	end)
	services.EconomyService.moneyCollected:connect(function(player, amount)
		addProgress(player, "MoneyCollected", amount)
	end)

	task.spawn(function()
		while true do
			task.wait(DAY_CHECK_INTERVAL_SECONDS)
			for player in services.DataService.getAllLoaded() do
				ensureCurrentQuests(player)
			end
		end
	end)
end

function QuestService.loadPlayer(player: Player)
	ensureCurrentQuests(player)
end

-- Admin tool: replaces today's quests with a fresh set.
function QuestService.reroll(player: Player)
	local data = services.DataService.get(player)
	if data then
		assignQuests(player, data)
		services.StateService.markDirty(player)
	end
end

return QuestService
