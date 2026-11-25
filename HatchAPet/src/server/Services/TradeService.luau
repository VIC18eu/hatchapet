--[[
	Player-to-player trades of pets (fusions included) and money. Runs in both places:
	the Trade Plaza (next to the booths) and the zoo, where traded pets leave the
	giver's pen (PenService.syncModels) and land in the receiver's inventory.

	Flow:
	  1. A sends a request (RequestTrade); B accepts or declines (RespondToTrade).
	     Requests expire; if both players ask each other, the trade opens at once.
	  2. In the trade window each side offers up to MAX_PETS_PER_SIDE pets and money
	     (UpdateTrade: addPet / removePet / setMoney / setReady / cancel).
	     ANY change to either offer un-readies both players.
	  3. When both are ready a CONFIRM_SECONDS countdown starts; any change cancels it.
	     At the end everything is re-validated and swapped in one step that never
	     yields, then both players are saved immediately.

	Pets in an open trade cannot be listed in a booth (and listed pets cannot be
	offered), so the same pet can never be sold twice.
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local FusionConfig = require(Shared.Config.Fusion)
local Modifiers = require(Shared.Config.Modifiers)
local NumberFormat = require(Shared.Util.NumberFormat)
local PetInfo = require(Shared.PetInfo)
local Remotes = require(Shared.Remotes)
local Signal = require(Shared.Util.Signal)
local TradeConfig = require(Shared.Config.Trade)

local PetTransfer = require(script.Parent.Parent.Trade.PetTransfer)

local MIN_SECONDS_BETWEEN_UPDATES = 0.05
local MAX_HISTORY_NAMES = 12

type Offer = { pets: { string }, money: number }

type Session = {
	id: string,
	players: { Player },
	offers: { [Player]: Offer },
	ready: { [Player]: boolean },
	confirmEndsAt: number?,
	confirmToken: number,
	version: number,
	isExecuting: boolean,
	isClosed: boolean,
}

local TradeService = {
	completed = Signal.new(), -- (playerA, playerB)
}

local services
local tradeEvent: RemoteEvent
local sessionsByPlayer: { [Player]: Session } = {}
-- pendingRequests[target][requester] = os.clock() when it expires
local pendingRequests: { [Player]: { [Player]: number } } = {}
local lastRequestAt: { [Player]: number } = {}
local lastUpdateAt: { [Player]: number } = {}

-- Helpers ------------------------------------------------------------------------------

local function notify(player: Player, message: string, kind: string)
	if player.Parent then
		services.StateService.notify(player, message, kind)
	end
end

local function getPartner(session: Session, player: Player): Player
	return if session.players[1] == player then session.players[2] else session.players[1]
end

local function isBusy(player: Player): boolean
	return sessionsByPlayer[player] ~= nil
end

local function describePet(pet): string
	local names = {}
	for _, modifier in Modifiers.List do
		if pet.modifiers[modifier.id] then
			table.insert(names, modifier.displayName)
		end
	end
	table.insert(names, PetInfo.getFullName(pet))
	return table.concat(names, " ")
end

local function buildOfferView(owner: Player, offer: Offer)
	local data = services.DataService.get(owner)
	local pets = {}
	for _, uid in offer.pets do
		local pet = data and data.pets[uid]
		if pet then
			table.insert(pets, pet)
		end
	end
	return { pets = pets, money = offer.money }
end

local function buildView(session: Session, viewer: Player)
	local partner = getPartner(session, viewer)
	return {
		id = session.id,
		version = session.version,
		partner = { userId = partner.UserId, name = partner.Name, displayName = partner.DisplayName },
		mine = buildOfferView(viewer, session.offers[viewer]),
		theirs = buildOfferView(partner, session.offers[partner]),
		myReady = session.ready[viewer],
		theirReady = session.ready[partner],
		-- Server clock (workspace:GetServerTimeNow) so the client can show the countdown.
		confirmEndsAt = if session.confirmEndsAt then session.confirmEndsAt else false,
	}
end

local function broadcast(session: Session)
	for _, player in session.players do
		if player.Parent then
			tradeEvent:FireClient(player, "session", buildView(session, player))
		end
	end
end

local function clearRequestsOf(player: Player)
	pendingRequests[player] = nil
	for _, fromPlayers in pendingRequests do
		fromPlayers[player] = nil
	end
end

local function closeSession(session: Session, reason: string, closedBy: Player?)
	if session.isClosed then
		return
	end
	session.isClosed = true
	for _, player in session.players do
		if sessionsByPlayer[player] == session then
			sessionsByPlayer[player] = nil
		end
		if player.Parent and reason ~= "completed" then
			tradeEvent:FireClient(player, "closed", {
				reason = reason,
				byName = if closedBy then closedBy.DisplayName else nil,
			})
		end
	end
end

-- Any change to an offer resets both ready flags and any running countdown.
local function onOfferChanged(session: Session)
	session.version += 1
	session.confirmToken += 1
	session.confirmEndsAt = nil
	for _, player in session.players do
		session.ready[player] = false
	end
	broadcast(session)
end

-- Execution -----------------------------------------------------------------------------

local function validate(session: Session): (boolean, string?)
	for _, player in session.players do
		local data = services.DataService.get(player)
		if not data or not player.Parent then
			return false, "A player left"
		end
		local offer = session.offers[player]
		for _, uid in offer.pets do
			if not data.pets[uid] then
				return false, `{player.DisplayName} no longer has one of the offered pets`
			end
			if services.BoothService and services.BoothService.isListed(player, uid) then
				return false, `{player.DisplayName} listed an offered pet in their booth`
			end
		end
		if offer.money > data.money then
			return false, `{player.DisplayName} no longer has {NumberFormat.money(offer.money)}`
		end
	end
	local first, second = session.players[1], session.players[2]
	local firstData, secondData = services.DataService.get(first), services.DataService.get(second)
	local firstCount, secondCount = #session.offers[first].pets, #session.offers[second].pets
	if not PetTransfer.hasRoom(firstData, secondCount, firstCount) then
		return false, `{first.DisplayName}'s pet inventory would be full`
	end
	if not PetTransfer.hasRoom(secondData, firstCount, secondCount) then
		return false, `{second.DisplayName}'s pet inventory would be full`
	end
	return true
end

local function recordHistory(data, partner: Player, gave: { string }, got: { string }, moneyGiven: number, moneyGot: number)
	table.insert(data.tradeHistory, 1, {
		at = os.time(),
		partnerUserId = partner.UserId,
		partnerName = partner.DisplayName,
		gave = gave,
		got = got,
		moneyGiven = moneyGiven,
		moneyGot = moneyGot,
	})
	while #data.tradeHistory > TradeConfig.HISTORY_SIZE do
		table.remove(data.tradeHistory)
	end
end

local function execute(session: Session)
	if session.isClosed or session.isExecuting then
		return
	end
	session.isExecuting = true
	local isValid, reason = validate(session)
	if not isValid then
		session.isExecuting = false
		for _, player in session.players do
			notify(player, `Trade not completed: {reason}`, "error")
		end
		onOfferChanged(session)
		return
	end

	-- Everything below runs without yielding: the swap is all-or-nothing.
	local first, second = session.players[1], session.players[2]
	local firstData, secondData = services.DataService.get(first), services.DataService.get(second)
	local firstOffer, secondOffer = session.offers[first], session.offers[second]
	local movedToSecond, movedToFirst = {}, {}
	local namesFromFirst, namesFromSecond = {}, {}
	for _, uid in firstOffer.pets do
		local pet = PetTransfer.move(firstData, secondData, uid)
		table.insert(movedToSecond, pet)
		if #namesFromFirst < MAX_HISTORY_NAMES then
			table.insert(namesFromFirst, describePet(pet))
		end
	end
	for _, uid in secondOffer.pets do
		local pet = PetTransfer.move(secondData, firstData, uid)
		table.insert(movedToFirst, pet)
		if #namesFromSecond < MAX_HISTORY_NAMES then
			table.insert(namesFromSecond, describePet(pet))
		end
	end
	firstData.money = firstData.money - firstOffer.money + secondOffer.money
	secondData.money = math.min(secondData.money - secondOffer.money + firstOffer.money, FusionConfig.MAX_VALUE)
	firstData.money = math.min(firstData.money, FusionConfig.MAX_VALUE)
	firstData.stats.Trades += 1
	secondData.stats.Trades += 1
	recordHistory(firstData, second, namesFromFirst, namesFromSecond, firstOffer.money, secondOffer.money)
	recordHistory(secondData, first, namesFromSecond, namesFromFirst, secondOffer.money, firstOffer.money)

	closeSession(session, "completed")
	-- In the zoo, traded pets may have been standing in the giver's pen.
	if services.PenService then
		services.PenService.syncModels(first)
		services.PenService.syncModels(second)
	end
	for _, entry in {
		{ player = first, partner = second, got = movedToFirst, moneyGot = secondOffer.money, gaveCount = #firstOffer.pets },
		{ player = second, partner = first, got = movedToSecond, moneyGot = firstOffer.money, gaveCount = #secondOffer.pets },
	} do
		services.EconomyService.refresh(entry.player)
		services.StateService.markDirty(entry.player)
		tradeEvent:FireClient(entry.player, "completed", {
			partnerName = entry.partner.DisplayName,
			got = entry.got,
			moneyGot = entry.moneyGot,
			gaveCount = entry.gaveCount,
		})
		-- Save right away so a server crash can't undo one side of the trade.
		task.spawn(services.DataService.save, entry.player)
	end
	TradeService.completed:fire(first, second)
end

local function updateReadiness(session: Session)
	session.confirmToken += 1
	local isEveryoneReady = session.ready[session.players[1]] and session.ready[session.players[2]]
	if not isEveryoneReady then
		session.confirmEndsAt = nil
		broadcast(session)
		return
	end
	local token = session.confirmToken
	session.confirmEndsAt = workspace:GetServerTimeNow() + TradeConfig.CONFIRM_SECONDS
	broadcast(session)
	task.delay(TradeConfig.CONFIRM_SECONDS, function()
		if not session.isClosed and session.confirmToken == token then
			execute(session)
		end
	end)
end

-- Requests ------------------------------------------------------------------------------

local function startSession(first: Player, second: Player)
	clearRequestsOf(first)
	clearRequestsOf(second)
	local session: Session = {
		id = HttpService:GenerateGUID(false),
		players = { first, second },
		offers = { [first] = { pets = {}, money = 0 }, [second] = { pets = {}, money = 0 } },
		ready = { [first] = false, [second] = false },
		confirmEndsAt = nil,
		confirmToken = 0,
		version = 0,
		isExecuting = false,
		isClosed = false,
	}
	sessionsByPlayer[first] = session
	sessionsByPlayer[second] = session
	broadcast(session)
end

local function canTrade(player: Player): (boolean, string?)
	if not services.DataService.get(player) then
		return false, "is still loading"
	end
	if isBusy(player) then
		return false, "is already trading"
	end
	if services.TravelService and services.TravelService.isTravelling(player) then
		return false, "is travelling"
	end
	return true
end

function TradeService.requestTrade(player: Player, target: Player): (boolean, string?)
	if target == player then
		return false, "You can't trade with yourself"
	end
	local isAvailable, reason = canTrade(player)
	if not isAvailable then
		return false, `You {reason}`
	end
	local isTargetAvailable, targetReason = canTrade(target)
	if not isTargetAvailable then
		notify(player, `{target.DisplayName} {targetReason}`, "error")
		return false, `{target.DisplayName} {targetReason}`
	end
	local now = os.clock()
	if (lastRequestAt[player] or 0) + TradeConfig.REQUEST_COOLDOWN_SECONDS > now then
		return false, "Slow down!"
	end
	lastRequestAt[player] = now

	-- They already asked us: open the trade straight away.
	local theirRequests = pendingRequests[player]
	if theirRequests and theirRequests[target] and theirRequests[target] > now then
		startSession(target, player)
		return true
	end

	pendingRequests[target] = pendingRequests[target] or {}
	pendingRequests[target][player] = now + TradeConfig.REQUEST_TIMEOUT_SECONDS
	tradeEvent:FireClient(target, "request", {
		fromUserId = player.UserId,
		fromName = player.DisplayName,
		expiresIn = TradeConfig.REQUEST_TIMEOUT_SECONDS,
	})
	notify(player, `Trade request sent to {target.DisplayName}!`, "info")
	return true
end

function TradeService.respond(player: Player, requester: Player, isAccepted: boolean): (boolean, string?)
	local requests = pendingRequests[player]
	local expiresAt = requests and requests[requester]
	if not expiresAt then
		return false, "That request is gone"
	end
	requests[requester] = nil
	if os.clock() > expiresAt then
		return false, "That request expired"
	end
	if not isAccepted then
		notify(requester, `{player.DisplayName} declined your trade.`, "info")
		return true
	end
	local isAvailable, reason = canTrade(player)
	local isRequesterAvailable, requesterReason = canTrade(requester)
	if not isAvailable then
		return false, `You {reason}`
	end
	if not isRequesterAvailable then
		notify(player, `{requester.DisplayName} {requesterReason}`, "error")
		return false, `{requester.DisplayName} {requesterReason}`
	end
	startSession(requester, player)
	return true
end

-- Session updates -------------------------------------------------------------------------

local function addPet(session: Session, player: Player, uid: any): (boolean, string?)
	if type(uid) ~= "string" then
		return false, "Bad pet"
	end
	local data = services.DataService.get(player)
	local offer = session.offers[player]
	if not data.pets[uid] then
		return false, "Pet not found"
	end
	if table.find(offer.pets, uid) then
		return true
	end
	if #offer.pets >= TradeConfig.MAX_PETS_PER_SIDE then
		return false, `You can offer up to {TradeConfig.MAX_PETS_PER_SIDE} pets`
	end
	if services.BoothService and services.BoothService.isListed(player, uid) then
		return false, "That pet is listed in your booth - unlist it first"
	end
	table.insert(offer.pets, uid)
	onOfferChanged(session)
	return true
end

local function removePet(session: Session, player: Player, uid: any): (boolean, string?)
	local offer = session.offers[player]
	local index = if type(uid) == "string" then table.find(offer.pets, uid) else nil
	if not index then
		return false, "Pet not in your offer"
	end
	table.remove(offer.pets, index)
	onOfferChanged(session)
	return true
end

local function setMoney(session: Session, player: Player, amount: any): (boolean, string?)
	if type(amount) ~= "number" or amount ~= amount or amount < 0 or amount == math.huge then
		return false, "Bad amount"
	end
	local data = services.DataService.get(player)
	local value = math.floor(math.min(amount, FusionConfig.MAX_VALUE))
	if value > data.money then
		return false, "You don't have that much money"
	end
	if session.offers[player].money == value then
		return true
	end
	session.offers[player].money = value
	onOfferChanged(session)
	return true
end

function TradeService.update(player: Player, action: any, value: any): (boolean, string?)
	local session = sessionsByPlayer[player]
	if not session then
		return false, "You are not trading"
	end
	if session.isExecuting then
		return false, "The trade is going through"
	end
	local now = os.clock()
	if (lastUpdateAt[player] or 0) + MIN_SECONDS_BETWEEN_UPDATES > now then
		return false, "Slow down!"
	end
	lastUpdateAt[player] = now

	if action == "addPet" then
		return addPet(session, player, value)
	elseif action == "removePet" then
		return removePet(session, player, value)
	elseif action == "setMoney" then
		return setMoney(session, player, value)
	elseif action == "setReady" then
		session.ready[player] = value == true
		updateReadiness(session)
		return true
	elseif action == "cancel" then
		closeSession(session, "cancelled", player)
		return true
	end
	return false, "Unknown action"
end

-- Service hooks ------------------------------------------------------------------------------

function TradeService.init(registry)
	services = registry
	tradeEvent = Remotes.getEvent("TradeEvent")

	Remotes.getFunction("RequestTrade").OnServerInvoke = function(player, targetUserId)
		local target = if type(targetUserId) == "number" then Players:GetPlayerByUserId(targetUserId) else nil
		if not target then
			return false, "Player not found"
		end
		return TradeService.requestTrade(player, target)
	end
	Remotes.getFunction("RespondToTrade").OnServerInvoke = function(player, fromUserId, isAccepted)
		local requester = if type(fromUserId) == "number" then Players:GetPlayerByUserId(fromUserId) else nil
		if not requester then
			return false, "Player not found"
		end
		return TradeService.respond(player, requester, isAccepted == true)
	end
	Remotes.getFunction("UpdateTrade").OnServerInvoke = function(player, action, value)
		return TradeService.update(player, action, value)
	end
end

local function leaveEverything(player: Player)
	local session = sessionsByPlayer[player]
	if session then
		closeSession(session, "left", player)
	end
	clearRequestsOf(player)
end

function TradeService.unloadPlayer(player: Player)
	leaveEverything(player)
	lastRequestAt[player] = nil
	lastUpdateAt[player] = nil
end

function TradeService.onPlayerTravelling(player: Player)
	leaveEverything(player)
end

-- Whether the pet sits in an open trade offer (booths refuse to list it).
function TradeService.isOffered(player: Player, uid: string): boolean
	local session = sessionsByPlayer[player]
	return session ~= nil and table.find(session.offers[player].pets, uid) ~= nil
end

-- Removes a pet from the player's open offer (it was sold or removed elsewhere).
function TradeService.withdrawPet(player: Player, uid: string)
	local session = sessionsByPlayer[player]
	local index = session and table.find(session.offers[player].pets, uid)
	if session and index then
		table.remove(session.offers[player].pets, index)
		onOfferChanged(session)
	end
end

return TradeService
