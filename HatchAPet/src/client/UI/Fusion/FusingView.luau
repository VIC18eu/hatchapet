--[[
	FusingView: the fusion panel's view of a busy slot - both parents, the pet being made,
	a progress bar and countdown, with Cancel (pets back + partial refund) or Finish now
	(crystals) while it runs, and Collect once it is ready. Cancel and Finish now need a
	second tap.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Crystals = require(Shared.Config.Crystals)
local FusionConfig = require(Shared.Config.Fusion)
local NumberFormat = require(Shared.Util.NumberFormat)

local Components = require(script.Parent.Parent.Components)
local PanelWidgets = require(script.Parent.Parent.PanelWidgets)
local ShopPanel = require(script.Parent.Parent.ShopPanel)
local StateController = require(script.Parent.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Parent.Theme)
local FusionCards = require(script.Parent.FusionCards)
local FusionSession = require(script.Parent.FusionSession)

local ROW_HEIGHT = FusionCards.ROW_HEIGHT

local FusingView = {}

local fusionRow: Frame
local progressFill: Frame
local timerLabel: TextLabel
local actionButton: TextButton
local speedUpButton: TextButton
local noteLabel: TextLabel
-- The fusion drawn now, to skip rebuilding the same row.
local fusionSignature = ""

local function getSecondsLeft(fusion): number
	return fusion.readyAt - workspace:GetServerTimeNow()
end

-- Timer -----------------------------------------------------------------------------------------

local function showReady()
	timerLabel.Text = "✅ Your fusion is READY!"
	Components.setButtonText(actionButton, "COLLECT!")
	Components.setButtonColor(actionButton, Theme.GREEN)
	noteLabel.Text = "Collect it to meet your new pet!"
end

-- "⚡ FINISH NOW 💎 120" (orange "SURE?" once tapped, purple when not affordable).
local function showSpeedUpButton(secondsLeft: number)
	local price = Crystals.getFusionSpeedUpCost(secondsLeft)
	local isConfirming = FusionSession.speedUpConfirm:isArmed()
	local canAfford = StateController.getCrystals() >= price
	Components.setButtonText(speedUpButton, if isConfirming then `SURE? {Crystals.format(price)}` else `⚡ FINISH NOW  {Crystals.format(price)}`)
	Components.setButtonColor(speedUpButton, if isConfirming then Theme.ORANGE elseif canAfford then Theme.darken(Theme.CRYSTAL, 0.2) else Theme.PURPLE)
end

local function showRunning(fusion, secondsLeft: number, progress: number)
	showSpeedUpButton(secondsLeft)
	local refundRate = FusionConfig.CANCEL_REFUND_RATE
	local refund = math.floor((fusion.cost or 0) * refundRate)
	local isConfirming = FusionSession.actionConfirm:isArmed()
	timerLabel.Text = `⏳ {NumberFormat.duration(secondsLeft)} left  ({math.floor(progress * 100)}%)`
	Components.setButtonText(actionButton, if isConfirming then "SURE? CANCEL" else "CANCEL")
	Components.setButtonColor(actionButton, if isConfirming then Theme.ORANGE else Theme.RED)
	noteLabel.Text = `Cancelling gives your pets back and refunds {NumberFormat.money(refund)} ({math.floor(refundRate * 100)}% of the price).`
end

-- Updates the progress bar, countdown and buttons (twice a second while open).
function FusingView.refreshTimer()
	local fusion = FusionSession.getActive()
	if not fusion then
		return
	end
	local now = workspace:GetServerTimeNow()
	local secondsLeft = fusion.readyAt - now
	local total = math.max(1, fusion.readyAt - fusion.startedAt)
	local progress = math.clamp((now - fusion.startedAt) / total, 0, 1)
	local isReady = secondsLeft <= 0
	progressFill.Size = UDim2.fromScale(progress, 1)
	progressFill.BackgroundColor3 = if isReady then Theme.GREEN else FusionSession.getSlotColor(FusionSession.selectedSlot)
	speedUpButton.Visible = not isReady
	if isReady then
		showReady()
	else
		showRunning(fusion, secondsLeft, progress)
	end
end

-- Buttons ---------------------------------------------------------------------------------------

-- Collect when ready; otherwise Cancel (after a second tap).
local function onActionPressed()
	local fusion = FusionSession.getActive()
	if not fusion then
		return
	end
	local slot = FusionSession.selectedSlot
	if getSecondsLeft(fusion) <= 0 then
		FusionSession.invoke("ClaimFusion", slot)
		return
	end
	FusionSession.runAfterConfirm(FusionSession.actionConfirm, FusingView.refreshTimer, function()
		FusionSession.invoke("CancelFusion", slot)
	end)
end

-- Finish now with crystals (or open the crystal packs when short).
local function onSpeedUpPressed()
	local fusion = FusionSession.getActive()
	if not fusion then
		return
	end
	local price = Crystals.getFusionSpeedUpCost(getSecondsLeft(fusion))
	local balance = StateController.getCrystals()
	if balance < price then
		ShopPanel.openCrystals(price - balance)
		return
	end
	local slot = FusionSession.selectedSlot
	FusionSession.runAfterConfirm(FusionSession.speedUpConfirm, FusingView.refreshTimer, function()
		FusionSession.invoke("SpeedUpFusion", slot)
	end)
end

-- Public ----------------------------------------------------------------------------------------

function FusingView.build(view: Frame)
	fusionRow = Components.create("Frame", { Name = "Row", Size = UDim2.new(1, 0, 0, ROW_HEIGHT), BackgroundTransparency = 1, Parent = view })
	progressFill = PanelWidgets.progressBar(view, {
		size = UDim2.new(1, 0, 0, 30),
		position = UDim2.fromOffset(0, ROW_HEIGHT + 16),
		color = Theme.FUSION,
		progress = 0,
	})
	timerLabel = Components.label({ Text = "", Size = UDim2.new(1, 0, 0, 36), Position = UDim2.fromOffset(0, ROW_HEIGHT + 54), TextColor3 = Theme.TEXT_DARK, Parent = view })
	actionButton = Components.button({
		text = "CANCEL",
		color = Theme.RED,
		size = UDim2.fromOffset(300, 66),
		position = UDim2.new(0.5, -10, 0, ROW_HEIGHT + 100),
		anchorPoint = Vector2.new(1, 0),
		parent = view,
		onClick = onActionPressed,
	})
	speedUpButton = Components.button({
		text = "",
		color = Theme.CRYSTAL,
		size = UDim2.fromOffset(300, 66),
		position = UDim2.new(0.5, 10, 0, ROW_HEIGHT + 100),
		parent = view,
		onClick = onSpeedUpPressed,
	})
	noteLabel = Components.label({ Text = "", Size = UDim2.new(1, -40, 0, 24), Position = UDim2.new(0.5, 0, 0, ROW_HEIGHT + 178), AnchorPoint = Vector2.new(0.5, 0), TextColor3 = Theme.TEXT_DARK, Parent = view })
end

-- Draws the selected slot's fusion (rebuilt only when another fusion is shown) and its timer.
function FusingView.render(fusion)
	local signature = `{FusionSession.selectedSlot}:{fusion.startedAt}:{fusion.readyAt}`
	if signature ~= fusionSignature then
		fusionSignature = signature
		FusionSession.actionConfirm:reset()
		FusionCards.buildRow(fusionRow, fusion.parents[1], fusion.parents[2], fusion.result, { resultSymbol = "➜" })
	end
	FusingView.refreshTimer()
end

-- Forget what is drawn so the next render rebuilds it.
function FusingView.invalidate()
	fusionSignature = ""
end

return FusingView
