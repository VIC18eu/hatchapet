--[[
	HudSideColumn: the column on the right of the HUD, right-aligned, top to bottom:

	  event timer    "🔥 Hatch Rush 4m" (or "🌙 Event in 12m"); hovering it (or tapping it
	                 on touch screens) shows a card with what the event does
	  gift           the next playtime gift's countdown, "OPEN!" when it is ready
	  music          music on / off
	  fusion timer   "🧪 Fusion 12m (+1)" or "🧪 2 fusions READY!", in the slot's colour
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Crystals = require(Shared.Config.Crystals)
local Events = require(Shared.Config.Events)
local NumberFormat = require(Shared.Util.NumberFormat)

local Components = require(script.Parent.Parent.Components)
local SoundController = require(script.Parent.Parent.Parent.Controllers.SoundController)
local StateController = require(script.Parent.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Parent.Theme)
local UIManager = require(script.Parent.Parent.UIManager)
local HudSession = require(script.Parent.HudSession)

local COLUMN_WIDTH = 380
local GAP = 8
local EVENT_LABEL_HEIGHT = 44
local EVENT_TOOLTIP_WIDTH = 320
local EVENT_TOOLTIP_TOUCH_SECONDS = 4
local NEXT_EVENT_DESCRIPTION = "A random server event starts soon: more luck, more money, faster hatching or wild weather with new mutations!"
local GIFT_SIZE = Vector2.new(150, 60)
local MUSIC_SIZE = Vector2.new(150, 52)
local FUSION_LABEL_SIZE = Vector2.new(240, 34)

local HudSideColumn = {}

local column: Frame
local eventLabel: TextLabel
local eventTooltip: Frame
local eventTooltipTitle: TextLabel
local eventTooltipText: TextLabel
local giftButton: TextButton
local fusionLabel: TextLabel

-- Event timer -----------------------------------------------------------------------------------

local function wrappedText(properties: { [string]: any }): TextLabel
	local label = Components.label(properties)
	label.TextScaled = false
	label.TextWrapped = true
	label.AutomaticSize = Enum.AutomaticSize.Y
	label.TextXAlignment = Enum.TextXAlignment.Left
	return label
end

-- Mouse: shown while hovering the timer. Touch: a tap shows it for a few seconds.
local function showTooltipOnHoverOrTap()
	local touchToken = 0
	eventLabel.MouseEnter:Connect(function()
		eventTooltip.Visible = true
	end)
	eventLabel.MouseLeave:Connect(function()
		eventTooltip.Visible = false
	end)
	eventLabel.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.Touch then
			return
		end
		touchToken += 1
		local token = touchToken
		eventTooltip.Visible = not eventTooltip.Visible
		task.delay(EVENT_TOOLTIP_TOUCH_SECONDS, function()
			-- A later tap restarted the countdown.
			if touchToken == token then
				eventTooltip.Visible = false
			end
		end)
	end)
end

-- Card under the event timer describing the running (or next) event.
local function buildEventTooltip()
	eventTooltip = Components.create("Frame", {
		Name = "EventTooltip",
		Size = UDim2.fromOffset(EVENT_TOOLTIP_WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.new(1, 0, 1, 4),
		AnchorPoint = Vector2.new(1, 0),
		BackgroundColor3 = Theme.PANEL,
		Visible = false,
		Parent = eventLabel,
	}, {
		Components.corner(10),
		Components.stroke(3),
		Components.padding(10),
		Components.create("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	eventTooltipTitle = wrappedText({ Size = UDim2.fromScale(1, 0), TextSize = 24, LayoutOrder = 1, Parent = eventTooltip })
	eventTooltipText = wrappedText({
		Size = UDim2.fromScale(1, 0),
		TextSize = 20,
		TextColor3 = Theme.TEXT_DARK,
		LayoutOrder = 2,
		Parent = eventTooltip,
	})
	showTooltipOnHoverOrTap()
end

local function buildEventTimer()
	eventLabel = Components.label({
		Name = "EventTimer",
		Text = "",
		Size = UDim2.fromOffset(COLUMN_WIDTH, EVENT_LABEL_HEIGHT),
		TextXAlignment = Enum.TextXAlignment.Right,
		LayoutOrder = 1,
		-- Above the gift button, so the tooltip hanging below the label covers it.
		ZIndex = 2,
		Parent = column,
	})
	buildEventTooltip()
end

local function showEvent(title: string, titleColor: Color3, timerText: string, timerColor: Color3, description: string)
	eventLabel.Text = timerText
	eventLabel.TextColor3 = timerColor
	eventTooltipTitle.Text = title
	eventTooltipTitle.TextColor3 = titleColor
	eventTooltipText.Text = description
end

-- The running server event and its time left, else the countdown to the next one.
local function refreshEventTimer()
	local now = workspace:GetServerTimeNow()
	local eventId = workspace:GetAttribute("EventId")
	local serverEvent = eventId and Events.ById[eventId]
	if serverEvent then
		local remaining = (workspace:GetAttribute("EventEndsAt") or now) - now
		local timerText = `🔥 {serverEvent.displayName} {NumberFormat.duration(remaining)}`
		showEvent(serverEvent.displayName, serverEvent.color, timerText, serverEvent.color, serverEvent.description)
	else
		local remaining = (workspace:GetAttribute("NextEventAt") or now) - now
		showEvent("NEXT EVENT", Theme.CYAN, `🌙 Event in {NumberFormat.duration(remaining)}`, Theme.WHITE, NEXT_EVENT_DESCRIPTION)
	end
end

-- Gift and music --------------------------------------------------------------------------------

local function buildGiftButton()
	giftButton = Components.button({
		text = "",
		icon = "Gift",
		color = Theme.CYAN,
		size = UDim2.fromOffset(GIFT_SIZE.X, GIFT_SIZE.Y),
		layoutOrder = 2,
		parent = column,
		onClick = function()
			UIManager.open("Rewards")
		end,
	})
	HudSession.badges.Gift = Components.badge(giftButton)
end

-- Hidden once every gift of this session is claimed.
function HudSideColumn.refreshGift()
	local giftIndex, giftRemaining = HudSession.getNextGift(StateController.get())
	giftButton.Visible = giftIndex ~= nil
	if giftIndex then
		Components.setButtonText(giftButton, if giftRemaining <= 0 then "OPEN!" else NumberFormat.duration(giftRemaining))
		HudSession.badges.Gift.Visible = giftRemaining <= 0
	end
end

local function buildMusicButton()
	local musicButton = Components.button({
		text = "",
		color = Theme.PURPLE,
		size = UDim2.fromOffset(MUSIC_SIZE.X, MUSIC_SIZE.Y),
		layoutOrder = 3,
		parent = column,
		onClick = function()
			SoundController.setMusicEnabled(not SoundController.isMusicEnabled())
		end,
	})
	local function showMusic(isEnabled: boolean)
		Components.setButtonText(musicButton, if isEnabled then "🎵 Music ON" else "🔇 Music OFF")
		Components.setButtonColor(musicButton, if isEnabled then Theme.PURPLE else Theme.GREY)
	end
	SoundController.musicToggled:connect(showMusic)
	showMusic(SoundController.isMusicEnabled())
end

-- Fusion timer ----------------------------------------------------------------------------------

local function buildFusionTimer()
	fusionLabel = Components.label({
		Name = "FusionTimer",
		Text = "",
		Size = UDim2.fromOffset(FUSION_LABEL_SIZE.X, FUSION_LABEL_SIZE.Y),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Theme.FUSION,
		Visible = false,
		LayoutOrder = 4,
		Parent = column,
	})
end

-- How many fusions are ready, how many still run, and the slot that finishes next.
local function countFusions(now: number): (number, number, number?, number)
	local state = StateController.get()
	local slots = state and state.fusion and state.fusion.slots or {}
	local readyCount, runningCount = 0, 0
	local soonestReadyAt, soonestSlot = math.huge, nil
	for index, fusion in slots do
		if not fusion then
			continue
		end
		if now >= fusion.readyAt then
			readyCount += 1
		else
			runningCount += 1
			if fusion.readyAt < soonestReadyAt then
				soonestReadyAt, soonestSlot = fusion.readyAt, index
			end
		end
	end
	return readyCount, runningCount, soonestSlot, soonestReadyAt
end

-- One line for every fusion slot: how many are ready, else the next one to finish
-- (in that slot's colour, the same as its ring on the machine).
local function refreshFusionTimer()
	local now = workspace:GetServerTimeNow()
	local readyCount, runningCount, soonestSlot, soonestReadyAt = countFusions(now)
	fusionLabel.Visible = readyCount + runningCount > 0
	if readyCount > 0 then
		fusionLabel.Text = if readyCount == 1 then "🧪 Fusion READY!" else `🧪 {readyCount} fusions READY!`
		fusionLabel.TextColor3 = Theme.GREEN
	elseif soonestSlot then
		local extra = if runningCount > 1 then ` (+{runningCount - 1})` else ""
		fusionLabel.Text = `🧪 Fusion {NumberFormat.duration(soonestReadyAt - now)}{extra}`
		local slotConfig = Crystals.FUSION_SLOTS[soonestSlot]
		fusionLabel.TextColor3 = if slotConfig then slotConfig.color else Theme.FUSION
	end
end

-- Public ----------------------------------------------------------------------------------------

function HudSideColumn.build()
	local height = EVENT_LABEL_HEIGHT + GIFT_SIZE.Y + MUSIC_SIZE.Y + FUSION_LABEL_SIZE.Y + 3 * GAP
	column = Components.create("Frame", {
		Name = "SideColumn",
		Size = UDim2.fromOffset(COLUMN_WIDTH, height),
		Position = UDim2.new(1, -HudSession.EDGE, 0.45, 0),
		AnchorPoint = Vector2.new(1, 0.5),
		BackgroundTransparency = 1,
		Parent = HudSession.screenGui,
	}, {
		Components.create("UIListLayout", {
			Padding = UDim.new(0, GAP),
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	Components.adaptiveScale(column)
	buildEventTimer()
	buildGiftButton()
	buildMusicButton()
	buildFusionTimer()
end

-- The timers follow the clock (called twice a second).
function HudSideColumn.refreshTimers()
	refreshEventTimer()
	refreshFusionTimer()
end

function HudSideColumn.setVisible(isVisible: boolean)
	column.Visible = isVisible
end

return HudSideColumn
