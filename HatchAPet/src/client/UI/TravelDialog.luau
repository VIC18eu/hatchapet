--[[
	Travelling between the zoo and the Trade Plaza, client side:
	  - a confirm card before leaving (opened from the HUD),
	  - the teleport loading screen (TeleportService:SetTeleportGui),
	  - in the Trade Plaza, a "loading your pets" cover until the first state arrives
	    (the previous server may need a few seconds to hand the data over).
	Portals in the world teleport straight away (their prompt is the confirmation).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage.Shared
local Remotes = require(Shared.Remotes)
local Worlds = require(Shared.Config.Worlds)

local Components = require(script.Parent.Components)
local Notifications = require(script.Parent.Notifications)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Theme)

local DESTINATIONS = {
	Trade = {
		title = "TRADE PLAZA",
		message = "Trade pets with other players and open your own booth!\nWhile you're away, your zoo earns at the offline rate.",
		color = Color3.fromRGB(255, 170, 30),
	},
	Main = {
		title = "BACK TO MY ZOO",
		message = "Head back to your zoo and your pets.",
		color = Color3.fromRGB(60, 200, 255),
	},
}

local TravelDialog = {}

local screenGui: ScreenGui
local dialog: Frame? = nil

local function buildLoadingScreen(title: string, subtitle: string, color: Color3): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "TravelLoading"
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 100
	local background = Components.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.OUTLINE,
		Parent = gui,
	}, { Components.verticalGradient(Theme.darken(color, 0.45), Theme.OUTLINE) })
	Components.label({ Text = title, Size = UDim2.new(0.8, 0, 0, 80), Position = UDim2.fromScale(0.5, 0.42), AnchorPoint = Vector2.new(0.5, 0.5), TextColor3 = color, Parent = background })
	Components.label({ Text = subtitle, Size = UDim2.new(0.8, 0, 0, 34), Position = UDim2.fromScale(0.5, 0.54), AnchorPoint = Vector2.new(0.5, 0.5), Parent = background })
	return gui
end

local function closeDialog()
	if dialog then
		dialog:Destroy()
		dialog = nil
	end
end

-- Shows "Go to <world>?" with GO / Cancel.
function TravelDialog.open(worldId: string)
	closeDialog()
	local destination = DESTINATIONS[worldId]
	if not destination then
		return
	end
	local card = Components.create("Frame", {
		Name = "TravelDialog",
		Size = UDim2.fromOffset(480, 250),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.PANEL,
		Parent = screenGui,
	}, { Components.corner(22), Components.stroke(4) })
	Components.adaptiveScale(card)
	Components.label({ Text = destination.title, Size = UDim2.new(1, -20, 0, 48), Position = UDim2.fromOffset(10, 12), TextColor3 = destination.color, Parent = card })
	Components.label({ Text = destination.message, Size = UDim2.new(1, -40, 0, 70), Position = UDim2.fromOffset(20, 66), TextColor3 = Theme.TEXT_DARK, TextWrapped = true, Parent = card })
	Components.button({
		text = "GO!",
		color = Theme.GREEN,
		size = UDim2.fromOffset(200, 60),
		position = UDim2.new(0.5, -8, 1, -14),
		anchorPoint = Vector2.new(1, 1),
		parent = card,
		onClick = function()
			closeDialog()
			task.spawn(function()
				local isOk, failure = pcall(function()
					return Remotes.getFunction("TravelToWorld"):InvokeServer(worldId)
				end)
				if not isOk then
					Notifications.toast(`Travel failed: {failure}`, "error")
				end
			end)
		end,
	})
	Components.button({
		text = "CANCEL",
		color = Theme.GREY,
		size = UDim2.fromOffset(180, 60),
		position = UDim2.new(0.5, 8, 1, -14),
		anchorPoint = Vector2.new(0, 1),
		parent = card,
		onClick = closeDialog,
	})
	Components.popIn(card)
	dialog = card
end

local function coverUntilLoaded()
	if StateController.get() then
		return
	end
	local cover = buildLoadingScreen("TRADE PLAZA", "Bringing your pets over...", DESTINATIONS.Trade.color)
	cover.Parent = screenGui.Parent
	local connection
	connection = StateController.changed:connect(function()
		connection:disconnect()
		cover:Destroy()
	end)
end

function TravelDialog.start()
	screenGui = Components.screenGui("Travel", 30)
	local otherWorld = if Worlds.isTradeWorld() then "Main" else "Trade"
	local destination = DESTINATIONS[otherWorld]
	pcall(function()
		TeleportService:SetTeleportGui(buildLoadingScreen(destination.title, "Travelling...", destination.color))
	end)
	if Worlds.isTradeWorld() then
		coverUntilLoaded()
	end
end

return TravelDialog
