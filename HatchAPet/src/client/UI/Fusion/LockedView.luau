--[[
	LockedView: the fusion panel's view of a locked slot - what the slot gives and how to
	unlock it: crystals (two taps) or Robux. Slots unlock in order, so a later slot only
	says which one comes first.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Crystals = require(Shared.Config.Crystals)
local Remotes = require(Shared.Remotes)

local Components = require(script.Parent.Parent.Components)
local PanelWidgets = require(script.Parent.Parent.PanelWidgets)
local ShopPanel = require(script.Parent.Parent.ShopPanel)
local StateController = require(script.Parent.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Parent.Theme)
local FusionSession = require(script.Parent.FusionSession)

local LockedView = {}

local titleLabel: TextLabel
local infoLabel: TextLabel
local crystalButton: TextButton
local robuxButton: TextButton

local function getSelectedSlotConfig()
	return Crystals.FUSION_SLOTS[FusionSession.selectedSlot]
end

-- "UNLOCK 💎 1500" (orange "SURE?" once tapped), or "GET 💎 (need 1500)" when short.
local function showCrystalButton(price: number)
	local canAfford = StateController.getCrystals() >= price
	local isConfirming = FusionSession.actionConfirm:isArmed()
	local text = if isConfirming then `SURE? {Crystals.format(price)}` elseif canAfford then `UNLOCK  {Crystals.format(price)}` else `GET 💎  (need {price})`
	Components.setButtonText(crystalButton, text)
	Components.setButtonColor(crystalButton, if isConfirming then Theme.ORANGE elseif canAfford then Theme.darken(Theme.CRYSTAL, 0.2) else Theme.PURPLE)
end

function LockedView.refresh()
	local slotIndex = FusionSession.selectedSlot
	local slot = getSelectedSlotConfig()
	local nextSlot = FusionSession.getUnlockedSlots() + 1
	titleLabel.Text = `<font color="#{slot.color:ToHex()}">FUSION SLOT {slotIndex}</font>`
	if slotIndex ~= nextSlot then
		infoLabel.Text = `Unlock fusion slot {nextSlot} first!`
		crystalButton.Visible = false
		robuxButton.Visible = false
		return
	end
	infoLabel.Text = `Run <b>{slotIndex} fusions at the same time</b>, forever!\nThe machine gets a new {string.lower(slot.colorName)} ring of orbs for it.`
	crystalButton.Visible = true
	robuxButton.Visible = slot.productKey ~= nil
	showCrystalButton(slot.crystalPrice or 0)
	if slot.productKey then
		Components.setButtonText(robuxButton, `UNLOCK  {ShopPanel.getRobuxPriceText(slot.productKey)}`)
	end
end

-- Unlocks with crystals (or opens the crystal packs when short).
local function onUnlockWithCrystals()
	local price = getSelectedSlotConfig().crystalPrice or 0
	local balance = StateController.getCrystals()
	if balance < price then
		ShopPanel.openCrystals(price - balance)
		return
	end
	local slotIndex = FusionSession.selectedSlot
	FusionSession.runAfterConfirm(FusionSession.actionConfirm, LockedView.refresh, function()
		FusionSession.invoke("UnlockFusionSlot", slotIndex)
	end)
end

local function onUnlockWithRobux()
	local productKey = getSelectedSlotConfig().productKey
	if productKey then
		Remotes.getEvent("PromptProduct"):FireServer(productKey)
	end
end

function LockedView.build(view: Frame)
	local card = PanelWidgets.card(view, { color = Theme.OUTLINE, size = UDim2.new(1, 0, 0, 300) })
	Components.label({ Text = "🔒🧪", Size = UDim2.fromOffset(150, 90), Position = UDim2.new(0.5, 0, 0, 14), AnchorPoint = Vector2.new(0.5, 0), Parent = card })
	titleLabel = Components.label({ Text = "", Size = UDim2.new(1, -40, 0, 44), Position = UDim2.new(0.5, 0, 0, 108), AnchorPoint = Vector2.new(0.5, 0), Parent = card })
	infoLabel = Components.label({ Text = "", Size = UDim2.new(1, -60, 0, 56), Position = UDim2.new(0.5, 0, 0, 156), AnchorPoint = Vector2.new(0.5, 0), TextWrapped = true, Parent = card })
	crystalButton = Components.button({
		text = "",
		color = Theme.CRYSTAL,
		size = UDim2.fromOffset(300, 62),
		position = UDim2.new(0.5, -10, 0, 224),
		anchorPoint = Vector2.new(1, 0),
		parent = card,
		onClick = onUnlockWithCrystals,
	})
	robuxButton = Components.button({
		text = "",
		color = Theme.GREEN,
		size = UDim2.fromOffset(300, 62),
		position = UDim2.new(0.5, 10, 0, 224),
		parent = card,
		onClick = onUnlockWithRobux,
	})
	Components.label({
		Text = "💡 Crystals come from daily & weekly quests, achievements and gifts - or the shop.",
		Size = UDim2.new(1, -40, 0, 26),
		Position = UDim2.new(0.5, 0, 0, 312),
		AnchorPoint = Vector2.new(0.5, 0),
		TextColor3 = Theme.TEXT_DARK,
		Parent = view,
	})
end

return LockedView
