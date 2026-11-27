--[[
	TradeRequests: incoming trade request cards, stacked top-centre - "🤝 Bob wants to trade
	with you!" with Accept / Decline and a bar showing the time left. A card disappears when
	answered or when the request runs out.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local TradeConfig = require(Shared.Config.Trade)

local Components = require(script.Parent.Parent.Components)
local PanelWidgets = require(script.Parent.Parent.PanelWidgets)
local SoundController = require(script.Parent.Parent.Parent.Controllers.SoundController)
local Theme = require(script.Parent.Parent.Theme)
local TradeSession = require(script.Parent.TradeSession)

local CARD_SIZE = Vector2.new(320, 116)
local LIST_HEIGHT = 400
local TIMER_REFRESH_SECONDS = 0.1

local TradeRequests = {}

local requestList: Frame

-- Top-centre, clear of the HUD menu (left) and side column (right) on every screen.
function TradeRequests.build(screenGui: ScreenGui)
	requestList = Components.create("Frame", {
		Size = UDim2.fromOffset(CARD_SIZE.X, LIST_HEIGHT),
		Position = UDim2.fromScale(0.5, 0.2),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		Parent = screenGui,
	}, { Components.create("UIListLayout", { Padding = UDim.new(0, 8) }) })
	Components.adaptiveScale(requestList)
end

local function createCard(fromName: string): (Frame, Frame)
	local card = Components.create("Frame", {
		Size = UDim2.fromOffset(CARD_SIZE.X, CARD_SIZE.Y),
		BackgroundColor3 = Theme.PANEL,
		Parent = requestList,
	}, { Components.corner(16), Components.stroke(3) })
	Components.label({ Text = `🤝 {fromName}`, Size = UDim2.new(1, -20, 0, 30), Position = UDim2.fromOffset(10, 6), TextColor3 = TradeSession.COLOR, Parent = card })
	Components.label({ Text = "wants to trade with you!", Size = UDim2.new(1, -20, 0, 20), Position = UDim2.fromOffset(10, 36), TextColor3 = Theme.TEXT_DARK, Parent = card })
	local timeLeftFill = PanelWidgets.progressBar(card, { size = UDim2.new(1, -20, 0, 6), position = UDim2.fromOffset(10, 60), color = TradeSession.COLOR, progress = 1 })
	return card, timeLeftFill
end

local function addAnswerButtons(card: Frame, answer: (isAccepted: boolean) -> ())
	Components.button({
		text = "ACCEPT",
		color = Theme.GREEN,
		size = UDim2.fromOffset(140, 38),
		position = UDim2.new(0.5, -5, 1, -8),
		anchorPoint = Vector2.new(1, 1),
		parent = card,
		onClick = function()
			answer(true)
		end,
	})
	Components.button({
		text = "DECLINE",
		color = Theme.RED,
		size = UDim2.fromOffset(140, 38),
		position = UDim2.new(0.5, 5, 1, -8),
		anchorPoint = Vector2.new(0, 1),
		parent = card,
		onClick = function()
			answer(false)
		end,
	})
end

-- Shrinks the bar until the request runs out, then removes the card.
local function countDown(card: Frame, timeLeftFill: Frame, seconds: number, isAnswered: () -> boolean)
	local endsAt = os.clock() + seconds
	task.spawn(function()
		while card.Parent and not isAnswered() do
			local remaining = endsAt - os.clock()
			if remaining <= 0 then
				card:Destroy()
				return
			end
			timeLeftFill.Size = UDim2.fromScale(remaining / seconds, 1)
			task.wait(TIMER_REFRESH_SECONDS)
		end
	end)
end

-- `payload` = { fromUserId, fromName, expiresIn? } from the server.
function TradeRequests.show(payload)
	local card, timeLeftFill = createCard(payload.fromName)
	local isAnswered = false
	addAnswerButtons(card, function(isAccepted: boolean)
		if isAnswered then
			return
		end
		isAnswered = true
		card:Destroy()
		TradeSession.invoke("RespondToTrade", payload.fromUserId, isAccepted)
	end)
	Components.popIn(card)
	SoundController.play("Click")
	countDown(card, timeLeftFill, payload.expiresIn or TradeConfig.REQUEST_TIMEOUT_SECONDS, function()
		return isAnswered
	end)
end

return TradeRequests
