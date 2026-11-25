--[[
	Friend bonus: playing in the same server as at least one Roblox friend gives
	`Economy.FRIEND_INCOME_BONUS` extra pen income (EconomyService multiplies it in).

	Friendships are looked up once per pair when a player joins (`Player:IsFriendsWith`
	is a web call, so it runs in its own thread and never delays the load) and kept in
	memory until one of them leaves. The number of friends in the server is published
	as the `FriendsInServer` player attribute for the HUD.
]]

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Economy = require(Shared.Config.Economy)

local FRIENDS_ATTRIBUTE = "FriendsInServer"

local FriendService = {}

local services
local friendsOf: { [Player]: { [Player]: boolean } } = {}

local function getFriendCount(player: Player): number
	local count = 0
	for _ in friendsOf[player] or {} do
		count += 1
	end
	return count
end

local function publish(player: Player)
	if player.Parent then
		player:SetAttribute(FRIENDS_ATTRIBUTE, getFriendCount(player))
	end
end

local function isFriendsWith(player: Player, other: Player): boolean
	local isOk, result = pcall(player.IsFriendsWith, player, other.UserId)
	return isOk and result == true
end

local function link(player: Player, other: Player)
	local playerFriends, otherFriends = friendsOf[player], friendsOf[other]
	-- Either one may have left while the web call was running.
	if not playerFriends or not otherFriends then
		return
	end
	local isNewFriend = not playerFriends[other]
	playerFriends[other] = true
	otherFriends[player] = true
	publish(player)
	publish(other)
	if isNewFriend then
		local percent = math.round(Economy.FRIEND_INCOME_BONUS * 100)
		services.StateService.notify(other, `👥 Your friend {player.DisplayName} joined! +{percent}% income`, "success")
		services.StateService.notify(player, `👥 Playing with {other.DisplayName}: +{percent}% income`, "success")
	end
end

function FriendService.init(registry)
	services = registry
end

function FriendService.loadPlayer(player: Player)
	friendsOf[player] = {}
	publish(player)
	for _, other in Players:GetPlayers() do
		if other ~= player and friendsOf[other] then
			task.spawn(function()
				if isFriendsWith(player, other) then
					link(player, other)
				end
			end)
		end
	end
end

function FriendService.unloadPlayer(player: Player)
	local friends = friendsOf[player]
	friendsOf[player] = nil
	for other in friends or {} do
		local otherFriends = friendsOf[other]
		if otherFriends then
			otherFriends[player] = nil
			publish(other)
		end
	end
end

-- Pen income multiplier: the bonus applies once, however many friends are here.
function FriendService.getIncomeMultiplier(player: Player): number
	return if getFriendCount(player) > 0 then 1 + Economy.FRIEND_INCOME_BONUS else 1
end

return FriendService
