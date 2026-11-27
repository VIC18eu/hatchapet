--[[
	OfferCards: the shop's offer card and the blocks the tabs are laid out with.

	A card has an icon, a title, a few text lines, a buy button and optionally: a ribbon
	(top left), a corner tag (top right), a "worth" note beside the buy button and a second
	button under it. Wide cards fill a row (icon left, button right); grid cards are tiles.
	Attention comes from presentation: a shine sweeps every card, icons bob and the buy
	button of a highlighted card pulses.
]]

local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Crystals = require(Shared.Config.Crystals)

local Components = require(script.Parent.Parent.Components)
local PanelWidgets = require(script.Parent.Parent.PanelWidgets)
local StateController = require(script.Parent.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Parent.Theme)
local UIManager = require(script.Parent.Parent.UIManager)
local ShopSession = require(script.Parent.ShopSession)

local GRID_CARD_SIZE = Vector2.new(200, 280)
local GRID_PADDING = 14
local WIDE_CARD_HEIGHT = 160

-- Left edge of the text column on wide cards: right of the icon.
local WIDE_TEXT_LEFT = 150

-- Where the text of a card goes (the buy button and tags are placed in their own helpers).
local WIDE_TEXT = {
	iconSize = 110,
	left = WIDE_TEXT_LEFT,
	width = UDim2.new(0.62, -WIDE_TEXT_LEFT, 0, 0), -- the right side belongs to the buttons
	titleTop = 18,
	titleHeight = 40,
	firstLineOffset = 40,
	lineSpacing = 28,
	lineHeight = 26,
	alignment = Enum.TextXAlignment.Left,
}
local GRID_TEXT = {
	iconSize = 84,
	left = 10,
	width = UDim2.new(1, -20, 0, 0),
	titleTop = 122, -- under the icon
	titleHeight = 28,
	firstLineOffset = 30,
	lineSpacing = 24,
	lineHeight = 22,
	alignment = Enum.TextXAlignment.Center,
}

local SHINE_TWEEN = TweenInfo.new(1.1, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut, -1, false, 2)
local BOB_TWEEN = TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
local PULSE_TWEEN = TweenInfo.new(0.6, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)

export type Tag = { text: string, color: Color3 }

export type SecondaryButton = { text: string, color: Color3, onClick: () -> () }

export type OfferCard = {
	layoutOrder: number,
	size: UDim2,
	color: Color3,
	icon: string,
	title: string,
	lines: { string },
	ribbon: Tag?,
	cornerTag: Tag?,
	priceText: string,
	priceColor: Color3?,
	worthText: string?,
	isHighlighted: boolean?,
	onBuy: (() -> ())?,
	-- A second button under the buy button (odds DETAILS, or the Robux alternative).
	secondary: SecondaryButton?,
}

local OfferCards = {}

-- Decorations -----------------------------------------------------------------------------------

local function addTag(parent: GuiObject, tag: Tag, position: UDim2, anchor: Vector2, rotation: number)
	local frame = Components.create("Frame", {
		Size = UDim2.fromOffset(0, 30),
		AutomaticSize = Enum.AutomaticSize.X,
		Position = position,
		AnchorPoint = anchor,
		Rotation = rotation,
		BackgroundColor3 = tag.color,
		ZIndex = 6,
		Parent = parent,
	}, { Components.corner(10), Components.stroke(3), Components.padding(5) })
	Components.label({ Text = tag.text, Size = UDim2.fromOffset(0, 20), AutomaticSize = Enum.AutomaticSize.X, TextScaled = false, TextSize = 18, ZIndex = 7, Parent = frame })
end

local function addShine(card: Frame)
	local shine = Components.create("Frame", {
		Name = "Shine",
		Size = UDim2.new(0, 70, 2, 0),
		Position = UDim2.new(-0.3, 0, -0.5, 0),
		Rotation = 20,
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.75,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = card,
	})
	TweenService:Create(shine, SHINE_TWEEN, { Position = UDim2.new(1.3, 0, -0.5, 0) }):Play()
end

local function pulse(guiObject: GuiObject)
	local scale = guiObject:FindFirstChild("PulseScale") or Components.create("UIScale", { Name = "PulseScale", Parent = guiObject })
	TweenService:Create(scale, PULSE_TWEEN, { Scale = 1.07 }):Play()
end

-- Card pieces -----------------------------------------------------------------------------------

