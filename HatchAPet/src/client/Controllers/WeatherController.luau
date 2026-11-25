--[[
	Client weather for server events that have a `weather` (Config/Events).

	Each weather is a profile: a colour tint, haze (the Atmosphere), time of day,
	particles that follow the camera, and optional extras:
	  Storm   - dark sky, rain, a rain loop and lightning flashes with thunder
	  Night   - Starry Night: the sky turns to night and starlight twinkles around you
	  Heat    - Heatwave: warm, hazy light and rising embers
	  Snow    - Blizzard: white haze and falling snow
	  Meteors - Meteor Shower: a dusky purple sky crossed by shooting stars
	  Eclipse - the sun goes dark, and the pets of your pen glow with an outline
	Everything is local and is undone when the event ends.
]]

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Audio = require(Shared.Config.Audio)
local Events = require(Shared.Config.Events)

local SoundController = require(script.Parent.SoundController)

local FADE_SECONDS = 3
local PARTICLE_AREA = 140
local SPARKLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local FLASH_INTERVAL = { 5, 12 }
local STORM_BRIGHTNESS = -0.08
local SHOOTING_STAR_INTERVAL = { 0.6, 1.8 }
local SHOOTING_STAR_SECONDS = 0.9
local SHOOTING_STAR_DISTANCE = 260
local MAX_OUTLINES = 28
local OUTLINE_COLOR = Color3.fromRGB(200, 130, 255)
local CLEAR_TINT = {
	Brightness = 0,
	Contrast = 0,
	Saturation = 0,
	TintColor = Color3.new(1, 1, 1),
}

type Tint = { Brightness: number, Contrast: number, Saturation: number, TintColor: Color3 }

-- Particles in a flat box that follows the camera at `height` studs above it.
type ParticleOptions = {
	height: number,
	color: Color3,
	lightEmission: number,
	size: number,
	squash: number?,
	speed: NumberRange,
	lifetime: NumberRange,
	rate: number,
	direction: Enum.NormalId,
	acceleration: Vector3?,
	isStreaked: boolean?,
}

type WeatherProfile = {
	tint: Tint,
	-- Lighting properties (ClockTime) and Atmosphere properties (the place's fog/haze:
	-- with an Atmosphere in Lighting, the old Fog properties do nothing).
	lighting: { [string]: any }?,
	atmosphere: { [string]: any }?,
	particles: ParticleOptions?,
	-- Extra behaviour started with the weather; returns a function that stops it.
	extra: ((token: number) -> (() -> ()))?,
}

local WeatherController = {}

local activeWeather: string? = nil
local tint: ColorCorrectionEffect? = nil
-- Original values of every Lighting / Atmosphere property a weather changed. They stay
-- the baseline across weather changes, so switching weathers mid-fade never saves a
-- half-faded value.
local baselines: { [Instance]: { [string]: any } } = {}
local stopActive: { () -> () } = {}
local weatherToken = 0
local random = Random.new()

local function tween(instance: Instance, goals: { [string]: any }, seconds: number?)
	TweenService:Create(instance, TweenInfo.new(seconds or FADE_SECONDS), goals):Play()
end

-- One tween per property: a new tween on a property cancels the whole older tween, so a
-- shared tween could leave its other properties stuck half-way when weathers switch.
local function tweenEach(instance: Instance, goals: { [string]: any })
	for property, value in goals do
		tween(instance, { [property] = value })
	end
end

local function isCurrent(token: number): boolean
	return token == weatherToken
end

local function getCameraPosition(): Vector3
	local camera = workspace.CurrentCamera
	return if camera then camera.CFrame.Position else Vector3.zero
end

-- Particles -------------------------------------------------------------------------------

