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

	This module runs the spin flow (spin, buy, skip, auto spin); the rest lives in UI/Spin:
	  SpinLayout      what the window shows for each state, and where
	  SpinHelix       the helix in the capsule
	  SpinOdds        the odds row
	  SpinOfferCards  the cards of several offers
	  SpinSettings    the settings overlay and the auto spin unlock (group)
	  SkipConfirm     the skip protection question
	  SpinSession     the state shared by all of them
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local PetMath = require(Shared.PetMath)
local Pets = require(Shared.Config.Pets)
local Rarities = require(Shared.Config.Rarities)
local Remotes = require(Shared.Remotes)
local Spin = require(Shared.Config.Spin)

local Notifications = require(script.Parent.Notifications)
local SoundController = require(script.Parent.Parent.Controllers.SoundController)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Theme)
local UIManager = require(script.Parent.UIManager)
local WorldController = require(script.Parent.Parent.Controllers.WorldController)
local SkipConfirm = require(script.Parent.Spin.SkipConfirm)
local SpinHelix = require(script.Parent.Spin.SpinHelix)
local SpinLayout = require(script.Parent.Spin.SpinLayout)
local SpinOdds = require(script.Parent.Spin.SpinOdds)
local SpinOfferCards = require(script.Parent.Spin.SpinOfferCards)
local SpinSession = require(script.Parent.Spin.SpinSession)
local SpinSettings = require(script.Parent.Spin.SpinSettings)

local PANEL_NAME = "Spin"
local SPIN_DURATION = 1.4
-- A spin keeps going (up to this long) while the server has not answered yet.
local SERVER_TIMEOUT = 5
-- Rarity flashes speed from every FLASH_INTERVAL to FLASH_INTERVAL + FLASH_SLOWDOWN seconds.
local FLASH_INTERVAL = 0.05
local FLASH_SLOWDOWN = 0.2
local MAX_DISTANCE_FROM_MACHINE = 28
local DISTANCE_CHECK_SECONDS = 0.5
local MODEL_TURN_SPEED = 1.2

local SpinPanel = {}

local function setPanelState(newState: SpinSession.PanelState)
	SpinSession.panelState = newState
	SpinLayout.showState()
end

local function highlightOfferedRarities()
	SpinOdds.highlight(SpinSession.getOfferedRarityIds())
end

-- Buying ----------------------------------------------------------------------------------------

local function buyOffer(index: number)
	local offer = SpinSession.currentOffers[index]
	if SpinSession.panelState ~= "Offer" or not offer or offer.isBought then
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
	if #SpinSession.getRemainingOffers() == 0 then
		SpinSession.currentOffers = {}
		setPanelState("Idle")
		return
	end
	SpinOfferCards.markBought(index)
	highlightOfferedRarities()
	SpinLayout.showAffordability()
end

-- Spinning --------------------------------------------------------------------------------------

local function showOffers(offers: { SpinSession.Offer })
	SpinSession.currentOffers = offers
	SpinLayout.showOffers(offers, buyOffer)
	setPanelState("Offer")
	highlightOfferedRarities()
	SpinLayout.showAffordability()
end

