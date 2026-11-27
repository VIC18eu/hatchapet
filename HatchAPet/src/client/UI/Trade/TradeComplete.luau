--[[
	TradeComplete: the card shown when a trade went through - who it was with, how many
	pets I gave, the first pets I got (the rest are in my Pets), and the money I got.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local NumberFormat = require(Shared.Util.NumberFormat)

local Components = require(script.Parent.Parent.Components)
local PetCards = require(script.Parent.Parent.PetCards)
local SoundController = require(script.Parent.Parent.Parent.Controllers.SoundController)
local Theme = require(script.Parent.Parent.Theme)
local TradeSession = require(script.Parent.TradeSession)

local MAX_SHOWN_PETS = 4

local TradeComplete = {}

-- "You got 3 pet(s) + $1.2K (+1 more in your Pets)"
local function describeWhatIGot(payload): string
	local gotText = `You got {#payload.got} pet(s)`
	if payload.moneyGot > 0 then
		gotText ..= ` + {NumberFormat.money(payload.moneyGot)}`
	end
	if #payload.got > MAX_SHOWN_PETS then
		gotText ..= ` (+{#payload.got - MAX_SHOWN_PETS} more in your Pets)`
	end
	return gotText
end

local function showReceivedPets(card: Frame, pets: { any })
	local row = Components.create("Frame", { Size = UDim2.new(1, -30, 0, 140), Position = UDim2.fromOffset(15, 86), BackgroundTransparency = 1, Parent = card }, {
		Components.create("UIGridLayout", { CellSize = UDim2.fromOffset(PetCards.CELL_SIZE.X, PetCards.CELL_SIZE.Y), CellPadding = UDim2.fromOffset(6, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center }),
	})
	for index, pet in pets do
		if index > MAX_SHOWN_PETS then
			break
		end
		PetCards.create(row, pet, { layoutOrder = index })
	end
end

-- `payload` = { partnerName, gaveCount, got = { pets }, moneyGot } from the server.
function TradeComplete.show(screenGui: ScreenGui, payload)
	local card = Components.create("Frame", {
		Size = UDim2.fromOffset(560, 380),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.PANEL,
		ZIndex = 5,
		Parent = screenGui,
	}, { Components.corner(24), Components.stroke(5) })
	Components.adaptiveScale(card)
	Components.label({ Text = "TRADE COMPLETE!", Size = UDim2.new(1, -20, 0, 46), Position = UDim2.fromOffset(10, 10), TextColor3 = TradeSession.COLOR, Parent = card })
	Components.label({ Text = `with {payload.partnerName}  •  you gave {payload.gaveCount} pet(s)`, Size = UDim2.new(1, -20, 0, 22), Position = UDim2.fromOffset(10, 56), TextColor3 = Theme.TEXT_DARK, Parent = card })
	showReceivedPets(card, payload.got)
	Components.label({ Text = describeWhatIGot(payload), Size = UDim2.new(1, -20, 0, 28), Position = UDim2.fromOffset(10, 236), TextColor3 = Theme.MONEY, Parent = card })
	Components.button({
		text = "AWESOME!",
		color = Theme.GREEN,
		size = UDim2.fromOffset(240, 60),
		position = UDim2.new(0.5, 0, 1, -16),
		anchorPoint = Vector2.new(0.5, 1),
		parent = card,
		onClick = function()
			card:Destroy()
		end,
	})
	Components.popIn(card)
	SoundController.play("HatchRare")
end

return TradeComplete
