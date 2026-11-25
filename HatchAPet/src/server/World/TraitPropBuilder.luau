--[[
	Props that pet abilities drop in the pen (see TraitService):
	  fossil  - a bone lying on the ground (golden for the rare Golden Fossil), with an
	            invisible touch box the owner walks into to dig it up
	  pinata  - a striped piñata hanging from a rope, with the "Hit!" prompt

	Everything is anchored and non-colliding, built around a ground position.
]]

local WorldParts = require(script.Parent.WorldParts)

local BONE_COLOR = Color3.fromRGB(240, 228, 200)
local GOLD_COLOR = Color3.fromRGB(255, 200, 40)
local DIRT_COLOR = Color3.fromRGB(122, 86, 52)
local ROPE_COLOR = Color3.fromRGB(150, 110, 70)
local PINATA_STRIPES = {
	Color3.fromRGB(255, 90, 160),
	Color3.fromRGB(255, 210, 60),
	Color3.fromRGB(70, 200, 255),
	Color3.fromRGB(120, 230, 90),
}
local SPARKLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

local PINATA_HANG_HEIGHT = 6.5
local ROPE_LENGTH = 5

local TraitPropBuilder = {}

local function decorPart(properties: WorldParts.PartProperties): Part
	properties.canCollide = false
	properties.canQuery = false
	local part = WorldParts.part(properties)
	part.CanTouch = false
	return part
end

-- A bone (or golden bone) on a dirt mound. Returns the model and its touch box.
function TraitPropBuilder.buildFossil(groundPosition: Vector3, isGolden: boolean, parent: Instance): (Model, BasePart)
	local model = WorldParts.model(if isGolden then "GoldenFossil" else "Fossil")
	local base = CFrame.new(groundPosition) * CFrame.Angles(0, math.random() * math.pi * 2, 0)
	local color = if isGolden then GOLD_COLOR else BONE_COLOR
	local material = if isGolden then Enum.Material.Metal else Enum.Material.SmoothPlastic

	decorPart({ name = "Mound", size = Vector3.new(3.2, 0.4, 2.2), cframe = base * CFrame.new(0, 0.2, 0), color = DIRT_COLOR, material = Enum.Material.Ground, parent = model })
	local shaft = decorPart({ name = "Shaft", size = Vector3.new(2.2, 0.45, 0.45), cframe = base * CFrame.new(0, 0.75, 0), color = color, material = material, parent = model })
	for _, x in { -1.15, 1.15 } do
		for _, z in { -0.3, 0.3 } do
			decorPart({ name = "Knob", shape = Enum.PartType.Ball, size = Vector3.one * 0.65, cframe = base * CFrame.new(x, 0.75, z), color = color, material = material, parent = model })
		end
	end
	model.PrimaryPart = shaft

	local touchBox = WorldParts.part({
		name = "TouchBox",
		size = Vector3.new(4, 5, 4),
		cframe = base * CFrame.new(0, 2.5, 0),
		transparency = 1,
		canCollide = false,
		canQuery = false,
		castShadow = false,
		parent = model,
	})
	touchBox.CanTouch = true

	local attachment = Instance.new("Attachment")
	attachment.Parent = shaft
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Texture = SPARKLE_TEXTURE
	sparkles.LightEmission = 1
	sparkles.Color = ColorSequence.new(if isGolden then GOLD_COLOR else Color3.new(1, 1, 1))
	sparkles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, if isGolden then 0.9 else 0.5), NumberSequenceKeypoint.new(1, 0) })
	sparkles.Lifetime = NumberRange.new(0.6, 1.1)
	sparkles.Rate = if isGolden then 14 else 5
	sparkles.Speed = NumberRange.new(1, 2.5)
	sparkles.SpreadAngle = Vector2.new(60, 60)
	sparkles.Parent = attachment

	if isGolden then
		local light = Instance.new("PointLight")
		light.Color = GOLD_COLOR
		light.Brightness = 2
		light.Range = 10
		light.Parent = shaft
	end

	model.Parent = parent
	return model, touchBox
end

-- A hanging, striped piñata. Returns the model and the part that holds the prompt.
function TraitPropBuilder.buildPinata(groundPosition: Vector3, parent: Instance): (Model, BasePart)
	local model = WorldParts.model("Pinata")
	local base = CFrame.new(groundPosition) * CFrame.Angles(0, math.random() * math.pi * 2, 0)
	local bodyCFrame = base * CFrame.new(0, PINATA_HANG_HEIGHT, 0)

	decorPart({ name = "Rope", size = Vector3.new(0.15, ROPE_LENGTH, 0.15), cframe = bodyCFrame * CFrame.new(0, 1 + ROPE_LENGTH / 2, 0), color = ROPE_COLOR, material = Enum.Material.Fabric, parent = model })

	-- Body made of coloured stripes, like the paper rings of a real piñata.
	local stripeWidth = 0.6
	local body
	for index, color in PINATA_STRIPES do
		local x = (index - (#PINATA_STRIPES + 1) / 2) * stripeWidth
		local stripe = decorPart({ name = "Stripe", size = Vector3.new(stripeWidth, 1.6, 1.4), cframe = bodyCFrame * CFrame.new(x, 0, 0), color = color, material = Enum.Material.Fabric, parent = model })
		body = body or stripe
	end
	local frontX = #PINATA_STRIPES * stripeWidth / 2
	decorPart({ name = "Neck", size = Vector3.new(0.6, 1.2, 0.8), cframe = bodyCFrame * CFrame.new(frontX + 0.1, 0.9, 0), color = PINATA_STRIPES[1], material = Enum.Material.Fabric, parent = model })
	decorPart({ name = "Head", size = Vector3.new(1.3, 0.8, 0.9), cframe = bodyCFrame * CFrame.new(frontX + 0.4, 1.6, 0), color = PINATA_STRIPES[2], material = Enum.Material.Fabric, parent = model })
	for _, z in { -0.25, 0.25 } do
		decorPart({ name = "Ear", size = Vector3.new(0.25, 0.6, 0.2), cframe = bodyCFrame * CFrame.new(frontX + 0.2, 2.2, z), color = PINATA_STRIPES[3], material = Enum.Material.Fabric, parent = model })
		decorPart({ name = "Eye", size = Vector3.new(0.05, 0.2, 0.2), cframe = bodyCFrame * CFrame.new(frontX + 1.06, 1.7, z), color = Color3.fromRGB(27, 27, 58), parent = model })
	end
	for _, x in { -0.9, 0.9 } do
		for _, z in { -0.45, 0.45 } do
			decorPart({ name = "Leg", size = Vector3.new(0.35, 0.9, 0.35), cframe = bodyCFrame * CFrame.new(x, -1.2, z), color = PINATA_STRIPES[4], material = Enum.Material.Fabric, parent = model })
		end
	end
	decorPart({ name = "Tassel", size = Vector3.new(0.6, 0.25, 0.25), cframe = bodyCFrame * CFrame.new(-frontX - 0.3, 0.3, 0), color = PINATA_STRIPES[1], material = Enum.Material.Neon, parent = model })
	model.PrimaryPart = body

	local promptAttachment = Instance.new("Attachment")
	promptAttachment.Name = "PromptAttachment"
	promptAttachment.Parent = body
	model:SetAttribute("BodyCenter", bodyCFrame.Position)

	model.Parent = parent
	return model, body
end

return table.freeze(TraitPropBuilder)
