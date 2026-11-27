--[[
	Fusion Machine panel (opened at the machine in the hub).

	Pick view:   choose two pets (pen or inventory), see the EXACT pet they will become
	             (same shared maths as the server), its income, price and time, then fuse
	             with a two-step confirm.
	Fusing view: both parents, the pet being made, a progress bar and countdown, with
	             Cancel (pets back + partial refund), Finish now (crystals) or Collect
	             when it is ready.
	Locked view: what a slot is and how to unlock it (crystals or Robux).

	A bar on top shows the machine's slots (one per ring of orbs, in the ring's colour):
	each runs its own fusion, so up to three can run at once.

	This module builds the window and shows the view of the selected slot; the rest lives
	in UI/Fusion:
	  SlotBar, PickView, FusingView, LockedView   the slot bar and the three views
	  FusionCards     parent, result and pick cards
	  FusionText      result texts (modifiers, mutations, ability, lineage)
	  FusionSession   selected slot and pets, confirmations, server calls
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Components = require(script.Parent.Components)
local FusionController = require(script.Parent.Parent.Controllers.FusionController)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Theme)
local UIManager = require(script.Parent.UIManager)
local FusingView = require(script.Parent.Fusion.FusingView)
local FusionSession = require(script.Parent.Fusion.FusionSession)
local LockedView = require(script.Parent.Fusion.LockedView)
local PickView = require(script.Parent.Fusion.PickView)
local SlotBar = require(script.Parent.Fusion.SlotBar)

local PANEL_NAME = "Fusion"
local WINDOW_SIZE = Vector2.new(880, 640)
local VIEW_TOP = SlotBar.HEIGHT + 10
local MAX_DISTANCE_FROM_MACHINE = 40
local TIMER_REFRESH_SECONDS = 0.5

local FusionPanel = {}

local pickView: Frame
local fusingView: Frame
local lockedView: Frame

-- Shows the selected slot: locked, fusing, or free (pick two pets).
function FusionPanel.refresh()
	if not UIManager.isOpen(PANEL_NAME) then
		return
	end
	local state = StateController.get()
	if not state then
		return
	end
	SlotBar.refresh()
	local isLocked = not FusionSession.isSlotUnlocked(FusionSession.selectedSlot)
	local fusion = FusionSession.getActive()
	lockedView.Visible = isLocked
	pickView.Visible = not isLocked and fusion == nil
	fusingView.Visible = not isLocked and fusion ~= nil
	if isLocked then
		LockedView.refresh()
	elseif fusion then
		PickView.invalidate()
		FusingView.render(fusion)
	else
		FusingView.invalidate()
		PickView.render(state)
	end
end

local function selectSlot(slotIndex: number)
	if FusionSession.selectedSlot ~= slotIndex then
		FusionSession.selectedSlot = slotIndex
		FusionSession.resetConfirmations()
		FusingView.invalidate()
		PickView.invalidate()
	end
	FusionPanel.refresh()
end

-- Opening starts fresh on the most useful slot.
local function onOpened()
	FusingView.invalidate()
	PickView.invalidate(true)
	FusionSession.resetConfirmations()
	FusionSession.selectedSlot = SlotBar.pickDefaultSlot()
	FusionPanel.refresh()
end

-- Building --------------------------------------------------------------------------------------

local function createView(content: Frame, name: string): Frame
	return Components.create("Frame", {
		Name = name,
		Size = UDim2.new(1, 0, 1, -VIEW_TOP),
		Position = UDim2.fromOffset(0, VIEW_TOP),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = content,
	})
end

local function buildWindow()
	local window = UIManager.createWindow({ name = PANEL_NAME, title = "FUSION MACHINE", icon = "Fusion", color = Theme.FUSION, size = WINDOW_SIZE })
	local content = window.content
	SlotBar.build(content, selectSlot)
	pickView = createView(content, "Pick")
	PickView.build(pickView)
	fusingView = createView(content, "Fusing")
	FusingView.build(fusingView)
	lockedView = createView(content, "Locked")
	LockedView.build(lockedView)
	window.opened:connect(onOpened)
end

-- Timers ----------------------------------------------------------------------------------------

local function closeWhenFarFromMachine()
	local character = Players.LocalPlayer.Character
	local machinePosition = FusionController.getMachinePosition()
	if not character or not machinePosition then
		return
	end
	if (character:GetPivot().Position - machinePosition).Magnitude > MAX_DISTANCE_FROM_MACHINE then
		UIManager.close(PANEL_NAME)
	end
end

-- Countdowns and "SURE?" buttons follow the clock, so redraw them twice a second.
local function refreshTimers()
	SlotBar.refresh()
	local state = StateController.get()
	if not FusionSession.isSlotUnlocked(FusionSession.selectedSlot) then
		LockedView.refresh()
	elseif FusionSession.getActive() then
		FusingView.refreshTimer()
	elseif state then
		PickView.refreshFuseButton(state)
	end
end

local function startTimers()
	local elapsed = 0
	RunService.Heartbeat:Connect(function(deltaTime)
		if not UIManager.isOpen(PANEL_NAME) then
			return
		end
		elapsed += deltaTime
		if elapsed < TIMER_REFRESH_SECONDS then
			return
		end
		elapsed = 0
		refreshTimers()
		closeWhenFarFromMachine()
	end)
end

function FusionPanel.start()
	FusionSession.refresh = FusionPanel.refresh
	buildWindow()
	FusionController.promptTriggered:connect(function()
		UIManager.open(PANEL_NAME)
	end)
	StateController.changed:connect(FusionPanel.refresh)
	StateController.moneyChanged:connect(FusionPanel.refresh)
	startTimers()
end

return FusionPanel
