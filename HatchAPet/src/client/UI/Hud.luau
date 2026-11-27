--[[
	Always-visible HUD: menu buttons, money + income, the crystal balance (tap it to buy
	more), held-DNA hint, and a right-hand column with the server event timer, playtime
	gift, music toggle and fusion timer.

	Two arrangements (Layout.isCompact):
	  wide    (PC)            menu column centre-left, wallet bottom-right
	  compact (phones/tablets, small windows)
	          menu tiles top-left, wallet bottom-right just left of the touch jump
	          button, so neither touch control (thumbstick bottom-left, jump
	          bottom-right) ever sits on top of the HUD
	Both keep the side column centre-right. Sizes are reference pixels (each piece's UIScale
	adapts them); margins from the screen edge are screen pixels.

	This module places the pieces and keeps them up to date; they live in UI/HudParts:
	  HudMenu         menu buttons per world, and their badges
	  HudWallet       money, income and crystals
	  HudSideColumn   event timer (+ tooltip), gift, music, fusion timer
	  HudSession      the ScreenGui, badges and next playtime gift they share
]]

local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local PetMath = require(Shared.PetMath)
local Pets = require(Shared.Config.Pets)

local Components = require(script.Parent.Components)
local Layout = require(script.Parent.Layout)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local UIManager = require(script.Parent.UIManager)
local HudMenu = require(script.Parent.HudParts.HudMenu)
local HudSession = require(script.Parent.HudParts.HudSession)
local HudSideColumn = require(script.Parent.HudParts.HudSideColumn)
local HudWallet = require(script.Parent.HudParts.HudWallet)

local HELD_HINT_SIZE = Vector2.new(620, 32)
local HELD_HINT_GAP = 4
local TIMER_REFRESH_SECONDS = 0.5

local Hud = {}

local menuFrame: Frame? = nil
local isCompactLayout: boolean? = nil
local heldHint: TextLabel

-- Held-DNA hint ---------------------------------------------------------------------------------

local function buildHeldHint()
	heldHint = Components.label({
		Name = "HeldHint",
		Text = "",
		Size = UDim2.fromOffset(HELD_HINT_SIZE.X, HELD_HINT_SIZE.Y),
		AnchorPoint = Vector2.new(0.5, 1),
		Visible = false,
		Parent = HudSession.screenGui,
	})
	Components.adaptiveScale(heldHint)
end

-- During the tutorial the Tutorial module gives all the directions instead.
local function refreshHeldHint(state)
	local heldDna = state.heldDna
	if not heldDna or not state.tutorialCompleted then
		heldHint.Visible = false
		return
	end
	local rarity = PetMath.getRarityOf(heldDna.petId)
	heldHint.Text = `🧬 Holding <font color="#{rarity.color:ToHex()}">{Pets.get(heldDna.petId).displayName}</font> DNA - put it in an incubator!`
	heldHint.Visible = true
end

-- Layout ----------------------------------------------------------------------------------------

local function rebuildMenu(isCompact: boolean)
	if menuFrame then
		menuFrame:Destroy()
	end
	menuFrame = HudMenu.build(isCompact)
	local state = StateController.get()
	if state then
		HudMenu.refreshBadges(state)
	end
end

-- Compact screens: windows open beside the menu (so it stays usable) and cover the rest of
-- the HUD, which is hidden meanwhile instead of peeking out behind them.
local function reserveRoomBesideMenu(isCompact: boolean)
	local menu = menuFrame :: Frame
	local menuScale = menu:FindFirstChildOfClass("UIScale")
	local menuRight = HudSession.EDGE + menu.Size.X.Offset * (if menuScale then menuScale.Scale else 1) + HudMenu.GAP
	Layout.setReserve("Left", "HudMenu", if isCompact then menuRight else 0)
	local isCoveredByWindow = isCompact and UIManager.isAnyOpen()
	HudSideColumn.setVisible(not isCoveredByWindow)
	HudWallet.setVisible(not isCoveredByWindow)
end

-- Places every HUD piece for the current screen; rebuilds the menu when the mode changes.
local function applyLayout()
	local isCompact = Layout.isCompact()
	if isCompact ~= isCompactLayout then
		isCompactLayout = isCompact
		rebuildMenu(isCompact)
	end
	local walletTop = HudWallet.place(isCompact)
	-- The held-DNA hint (bottom-centre) stays above the wallet's height, clear of it.
	heldHint.Position = UDim2.new(0.5, 0, 1, -(walletTop + HELD_HINT_GAP))
	reserveRoomBesideMenu(isCompact)
end

-- Updates ---------------------------------------------------------------------------------------

local function refreshTimers()
	HudSideColumn.refreshTimers()
	HudMenu.refreshShopBadge()
	HudSideColumn.refreshGift()
end

local function onStateChanged(state)
	HudMenu.refreshBadges(state)
	refreshHeldHint(state)
end

local function startTimers()
	local elapsed = 0
	RunService.Heartbeat:Connect(function(deltaTime)
		elapsed += deltaTime
		if elapsed >= TIMER_REFRESH_SECONDS then
			elapsed = 0
			refreshTimers()
		end
	end)
	refreshTimers()
end

function Hud.start()
	HudSession.screenGui = Components.screenGui("Hud", 1)
	HudWallet.build()
	HudSideColumn.build()
	buildHeldHint()
	applyLayout()
	Layout.changed:connect(applyLayout)
	UIManager.changed:connect(applyLayout)

	StateController.moneyChanged:connect(HudWallet.refresh)
	StateController.observe(onStateChanged)
	HudWallet.refresh()
	startTimers()
end

return Hud
