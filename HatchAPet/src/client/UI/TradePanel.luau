--[[
	Trading UI (zoo and Trade Plaza):
	  - "TradePlayers" window: everyone in the server with a TRADE button (in the zoo
	    it also has a button to travel to the Trade Plaza);
	  - incoming request cards (Accept / Decline, with the time left);
	  - "Trade" window: both offers, your pets to add, money, READY and the countdown;
	  - a summary card when a trade completes.
	The server (TradeService) owns the trade; this module only shows its state and sends
	the player's actions. Any change un-readies both sides, which the UI makes obvious.

	This module follows the server's "TradeEvent"s; the pieces live in UI/Trade:
	  TradePlayersList, TradeRequests, TradeWindow (+ TradeInventory), TradeComplete,
	  TradeSession   the current trade, the two-tap cancel and server calls
]]

local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Remotes = require(Shared.Remotes)

local Components = require(script.Parent.Components)
local Notifications = require(script.Parent.Notifications)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local TradeWorldController = require(script.Parent.Parent.Controllers.TradeWorldController)
local UIManager = require(script.Parent.UIManager)
local TradeComplete = require(script.Parent.Trade.TradeComplete)
local TradeInventory = require(script.Parent.Trade.TradeInventory)
local TradePlayersList = require(script.Parent.Trade.TradePlayersList)
local TradeRequests = require(script.Parent.Trade.TradeRequests)
local TradeSession = require(script.Parent.Trade.TradeSession)
local TradeWindow = require(script.Parent.Trade.TradeWindow)

local TRADE_PANEL = TradeSession.TRADE_PANEL
-- How the server says a trade ended early (`closed` events).
local CLOSE_REASONS = {
	cancelled = "cancelled the trade",
	left = "left the trade",
}

local TradePanel = {}

local screenGui: ScreenGui
local returnButton: TextButton

function TradePanel.requestTrade(target: Player)
	if TradeSession.current then
		Notifications.toast("Finish your current trade first!", "info")
		return
	end
	TradeSession.invoke("RequestTrade", target.UserId)
end

function TradePanel.openPlayersList()
	TradePlayersList.open()
end

-- Server events ---------------------------------------------------------------------------------

-- A new or updated trade view: a new trade opens the window fresh.
local function onSessionUpdated(payload)
	local current = TradeSession.current
	local isNew = current == nil or current.id ~= payload.id
	TradeSession.current = payload
	if isNew then
		TradeWindow.reset()
		UIManager.open(TRADE_PANEL)
	end
	TradeWindow.render()
end

local function onTradeClosed(payload)
	TradeSession.current = nil
	UIManager.close(TRADE_PANEL)
	local byName = if payload.byName then payload.byName else "Someone"
	Notifications.toast(`Trade closed: {byName} {CLOSE_REASONS[payload.reason] or "ended it"}`, "info")
end

local function onTradeCompleted(payload)
	TradeSession.current = nil
	UIManager.close(TRADE_PANEL)
	TradeComplete.show(screenGui, payload)
end

local function onTradeEvent(kind: string, payload)
	if kind == "request" then
		TradeRequests.show(payload)
	elseif kind == "session" then
		onSessionUpdated(payload)
	elseif kind == "closed" then
		onTradeClosed(payload)
	elseif kind == "completed" then
		onTradeCompleted(payload)
	end
end

-- Building --------------------------------------------------------------------------------------

-- Top-centre button back into a trade whose window was closed or covered by another one.
-- Its wrapper carries the adaptive scale; the button's own UIScale is its press effect.
local function buildReturnButton()
	local returnWrapper = Components.create("Frame", {
		Name = "ReturnWrapper",
		Size = UDim2.fromOffset(260, 54),
		Position = UDim2.new(0.5, 0, 0, 12),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		Parent = screenGui,
	})
	Components.adaptiveScale(returnWrapper)
	returnButton = Components.button({
		text = "🤝 BACK TO TRADE",
		color = TradeSession.COLOR,
		size = UDim2.fromScale(1, 1),
		parent = returnWrapper,
		onClick = function()
			UIManager.open(TRADE_PANEL)
		end,
	})
	returnButton.Visible = false
end

local function followEveryFrame()
	RunService.Heartbeat:Connect(function()
		local isTradeOpen = UIManager.isOpen(TRADE_PANEL)
		returnButton.Visible = TradeSession.current ~= nil and not isTradeOpen
		if TradeSession.current and isTradeOpen then
			TradeWindow.refreshStatus()
		end
	end)
end

function TradePanel.start()
	screenGui = Components.screenGui("TradeUI", 15)
	TradeRequests.build(screenGui)
	buildReturnButton()
	TradePlayersList.build(TradePanel.requestTrade)
	TradeWindow.build()

	Remotes.getEvent("TradeEvent").OnClientEvent:Connect(onTradeEvent)
	TradeWorldController.tradePromptTriggered:connect(TradePanel.requestTrade)
	-- My pets can change mid-trade (hatched, sold...).
	StateController.changed:connect(function()
		if TradeSession.current and UIManager.isOpen(TRADE_PANEL) then
			TradeInventory.render()
		end
	end)
	followEveryFrame()
end

return TradePanel