local function startParticles(options: ParticleOptions): () -> ()
	local part = Instance.new("Part")
	part.Name = "WeatherParticles"
	part.Size = Vector3.new(PARTICLE_AREA, 1, PARTICLE_AREA)
	part.Transparency = 1
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false

	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = SPARKLE_TEXTURE
	emitter.Color = ColorSequence.new(options.color)
	emitter.LightEmission = options.lightEmission
	emitter.Transparency = NumberSequence.new(0.2)
	emitter.Size = NumberSequence.new(options.size)
	emitter.Squash = NumberSequence.new(options.squash or 0)
	if options.isStreaked then
		emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
	end
	emitter.EmissionDirection = options.direction
	emitter.Speed = options.speed
	emitter.Lifetime = options.lifetime
	emitter.Rate = options.rate
	emitter.Acceleration = options.acceleration or Vector3.zero
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.Parent = part
	part.Parent = workspace

	local connection = RunService.RenderStepped:Connect(function()
		part.CFrame = CFrame.new(getCameraPosition() + Vector3.new(0, options.height, 0))
	end)
	return function()
		connection:Disconnect()
		emitter.Enabled = false
		task.delay(2, function()
			part:Destroy()
		end)
	end
end

-- Extras ------------------------------------------------------------------------------------

-- Storm: a rain loop plus lightning flashes and thunder now and then.
local function startStormExtras(token: number): () -> ()
	local sound = Instance.new("Sound")
	sound.Name = "StormRainLoop"
	sound.SoundId = `rbxassetid://{Audio.RAIN_LOOP.id}`
	sound.Volume = 0
	sound.Looped = true
	sound.Parent = workspace
	sound:Play()
	tween(sound, { Volume = Audio.RAIN_LOOP.volume })

	local function flashSky()
		if not isCurrent(token) or not tint then
			return
		end
		local currentTint = tint :: ColorCorrectionEffect
		currentTint.Brightness = 0.45
		tween(currentTint, { Brightness = STORM_BRIGHTNESS }, 0.35)
		task.delay(random:NextNumber(0.2, 0.9), function()
			if isCurrent(token) then
				SoundController.play("Thunder", { playbackSpeed = random:NextNumber(0.8, 1.05) })
			end
		end)
		task.delay(random:NextNumber(FLASH_INTERVAL[1], FLASH_INTERVAL[2]), flashSky)
	end
	task.delay(random:NextNumber(1, 3), flashSky)

	return function()
		tween(sound, { Volume = 0 })
		task.delay(FADE_SECONDS, function()
			sound:Destroy()
		end)
	end
end

-- Meteor Shower: shooting stars cross the sky far above the map.
local function startShootingStars(token: number): () -> ()
	local folder = Instance.new("Folder")
	folder.Name = "ShootingStars"
	folder.Parent = workspace

	local function launch()
		if not isCurrent(token) then
			return
		end
		local origin = getCameraPosition()
		local angle = random:NextNumber(0, math.pi * 2)
		local start = origin + Vector3.new(math.cos(angle) * SHOOTING_STAR_DISTANCE, random:NextNumber(120, 180), math.sin(angle) * SHOOTING_STAR_DISTANCE)
		local finish = start + Vector3.new(random:NextNumber(-140, 140), -random:NextNumber(50, 90), random:NextNumber(-140, 140))
		local streak = Instance.new("Part")
		streak.Anchored = true
		streak.CanCollide = false
		streak.CanTouch = false
		streak.CanQuery = false
		streak.CastShadow = false
		streak.Material = Enum.Material.Neon
		streak.Color = Color3.fromRGB(255, 210, 150)
		streak.Size = Vector3.new(0.8, 0.8, 18)
		streak.CFrame = CFrame.lookAt(start, finish)
		streak.Parent = folder
		local info = TweenInfo.new(SHOOTING_STAR_SECONDS, Enum.EasingStyle.Linear)
		TweenService:Create(streak, info, { CFrame = CFrame.lookAt(finish, finish + (finish - start)), Transparency = 1 }):Play()
		task.delay(SHOOTING_STAR_SECONDS + 0.1, function()
			streak:Destroy()
		end)
		task.delay(random:NextNumber(SHOOTING_STAR_INTERVAL[1], SHOOTING_STAR_INTERVAL[2]), launch)
	end
	launch()

	return function()
		task.delay(SHOOTING_STAR_SECONDS + 0.2, function()
			folder:Destroy()
		end)
	end
