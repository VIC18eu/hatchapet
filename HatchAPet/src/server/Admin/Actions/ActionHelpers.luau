--[[
	ActionHelpers: small tools shared by the admin action modules (Admin/Actions).

	Every action handler receives a Context and returns (isSuccess, message for the admin).
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local AdminConfig = require(Shared.Config.Admin)
local NumberFormat = require(Shared.Util.NumberFormat)

-- Longest a "permanent" event or boost runs (an admin can always stop it earlier).
local MAX_TIMED_SECONDS = 24 * 3600

export type Context = {
	admin: Player,
	target: Player?,
	args: { [string]: any },
	services: any,
	adminService: any,
}

export type Handler = (context: Context) -> (boolean, string)

local ActionHelpers = {}

function ActionHelpers.getHumanoid(player: Player): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

function ActionHelpers.getRootPart(player: Player): BasePart?
	local character = player.Character
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	return if rootPart and rootPart:IsA("BasePart") then rootPart else nil
end

-- "permanently" for 0 seconds, otherwise "for 1h 30m".
function ActionHelpers.describeDuration(seconds: number): string
	return if seconds == 0 then "permanently" else `for {NumberFormat.duration(seconds)}`
end

-- 0 ("permanent") and very long durations become MAX_TIMED_SECONDS.
function ActionHelpers.capDuration(seconds: number): number
	return if seconds == 0 then MAX_TIMED_SECONDS else math.min(seconds, MAX_TIMED_SECONDS)
end

function ActionHelpers.notify(context: Context, player: Player, message: string, kind: string?)
	context.services.StateService.notify(player, message, kind or "info")
end

function ActionHelpers.countKeys(dictionary): number
	local count = 0
	for _ in dictionary do
		count += 1
	end
	return count
end

-- Moderators may only give temporary bans; returns why the duration is refused, or nil.
function ActionHelpers.getBanDurationError(context: Context, duration: number): string?
	local isModerator = context.adminService.getLevel(context.admin) < AdminConfig.getLevel("Admin")
	if isModerator and (duration == 0 or duration > AdminConfig.MODERATOR_MAX_BAN_SECONDS) then
		return `Moderators can ban for at most {NumberFormat.duration(AdminConfig.MODERATOR_MAX_BAN_SECONDS)}`
	end
	return nil
end

-- Looks up the account typed in args.user (name or UserId): (userId, name) or (nil, nil, error).
function ActionHelpers.resolveUser(context: Context): (number?, string?, string?)
	local userId, name = context.adminService.resolveUser(context.args.user)
	if not userId then
		return nil, nil, "No Roblox account with that name"
	end
	return userId, name, nil
end

return table.freeze(ActionHelpers)
