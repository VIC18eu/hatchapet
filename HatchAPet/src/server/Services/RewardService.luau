--[[
	Daily streak rewards, session playtime gifts and promo codes.
	`RewardService.grant` is also used by QuestService.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Crystals = require(Shared.Config.Crystals)
local Economy = require(Shared.Config.Economy)
local NumberFormat = require(Shared.Util.NumberFormat)
local Rewards = require(Shared.Config.Rewards)

local RemoteGuard = require(script.Parent.Parent.Network.RemoteGuard)
local Validate = require(script.Parent.Parent.Network.Validate)

local MAX_CODE_LENGTH = 32

local RewardService = {}

local services
local sessionStartedAt: { [Player]: number } = {}
local claimedPlaytimeGifts: { [Player]: { [number]: boolean } } = {}

local function getDailyInfo(data)
	local now = os.time()
	local lastClaimAt = data.daily.lastClaimAt
	local isStreakBroken = lastClaimAt > 0 and now - lastClaimAt > Rewards.DAILY_STREAK_BREAK_SECONDS
	local streak = if isStreakBroken then 0 else data.daily.streak
	local nextClaimAt = if lastClaimAt == 0 then 0 else lastClaimAt + Rewards.DAILY_RESET_SECONDS
	return {
		canClaim = now >= nextClaimAt,
		dayIndex = streak % #Rewards.DAILY_REWARDS + 1,
		nextClaimAt = nextClaimAt,
		streak = streak,
	}
end

-- Grants a reward (plus its bonus crystals) and returns a short readable description.
function RewardService.grant(player: Player, reward: Rewards.Reward, source: string): string
	local parts = {}
	if reward.kind == "Money" then
		local amount = services.EconomyService.grantIncomeMinutes(player, reward.incomeMinutes or 0, reward.minimum or 0)
		table.insert(parts, NumberFormat.money(amount))
	elseif reward.kind == "Dna" then
		services.DnaService.grantRandomDna(player, reward.minimumRarityOrder or 1, source)
		table.insert(parts, "a DNA")
	end
	if reward.crystals and reward.crystals > 0 then
		services.CrystalService.add(player, reward.crystals, source)
		table.insert(parts, Crystals.format(reward.crystals))
	end
	return table.concat(parts, " + ")
end

local function onClaimDaily(player: Player): (boolean, string?)
	local data = services.DataService.get(player)
	if not data then
		return false
	end
	local info = getDailyInfo(data)
	if not info.canClaim then
		return false, "Come back later!"
	end
	local description = RewardService.grant(player, Rewards.DAILY_REWARDS[info.dayIndex], "daily")
	data.daily.streak = info.streak + 1
	data.daily.lastClaimAt = os.time()
	services.StateService.markDirty(player)
	services.StateService.notify(player, `Day {info.dayIndex} reward: {description}!`, "success")
	return true
end

local function onClaimPlaytimeGift(player: Player, giftIndex: unknown): (boolean, string?)
	if not Validate.isWholeNumber(giftIndex, 1, #Rewards.PLAYTIME_GIFTS) then
		return false
	end
	local index = giftIndex :: number
	local gift = Rewards.PLAYTIME_GIFTS[index]
	local startedAt = sessionStartedAt[player]
	local claimed = claimedPlaytimeGifts[player]
	if not startedAt or not claimed then
		return false
	end
	if claimed[index] then
		return false, "Already claimed"
	end
	if os.time() - startedAt < gift.seconds then
		return false, "Not ready yet"
	end
	claimed[index] = true
	local description = RewardService.grant(player, gift.reward, "playtime")
	services.StateService.markDirty(player)
	services.StateService.notify(player, `Gift opened: {description}!`, "success")
	return true
end

local function onRedeemCode(player: Player, rawCode: unknown): (boolean, string?)
	local data = services.DataService.get(player)
	if not data or not Validate.isText(rawCode, MAX_CODE_LENGTH) then
		return false, "Invalid code"
	end
	local code = string.upper((string.gsub(rawCode :: string, "%s", "")))
	local reward = Rewards.CODES[code]
	if not reward then
		return false, "Invalid code"
	end
	if data.redeemedCodes[code] then
		return false, "Already redeemed"
	end
	data.redeemedCodes[code] = true
	local description = RewardService.grant(player, reward, "code")
	services.StateService.markDirty(player)
	return true, `Code redeemed: {description}!`
end

local function getNextShopGiftAt(data): number
	return data.lastShopGiftAt + Rewards.SHOP_GIFT.cooldownSeconds
end

local function onClaimShopGift(player: Player): (boolean, string?)
	local data = services.DataService.get(player)
	if not data then
		return false
	end
	if os.time() < getNextShopGiftAt(data) then
		return false, "Your next free gift isn't ready yet!"
	end
	data.lastShopGiftAt = os.time()
	local description = RewardService.grant(player, Rewards.SHOP_GIFT.reward, "shopGift")
	services.StateService.markDirty(player)
	return true, `Free gift: {description}!`
end

-- Finishing the tutorial pays a small bonus; skipping it just marks it done.
local function onCompleteTutorial(player: Player, wasSkipped: unknown)
	local data = services.DataService.get(player)
	if not data or data.tutorialCompleted then
		return
	end
	data.tutorialCompleted = true
	if wasSkipped ~= true then
		services.EconomyService.addMoney(player, Economy.TUTORIAL_REWARD_MONEY)
		services.StateService.notify(player, `Tutorial complete! +{NumberFormat.money(Economy.TUTORIAL_REWARD_MONEY)}`, "success")
	end
	services.StateService.markDirty(player)
end

function RewardService.init(registry)
	services = registry
	RemoteGuard.onEvent("CompleteTutorial", onCompleteTutorial)
	RemoteGuard.onInvoke("ClaimShopGift", onClaimShopGift)
	RemoteGuard.onInvoke("ClaimDailyReward", onClaimDaily)
	RemoteGuard.onInvoke("ClaimPlaytimeGift", onClaimPlaytimeGift)
	-- Few tries per second so codes can't be brute-forced.
	RemoteGuard.onInvoke("RedeemCode", onRedeemCode, { maxPerSecond = 0.5, burst = 3 })

	services.StateService.registerProvider("nextShopGiftAt", function(player)
		local data = services.DataService.get(player)
		return if data then getNextShopGiftAt(data) else 0
	end)
	services.StateService.registerProvider("dailyInfo", function(player)
		local data = services.DataService.get(player)
		return data and getDailyInfo(data)
	end)
	services.StateService.registerProvider("playtime", function(player)
		local claimed = {}
		for index in claimedPlaytimeGifts[player] or {} do
			table.insert(claimed, index)
		end
		return { sessionStartedAt = sessionStartedAt[player] or os.time(), claimed = claimed }
	end)
end

function RewardService.loadPlayer(player: Player)
	sessionStartedAt[player] = os.time()
	claimedPlaytimeGifts[player] = {}
end

-- Admin tool: the daily reward becomes claimable again (the streak is kept).
function RewardService.resetDaily(player: Player)
	local data = services.DataService.get(player)
	if data then
		data.daily.lastClaimAt = 0
		services.StateService.markDirty(player)
	end
end

function RewardService.unloadPlayer(player: Player)
	sessionStartedAt[player] = nil
	claimedPlaytimeGifts[player] = nil
end

return RewardService
