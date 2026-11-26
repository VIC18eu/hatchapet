--[[
	DNA machine panel: a glass capsule with a spinning DNA helix that flashes
	through rarity colours, then reveals the rolled pet with Buy / Skip.
	"Skip" declines and immediately spins again for a fast, addictive loop.

	- 2x / 3x Spin passes: a spin returns several offers, shown as cards side by
	  side, each with its own Buy button (Skip drops the ones left). A badge in the
	  top-left corner shows the pass (or opens it in the shop).
	- The odds row is always visible: its chips flash with the helix while spinning
	  and light up the rarities on offer.
	- Skip protection: skipping a Legendary+ offer asks for a confirmation, unless
	  turned off in the settings (gear button).
	- Auto spin (unlocked by joining the game's group, Config.Spin.GROUP_ID): spins
	  and skips on its own until an offer matches a rarity marked in the settings,
	  or a protected rarity shows up. It runs on the client only and never buys.
]]

local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local NumberFormat = require(Shared.Util.NumberFormat)
local PetMath = require(Shared.PetMath)
local Pets = require(Shared.Config.Pets)
local Rarities = require(Shared.Config.Rarities)
local Remotes = require(Shared.Remotes)
local Spin = require(Shared.Config.Spin)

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
local OVERLAY_Z_INDEX = 20
local WINDOW_SIZE = Vector2.new(600, 560)
-- Design width of window.content (UIManager pads windows by 14 px on each side).
local CONTENT_WIDTH = WINDOW_SIZE.X - 28
local CARD_GAP = 10
local MAX_CARD_WIDTH = 190
local CARD_HEIGHT = 290
local CARD_VIEWPORT_HEIGHT = 130
-- Ten rarities: two rows of five chips, one line of text each.
local ODDS_CHIP_SIZE = Vector2.new(108, 28)
local ODDS_COLUMNS = 5
local ODDS_GAP = 6
local SETTINGS_CHIP_SIZE = Vector2.new(104, 40)

type PanelState = "Idle" | "Spinning" | "Offer"
type Offer = { petId: string, price: number, isBought: boolean? }
type OfferCard = { frame: Frame, buyButton: TextButton, model: Model? }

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
local offersRow: Frame
local spinButton: TextButton
local autoButton: TextButton
local stopAutoButton: TextButton
local buyButton: TextButton
local skipButton: TextButton
-- Shown only when the revealed DNA costs more than the player has: the moment money is useful.
local needMoneyButton: TextButton
-- Top left: "3x SPIN" badge when a spin pass is owned, otherwise a shortcut to it.
local spinPassButton: TextButton
type OddsChip = { frame: Frame, label: TextLabel, stroke: UIStroke, scale: UIScale }
local oddsChips: { [string]: OddsChip } = {}
local settingsOverlay: Frame
local confirmOverlay: Frame
local confirmMessage: TextLabel
local revealModel: Model? = nil
local offerCards: { OfferCard } = {}
local currentOffers: { Offer } = {}
local isAutoSpinning = false
local isInGroup = false
local refreshSettingsOverlay: () -> () = function() end

local function getSettings()
	local state = StateController.get()
	local spinState = state and state.spin
	return if spinState and spinState.settings then spinState.settings else Spin.createDefaultSettings()
end

local function isMultiOffer(): boolean
	return #currentOffers > 1
end

local function getRemainingOffers(): { Offer }
	local remaining = {}
	for _, offer in currentOffers do
		if not offer.isBought then
			table.insert(remaining, offer)
		end
	end
	return remaining
end

-- Offers the skip protection guards (Legendary+ by default).
local function getProtectedOffers(): { Offer }
	local protected = {}
	if not getSettings().confirmRareSkip then
		return protected
	end
	for _, offer in getRemainingOffers() do
		if PetMath.getRarityOf(offer.petId).order >= Spin.CONFIRM_SKIP_MIN_RARITY_ORDER then
			table.insert(protected, offer)
		end
	end
	return protected
end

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

local function formatChance(chance: number): string
	local percent = chance * 100
	if percent >= 1 then
		return string.format("%.1f%%", percent)
	elseif percent >= 0.1 then
		return string.format("%.2f%%", percent)
	end
	-- Tiny chances (Mythic and up) read better as "1 in 2.5K" than as "0.00%".
	return `1/{NumberFormat.abbreviate(math.floor(1 / chance + 0.5))}`
end

local function buildOddsChips()
	for _, rarity in Rarities.List do
		local stroke = Components.stroke(2)
		local scale = Components.create("UIScale", {})
		local chip = Components.create("Frame", {
			Name = rarity.id,
			LayoutOrder = rarity.order,
			Parent = oddsRow,
		}, { Components.corner(8), stroke, scale })
		Components.applyRarityFill(chip, rarity)
		local label = Components.label({ Text = rarity.displayName, Size = UDim2.fromScale(0.92, 0.8), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Parent = chip })
		oddsChips[rarity.id] = { frame = chip, label = label, stroke = stroke, scale = scale }
	end
end

-- Chances follow the player's live luck (upgrades, passes, boosts, events).
local function updateOdds()
	local state = StateController.get()
	local chances = PetMath.getRarityChances(state and state.luckFactor or 1)
	for rarityId, chip in oddsChips do
		chip.label.Text = `{Rarities.ById[rarityId].displayName} {formatChance(chances[rarityId])}`
	end
end

-- Lights up the chips of `rarityIds` (the rarities on offer, or the one flashing in the
-- spin); the rest dim. nil resets every chip.
local function highlightOdds(rarityIds: { [string]: boolean }?)
	for rarityId, chip in oddsChips do
		local isLit = rarityIds ~= nil and rarityIds[rarityId] == true
		local isDim = rarityIds ~= nil and not isLit
		chip.stroke.Color = if isLit then Theme.WHITE else Theme.OUTLINE
		chip.stroke.Thickness = if isLit then 4 else 2
		chip.frame.BackgroundTransparency = if isDim then 0.35 else 0
		chip.label.TextTransparency = if isDim then 0.2 else 0
		chip.scale.Scale = if isLit then 1.1 else 1
	end
end

local function highlightOfferedRarities()
	local offered = {}
	for _, offer in currentOffers do
		if not offer.isBought then
			offered[PetMath.getRarityOf(offer.petId).id] = true
		end
	end
	highlightOdds(offered)
end

local function refreshSpinPassButton()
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

local BOTTOM_ROW_GAP = 10
-- Button name -> width, in order from left to right (the row is centred).
local BOTTOM_ROW_LAYOUTS = {
	Idle = { { "spin", 280 }, { "auto", 150 } },
	SingleOffer = { { "buy", 210 }, { "skip", 190 }, { "auto", 140 } },
	MultiOffer = { { "skip", 220 }, { "auto", 140 } },
}

local function layoutBottomRow(layout: { { any } })
	local buttons = { spin = spinButton, auto = autoButton, buy = buyButton, skip = skipButton }
	local totalWidth = BOTTOM_ROW_GAP * (#layout - 1)
	for _, entry in layout do
		totalWidth += entry[2]
	end
	local x = -totalWidth / 2
	for _, entry in layout do
		local button = buttons[entry[1]]
		button.AnchorPoint = Vector2.new(0, 1)
		button.Position = UDim2.new(0.5, x, 1, -4)
		button.Size = UDim2.fromOffset(entry[2], 76)
		x += entry[2] + BOTTOM_ROW_GAP
	end
end

--[[
	One place decides which controls show:
	  Idle      SPIN + AUTO
	  Spinning  "..." (or STOP AUTO while auto spinning)
	  Offer     BUY + SKIP + AUTO (single offer) or per-card BUY, then SKIP + AUTO
	            (several offers)
	The bottom row is laid out left to right from BOTTOM_ROW_LAYOUTS.
]]
local function setPanelState(newState: PanelState)
	panelState = newState
	local isOffer = newState == "Offer"
	local isMulti = isOffer and isMultiOffer()

	spinButton.Visible = not isOffer and not isAutoSpinning
	autoButton.Visible = newState ~= "Spinning" and not isAutoSpinning
	stopAutoButton.Visible = isAutoSpinning
	buyButton.Visible = isOffer and not isMulti and not isAutoSpinning
	skipButton.Visible = isOffer and not isAutoSpinning
	if not isAutoSpinning and newState ~= "Spinning" then
		local layoutKey = if not isOffer then "Idle" elseif isMulti then "MultiOffer" else "SingleOffer"
		layoutBottomRow(BOTTOM_ROW_LAYOUTS[layoutKey])
	end
	needMoneyButton.Visible = false
	spinPassButton.Visible = true
	Components.setButtonText(spinButton, if newState == "Spinning" then "..." else "SPIN!")

	capsule.Visible = not isMulti
	nameLabel.Visible = not isMulti
	rarityLabel.Visible = not isMulti
	infoLabel.Visible = not isMulti
	offersRow.Visible = isMulti
	helixContainer.Visible = not isOffer
	revealContainer.Visible = isOffer and not isMulti
	if not isOffer then
		highlightOdds(nil)
	end
	if not isOffer then
		nameLabel.Text = if newState == "Spinning" then "Spinning..." else "Spin for a DNA!"
		rarityLabel.Text = ""
		infoLabel.Text = if isAutoSpinning then "🤖 Auto spinning..." else "Free spins - only pay for the DNA you want"
		rarityLabel.TextColor3 = Theme.WHITE
	end
end

-- Re-colours the Buy buttons and toggles the "Need money?" shortcut from the live
-- balance, so offers react the moment money is collected or spent.
local function refreshOfferAffordability()
	if panelState ~= "Offer" then
		return
	end
	local money = StateController.getMoney()
	local cheapestMissing = math.huge
	for index, offer in currentOffers do
		local canAfford = offer.price <= money
		if not offer.isBought and not canAfford then
			cheapestMissing = math.min(cheapestMissing, offer.price - money)
		end
		local card = offerCards[index]
		if card and not offer.isBought then
			Components.setButtonColor(card.buyButton, if canAfford then Theme.GREEN else Theme.GREY)
		end
	end
	if not isMultiOffer() and currentOffers[1] then
		Components.setButtonColor(buyButton, if currentOffers[1].price <= money then Theme.GREEN else Theme.GREY)
	end
	local hasAffordable = false
	for _, offer in getRemainingOffers() do
		hasAffordable = hasAffordable or offer.price <= money
	end
	needMoneyButton.Visible = not hasAffordable and cheapestMissing < math.huge and not isAutoSpinning
	spinPassButton.Visible = not needMoneyButton.Visible
	if needMoneyButton.Visible then
		Components.setButtonText(needMoneyButton, `💰 Need {NumberFormat.money(cheapestMissing)}?`)
	end
end

local function markCardBought(card: OfferCard)
	Components.setButtonText(card.buyButton, "✔ BOUGHT")
	Components.setButtonColor(card.buyButton, Theme.GREY)
	card.frame.BackgroundTransparency = 0.4
end

local function buyOffer(index: number)
	local offer = currentOffers[index]
	if panelState ~= "Offer" or not offer or offer.isBought then
		return
	end
	local isOk, message = Remotes.getFunction("RespondToOffer"):InvokeServer(index)
	if not isOk then
		Notifications.toast(message or "Could not buy", "error")
		return
	end
	offer.isBought = true
	SoundController.play("Purchase")
	Notifications.toast(`🧬 {Pets.get(offer.petId).displayName} DNA is in your hand!`, "success", true)
	if #getRemainingOffers() == 0 then
		currentOffers = {}
		setPanelState("Idle")
		return
	end
	if offerCards[index] then
		markCardBought(offerCards[index])
	end
	highlightOfferedRarities()
	refreshOfferAffordability()
end

local function buildOfferCard(index: number, offer: Offer, cardWidth: number): OfferCard
	local species = Pets.get(offer.petId)
	local rarity = PetMath.getRarityOf(offer.petId)
	local frame = Components.create("Frame", {
		Name = `Offer{index}`,
		Size = UDim2.fromOffset(cardWidth, CARD_HEIGHT),
		LayoutOrder = index,
		BackgroundColor3 = Theme.darken(rarity.color, 0.55),
		Parent = offersRow,
	}, { Components.corner(24), Components.stroke(4, if rarity.isRainbow then Theme.WHITE else rarity.color) })

	local viewportHolder = Components.create("Frame", {
		Size = UDim2.new(1, -16, 0, CARD_VIEWPORT_HEIGHT),
		Position = UDim2.fromOffset(8, 8),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	local _, model = Components.petViewport(viewportHolder, offer.petId)

	Components.label({ Text = species.displayName, Size = UDim2.new(1, -12, 0, 28), Position = UDim2.new(0.5, 0, 0, CARD_VIEWPORT_HEIGHT + 10), AnchorPoint = Vector2.new(0.5, 0), Parent = frame })
	local rarityText = Components.label({ Text = rarity.displayName, Size = UDim2.new(1, -12, 0, 22), Position = UDim2.new(0.5, 0, 0, CARD_VIEWPORT_HEIGHT + 38), AnchorPoint = Vector2.new(0.5, 0), Parent = frame })
	Components.applyRarityColor(rarityText, rarity)
	Components.label({
		Text = `💰 {NumberFormat.moneyPerSecond(species.baseIncome)}  ⏳ {NumberFormat.duration(PetMath.getIncubationSeconds(offer.petId))}`,
		Size = UDim2.new(1, -12, 0, 18),
		Position = UDim2.new(0.5, 0, 0, CARD_VIEWPORT_HEIGHT + 62),
		AnchorPoint = Vector2.new(0.5, 0),
		Parent = frame,
	})

	local cardBuyButton = Components.button({
		text = `BUY {NumberFormat.money(offer.price)}`,
		color = Theme.GREEN,
		size = UDim2.new(1, -16, 0, 48),
		position = UDim2.new(0.5, 0, 1, -8),
		anchorPoint = Vector2.new(0.5, 1),
		parent = frame,
		onClick = function()
			task.spawn(buyOffer, index)
		end,
	})
	local card = { frame = frame, buyButton = cardBuyButton, model = model }
	if offer.isBought then
		markCardBought(card)
	end
	return card
end

local function showMultiOffers()
	Components.clearChildren(offersRow, { "UIListLayout" })
	table.clear(offerCards)
	local count = #currentOffers
	local cardWidth = math.min(MAX_CARD_WIDTH, math.floor((CONTENT_WIDTH - CARD_GAP * (count - 1)) / count))
	for index, offer in currentOffers do
		offerCards[index] = buildOfferCard(index, offer, cardWidth)
	end
	local bestOrder = 1
	for _, offer in currentOffers do
		bestOrder = math.max(bestOrder, PetMath.getRarityOf(offer.petId).order)
	end
	Components.popIn(offersRow)
	SoundController.playRevealChime(bestOrder)
end

local function showSingleOffer(offer: Offer)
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

local function showOffers(offers: { Offer })
	currentOffers = offers
	revealModel = nil
	if #offers > 1 then
		showMultiOffers()
	else
		showSingleOffer(offers[1])
	end
	setPanelState("Offer")
	highlightOfferedRarities()
	refreshOfferAffordability()
end

local function playSpin()
	if panelState == "Spinning" then
		return
	end
	setPanelState("Spinning")
	capsule.BackgroundColor3 = Theme.OUTLINE
	SoundController.play("SpinStart")

	local offers = nil
	local hasResponse = false
	task.spawn(function()
		offers = Remotes.getFunction("RequestSpin"):InvokeServer()
		hasResponse = true
	end)

	-- Speed up, flash random rarity colours, then slow down.
	local startedAt = os.clock()
	local flashAt = 0
	while os.clock() - startedAt < SPIN_DURATION or (not hasResponse and os.clock() - startedAt < SERVER_TIMEOUT) do
		local progress = math.min(1, (os.clock() - startedAt) / SPIN_DURATION)
		helixSpeed = SPIN_HELIX_SPEED * (1 - progress) + IDLE_HELIX_SPEED
		if os.clock() >= flashAt then
			local flashRarity = Rarities.List[math.random(1, #Rarities.List)]
			flashColor = flashRarity.color
			highlightOdds({ [flashRarity.id] = true })
			flashAt = os.clock() + 0.05 + progress * 0.2
			-- Ticks slow down with the helix, like a prize wheel.
			SoundController.play("SpinTick", { playbackSpeed = 1.9 - progress * 0.5 })
		end
		task.wait()
	end
	helixSpeed = IDLE_HELIX_SPEED
	flashColor = nil

	if type(offers) ~= "table" or #offers == 0 then
		currentOffers = {}
		setPanelState("Idle")
		return
	end
	showOffers(offers)
end

-- Drops the offers left and spins again (no confirmation: callers check first).
local function skipAndSpin()
	if panelState ~= "Offer" then
		return
	end
	currentOffers = {}
	task.spawn(function()
		Remotes.getFunction("RespondToOffer"):InvokeServer(false)
	end)
	playSpin()
end

-- Runs after the player confirms skipping protected offers (skip, or start auto spin).
local pendingSkipAction: (() -> ())? = nil

local function showSkipConfirmation(protected: { Offer }, onConfirmed: () -> ())
	pendingSkipAction = onConfirmed
	local names = {}
	for _, offer in protected do
		local rarity = PetMath.getRarityOf(offer.petId)
		table.insert(names, `<font color="#{rarity.color:ToHex()}">{rarity.displayName}</font> {Pets.get(offer.petId).displayName}`)
	end
	confirmMessage.Text = `Skip {table.concat(names, " and ")}?\nYou won't see this DNA again!`
	confirmOverlay.Visible = true
	Components.popIn(confirmOverlay)
end

local function runConfirmedSkip()
	confirmOverlay.Visible = false
	local action = pendingSkipAction
	pendingSkipAction = nil
	if action and panelState == "Offer" then
		task.spawn(action)
	end
end

-- Runs `action` (which drops the current offers) after the skip protection check.
local function guardSkip(action: () -> ())
	local protected = if panelState == "Offer" then getProtectedOffers() else {}
	if #protected > 0 then
		showSkipConfirmation(protected, action)
		return
	end
	action()
end

local function onSkip()
	if panelState ~= "Offer" then
		return
	end
	guardSkip(skipAndSpin)
end

-- Auto spin stops on a rarity the player marked, or on a protected one (never auto-skips it).
local function shouldAutoSpinStop(offers: { Offer }): boolean
	local settings = getSettings()
	for _, offer in offers do
		local rarity = PetMath.getRarityOf(offer.petId)
		if settings.autoSpinStopAt[rarity.id] then
			return true
		end
		if settings.confirmRareSkip and rarity.order >= Spin.CONFIRM_SKIP_MIN_RARITY_ORDER then
			return true
		end
	end
	return false
end

local function stopAutoSpin()
	if not isAutoSpinning then
		return
	end
	isAutoSpinning = false
	setPanelState(panelState)
	refreshOfferAffordability()
end

local function runAutoSpin()
	if isAutoSpinning or panelState == "Spinning" then
		return
	end
	isAutoSpinning = true
	setPanelState(panelState)
	while isAutoSpinning and UIManager.isOpen(PANEL_NAME) do
		if panelState == "Offer" then
			skipAndSpin()
		else
			playSpin()
		end
		if not isAutoSpinning then
			break
		end
		if panelState ~= "Offer" then
			Notifications.toast("Auto spin stopped.", "info")
			break
		end
		if shouldAutoSpinStop(currentOffers) then
			Notifications.toast("🤖 Auto spin found something good!", "success")
			break
		end
		task.wait(Spin.AUTO_SPIN_PAUSE_SECONDS)
	end
	isAutoSpinning = false
	setPanelState(panelState)
	refreshOfferAffordability()
end

local function onAutoClicked()
	if isInGroup then
		-- Starting from an offer skips it first, so the skip protection applies.
		guardSkip(function()
			task.spawn(runAutoSpin)
		end)
		return
	end
	Notifications.toast("Join our group to unlock Auto Spin!", "info")
	refreshSettingsOverlay()
	settingsOverlay.Visible = true
	Components.popIn(settingsOverlay)
end

local function checkGroupMembership()
	if Spin.GROUP_ID == 0 then
		isInGroup = false
		return
	end
	local isOk, isMember = pcall(Players.LocalPlayer.IsInGroupAsync, Players.LocalPlayer, Spin.GROUP_ID)
	isInGroup = isOk and isMember == true
	refreshSettingsOverlay()
end

local function promptJoinGroup()
	if Spin.GROUP_ID == 0 then
		Notifications.toast("Our group is coming soon!", "info")
		return
	end
	local isOk, status = pcall(GroupService.PromptJoinAsync, GroupService, Spin.GROUP_ID)
	if not isOk then
		Notifications.toast("Could not open the group prompt.", "error")
		return
	end
	if status == Enum.GroupMembershipStatus.Joined or status == Enum.GroupMembershipStatus.AlreadyMember then
		isInGroup = true
		Notifications.toast("🤖 Auto Spin unlocked! Thanks for joining!", "success")
	elseif status == Enum.GroupMembershipStatus.JoinRequestPending then
		Notifications.toast("Join request sent! Auto Spin unlocks once you're in.", "info")
	end
	refreshSettingsOverlay()
end

local function updateSetting(settingName: string, value: boolean, rarityId: string?)
	-- Optimistic: the snapshot that follows confirms it.
	local settings = getSettings()
	if settingName == "confirmRareSkip" then
		settings.confirmRareSkip = value
	elseif rarityId then
		settings.autoSpinStopAt[rarityId] = value
	end
	refreshSettingsOverlay()
	task.spawn(function()
		Remotes.getFunction("UpdateSpinSettings"):InvokeServer(settingName, value, rarityId)
	end)
end

local function createOverlay(name: string, size: UDim2): Frame
	return Components.create("Frame", {
		Name = name,
		Size = size,
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.PANEL,
		ZIndex = OVERLAY_Z_INDEX,
		Visible = false,
		Parent = window.content,
	}, { Components.corner(20), Components.stroke(4) })
end

local function buildSettingsOverlay()
	settingsOverlay = createOverlay("SpinSettings", UDim2.new(1, 0, 1, 0))

	Components.label({ Text = "⚙️ SPIN SETTINGS", Size = UDim2.new(1, -20, 0, 40), Position = UDim2.fromOffset(10, 8), TextColor3 = Theme.TEXT_DARK, Parent = settingsOverlay })

	Components.label({
		Text = `Ask before skipping {Rarities.List[Spin.CONFIRM_SKIP_MIN_RARITY_ORDER].displayName}+ DNA`,
		Size = UDim2.new(1, -170, 0, 30),
		Position = UDim2.fromOffset(16, 66),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.TEXT_DARK,
		Parent = settingsOverlay,
	})
	local confirmToggle = Components.button({ text = "ON", color = Theme.GREEN, size = UDim2.fromOffset(120, 44), position = UDim2.new(1, -16, 0, 59), anchorPoint = Vector2.new(1, 0), parent = settingsOverlay, onClick = function()
		updateSetting("confirmRareSkip", not getSettings().confirmRareSkip)
	end })

	Components.label({ Text = "🤖 AUTO SPIN stops on:", Size = UDim2.new(1, -32, 0, 30), Position = UDim2.fromOffset(16, 124), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Theme.TEXT_DARK, Parent = settingsOverlay })
	-- Two rows of five so every rarity name stays readable.
	local chipsGrid = Components.create("Frame", {
		Size = UDim2.new(1, -20, 0, 86),
		Position = UDim2.fromOffset(10, 160),
		BackgroundTransparency = 1,
		Parent = settingsOverlay,
	}, {
		Components.create("UIGridLayout", { CellSize = UDim2.fromOffset(SETTINGS_CHIP_SIZE.X, SETTINGS_CHIP_SIZE.Y), CellPadding = UDim2.fromOffset(6, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	local chips: { [string]: TextButton } = {}
	for _, rarity in Rarities.List do
		chips[rarity.id] = Components.button({ text = rarity.displayName, color = rarity.color, size = UDim2.fromOffset(SETTINGS_CHIP_SIZE.X, SETTINGS_CHIP_SIZE.Y), layoutOrder = rarity.order, parent = chipsGrid, onClick = function()
			updateSetting("autoSpinStopAt", not getSettings().autoSpinStopAt[rarity.id], rarity.id)
		end })
	end
	Components.label({
		Text = `{Rarities.List[Spin.CONFIRM_SKIP_MIN_RARITY_ORDER].displayName}+ always stops auto spin while "Ask before skipping" is ON.`,
		Size = UDim2.new(1, -32, 0, 22),
		Position = UDim2.fromOffset(16, 254),
		TextColor3 = Theme.TEXT_DARK,
		Parent = settingsOverlay,
	})

	local groupLabel = Components.label({ Text = "", Size = UDim2.new(1, -32, 0, 30), Position = UDim2.fromOffset(16, 290), TextColor3 = Theme.TEXT_DARK, Parent = settingsOverlay })
	local joinButton = Components.button({ text = "👥 JOIN GROUP", color = Theme.PURPLE, size = UDim2.fromOffset(240, 54), position = UDim2.new(0.5, 0, 0, 326), anchorPoint = Vector2.new(0.5, 0), parent = settingsOverlay, onClick = function()
		task.spawn(promptJoinGroup)
	end })

	Components.button({ text = "DONE", color = Theme.GREEN, size = UDim2.fromOffset(200, 60), position = UDim2.new(0.5, 0, 1, -10), anchorPoint = Vector2.new(0.5, 1), parent = settingsOverlay, onClick = function()
		settingsOverlay.Visible = false
	end })

	refreshSettingsOverlay = function()
		local settings = getSettings()
		Components.setButtonText(confirmToggle, if settings.confirmRareSkip then "ON" else "OFF")
		Components.setButtonColor(confirmToggle, if settings.confirmRareSkip then Theme.GREEN else Theme.GREY)
		for rarityId, chip in chips do
			local isOn = settings.autoSpinStopAt[rarityId] == true
			local rarity = Rarities.ById[rarityId]
			Components.setButtonColor(chip, if isOn then rarity.color else Theme.GREY)
			chip.BackgroundTransparency = if isOn then 0 else 0.3
		end
		if isInGroup then
			groupLabel.Text = "✔ Auto Spin unlocked - thanks for joining our group!"
		elseif Spin.GROUP_ID == 0 then
			groupLabel.Text = "Auto Spin unlocks for our group members (coming soon!)"
		else
			groupLabel.Text = "Join our group to unlock Auto Spin for free!"
		end
		joinButton.Visible = not isInGroup and Spin.GROUP_ID ~= 0
	end
	refreshSettingsOverlay()
end

local function buildConfirmOverlay()
	confirmOverlay = createOverlay("SkipConfirm", UDim2.fromOffset(500, 250))
	Components.label({ Text = "⚠️ ARE YOU SURE?", Size = UDim2.new(1, -20, 0, 40), Position = UDim2.fromOffset(10, 10), TextColor3 = Theme.RED, Parent = confirmOverlay })
	confirmMessage = Components.label({ Text = "", Size = UDim2.new(1, -30, 0, 70), Position = UDim2.fromOffset(15, 56), TextColor3 = Theme.TEXT_DARK, Parent = confirmOverlay })

	Components.button({ text = "KEEP IT", color = Theme.GREEN, size = UDim2.fromOffset(200, 60), position = UDim2.new(0.5, -8, 0, 136), anchorPoint = Vector2.new(1, 0), parent = confirmOverlay, onClick = function()
		confirmOverlay.Visible = false
		pendingSkipAction = nil
	end })
	Components.button({ text = "SKIP ANYWAY", color = Theme.RED, size = UDim2.fromOffset(200, 60), position = UDim2.new(0.5, 8, 0, 136), anchorPoint = Vector2.new(0, 0), parent = confirmOverlay, onClick = function()
		runConfirmedSkip()
	end })

	local dontAskButton = Components.create("TextButton", {
		Text = "Don't ask again",
		Font = Theme.FONT,
		TextSize = 18,
		TextColor3 = Theme.GREY,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(200, 30),
		Position = UDim2.new(0.5, 0, 1, -8),
		AnchorPoint = Vector2.new(0.5, 1),
		Parent = confirmOverlay,
	})
	dontAskButton.Activated:Connect(function()
		updateSetting("confirmRareSkip", false)
		confirmOverlay.Visible = false
		Notifications.toast("You can turn it back on in ⚙️ settings.", "info")
		runConfirmedSkip()
	end)
end

local function buildPanel()
	window = UIManager.createWindow({ name = PANEL_NAME, title = "DNA MACHINE", icon = "Dna", color = Theme.PINK, size = WINDOW_SIZE })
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

	-- Always visible (single and multi offers); highlighted chips grow a little.
	local oddsRows = math.ceil(#Rarities.List / ODDS_COLUMNS)
	oddsRow = Components.create("Frame", {
		Name = "Odds",
		Size = UDim2.new(1, 0, 0, oddsRows * ODDS_CHIP_SIZE.Y + (oddsRows - 1) * ODDS_GAP),
		Position = UDim2.fromOffset(0, 336),
		BackgroundTransparency = 1,
		Parent = content,
	}, {
		Components.create("UIGridLayout", {
			CellSize = UDim2.fromOffset(ODDS_CHIP_SIZE.X, ODDS_CHIP_SIZE.Y),
			CellPadding = UDim2.fromOffset(ODDS_GAP, ODDS_GAP),
			FillDirectionMaxCells = ODDS_COLUMNS,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})

	-- Several offers (2x / 3x Spin): cards side by side, below the top buttons.
	offersRow = Components.create("Frame", {
		Name = "Offers",
		Size = UDim2.new(1, 0, 0, CARD_HEIGHT),
		Position = UDim2.fromOffset(0, 48),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = content,
	}, {
		Components.create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, CARD_GAP), SortOrder = Enum.SortOrder.LayoutOrder }),
	})

	spinButton = Components.button({ text = "SPIN!", color = Theme.GREEN, size = UDim2.fromOffset(280, 76), position = UDim2.new(0.5, -221, 1, -4), anchorPoint = Vector2.new(0, 1), parent = content, onClick = function()
		task.spawn(playSpin)
	end })
	autoButton = Components.button({ text = "🤖 AUTO", color = Theme.PURPLE, size = UDim2.fromOffset(150, 76), position = UDim2.new(0.5, 221, 1, -4), anchorPoint = Vector2.new(1, 1), parent = content, onClick = onAutoClicked })
	stopAutoButton = Components.button({ text = "⏹ STOP AUTO", color = Theme.RED, size = UDim2.fromOffset(300, 76), position = UDim2.new(0.5, 0, 1, -4), anchorPoint = Vector2.new(0.5, 1), parent = content, onClick = stopAutoSpin })
	buyButton = Components.button({ text = "BUY", color = Theme.GREEN, size = UDim2.fromOffset(260, 76), position = UDim2.new(0.5, -8, 1, -4), anchorPoint = Vector2.new(1, 1), parent = content, onClick = function()
		task.spawn(buyOffer, 1)
	end })
	skipButton = Components.button({ text = "SKIP & SPIN", color = Theme.RED, size = UDim2.fromOffset(220, 76), position = UDim2.new(0.5, 8, 1, -4), anchorPoint = Vector2.new(0, 1), parent = content, onClick = function()
		task.spawn(onSkip)
	end })

	Components.button({ text = "📊 DETAILS", color = Theme.OUTLINE, size = UDim2.fromOffset(130, 36), position = UDim2.new(1, 0, 0, 4), anchorPoint = Vector2.new(1, 0), parent = content, onClick = function()
		OddsPanel.showDnaOdds("DNA Spin", 1)
	end })
	Components.button({ text = "⚙️", color = Theme.OUTLINE, size = UDim2.fromOffset(44, 36), position = UDim2.new(1, -138, 0, 4), anchorPoint = Vector2.new(1, 0), parent = content, onClick = function()
		refreshSettingsOverlay()
		settingsOverlay.Visible = not settingsOverlay.Visible
	end })
	needMoneyButton = Components.button({ text = "💰", color = Theme.ORANGE, size = UDim2.fromOffset(170, 44), position = UDim2.fromOffset(0, 4), parent = content, onClick = function()
		ShopPanel.openTab("Money")
	end })

	buildSettingsOverlay()
	buildConfirmOverlay()

	spinPassButton = Components.button({ text = "🎰", color = Theme.PURPLE, size = UDim2.fromOffset(168, 36), position = UDim2.fromOffset(0, 4), parent = content, onClick = function()
		local state = StateController.get()
		if not (state and state.spin and state.spin.offerCount > 1) then
			ShopPanel.openTab("Passes")
		end
	end })

	buildOddsChips()
	window.opened:connect(function()
		updateOdds()
		refreshSpinPassButton()
	end)
	window.closed:connect(function()
		isAutoSpinning = false
		settingsOverlay.Visible = false
		confirmOverlay.Visible = false
		pendingSkipAction = nil
	end)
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
	task.spawn(checkGroupMembership)
	WorldController.spinPromptTriggered:connect(function()
		UIManager.open(PANEL_NAME)
	end)
	StateController.changed:connect(function()
		if UIManager.isOpen(PANEL_NAME) then
			updateOdds()
			refreshSpinPassButton()
			if settingsOverlay.Visible then
				refreshSettingsOverlay()
			end
		end
	end)
	StateController.moneyChanged:connect(refreshOfferAffordability)

	local checkElapsed = 0
	RunService.RenderStepped:Connect(function(deltaTime)
		if not UIManager.isOpen(PANEL_NAME) then
			return
		end
		updateHelix(deltaTime)
		local spinAngle = CFrame.Angles(0, os.clock() * 1.2, 0)
		if revealModel and revealModel.Parent then
			revealModel:PivotTo(spinAngle)
		end
		for _, card in offerCards do
			if card.model and card.model.Parent then
				card.model:PivotTo(spinAngle)
			end
		end
		checkElapsed += deltaTime
		if checkElapsed > 0.5 then
			checkElapsed = 0
			closeWhenFarFromMachine()
		end
	end)
end

return SpinPanel
