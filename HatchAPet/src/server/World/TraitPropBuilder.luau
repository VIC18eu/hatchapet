--[[
	Props that pet abilities and mutations drop in the pen (TraitService), plus the
	Meteor Shower meteors (MeteorService):
	  fossil, bottle, star, stardust, nugget, ice block - pickups with an invisible touch
	            box the owner walks into
	  lava    - a glowing puddle (Molten) that cools into a nugget
	  pinata  - a striped piñata hanging from a rope, with the "Hit!" prompt
	  meteor  - a smoking rock in a crater, with the "Mine!" prompt

	Everything is anchored and non-colliding, built around a ground position.
]]

local WorldParts = require(script.Parent.WorldParts)

local BONE_COLOR = Color3.fromRGB(240, 228, 200)
local GOLD_COLOR = Color3.fromRGB(255, 200, 40)
local DIRT_COLOR = Color3.fromRGB(122, 86, 52)
local WATER_COLOR = Color3.fromRGB(70, 170, 240)
local GLASS_COLOR = Color3.fromRGB(150, 230, 210)
local CORK_COLOR = Color3.fromRGB(170, 120, 70)
local NOTE_COLOR = Color3.fromRGB(245, 235, 200)
local STAR_COLOR = Color3.fromRGB(255, 230, 110)
local ROPE_COLOR = Color3.fromRGB(150, 110, 70)
local STARDUST_COLOR = Color3.fromRGB(170, 160, 255)
local LAVA_COLOR = Color3.fromRGB(255, 110, 30)
local LAVA_CRUST_COLOR = Color3.fromRGB(70, 40, 35)
local ICE_COLOR = Color3.fromRGB(170, 225, 255)
local METEOR_COLOR = Color3.fromRGB(70, 60, 66)
local METEOR_GLOW_COLOR = Color3.fromRGB(255, 120, 50)
local CRATER_COLOR = Color3.fromRGB(60, 50, 45)
local PINATA_STRIPES = {
	Color3.fromRGB(255, 90, 160),
	Color3.fromRGB(255, 210, 60),
	Color3.fromRGB(70, 200, 255),
	Color3.fromRGB(120, 230, 90),
}
local SPARKLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

local ICE_BLOCK_SIZE = 3
local METEOR_SIZE = 4.5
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

-- Invisible box the owner walks into to pick a prop up.
local function addTouchBox(model: Model, base: CFrame): BasePart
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
	return touchBox
end

local function addSparkles(part: BasePart, color: Color3, rate: number, size: number)
	local attachment = Instance.new("Attachment")
	attachment.Parent = part
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Texture = SPARKLE_TEXTURE
	sparkles.LightEmission = 1
	sparkles.Color = ColorSequence.new(color)
	sparkles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, size), NumberSequenceKeypoint.new(1, 0) })
	sparkles.Lifetime = NumberRange.new(0.6, 1.1)
	sparkles.Rate = rate
	sparkles.Speed = NumberRange.new(1, 2.5)
	sparkles.SpreadAngle = Vector2.new(60, 60)
	sparkles.Parent = attachment
end

local function addGlow(part: BasePart, color: Color3, brightness: number)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = brightness
	light.Range = 10
	light.Parent = part
end

local function randomBase(groundPosition: Vector3): CFrame
	return CFrame.new(groundPosition) * CFrame.Angles(0, math.random() * math.pi * 2, 0)
end

-- A bone (or golden bone) on a dirt mound. Returns the model and its touch box.
function TraitPropBuilder.buildFossil(groundPosition: Vector3, isGolden: boolean, parent: Instance): (Model, BasePart)
	local model = WorldParts.model(if isGolden then "GoldenFossil" else "Fossil")
	local base = randomBase(groundPosition)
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
	local touchBox = addTouchBox(model, base)
	addSparkles(shaft, if isGolden then GOLD_COLOR else Color3.new(1, 1, 1), if isGolden then 14 else 5, if isGolden then 0.9 else 0.5)
	if isGolden then
		addGlow(shaft, GOLD_COLOR, 2)
	end
	model.Parent = parent
	return model, touchBox
end

