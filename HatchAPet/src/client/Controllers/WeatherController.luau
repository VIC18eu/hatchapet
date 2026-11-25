--[[
	Client weather for server events that have a `weather` (Config/Events).

	Storm: the sky darkens (a ColorCorrection tint and thicker fog), rain falls around
	the camera, a rain loop plays and lightning flashes the sky now and then. Everything
	is local and is undone when the event ends.
]]

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Audio = require(Shared.Config.Audio)
local Events = require(Shared.Config.Events)

local SoundController = require(script.Parent.SoundController)

local FADE_SECONDS = 3
local RAIN_AREA = 140
local RAIN_HEIGHT = 45
local FLASH_INTERVAL = { 5, 12 }
local STORM_FOG_END = 450
local STORM_FOG_COLOR = Color3.fromRGB(70, 78, 96)
local STORM_TINT = {
	Brightness = -0.08,
	Contrast = 0.05,
	Saturation = -0.35,
	TintColor = Color3.fromRGB(190, 200, 225),
}
local CLEAR_TINT = {
	Brightness = 0,
	Contrast = 0,
	Saturation = 0,
	TintColor = Color3.new(1, 1, 1),
}

local WeatherController = {}

local activeWeather: string? = nil
local tint: ColorCorrectionEffect? = nil
local rainPart: BasePart? = nil
local rainSound: Sound? = nil
local followConnection: RBXScriptConnection? = nil
local savedFog: { FogEnd: number, FogColor: Color3 }? = nil
local stormToken = 0
local random = Random.new()

local function tween(instance: Instance, goals: { [string]: any }, seconds: number?)
	TweenService:Create(instance, TweenInfo.new(seconds or FADE_SECONDS), goals):Play()
end

local function createRain(): BasePart
	local part = Instance.new("Part")
	part.Name = "StormRain"
	part.Size = Vector3.new(RAIN_AREA, 1, RAIN_AREA)
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false

	local drops = Instance.new("ParticleEmitter")
	drops.Name = "Drops"
	drops.Texture = "rbxasset://textures/particles/sparkles_main.dds"
	drops.Color = ColorSequence.new(Color3.fromRGB(200, 215, 240))
	drops.LightEmission = 0.3
	drops.Transparency = NumberSequence.new(0.2)
	drops.Size = NumberSequence.new(0.25)
	drops.Squash = NumberSequence.new(3)
	drops.Orientation = Enum.ParticleOrientation.VelocityParallel
	drops.EmissionDirection = Enum.NormalId.Bottom
	drops.Speed = NumberRange.new(70, 90)
	drops.Lifetime = NumberRange.new(0.6, 0.8)
	drops.Rate = 500
	drops.Shape = Enum.ParticleEmitterShape.Box
	drops.Parent = part

	part.Parent = workspace
	return part
end

local function flashSky(token: number)
	if token ~= stormToken or not tint then
		return
	end
	local currentTint = tint :: ColorCorrectionEffect
	currentTint.Brightness = 0.45
	tween(currentTint, { Brightness = STORM_TINT.Brightness }, 0.35)
	task.delay(random:NextNumber(0.2, 0.9), function()
		if token == stormToken then
			SoundController.play("Thunder", { playbackSpeed = random:NextNumber(0.8, 1.05) })
		end
	end)
	task.delay(random:NextNumber(FLASH_INTERVAL[1], FLASH_INTERVAL[2]), flashSky, token)
end

local function startStorm()
	stormToken += 1
	local token = stormToken

	local effect = Lighting:FindFirstChild("StormTint") :: ColorCorrectionEffect?
	if not effect then
		effect = Instance.new("ColorCorrectionEffect")
		effect.Name = "StormTint"
		effect.Parent = Lighting
	end
	tint = effect
	tween(effect :: ColorCorrectionEffect, STORM_TINT)

	savedFog = savedFog or { FogEnd = Lighting.FogEnd, FogColor = Lighting.FogColor }
	tween(Lighting, { FogEnd = STORM_FOG_END, FogColor = STORM_FOG_COLOR })

	rainPart = createRain()
	followConnection = RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		if camera and rainPart then
			rainPart.CFrame = CFrame.new(camera.CFrame.Position + Vector3.new(0, RAIN_HEIGHT, 0))
		end
	end)

	local sound = Instance.new("Sound")
	sound.Name = "StormRainLoop"
	sound.SoundId = `rbxassetid://{Audio.RAIN_LOOP.id}`
	sound.Volume = 0
	sound.Looped = true
	sound.Parent = workspace
	sound:Play()
	tween(sound, { Volume = Audio.RAIN_LOOP.volume })
	rainSound = sound

	task.delay(random:NextNumber(1, 3), flashSky, token)
end

local function stopStorm()
	stormToken += 1
	if followConnection then
		followConnection:Disconnect()
		followConnection = nil
	end
	if rainPart then
		rainPart:Destroy()
		rainPart = nil
	end
	if rainSound then
		local sound = rainSound
		rainSound = nil
		tween(sound, { Volume = 0 })
		task.delay(FADE_SECONDS, function()
			sound:Destroy()
		end)
	end
	if tint then
		local effect = tint
		tint = nil
		tween(effect, CLEAR_TINT)
		task.delay(FADE_SECONDS, function()
			if tint ~= effect then
				effect:Destroy()
			end
		end)
	end
	if savedFog then
		tween(Lighting, savedFog)
		savedFog = nil
	end
end

local function getEventWeather(): string?
	local serverEvent = Events.ById[workspace:GetAttribute("EventId") or ""]
	return if serverEvent then serverEvent.weather else nil
end

local function refresh()
	local weather = getEventWeather()
	if weather == activeWeather then
		return
	end
	if activeWeather == "Storm" then
		stopStorm()
	end
	activeWeather = weather
	if weather == "Storm" then
		startStorm()
	end
end

function WeatherController.start()
	workspace:GetAttributeChangedSignal("EventId"):Connect(refresh)
	refresh()
end

return WeatherController
