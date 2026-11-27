--[[
	Quests: daily quests, weekly quests (each with a bonus chest once all are claimed)
	and permanent achievements with tiers. Most of the free crystals come from here.

	Progress is measured, not counted: a quest stores the value of its stat when it was
	given (`baseline`), and progress = stat now - baseline. Any stat in data.stats (or a
	derived value, see DERIVED_STATS) can drive a quest or achievement with no extra
	wiring in other services.

	data.quests       = { day,  entries = { QuestEntry }, bonusClaimed }
	data.weeklyQuests = { week, entries = { QuestEntry }, bonusClaimed }
	QuestEntry        = { id, baseline, target, isClaimed, isNotified }
	data.achievements = { [achievementId] = tiers claimed }
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Rewards = require(Shared.Config.Rewards)

local RemoteGuard = require(script.Parent.Parent.Network.RemoteGuard)
local Validate = require(script.Parent.Parent.Network.Validate)

local SECONDS_PER_DAY = 86400
local TICK_SECONDS = 5
-- Progress-only changes (no quest completed) resend the state at most this often.
local PROGRESS_REFRESH_SECONDS = 15

type Period = "Daily" | "Weekly"

local QuestService = {}

local services
local random = Random.new()
local lastProgressSignature: { [Player]: string } = {}
local lastRefreshAt: { [Player]: number } = {}

local dailyById: { [string]: Rewards.QuestDefinition } = {}
for _, quest in Rewards.QUEST_POOL do
	dailyById[quest.id] = quest
end
local weeklyById: { [string]: Rewards.QuestDefinition } = {}
for _, quest in Rewards.WEEKLY_POOL do
	weeklyById[quest.id] = quest
end
local achievementsById: { [string]: Rewards.AchievementDefinition } = {}
for _, achievement in Rewards.ACHIEVEMENTS do
	achievementsById[achievement.id] = achievement
end

-- Values that are not plain counters in data.stats.
local DERIVED_STATS: { [string]: (data: any) -> number } = {
	SpeciesDiscovered = function(data)
		local count = 0
		for _ in data.discovered do
			count += 1
		end
		return count
	end,
	TotalEarned = function(data)
		return data.totalEarned
	end,
	BestFusionTier = function(data)
		return data.fusion.bestTier
	end,
}

local function getStat(data, stat: string): number
	local derived = DERIVED_STATS[stat]
	if derived then
		return derived(data)
	end
	return data.stats[stat] or 0
end

local function getUtcDay(): number
	return os.time() // SECONDS_PER_DAY
end

local function getUtcWeek(): number
	return (os.time() + Rewards.WEEK_OFFSET_SECONDS) // Rewards.WEEK_SECONDS
end

local function getPeriodData(data, period: Period)
	return if period == "Daily" then data.quests else data.weeklyQuests
end

local function getDefinitions(period: Period): { [string]: Rewards.QuestDefinition }
	return if period == "Daily" then dailyById else weeklyById
end

local function getProgress(data, entry): number
	return math.clamp(getStat(data, entry.stat or "") - entry.baseline, 0, entry.target)
end

-- Assignment --------------------------------------------------------------------------------

local function meetsRequirement(data, quest: Rewards.QuestDefinition): boolean
	if quest.requires == "fusion" then
		return data.stats.Fusions > 0
	elseif quest.requires == "trade" then
		return data.stats.Trades > 0
	end
	return true
end

local function getQuestTarget(player: Player, quest: Rewards.QuestDefinition): number
	if quest.target then
		return quest.target
	end
	local income = services.EconomyService.getIncomePerSecond(player)
	return math.floor(math.max(quest.targetMinimum or 1, income * (quest.targetIncomeMinutes or 1) * 60))
end

local function pickQuests(player: Player, data, pool: { Rewards.QuestDefinition }, count: number)
	local candidates = {}
	for _, quest in pool do
		if meetsRequirement(data, quest) then
			table.insert(candidates, quest)
		end
	end
	local entries = {}
	local usedStats = {}
	while #entries < count and #candidates > 0 do
		local quest = table.remove(candidates, random:NextInteger(1, #candidates))
		-- One quest per stat keeps the set varied.
		if not usedStats[quest.stat] then
			usedStats[quest.stat] = true
			table.insert(entries, {
				id = quest.id,
				stat = quest.stat,
				baseline = getStat(data, quest.stat),
				target = getQuestTarget(player, quest),
				isClaimed = false,
				isNotified = false,
			})
		end
	end
	return entries
end

local function assignDaily(player: Player, data)
	data.quests = {
		day = getUtcDay(),
		entries = pickQuests(player, data, Rewards.QUEST_POOL, Rewards.QUESTS_PER_DAY),
		bonusClaimed = false,
	}
end

local function assignWeekly(player: Player, data)
	data.weeklyQuests = {
		week = getUtcWeek(),
		entries = pickQuests(player, data, Rewards.WEEKLY_POOL, Rewards.WEEKLY_QUESTS_COUNT),
		bonusClaimed = false,
	}
end

-- Entries saved before quests measured stats counted `progress` themselves. Returns
-- false when a saved quest no longer exists (the set is then replaced).
local function migrateEntries(data, periodData, definitions): boolean
	for _, entry in periodData.entries do
		local quest = definitions[entry.id]
		if not quest then
			return false
		elseif entry.baseline == nil then
			entry.stat = quest.stat
			entry.baseline = getStat(data, quest.stat) - (tonumber(entry.progress) or 0)
			entry.progress = nil
			entry.isNotified = entry.isClaimed
		else
			entry.stat = quest.stat
		end
	end
	return true
end

-- Returns true when new quests were given.
local function ensureCurrentQuests(player: Player, data): boolean
	local hasChanged = false
	if data.quests.day ~= getUtcDay() then
		assignDaily(player, data)
		hasChanged = true
	end
	if data.weeklyQuests.week ~= getUtcWeek() then
		assignWeekly(player, data)
		hasChanged = true
	end
	return hasChanged
end

-- Progress & notifications -------------------------------------------------------------------

local function notifyCompletions(player: Player, data, period: Period): boolean
	local hasCompleted = false
	local definitions = getDefinitions(period)
	for _, entry in getPeriodData(data, period).entries do
		if not entry.isNotified and getProgress(data, entry) >= entry.target then
			entry.isNotified = true
			hasCompleted = true
			local quest = definitions[entry.id]
			services.StateService.notify(player, `{period} quest complete: {quest and quest.description or entry.id}!`, "success")
		end
	end
	return hasCompleted
end

local function getProgressSignature(data): string
	local parts = {}
	for _, period in { "Daily", "Weekly" } do
		for _, entry in getPeriodData(data, period :: Period).entries do
			table.insert(parts, tostring(getProgress(data, entry)))
		end
	end
	return table.concat(parts, ",")
end

local function tickPlayer(player: Player, data)
	data.stats.PlaySeconds += TICK_SECONDS
	local hasChanged = ensureCurrentQuests(player, data)
	hasChanged = notifyCompletions(player, data, "Daily") or hasChanged
	hasChanged = notifyCompletions(player, data, "Weekly") or hasChanged

	local signature = getProgressSignature(data)
	local now = os.clock()
	local isProgressStale = signature ~= lastProgressSignature[player]
		and now - (lastRefreshAt[player] or 0) >= PROGRESS_REFRESH_SECONDS
	if hasChanged or isProgressStale then
		lastProgressSignature[player] = signature
		lastRefreshAt[player] = now
		services.StateService.markDirty(player)
	end
end

-- Claims ---------------------------------------------------------------------------------------

local function onClaimQuest(player: Player, entryIndex: unknown, periodName: unknown): (boolean, string?)
	local data = services.DataService.get(player)
	local period: Period = if periodName == "Weekly" then "Weekly" else "Daily"
	local entries = data and getPeriodData(data, period).entries
	local entry = if entries and Validate.isWholeNumber(entryIndex, 1, #entries) then entries[entryIndex :: number] else nil
	if not entry then
		return false
	end
	local quest = getDefinitions(period)[entry.id]
	if entry.isClaimed or not quest or getProgress(data, entry) < entry.target then
		return false, "Not complete yet"
	end
	entry.isClaimed = true
	entry.isNotified = true
	local description = services.RewardService.grant(player, quest.reward, "quest")
	services.StateService.markDirty(player)
	return true, `Quest reward: {description}!`
end

local function areAllClaimed(periodData): boolean
	if #periodData.entries == 0 then
		return false
	end
	for _, entry in periodData.entries do
		if not entry.isClaimed then
			return false
		end
	end
	return true
end

local function onClaimBonus(player: Player, periodName: unknown): (boolean, string?)
	local data = services.DataService.get(player)
	if not data then
		return false
	end
	local period: Period = if periodName == "Weekly" then "Weekly" else "Daily"
	local periodData = getPeriodData(data, period)
	if periodData.bonusClaimed then
		return false, "Already claimed"
	end
	if not areAllClaimed(periodData) then
		return false, "Claim every quest first!"
	end
	periodData.bonusClaimed = true
	local reward = if period == "Daily" then Rewards.DAILY_BONUS else Rewards.WEEKLY_BONUS
	local description = services.RewardService.grant(player, reward, "questBonus")
	services.StateService.markDirty(player)
	return true, `{period} chest: {description}!`
end

local function onClaimAchievement(player: Player, achievementId: unknown): (boolean, string?)
	local data = services.DataService.get(player)
	local achievement = if data and type(achievementId) == "string" then achievementsById[achievementId] else nil
	if not achievement then
		return false
	end
	local claimedTiers = data.achievements[achievement.id] or 0
	local tier = achievement.tiers[claimedTiers + 1]
	if not tier then
		return false, "Already maxed!"
	end
	if getStat(data, achievement.stat) < tier.target then
		return false, "Not reached yet"
	end
	data.achievements[achievement.id] = claimedTiers + 1
	services.CrystalService.add(player, tier.crystals, "achievement")
	services.StateService.markDirty(player)
	return true, `{achievement.icon} {achievement.title}: +💎 {tier.crystals}!`
end

-- State ------------------------------------------------------------------------------------------

local function buildPeriodState(data, periodData, nextResetAt: number)
	local entries = {}
	for _, entry in periodData.entries do
		table.insert(entries, {
			id = entry.id,
			progress = getProgress(data, entry),
			target = entry.target,
			isClaimed = entry.isClaimed,
		})
	end
	return {
		entries = entries,
		bonusClaimed = periodData.bonusClaimed,
		canClaimBonus = not periodData.bonusClaimed and areAllClaimed(periodData),
		resetsAt = nextResetAt,
	}
end

local function buildClientState(player: Player)
	local data = services.DataService.get(player)
	local achievements = {}
	for _, achievement in Rewards.ACHIEVEMENTS do
		achievements[achievement.id] = {
			claimedTiers = data.achievements[achievement.id] or 0,
			value = getStat(data, achievement.stat),
		}
	end
	local daily = buildPeriodState(data, data.quests, (getUtcDay() + 1) * SECONDS_PER_DAY)
	local weekly = buildPeriodState(data, data.weeklyQuests, (getUtcWeek() + 1) * Rewards.WEEK_SECONDS - Rewards.WEEK_OFFSET_SECONDS)
	return {
		-- `entries` stays at the top level for older readers (HUD badge).
		entries = daily.entries,
		daily = daily,
		weekly = weekly,
		achievements = achievements,
	}
end

-- Lifecycle --------------------------------------------------------------------------------------

function QuestService.init(registry)
	services = registry
	RemoteGuard.onInvoke("ClaimQuest", onClaimQuest)
	RemoteGuard.onInvoke("ClaimQuestBonus", onClaimBonus)
	RemoteGuard.onInvoke("ClaimAchievement", onClaimAchievement)
	services.StateService.registerProvider("quests", buildClientState)
end

function QuestService.start()
	task.spawn(function()
		while true do
			task.wait(TICK_SECONDS)
			for player, data in services.DataService.getAllLoaded() do
				tickPlayer(player, data)
			end
		end
	end)
end

function QuestService.loadPlayer(player: Player)
	local data = services.DataService.get(player)
	if not migrateEntries(data, data.quests, dailyById) then
		assignDaily(player, data)
	end
	if not migrateEntries(data, data.weeklyQuests, weeklyById) then
		assignWeekly(player, data)
	end
	ensureCurrentQuests(player, data)
	lastProgressSignature[player] = getProgressSignature(data)
	services.StateService.markDirty(player)
end

function QuestService.unloadPlayer(player: Player)
	lastProgressSignature[player] = nil
	lastRefreshAt[player] = nil
end

-- Admin tool: replaces today's and this week's quests with fresh sets.
function QuestService.reroll(player: Player)
	local data = services.DataService.get(player)
	if data then
		assignDaily(player, data)
		assignWeekly(player, data)
		services.StateService.markDirty(player)
	end
end

return QuestService
