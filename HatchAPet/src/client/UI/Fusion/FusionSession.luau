--[[
	FusionSession: what the fusion panel's parts share - the selected slot and pets, the
	two-tap confirmations, and the calls to the server.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Crystals = require(Shared.Config.Crystals)
local Remotes = require(Shared.Remotes)

local Notifications = require(script.Parent.Parent.Notifications)
local StateController = require(script.Parent.Parent.Parent.Controllers.StateController)

-- A second tap within this many seconds confirms.
local CONFIRM_WINDOW_SECONDS = 3

-- A two-tap confirmation: the first tap arms it, a second tap within the window goes ahead.
export type Confirmation = {
	armedUntil: number,
	isArmed: (self: Confirmation) -> boolean,
	arm: (self: Confirmation) -> (),
	reset: (self: Confirmation) -> (),
}

local function newConfirmation(): Confirmation
	return {
		armedUntil = 0,
		isArmed = function(self)
			return os.clock() < self.armedUntil
		end,
		arm = function(self)
			self.armedUntil = os.clock() + CONFIRM_WINDOW_SECONDS
		end,
		reset = function(self)
			self.armedUntil = 0
		end,
	}
end

local FusionSession = {
	selectedSlot = 1,
	-- The pets picked for the next fusion (A, then B).
	selectedUids = {} :: { string },
	-- Fuse, Cancel and Unlock share one confirmation; Finish now has its own.
	actionConfirm = newConfirmation(),
	speedUpConfirm = newConfirmation(),
	-- Set by FusionPanel.start: redraws the panel.
	refresh = function() end,
}

local isBusy = false

-- State -----------------------------------------------------------------------------------------

-- The fusion running in a slot (nil when the slot is free).
function FusionSession.getSlotFusion(slotIndex: number)
	local state = StateController.get()
	local slots = state and state.fusion and state.fusion.slots
	local fusion = slots and slots[slotIndex]
	return if fusion then fusion else nil
end

-- The fusion running in the selected slot.
function FusionSession.getActive()
	return FusionSession.getSlotFusion(FusionSession.selectedSlot)
end

function FusionSession.getUnlockedSlots(): number
	local state = StateController.get()
	return state and state.fusion and state.fusion.unlockedSlots or 1
end

function FusionSession.isSlotUnlocked(slotIndex: number): boolean
	return slotIndex <= FusionSession.getUnlockedSlots()
end

function FusionSession.getSlotColor(slotIndex: number): Color3
	return Crystals.FUSION_SLOTS[slotIndex].color
end

-- The picked pets A and B (nil where none is picked).
function FusionSession.getSelectedPets(state): (any?, any?)
	local pets = state and state.pets or {}
	local selectedUids = FusionSession.selectedUids
	return pets[selectedUids[1] or ""], pets[selectedUids[2] or ""]
end

-- Extra mutation luck of fusions (boosts and passes), 1 by default.
function FusionSession.getMutationLuck(): number
	local state = StateController.get()
	return state and state.fusion and state.fusion.mutationLuck or 1
end

function FusionSession.resetConfirmations()
	FusionSession.actionConfirm:reset()
	FusionSession.speedUpConfirm:reset()
end

-- The first tap arms `confirmation` and redraws (so the button asks "SURE?"); a second tap
-- within the window runs `action`.
function FusionSession.runAfterConfirm(confirmation: Confirmation, redraw: () -> (), action: () -> ())
	if not confirmation:isArmed() then
		confirmation:arm()
		redraw()
		return
	end
	confirmation:reset()
	action()
end

-- Server ----------------------------------------------------------------------------------------

-- Calls a fusion remote (one at a time) and redraws once the server accepted it. Failures
-- the player should know about come back as server toasts.
function FusionSession.invoke(remoteName: string, ...: any)
	if isBusy then
		return
	end
	isBusy = true
	local arguments = table.pack(...)
	task.spawn(function()
		local isDelivered, isAccepted = pcall(function()
			return Remotes.getFunction(remoteName):InvokeServer(table.unpack(arguments, 1, arguments.n))
		end)
		isBusy = false
		if not isDelivered then
			Notifications.toast("Something went wrong, try again!", "error")
			return
		end
		if isAccepted and remoteName == "StartFusion" then
			-- The picked pets are inside the machine now.
			table.clear(FusionSession.selectedUids)
		end
		if isAccepted then
			FusionSession.refresh()
		end
	end)
end

return FusionSession
