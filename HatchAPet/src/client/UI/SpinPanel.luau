--[[
	DNA machine panel: a glass capsule with a spinning DNA helix that flashes
	through rarity colours, then reveals the rolled pet with Buy / Skip.
	"Skip" declines and immediately spins again for a fast, addictive loop.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local NumberFormat = require(Shared.Util.NumberFormat)
local PetMath = require(Shared.PetMath)
local Pets = require(Shared.Config.Pets)
local Rarities = require(Shared.Config.Rarities)
local Remotes = require(Shared.Remotes)

local Components = require(script.Parent.Components)
local Notifications = require(script.Parent.Notifications)
local OddsPanel = require(script.Parent.OddsPanel)
local ShopPanel = require(script.Parent.ShopPanel)
local SoundController = require(script.Parent.Parent.Controllers.SoundController)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Theme)
local UIManager = require(script.Parent.UIManager)
local WorldController = require(script.Parent.Parent.Controllers.WorldController)

local PANEL_NAME = "Spin"
local HELIX_STEPS = 11
local HELIX_RADIUS = 62
local SPIN_DURATION = 1.4
local SERVER_TIMEOUT = 5
local MAX_DISTANCE_FROM_MACHINE = 28
local IDLE_HELIX_SPEED = 2
local SPIN_HELIX_SPEED = 22
local STRAND_COLORS = { Theme.CYAN, Theme.PINK }

type PanelState = "Idle" | "Spinning" | "Offer"

local SpinPanel = {}

local window
local panelState: PanelState = "Idle"
local helixDots: { { Frame } } = {}
local helixSpeed = IDLE_HELIX_SPEED
local helixPhase = 0
local flashColor: Color3? = nil
local capsule: Frame
local helixContainer: Frame
local revealContainer: Frame
local nameLabel: TextLabel
local rarityLabel: TextLabel
local infoLabel: TextLabel
local oddsRow: Frame
local spinButton: TextButton
local buyButton: TextButton
local skipButton: TextButton
-- Shown only when the revealed DNA costs more than the player has: the moment money is useful.
local needMoneyButton: TextButton
local revealModel: Model? = nil
local currentOffer: { petId: string, price: number }? = nil

local function buildHelix()
	helixContainer = Components.create("Frame", {
		Name = "Helix",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = capsule,
	})
	for step = 1, HELIX_STEPS do
		helixDots[step] = {}
		for strand = 1, 2 do
			helixDots[step][strand] = Components.create("Frame", {
				Size = UDim2.fromOffset(20, 20),
				AnchorPoint = Vector2.new(0.5, 0.5),
				BackgroundColor3 = STRAND_COLORS[strand],
				Parent = helixContainer,
			}, { Components.corner(10), Components.stroke(2) })
		end
	end
end

local function updateHelix(deltaTime: number)
	helixPhase += deltaTime * helixSpeed
	for step, pair in helixDots do
		local verticalScale = (step - 0.5) / HELIX_STEPS
		for strand, dot in pair do
			local angle = helixPhase + step * 0.55 + (strand - 1) * math.pi
			local depth = (math.cos(angle) + 1) / 2
			dot.Position = UDim2.new(0.5, math.sin(angle) * HELIX_RADIUS, verticalScale, 0)
			dot.Size = UDim2.fromOffset(12 + depth * 12, 12 + depth * 12)
			dot.ZIndex = if depth > 0.5 then 3 else 2
			dot.BackgroundColor3 = flashColor or STRAND_COLORS[strand]
		end
	end
end

local function updateOdds()
	local state = StateController.get()
	local chances = PetMath.getRarityChances(state and state.luckFactor or 1)
	Components.clearChildren(oddsRow, { "UIListLayout" })
	for _, rarity in Rarities.List do
		local chip = Components.create("Frame", {
			Size = UDim2.fromOffset(70, 40),
			BackgroundColor3 = if rarity.isRainbow then Theme.WHITE else rarity.color,
			LayoutOrder = rarity.order,
			Parent = oddsRow,
		}, { Components.corner(10), Components.stroke(2) })
		if rarity.isRainbow then
			Components.create("UIGradient", { Color = Theme.RAINBOW_SEQUENCE, Parent = chip })
		end
		local percent = chances[rarity.id] * 100
		local percentText = if percent >= 1 then string.format("%.1f%%", percent) else string.format("%.2f%%", percent)
		Components.label({ Text = `{rarity.displayName}\n{percentText}`, Size = UDim2.fromScale(0.92, 0.85), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Parent = chip })
	end
end

local function setPanelState(newState: PanelState)
	panelState = newState
	spinButton.Visible = newState ~= "Offer"
	buyButton.Visible = newState == "Offer"
	skipButton.Visible = newState == "Offer"
	needMoneyButton.Visible = false
	Components.setButtonText(spinButton, if newState == "Spinning" then "..." else "SPIN!")
	helixContainer.Visible = newState ~= "Offer"
	revealContainer.Visible = newState == "Offer"
	if newState ~= "Offer" then
		nameLabel.Text = if newState == "Spinning" then "Spinning..." else "Spin for a DNA!"
		rarityLabel.Text = ""
		infoLabel.Text = "Free spins - only pay for the DNA you want"
		rarityLabel.TextColor3 = Theme.WHITE
	end
end

-- Re-colours Buy and toggles the "Need money?" shortcut from the live balance, so the
-- offer reacts the moment money is collected or spent while the panel is open.
local function refreshOfferAffordability()
	if panelState ~= "Offer" or not currentOffer then
		return
	end
	local missingMoney = currentOffer.price - StateController.getMoney()
	local canAfford = missingMoney <= 0
	Components.setButtonColor(buyButton, if canAfford then Theme.GREEN else Theme.GREY)
	needMoneyButton.Visible = not canAfford
	if not canAfford then
		Components.setButtonText(needMoneyButton, `💰 Need {NumberFormat.money(missingMoney)}?`)
	end
end

local function showOffer(offer)
	currentOffer = offer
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
	setPanelState("Offer")
	refreshOfferAffordability()
	Components.popIn(capsule)
	SoundController.playRevealChime(rarity.order)
end

local function playSpin()
	if panelState == "Spinning" then
		return
	end
	setPanelState("Spinning")
	capsule.BackgroundColor3 = Theme.OUTLINE
	SoundController.play("SpinStart")

	local offer = nil
	local hasResponse = false
	task.spawn(function()
		offer = Remotes.getFunction("RequestSpin"):InvokeServer()
		hasResponse = true
	end)

	-- Speed up, flash random rarity colours, then slow down.
	local startedAt = os.clock()
	local flashAt = 0
	while os.clock() - startedAt < SPIN_DURATION or (not hasResponse and os.clock() - startedAt < SERVER_TIMEOUT) do
		local progress = math.min(1, (os.clock() - startedAt) / SPIN_DURATION)
		helixSpeed = SPIN_HELIX_SPEED * (1 - progress) + IDLE_HELIX_SPEED
		if os.clock() >= flashAt then
			flashColor = Rarities.List[math.random(1, #Rarities.List)].color
			flashAt = os.clock() + 0.05 + progress * 0.2
			-- Ticks slow down with the helix, like a prize wheel.
			SoundController.play("SpinTick", { playbackSpeed = 1.9 - progress * 0.5 })
		end
		task.wait()
	end
	helixSpeed = IDLE_HELIX_SPEED
	flashColor = nil

	if not offer then
		setPanelState("Idle")
		return
	end
	showOffer(offer)
end

local function onBuy()
	if panelState ~= "Offer" or not currentOffer then
		return
	end
	local isOk, message = Remotes.getFunction("RespondToOffer"):InvokeServer(true)
	if isOk then
		SoundController.play("Purchase")
		Notifications.toast(`🧬 {Pets.get(currentOffer.petId).displayName} DNA is in your hand!`, "success", true)
		currentOffer = nil
		setPanelState("Idle")
	else
		Notifications.toast(message or "Could not buy", "error")
	end
end

local function onSkip()
	if panelState ~= "Offer" then
		return
	end
	currentOffer = nil
	task.spawn(function()
		Remotes.getFunction("RespondToOffer"):InvokeServer(false)
	end)
	playSpin()
end

local function buildPanel()
	window = UIManager.createWindow({ name = PANEL_NAME, title = "DNA MACHINE", icon = "Dna", color = Theme.PINK, size = Vector2.new(600, 560) })
	local content = window.content

	capsule = Components.create("Frame", {
		Name = "Capsule",
		Size = UDim2.fromOffset(230, 230),
		Position = UDim2.new(0.5, 0, 0, 4),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = Theme.OUTLINE,
		Parent = content,
	}, { Components.corner(40), Components.stroke(5, Theme.CYAN) })
	buildHelix()
	revealContainer = Components.create("Frame", { Name = "Reveal", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false, Parent = capsule })

	nameLabel = Components.label({ Text = "", Size = UDim2.new(1, 0, 0, 40), Position = UDim2.fromOffset(0, 240), Parent = content })
	rarityLabel = Components.label({ Text = "", Size = UDim2.new(1, 0, 0, 30), Position = UDim2.fromOffset(0, 280), Parent = content })
	infoLabel = Components.label({ Text = "", Size = UDim2.new(1, 0, 0, 24), Position = UDim2.fromOffset(0, 312), TextColor3 = Theme.TEXT_DARK, Parent = content })

	oddsRow = Components.create("Frame", {
		Size = UDim2.new(1, 0, 0, 40),
		Position = UDim2.fromOffset(0, 344),
		BackgroundTransparency = 1,
		Parent = content,
	}, {
		Components.create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
	})

	spinButton = Components.button({ text = "SPIN!", color = Theme.GREEN, size = UDim2.fromOffset(300, 76), position = UDim2.new(0.5, 0, 1, -4), anchorPoint = Vector2.new(0.5, 1), parent = content, onClick = function()
		task.spawn(playSpin)
	end })
	buyButton = Components.button({ text = "BUY", color = Theme.GREEN, size = UDim2.fromOffset(260, 76), position = UDim2.new(0.5, -8, 1, -4), anchorPoint = Vector2.new(1, 1), parent = content, onClick = function()
		task.spawn(onBuy)
	end })
	skipButton = Components.button({ text = "SKIP & SPIN", color = Theme.RED, size = UDim2.fromOffset(220, 76), position = UDim2.new(0.5, 8, 1, -4), anchorPoint = Vector2.new(0, 1), parent = content, onClick = function()
		task.spawn(onSkip)
	end })

	Components.button({ text = "📊 DETAILS", color = Theme.OUTLINE, size = UDim2.fromOffset(130, 36), position = UDim2.new(1, 0, 0, 4), anchorPoint = Vector2.new(1, 0), parent = content, onClick = function()
		OddsPanel.showDnaOdds("DNA Spin", 1)
	end })
	needMoneyButton = Components.button({ text = "💰", color = Theme.ORANGE, size = UDim2.fromOffset(170, 44), position = UDim2.fromOffset(0, 4), parent = content, onClick = function()
		ShopPanel.openTab("Money")
	end })

	window.opened:connect(updateOdds)
	setPanelState("Idle")
end

local function closeWhenFarFromMachine()
	local character = Players.LocalPlayer.Character
	local machinePosition = WorldController.getOwnMachinePosition()
	if not character or not machinePosition then
		return
	end
	local distance = (character:GetPivot().Position - machinePosition).Magnitude
	if distance > MAX_DISTANCE_FROM_MACHINE then
		UIManager.close(PANEL_NAME)
	end
end

function SpinPanel.start()
	buildPanel()
	WorldController.spinPromptTriggered:connect(function()
		UIManager.open(PANEL_NAME)
	end)
	StateController.changed:connect(function()
		if UIManager.isOpen(PANEL_NAME) then
			updateOdds()
		end
	end)
	StateController.moneyChanged:connect(refreshOfferAffordability)

	local checkElapsed = 0
	RunService.RenderStepped:Connect(function(deltaTime)
		if not UIManager.isOpen(PANEL_NAME) then
			return
		end
		updateHelix(deltaTime)
		if revealModel and revealModel.Parent then
			revealModel:PivotTo(CFrame.Angles(0, os.clock() * 1.2, 0))
		end
		checkElapsed += deltaTime
		if checkElapsed > 0.5 then
			checkElapsed = 0
			closeWhenFarFromMachine()
		end
	end)
end

return SpinPanel
