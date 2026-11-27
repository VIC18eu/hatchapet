--[[
	AbilityEffects: what pet abilities look like (server: TraitService/PetAbilities).

	  Lightning        - a bolt from the sky onto the pet, flash and "+$" popup (Electrified)
	  Stork            - a little bird flies from the pet to the incubator, feathers burst
	  Fossil           - a puff of dirt where the fossil popped out
	  Bottle           - a splash of water where the bottle washed up
	  StarFall         - a star streaks down from the sky and lands in the pen
	  PickupCollected  - sparkles and a popup with what the pickup gave (server text)
	  Stampede         - the Wild pets run fast (attribute "RushUntil", WorldController),
	                     kick up dust, and the owner sees the payout

	Each handler gets the event payload and whether this player owns the pet.
]]

local Debris = game:GetService("Debris")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local NumberFormat = require(Shared.Util.NumberFormat)

local SoundController = require(script.Parent.Parent.SoundController)
local EffectColors = require(script.Parent.EffectColors)
local EffectParts = require(script.Parent.EffectParts)

local BOLT_HEIGHT = 70
local BOLT_SEGMENTS = 7
local BOLT_SECONDS = 0.35
local STORK_FLIGHT_SECONDS = 1.3
local STORK_ARC_HEIGHT = 9
local STAR_FALL_HEIGHT = 80
local STAR_FALL_OFFSET = 45
local STAR_TRAIL_INTERVAL = 0.03
local DUST_PUFFS_PER_RUNNER = 4
local DUST_PUFF_INTERVAL = 0.8
local DEFAULT_STAMPEDE_SECONDS = 4
local DEFAULT_STAR_FALL_SECONDS = 1
local POPUP_TONE_COLORS: { [string]: Color3 } = {
	money = EffectColors.MONEY,
	gold = EffectColors.GOLD,
	crystal = EffectColors.CRYSTAL,
	ocean = EffectColors.WATER,
	star = EffectColors.STAR,
	ice = EffectColors.ICE,
}

local random = EffectParts.random
local part = EffectParts.part
local burst = EffectParts.burst
local popup = EffectParts.popup

-- Lightning -------------------------------------------------------------------------------------

-- Jagged points from high in the sky down to `target`.
local function getBoltPoints(target: Vector3): { Vector3 }
	local points = { target + Vector3.new(random:NextNumber(-8, 8), BOLT_HEIGHT, random:NextNumber(-8, 8)) }
	for index = 1, BOLT_SEGMENTS - 1 do
		local along = points[1]:Lerp(target, index / BOLT_SEGMENTS)
		table.insert(points, along + Vector3.new(random:NextNumber(-2.5, 2.5), 0, random:NextNumber(-2.5, 2.5)))
	end
	table.insert(points, target)
	return points
end

local function flashLight(position: Vector3, seconds: number)
	local flash = part({ Size = Vector3.one * 0.2, Transparency = 1, Position = position })
	local light = EffectParts.addLight(flash, EffectColors.ELECTRIC, 8, 26)
	TweenService:Create(light, TweenInfo.new(seconds), { Brightness = 0 }):Play()
	Debris:AddItem(flash, seconds + 0.1)
end

local function drawBolt(target: Vector3)
	local points = getBoltPoints(target)
	for index = 1, #points - 1 do
		local from, to = points[index], points[index + 1]
		local segment = part({
			Size = Vector3.new(0.45, 0.45, (to - from).Magnitude),
			CFrame = CFrame.lookAt((from + to) / 2, to),
			Color = EffectColors.ELECTRIC,
			Material = Enum.Material.Neon,
		})
		EffectParts.fadeAndDestroy(segment, BOLT_SECONDS)
	end
	flashLight(target + Vector3.new(0, 2, 0), BOLT_SECONDS * 1.5)
	burst(target, { EffectColors.ELECTRIC, EffectColors.WHITE }, 10, 18, 0.3)
end

