--[[
	Money: per-second pen income, the collect pad, offline earnings and spending.

	Fast-changing numbers are published as player attributes (cheap to replicate):
	  Money, PenPending, IncomePerSecond

	In the Trade Plaza there is no pen: nothing ticks and there is no collect pad. Time
	spent there counts as offline time once the player is back in their zoo.
]]

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Economy = require(Shared.Config.Economy)
local NumberFormat = require(Shared.Util.NumberFormat)
local PetMath = require(Shared.PetMath)
local Remotes = require(Shared.Remotes)
local Signal = require(Shared.Util.Signal)
local Worlds = require(Shared.Config.Worlds)

local TICK_SECONDS = 1
local COLLECT_DEBOUNCE_SECONDS = 1

local EconomyService = {
	-- (player, amount) fired whenever pen money is collected (manually or auto).
	moneyCollected = Signal.new(),
}

local services
local lastCollectAt: { [Player]: number } = {}

local function getPlayerMultiplier(player: Player): number
	return services.EventService.getIncomeMultiplier()
		* services.MonetizationService.getIncomeMultiplier(player)
		* services.CrystalService.getIncomeMultiplier(player)
		* (if services.FriendService then services.FriendService.getIncomeMultiplier(player) else 1)
end

local function getBasePenIncome(data): number
	local total = 0
	for _, pet in data.pets do
		if pet.isInPen then
			total += PetMath.getPetIncome(pet)
		end
	end
	return total
end

local function syncAttributes(player: Player, data, incomePerSecond: number)
	player:SetAttribute("Money", data.money)
	player:SetAttribute("PenPending", data.penPending)
	player:SetAttribute("IncomePerSecond", incomePerSecond)
	player:SetAttribute("TotalEarned", data.totalEarned)

	local leaderstats = player:FindFirstChild("leaderstats")
	if leaderstats then
		local moneyStat = leaderstats:FindFirstChild("Money") :: StringValue
		local incomeStat = leaderstats:FindFirstChild("Income") :: StringValue
		moneyStat.Value = NumberFormat.money(data.money)
		incomeStat.Value = NumberFormat.moneyPerSecond(incomePerSecond)
	end
end

local function createLeaderstats(player: Player)
	local leaderstats = Instance.new("Folder")
	leaderstats.Name = "leaderstats"
	for _, statName in { "Money", "Income" } do
		local value = Instance.new("StringValue")
		value.Name = statName
		value.Parent = leaderstats
	end
	leaderstats.Parent = player
end

local function updateCollectLabel(player: Player, data)
	local plot = services.PlotService and services.PlotService.getPlot(player)
	if plot then
		plot.collectLabel.Text = `💰 {NumberFormat.money(data.penPending)}`
	end
end

local function creditCollected(player: Player, data, amount: number)
	data.money += amount
	data.totalEarned += amount
	data.stats.MoneyCollected += amount
	EconomyService.moneyCollected:fire(player, amount)
end

local function tickPlayer(player: Player, data)
	local income = EconomyService.getIncomePerSecond(player)
	local earned = income * TICK_SECONDS
	if earned > 0 then
		if services.MonetizationService.hasAutoCollect(player) then
			creditCollected(player, data, earned)
		else
			data.penPending += earned
		end
	end
	syncAttributes(player, data, income)
	updateCollectLabel(player, data)
end

local function applyOfflineEarnings(player: Player, data)
	if data.lastOnlineAt <= 0 then
		return
	end
	local secondsAway = math.clamp(os.time() - data.lastOnlineAt, 0, Economy.OFFLINE_CAP_SECONDS)
	local baseIncome = getBasePenIncome(data)
	local passMultiplier = services.MonetizationService.getIncomeMultiplier(player)
	local earned = math.floor(baseIncome * passMultiplier * secondsAway * Economy.OFFLINE_INCOME_RATE)
	if earned <= 0 then
		return
	end
	data.penPending += earned
	Remotes.getEvent("OfflineEarnings"):FireClient(player, earned, secondsAway)
end