-- Flashes a random rarity on the helix and the odds row, with a tick that slows down with
-- the helix, like a prize wheel.
local function flashRandomRarity(progress: number)
	local rarity = Rarities.List[math.random(1, #Rarities.List)]
	SpinHelix.flash(rarity.color)
	SpinOdds.highlight({ [rarity.id] = true })
	SoundController.play("SpinTick", { playbackSpeed = 1.9 - progress * 0.5 })
end

-- Speeds the helix up, flashes rarity colours, then slows down; runs at least SPIN_DURATION
-- and keeps going while the server has not answered (up to SERVER_TIMEOUT).
local function animateSpin(hasResponse: () -> boolean)
	local startedAt = os.clock()
	local function getElapsed(): number
		return os.clock() - startedAt
	end
	local nextFlashAt = 0
	while getElapsed() < SPIN_DURATION or (not hasResponse() and getElapsed() < SERVER_TIMEOUT) do
		local progress = math.min(1, getElapsed() / SPIN_DURATION)
		SpinHelix.setSpinProgress(progress)
		if os.clock() >= nextFlashAt then
			flashRandomRarity(progress)
			nextFlashAt = os.clock() + FLASH_INTERVAL + progress * FLASH_SLOWDOWN
		end
		task.wait()
	end
	SpinHelix.settle()
end

local function playSpin()
	if SpinSession.panelState == "Spinning" then
		return
	end
	setPanelState("Spinning")
	SoundController.play("SpinStart")

	local offers = nil
	local hasResponse = false
	task.spawn(function()
		offers = Remotes.getFunction("RequestSpin"):InvokeServer()
		hasResponse = true
	end)
	animateSpin(function()
		return hasResponse
	end)

	if type(offers) ~= "table" or #offers == 0 then
		SpinSession.currentOffers = {}
		setPanelState("Idle")
		return
	end
	showOffers(offers)
end

-- Skipping --------------------------------------------------------------------------------------

-- Drops the offers left and spins again (no confirmation: callers check first).
local function skipAndSpin()
	if SpinSession.panelState ~= "Offer" then
		return
	end
	SpinSession.currentOffers = {}
	task.spawn(function()
		Remotes.getFunction("RespondToOffer"):InvokeServer(false)
	end)
	playSpin()
end

local function onSkip()
	if SpinSession.panelState ~= "Offer" then
		return
	end
	SkipConfirm.guard(skipAndSpin)
end

-- Auto spin -------------------------------------------------------------------------------------

-- Auto spin stops on a rarity the player marked, or on a protected one (never auto-skips it).
local function shouldAutoSpinStop(offers: { SpinSession.Offer }): boolean
	local settings = SpinSession.getSettings()
	for _, offer in offers do
		local rarity = PetMath.getRarityOf(offer.petId)
		if settings.autoSpinStopAt[rarity.id] or SpinSession.isProtected(offer, settings) then
			return true
		end
	end
	return false
end

local function setAutoSpinning(isAutoSpinning: boolean)
	SpinSession.isAutoSpinning = isAutoSpinning
	setPanelState(SpinSession.panelState)
end

local function stopAutoSpin()
	if not SpinSession.isAutoSpinning then
		return
	end
	setAutoSpinning(false)
	SpinLayout.showAffordability()
end

-- One auto spin step: skip the offers on screen (or spin from idle). Returns whether to go on.
local function autoSpinOnce(): boolean
	if SpinSession.panelState == "Offer" then
		skipAndSpin()
	else
		playSpin()
	end
	if not SpinSession.isAutoSpinning then
		return false
	end
	if SpinSession.panelState ~= "Offer" then
		Notifications.toast("Auto spin stopped.", "info")
		return false
	end
	if shouldAutoSpinStop(SpinSession.currentOffers) then
		Notifications.toast("🤖 Auto spin found something good!", "success")
		return false
	end
	return true
end

local function runAutoSpin()
	if SpinSession.isAutoSpinning or SpinSession.panelState == "Spinning" then
		return
	end
	setAutoSpinning(true)
	while SpinSession.isAutoSpinning and UIManager.isOpen(PANEL_NAME) do
		if not autoSpinOnce() then
			break
		end
		task.wait(Spin.AUTO_SPIN_PAUSE_SECONDS)
	end
	setAutoSpinning(false)
	SpinLayout.showAffordability()
end

local function onAutoClicked()
	if SpinSettings.isAutoSpinUnlocked() then
		-- Starting from an offer skips it first, so the skip protection applies.
		SkipConfirm.guard(function()
			task.spawn(runAutoSpin)
		end)
		return
	end
	Notifications.toast("Join our group to unlock Auto Spin!", "info")
	SpinSettings.open()
end

-- Lifecycle -------------------------------------------------------------------------------------

local function buildPanel()
	local window = UIManager.createWindow({ name = PANEL_NAME, title = "DNA MACHINE", icon = "Dna", color = Theme.PINK, size = SpinLayout.WINDOW_SIZE })
	SpinLayout.build(window.content, {
		spin = playSpin,
		auto = onAutoClicked,
		stopAuto = stopAutoSpin,
		buy = buyOffer,
		skip = onSkip,
	})
	window.opened:connect(function()
		SpinOdds.update()
		SpinLayout.refreshSpinPassButton()
	end)
	window.closed:connect(function()
		SpinSession.isAutoSpinning = false
		SpinSettings.close()
		SkipConfirm.dismiss()
	end)
	setPanelState("Idle")
end

local function refreshWhileOpen()
	if not UIManager.isOpen(PANEL_NAME) then
		return
	end
	SpinOdds.update()
	SpinLayout.refreshSpinPassButton()
	if SpinSettings.isOpen() then
		SpinSettings.refresh()
	end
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

-- Every frame while open: turn the helix and the revealed pets, and now and then check
-- that the player is still at the machine.
local function startAnimating()
	local checkElapsed = 0
	RunService.RenderStepped:Connect(function(deltaTime)
		if not UIManager.isOpen(PANEL_NAME) then
			return
		end
		SpinHelix.update(deltaTime)
		SpinLayout.turnModels(CFrame.Angles(0, os.clock() * MODEL_TURN_SPEED, 0))
		checkElapsed += deltaTime
		if checkElapsed > DISTANCE_CHECK_SECONDS then
			checkElapsed = 0
			closeWhenFarFromMachine()
		end
	end)
end

function SpinPanel.start()
	buildPanel()
	task.spawn(SpinSettings.checkGroupMembership)
	WorldController.spinPromptTriggered:connect(function()
		UIManager.open(PANEL_NAME)
	end)
	StateController.changed:connect(refreshWhileOpen)
	StateController.moneyChanged:connect(SpinLayout.showAffordability)
	startAnimating()
end

return SpinPanel