end

-- Eclipse: the pets of your own pen get a glowing outline. Highlights are capped by the
-- engine (31 on screen), so only your own pets get one, up to MAX_OUTLINES.
local function startPenOutlines(_token: number): () -> ()
	local folder = Instance.new("Folder")
	folder.Name = "EclipseOutlines"
	folder.Parent = workspace
	local connections: { RBXScriptConnection } = {}
	local outlined: { [Instance]: boolean } = {}
	local count = 0

	local function outlinePet(model: Instance)
		if not model:IsA("Model") or outlined[model] or count >= MAX_OUTLINES then
			return
		end
		outlined[model] = true
		count += 1
		local highlight = Instance.new("Highlight")
		highlight.Name = "EclipseOutline"
		highlight.FillTransparency = 1
		highlight.OutlineColor = OUTLINE_COLOR
		highlight.OutlineTransparency = 0
		highlight.DepthMode = Enum.HighlightDepthMode.Occluded
		highlight.Adornee = model
		highlight.Parent = folder
		model.Destroying:Connect(function()
			highlight:Destroy()
			outlined[model] = nil
			count -= 1
		end)
	end

	local plots = workspace:FindFirstChild("Plots")
	for _, plot in if plots then plots:GetChildren() else {} do
		local petsFolder = plot:FindFirstChild("PenPets")
		if plot:GetAttribute("OwnerUserId") == Players.LocalPlayer.UserId and petsFolder then
			for _, model in petsFolder:GetChildren() do
				outlinePet(model)
			end
			table.insert(connections, petsFolder.ChildAdded:Connect(outlinePet))
		end
	end

	return function()
		for _, connection in connections do
			connection:Disconnect()
		end
		folder:Destroy()
	end
end

-- Profiles ----------------------------------------------------------------------------------

local PROFILES: { [string]: WeatherProfile } = {
	Storm = {
		tint = { Brightness = STORM_BRIGHTNESS, Contrast = 0.05, Saturation = -0.35, TintColor = Color3.fromRGB(190, 200, 225) },
		atmosphere = { Density = 0.45, Haze = 2, Color = Color3.fromRGB(80, 88, 106), Decay = Color3.fromRGB(60, 66, 80) },
		particles = {
			height = 45,
			color = Color3.fromRGB(200, 215, 240),
			lightEmission = 0.3,
			size = 0.25,
			squash = 3,
			speed = NumberRange.new(70, 90),
			lifetime = NumberRange.new(0.6, 0.8),
			rate = 500,
			direction = Enum.NormalId.Bottom,
			isStreaked = true,
		},
		extra = startStormExtras,
	},
	Night = {
		tint = { Brightness = 0.02, Contrast = 0.05, Saturation = 0.1, TintColor = Color3.fromRGB(205, 205, 255) },
		lighting = { ClockTime = 23.5 },
		particles = {
			height = 12,
			color = Color3.fromRGB(200, 190, 255),
			lightEmission = 1,
			size = 0.35,
			speed = NumberRange.new(0.5, 1.5),
			lifetime = NumberRange.new(2, 4),
			rate = 25,
			direction = Enum.NormalId.Bottom,
		},
	},
	Heat = {
		tint = { Brightness = 0.04, Contrast = 0.08, Saturation = 0.2, TintColor = Color3.fromRGB(255, 225, 190) },
		atmosphere = { Density = 0.32, Haze = 2.5, Color = Color3.fromRGB(255, 215, 165), Decay = Color3.fromRGB(255, 180, 120) },
		particles = {
			height = -8,
			color = Color3.fromRGB(255, 150, 60),
			lightEmission = 1,
			size = 0.25,
			speed = NumberRange.new(2, 5),
			lifetime = NumberRange.new(3, 5),
			rate = 60,
			direction = Enum.NormalId.Top,
			acceleration = Vector3.new(1, 1.5, 0),
		},
	},
	Snow = {
		tint = { Brightness = 0.05, Contrast = -0.05, Saturation = -0.25, TintColor = Color3.fromRGB(225, 240, 255) },
		atmosphere = { Density = 0.5, Haze = 2.5, Color = Color3.fromRGB(230, 238, 248), Decay = Color3.fromRGB(200, 215, 235) },
		particles = {
			height = 30,
			color = Color3.new(1, 1, 1),
			lightEmission = 0.2,
			size = 0.7,
			speed = NumberRange.new(6, 10),
			lifetime = NumberRange.new(4, 6),
			rate = 1200,
			direction = Enum.NormalId.Bottom,
			acceleration = Vector3.new(2, 0, 1),
		},
	},
	Meteors = {
		tint = { Brightness = -0.03, Contrast = 0.08, Saturation = 0.1, TintColor = Color3.fromRGB(235, 200, 255) },
		lighting = { ClockTime = 19.6 },
		extra = startShootingStars,
	},
	Eclipse = {
		tint = { Brightness = -0.22, Contrast = 0.15, Saturation = -0.4, TintColor = Color3.fromRGB(220, 180, 255) },
		lighting = { ClockTime = 0.5 },
		atmosphere = { Density = 0.4, Haze = 1.5, Color = Color3.fromRGB(60, 30, 80), Decay = Color3.fromRGB(30, 15, 45) },
		extra = startPenOutlines,
	},
}