local function onCollectPadTouched(plot, hit: BasePart)
	local character = hit:FindFirstAncestorOfClass("Model")
	local player = character and Players:GetPlayerFromCharacter(character)
	if not player or services.PlotService.getOwner(plot) ~= player then
		return
	end
	local now = os.clock()
	if (lastCollectAt[player] or 0) + COLLECT_DEBOUNCE_SECONDS > now then
		return
	end
	lastCollectAt[player] = now
	EconomyService.collectPen(player)
end

function EconomyService.init(registry)
	services = registry
end

function EconomyService.start()
	if Worlds.isTradeWorld() then
		return
	end
	for _, plot in services.PlotService.getAllPlots() do
		plot.collectPad.Touched:Connect(function(hit)
			onCollectPadTouched(plot, hit)
		end)
	end

	task.spawn(function()
		while true do
			task.wait(TICK_SECONDS)
			for player, data in services.DataService.getAllLoaded() do
				tickPlayer(player, data)
			end
		end
	end)
end

function EconomyService.loadPlayer(player: Player)
	local data = services.DataService.get(player)
	createLeaderstats(player)
	if not Worlds.isTradeWorld() then
		applyOfflineEarnings(player, data)
	end
	syncAttributes(player, data, EconomyService.getIncomePerSecond(player))
end

function EconomyService.unloadPlayer(player: Player)
	lastCollectAt[player] = nil
end

function EconomyService.getIncomePerSecond(player: Player): number
	local data = services.DataService.get(player)
	if not data then
		return 0
	end
	return getBasePenIncome(data) * getPlayerMultiplier(player)
end

function EconomyService.collectPen(player: Player)
	local data = services.DataService.get(player)
	if not data or data.penPending < 1 then
		return
	end
	local amount = math.floor(data.penPending)
	data.penPending -= amount
	creditCollected(player, data, amount)
	syncAttributes(player, data, EconomyService.getIncomePerSecond(player))
	updateCollectLabel(player, data)
	Remotes.getEvent("MoneyCollected"):FireClient(player, amount)
end

function EconomyService.addMoney(player: Player, amount: number)
	local data = services.DataService.get(player)
	if not data or amount <= 0 then
		return
	end
	data.money += amount
	data.totalEarned += amount
	syncAttributes(player, data, EconomyService.getIncomePerSecond(player))
end

-- Money that changes hands (refunds, trades, booth sales): unlike addMoney it does not
-- count as earned, so it never inflates totalEarned or leaderboards.
function EconomyService.creditMoney(player: Player, amount: number)
	local data = services.DataService.get(player)
	if not data or amount <= 0 then
		return
	end
	data.money += amount
	syncAttributes(player, data, EconomyService.getIncomePerSecond(player))
end

-- Re-publishes money and income (e.g. after pets changed owner in a trade).
function EconomyService.refresh(player: Player)
	local data = services.DataService.get(player)
	if data then
		syncAttributes(player, data, EconomyService.getIncomePerSecond(player))
	end
end

-- Admin tool: sets the wallet to an exact amount (does not count as earned).
function EconomyService.setMoney(player: Player, amount: number)
	local data = services.DataService.get(player)
	if not data or amount < 0 then
		return
	end
	data.money = amount
	syncAttributes(player, data, EconomyService.getIncomePerSecond(player))
end

function EconomyService.trySpend(player: Player, amount: number): boolean
	local data = services.DataService.get(player)
	if not data or amount < 0 or data.money < amount then
		return false
	end
	data.money -= amount
	syncAttributes(player, data, EconomyService.getIncomePerSecond(player))
	return true
end

-- One pet's money per second with the player's multipliers (passes, boosts, events, friends).
function EconomyService.getPetIncomePerSecond(player: Player, pet): number
	return PetMath.getPetIncome(pet) * getPlayerMultiplier(player)
end

-- Money rewards scale with progress: max(minimum, current income * minutes).
function EconomyService.grantIncomeMinutes(player: Player, minutes: number, minimum: number): number
	local amount = math.floor(math.max(minimum, EconomyService.getIncomePerSecond(player) * minutes * 60))
	EconomyService.addMoney(player, amount)
	return amount
end

return EconomyService