local function createCardFrame(parent: Instance, options: OfferCard): Frame
	return Components.create("Frame", {
		Size = options.size,
		BackgroundColor3 = options.color,
		LayoutOrder = options.layoutOrder,
		ClipsDescendants = true,
		Parent = parent,
	}, {
		Components.corner(18),
		Components.stroke(if options.isHighlighted then 5 else 4, if options.isHighlighted then Theme.YELLOW else nil),
		Components.verticalGradient(Theme.lighten(options.color, 0.35), Theme.darken(options.color, 0.15)),
	})
end

local function addIcon(card: Frame, icon: string, isWide: boolean)
	local iconSize = if isWide then WIDE_TEXT.iconSize else GRID_TEXT.iconSize
	local iconLabel = Components.create("TextLabel", {
		Text = icon,
		BackgroundTransparency = 1,
		TextScaled = true,
		Size = UDim2.fromOffset(iconSize, iconSize),
		Position = if isWide then UDim2.new(0, 22, 0.5, 0) else UDim2.new(0.5, 0, 0, 34),
		AnchorPoint = if isWide then Vector2.new(0, 0.5) else Vector2.new(0.5, 0),
		ZIndex = 3,
		Parent = card,
	})
	TweenService:Create(iconLabel, BOB_TWEEN, { Position = iconLabel.Position - UDim2.fromOffset(0, 6) }):Play()
end

local function getLineTop(layout, index: number): number
	return layout.titleTop + layout.firstLineOffset + (index - 1) * layout.lineSpacing
end

local function addTitleAndLines(card: Frame, options: OfferCard, isWide: boolean)
	local layout = if isWide then WIDE_TEXT else GRID_TEXT
	Components.label({
		Text = options.title,
		Size = layout.width + UDim2.fromOffset(0, layout.titleHeight),
		Position = UDim2.fromOffset(layout.left, layout.titleTop),
		TextXAlignment = layout.alignment,
		ZIndex = 3,
		Parent = card,
	})
	for index, line in options.lines do
		Components.label({
			Text = line,
			Size = layout.width + UDim2.fromOffset(0, layout.lineHeight),
			Position = UDim2.fromOffset(layout.left, getLineTop(layout, index)),
			TextXAlignment = layout.alignment,
			TextWrapped = true,
			ZIndex = 3,
			Parent = card,
		})
	end
end

local function addBuyButton(card: Frame, options: OfferCard, isWide: boolean): TextButton
	local hasSecondary = options.secondary ~= nil
	local buyButton = Components.button({
		text = options.priceText,
		color = options.priceColor or Theme.GREEN,
		size = if isWide then UDim2.fromOffset(190, 64) else UDim2.new(1, -24, 0, 50),
		position = if isWide
			then UDim2.new(1, -20, 0.5, if hasSecondary then -18 else 0)
			else UDim2.new(0.5, 0, 1, if hasSecondary then -48 else -12),
		anchorPoint = if isWide then Vector2.new(1, 0.5) else Vector2.new(0.5, 1),
		parent = card,
		onClick = options.onBuy,
	})
	buyButton.ZIndex = 4
	if options.isHighlighted then
		pulse(buyButton)
	end
	return buyButton
end

-- Left of (wide) or above (grid) the buy button, so it never collides with the corner tag.
local function addWorthLabel(card: Frame, worthText: string, isWide: boolean, hasSecondary: boolean)
	Components.label({
		Text = worthText,
		Size = UDim2.fromOffset(130, 44),
		Position = if isWide
			then UDim2.new(1, -222, 0.5, if hasSecondary then -18 else 0)
			else UDim2.new(0.5, 0, 1, -106),
		AnchorPoint = if isWide then Vector2.new(1, 0.5) else Vector2.new(0.5, 0.5),
		TextXAlignment = if isWide then Enum.TextXAlignment.Right else Enum.TextXAlignment.Center,
		TextWrapped = true,
		ZIndex = 4,
		Parent = card,
	})
end

local function addSecondaryButton(card: Frame, secondary: SecondaryButton, isWide: boolean)
	local button = Components.button({
		text = secondary.text,
		color = secondary.color,
		size = if isWide then UDim2.fromOffset(190, 34) else UDim2.new(1, -24, 0, 30),
		position = if isWide then UDim2.new(1, -20, 0.5, 34) else UDim2.new(0.5, 0, 1, -12),
		anchorPoint = if isWide then Vector2.new(1, 0.5) else Vector2.new(0.5, 1),
		parent = card,
		onClick = secondary.onClick,
	})
	button.ZIndex = 4
