--[[
	Retention panels: Daily (7-day streak + playtime gifts), Quests and Codes.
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
	if reward.kind == "Money" then
		return `💵 {reward.incomeMinutes}min of income`
	end
	local rarity = Rarities.List[reward.minimumRarityOrder or 1]
	return `🧬 {rarity.displayName}+ DNA`
end

local function claim(remoteName: string, argument: any?)
	task.spawn(function()
		local isOk, message = Remotes.getFunction(remoteName):InvokeServer(argument)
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

local questsById = {}
for _, quest in Rewards.QUEST_POOL do
	questsById[quest.id] = quest
end

local function startQuests()
	local window = UIManager.createWindow({ name = "Quests", title = "DAILY QUESTS", icon = "Quests", color = Theme.YELLOW, size = Vector2.new(720, 440) })
	local list = PanelWidgets.scrollList(window.content, 0)

	local function render()
		local state = StateController.get()
		if not state or not UIManager.isOpen("Quests") then
			return
		end
		Components.clearChildren(list, { "UICorner", "UIPadding", "UIListLayout" })
		for index, entry in state.quests.entries do
			local quest = questsById[entry.id]
			if quest then
				local isComplete = entry.progress >= entry.target
				local row = PanelWidgets.card(list, { color = if entry.isClaimed then Theme.GREY else Theme.CYAN, layoutOrder = index, size = UDim2.new(1, -10, 0, 96) })
				Components.label({ Text = quest.description, Size = UDim2.new(1, -200, 0, 30), Position = UDim2.fromOffset(12, 8), TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
				Components.label({ Text = `Reward: {describeReward(quest.reward)}`, Size = UDim2.new(1, -200, 0, 20), Position = UDim2.fromOffset(12, 40), TextXAlignment = Enum.TextXAlignment.Left, Parent = row })
				PanelWidgets.progressBar(row, { size = UDim2.new(1, -200, 0, 18), position = UDim2.fromOffset(12, 68), color = Theme.GREEN, progress = entry.progress / entry.target })
				Components.button({
					text = if entry.isClaimed then "DONE" elseif isComplete then "CLAIM" else `{NumberFormat.abbreviate(entry.progress)}/{NumberFormat.abbreviate(entry.target)}`,
					color = if isComplete and not entry.isClaimed then Theme.GREEN else Theme.GREY,
					size = UDim2.fromOffset(160, 56),
					position = UDim2.new(1, -12, 0.5, 0),
					anchorPoint = Vector2.new(1, 0.5),
					parent = row,
					onClick = function()
						if isComplete and not entry.isClaimed then
							claim("ClaimQuest", index)
						end
					end,
				})
			end
		end
	end
	window.opened:connect(render)
	StateController.changed:connect(render)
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
