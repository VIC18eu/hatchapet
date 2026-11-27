--[[
	RemoteGuard: the single door every client request walks through.

	Services never set OnServerInvoke / OnServerEvent themselves. They register their
	handler here, and the guard:
	  1. throttles each player per remote, so spamming a remote can never flood the
	     server or farm something faster than the game intends;
	  2. runs the handler protected, so a bug is logged on the server (with the remote
	     and player name) and the client just gets a polite failure.

	Arguments are still checked inside each handler (see Validate), because only the
	handler knows what a correct argument looks like.

	  RemoteGuard.onInvoke("SellPet", function(player, uid) ... end)
	  RemoteGuard.onInvoke("RequestSpin", onSpin, { cooldownSeconds = 0.4 })
	  RemoteGuard.onEvent("CompleteTutorial", onCompleteTutorial)

	Throttling is a token bucket: a player may fire `burst` requests at once, then
	`maxPerSecond` per second after that.
]]

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Remotes = require(Shared.Remotes)

export type Options = {
	-- Sustained requests per second a player may send to this remote.
	maxPerSecond: number?,
	-- Requests a player may send at once before throttling kicks in.
	burst: number?,
	-- Shortcut for "at most one request every N seconds".
	cooldownSeconds: number?,
}

type Bucket = { tokens: number, updatedAt: number }
type Limit = { maxPerSecond: number, burst: number }

local DEFAULT_MAX_PER_SECOND = 10
local DEFAULT_BURST = 15

local THROTTLED_MESSAGE = "Slow down!"
local FAILED_MESSAGE = "Something went wrong, please try again."

local RemoteGuard = {}

-- bucketsByPlayer[player][remoteName] = that player's token bucket for that remote
local bucketsByPlayer: { [Player]: { [string]: Bucket } } = {}

local function resolveLimit(options: Options?): Limit
	if options and options.cooldownSeconds then
		return { maxPerSecond = 1 / options.cooldownSeconds, burst = 1 }
	end
	return {
		maxPerSecond = (options and options.maxPerSecond) or DEFAULT_MAX_PER_SECOND,
		burst = (options and options.burst) or DEFAULT_BURST,
	}
end

-- Spends one token from the player's bucket; false when the bucket is empty.
local function tryTakeToken(player: Player, remoteName: string, limit: Limit): boolean
	local buckets = bucketsByPlayer[player]
	if not buckets then
		buckets = {}
		bucketsByPlayer[player] = buckets
	end

	local now = os.clock()
	local bucket = buckets[remoteName]
	if not bucket then
		bucket = { tokens = limit.burst, updatedAt = now }
		buckets[remoteName] = bucket
	end

	local refilled = (now - bucket.updatedAt) * limit.maxPerSecond
	bucket.tokens = math.min(limit.burst, bucket.tokens + refilled)
	bucket.updatedAt = now

	if bucket.tokens < 1 then
		return false
	end
	bucket.tokens -= 1
	return true
end

local function reportFailure(remoteName: string, player: Player, failure: unknown)
	warn(`[RemoteGuard] {remoteName} failed for {player.Name}: {failure}`)
end

-- Registers the handler of a RemoteFunction. Its return values go back to the client.
function RemoteGuard.onInvoke(remoteName: string, handler: (Player, ...any) -> ...any, options: Options?)
	local limit = resolveLimit(options)
	Remotes.getFunction(remoteName).OnServerInvoke = function(player: Player, ...)
		if not tryTakeToken(player, remoteName, limit) then
			return false, THROTTLED_MESSAGE
		end
		local results = table.pack(pcall(handler, player, ...))
		local isOk = results[1]
		if not isOk then
			reportFailure(remoteName, player, results[2])
			return false, FAILED_MESSAGE
		end
		return table.unpack(results, 2, results.n)
	end
end

-- Registers a listener for a client -> server RemoteEvent. Throttled calls are dropped.
function RemoteGuard.onEvent(remoteName: string, handler: (Player, ...any) -> (), options: Options?)
	local limit = resolveLimit(options)
	Remotes.getEvent(remoteName).OnServerEvent:Connect(function(player: Player, ...)
		if not tryTakeToken(player, remoteName, limit) then
			return
		end
		local isOk, failure = pcall(handler, player, ...)
		if not isOk then
			reportFailure(remoteName, player, failure)
		end
	end)
end

Players.PlayerRemoving:Connect(function(player)
	bucketsByPlayer[player] = nil
end)

return table.freeze(RemoteGuard)