end

local function addTags(card: Frame, options: OfferCard, isWide: boolean)
	if options.ribbon then
		addTag(card, options.ribbon, UDim2.fromOffset(10, 8), Vector2.zero, -4)
	end
	if options.cornerTag then
		-- Narrow grid cards have no room for two tags on one row: the corner tag becomes a
		-- sticker on the icon's lower corner instead.
		local cornerTop = if not isWide and options.ribbon then 86 else 8
		addTag(card, options.cornerTag, UDim2.new(1, -10, 0, cornerTop), Vector2.new(1, 0), 4)
	end
end

-- Public ---------------------------------------------------------------------------------------

--[[
	Where an extra label goes under the text of a wide card that has `lineCount` lines:
	its position and width (same column as the text).
]]
function OfferCards.getWideRowBelowText(lineCount: number): (UDim2, UDim2)
	return UDim2.fromOffset(WIDE_TEXT_LEFT, getLineTop(WIDE_TEXT, lineCount + 1)), WIDE_TEXT.width
end

function OfferCards.build(parent: Instance, options: OfferCard): (Frame, TextButton)
	local isWide = options.size.X.Scale > 0
	local card = createCardFrame(parent, options)
	addShine(card)
	addIcon(card, options.icon, isWide)
	addTitleAndLines(card, options, isWide)
	local buyButton = addBuyButton(card, options, isWide)
	if options.worthText then
		addWorthLabel(card, options.worthText, isWide, options.secondary ~= nil)
	end
	if options.secondary then
		addSecondaryButton(card, options.secondary, isWide)
	end
	addTags(card, options, isWide)
	return card, buyButton
end

-- The "📊 DETAILS" button of paid random items (shows the exact odds).
function OfferCards.detailsButton(onClick: () -> ()): SecondaryButton
	return { text = "📊 DETAILS", color = Theme.OUTLINE, onClick = onClick }
end

function OfferCards.wideSize(height: number?): UDim2
	return UDim2.new(1, -10, 0, height or WIDE_CARD_HEIGHT)
end

function OfferCards.gridCardSize(): UDim2
	return UDim2.fromOffset(GRID_CARD_SIZE.X, GRID_CARD_SIZE.Y)
end

-- Tab layout blocks -----------------------------------------------------------------------------

-- A block of grid cards inside the scrolling list (it grows with its cards).
function OfferCards.gridSection(order: number): Frame
	return Components.create("Frame", {
		Name = "Grid",
		Size = UDim2.new(1, -10, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = ShopSession.listView,
	}, {
		Components.create("UIGridLayout", {
			CellSize = OfferCards.gridCardSize(),
			CellPadding = UDim2.fromOffset(GRID_PADDING, GRID_PADDING),
			SortOrder = Enum.SortOrder.LayoutOrder,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
		}),
	})
end

function OfferCards.sectionTitle(order: number, text: string)
	Components.label({ Text = text, Size = UDim2.new(1, -10, 0, 32), TextColor3 = Theme.TEXT_DARK, LayoutOrder = order, Parent = ShopSession.listView })
end

-- "You have 💎 N" strip with a shortcut to earn crystals for free.
function OfferCards.balanceBar(order: number)
	local bar = PanelWidgets.card(ShopSession.listView, { color = Theme.darken(Theme.CRYSTAL, 0.35), layoutOrder = order, size = OfferCards.wideSize(56) })
	Components.label({
		Text = `You have <b>{Crystals.format(StateController.getCrystals())}</b>`,
		Size = UDim2.new(0.55, 0, 0, 36),
		Position = UDim2.new(0, 16, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = bar,
	})
	Components.button({
		text = "📜 FREE 💎 FROM QUESTS",
		color = Theme.YELLOW,
		size = UDim2.fromOffset(290, 42),
		position = UDim2.new(1, -8, 0.5, 0),
		anchorPoint = Vector2.new(1, 0.5),
		parent = bar,
		onClick = function()
			UIManager.open("Quests")
		end,
	})
end

-- A grey card explaining why a tab has nothing to offer here.
function OfferCards.unavailableNote(order: number, text: string)
	OfferCards.build(ShopSession.listView, {
		layoutOrder = order,
		size = OfferCards.wideSize(110),
		color = Theme.GREY,
		icon = "🌍",
		title = "Not available",
		lines = { text },
		priceText = "-",
		priceColor = Theme.GREY,
	})
end

return OfferCards
