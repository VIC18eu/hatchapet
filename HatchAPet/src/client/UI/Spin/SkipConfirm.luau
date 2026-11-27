--[[
	SkipConfirm: the skip protection. Skipping offers of a protected rarity (Legendary+ by
	default) first asks "ARE YOU SURE?": KEEP IT, SKIP ANYWAY, or "Don't ask again" (turns
	the protection off and skips).
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local PetMath = require(Shared.PetMath)
local Pets = require(Shared.Config.Pets)

local Components = require(script.Parent.Parent.Components)
local Notifications = require(script.Parent.Parent.Notifications)
local Theme = require(script.Parent.Parent.Theme)
local SpinOverlay = require(script.Parent.SpinOverlay)
local SpinSession = require(script.Parent.SpinSession)
local SpinSettings = require(script.Parent.SpinSettings)

local SkipConfirm = {}

local overlay: Frame
local messageLabel: TextLabel
-- What runs once the player confirms (a skip, or starting auto spin from an offer).
local pendingAction: (() -> ())? = nil

-- "Legendary Dragon and Mythic Phoenix", each rarity in its colour.
local function describeOffers(offers: { SpinSession.Offer }): string
	local names = {}
	for _, offer in offers do
		local rarity = PetMath.getRarityOf(offer.petId)
		table.insert(names, `<font color="#{rarity.color:ToHex()}">{rarity.displayName}</font> {Pets.get(offer.petId).displayName}`)
	end
	return table.concat(names, " and ")
end

local function ask(protected: { SpinSession.Offer }, onConfirmed: () -> ())
	pendingAction = onConfirmed
	messageLabel.Text = `Skip {describeOffers(protected)}?\nYou won't see this DNA again!`
	overlay.Visible = true
	Components.popIn(overlay)
end

-- Runs the pending action, unless the offers are gone meanwhile.
local function runConfirmedAction()
	overlay.Visible = false
	local action = pendingAction
	pendingAction = nil
	if action and SpinSession.panelState == "Offer" then
		task.spawn(action)
	end
end

-- Hides the question without running anything.
function SkipConfirm.dismiss()
	overlay.Visible = false
	pendingAction = nil
end

-- Runs `action` (which drops the current offers) once the skip protection allows it.
function SkipConfirm.guard(action: () -> ())
	local protected = if SpinSession.panelState == "Offer" then SpinSession.getProtectedOffers() else {}
	if #protected > 0 then
		ask(protected, action)
		return
	end
	action()
end

local function addDontAskButton()
	local dontAskButton = Components.create("TextButton", {
		Text = "Don't ask again",
		Font = Theme.FONT,
		TextSize = 18,
		TextColor3 = Theme.GREY,
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(200, 30),
		Position = UDim2.new(0.5, 0, 1, -8),
		AnchorPoint = Vector2.new(0.5, 1),
		Parent = overlay,
	})
	dontAskButton.Activated:Connect(function()
		SpinSettings.update("confirmRareSkip", false)
		overlay.Visible = false
		Notifications.toast("You can turn it back on in ⚙️ settings.", "info")
		runConfirmedAction()
	end)
end

function SkipConfirm.build(content: Frame)
	overlay = SpinOverlay.create(content, "SkipConfirm", UDim2.fromOffset(500, 250))
	Components.label({ Text = "⚠️ ARE YOU SURE?", Size = UDim2.new(1, -20, 0, 40), Position = UDim2.fromOffset(10, 10), TextColor3 = Theme.RED, Parent = overlay })
	messageLabel = Components.label({ Text = "", Size = UDim2.new(1, -30, 0, 70), Position = UDim2.fromOffset(15, 56), TextColor3 = Theme.TEXT_DARK, Parent = overlay })

	Components.button({
		text = "KEEP IT",
		color = Theme.GREEN,
		size = UDim2.fromOffset(200, 60),
		position = UDim2.new(0.5, -8, 0, 136),
		anchorPoint = Vector2.new(1, 0),
		parent = overlay,
		onClick = SkipConfirm.dismiss,
	})
	Components.button({
		text = "SKIP ANYWAY",
		color = Theme.RED,
		size = UDim2.fromOffset(200, 60),
		position = UDim2.new(0.5, 8, 0, 136),
		anchorPoint = Vector2.new(0, 0),
		parent = overlay,
		onClick = runConfirmedAction,
	})
	addDontAskButton()
end

return SkipConfirm
