--[[
	HubEventEffects: what the things anyone can hit look like.

	  MeteorFall / MeteorHit / MeteorBreak / MeteorCrumble - the Meteor Shower in the hub
	                                                         (server: MeteorService)
	  Pinata / PinataHit / PinataBreak - a piñata hung in a pen (server: TraitService/Pinatas):
	                                     confetti, a wobble and popups

	Hitters see what they earned; owners see what their piñata paid them.
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local SoundController = require(script.Parent.Parent.SoundController)
local EffectColors = require(script.Parent.EffectColors)
local EffectParts = require(script.Parent.EffectParts)

local localPlayer = Players.LocalPlayer

local METEOR_FALL_HEIGHT = 160
local METEOR_FALL_OFFSET = 120
local METEOR_TRAIL_INTERVAL = 0.025
local DEFAULT_METEOR_FALL_SECONDS = 1.4
local PINATA_WOBBLE_STEPS = 8
local PINATA_WOBBLE_ANGLE = math.rad(18)
local PINATA_MATCH_DISTANCE = 0.5

local random = EffectParts.random
local burst = EffectParts.burst
local popup = EffectParts.popup
local getMoneyText = EffectParts.getMoneyText

local function isLocalPlayer(userId: unknown): boolean
	return userId == localPlayer.UserId
end

-- Meteors ---------------------------------------------------------------------------------------

local function dropMeteorTrail(position: Vector3)
	local trail = EffectParts.part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 2.4, Color = EffectColors.METEOR_TRAIL, Material = Enum.Material.Neon, Position = position })
	TweenService:Create(trail, TweenInfo.new(0.5), { Size = Vector3.one * 0.2, Transparency = 1, Color = EffectColors.METEOR_ASH }):Play()
	Debris:AddItem(trail, 0.6)
end

local function landMeteor(target: Vector3)
	if EffectParts.isVisible(target) then
		burst(target + Vector3.new(0, 1, 0), { EffectColors.METEOR, EffectColors.ROCK, EffectColors.METEOR_SPARK }, 30, 26, 0.5)
	end
	if EffectParts.isAudible(target) then
		SoundController.play("Thunder", { playbackSpeed = 1.3 })
	end
end

-- A burning rock streaks down from a random side of the sky (seen from anywhere in the hub).
local function onMeteorFall(payload, _isOwner: boolean)
	local target = payload.position
	if typeof(target) ~= "Vector3" then
		return
	end
	local seconds = math.max(0.3, tonumber(payload.seconds) or DEFAULT_METEOR_FALL_SECONDS)
	local angle = random:NextNumber(0, math.pi * 2)
	local start = target + Vector3.new(math.cos(angle) * METEOR_FALL_OFFSET, METEOR_FALL_HEIGHT, math.sin(angle) * METEOR_FALL_OFFSET)
	local rock = EffectParts.part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 3.5, Color = EffectColors.METEOR, Material = Enum.Material.Neon, Position = start })
	EffectParts.addLight(rock, EffectColors.METEOR, 5, 40)

	local lastTrailAt = 0
	EffectParts.animate(seconds, function(progress, now)
		local position = start:Lerp(target, progress)
		rock.Position = position
		if now - lastTrailAt > METEOR_TRAIL_INTERVAL then
			lastTrailAt = now
			dropMeteorTrail(position)
		end
	end, function()
		rock:Destroy()
		landMeteor(target)
	end)
end

local function onMeteorHit(payload, _isOwner: boolean)
	local position = EffectParts.getVisiblePoint(payload.position)
	if not position then
		return
	end
	burst(position + Vector3.new(0, 2, 0), { EffectColors.ROCK, EffectColors.METEOR }, 5, 12, 0.35)
	if isLocalPlayer(payload.hitterUserId) then
		popup(position + Vector3.new(random:NextNumber(-1, 1), 4, 0), getMoneyText(payload.amount, "☄️"), EffectColors.MONEY)
		SoundController.play("PinataHit", { playbackSpeed = random:NextNumber(0.55, 0.75) })
	end
end

-- Everyone who mined the meteor gets a share; `payload.rewards` is keyed by user id text.
local function showMyMeteorReward(payload, position: Vector3)
	local reward = type(payload.rewards) == "table" and payload.rewards[tostring(localPlayer.UserId)]
	if type(reward) ~= "table" then
		return
	end
	popup(position + Vector3.new(0, 5, 0), getMoneyText(reward.money, "☄️"), EffectColors.GOLD)
	if (tonumber(reward.crystals) or 0) > 0 then
		popup(position + Vector3.new(0, 3.5, 0), `+💎 {reward.crystals}`, EffectColors.CRYSTAL)
	end
	SoundController.play("Coins")