local function onLightning(payload, isOwner: boolean)
	local model = EffectParts.findPetModel(payload.ownerUserId, payload.uid)
	if not model then
		return
	end
	local top = EffectParts.getTopOf(model)
	if not EffectParts.isVisible(top) then
		return
	end
	drawBolt(top)
	if EffectParts.isAudible(top) then
		SoundController.play("Thunder")
		SoundController.play("Zap")
	end
	if isOwner then
		popup(top + Vector3.new(0, 2, 0), EffectParts.getMoneyText(payload.amount, "⚡"), EffectColors.ELECTRIC)
	end
end

-- Stork -----------------------------------------------------------------------------------------

local function getArcPoint(from: Vector3, to: Vector3, progress: number): Vector3
	return from:Lerp(to, progress) + Vector3.new(0, math.sin(progress * math.pi) * STORK_ARC_HEIGHT, 0)
end

-- A tiny white bird (body, wings, beak) flying in an arc from the pet to the incubator.
local function flyStork(from: Vector3, to: Vector3, onArrive: () -> ())
	local function birdPart(size: Vector3, color: Color3): Part
		return part({ Size = size, Color = color, Material = Enum.Material.SmoothPlastic })
	end
	local body = birdPart(Vector3.new(0.9, 0.8, 1.4), EffectColors.STORK)
	local beak = birdPart(Vector3.new(0.25, 0.25, 0.8), EffectColors.STORK_BEAK)
	local leftWing = birdPart(Vector3.new(1.6, 0.15, 0.8), EffectColors.STORK)
	local rightWing = birdPart(Vector3.new(1.6, 0.15, 0.8), EffectColors.STORK)

	EffectParts.animate(STORK_FLIGHT_SECONDS, function(progress, now)
		local position = getArcPoint(from, to, progress)
		local ahead = getArcPoint(from, to, math.min(1, progress + 0.05))
		local facing = if (ahead - position).Magnitude > 0.01 then CFrame.lookAt(position, ahead) else CFrame.new(position)
		local flap = math.sin(now * 25) * 0.6
		body.CFrame = facing
		beak.CFrame = facing * CFrame.new(0, 0.1, -1.0)
		leftWing.CFrame = facing * CFrame.new(-0.45, 0.2, 0) * CFrame.Angles(0, 0, flap) * CFrame.new(-0.8, 0, 0)
		rightWing.CFrame = facing * CFrame.new(0.45, 0.2, 0) * CFrame.Angles(0, 0, -flap) * CFrame.new(0.8, 0, 0)
	end, function()
		for _, birdPiece in { body, beak, leftWing, rightWing } do
			birdPiece:Destroy()
		end
		onArrive()
	end)
end

local function onStork(payload, isOwner: boolean)
	local target = EffectParts.getVisiblePoint(payload.target)
	if not target then
		return
	end
	local model = EffectParts.findPetModel(payload.ownerUserId, payload.uid)
	local from = if model then EffectParts.getTopOf(model) else target + Vector3.new(0, 12, 12)
	flyStork(from, target + Vector3.new(0, 1.5, 0), function()
		burst(target + Vector3.new(0, 1.5, 0), { EffectColors.STORK, EffectColors.FEATHER }, 12, 10, 0.35)
		if isOwner then
			popup(target + Vector3.new(0, 3, 0), `-{NumberFormat.duration(tonumber(payload.seconds) or 0)} 🪶`, EffectColors.TIME_SAVED)
			if EffectParts.isAudible(target) then
				SoundController.play("Insert")
			end
		end
	end)
end

-- Pickups appearing and being collected ----------------------------------------------------------

local function onFossil(payload, isOwner: boolean)
	local position = EffectParts.burstAt(payload, { EffectColors.DIRT, EffectColors.DARK_DIRT }, 14, 14, 0.45)
	if position and isOwner and payload.isGolden then
		SoundController.play("HatchRare")
	end
end

local function onBottle(payload, isOwner: boolean)
	local position = EffectParts.burstAt(payload, { EffectColors.WATER, EffectColors.FOAM }, 16, 13, 0.35)
	if position and isOwner and EffectParts.isAudible(position) then
		SoundController.play("Insert", { playbackSpeed = 1.3 })
	end
end

local function dropStarTrail(position: Vector3)
	local trail = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.9, Color = EffectColors.STAR, Material = Enum.Material.Neon, Position = position })
	TweenService:Create(trail, TweenInfo.new(0.4), { Size = Vector3.one * 0.1, Transparency = 1 }):Play()
	Debris:AddItem(trail, 0.5)
