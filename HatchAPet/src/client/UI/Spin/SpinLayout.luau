--[[
	SpinLayout: what the DNA machine window shows, and where.

	  top        spin pass badge (or "Need money?"), ⚙️ settings, 📊 DETAILS
	  middle     the capsule (helix, or the revealed pet) with its name, rarity and info,
	             or the offer cards when a spin returns several offers
	             the odds row (always visible)
	  bottom     SPIN / AUTO, BUY / SKIP, or STOP AUTO, centred left to right

	showState decides which controls show for the panel state; the spin flow itself lives
	in SpinPanel.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local NumberFormat = require(Shared.Util.NumberFormat)
local PetMath = require(Shared.PetMath)
local Pets = require(Shared.Config.Pets)

local Components = require(script.Parent.Parent.Components)
local OddsPanel = require(script.Parent.Parent.OddsPanel)
local ShopPanel = require(script.Parent.Parent.ShopPanel)
local SoundController = require(script.Parent.Parent.Parent.Controllers.SoundController)
local StateController = require(script.Parent.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Parent.Theme)
local SkipConfirm = require(script.Parent.SkipConfirm)
local SpinHelix = require(script.Parent.SpinHelix)
local SpinOdds = require(script.Parent.SpinOdds)
local SpinOfferCards = require(script.Parent.SpinOfferCards)
local SpinSession = require(script.Parent.SpinSession)
local SpinSettings = require(script.Parent.SpinSettings)

-- Design width of window.content (UIManager pads windows by 14 px on each side).
local CONTENT_WIDTH = 600 - 28
local ODDS_TOP = 336
local OFFER_CARDS_TOP = 48
local BOTTOM_BUTTON_HEIGHT = 76
local BOTTOM_ROW_GAP = 10
-- Button name -> width, in order from left to right (the row is centred).
local BOTTOM_ROW_LAYOUTS = {
	Idle = { { "spin", 280 }, { "auto", 150 } },
	SingleOffer = { { "buy", 210 }, { "skip", 190 }, { "auto", 140 } },
	MultiOffer = { { "skip", 220 }, { "auto", 140 } },
}

export type Actions = {
	spin: () -> (),
	auto: () -> (),
	stopAuto: () -> (),
	buy: (index: number) -> (),
	skip: () -> (),
}

local SpinLayout = {
	WINDOW_SIZE = Vector2.new(600, 560),
}

local capsule: Frame
local revealContainer: Frame
local nameLabel: TextLabel
local rarityLabel: TextLabel
local infoLabel: TextLabel
local spinButton: TextButton
local autoButton: TextButton
local stopAutoButton: TextButton
local buyButton: TextButton
local skipButton: TextButton
-- Shown only when no offer is affordable: the moment money is useful.
local needMoneyButton: TextButton
-- Top left: "3x SPIN" badge when a spin pass is owned, otherwise a shortcut to it.
local spinPassButton: TextButton
-- The pet revealed in the capsule (single offer), turned every frame.
local revealModel: Model? = nil

-- Building ------------------------------------------------------------------------------------

local function buildCapsule(content: Frame)
	capsule = Components.create("Frame", {
		Name = "Capsule",
		Size = UDim2.fromOffset(230, 230),
		Position = UDim2.new(0.5, 0, 0, 4),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = Theme.OUTLINE,
		Parent = content,
	}, { Components.corner(40), Components.stroke(5, Theme.CYAN) })
	SpinHelix.build(capsule)
	revealContainer = Components.create("Frame", { Name = "Reveal", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, Parent = capsule })

	nameLabel = Components.label({ Text = "", Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 240), Parent = content })
	rarityLabel = Components.label({ Text = "", Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 280), Parent = content })
	infoLabel = Components.label({ Text = "", Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(0, 312), TextColor3 = Theme.TEXT_DARK, Parent = content })
end

-- The bottom buttons start where the Idle layout puts them; showState lays them out.
local function bottomButton(content: Frame, text: string, color: Color3, width: number, xOffset: number, anchorX: number, onClick: () -> ()): TextButton
	return Components.button({
		text = text,
		color = color,
		size = UDim2.fromOffset(width, BOTTOM_BUTTON_HEIGHT),
		position = UDim2.new(0.5, xOffset, 1, -4),
		anchorPoint = Vector2.new(anchorX, 1),
		parent = content,
		onClick = onClick,
	})
end

