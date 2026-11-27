--[[
	TradeSession: what the trading UI pieces share - the latest trade view from the server
	(`TradeSession.current`, nil when not trading), the two-tap cancel, and one server call
	at a time.

	A trade view looks like { id, partner = { displayName }, mine = { pets, money },
	theirs = { pets, money }, myReady, theirReady, confirmEndsAt? }.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local PetMath = require(Shared.PetMath)
local Remotes = require(Shared.Remotes)

local Notifications = require(script.Parent.Parent.Notifications)
local StateController = require(script.Parent.Parent.Parent.Controllers.StateController)

local CONFIRM_CANCEL_SECONDS = 3

local TradeSession = {
	TRADE_PANEL = "Trade",
	PLAYERS_PANEL = "TradePlayers",
	COLOR = Color3.fromRGB(255, 170, 30),
	current = nil :: any,
}

local isBusy = false
local cancelConfirmUntil = 0

-- Sends one action to the server and shows its refusal (ignored while one is still on its way).
function TradeSession.invoke(remoteName: string, ...: any)
	if isBusy then
		return
	end
	isBusy = true
	local arguments = table.pack(...)
	task.spawn(function()
		local isOk, isAccepted, message = pcall(function()
			return Remotes.getFunction(remoteName):InvokeServer(table.unpack(arguments, 1, arguments.n))
		end)
		isBusy = false
		if not isOk then
			Notifications.toast("Something went wrong, try again!", "error")
		elseif not isAccepted and message then
			Notifications.toast(message, "error")
		end
	end)
end

-- Cancel needs a second tap within a few seconds.
function TradeSession.isConfirmingCancel(): boolean
	return os.clock() < cancelConfirmUntil
end

function TradeSession.armCancel()
	cancelConfirmUntil = os.clock() + CONFIRM_CANCEL_SECONDS
end

function TradeSession.disarmCancel()
	cancelConfirmUntil = 0
end

-- Pets ------------------------------------------------------------------------------------------

function TradeSession.sumIncome(pets: { any }): number
	local total = 0
	for _, pet in pets do
		total += PetMath.getPetIncome(pet)
	end
	return total
end

-- Uids of the pets in my side of the trade.
function TradeSession.getOfferedUids(): { [string]: boolean }
	local offered = {}
	local current = TradeSession.current
	for _, pet in (if current then current.mine.pets else {}) do
		offered[pet.uid] = true
	end
	return offered
end

-- Uids of the pets listed in my booth (Trade Plaza), which can't be traded too.
function TradeSession.getListedUids(): { [string]: boolean }
	local listed = {}
	local state = StateController.get()
	local booth = state and state.booth
	for _, listing in (if booth then booth.listings else {}) do
		listed[listing.uid] = true
	end
	return listed
end

return TradeSession
