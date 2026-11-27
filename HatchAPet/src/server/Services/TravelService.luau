--[[
	Travel between the zoo and the Trade Plaza (both places of the experience).

	Players travel through portals (any ProximityPrompt named "TravelPrompt" with a
	"Destination" attribute) or the HUD button (TravelToWorld remote).

	Data safety: the player's data is saved right before teleporting, and the destination
	server only loads it once this server releases the session lock when the player
	leaves (see DataService), so nothing can be duplicated or lost on the way.

	Trips to the Trade Plaza target the server picked by PlazaDirectoryService (busy, with
	players of a similar income). If that server can't take the player, the trip falls
	back once to a normal teleport, where Roblox chooses the server.
]]

local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Shared = game:GetService("ReplicatedStorage").Shared
local TradeConfig = require(Shared.Config.Trade)
local Worlds = require(Shared.Config.Worlds)

local RemoteGuard = require(script.Parent.Parent.Network.RemoteGuard)
local Validate = require(script.Parent.Parent.Network.Validate)

local PROMPT_NAME = "TravelPrompt"
local MAX_WORLD_ID_LENGTH = 16
local WORLD_NAMES = { Main = "your zoo", Trade = "the Trade Plaza" }

local TravelService = {}

local services
local lastTravelAt: { [Player]: number } = {}
local travellingPlayers: { [Player]: boolean } = {}
-- Place id of trips aimed at a specific server, kept to retry them as a normal teleport.
local targetedTrips: { [Player]: number } = {}

local function notify(player: Player, message: string, kind: string)
	services.StateService.notify(player, message, kind)
end

local function startTeleport(player: Player, placeId: number, serverInstanceId: string?): (boolean, any)
	return pcall(function()
		local options = Instance.new("TeleportOptions")
		if serverInstanceId then
			options.ServerInstanceId = serverInstanceId
		end
		TeleportService:TeleportAsync(placeId, { player }, options)
	end)
end

local function findTargetServer(player: Player, worldId: string): string?
	local directoryService = services.PlazaDirectoryService
	if worldId ~= "Trade" or not directoryService then
		return nil
	end
	return directoryService.findTradeServerFor(player)
end

--[[
	Sends the player to `worldId`. Returns false (and tells the player why) when the
	trip is not possible right now.
]]
function TravelService.travel(player: Player, worldId: string): (boolean, string?)
	if worldId ~= "Main" and worldId ~= "Trade" then
		return false, "Unknown destination"
	end
	if worldId == Worlds.getCurrent() then
		return false, "You are already there"
	end
	if not services.DataService.get(player) then
		return false, "Still loading"
	end
	local placeId = Worlds.getPlaceId(worldId)
	if placeId == 0 then
		notify(player, "The Trade Plaza is coming soon!", "info")
		return false, "Coming soon"
	end
	if RunService:IsStudio() then
		notify(player, `Teleports only work in the published game (would go to {WORLD_NAMES[worldId]}).`, "info")
		return false, "Not available in Studio"
	end
	local now = os.clock()
	if travellingPlayers[player] or (lastTravelAt[player] or 0) + TradeConfig.TRAVEL_COOLDOWN_SECONDS > now then
		return false, "Already travelling"
	end
	lastTravelAt[player] = now
	travellingPlayers[player] = true

	-- Leave nothing half-done behind (an open trade, a booth with listings...).
	for _, hookOwner in { services.TradeService, services.BoothService } do
		if hookOwner and hookOwner.onPlayerTravelling then
			hookOwner.onPlayerTravelling(player)
		end
	end

	notify(player, `Travelling to {WORLD_NAMES[worldId]}...`, "info")
	services.DataService.save(player)
	local targetServer = findTargetServer(player, worldId)
	if not player.Parent then
		return false, "Left the game"
	end
	targetedTrips[player] = if targetServer then placeId else nil
	local isOk, failure = startTeleport(player, placeId, targetServer)
	if not isOk and targetServer then
		targetedTrips[player] = nil
		warn(`[TravelService] Targeted teleport of {player.Name} failed ({failure}); using a normal one.`)
		isOk, failure = startTeleport(player, placeId, nil)
	end
	if not isOk then
		travellingPlayers[player] = nil
		warn(`[TravelService] Teleport of {player.Name} failed: {failure}`)
		notify(player, "Travel failed, please try again!", "error")
		return false, "Teleport failed"
	end
	return true
end

local function watchPrompt(prompt: Instance)
	if not prompt:IsA("ProximityPrompt") or prompt.Name ~= PROMPT_NAME then
		return
	end
	prompt.Triggered:Connect(function(player)
		local destination = prompt:GetAttribute("Destination")
		if type(destination) == "string" then
			TravelService.travel(player, destination)
		end
	end)
end

function TravelService.init(registry)
	services = registry
	RemoteGuard.onInvoke("TravelToWorld", function(player, worldId)
		if not Validate.isText(worldId, MAX_WORLD_ID_LENGTH) then
			return false, "Unknown destination"
		end
		return TravelService.travel(player, worldId)
	end, { cooldownSeconds = 1 })
end

function TravelService.start()
	for _, descendant in workspace:GetDescendants() do
		watchPrompt(descendant)
	end
	workspace.DescendantAdded:Connect(watchPrompt)

	TeleportService.TeleportInitFailed:Connect(function(player, _result, errorMessage)
		-- The chosen server filled up or closed meanwhile: let Roblox pick one instead.
		local retryPlaceId = targetedTrips[player]
		targetedTrips[player] = nil
		if retryPlaceId and player.Parent then
			warn(`[TravelService] Targeted teleport of {player.Name} failed ({errorMessage}); using a normal one.`)
			if startTeleport(player, retryPlaceId, nil) then
				return
			end
		end
		travellingPlayers[player] = nil
		warn(`[TravelService] Teleport init failed for {player.Name}: {errorMessage}`)
		if player.Parent then
			notify(player, "Travel failed, please try again!", "error")
		end
	end)
end

function TravelService.unloadPlayer(player: Player)
	lastTravelAt[player] = nil
	travellingPlayers[player] = nil
	targetedTrips[player] = nil
end

function TravelService.isTravelling(player: Player): boolean
	return travellingPlayers[player] == true
end

return TravelService
