--[[
	Single source of truth for network endpoints.
	The server creates them (Remotes.createAll); clients look them up (Remotes.get).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FOLDER_NAME = "Remotes"

-- Client -> server requests that return a result.
local FUNCTIONS = {
	"RequestSpin", -- () -> { { petId, price } } one offer per spin pass level
	"RespondToOffer", -- (offerIndex | false) -> (ok, message); false skips them all
	"UpdateSpinSettings", -- (settingName, value, rarityId?) -> ok
	"HoldDna",
	"PlacePetInPen",
	"RemovePetFromPen",
	"BuyLuckUpgrade",
	"BuyPenExpansion",
	"BuyIncubator",
	"ClaimDailyReward",
	"ClaimPlaytimeGift",
	"RedeemCode",
	"ClaimQuest", -- (index, "Daily" | "Weekly") -> (ok, message)
	"ClaimQuestBonus", -- ("Daily" | "Weekly") -> (ok, message)
	"ClaimAchievement", -- (achievementId) -> (ok, message)
	"SpeedUpIncubator", -- (incubatorNumber) -> (ok, message); costs crystals
	"BuyCrystalItem", -- (itemKey) -> (ok, message); crystal shop
	"BuyDailyDeal", -- () -> (ok, message)
	"ClaimCrystalMine", -- () -> (ok, message)
	"ClaimShopGift",
	"BuyPotion", -- (modifierId, tier) -> (ok, message); Potion Stall, costs money
	"UsePotion", -- (incubatorNumber, modifierId, tier) -> (ok, message)
	"SellPet", -- (uid) -> (ok, message); zoo only
	"SellDna", -- (uid) -> (ok, message); zoo only
	"StartFusion", -- (uidA, uidB, slotIndex?) -> (ok, message)
	"CancelFusion", -- (slotIndex) -> (ok, message)
	"ClaimFusion", -- (slotIndex) -> (ok, message)
	"SpeedUpFusion", -- (slotIndex) -> (ok, message); costs crystals
	"UnlockFusionSlot", -- (slotIndex) -> (ok, message); costs crystals
	"TravelToWorld", -- ("Main" | "Trade") -> (ok, message)
	"RequestTrade", -- (targetUserId) -> (ok, message)
	"RespondToTrade", -- (fromUserId, isAccepted) -> (ok, message)
	"UpdateTrade", -- (action, value) -> (ok, message); see TradeService
	"BoothAction", -- (action, payload) -> (ok, message); see BoothService
	"BuyBoothListing", -- (boothId, slot, expectedUid, expectedPrice) -> (ok, message)
	"AdminRequest", -- admin panel: ("query" | "run", name, payload) -> (ok, result)
}

-- Fire-and-forget messages (either direction).
local EVENTS = {
	"StateUpdated", -- server -> client: full player state snapshot
	"Notify", -- server -> client: toast message
	"PetHatched", -- server -> client: hatch reveal
	"FusionCompleted", -- server -> client: fusion reveal (pet, isInPen, mutatedModifierIds)
	"TradeEvent", -- server -> client: (kind, payload) trade requests, session updates, results
	"BoothEvent", -- server -> client: (kind, payload) open booth manager / purchase dialog
	"OfflineEarnings", -- server -> client: welcome-back popup
	"Announcement", -- server -> all: rare hatch broadcast
	"MoneyCollected", -- server -> client: collect pad feedback
	"OpenSpeedUp", -- server -> client: (kind, target) show the speed-up dialog
	"TraitEffect", -- server -> all: (payload) ability / lightning visuals, see TraitService
	"PromptProduct", -- client -> server: buy a Robux product
	"CompleteTutorial", -- client -> server: tutorial finished or skipped
	"AdminEvent", -- server -> admin / target: warn popup, command replies
}

local Remotes = {}

function Remotes.createAll()
	assert(RunService:IsServer(), "Remotes.createAll must run on the server")
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME

	for _, name in FUNCTIONS do
		local remote = Instance.new("RemoteFunction")
		remote.Name = name
		remote.Parent = folder
	end
	for _, name in EVENTS do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
	end

	folder.Parent = ReplicatedStorage
end

function Remotes.get(name: string): Instance
	local folder = ReplicatedStorage:WaitForChild(FOLDER_NAME)
	local remote = folder:WaitForChild(name, 10)
	assert(remote, `Remote not found: {name}`)
	return remote
end

function Remotes.getFunction(name: string): RemoteFunction
	return Remotes.get(name) :: RemoteFunction
end

function Remotes.getEvent(name: string): RemoteEvent
	return Remotes.get(name) :: RemoteEvent
end

return table.freeze(Remotes)
