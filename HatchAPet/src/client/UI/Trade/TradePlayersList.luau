--[[
	TradePlayersList: the "TRADE WITH..." window - everyone else in the server (headshot,
	display name, @name) with a TRADE button. In the zoo it also has a button to travel to
	the Trade Plaza, where there are more traders. The list follows players joining and
	leaving while it is open.
]]

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Worlds = require(Shared.Config.Worlds)

local Components = require(script.Parent.Parent.Components)
local PanelWidgets = require(script.Parent.Parent.PanelWidgets)
local Theme = require(script.Parent.Parent.Theme)
local TravelDialog = require(script.Parent.Parent.TravelDialog)
local UIManager = require(script.Parent.Parent.UIManager)
local TradeSession = require(script.Parent.TradeSession)

local localPlayer = Players.LocalPlayer
local isZoo = not Worlds.isTradeWorld()

local PANEL_NAME = TradeSession.PLAYERS_PANEL
local WINDOW_SIZE = Vector2.new(480, 480)
local PLAZA_BUTTON_HEIGHT = 56
local ROW_HEIGHT = 64

local TradePlayersList = {}

local playersList: ScrollingFrame
-- What the TRADE button of a row does (set by `build`).
local onTradePressed: (player: Player) -> ()

local function getOtherPlayersByName(): { Player }
	local others = {}
	for _, player in Players:GetPlayers() do
		if player ~= localPlayer then
			table.insert(others, player)
		end
	end
	table.sort(others, function(first, second)
		return first.DisplayName < second.DisplayName
	end)
	return others
end

local function createPlayerRow(player: Player, order: number)
	local row = Components.create("Frame", { Size = UDim2.new(1, -8, 0, ROW_HEIGHT), BackgroundColor3 = Theme.WHITE, LayoutOrder = order, Parent = playersList }, { Components.corner(12), Components.stroke(2) })
	Components.create("ImageLabel", {
		Size = UDim2.fromOffset(52, 52),
		Position = UDim2.fromOffset(6, 6),
		BackgroundColor3 = Theme.PANEL_INNER,
		Image = `rbxthumb://type=AvatarHeadShot&id={player.UserId}&w=150&h=150`,
		Parent = row,
	}, { Components.corner(26) })
	Components.label({ Text = player.DisplayName, Size = UDim2.new(1, -220, 0, 26), Position = UDim2.fromOffset(66, 8), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Theme.TEXT_DARK, Parent = row })
	Components.label({ Text = `@{player.Name}`, Size = UDim2.new(1, -220, 0, 18), Position = UDim2.fromOffset(66, 36), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Theme.GREY, Parent = row })
	Components.button({
		text = "TRADE",
		color = TradeSession.COLOR,
		size = UDim2.fromOffset(130, 44),
		position = UDim2.new(1, -10, 0.5, 0),
		anchorPoint = Vector2.new(1, 0.5),
		parent = row,
		onClick = function()
			UIManager.close(PANEL_NAME)
			onTradePressed(player)
		end,
	})
end

local function showNobodyHere()
	local emptyText = if isZoo
		then "Nobody else is in this server...\nVisit the Trade Plaza to meet more traders!"
		else "Nobody else is here yet...\nWait for more traders to arrive!"
	Components.label({ Text = emptyText, Size = UDim2.new(1, -20, 0, 60), TextColor3 = Theme.TEXT_DARK, Parent = playersList })
end

local function render()
	Components.clearChildren(playersList, { "UICorner", "UIPadding", "UIListLayout" })
	local others = getOtherPlayersByName()
	for order, player in others do
		createPlayerRow(player, order)
	end
	if #others == 0 then
		showNobodyHere()
	end
end

local function renderIfOpen()
	if UIManager.isOpen(PANEL_NAME) then
		render()
	end
end

local function addPlazaButton(content: Frame)
	playersList.Size = UDim2.new(1, 0, 1, -(PLAZA_BUTTON_HEIGHT + 10))
	Components.button({
		text = "🏪 GO TO TRADE PLAZA",
		color = Theme.PINK,
		size = UDim2.new(1, 0, 0, PLAZA_BUTTON_HEIGHT),
		position = UDim2.fromScale(0, 1),
		anchorPoint = Vector2.new(0, 1),
		parent = content,
		onClick = function()
			UIManager.close(PANEL_NAME)
			TravelDialog.open("Trade")
		end,
	})
end

-- `onTrade(player)` runs when a TRADE button is pressed (after the window closes).
function TradePlayersList.build(onTrade: (player: Player) -> ())
	onTradePressed = onTrade
	local window = UIManager.createWindow({ name = PANEL_NAME, title = "TRADE WITH...", icon = "Trade", color = TradeSession.COLOR, size = WINDOW_SIZE })
	playersList = PanelWidgets.scrollList(window.content)
	if isZoo then
		addPlazaButton(window.content)
	end
	window.opened:connect(render)
	Players.PlayerAdded:Connect(renderIfOpen)
	Players.PlayerRemoving:Connect(function()
		-- The leaving player is still in the list until the next frame.
		task.defer(renderIfOpen)
	end)
end

function TradePlayersList.open()
	UIManager.open(PANEL_NAME)
end

return TradePlayersList
