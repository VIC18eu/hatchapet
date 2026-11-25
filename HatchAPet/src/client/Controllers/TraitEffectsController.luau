--[[
	Client visuals for pet abilities and the Electrified lightning (server: TraitService).

	Every client gets the "TraitEffect" event and draws it locally if it is close enough
	to see (StreamingEnabled: far pets and props may not exist here, so every lookup is
	optional). Money popups are only shown to the players who got the money.

	  Lightning        - a bolt from the sky onto the pet, flash and "+$" popup
	  Stork            - a little bird flies from the pet to the incubator, feathers burst
	  Fossil           - a puff of dirt where the fossil popped out
	  Bottle           - a splash of water where the bottle washed up
	  StarFall         - a star streaks down from the sky and lands in the pen
	  PickupCollected  - sparkles and a popup with what the pickup gave (server text)
	  Stampede         - the Wild pets run fast (attribute "RushUntil", WorldController),
	                     kick up dust, and the owner sees the payout
	  Pinata / PinataHit / PinataBreak - confetti, wobble and popups
	  Stardust / Lava / LavaCooled / Freeze - bursts where mutation pickups appear
	  Shadow / ShadowPaid - a dark copy of a pen pet follows it, then pays out
	  MeteorFall / MeteorHit / MeteorBreak / MeteorCrumble - the Meteor Shower in the hub
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local NumberFormat = require(Shared.Util.NumberFormat)
local Remotes = require(Shared.Remotes)

local SoundController = require(script.Parent.SoundController)

local localPlayer = Players.LocalPlayer

local VIEW_DISTANCE = 220
local SOUND_DISTANCE = 90
local POPUP_SECONDS = 1.6
local BOLT_HEIGHT = 70
local BOLT_SEGMENTS = 7
local BOLT_SECONDS = 0.35
local STORK_FLIGHT_SECONDS = 1.3
local STORK_ARC_HEIGHT = 9
local STAR_FALL_HEIGHT = 80
local STAR_FALL_OFFSET = 45
local DUST_PUFFS_PER_RUNNER = 4
local METEOR_FALL_HEIGHT = 160
local METEOR_FALL_OFFSET = 120
local SHADOW_OFFSET = Vector3.new(3.5, 0, 2)
local SHADOW_FADE_SECONDS = 0.6

local MONEY_COLOR = Color3.fromRGB(120, 255, 90)
local GOLD_COLOR = Color3.fromRGB(255, 210, 60)
local ELECTRIC_COLOR = Color3.fromRGB(255, 240, 120)
local DIRT_COLOR = Color3.fromRGB(122, 86, 52)
local STORK_COLOR = Color3.fromRGB(245, 245, 250)
local WATER_COLOR = Color3.fromRGB(90, 190, 255)
local FOAM_COLOR = Color3.fromRGB(225, 245, 255)
local STAR_COLOR = Color3.fromRGB(255, 230, 110)
local CRYSTAL_COLOR = Color3.fromRGB(120, 220, 255)
local DUST_COLOR = Color3.fromRGB(196, 170, 120)
local ASTRAL_COLOR = Color3.fromRGB(170, 160, 255)
local LAVA_COLOR = Color3.fromRGB(255, 110, 30)
local STEAM_COLOR = Color3.fromRGB(220, 220, 225)
local ICE_COLOR = Color3.fromRGB(190, 235, 255)
local SHADOW_COLOR = Color3.fromRGB(35, 15, 55)
local METEOR_COLOR = Color3.fromRGB(255, 140, 60)
local ROCK_COLOR = Color3.fromRGB(80, 70, 75)
-- Popup colours for the `tone` of a PickupCollected effect.
local TONE_COLORS: { [string]: Color3 } = {
	money = MONEY_COLOR,
	gold = GOLD_COLOR,
	crystal = CRYSTAL_COLOR,
	ocean = WATER_COLOR,
	star = STAR_COLOR,
	ice = ICE_COLOR,
}
local CONFETTI_COLORS = {
	Color3.fromRGB(255, 90, 160),
	Color3.fromRGB(255, 210, 60),
	Color3.fromRGB(70, 200, 255),
	Color3.fromRGB(120, 230, 90),
	Color3.fromRGB(190, 120, 255),
}

local TraitEffectsController = {}

local effectsFolder: Folder
local random = Random.new()

-- Helpers ---------------------------------------------------------------------------------

local function getCameraPosition(): Vector3
	local camera = workspace.CurrentCamera
	return if camera then camera.CFrame.Position else Vector3.zero
end

local function isVisible(position: Vector3): boolean
	return (position - getCameraPosition()).Magnitude <= VIEW_DISTANCE
end

local function isAudible(position: Vector3): boolean
	return (position - getCameraPosition()).Magnitude <= SOUND_DISTANCE
end

local function findPlotOf(ownerUserId: number): Instance?
	local plots = workspace:FindFirstChild("Plots")
	if not plots then
		return nil
	end
	for _, plot in plots:GetChildren() do
		if plot:GetAttribute("OwnerUserId") == ownerUserId then
			return plot
		end
	end
	return nil
end

-- The pen model of a pet (where this client currently shows it wandering), if streamed in.
local function findPetModel(ownerUserId: number, uid: string): Model?
	local plot = findPlotOf(ownerUserId)
	local petsFolder = plot and plot:FindFirstChild("PenPets")
	if not petsFolder then
		return nil
	end
	for _, model in petsFolder:GetChildren() do
		if model:IsA("Model") and model:GetAttribute("Uid") == uid then
			return model
		end
	end
	return nil
end

local function getTopOf(model: Model): Vector3
	local boundsCFrame, boundsSize = model:GetBoundingBox()
	return boundsCFrame.Position + Vector3.new(0, boundsSize.Y / 2, 0)
end

local function effectPart(properties: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in properties do
		(part :: any)[key] = value
	end
	part.Parent = effectsFolder
	return part
end

local function fadeAndDestroy(part: BasePart, seconds: number)
	TweenService:Create(part, TweenInfo.new(seconds), { Transparency = 1 }):Play()
	Debris:AddItem(part, seconds + 0.1)
end

-- Floating "+$1.2K" text that rises and fades.
local function popup(position: Vector3, text: string, color: Color3)
	local anchor = effectPart({ Size = Vector3.one * 0.2, Transparency = 1, Position = position })
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromScale(7, 1.6)
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.MaxDistance = VIEW_DISTANCE
	billboard.Parent = anchor

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = color
	label.Parent = billboard
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.fromRGB(27, 27, 58)
	stroke.Parent = label

	local info = TweenInfo.new(POPUP_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(anchor, info, { Position = position + Vector3.new(0, 5, 0) }):Play()
	TweenService:Create(label, info, { TextTransparency = 1 }):Play()
	TweenService:Create(stroke, info, { Transparency = 1 }):Play()
	Debris:AddItem(anchor, POPUP_SECONDS + 0.1)
end

-- Small cubes thrown up from `position` that fall and fade (confetti, dirt, feathers).
local function burst(position: Vector3, colors: { Color3 }, count: number, power: number, size: number)
	for _ = 1, count do
		local piece = effectPart({
			Size = Vector3.one * size * random:NextNumber(0.6, 1.2),
			Color = colors[random:NextInteger(1, #colors)],
			Material = Enum.Material.SmoothPlastic,
			CFrame = CFrame.new(position) * CFrame.Angles(random:NextNumber(0, 6), random:NextNumber(0, 6), random:NextNumber(0, 6)),
		})
		piece.Anchored = false
		piece.Massless = true
		piece.AssemblyLinearVelocity = Vector3.new(random:NextNumber(-1, 1) * power, random:NextNumber(0.8, 1.6) * power, random:NextNumber(-1, 1) * power)
		piece.AssemblyAngularVelocity = Vector3.new(random:NextNumber(-8, 8), random:NextNumber(-8, 8), random:NextNumber(-8, 8))
		task.delay(0.7, fadeAndDestroy, piece, 0.5)
	end
end

local function getMoneyText(amount: unknown, icon: string): string
	return `+{NumberFormat.money(tonumber(amount) or 0)} {icon}`
end

-- Effects -----------------------------------------------------------------------------------

local function drawBolt(target: Vector3)
	local points = { target + Vector3.new(random:NextNumber(-8, 8), BOLT_HEIGHT, random:NextNumber(-8, 8)) }
	for index = 1, BOLT_SEGMENTS - 1 do
		local along = points[1]:Lerp(target, index / BOLT_SEGMENTS)
		table.insert(points, along + Vector3.new(random:NextNumber(-2.5, 2.5), 0, random:NextNumber(-2.5, 2.5)))
	end
	table.insert(points, target)
	for index = 1, #points - 1 do
		local from, to = points[index], points[index + 1]
		local segment = effectPart({
			Size = Vector3.new(0.45, 0.45, (to - from).Magnitude),
			CFrame = CFrame.lookAt((from + to) / 2, to),
			Color = ELECTRIC_COLOR,
			Material = Enum.Material.Neon,
		})
		fadeAndDestroy(segment, BOLT_SECONDS)
	end

	local flash = effectPart({ Size = Vector3.one * 0.2, Transparency = 1, Position = target + Vector3.new(0, 2, 0) })
	local light = Instance.new("PointLight")
	light.Color = ELECTRIC_COLOR
	light.Brightness = 8
	light.Range = 26
	light.Parent = flash
	TweenService:Create(light, TweenInfo.new(BOLT_SECONDS * 1.5), { Brightness = 0 }):Play()
	Debris:AddItem(flash, BOLT_SECONDS * 1.5 + 0.1)
	burst(target, { ELECTRIC_COLOR, Color3.new(1, 1, 1) }, 10, 18, 0.3)
end

local function onLightning(payload, isOwner: boolean)
	local model = findPetModel(payload.ownerUserId, payload.uid)
	if not model then
		return
	end
	local top = getTopOf(model)
	if not isVisible(top) then
		return
	end
	drawBolt(top)
	if isAudible(top) then
		SoundController.play("Thunder")
		SoundController.play("Zap")
	end
	if isOwner then
		popup(top + Vector3.new(0, 2, 0), getMoneyText(payload.amount, "⚡"), ELECTRIC_COLOR)
	end
end

-- A tiny white bird (body, wings, beak) flying in an arc from the pet to the incubator.
local function flyStork(from: Vector3, to: Vector3, onArrive: () -> ())
	local body = effectPart({ Size = Vector3.new(0.9, 0.8, 1.4), Color = STORK_COLOR, Material = Enum.Material.SmoothPlastic })
	local beak = effectPart({ Size = Vector3.new(0.25, 0.25, 0.8), Color = Color3.fromRGB(255, 150, 50), Material = Enum.Material.SmoothPlastic })
	local wings = {
		effectPart({ Size = Vector3.new(1.6, 0.15, 0.8), Color = STORK_COLOR, Material = Enum.Material.SmoothPlastic }),
		effectPart({ Size = Vector3.new(1.6, 0.15, 0.8), Color = STORK_COLOR, Material = Enum.Material.SmoothPlastic }),
	}
	local startedAt = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local progress = math.min(1, (os.clock() - startedAt) / STORK_FLIGHT_SECONDS)
		local position = from:Lerp(to, progress) + Vector3.new(0, math.sin(progress * math.pi) * STORK_ARC_HEIGHT, 0)
		local ahead = from:Lerp(to, math.min(1, progress + 0.05)) + Vector3.new(0, math.sin(math.min(1, progress + 0.05) * math.pi) * STORK_ARC_HEIGHT, 0)
		local facing = if (ahead - position).Magnitude > 0.01 then CFrame.lookAt(position, ahead) else CFrame.new(position)
		local flap = math.sin(os.clock() * 25) * 0.6
		body.CFrame = facing
		beak.CFrame = facing * CFrame.new(0, 0.1, -1.0)
		wings[1].CFrame = facing * CFrame.new(-0.45, 0.2, 0) * CFrame.Angles(0, 0, flap) * CFrame.new(-0.8, 0, 0)
		wings[2].CFrame = facing * CFrame.new(0.45, 0.2, 0) * CFrame.Angles(0, 0, -flap) * CFrame.new(0.8, 0, 0)
		if progress >= 1 then
			connection:Disconnect()
			for _, part in { body, beak, wings[1], wings[2] } do
				part:Destroy()
			end
			onArrive()
		end
	end)
end

local function onStork(payload, isOwner: boolean)
	local target = payload.target
	if typeof(target) ~= "Vector3" or not isVisible(target) then
		return
	end
	local model = findPetModel(payload.ownerUserId, payload.uid)
	local from = if model then getTopOf(model) else target + Vector3.new(0, 12, 12)
	flyStork(from, target + Vector3.new(0, 1.5, 0), function()
		burst(target + Vector3.new(0, 1.5, 0), { STORK_COLOR, Color3.fromRGB(220, 235, 255) }, 12, 10, 0.35)
		if isOwner then
			popup(target + Vector3.new(0, 3, 0), `-{NumberFormat.duration(tonumber(payload.seconds) or 0)} 🪶`, Color3.fromRGB(170, 225, 255))
			if isAudible(target) then
				SoundController.play("Insert")
			end
		end
	end)
end

local function onFossil(payload, isOwner: boolean)
	local position = payload.position
	if typeof(position) ~= "Vector3" or not isVisible(position) then
		return
	end
	burst(position + Vector3.new(0, 0.5, 0), { DIRT_COLOR, Color3.fromRGB(90, 62, 38) }, 14, 14, 0.45)
	if isOwner and payload.isGolden then
		SoundController.play("HatchRare")
	end
end

local function onBottle(payload, isOwner: boolean)
	local position = payload.position
	if typeof(position) ~= "Vector3" or not isVisible(position) then
		return
	end
	burst(position + Vector3.new(0, 0.5, 0), { WATER_COLOR, FOAM_COLOR }, 16, 13, 0.35)
	if isOwner and isAudible(position) then
		SoundController.play("Insert", { playbackSpeed = 1.3 })
	end
end

-- A glowing star with a fading trail that streaks down onto `target` in `seconds`.
local function onStarFall(payload, isOwner: boolean)
	local target = payload.position
	if typeof(target) ~= "Vector3" or not isVisible(target) then
		return
	end
	local seconds = math.max(0.2, tonumber(payload.seconds) or 1)
	local start = target + Vector3.new(random:NextNumber(-1, 1) * STAR_FALL_OFFSET, STAR_FALL_HEIGHT, random:NextNumber(-1, 1) * STAR_FALL_OFFSET)
	local star = effectPart({ Shape = Enum.PartType.Ball, Size = Vector3.one * 1.6, Color = STAR_COLOR, Material = Enum.Material.Neon, Position = start })
	local light = Instance.new("PointLight")
	light.Color = STAR_COLOR
	light.Brightness = 4
	light.Range = 22
	light.Parent = star

	local startedAt = os.clock()
	local lastTrailAt = 0
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		local progress = math.min(1, (now - startedAt) / seconds)
		local position = start:Lerp(target, progress * progress)
		star.Position = position
		if now - lastTrailAt > 0.03 then
			lastTrailAt = now
			local trail = effectPart({ Shape = Enum.PartType.Ball, Size = Vector3.one * 0.9, Color = STAR_COLOR, Material = Enum.Material.Neon, Position = position })
			TweenService:Create(trail, TweenInfo.new(0.4), { Size = Vector3.one * 0.1, Transparency = 1 }):Play()
			Debris:AddItem(trail, 0.5)
		end
		if progress >= 1 then
			connection:Disconnect()
			star:Destroy()
			burst(target + Vector3.new(0, 0.5, 0), { STAR_COLOR, Color3.new(1, 1, 1) }, 22, 18, 0.35)
			if isOwner or isAudible(target) then
				SoundController.play("Zap", { playbackSpeed = 1.6 })
			end
		end
	end)
end

local function onPickupCollected(payload, isOwner: boolean)
	local position = payload.position
	if typeof(position) ~= "Vector3" or not isVisible(position) then
		return
	end
	local color = TONE_COLORS[payload.tone] or MONEY_COLOR
	burst(position + Vector3.new(0, 1, 0), { color, Color3.new(1, 1, 1) }, if payload.tone == "gold" then 24 else 12, 16, 0.35)
	if isOwner and type(payload.text) == "string" then
		popup(position + Vector3.new(0, 3, 0), payload.text, color)
		SoundController.play(if payload.tone == "money" or payload.tone == "gold" then "Coins" else "Success")
	end
end

local function onStampede(payload, isOwner: boolean)
	if type(payload.runners) ~= "table" then
		return
	end
	local rushUntil = workspace:GetServerTimeNow() + (tonumber(payload.seconds) or 4)
	local firstTop: Vector3? = nil
	for _, uid in payload.runners do
		local model = if type(uid) == "string" then findPetModel(payload.ownerUserId, uid) else nil
		if not model then
			continue
		end
		local top = getTopOf(model)
		if not isVisible(top) then
			continue
		end
		firstTop = firstTop or top
		model:SetAttribute("RushUntil", rushUntil)
		-- Dust puffs while the pet runs (read its position again each time).
		task.spawn(function()
			for _ = 1, DUST_PUFFS_PER_RUNNER do
				if not model.Parent then
					return
				end
				local pivot = model:GetPivot().Position
				burst(pivot, { DUST_COLOR, Color3.fromRGB(160, 136, 96) }, 5, 8, 0.4)
				task.wait(0.8)
			end
		end)
	end
	if isOwner and firstTop then
		popup(firstTop + Vector3.new(0, 2, 0), `{getMoneyText(payload.amount, "🐾")} x{tonumber(payload.kinds) or 1} kinds`, MONEY_COLOR)
		SoundController.play("Coins")
	end
end

-- Weather mutation pickups -------------------------------------------------------------------

local function burstAt(payload, colors: { Color3 }, count: number, power: number, size: number): Vector3?
	local position = payload.position
	if typeof(position) ~= "Vector3" or not isVisible(position) then
		return nil
	end
	burst(position + Vector3.new(0, 0.5, 0), colors, count, power, size)
	return position
end

local function onStardust(payload, _isOwner: boolean)
	burstAt(payload, { ASTRAL_COLOR, Color3.new(1, 1, 1) }, 16, 12, 0.3)
end

local function onLava(payload, isOwner: boolean)
	local position = burstAt(payload, { LAVA_COLOR, Color3.fromRGB(255, 200, 60) }, 14, 12, 0.35)
	if position and isOwner and isAudible(position) then
		SoundController.play("Zap", { playbackSpeed = 0.6 })
	end
end

local function onLavaCooled(payload, _isOwner: boolean)
	burstAt(payload, { STEAM_COLOR, Color3.new(1, 1, 1) }, 10, 6, 0.6)
end

local function onFreeze(payload, _isOwner: boolean)
	burstAt(payload, { ICE_COLOR, Color3.new(1, 1, 1) }, 14, 10, 0.35)
end

-- Shadow: a dark copy of the target pet trails it for `seconds` -------------------------------

-- Copies a pen pet model with only its visible parts, painted as a shadow.
local function buildShadowCopy(source: Model): Model
	local copy = source:Clone()
	for _, descendant in copy:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanTouch = false
			descendant.CanQuery = false
			descendant.CastShadow = false
			if descendant.Transparency < 1 then
				descendant.Color = SHADOW_COLOR
				descendant.Material = Enum.Material.SmoothPlastic
				descendant.Reflectance = 0
				descendant.Transparency = math.max(descendant.Transparency, 0.3)
			end
		elseif descendant:IsA("LuaSourceContainer") or descendant:IsA("BillboardGui") or descendant:IsA("ProximityPrompt")
			or descendant:IsA("Light") or descendant:IsA("Highlight") or descendant:IsA("ParticleEmitter")
		then
			descendant:Destroy()
		end
	end
	copy.Name = "ShadowCopy"
	copy:SetAttribute("Uid", nil)
	copy.Parent = effectsFolder
	return copy
end

local function fadeShadowCopy(copy: Model)
	for _, descendant in copy:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Transparency < 1 then
			TweenService:Create(descendant, TweenInfo.new(SHADOW_FADE_SECONDS), { Transparency = 1 }):Play()
		end
	end
	Debris:AddItem(copy, SHADOW_FADE_SECONDS + 0.1)
end

local function onShadow(payload, _isOwner: boolean)
	local target = if type(payload.targetUid) == "string" then findPetModel(payload.ownerUserId, payload.targetUid) else nil
	if not target or not isVisible(target:GetPivot().Position) then
		return
	end
	local copy = buildShadowCopy(target)
	local endsAt = os.clock() + (tonumber(payload.seconds) or 60)
	burst(target:GetPivot().Position, { SHADOW_COLOR, Color3.fromRGB(120, 70, 200) }, 14, 8, 0.5)
	local connection
	connection = RunService.RenderStepped:Connect(function()
		if not target.Parent or not copy.Parent or os.clock() >= endsAt then
			connection:Disconnect()
			if copy.Parent then
				fadeShadowCopy(copy)
			end
			return
		end
		-- Mirror every move of the original pet, a little to its side.
		copy:PivotTo(target:GetPivot() * CFrame.new(SHADOW_OFFSET))
	end)
end

local function onShadowPaid(payload, isOwner: boolean)
	if not isOwner then
		return
	end
	local model = if type(payload.targetUid) == "string" then findPetModel(payload.ownerUserId, payload.targetUid) else nil
	if model then
		local top = getTopOf(model)
		popup(top + Vector3.new(0, 2, 0), getMoneyText(payload.amount, "🌑"), Color3.fromRGB(190, 150, 255))
		SoundController.play("Coins")
	end
end

-- Meteor Shower --------------------------------------------------------------------------------

local function onMeteorFall(payload, _isOwner: boolean)
	local target = payload.position
	if typeof(target) ~= "Vector3" then
		return
	end
	local seconds = math.max(0.3, tonumber(payload.seconds) or 1.4)
	local angle = random:NextNumber(0, math.pi * 2)
	local start = target + Vector3.new(math.cos(angle) * METEOR_FALL_OFFSET, METEOR_FALL_HEIGHT, math.sin(angle) * METEOR_FALL_OFFSET)
	local rock = effectPart({ Shape = Enum.PartType.Ball, Size = Vector3.one * 3.5, Color = METEOR_COLOR, Material = Enum.Material.Neon, Position = start })
	local light = Instance.new("PointLight")
	light.Color = METEOR_COLOR
	light.Brightness = 5
	light.Range = 40
	light.Parent = rock

	local startedAt = os.clock()
	local lastTrailAt = 0
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		local progress = math.min(1, (now - startedAt) / seconds)
		local position = start:Lerp(target, progress)
		rock.Position = position
		if now - lastTrailAt > 0.025 then
			lastTrailAt = now
			local trail = effectPart({ Shape = Enum.PartType.Ball, Size = Vector3.one * 2.4, Color = Color3.fromRGB(255, 200, 90), Material = Enum.Material.Neon, Position = position })
			TweenService:Create(trail, TweenInfo.new(0.5), { Size = Vector3.one * 0.2, Transparency = 1, Color = Color3.fromRGB(90, 80, 80) }):Play()
			Debris:AddItem(trail, 0.6)
		end
		if progress >= 1 then
			connection:Disconnect()
			rock:Destroy()
			if isVisible(target) then
				burst(target + Vector3.new(0, 1, 0), { METEOR_COLOR, ROCK_COLOR, Color3.fromRGB(255, 220, 120) }, 30, 26, 0.5)
			end
			if isAudible(target) then
				SoundController.play("Thunder", { playbackSpeed = 1.3 })
			end
		end
	end)
end

local function onMeteorHit(payload, _isOwner: boolean)
	local position = payload.position
	if typeof(position) ~= "Vector3" or not isVisible(position) then
		return
	end
	burst(position + Vector3.new(0, 2, 0), { ROCK_COLOR, METEOR_COLOR }, 5, 12, 0.35)
	if payload.hitterUserId == localPlayer.UserId then
		popup(position + Vector3.new(random:NextNumber(-1, 1), 4, 0), getMoneyText(payload.amount, "☄️"), MONEY_COLOR)
		SoundController.play("PinataHit", { playbackSpeed = random:NextNumber(0.55, 0.75) })
	end
end

local function onMeteorBreak(payload, _isOwner: boolean)
	local position = payload.position
	if typeof(position) ~= "Vector3" then
		return
	end
	if isVisible(position) then
		burst(position + Vector3.new(0, 1.5, 0), { ROCK_COLOR, METEOR_COLOR, Color3.fromRGB(255, 220, 120) }, 40, 24, 0.5)
	end
	local reward = type(payload.rewards) == "table" and payload.rewards[tostring(localPlayer.UserId)]
	if type(reward) == "table" then
		popup(position + Vector3.new(0, 5, 0), getMoneyText(reward.money, "☄️"), GOLD_COLOR)
		if (tonumber(reward.crystals) or 0) > 0 then
			popup(position + Vector3.new(0, 3.5, 0), `+💎 {reward.crystals}`, CRYSTAL_COLOR)
		end
		SoundController.play("Coins")
	end
end

local function onMeteorCrumble(payload, _isOwner: boolean)
	burstAt(payload, { ROCK_COLOR, DUST_COLOR }, 16, 8, 0.45)
end

local function findPinataModel(ownerUserId: number, center: Vector3): Model?
	local plot = findPlotOf(ownerUserId)
	local drops = plot and plot:FindFirstChild("TraitDrops")
	if not drops then
		return nil
	end
	for _, model in drops:GetChildren() do
		local bodyCenter = model:GetAttribute("BodyCenter")
		if model:IsA("Model") and typeof(bodyCenter) == "Vector3" and (bodyCenter - center).Magnitude < 0.5 then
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
		for step = 1, 8 do
			if not model.Parent then
				return
			end
			local angle = math.rad(18) * math.sin(step * 1.6) * (1 - step / 9)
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
	local position = payload.position
	if typeof(position) == "Vector3" and isVisible(position) then
		burst(position, CONFETTI_COLORS, 16, 14, 0.3)
	end
end

local function onPinataHit(payload, isOwner: boolean)
	local position = payload.position
	if typeof(position) ~= "Vector3" or not isVisible(position) then
		return
	end
	local model = findPinataModel(payload.ownerUserId, position)
	if model then
		wobblePinata(model)
	end
	burst(position, CONFETTI_COLORS, 6, 12, 0.25)
	local isHitter = payload.hitterUserId == localPlayer.UserId
	if isHitter and not isOwner then
		popup(position + Vector3.new(0, 2.5, 0), getMoneyText(payload.hitterAmount, "🪅"), MONEY_COLOR)
	elseif isOwner then
		popup(position + Vector3.new(random:NextNumber(-1, 1), 2.5, 0), getMoneyText(payload.ownerAmount, "🪅"), MONEY_COLOR)
	end
	if isHitter or (isOwner and isAudible(position)) then
		SoundController.play("PinataHit", { playbackSpeed = random:NextNumber(0.75, 1.1) })
	end
end

local function onPinataBreak(payload, isOwner: boolean)
	local position = payload.position
	if typeof(position) ~= "Vector3" or not isVisible(position) then
		return
	end
	burst(position, CONFETTI_COLORS, 40, 22, 0.35)
	if isOwner then
		popup(position + Vector3.new(0, 4, 0), getMoneyText(payload.amount, "🎉"), GOLD_COLOR)
		SoundController.play("Coins")
	end
end

local HANDLERS: { [string]: (any, boolean) -> () } = {
	Lightning = onLightning,
	Stork = onStork,
	Fossil = onFossil,
	Bottle = onBottle,
	StarFall = onStarFall,
	PickupCollected = onPickupCollected,
	Stampede = onStampede,
	Stardust = onStardust,
	Lava = onLava,
	LavaCooled = onLavaCooled,
	Freeze = onFreeze,
	Shadow = onShadow,
	ShadowPaid = onShadowPaid,
	MeteorFall = onMeteorFall,
	MeteorHit = onMeteorHit,
	MeteorBreak = onMeteorBreak,
	MeteorCrumble = onMeteorCrumble,
	Pinata = onPinata,
	PinataHit = onPinataHit,
	PinataBreak = onPinataBreak,
}

function TraitEffectsController.start()
	effectsFolder = Instance.new("Folder")
	effectsFolder.Name = "TraitEffects"
	effectsFolder.Parent = workspace

	Remotes.getEvent("TraitEffect").OnClientEvent:Connect(function(payload)
		if type(payload) ~= "table" then
			return
		end
		local handler = HANDLERS[payload.kind]
		if handler then
			handler(payload, payload.ownerUserId == localPlayer.UserId)
		end
	end)
end

return TraitEffectsController