-- A glass bottle lying in a little puddle, with a rolled-up note inside.
function TraitPropBuilder.buildBottle(groundPosition: Vector3, parent: Instance): (Model, BasePart)
	local model = WorldParts.model("Bottle")
	local base = randomBase(groundPosition)
	WorldParts.disc({ name = "Puddle", radius = 1.6, thickness = 0.1, cframe = base * CFrame.new(0, 0.06, 0), color = WATER_COLOR, material = Enum.Material.Glass, transparency = 0.3, canCollide = false, canQuery = false, parent = model }).CanTouch = false
	local glass = decorPart({ name = "Glass", shape = Enum.PartType.Cylinder, size = Vector3.new(1.8, 0.8, 0.8), cframe = base * CFrame.new(0, 0.45, 0), color = GLASS_COLOR, material = Enum.Material.Glass, transparency = 0.35, parent = model })
	decorPart({ name = "Neck", shape = Enum.PartType.Cylinder, size = Vector3.new(0.6, 0.4, 0.4), cframe = base * CFrame.new(1.15, 0.45, 0), color = GLASS_COLOR, material = Enum.Material.Glass, transparency = 0.35, parent = model })
	decorPart({ name = "Cork", shape = Enum.PartType.Cylinder, size = Vector3.new(0.3, 0.42, 0.42), cframe = base * CFrame.new(1.55, 0.45, 0), color = CORK_COLOR, parent = model })
	decorPart({ name = "Note", shape = Enum.PartType.Cylinder, size = Vector3.new(1.1, 0.35, 0.35), cframe = base * CFrame.new(0, 0.45, 0), color = NOTE_COLOR, parent = model })
	model.PrimaryPart = glass
	local touchBox = addTouchBox(model, base)
	addSparkles(glass, Color3.fromRGB(150, 220, 255), 5, 0.5)
	model.Parent = parent
	return model, touchBox
end

-- A fallen, glowing star stuck in the grass.
function TraitPropBuilder.buildStar(groundPosition: Vector3, parent: Instance): (Model, BasePart)
	local model = WorldParts.model("WishingStar")
	local base = randomBase(groundPosition)
	local center = base * CFrame.new(0, 1.3, 0)
	local core = decorPart({ name = "Core", shape = Enum.PartType.Ball, size = Vector3.one * 1.1, cframe = center, color = STAR_COLOR, material = Enum.Material.Neon, parent = model })
	-- Five points around the core, like a drawn star standing upright.
	for index = 0, 4 do
		local angle = index * math.pi * 2 / 5
		decorPart({
			name = "Point",
			size = Vector3.new(0.5, 1.3, 0.5),
			cframe = center * CFrame.Angles(0, 0, angle) * CFrame.new(0, 0.9, 0),
			color = STAR_COLOR,
			material = Enum.Material.Neon,
			parent = model,
		})
	end
	decorPart({ name = "Crater", size = Vector3.new(2.6, 0.2, 2.6), cframe = base * CFrame.new(0, 0.1, 0), color = DIRT_COLOR, material = Enum.Material.Ground, parent = model })
	model.PrimaryPart = core
	local touchBox = addTouchBox(model, base)
	addSparkles(core, STAR_COLOR, 12, 0.8)
	addGlow(core, STAR_COLOR, 3)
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

-- A little heap of glittering stardust (Astral).
function TraitPropBuilder.buildStardust(groundPosition: Vector3, parent: Instance): (Model, BasePart)
	local model = WorldParts.model("Stardust")
	local base = randomBase(groundPosition)
	local heap = decorPart({ name = "Heap", shape = Enum.PartType.Ball, size = Vector3.new(2, 0.8, 2), cframe = base * CFrame.new(0, 0.2, 0), color = STARDUST_COLOR, material = Enum.Material.Neon, transparency = 0.15, parent = model })
	for index = 1, 4 do
		local angle = index * math.pi / 2
		decorPart({
			name = "Twinkle",
			size = Vector3.one * 0.35,
			cframe = base * CFrame.new(math.cos(angle) * 0.9, 0.7, math.sin(angle) * 0.9) * CFrame.Angles(0.6, angle, 0.6),
			color = Color3.new(1, 1, 1),
			material = Enum.Material.Neon,
			parent = model,
		})
	end
	model.PrimaryPart = heap
	local touchBox = addTouchBox(model, base)
	addSparkles(heap, STARDUST_COLOR, 14, 0.6)
	addGlow(heap, STARDUST_COLOR, 1.5)
	model.Parent = parent
	return model, touchBox
end

local function decorDisc(properties: { [string]: any }): Part
	properties.canCollide = false
	properties.canQuery = false
	properties.castShadow = false
	local disc = WorldParts.disc(properties :: any)
	disc.CanTouch = false
	return disc
end

-- A glowing lava puddle (Molten) that the server swaps for a nugget once it cools.
function TraitPropBuilder.buildLavaPuddle(groundPosition: Vector3, parent: Instance): Model
	local model = WorldParts.model("LavaPuddle")
	local base = randomBase(groundPosition)
	decorDisc({ name = "Crust", radius = 2.1, thickness = 0.1, cframe = base * CFrame.new(0, 0.05, 0), color = LAVA_CRUST_COLOR, material = Enum.Material.Basalt, parent = model })
	local lava = decorDisc({ name = "Lava", radius = 1.8, thickness = 0.15, cframe = base * CFrame.new(0, 0.09, 0), color = LAVA_COLOR, material = Enum.Material.Neon, parent = model })
	model.PrimaryPart = lava
	addGlow(lava, LAVA_COLOR, 3)
	model.Parent = parent
	return model
