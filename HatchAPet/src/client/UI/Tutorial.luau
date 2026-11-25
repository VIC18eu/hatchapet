--[[
	First-time tutorial that walks the player through the whole game loop.

	The current step is derived from the player's state every frame instead of being
	stored, so it survives rejoining and never gets out of sync:

	  1 Go to the DNA machine        -> trail + arrow to the machine
	  2 Spin and buy a DNA           -> pointing hand on SPIN / BUY
	  3 Put the DNA in an incubator  -> trail + arrow to a free incubator
	  4 Wait for it to hatch         -> countdown (the first hatch is fast)
	  5 Hatch the pet                -> trail + arrow to the incubator
	  6 Collect money at the pad     -> trail + arrow to the collect pad
	  then a recap of the loop; "LET'S GO!" finishes it and pays a small reward.

	World guidance (client-only, never replicated): a moving trail of glowing dots
	from the player to the target, a big bouncing arrow above it and a highlight.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Economy = require(Shared.Config.Economy)
local NumberFormat = require(Shared.Util.NumberFormat)
local Remotes = require(Shared.Remotes)

local Components = require(script.Parent.Components)
local Layout = require(script.Parent.Layout)
local SoundController = require(script.Parent.Parent.Controllers.SoundController)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Theme)
local UIManager = require(script.Parent.UIManager)
local WorldController = require(script.Parent.Parent.Controllers.WorldController)

local TOTAL_STEPS = 6
local STEP_REFRESH_SECONDS = 0.2
local TRAIL_DOT_COUNT = 12
local TRAIL_SPACING = 3.2
local TRAIL_SPEED = 9
local TRAIL_STOP_DISTANCE = 5
local ARROW_HEIGHT = 7
local ARROW_BOB = 1.2
local POINTER_SIZE = 72
local CARD_WIDTH = 600
local CARD_HEIGHT = 132
-- Narrow enough to leave the open panel's close button uncovered.
local CARD_COMPACT_WIDTH = 500
local CARD_COMPACT_HEIGHT = 74
local CARD_TOP = 10
-- Gap between the card and an open panel, which moves below the card.
local CARD_RESERVE_GAP = 8
-- The end-of-tutorial recap hides itself after this long.
local RECAP_SECONDS = 10
local GUIDE_COLOR = Color3.fromRGB(255, 220, 40)

type Step = {
	id: string,
	number: number?,
	title: string?,
	text: string?,
	target: BasePart?,
	pointAt: GuiObject?,
}

local Tutorial = {}

local localPlayer = Players.LocalPlayer
local hasEnded = false
local currentStep: Step? = nil
local lastStepId: string? = nil

local card: Frame
local cardScaler: UIScale
local stepLabel: TextLabel
local titleLabel: TextLabel
local textLabel: TextLabel
local pointer: TextLabel
local recap: Frame

local guideFolder: Folder
local trailDots: { BasePart } = {}
local arrowAnchor: BasePart
local arrowBillboard: BillboardGui
local highlight: Highlight

-- Helpers ---------------------------------------------------------------------------

local function isTouchOnly(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

local function pressText(): string
	return if isTouchOnly() then "TAP the button" else "press <b>[E]</b>"
end

local function findPlotPart(path: { string }): BasePart?
	local current: Instance? = WorldController.getOwnPlot()
	for _, name in path do
		current = current and current:FindFirstChild(name)
	end
	return if current and current:IsA("BasePart") then current else nil
end

local function getIncubatorBase(number: number?): BasePart?
	return if number then findPlotPart({ "Incubators", `Incubator{number}`, "Base" }) else nil
end

local function getFirstEmptyIncubator(state): number?
	for number = 1, Economy.INCUBATOR_MAX_COUNT do
		local key = tostring(number)
		if state.unlockedIncubators and state.unlockedIncubators[key] and not state.incubators[key] then
			return number
		end
	end
	return nil
end

-- Returns (readyNumber, incubatingNumber, incubatingReadyAt).
local function getIncubatorProgress(state): (number?, number?, number)
	local now = workspace:GetServerTimeNow()
	local incubatingNumber, incubatingReadyAt = nil, 0
	for key, slot in state.incubators do
		local number = tonumber(key)
		if now >= slot.readyAt then
			return number, nil, 0
		end
		incubatingNumber, incubatingReadyAt = number, slot.readyAt
	end
	return nil, incubatingNumber, incubatingReadyAt
end

local function findButton(path: { string }): GuiObject?
	local current: Instance? = localPlayer:FindFirstChild("PlayerGui")
	for _, name in path do
		current = current and current:FindFirstChild(name)
	end
	return if current and current:IsA("GuiObject") and current.Visible then current else nil
end

-- Step logic ------------------------------------------------------------------------

local function getStep(state): Step?
	if hasEnded or state.tutorialCompleted then
		return nil
	end

	local readyNumber, incubatingNumber, readyAt = getIncubatorProgress(state)
	if readyNumber then
		return {
			id = "Hatch",
			number = 5,
			title = "HATCH YOUR PET! 🐣",
			text = `It's ready! Go to the incubator and {pressText()} to hatch it!`,
			target = getIncubatorBase(readyNumber),
		}
	end
	if incubatingNumber then
		local remaining = math.max(0, readyAt - workspace:GetServerTimeNow())
		return {
			id = "Wait",
			number = 4,
			title = "YOUR PET IS GROWING... ⏳",
			text = `It hatches in <font color="#78FF5A">{NumberFormat.duration(remaining)}</font>. Stay close to the incubator!`,
			target = getIncubatorBase(incubatingNumber),
		}
	end
	if state.heldDna then
		return {
			id = "Insert",
			number = 3,
			title = "INCUBATE YOUR DNA 🥚",
			text = `Follow the arrow to the INCUBATOR and {pressText()} to put your DNA in.`,
			target = getIncubatorBase(getFirstEmptyIncubator(state)),
		}
	end
	if next(state.pets) ~= nil then
		if (state.stats and state.stats.MoneyCollected or 0) <= 0 then
			return {
				id = "Collect",
				number = 6,
				title = "COLLECT YOUR MONEY 💰",
				text = "Pets in your pen make money every second. Step on the <font color=\"#78FF5A\">GREEN PAD</font> to collect it!",
				target = findPlotPart({ "CollectPad" }),
			}
		end
		return { id = "Recap" }
	end
	if #state.dnaInventory > 0 then
		return {
			id = "HoldDna",
			number = 3,
			title = "HOLD YOUR DNA 🧬",
			text = "Open <b>Pets</b>, go to the <b>DNA</b> tab and press <b>HOLD</b>.",
			pointAt = findButton({ "Hud", "Menu", "Pets" }),
		}
	end
	if UIManager.isOpen("Spin") then
		local buyButton = findButton({ "Panels", "Spin", "Content", "BUY" })
		return {
			id = "Spin",
			number = 2,
			title = "SPIN, then BUY a pet you like! 🧬",
			text = "Press <b>SPIN!</b> Like the pet? Press <b>BUY</b>. If not, <b>SKIP & SPIN</b> again!",
			pointAt = buyButton or findButton({ "Panels", "Spin", "Content", "SPIN!" }),
		}
	end
	return {
		id = "GoToMachine",
		number = 1,
		title = "GET YOUR FIRST PET!",
		text = `Follow the arrow to the <font color="#FF3FA4">DNA MACHINE</font> and {pressText()}.`,
		target = findPlotPart({ "DnaMachine", "Body" }),
	}
end

-- World guide ---------------------------------------------------------------------------

local function createGuidePart(name: string, size: Vector3, shape: Enum.PartType): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Shape = shape
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = GUIDE_COLOR
	part.Transparency = 1
	part.Parent = guideFolder
	return part
end

local function buildWorldGuide()
	guideFolder = Instance.new("Folder")
	guideFolder.Name = "TutorialGuide"
	guideFolder.Parent = workspace

	for index = 1, TRAIL_DOT_COUNT do
		trailDots[index] = createGuidePart("TrailDot", Vector3.new(0.9, 0.9, 0.9), Enum.PartType.Ball)
	end

	arrowAnchor = createGuidePart("ArrowAnchor", Vector3.new(0.2, 0.2, 0.2), Enum.PartType.Block)
	arrowBillboard = Components.create("BillboardGui", {
		Name = "Arrow",
		Size = UDim2.fromOffset(110, 130),
		AlwaysOnTop = true,
		LightInfluence = 0,
		Enabled = false,
		Adornee = arrowAnchor,
		Parent = arrowAnchor,
	})
	Components.label({ Text = "⬇", Size = UDim2.fromScale(1, 0.8), TextColor3 = GUIDE_COLOR, Parent = arrowBillboard })
	Components.label({ Text = "HERE!", Size = UDim2.new(1, 0, 0.22, 0), Position = UDim2.fromScale(0, 0.78), Parent = arrowBillboard })

	highlight = Instance.new("Highlight")
	highlight.Name = "TutorialHighlight"
	highlight.FillColor = GUIDE_COLOR
	highlight.FillTransparency = 0.75
	highlight.OutlineColor = GUIDE_COLOR
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Enabled = false
	highlight.Parent = guideFolder
end

local function hideWorldGuide()
	for _, dot in trailDots do
		dot.Transparency = 1
	end
	arrowBillboard.Enabled = false
	highlight.Enabled = false
end

local function updateWorldGuide(target: BasePart?, now: number)
	local character = localPlayer.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not target or not target.Parent or not rootPart then
		hideWorldGuide()
		return
	end

	-- Bouncing arrow above the target, and a glow around its whole model.
	local topY = target.Position.Y + target.Size.Y / 2
	arrowAnchor.Position = Vector3.new(target.Position.X, topY + ARROW_HEIGHT + math.sin(now * 4) * ARROW_BOB, target.Position.Z)
	arrowBillboard.Enabled = true
	local targetModel = target.Parent
	highlight.Adornee = if targetModel and targetModel:IsA("Model") then targetModel else target
	highlight.FillTransparency = 0.7 + math.sin(now * 5) * 0.15
	highlight.Enabled = true

	-- Dots flow along the ground from the player towards the target.
	local from = rootPart.Position - Vector3.new(0, 2.4, 0)
	local to = Vector3.new(target.Position.X, from.Y, target.Position.Z)
	local delta = to - from
	local trailLength = math.min(delta.Magnitude - TRAIL_STOP_DISTANCE, TRAIL_DOT_COUNT * TRAIL_SPACING)
	if trailLength <= 1 then
		for _, dot in trailDots do
			dot.Transparency = 1
		end
		return
	end
	local direction = delta.Unit
	for index, dot in trailDots do
		local distance = (now * TRAIL_SPEED + (index - 1) * TRAIL_SPACING) % trailLength
		dot.Position = from + direction * distance
		-- Fade in at the player and out at the end of the trail.
		local edgeFade = math.min(distance, trailLength - distance) / 2
		dot.Transparency = 1 - math.clamp(edgeFade, 0, 1) * 0.85
	end
end

-- Screen UI ---------------------------------------------------------------------------

local function completeTutorial(wasSkipped: boolean)
	if hasEnded then
		return
	end
	hasEnded = true
	Remotes.getEvent("CompleteTutorial"):FireServer(wasSkipped)
	card.Visible = false
	pointer.Visible = false
	hideWorldGuide()
end

local function hideRecap()
	recap.Visible = false
end

--[[
	Collecting the first money closes the loop, so the tutorial ends right there
	(reward included). The recap only shows briefly and never blocks play.
]]
local function showRecap()
	completeTutorial(false)
	recap.Visible = true
	SoundController.play("TutorialStep")
	Components.popIn(recap)
	task.delay(RECAP_SECONDS, hideRecap)
end

local function buildCard(screenGui: ScreenGui)
	card = Components.create("Frame", {
		Name = "StepCard",
		Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT),
		Position = UDim2.new(0.5, 0, 0, CARD_TOP),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = Theme.OUTLINE,
		BackgroundTransparency = 0.1,
		Visible = false,
		Parent = screenGui,
	}, { Components.corner(18), Components.stroke(4, GUIDE_COLOR) })
	cardScaler = Components.adaptiveScale(card)

	stepLabel = Components.label({ Text = "", Size = UDim2.fromOffset(150, 24), Position = UDim2.fromOffset(16, 8), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = GUIDE_COLOR, Parent = card })
	titleLabel = Components.label({ Text = "", Size = UDim2.new(1, -120, 0, 38), Position = UDim2.fromOffset(16, 30), TextXAlignment = Enum.TextXAlignment.Left, Parent = card })
	textLabel = Components.label({ Text = "", Size = UDim2.new(1, -32, 0, 52), Position = UDim2.fromOffset(16, 72), TextXAlignment = Enum.TextXAlignment.Left, TextWrapped = true, Parent = card })

	Components.button({
		text = "Skip",
		color = Theme.GREY,
		size = UDim2.fromOffset(84, 32),
		position = UDim2.new(1, -10, 0, 8),
		anchorPoint = Vector2.new(1, 0),
		parent = card,
		onClick = function()
			completeTutorial(true)
		end,
	})
end

local function buildRecap(screenGui: ScreenGui)
	recap = Components.create("Frame", {
		Name = "Recap",
		Size = UDim2.fromOffset(720, 360),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.PANEL,
		Visible = false,
		Parent = screenGui,
	}, { Components.corner(24), Components.stroke(5, GUIDE_COLOR) })
	Components.adaptiveScale(recap)

	Components.label({ Text = "YOU GOT IT! 🎉", Size = UDim2.new(1, -40, 0, 56), Position = UDim2.fromOffset(20, 14), TextColor3 = Theme.YELLOW, Parent = recap })
	Components.label({ Text = "This is the game loop - repeat it to grow your zoo:", Size = UDim2.new(1, -40, 0, 28), Position = UDim2.fromOffset(20, 72), TextColor3 = Theme.TEXT_DARK, Parent = recap })

	local loopRow = Components.create("Frame", {
		Size = UDim2.new(1, -30, 0, 110),
		Position = UDim2.fromOffset(15, 110),
		BackgroundTransparency = 1,
		Parent = recap,
	}, {
		Components.create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local loopSteps = {
		{ icon = "🧬", text = "SPIN", color = Theme.PINK },
		{ icon = "🥚", text = "INCUBATE", color = Theme.CYAN },
		{ icon = "🐣", text = "HATCH", color = Theme.ORANGE },
		{ icon = "💰", text = "COLLECT", color = Theme.GREEN },
		{ icon = "⬆️", text = "UPGRADE", color = Theme.PURPLE },
	}
	for index, loopStep in loopSteps do
		local bubble = Components.create("Frame", {
			Size = UDim2.fromOffset(104, 104),
			BackgroundColor3 = loopStep.color,
			LayoutOrder = index * 2,
			Parent = loopRow,
		}, { Components.corner(20), Components.stroke(3), Components.verticalGradient(Theme.lighten(loopStep.color, 0.3), loopStep.color) })
		Components.create("TextLabel", { Text = loopStep.icon, BackgroundTransparency = 1, TextScaled = true, Size = UDim2.new(1, 0, 0, 58), Position = UDim2.fromOffset(0, 8), Parent = bubble })
		Components.label({ Text = loopStep.text, Size = UDim2.new(1, -8, 0, 26), Position = UDim2.fromOffset(4, 70), Parent = bubble })
		if index < #loopSteps then
			Components.label({ Text = "➜", Size = UDim2.fromOffset(26, 40), LayoutOrder = index * 2 + 1, TextColor3 = Theme.TEXT_DARK, Parent = loopRow })
		end
	end

	Components.label({
		Text = `<font color="#3CB31E">+{NumberFormat.money(Economy.TUTORIAL_REWARD_MONEY)} bonus!</font> Unlock more incubators and expand your pen to earn faster!`,
		Size = UDim2.new(1, -40, 0, 26),
		Position = UDim2.fromOffset(20, 228),
		TextColor3 = Theme.TEXT_DARK,
		Parent = recap,
	})
	Components.button({
		text = "LET'S GO!",
		color = Theme.GREEN,
		size = UDim2.fromOffset(320, 64),
		position = UDim2.new(0.5, 0, 1, -16),
		anchorPoint = Vector2.new(0.5, 1),
		parent = recap,
		onClick = hideRecap,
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

local function updatePointer(target: GuiObject?, now: number)
	if not target then
		pointer.Visible = false
		return
	end
	local bob = math.sin(now * 6) * 10
	local position = target.AbsolutePosition
	local size = target.AbsoluteSize
	pointer.Position = UDim2.fromOffset(position.X - 6 + bob, position.Y + size.Y / 2)
	pointer.Visible = true
end

local function showStep(nextStep: Step?)
	local step = nextStep
	if step and step.id == "Recap" then
		showRecap()
		step = nil
	end
	currentStep = step
	local stepId = step and step.id
	card.Visible = step ~= nil

	local reservedHeight = 0
	if step then
		-- With a panel open, only the title shows and the panel moves below the card.
		local isCompact = UIManager.isAnyOpen()
		card.Size = if isCompact
			then UDim2.fromOffset(CARD_COMPACT_WIDTH, CARD_COMPACT_HEIGHT)
			else UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT)
		textLabel.Visible = not isCompact
		stepLabel.Text = `STEP {step.number}/{TOTAL_STEPS}`
		titleLabel.Text = step.title or ""
		textLabel.Text = step.text or ""
		if isCompact then
			local cardScale = cardScaler:GetAttribute("TargetScale") or 1
			reservedHeight = CARD_TOP + CARD_COMPACT_HEIGHT * cardScale + CARD_RESERVE_GAP
		end
	end
	Layout.setReserve("Top", "Tutorial", reservedHeight)
	if stepId ~= lastStepId then
		lastStepId = stepId
		if step then
			SoundController.play("TutorialStep")
			Components.popIn(card)
		end
	end
end

-- Lifecycle ---------------------------------------------------------------------------

function Tutorial.start()
	local screenGui = Components.screenGui("Tutorial", 40)
	buildCard(screenGui)
	buildRecap(screenGui)
	buildPointer(screenGui)
	buildWorldGuide()

	local sinceRefresh = STEP_REFRESH_SECONDS
	RunService.Heartbeat:Connect(function(deltaTime)
		sinceRefresh += deltaTime
		if sinceRefresh >= STEP_REFRESH_SECONDS then
			sinceRefresh = 0
			local state = StateController.get()
			showStep(if state then getStep(state) else nil)
		end

		local now = os.clock()
		local step = currentStep
		if step then
			updateWorldGuide(step.target, now)
			updatePointer(step.pointAt, now)
		else
			hideWorldGuide()
			pointer.Visible = false
		end
	end)
end

return Tutorial