end

local function onMeteorBreak(payload, _isOwner: boolean)
	local position = payload.position
	if typeof(position) ~= "Vector3" then
		return
	end
	if EffectParts.isVisible(position) then
		burst(position + Vector3.new(0, 1.5, 0), { EffectColors.ROCK, EffectColors.METEOR, EffectColors.METEOR_SPARK }, 40, 24, 0.5)
	end
	showMyMeteorReward(payload, position)
end

local function onMeteorCrumble(payload, _isOwner: boolean)
	EffectParts.burstAt(payload, { EffectColors.ROCK, EffectColors.DUST }, 16, 8, 0.45)
end

-- Piñatas ---------------------------------------------------------------------------------------

-- The piñata model in the owner's plot whose body sits at `center`.
local function findPinataModel(ownerUserId: number, center: Vector3): Model?
	local plot = EffectParts.findPlotOf(ownerUserId)
	local drops = plot and plot:FindFirstChild("TraitDrops")
	if not drops then
		return nil
	end
	for _, model in drops:GetChildren() do
		local bodyCenter = model:GetAttribute("BodyCenter")
		if model:IsA("Model") and typeof(bodyCenter) == "Vector3" and (bodyCenter - center).Magnitude < PINATA_MATCH_DISTANCE then
			return model
		end
	end
	return nil
end

-- Swings the piñata on this client only; the server never moves it.
local function wobblePinata(model: Model)
	if model:GetAttribute("IsWobbling") then
		return
	end
	model:SetAttribute("IsWobbling", true)
	local original = model:GetPivot()
	task.spawn(function()
		for step = 1, PINATA_WOBBLE_STEPS do
			if not model.Parent then
				return
			end
			-- A swing that dies down over the steps.
			local angle = PINATA_WOBBLE_ANGLE * math.sin(step * 1.6) * (1 - step / (PINATA_WOBBLE_STEPS + 1))
			model:PivotTo(original * CFrame.Angles(angle, 0, angle * 0.5))
			task.wait(0.03)
		end
		if model.Parent then
			model:PivotTo(original)
			model:SetAttribute("IsWobbling", false)
		end
	end)
end

local function onPinata(payload, _isOwner: boolean)
	local position = EffectParts.getVisiblePoint(payload.position)
	if position then
		burst(position, EffectColors.CONFETTI, 16, 14, 0.3)
	end
end

-- The hitter sees their share; the owner sees theirs (a little to the side each time).
local function showPinataHitPopup(payload, position: Vector3, isOwner: boolean, isHitter: boolean)
	if isHitter and not isOwner then
		popup(position + Vector3.new(0, 2.5, 0), getMoneyText(payload.hitterAmount, "🪅"), EffectColors.MONEY)
	elseif isOwner then
		popup(position + Vector3.new(random:NextNumber(-1, 1), 2.5, 0), getMoneyText(payload.ownerAmount, "🪅"), EffectColors.MONEY)
	end
end

local function onPinataHit(payload, isOwner: boolean)
	local position = EffectParts.getVisiblePoint(payload.position)
	if not position then
		return
	end
	local model = findPinataModel(payload.ownerUserId, position)
	if model then
		wobblePinata(model)
	end
	burst(position, EffectColors.CONFETTI, 6, 12, 0.25)
	local isHitter = isLocalPlayer(payload.hitterUserId)
	showPinataHitPopup(payload, position, isOwner, isHitter)
	if isHitter or (isOwner and EffectParts.isAudible(position)) then
		SoundController.play("PinataHit", { playbackSpeed = random:NextNumber(0.75, 1.1) })
	end
end

local function onPinataBreak(payload, isOwner: boolean)
	local position = EffectParts.getVisiblePoint(payload.position)
	if not position then
		return
	end
	burst(position, EffectColors.CONFETTI, 40, 22, 0.35)
	if isOwner then
		popup(position + Vector3.new(0, 4, 0), getMoneyText(payload.amount, "🎉"), EffectColors.GOLD)
		SoundController.play("Coins")
	end
end

return table.freeze({
	MeteorFall = onMeteorFall,
	MeteorHit = onMeteorHit,
	MeteorBreak = onMeteorBreak,
	MeteorCrumble = onMeteorCrumble,
	Pinata = onPinata,
	PinataHit = onPinataHit,
	PinataBreak = onPinataBreak,
})