end

-- A gold nugget on cooled lava rock (what a Molten puddle turns into).
function TraitPropBuilder.buildNugget(groundPosition: Vector3, parent: Instance): (Model, BasePart)
	local model = WorldParts.model("GoldNugget")
	local base = randomBase(groundPosition)
	decorDisc({ name = "Crust", radius = 1.6, thickness = 0.12, cframe = base * CFrame.new(0, 0.06, 0), color = LAVA_CRUST_COLOR, material = Enum.Material.Basalt, parent = model })
	local nugget = decorPart({ name = "Nugget", size = Vector3.new(1.2, 0.8, 1), cframe = base * CFrame.new(0, 0.5, 0) * CFrame.Angles(0.3, 0.4, 0.2), color = GOLD_COLOR, material = Enum.Material.Metal, parent = model })
	decorPart({ name = "Chunk", size = Vector3.new(0.7, 0.6, 0.7), cframe = base * CFrame.new(0.6, 0.4, 0.3) * CFrame.Angles(0.5, 0.9, 0.1), color = GOLD_COLOR, material = Enum.Material.Metal, parent = model })
	model.PrimaryPart = nugget
	local touchBox = addTouchBox(model, base)
	addSparkles(nugget, GOLD_COLOR, 8, 0.6)
	model.Parent = parent
	return model, touchBox
end

-- A translucent ice block (Frozen piggy bank) with a coin frozen inside.
function TraitPropBuilder.buildIceBlock(groundPosition: Vector3, parent: Instance): (Model, BasePart)
	local model = WorldParts.model("IceBlock")
	local base = randomBase(groundPosition)
	local center = base * CFrame.new(0, ICE_BLOCK_SIZE / 2, 0)
	local block = decorPart({ name = "Ice", size = Vector3.one * ICE_BLOCK_SIZE, cframe = center, color = ICE_COLOR, material = Enum.Material.Ice, transparency = 0.35, parent = model })
	decorPart({ name = "Coin", shape = Enum.PartType.Cylinder, size = Vector3.new(0.25, 1.3, 1.3), cframe = center * CFrame.Angles(0.4, math.rad(90), 0), color = GOLD_COLOR, material = Enum.Material.Metal, parent = model })
	model.PrimaryPart = block
	local touchBox = addTouchBox(model, base)
	addSparkles(block, Color3.new(1, 1, 1), 4, 0.5)
	model.Parent = parent
	return model, touchBox
end

-- A smoking meteor in a small crater. Returns the model and the rock (prompt attachment).
function TraitPropBuilder.buildMeteor(groundPosition: Vector3, parent: Instance): (Model, BasePart)
	local model = WorldParts.model("Meteor")
	local base = randomBase(groundPosition)
	decorDisc({ name = "Crater", radius = METEOR_SIZE * 0.9, thickness = 0.12, cframe = base * CFrame.new(0, 0.07, 0), color = CRATER_COLOR, material = Enum.Material.Ground, parent = model })
	local rock = WorldParts.part({
		name = "Rock",
		shape = Enum.PartType.Ball,
		size = Vector3.new(METEOR_SIZE, METEOR_SIZE * 0.8, METEOR_SIZE),
		cframe = base * CFrame.new(0, METEOR_SIZE * 0.3, 0),
		color = METEOR_COLOR,
		material = Enum.Material.Basalt,
		canQuery = false,
		parent = model,
	})
	rock.CanTouch = false
	for index = 1, 3 do
		local angle = index * math.pi * 2 / 3
		decorPart({
			name = "Ember",
			size = Vector3.new(0.8, 0.5, 0.8),
			cframe = base * CFrame.new(math.cos(angle) * METEOR_SIZE * 0.42, METEOR_SIZE * 0.45, math.sin(angle) * METEOR_SIZE * 0.42) * CFrame.Angles(0.4, angle, 0.3),
			color = METEOR_GLOW_COLOR,
			material = Enum.Material.Neon,
			parent = model,
		})
	end
	model.PrimaryPart = rock
	addGlow(rock, METEOR_GLOW_COLOR, 2)

	local smoke = Instance.new("Smoke")
	smoke.Color = Color3.fromRGB(90, 80, 80)
	smoke.Opacity = 0.15
	smoke.RiseVelocity = 3
	smoke.Size = 3
	smoke.Parent = rock

	local promptAttachment = Instance.new("Attachment")
	promptAttachment.Name = "PromptAttachment"
	promptAttachment.Position = Vector3.new(0, METEOR_SIZE * 0.5, 0)
	promptAttachment.Parent = rock
	model:SetAttribute("Center", rock.Position)
	model.Parent = parent
	return model, rock
end

return table.freeze(TraitPropBuilder)
