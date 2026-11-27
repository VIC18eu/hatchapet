--[[
	TutorialCard: the step card at the top of the screen ("STEP 2/6", title, what to do,
	Skip) and the pointing hand 👉 next to the button a step points at.

	With a panel open the card shrinks to its title, and the panel moves below it (the card
	reserves the top of the screen through Layout).
]]

local Components = require(script.Parent.Parent.Components)
local Layout = require(script.Parent.Parent.Layout)
local Theme = require(script.Parent.Parent.Theme)
local UIManager = require(script.Parent.Parent.UIManager)
local TutorialSteps = require(script.Parent.TutorialSteps)
local WorldGuide = require(script.Parent.WorldGuide)

local CARD_WIDTH = 600
local CARD_HEIGHT = 132
-- Narrow enough to leave the open panel's close button uncovered.
local CARD_COMPACT_WIDTH = 500
local CARD_COMPACT_HEIGHT = 74
local CARD_TOP = 10
-- Gap between the card and an open panel, which moves below the card.
local CARD_RESERVE_GAP = 8
local POINTER_SIZE = 72
local POINTER_BOB = 10

local TutorialCard = {}

local card: Frame
local cardScaler: UIScale
local stepLabel: TextLabel
local titleLabel: TextLabel
local textLabel: TextLabel
local pointer: TextLabel

-- Building ---------------------------------------------------------------------------------------

local function buildCard(screenGui: ScreenGui, onSkip: () -> ())
	card = Components.create("Frame", {
		Name = "StepCard",
		Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT),
		Position = UDim2.new(0.5, 0, 0, CARD_TOP),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = Theme.OUTLINE,
		BackgroundTransparency = 0.1,
		Visible = false,
		Parent = screenGui,
	}, { Components.corner(18), Components.stroke(4, WorldGuide.COLOR) })
	cardScaler = Components.adaptiveScale(card)

	stepLabel = Components.label({ Text = "", Size = UDim2.fromOffset(150, 24), Position = UDim2.fromOffset(16, 8), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = WorldGuide.COLOR, Parent = card })
	titleLabel = Components.label({ Text = "", Size = UDim2.new(1, -120, 0, 38), Position = UDim2.fromOffset(16, 30), TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
	textLabel = Components.label({ Text = "", Size = UDim2.new(1, -32, 0, 52), Position = UDim2.fromOffset(16, 72), TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true, Parent = card })

	Components.button({
		text = "Skip",
		color = Theme.GREY,
		size = UDim2.fromOffset(84, 32),
		position = UDim2.new(1, -10, 0, 8),
		anchorPoint = Vector2.new(1, 0),
		parent = card,
		onClick = onSkip,
	})
end

local function buildPointer(screenGui: ScreenGui)
	pointer = Components.create("TextLabel", {
		Name = "Pointer",
		Text = "👉",
		BackgroundTransparency = 1,
		TextScaled = true,
		Size = UDim2.fromOffset(POINTER_SIZE, POINTER_SIZE),
		AnchorPoint = Vector2.new(1, 0.5),
		Visible = false,
		ZIndex = 10,
		Parent = screenGui,
	})
end

-- `onSkip()` runs when the player presses Skip. The pointer (ZIndex 10) draws above the rest.
function TutorialCard.build(screenGui: ScreenGui, onSkip: () -> ())
	buildCard(screenGui, onSkip)
	buildPointer(screenGui)
end

-- Card -------------------------------------------------------------------------------------------

-- Fills the card for `step` and returns the screen height it covers while a panel is open.
local function fillCard(step: TutorialSteps.Step): number
	-- With a panel open, only the title shows and the panel moves below the card.
	local isPanelOpen = UIManager.isAnyOpen()
	card.Size = if isPanelOpen then UDim2.fromOffset(CARD_COMPACT_WIDTH, CARD_COMPACT_HEIGHT) else UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT)
	textLabel.Visible = not isPanelOpen
	stepLabel.Text = `STEP {step.number}/{TutorialSteps.TOTAL}`
	titleLabel.Text = step.title or ""
	textLabel.Text = step.text or ""
	if not isPanelOpen then
		return 0
	end
	local cardScale = cardScaler:GetAttribute("TargetScale") or 1
	return CARD_TOP + CARD_COMPACT_HEIGHT * cardScale + CARD_RESERVE_GAP
end

-- Shows `step` on the card (nil hides it) and reserves the screen top it covers.
function TutorialCard.show(step: TutorialSteps.Step?)
	card.Visible = step ~= nil
	local reservedHeight = if step then fillCard(step) else 0
	Layout.setReserve("Top", "Tutorial", reservedHeight)
end

function TutorialCard.popIn()
	Components.popIn(card)
end

function TutorialCard.hide()
	card.Visible = false
	pointer.Visible = false
end

-- Pointer ----------------------------------------------------------------------------------------

-- Bobs the hand just left of `target` (called every frame); hides it without a target.
function TutorialCard.updatePointer(target: GuiObject?, now: number)
	if not target then
		pointer.Visible = false
		return
	end
	local bob = math.sin(now * 6) * POINTER_BOB
	local position = target.AbsolutePosition
	local size = target.AbsoluteSize
	pointer.Position = UDim2.fromOffset(position.X - 6 + bob, position.Y + size.Y / 2)
	pointer.Visible = true
end

return table.freeze(TutorialCard)
