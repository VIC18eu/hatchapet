--[[
	SlotBar: the bar on top of the fusion panel, one button per machine slot (in the colour
	of its ring of orbs): "🔒 SLOT 3", "SLOT 1 · FREE", "SLOT 2 · 12m", "SLOT 1 · READY!".
	The selected slot is bright with a yellow outline.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Crystals = require(Shared.Config.Crystals)
local NumberFormat = require(Shared.Util.NumberFormat)

local Components = require(script.Parent.Parent.Components)
local Theme = require(script.Parent.Parent.Theme)
local FusionSession = require(script.Parent.FusionSession)

local BAR_HEIGHT = 50
local BUTTON_GAP = 10
local UNSELECTED_DARKEN = 0.45

local SlotBar = {
	HEIGHT = BAR_HEIGHT,
}

local slotButtons: { TextButton } = {}

-- The button text, and whether the slot's fusion is ready to collect.
local function describeSlot(slotIndex: number): (string, boolean)
	if not FusionSession.isSlotUnlocked(slotIndex) then
		return `🔒 SLOT {slotIndex}`, false
	end
	local fusion = FusionSession.getSlotFusion(slotIndex)
	if not fusion then
		return `SLOT {slotIndex} · FREE`, false
	end
	local remaining = fusion.readyAt - workspace:GetServerTimeNow()
	if remaining <= 0 then
		return `SLOT {slotIndex} · READY!`, true
	end
	return `SLOT {slotIndex} · {NumberFormat.duration(remaining)}`, false
end

function SlotBar.refresh()
	for slotIndex, button in slotButtons do
		local text, isReady = describeSlot(slotIndex)
		local isSelected = slotIndex == FusionSession.selectedSlot
		local color = if isReady then Theme.GREEN else FusionSession.getSlotColor(slotIndex)
		Components.setButtonText(button, text)
		Components.setButtonColor(button, if isSelected then color else Theme.darken(color, UNSELECTED_DARKEN))
		local stroke = button:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if isSelected then Theme.YELLOW else Theme.OUTLINE
			stroke.Thickness = if isSelected then 5 else 3
		end
	end
end

-- First ready slot, else the first free one, else the one that finishes soonest.
function SlotBar.pickDefaultSlot(): number
	local now = workspace:GetServerTimeNow()
	local unlockedSlots = FusionSession.getUnlockedSlots()
	for slotIndex = 1, unlockedSlots do
		local fusion = FusionSession.getSlotFusion(slotIndex)
		if fusion and fusion.readyAt <= now then
			return slotIndex
		end
	end
	local soonestReadyAt, soonestIndex = math.huge, 1
	for slotIndex = 1, unlockedSlots do
		local fusion = FusionSession.getSlotFusion(slotIndex)
		if not fusion then
			return slotIndex
		elseif fusion.readyAt < soonestReadyAt then
			soonestReadyAt, soonestIndex = fusion.readyAt, slotIndex
		end
	end
	return soonestIndex
end

-- `onSelected(slotIndex)` runs when a slot button is tapped.
function SlotBar.build(content: Frame, onSelected: (slotIndex: number) -> ())
	local slotCount = #Crystals.FUSION_SLOTS
	local bar = Components.create("Frame", { Name = "Slots", Size = UDim2.new(1, 0, 0, BAR_HEIGHT), BackgroundTransparency = 1, Parent = content }, {
		Components.create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, BUTTON_GAP), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	for slotIndex = 1, slotCount do
		slotButtons[slotIndex] = Components.button({
			text = `SLOT {slotIndex}`,
			color = FusionSession.getSlotColor(slotIndex),
			size = UDim2.new(1 / slotCount, -BUTTON_GAP * (slotCount - 1) / slotCount, 1, 0),
			layoutOrder = slotIndex,
			parent = bar,
			onClick = function()
				onSelected(slotIndex)
			end,
		})
	end
end

return SlotBar
