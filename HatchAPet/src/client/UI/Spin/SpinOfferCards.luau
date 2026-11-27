--[[
	SpinOfferCards: the side-by-side cards shown when a spin returns several offers
	(2x / 3x Spin passes). Each card has the pet, its rarity, income and incubation time
	and its own Buy button.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local NumberFormat = require(Shared.Util.NumberFormat)
local PetMath = require(Shared.PetMath)
local Pets = require(Shared.Config.Pets)

local Components = require(script.Parent.Parent.Components)
local SoundController = require(script.Parent.Parent.Parent.Controllers.SoundController)
local Theme = require(script.Parent.Parent.Theme)
local SpinSession = require(script.Parent.SpinSession)

local CARD_GAP = 10
local MAX_CARD_WIDTH = 190
local CARD_HEIGHT = 290
local VIEWPORT_HEIGHT = 130
local BOUGHT_TRANSPARENCY = 0.4

type OfferCard = { frame: Frame, buyButton: TextButton, model: Model? }

local SpinOfferCards = {
	CARD_HEIGHT = CARD_HEIGHT,
}

local row: Frame
local rowWidth: number
local cards: { OfferCard } = {}

-- The row of cards, below the top buttons. `width` is the row's design width.
function SpinOfferCards.createRow(content: Frame, top: number, width: number)
	rowWidth = width
	row = Components.create("Frame", {
		Name = "Offers",
		Size = UDim2.new(1, 0, 0, CARD_HEIGHT),
		Position = UDim2.fromOffset(0, top),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = content,
	}, {
		Components.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			Padding = UDim.new(0, CARD_GAP),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
end

function SpinOfferCards.setVisible(isVisible: boolean)
	row.Visible = isVisible
end

local function markBought(card: OfferCard)
	Components.setButtonText(card.buyButton, "✔ BOUGHT")
	Components.setButtonColor(card.buyButton, Theme.GREY)
	card.frame.BackgroundTransparency = BOUGHT_TRANSPARENCY
end

-- A centred line of text under the pet, `top` studs below the viewport.
local function addCardLine(frame: Frame, text: string, top: number, height: number): TextLabel
	return Components.label({
		Text = text,
		Size = UDim2.new(1, -12, 0, height),
		Position = UDim2.new(0.5, 0, 0, VIEWPORT_HEIGHT + top),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = frame,
	})
end

local function buildCard(index: number, offer: SpinSession.Offer, cardWidth: number, onBuy: (index: number) -> ()): OfferCard
	local species = Pets.get(offer.petId)
	local rarity = PetMath.getRarityOf(offer.petId)
	local frame = Components.create("Frame", {
		Name = `Offer{index}`,
		Size = UDim2.fromOffset(cardWidth, CARD_HEIGHT),
		LayoutOrder = index,
		BackgroundColor3 = Theme.darken(rarity.color, 0.55),
		Parent = row,
	}, { Components.corner(24), Components.stroke(4, if rarity.isRainbow then Theme.WHITE else rarity.color) })

	local viewportHolder = Components.create("Frame", {
		Size = UDim2.new(1, -16, 0, VIEWPORT_HEIGHT),
		Position = UDim2.fromOffset(8, 8),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	local _, model = Components.petViewport(viewportHolder, offer.petId)

	addCardLine(frame, species.displayName, 10, 28)
	Components.applyRarityColor(addCardLine(frame, rarity.displayName, 38, 22), rarity)
	addCardLine(frame, `💰 {NumberFormat.moneyPerSecond(species.baseIncome)}  ⏳ {NumberFormat.duration(PetMath.getIncubationSeconds(offer.petId))}`, 62, 18)

	local buyButton = Components.button({
		text = `BUY {NumberFormat.money(offer.price)}`,
		color = Theme.GREEN,
		size = UDim2.new(1, -16, 0, 48),
		position = UDim2.new(0.5, 0, 1, -8),
		anchorPoint = Vector2.new(0.5, 1),
		parent = frame,
		onClick = function()
			task.spawn(onBuy, index)
		end,
	})
	local card = { frame = frame, buyButton = buyButton, model = model }
	if offer.isBought then
		markBought(card)
	end
	return card
end

local function getBestRarityOrder(offers: { SpinSession.Offer }): number
	local bestOrder = 1
	for _, offer in offers do
		bestOrder = math.max(bestOrder, PetMath.getRarityOf(offer.petId).order)
	end
	return bestOrder
end

-- Replaces the cards with one per offer (as wide as fits, up to MAX_CARD_WIDTH) and plays
-- the reveal chime of the rarest one.
function SpinOfferCards.show(offers: { SpinSession.Offer }, onBuy: (index: number) -> ())
	Components.clearChildren(row, { "UIListLayout" })
	table.clear(cards)
	local count = #offers
	local cardWidth = math.min(MAX_CARD_WIDTH, math.floor((rowWidth - CARD_GAP * (count - 1)) / count))
	for index, offer in offers do
		cards[index] = buildCard(index, offer, cardWidth, onBuy)
	end
	Components.popIn(row)
	SoundController.playRevealChime(getBestRarityOrder(offers))
end

function SpinOfferCards.markBought(index: number)
	local card = cards[index]
	if card then
		markBought(card)
	end
end

-- Green Buy button when the player can pay for it, grey otherwise.
function SpinOfferCards.showAffordable(index: number, canAfford: boolean)
	local card = cards[index]
	if card then
		Components.setButtonColor(card.buyButton, if canAfford then Theme.GREEN else Theme.GREY)
	end
end

-- Turns every card's pet to `rotation`.
function SpinOfferCards.turnModels(rotation: CFrame)
	for _, card in cards do
		if card.model and card.model.Parent then
			card.model:PivotTo(rotation)
		end
	end
end

return SpinOfferCards