local function buildBottomButtons(content: Frame, actions: Actions)
	spinButton = bottomButton(content, "SPIN!", Theme.GREEN, 280, -221, 0, function()
		task.spawn(actions.spin)
	end)
	autoButton = bottomButton(content, "🤖 AUTO", Theme.PURPLE, 150, 221, 1, actions.auto)
	stopAutoButton = bottomButton(content, "⏹ STOP AUTO", Theme.RED, 300, 0, 0.5, actions.stopAuto)
	buyButton = bottomButton(content, "BUY", Theme.GREEN, 260, -8, 1, function()
		task.spawn(actions.buy, 1)
	end)
	skipButton = bottomButton(content, "SKIP & SPIN", Theme.RED, 220, 8, 0, function()
		task.spawn(actions.skip)
	end)
end

local function buildTopButtons(content: Frame)
	Components.button({
		text = "📊 DETAILS",
		color = Theme.OUTLINE,
		size = UDim2.fromOffset(130, 36),
		position = UDim2.new(1, 0, 0, 4),
		anchorPoint = Vector2.new(1, 0),
		parent = content,
		onClick = function()
			OddsPanel.showDnaOdds("DNA Spin", 1)
		end,
	})
	Components.button({
		text = "⚙️",
		color = Theme.OUTLINE,
		size = UDim2.fromOffset(44, 36),
		position = UDim2.new(1, -138, 0, 4),
		anchorPoint = Vector2.new(1, 0),
		parent = content,
		onClick = SpinSettings.toggle,
	})
	needMoneyButton = Components.button({
		text = "💰",
		color = Theme.ORANGE,
		size = UDim2.fromOffset(170, 44),
		position = UDim2.fromOffset(0, 4),
		parent = content,
		onClick = function()
			ShopPanel.openTab("Money")
		end,
	})
end

local function hasSpinPass(): boolean
	local state = StateController.get()
	return state ~= nil and state.spin ~= nil and state.spin.offerCount > 1
end

-- Same spot as "Need money?": only one of the two shows at a time.
local function buildSpinPassButton(content: Frame)
	spinPassButton = Components.button({
		text = "🎰",
		color = Theme.PURPLE,
		size = UDim2.fromOffset(168, 36),
		position = UDim2.fromOffset(0, 4),
		parent = content,
		onClick = function()
			if not hasSpinPass() then
				ShopPanel.openTab("Passes")
			end
		end,
	})
end

-- Creates every control of the window's content (in drawing order).
function SpinLayout.build(content: Frame, actions: Actions)
	buildCapsule(content)
	SpinOdds.build(content, ODDS_TOP)
	SpinOfferCards.createRow(content, OFFER_CARDS_TOP, CONTENT_WIDTH)
	buildBottomButtons(content, actions)
	buildTopButtons(content)
	SpinSettings.build(content)
	SkipConfirm.build(content)
	buildSpinPassButton(content)
end

-- Panel state ---------------------------------------------------------------------------------