-- Lifecycle --------------------------------------------------------------------------------

local function applyProperties(instance: Instance?, goals: { [string]: any }?)
	if not instance or not goals then
		return
	end
	local baseline = baselines[instance] or {}
	baselines[instance] = baseline
	for property, value in goals do
		if baseline[property] == nil then
			baseline[property] = (instance :: any)[property]
		end
	end
	tweenEach(instance, goals)
end

local function startWeather(profile: WeatherProfile)
	weatherToken += 1
	local token = weatherToken

	local effect = Lighting:FindFirstChild("WeatherTint") :: ColorCorrectionEffect?
	if not effect then
		effect = Instance.new("ColorCorrectionEffect")
		effect.Name = "WeatherTint"
		effect.Parent = Lighting
	end
	tint = effect
	tween(effect :: ColorCorrectionEffect, profile.tint)

	applyProperties(Lighting, profile.lighting)
	applyProperties(Lighting:FindFirstChildOfClass("Atmosphere"), profile.atmosphere)

	if profile.particles then
		table.insert(stopActive, startParticles(profile.particles))
	end
	if profile.extra then
		table.insert(stopActive, profile.extra(token))
	end
end

local function stopWeather()
	weatherToken += 1
	for _, stop in stopActive do
		stop()
	end
	table.clear(stopActive)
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
	for instance, baseline in baselines do
		if instance.Parent then
			tweenEach(instance, baseline)
		end
	end
end

local function getEventWeather(): string?
	local serverEvent = Events.ById[workspace:GetAttribute("EventId") or ""]
	local weather = if serverEvent then serverEvent.weather else nil
	return if weather and PROFILES[weather] then weather else nil
end

local function refresh()
	local weather = getEventWeather()
	if weather == activeWeather then
		return
	end
	if activeWeather then
		stopWeather()
	end
	activeWeather = weather
	if weather then
		startWeather(PROFILES[weather])
	end
end

function WeatherController.start()
	for _, serverEvent in Events.List do
		assert(serverEvent.weather == nil or PROFILES[serverEvent.weather], `WeatherController has no profile for {serverEvent.weather}`)
	end
	workspace:GetAttributeChangedSignal("EventId"):Connect(refresh)
	refresh()
end

return WeatherController
