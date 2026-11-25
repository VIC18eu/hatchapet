--[[
	Retention panels: Daily (7-day streak + playtime gifts), Quests (daily, weekly and
	achievements) and Codes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local NumberFormat = require(Shared.Util.NumberFormat)
local Rarities = require(Shared.Config.Rarities)
local Remotes = require(Shared.Remotes)
local Rewards = require(Shared.Config.Rewards)

local Components = require(script.Parent.Components)
local Notifications = require(script.Parent.Notifications)
local PanelWidgets = require(script.Parent.PanelWidgets)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Theme)
local UIManager = require(script.Parent.UIManager)

local RewardsPanels = {}

local function describeReward(reward): string
	local parts = {}
	if reward.kind == "Money" then
		table.insert(parts, `💵 {reward.incomeMinutes}min of income`)
	elseif reward.kind == "Dna" then
		local rarity = Rarities.List[reward.minimumRarityOrder or 1]
		table.insert(parts, `🧬 {rarity.displayName}+ DNA`)
	end
	if reward.crystals and reward.crystals > 0 then
		table.insert(parts, `<font color="#{Theme.CRYSTAL:ToHex()}">💎 {reward.crystals}</font>`)
	end
	return table.concat(parts, " + ")
end

local function claim(remoteName: string, ...: any)
	local arguments = table.pack(...)
	task.spawn(function()
		local isOk, message = Remotes.getFunction(remoteName):InvokeServer(table.unpack(arguments, 1, arguments.n))
		if not isOk and message then
			Notifications.toast(message, "error")
		elseif isOk and message then
			Notifications.toast(message, "success")
		end
	end)
end

-- Daily -----------------------------------------------------------------------------

local dailyRow: Frame
local giftsList: ScrollingFrame
-- Countdown buttons update their text every second without rebuilding the panel
-- (rebuilding would swallow clicks). Each updater returns true when its timer hits zero.
local countdownUpdaters: { (now: number) -> boolean } = {}

local function addCountdown(button: TextButton, endsAt: number)
	table.insert(countdownUpdaters, function(now)
		local remaining = endsAt - now
		Components.setButtonText(button, NumberFormat.duration(remaining))
		return remaining <= 0
	end)
end

local function renderDaily(state)
	local dailyInfo = state.dailyInfo
	if not dailyInfo then
		return
	end
	Components.clearChildren(dailyRow, { "UIListLayout" })
	for day, reward in Rewards.DAILY_REWARDS do
		local isToday = day == dailyInfo.dayIndex
		local isPast = day < dailyInfo.dayIndex
		local color = if isPast then Theme.GREY elseif isToday then Theme.PINK else Theme.CYAN
		local card = PanelWidgets.card(dailyRow, { color = color, layoutOrder = day, size = UDim2.fromOffset(104, 150) })
		Components.label({ Text = `DAY {day}`, Size = UDim2.new(1, -8, 0, 28), Position = UDim2.fromOffset(4, 6), Parent = card })
		Components.label({ Text = describeReward(reward), Size = UDim2.new(1, -10, 0, 60), Position = UDim2.fromOffset(5, 38), TextWrapped = true, Parent = card })
		if isToday then
			local button = Components.button({
				text = if dailyInfo.canClaim then "CLAIM" else NumberFormat.duration(dailyInfo.nextClaimAt - workspace:GetServerTimeNow()),
				color = if dailyInfo.canClaim then Theme.GREEN else Theme.GREY,
				size = UDim2.new(1, -12, 0, 40),
				position = UDim2.new(0.5, 0, 1, -6),
				anchorPoint = Vector2.new(0.5, 1),
				parent = card,
				onClick = function()
					claim("ClaimDailyReward")
				end,
			})
			if not dailyInfo.canClaim then
				addCountdown(button, dailyInfo.nextClaimAt)
			end
		end
	end
end

local function renderGifts(state)
	local playtime = state.playtime
	if not playtime then
		return
	end
	Components.clearChildren(giftsList, { "UICorner", "UIPadding", "UIListLayout" })
	local elapsed = workspace:GetServerTimeNow() - playtime.sessionStartedAt
	for index, gift in Rewards.PLAYTIME_GIFTS do
		local isClaimed = table.find(playtime.claimed, index) ~= nil
		local remaining = gift.seconds - elapsed
		local row = PanelWidgets.card(giftsList, { color = if isClaimed then Theme.GREY else Theme.YELLOW, layoutOrder = index, size = UDim2.new(1, -10, 0, 56) })
		Components.label({ Text = `🎁 {NumberFormat.duration(gift.seconds)} played — {describeReward(gift.reward)}`, Size = UDim2.new(1, -190, 0.6, 0), Position = UDim2.new(0, 12, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
		local isReady = not isClaimed and remaining <= 0
		local button = Components.button({
			text = if isClaimed then "DONE" elseif isReady then "OPEN" else NumberFormat.duration(remaining),
			color = if isReady then Theme.GREEN else Theme.GREY,
			size = UDim2.fromOffset(160, 44),
			position = UDim2.new(1, -8, 0.5, 0),
			anchorPoint = Vector2.new(1, 0.5),
			parent = row,
			onClick = function()
				if isReady then
					claim("ClaimPlaytimeGift", index)
				end
			end,
		})
		if not isClaimed and not isReady then
			addCountdown(button, playtime.sessionStartedAt + gift.seconds)
		end
	end
end

local function startDaily()
	local window = UIManager.createWindow({ name = "Rewards", title = "DAILY REWARDS", icon = "Rewards", color = Theme.PINK, size = Vector2.new(820, 540) })
	dailyRow = Components.create("Frame", { Size = UDim2.new(1, 0, 0, 150), BackgroundTransparency = 1, Parent = window.content }, {
		Components.create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	Components.label({ Text = "PLAYTIME GIFTS", Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 158), TextColor3 = Theme.TEXT_DARK, Parent = window.content })
	giftsList = PanelWidgets.scrollList(window.content, 194)

	local function render()
		local state = StateController.get()
		if state and UIManager.isOpen("Rewards") then
			table.clear(countdownUpdaters)
			renderDaily(state)
			renderGifts(state)
		end
	end
	window.opened:connect(render)
	StateController.changed:connect(render)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(deltaTime)
		elapsed += deltaTime
		if elapsed < 1 or not UIManager.isOpen("Rewards") then
			return
		end
		elapsed = 0
		local now = workspace:GetServerTimeNow()
		for _, updateCountdown in countdownUpdaters do
			if updateCountdown(now) then
				-- A timer finished: rebuild once so its button becomes claimable.
				render()
				return
			end
		end
	end)
end

-- Quests ------------------------------------------------------------------------------
--[[
	Three tabs: today's quests, this week's quests (each with a chest once every quest
	is claimed) and achievements (permanent goals with tiers that pay crystals).
]]

local QUESTS_PANEL = "Quests"
local QUEST_ROW_HEIGHT = 92
local CHEST_ROW_HEIGHT = 74

local questsById: { [string]: Rewards.QuestDefinition } = {}
for _, quest in Rewards.QUEST_POOL do
	questsById[quest.id] = quest
end
for _, quest in Rewards.WEEKLY_POOL do
	questsById[quest.id] = quest
end

local questList: ScrollingFrame
local activeQuestTab = "Daily"
local questCountdowns: { { label: TextLabel, endsAt: number, prefix: string } } = {}

local function formatAchievementTarget(achievement: Rewards.AchievementDefinition, target: number): string
	if achievement.stat == "TotalEarned" then
		return NumberFormat.money(target)
	elseif achievement.stat == "PlaySeconds" then
		return NumberFormat.duration(target)
	end
	return NumberFormat.abbreviate(target)
end

local function formatQuestProgress(quest: Rewards.QuestDefinition?, value: number): string
	if quest and quest.stat == "PlaySeconds" then
		return NumberFormat.duration(value)
	end
	return NumberFormat.abbreviate(value)
end

local function buildChestRow(period, order: number, periodName: string, reward)
	local canClaim = period.canClaimBonus
	local row = PanelWidgets.card(questList, {
		color = if period.bonusClaimed then Theme.GREY elseif canClaim then Theme.GREEN else Theme.PURPLE,
		layoutOrder = order,
		size = UDim2.new(1, -10, 0, CHEST_ROW_HEIGHT),
	})
	Components.label({ Text = if period.bonusClaimed then "✅" else "🎁", Size = UDim2.fromOffset(56, 56), Position = UDim2.new(0, 10, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Parent = row })
	Components.label({
		Text = `<b>{string.upper(periodName)} CHEST</b> - claim every quest: {describeReward(reward)}`,
		Size = UDim2.new(1, -260, 0, 30),
		Position = UDim2.fromOffset(74, 8),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = row,
	})
	local countdown = Components.label({ Text = "", Size = UDim2.new(1, -260, 0, 22), Position = UDim2.fromOffset(74, 42), TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
	table.insert(questCountdowns, { label = countdown, endsAt = period.resetsAt, prefix = "New quests in " })
	Components.button({
		text = if period.bonusClaimed then "OPENED" elseif canClaim then "OPEN!" else "LOCKED",
		color = if canClaim then Theme.YELLOW else Theme.GREY,
		size = UDim2.fromOffset(170, 52),
		position = UDim2.new(1, -12, 0.5, 0),
		anchorPoint = Vector2.new(1, 0.5),
		parent = row,
		onClick = function()
			if canClaim then
				claim("ClaimQuestBonus", periodName)
			end
		end,
	})
end

local function renderQuestPeriod(period, periodName: string)
	if not period then
		return
	end
	local reward = if periodName == "Daily" then Rewards.DAILY_BONUS else Rewards.WEEKLY_BONUS
	buildChestRow(period, 0, periodName, reward)
	for index, entry in period.entries do
		local quest = questsById[entry.id]
		if quest then
			local isComplete = entry.progress >= entry.target
			local canClaim = isComplete and not entry.isClaimed
			local row = PanelWidgets.card(questList, {
				color = if entry.isClaimed then Theme.GREY elseif canClaim then Theme.GREEN else Theme.CYAN,
				layoutOrder = index,
				size = UDim2.new(1, -10, 0, QUEST_ROW_HEIGHT),
			})
			Components.label({ Text = quest.description, Size = UDim2.new(1, -210, 0, 30), Position = UDim2.fromOffset(12, 8), TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
			Components.label({ Text = `Reward: {describeReward(quest.reward)}`, Size = UDim2.new(1, -210, 0, 20), Position = UDim2.fromOffset(12, 40), TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
			PanelWidgets.progressBar(row, { size = UDim2.new(1, -210, 0, 16), position = UDim2.fromOffset(12, 66), color = Theme.GREEN, progress = entry.progress / entry.target })
			Components.button({
				text = if entry.isClaimed then "DONE" elseif canClaim then "CLAIM" else `{formatQuestProgress(quest, entry.progress)}/{formatQuestProgress(quest, entry.target)}`,
				color = if canClaim then Theme.GREEN else Theme.GREY,
				size = UDim2.fromOffset(170, 56),
				position = UDim2.new(1, -12, 0.5, 0),
				anchorPoint = Vector2.new(1, 0.5),
				parent = row,
				onClick = function()
					if canClaim then
						claim("ClaimQuest", index, periodName)
					end
				end,
			})
		end
	end
end

local function renderAchievements(state)
	local progressById = state.quests and state.quests.achievements or {}
	-- Claimable first, then the closest to done; maxed ones last.
	local rows = {}
	for _, achievement in Rewards.ACHIEVEMENTS do
		local progress = progressById[achievement.id] or { claimedTiers = 0, value = 0 }
		local tier = achievement.tiers[progress.claimedTiers + 1]
		local ratio = if tier then math.clamp(progress.value / tier.target, 0, 1) else 2
		local canClaim = tier ~= nil and progress.value >= tier.target
		table.insert(rows, { achievement = achievement, progress = progress, tier = tier, ratio = ratio, canClaim = canClaim })
	end
	table.sort(rows, function(first, second)
		if first.canClaim ~= second.canClaim then
			return first.canClaim
		end
		if (first.tier == nil) ~= (second.tier == nil) then
			return first.tier ~= nil
		end
		return first.ratio > second.ratio
	end)

	for order, row in rows do
		local achievement, progress, tier = row.achievement, row.progress, row.tier
		local tierCount = #achievement.tiers
		local card = PanelWidgets.card(questList, {
			color = if not tier then Theme.GREY elseif row.canClaim then Theme.GREEN else Theme.PURPLE,
			layoutOrder = order,
			size = UDim2.new(1, -10, 0, QUEST_ROW_HEIGHT),
		})
		Components.label({ Text = achievement.icon, Size = UDim2.fromOffset(60, 60), Position = UDim2.new(0, 10, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), Parent = card })
		local stars = string.rep("★", progress.claimedTiers) .. string.rep("☆", tierCount - progress.claimedTiers)
		Components.label({
			Text = `<b>{achievement.title}</b>  <font color="#FFD21E">{stars}</font>`,
			Size = UDim2.new(1, -290, 0, 30),
			Position = UDim2.fromOffset(80, 8),
			TextXAlignment = Enum.TextXAlignment.Left,
			Parent = card,
		})
		local goalText = if tier
			then string.gsub(achievement.description, "{n}", formatAchievementTarget(achievement, tier.target))
			else "All tiers complete!"
		Components.label({ Text = goalText, Size = UDim2.new(1, -290, 0, 22), Position = UDim2.fromOffset(80, 40), TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
		PanelWidgets.progressBar(card, { size = UDim2.new(1, -290, 0, 16), position = UDim2.fromOffset(80, 66), color = Theme.CRYSTAL, progress = if tier then row.ratio else 1 })
		Components.button({
			text = if not tier then "MAXED" elseif row.canClaim then `CLAIM 💎 {tier.crystals}` else `💎 {tier.crystals}`,
			color = if row.canClaim then Theme.GREEN else Theme.GREY,
			size = UDim2.fromOffset(190, 56),
			position = UDim2.new(1, -12, 0.5, 0),
			anchorPoint = Vector2.new(1, 0.5),
			parent = card,
			onClick = function()
				if row.canClaim then
					claim("ClaimAchievement", achievement.id)
				end
			end,
		})
	end
end

local function renderQuests()
	local state = StateController.get()
	if not state or not UIManager.isOpen(QUESTS_PANEL) or not questList then
		return
	end
	table.clear(questCountdowns)
	Components.clearChildren(questList, { "UICorner", "UIPadding", "UIListLayout" })
	local quests = state.quests
	if activeQuestTab == "Daily" then
		renderQuestPeriod(quests and quests.daily, "Daily")
	elseif activeQuestTab == "Weekly" then
		renderQuestPeriod(quests and quests.weekly, "Weekly")
	else
		renderAchievements(state)
	end
end

local function startQuests()
	local window = UIManager.createWindow({ name = QUESTS_PANEL, title = "QUESTS", icon = "Quests", color = Theme.YELLOW, size = Vector2.new(820, 560) })
	local selectTab = PanelWidgets.tabs(window.content, {
		{ key = "Daily", text = "☀️ DAILY", color = Theme.YELLOW },
		{ key = "Weekly", text = "📅 WEEKLY", color = Theme.ORANGE },
		{ key = "Achievements", text = "🏆 GOALS", color = Theme.PURPLE },
	}, function(key)
		activeQuestTab = key
		renderQuests()
	end)
	questList = PanelWidgets.scrollList(window.content, 54)
	window.opened:connect(renderQuests)
	StateController.changed:connect(renderQuests)
	selectTab("Daily")

	local elapsed = 0
	RunService.Heartbeat:Connect(function(deltaTime)
		elapsed += deltaTime
		if elapsed < 1 or not UIManager.isOpen(QUESTS_PANEL) then
			return
		end
		elapsed = 0
		local now = workspace:GetServerTimeNow()
		for _, countdown in questCountdowns do
			countdown.label.Text = countdown.prefix .. NumberFormat.duration(math.max(0, countdown.endsAt - now))
		end
	end)
end

-- Codes -------------------------------------------------------------------------------

local function startCodes()
	local window = UIManager.createWindow({ name = "Codes", title = "CODES", icon = "Codes", color = Theme.PURPLE, size = Vector2.new(520, 300) })
	Components.label({ Text = "Follow the game for new codes!", Size = UDim2.new(1, 0, 0, 28), TextColor3 = Theme.TEXT_DARK, Parent = window.content })
	local textBox = Components.create("TextBox", {
		Size = UDim2.new(1, -20, 0, 60),
		Position = UDim2.new(0.5, 0, 0, 42),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = Theme.WHITE,
		Font = Theme.FONT,
		PlaceholderText = "Enter code...",
		Text = "",
		TextScaled = true,
		TextColor3 = Theme.TEXT_DARK,
		ClearTextOnFocus = false,
		Parent = window.content,
	}, { Components.corner(14), Components.stroke(3), Components.padding(8) })
	Components.button({
		text = "REDEEM",
		color = Theme.GREEN,
		size = UDim2.fromOffset(240, 62),
		position = UDim2.new(0.5, 0, 1, -6),
		anchorPoint = Vector2.new(0.5, 1),
		parent = window.content,
		onClick = function()
			claim("RedeemCode", textBox.Text)
			textBox.Text = ""
		end,
	})
end

function RewardsPanels.start()
	startDaily()
	startQuests()
	startCodes()
end

return RewardsPanels
