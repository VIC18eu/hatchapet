--[[
	ShopSession: what the open shop remembers between redraws, shared by the shop modules.

	  - the list the active tab draws into, and which tab that is
	  - the crystals the player was short of when sent here (that pack is highlighted)
	  - the two-tap confirmation of crystal purchases
	  - the countdowns on screen (ShopPanel ticks them every second)
	  - the shop's actions: Robux purchase prompts and server requests

	ShopPanel plugs in `render`, `selectTab` and `openCrystals` when it starts; the offer
	modules call them through here (requiring ShopPanel from them would be circular).
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Crystals = require(Shared.Config.Crystals)
local NumberFormat = require(Shared.Util.NumberFormat)
local Remotes = require(Shared.Remotes)

local Notifications = require(script.Parent.Parent.Notifications)
local StateController = require(script.Parent.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Parent.Theme)

-- A second tap within this time confirms a crystal purchase.
local CONFIRM_WINDOW_SECONDS = 3

type Countdown = { endsAt: number, update: (secondsLeft: number) -> () }

local ShopSession = {
	listView = (nil :: any) :: ScrollingFrame,
	activeTab = "Featured",
	-- Crystals the player was short of when sent here; the pack that covers it is highlighted.
	crystalShortfall = 0,
	-- UTC day of the deal the player has already looked at (for the shop badge).
	seenDealDay = -1,

	-- Plugged in by ShopPanel.start.
	render = function() end,
	selectTab = function(_tabKey: string) end,
	openCrystals = function(_missing: number?) end,
}

local countdowns: { Countdown } = {}
local confirmingKey: string? = nil
local confirmUntil = 0

function ShopSession.formatDuration(seconds: number): string
	return NumberFormat.duration(math.max(0, seconds))
end

-- Actions -------------------------------------------------------------------------------------

function ShopSession.promptPurchase(key: string)
	Remotes.getEvent("PromptProduct"):FireServer(key)
end

-- Calls a shop remote without blocking the UI and shows its answer as a toast.
function ShopSession.invokeAndReport(remoteName: string, ...: any)
	local arguments = table.pack(...)
	task.spawn(function()
		local isOk, message = Remotes.getFunction(remoteName):InvokeServer(table.unpack(arguments, 1, arguments.n))
		if message then
			Notifications.toast(message, if isOk then "success" else "error")
		end
	end)
end

-- Countdowns --------------------------------------------------------------------------------

-- Shows a timer now and keeps it updated every second until `endsAt`.
function ShopSession.addCountdown(endsAt: number, update: (secondsLeft: number) -> ())
	table.insert(countdowns, { endsAt = endsAt, update = update })
	update(endsAt - workspace:GetServerTimeNow())
end

function ShopSession.clearCountdowns()
	table.clear(countdowns)
end

-- Updates every timer on screen. True when one ran out (the tab must be redrawn).
function ShopSession.tickCountdowns(): boolean
	local now = workspace:GetServerTimeNow()
	local hasExpired = false
	for _, countdown in countdowns do
		local secondsLeft = countdown.endsAt - now
		if secondsLeft <= 0 then
			hasExpired = true
		else
			countdown.update(secondsLeft)
		end
	end
	return hasExpired
end

-- Crystal confirmation ------------------------------------------------------------------------

local function isConfirming(key: string): boolean
	return confirmingKey == key and os.clock() < confirmUntil
end

--[[
	Crystal purchases: one tap arms, a second tap within a few seconds buys. Without
	enough crystals the tap leads to the crystal packs instead.
]]
function ShopSession.crystalPurchase(key: string, price: number, onConfirmed: () -> ())
	local balance = StateController.getCrystals()
	if balance < price then
		ShopSession.openCrystals(price - balance)
		return
	end
	if isConfirming(key) then
		confirmingKey = nil
		onConfirmed()
		return
	end
	confirmingKey = key
	confirmUntil = os.clock() + CONFIRM_WINDOW_SECONDS
	ShopSession.render()
end

function ShopSession.getCrystalButtonText(key: string, price: number): string
	if isConfirming(key) then
		return `SURE? {Crystals.format(price)}`
	end
	return Crystals.format(price)
end

function ShopSession.getCrystalButtonColor(key: string, price: number): Color3
	if isConfirming(key) then
		return Theme.ORANGE
	end
	return if StateController.getCrystals() >= price then Theme.darken(Theme.CRYSTAL, 0.2) else Theme.PURPLE
end

function ShopSession.cancelConfirmation()
	confirmingKey = nil
end

-- True (and the purchase is disarmed) once an armed crystal purchase ran out of time.
function ShopSession.expireConfirmation(): boolean
	if confirmingKey ~= nil and os.clock() >= confirmUntil then
		confirmingKey = nil
		return true
	end
	return false
end

return ShopSession