local function layoutBottomRow(layout: { { any } })
	local buttons = { spin = spinButton, auto = autoButton, buy = buyButton, skip = skipButton }
	local totalWidth = BOTTOM_ROW_GAP * (#layout - 1)
	for _, entry in layout do
		totalWidth += entry[2]
	end
	local x = -totalWidth / 2
	for _, entry in layout do
		local button, width = buttons[entry[1]], entry[2]
		button.AnchorPoint = Vector2.new(0, 1)
		button.Position = UDim2.new(0.5, x, 1, -4)
		button.Size = UDim2.fromOffset(width, BOTTOM_BUTTON_HEIGHT)
		x += width + BOTTOM_ROW_GAP
	end
end

local function showBottomRow(isOffer: boolean, isMulti: boolean)
	local panelState = SpinSession.panelState
	local isAutoSpinning = SpinSession.isAutoSpinning
	spinButton.Visible = not isOffer and not isAutoSpinning
	autoButton.Visible = panelState ~= "Spinning" and not isAutoSpinning
	stopAutoButton.Visible = isAutoSpinning
	buyButton.Visible = isOffer and not isMulti and not isAutoSpinning
	skipButton.Visible = isOffer and not isAutoSpinning
	if not isAutoSpinning and panelState ~= "Spinning" then
		local layoutKey = if not isOffer then "Idle" elseif isMulti then "MultiOffer" else "SingleOffer"
		layoutBottomRow(BOTTOM_ROW_LAYOUTS[layoutKey])
	end
	Components.setButtonText(spinButton, if panelState == "Spinning" then "..." else "SPIN!")
end

-- Several offers replace the capsule and its texts with the cards.
local function showMiddle(isOffer: boolean, isMulti: boolean)
	capsule.Visible = not isMulti
	nameLabel.Visible = not isMulti
	rarityLabel.Visible = not isMulti
	infoLabel.Visible = not isMulti
	SpinOfferCards.setVisible(isMulti)
	SpinHelix.setVisible(not isOffer)
	revealContainer.Visible = isOffer and not isMulti
end

-- "Spin for a DNA!" / "Spinning..." while there is no offer.
local function showNoOfferTexts()
	local isSpinning = SpinSession.panelState == "Spinning"
	nameLabel.Text = if isSpinning then "Spinning..." else "Spin for a DNA!"
	rarityLabel.Text = ""
	infoLabel.Text = if SpinSession.isAutoSpinning then "🤖 Auto spinning..." else "Free spins - only pay for the DNA you want"
	rarityLabel.TextColor3 = Theme.WHITE
end

--[[
	Shows the controls of SpinSession.panelState:
	  Idle      SPIN + AUTO
	  Spinning  "..." (or STOP AUTO while auto spinning)
	  Offer     BUY + SKIP + AUTO (single offer) or per-card BUY, then SKIP + AUTO
	            (several offers)
]]
function SpinLayout.showState()
	local isOffer = SpinSession.panelState == "Offer"
	local isMulti = isOffer and SpinSession.isMultiOffer()
	showBottomRow(isOffer, isMulti)
	needMoneyButton.Visible = false
	spinPassButton.Visible = true
	showMiddle(isOffer, isMulti)
	if not isOffer then
		SpinOdds.highlight(nil)
		showNoOfferTexts()
	end
	if SpinSession.panelState == "Spinning" then
		capsule.BackgroundColor3 = Theme.OUTLINE
	end
end

-- Offers ----------------------------------------------------------------------------------------

local function showSingleOffer(offer: SpinSession.Offer)
	local species = Pets.get(offer.petId)
	local rarity = PetMath.getRarityOf(offer.petId)

	Components.clearChildren(revealContainer)
	local _, model = Components.petViewport(revealContainer, offer.petId)
	revealModel = model
	capsule.BackgroundColor3 = Theme.darken(rarity.color, 0.55)

	nameLabel.Text = species.displayName
	rarityLabel.Text = rarity.displayName
	Components.applyRarityColor(rarityLabel, rarity)
	infoLabel.Text = `💰 {NumberFormat.moneyPerSecond(species.baseIncome)} base  •  ⏳ {NumberFormat.duration(PetMath.getIncubationSeconds(offer.petId))}`
	Components.setButtonText(buyButton, `BUY {NumberFormat.money(offer.price)}`)
	Components.popIn(capsule)
	SoundController.playRevealChime(rarity.order)
end

-- Reveals the offers: the pet in the capsule, or one card per offer.
function SpinLayout.showOffers(offers: { SpinSession.Offer }, onBuyCard: (index: number) -> ())
	revealModel = nil
	if #offers > 1 then
		SpinOfferCards.show(offers, onBuyCard)
	else
		showSingleOffer(offers[1])
	end
end

-- Re-colours the Buy buttons and toggles "Need money?" from the live balance, so offers
-- react the moment money is collected or spent.
function SpinLayout.showAffordability()
	if SpinSession.panelState ~= "Offer" then
		return
	end
	local money = StateController.getMoney()
	local offers = SpinSession.currentOffers
	local cheapestMissing = math.huge
	local hasAffordable = false
	for index, offer in offers do
		local canAfford = offer.price <= money
		if not offer.isBought then
			SpinOfferCards.showAffordable(index, canAfford)
			hasAffordable = hasAffordable or canAfford
			if not canAfford then
				cheapestMissing = math.min(cheapestMissing, offer.price - money)
			end
		end
	end
	if not SpinSession.isMultiOffer() and offers[1] then
		Components.setButtonColor(buyButton, if offers[1].price <= money then Theme.GREEN else Theme.GREY)
	end

	needMoneyButton.Visible = not hasAffordable and cheapestMissing < math.huge and not SpinSession.isAutoSpinning
	spinPassButton.Visible = not needMoneyButton.Visible
	if needMoneyButton.Visible then
		Components.setButtonText(needMoneyButton, `💰 Need {NumberFormat.money(cheapestMissing)}?`)
	end
end

-- "🎰 3x SPIN" with a spin pass, otherwise "🎰 GET 3x SPIN" (opens the pass in the shop).
function SpinLayout.refreshSpinPassButton()
	local state = StateController.get()
	local offerCount = if state and state.spin then state.spin.offerCount else 1
	if offerCount > 1 then
		Components.setButtonText(spinPassButton, `🎰 {offerCount}x SPIN`)
		Components.setButtonColor(spinPassButton, Theme.PURPLE)
	else
		Components.setButtonText(spinPassButton, "🎰 GET 3x SPIN")
		Components.setButtonColor(spinPassButton, Theme.PINK)
	end
end

-- Turns the revealed pets (capsule and cards) to `rotation`.
function SpinLayout.turnModels(rotation: CFrame)
	if revealModel and revealModel.Parent then
		revealModel:PivotTo(rotation)
	end
	SpinOfferCards.turnModels(rotation)
end

return SpinLayout
