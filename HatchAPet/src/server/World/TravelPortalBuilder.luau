--[[
	A glowing archway that takes players to another world (zoo <-> Trade Plaza).

	The prompt is named "TravelPrompt" and carries a "Destination" attribute
	("Main" | "Trade"); TravelService listens to every such prompt, so portals need no
	other wiring.

	Local space: origin = floor point at the middle of the arch, the arch faces -Z.
]]

local WorldParts = require(script.Parent.WorldParts)

local NAVY = Color3.fromRGB(27, 27, 58)
local GOLD = Color3.fromRGB(255, 205, 60)
local SPARKLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

local OPENING_WIDTH = 10
local OPENING_HEIGHT = 13
local PILLAR_SIZE = Vector3.new(3, OPENING_HEIGHT + 1, 3)

export type PortalOptions = {
	name: string,
	destination: string,
	title: string,
	subtitle: string,
	actionText: string,
	color: Color3,
	secondaryColor: Color3,
}

local TravelPortalBuilder = {
	PROMPT_NAME = "TravelPrompt",
}

local function buildFrame(model: Model, origin: CFrame, options: PortalOptions)
	WorldParts.part({ name = "Step", size = Vector3.new(OPENING_WIDTH + 10, 0.6, 9), cframe = origin * CFrame.new(0, 0.3, 0), color = NAVY, parent = model })
	WorldParts.part({ name = "StepGlow", size = Vector3.new(OPENING_WIDTH + 10.4, 0.2, 9.4), cframe = origin * CFrame.new(0, 0.15, 0), color = options.color, material = Enum.Material.Neon, parent = model })

	for _, side in { -1, 1 } do
		local x = side * (OPENING_WIDTH / 2 + PILLAR_SIZE.X / 2)
		WorldParts.part({ name = "Pillar", size = PILLAR_SIZE, cframe = origin * CFrame.new(x, 0.6 + PILLAR_SIZE.Y / 2, 0), color = NAVY, parent = model })
		WorldParts.part({ name = "PillarStripe", size = Vector3.new(PILLAR_SIZE.X + 0.2, 0.6, PILLAR_SIZE.Z + 0.2), cframe = origin * CFrame.new(x, 3, 0), color = options.color, material = Enum.Material.Neon, parent = model })
		WorldParts.part({ name = "PillarStripe", size = Vector3.new(PILLAR_SIZE.X + 0.2, 0.6, PILLAR_SIZE.Z + 0.2), cframe = origin * CFrame.new(x, PILLAR_SIZE.Y - 2, 0), color = options.secondaryColor, material = Enum.Material.Neon, parent = model })
		WorldParts.part({ name = "PillarCap", size = Vector3.new(PILLAR_SIZE.X + 1, 1, PILLAR_SIZE.Z + 1), cframe = origin * CFrame.new(x, 0.6 + PILLAR_SIZE.Y + 0.5, 0), color = GOLD, material = Enum.Material.Metal, parent = model })
	end

	local beamY = 0.6 + PILLAR_SIZE.Y + 1.6
	WorldParts.part({ name = "Beam", size = Vector3.new(OPENING_WIDTH + PILLAR_SIZE.X * 2 + 2, 2.2, PILLAR_SIZE.Z + 0.6), cframe = origin * CFrame.new(0, beamY, 0), color = NAVY, parent = model })
	WorldParts.part({ name = "BeamGlow", size = Vector3.new(OPENING_WIDTH + PILLAR_SIZE.X * 2 + 2.2, 0.4, PILLAR_SIZE.Z + 0.8), cframe = origin * CFrame.new(0, beamY - 1.1, 0), color = options.color, material = Enum.Material.Neon, parent = model })
	WorldParts.part({ name = "Crest", size = Vector3.new(3, 3, 1), cframe = origin * CFrame.new(0, beamY + 2, 0) * CFrame.Angles(0, 0, math.rad(45)), color = GOLD, material = Enum.Material.Neon, parent = model })
end

local function buildVortex(model: Model, origin: CFrame, options: PortalOptions)
	local centerY = 0.6 + OPENING_HEIGHT / 2
	local vortex = WorldParts.part({
		name = "Vortex",
		size = Vector3.new(OPENING_WIDTH, OPENING_HEIGHT, 0.4),
		cframe = origin * CFrame.new(0, centerY, 0),
		color = options.color,
		material = Enum.Material.Neon,
		transparency = 0.35,
		canCollide = false,
		castShadow = false,
		parent = model,
	})
	WorldParts.part({
		name = "VortexCore",
		size = Vector3.new(OPENING_WIDTH * 0.55, OPENING_HEIGHT * 0.6, 0.5),
		cframe = origin * CFrame.new(0, centerY, 0),
		color = options.secondaryColor,
		material = Enum.Material.Neon,
		transparency = 0.25,
		canCollide = false,
		castShadow = false,
		parent = model,
	})

	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Name = "PortalSparkles"
	sparkles.Texture = SPARKLE_TEXTURE
	sparkles.LightEmission = 1
	sparkles.Color = ColorSequence.new(options.secondaryColor, Color3.new(1, 1, 1))
	sparkles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.8), NumberSequenceKeypoint.new(1, 0) })
	sparkles.Lifetime = NumberRange.new(1, 1.8)
	sparkles.Rate = 30
	sparkles.Speed = NumberRange.new(1, 3)
	sparkles.SpreadAngle = Vector2.new(30, 30)
	sparkles.EmissionDirection = Enum.NormalId.Front
	sparkles.Parent = vortex

	local light = Instance.new("PointLight")
	light.Color = options.color
	light.Range = 20
	light.Brightness = 2
	light.Parent = vortex
end

local function buildLabels(model: Model, origin: CFrame, options: PortalOptions)
	local signAnchor = WorldParts.part({
		name = "SignAnchor",
		size = Vector3.new(0.4, 0.4, 0.4),
		cframe = origin * CFrame.new(0, 0.6 + PILLAR_SIZE.Y + 6.5, 0),
		transparency = 1,
		canCollide = false,
		canQuery = false,
		parent = model,
	})
	WorldParts.billboardLabel(signAnchor, {
		name = "Title",
		text = options.title,
		size = UDim2.fromScale(18, 3.4),
		offset = Vector3.zero,
		textColor = options.color,
		maxDistance = 300,
	})
	WorldParts.billboardLabel(signAnchor, {
		name = "Subtitle",
		text = options.subtitle,
		size = UDim2.fromScale(16, 1.6),
		offset = Vector3.new(0, -2.8, 0),
		maxDistance = 120,
	})

	local promptAnchor = WorldParts.part({
		name = "PromptAnchor",
		size = Vector3.new(0.4, 0.4, 0.4),
		cframe = origin * CFrame.new(0, 3, -1.5),
		transparency = 1,
		canCollide = false,
		canQuery = false,
		parent = model,
	})
	local prompt = WorldParts.prompt(promptAnchor, {
		name = TravelPortalBuilder.PROMPT_NAME,
		actionText = options.actionText,
		objectText = options.title,
		holdDuration = 0.5,
		maxDistance = 12,
	})
	prompt:SetAttribute("Destination", options.destination)
end

function TravelPortalBuilder.build(parent: Instance, origin: CFrame, options: PortalOptions): Model
	local model = WorldParts.model(options.name)
	buildFrame(model, origin, options)
	buildVortex(model, origin, options)
	buildLabels(model, origin, options)
	model.PrimaryPart = model:FindFirstChild("Step") :: BasePart
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model.Parent = parent
	return model
end

return table.freeze(TravelPortalBuilder)
