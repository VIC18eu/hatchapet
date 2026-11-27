--[[
	HudSession: what the HUD pieces share - the HUD's ScreenGui, the red "!" badges on its
	buttons (by menu key, plus "Gift"), the edge margin and the next playtime gift.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Rewards = require(Shared.Config.Rewards)

local HudSession = {
	-- Screen pixels between the HUD and the screen edge on compact screens.
	EDGE = 12,
	screenGui = (nil :: any) :: ScreenGui,
	badges = {} :: { [string]: Frame },
}

-- Next playtime gift that is not claimed yet, with seconds remaining (<= 0 means ready).
function HudSession.getNextGift(state): (number?, number)
	local playtime = state and state.playtime
	if not playtime then
		return nil, 0
	end
	local elapsed = workspace:GetServerTimeNow() - playtime.sessionStartedAt
	for index, gift in Rewards.PLAYTIME_GIFTS do
		if not table.find(playtime.claimed, index) then
			return index, gift.seconds - elapsed
		end
	end
	return nil, 0
end

return HudSession