end

-- A glowing star with a fading trail that streaks down onto the pen in `payload.seconds`.
local function onStarFall(payload, isOwner: boolean)
	local target = EffectParts.getVisiblePoint(payload.position)
	if not target then
		return
	end
	local seconds = math.max(0.2, tonumber(payload.seconds) or DEFAULT_STAR_FALL_SECONDS)
	local start = target + Vector3.new(random:NextNumber(-1, 1) * STAR_FALL_OFFSET, STAR_FALL_HEIGHT, random:NextNumber(-1, 1) * STAR_FALL_OFFSET)
	local star = part({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.6, Color = EffectColors.STAR, Material = Enum.Material.Neon, Position = start })
	EffectParts.addLight(star, EffectColors.STAR, 4, 22)

	local lastTrailAt = 0
	EffectParts.animate(seconds, function(progress, now)
		-- Speeds up as it falls (progress squared).
		local position = start:Lerp(target, progress * progress)
		star.Position = position
		if now - lastTrailAt > STAR_TRAIL_INTERVAL then
			lastTrailAt = now
			dropStarTrail(position)
		end
	end, function()
		star:Destroy()
		burst(target + Vector3.new(0, 0.5, 0), { EffectColors.STAR, EffectColors.WHITE }, 22, 18, 0.35)
		if isOwner or EffectParts.isAudible(target) then
			SoundController.play("Zap", { playbackSpeed = 1.6 })
		end
	end)
end

local function onPickupCollected(payload, isOwner: boolean)
	local position = EffectParts.getVisiblePoint(payload.position)
	if not position then
		return
	end
	local color = POPUP_TONE_COLORS[payload.tone] or EffectColors.MONEY
	local isGold = payload.tone == "gold"
	burst(position + Vector3.new(0, 1, 0), { color, EffectColors.WHITE }, if isGold then 24 else 12, 16, 0.35)
	if isOwner and type(payload.text) == "string" then
		popup(position + Vector3.new(0, 3, 0), payload.text, color)
		SoundController.play(if payload.tone == "money" or isGold then "Coins" else "Success")
	end
end

-- Stampede --------------------------------------------------------------------------------------

-- Dust puffs while the pet runs (its position is read again for each puff).
local function kickUpDust(model: Model)
	task.spawn(function()
		for _ = 1, DUST_PUFFS_PER_RUNNER do
			if not model.Parent then
				return
			end
			burst(model:GetPivot().Position, { EffectColors.DUST, EffectColors.DARK_DUST }, 5, 8, 0.4)
			task.wait(DUST_PUFF_INTERVAL)
		end
	end)
end

-- Makes every visible runner sprint; returns the top of the first one (for the popup).
local function startRunners(payload): Vector3?
	local rushUntil = workspace:GetServerTimeNow() + (tonumber(payload.seconds) or DEFAULT_STAMPEDE_SECONDS)
	local firstTop: Vector3? = nil
	for _, uid in payload.runners do
		local model = EffectParts.findPetModel(payload.ownerUserId, uid)
		if not model then
			continue
		end
		local top = EffectParts.getTopOf(model)
		if not EffectParts.isVisible(top) then
			continue
		end
		firstTop = firstTop or top
		model:SetAttribute("RushUntil", rushUntil)
		kickUpDust(model)
	end
	return firstTop
end

local function onStampede(payload, isOwner: boolean)
	if type(payload.runners) ~= "table" then
		return
	end
	local firstTop = startRunners(payload)
	if isOwner and firstTop then
		local text = `{EffectParts.getMoneyText(payload.amount, "🐾")} x{tonumber(payload.kinds) or 1} kinds`
		popup(firstTop + Vector3.new(0, 2, 0), text, EffectColors.MONEY)
		SoundController.play("Coins")
	end
end

return table.freeze({
	Lightning = onLightning,
	Stork = onStork,
	Fossil = onFossil,
	Bottle = onBottle,
	StarFall = onStarFall,
	PickupCollected = onPickupCollected,
	Stampede = onStampede,
})
