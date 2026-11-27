--[[
	SpinSession: the DNA machine's state, shared by the spin panel's parts.

	  panelState      Idle -> Spinning -> Offer, and back to Idle once every offer is
	                  bought or skipped
	  currentOffers   the offers on screen (several with the 2x / 3x Spin passes)
	  isAutoSpinning  auto spin is running (client only, it never buys)
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local PetMath = require(Shared.PetMath)
local Spin = require(Shared.Config.Spin)

local StateController = require(script.Parent.Parent.Parent.Controllers.StateController)

export type PanelState = "Idle" | "Spinning" | "Offer"
export type Offer = { petId: string, price: number, isBought: boolean? }

local SpinSession = {
	panelState = "Idle" :: PanelState,
	currentOffers = {} :: { Offer },
	isAutoSpinning = false,
}

-- The player's skip protection and auto spin settings (defaults until the first snapshot).
function SpinSession.getSettings()
	local state = StateController.get()
	local spinState = state and state.spin
	return if spinState and spinState.settings then spinState.settings else Spin.createDefaultSettings()
end

function SpinSession.isMultiOffer(): boolean
	return #SpinSession.currentOffers > 1
end

function SpinSession.getRemainingOffers(): { Offer }
	local remaining = {}
	for _, offer in SpinSession.currentOffers do
		if not offer.isBought then
			table.insert(remaining, offer)
		end
	end
	return remaining
end

-- True when skipping this offer needs a confirmation (Legendary+ while the protection is on).
function SpinSession.isProtected(offer: Offer, settings): boolean
	return settings.confirmRareSkip and PetMath.getRarityOf(offer.petId).order >= Spin.CONFIRM_SKIP_MIN_RARITY_ORDER
end

-- The offers left that the skip protection guards.
function SpinSession.getProtectedOffers(): { Offer }
	local settings = SpinSession.getSettings()
	local protected = {}
	for _, offer in SpinSession.getRemainingOffers() do
		if SpinSession.isProtected(offer, settings) then
			table.insert(protected, offer)
		end
	end
	return protected
end

-- { [rarityId] = true } for the rarities of the offers left.
function SpinSession.getOfferedRarityIds(): { [string]: boolean }
	local offered = {}
	for _, offer in SpinSession.getRemainingOffers() do
		offered[PetMath.getRarityOf(offer.petId).id] = true
	end
	return offered
end

return SpinSession
