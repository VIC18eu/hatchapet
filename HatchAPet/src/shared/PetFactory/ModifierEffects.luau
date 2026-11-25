--[[
	Visual treatment for pet modifiers. Effects stack, so a Gold + Rainbow + Aura pet
	is gold-plated, rainbow-glinting and wrapped in an aura at the same time.

	Animated parts of the effects (rainbow hue cycling, aura ring spin) are driven
	client-side by PetAnimator, which looks for the attributes set here.
]]

local GOLD_COLOR = Color3.fromRGB(255, 196, 40)
local GOLD_DARK = Color3.fromRGB(220, 150, 20)
local SPARKLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local ELECTRIC_COLOR = Color3.fromRGB(255, 236, 70)
local SHINY_SHELL_NAME = "ShinyShell"
local SHINY_SHELL_PADDING = 0.4
-- Pets up to this size (studs) keep the original sparkle look; bigger ones scale it up.
local SHINY_REFERENCE_SIZE = 4
local SHINY_MAX_SIZE_FACTOR = 4
-- How much of the pet's extra size the sparkles grow by (0 = never grow, 1 = grow with the pet).
local SHINY_SPARKLE_GROWTH = 0.4

local ModifierEffects = {}

local function isDecorativeDetail(part: BasePart): boolean
	-- Eyes, teeth and neon details keep their colours so the pet stays readable.
	local tag = part:GetAttribute("PetPartTag")
	return tag == "Eye" or part.Material == Enum.Material.Neon
end

local function getBodyParts(model: Model): { BasePart }
	local parts = {}
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Transparency < 1 and descendant.Name ~= SHINY_SHELL_NAME then
			table.insert(parts, descendant)
		end
	end
	return parts
end

local function getRootAttachment(model: Model, name: string): Attachment
	local root = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
	assert(root, "Pet model has no parts")
	local existing = root:FindFirstChild(name)
	if existing then
		return existing :: Attachment
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.Parent = root
	return attachment
end

local function getModelHeight(model: Model): number
	local _, size = model:GetBoundingBox()
	return size.Y
end

function ModifierEffects.applyGold(model: Model)
	for index, part in getBodyParts(model) do
		if not isDecorativeDetail(part) then
			part.Color = if index % 3 == 0 then GOLD_DARK else GOLD_COLOR
			part.Material = Enum.Material.Metal
			part.Reflectance = 0.25
		end
	end
end

function ModifierEffects.applyShiny(model: Model)
	for _, part in getBodyParts(model) do
		if not isDecorativeDetail(part) then
			part.Reflectance = math.max(part.Reflectance, 0.15)
		end
	end

	-- Sparkles spawn on the surface of an invisible shell wrapping the pet and drift
	-- outwards, so even big pets show them instead of hiding them inside their body.
	local boundsCFrame, boundsSize = model:GetBoundingBox()
	local sizeFactor = math.clamp(math.max(boundsSize.X, boundsSize.Y, boundsSize.Z) / SHINY_REFERENCE_SIZE, 1, SHINY_MAX_SIZE_FACTOR)
	local shell = Instance.new("Part")
	shell.Name = SHINY_SHELL_NAME
	shell.Size = boundsSize + Vector3.one * SHINY_SHELL_PADDING
	shell.CFrame = boundsCFrame
	shell.Transparency = 1
	shell.Anchored = true
	shell.CanCollide = false
	shell.CanTouch = false
	shell.CanQuery = false
	shell.CastShadow = false
	shell.Massless = true
	shell.Parent = model

	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Name = "ShinySparkles"
	sparkles.Texture = SPARKLE_TEXTURE
	sparkles.LightEmission = 1
	sparkles.Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(170, 240, 255))
	sparkles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.3, 0.6 * (1 + (sizeFactor - 1) * SHINY_SPARKLE_GROWTH)),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparkles.Lifetime = NumberRange.new(0.6, 1.2)
	-- More surface needs more sparkles, but kept linear so big pets don't turn into a glare.
	sparkles.Rate = 10 * sizeFactor
	sparkles.Speed = NumberRange.new(0.5, 1.5)
	sparkles.Shape = Enum.ParticleEmitterShape.Box
	sparkles.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	sparkles.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	sparkles.Parent = shell

	local light = Instance.new("PointLight")
	light.Name = "ShinyLight"
	light.Color = Color3.fromRGB(200, 245, 255)
	light.Brightness = 1.5
	light.Range = 8 + (sizeFactor - 1) * 2
	light.Parent = shell
end

function ModifierEffects.applyRainbow(model: Model)
	local highlight = Instance.new("Highlight")
	highlight.Name = "RainbowHighlight"
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.FillTransparency = 0.7
	highlight.OutlineTransparency = 0
	highlight.FillColor = Color3.fromHSV(0, 1, 1)
	highlight.OutlineColor = Color3.fromHSV(0.5, 1, 1)
	highlight.Parent = model
	model:SetAttribute("IsRainbow", true)
end

function ModifierEffects.applyAura(model: Model, auraColor: Color3)
	local height = getModelHeight(model)
	local _, size = model:GetBoundingBox()
	local footprint = math.max(size.X, size.Z)

	local attachment = getRootAttachment(model, "AuraAttachment")
	attachment.Position = Vector3.new(0, 0.2, 0)

	local swirl = Instance.new("ParticleEmitter")
	swirl.Name = "AuraSwirl"
	swirl.Texture = SPARKLE_TEXTURE
	swirl.LightEmission = 1
	swirl.Color = ColorSequence.new(auraColor, Color3.fromRGB(255, 255, 255))
	swirl.Transparency = NumberSequence.new(0.1, 1)
	swirl.Size = NumberSequence.new(footprint * 0.35, 0)
	swirl.Lifetime = NumberRange.new(1, 1.6)
	swirl.Rate = 25
	swirl.Speed = NumberRange.new(height * 0.6, height * 0.9)
	swirl.SpreadAngle = Vector2.new(12, 12)
	swirl.EmissionDirection = Enum.NormalId.Top
	swirl.Shape = Enum.ParticleEmitterShape.Disc
	swirl.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	swirl.Parent = attachment

	local ring = Instance.new("Part")
	ring.Name = "AuraRing"
	ring.Shape = Enum.PartType.Cylinder
	ring.Material = Enum.Material.Neon
	ring.Color = auraColor
	ring.Transparency = 0.45
	ring.Size = Vector3.new(0.15, footprint * 1.25, footprint * 1.25)
	local root = model.PrimaryPart :: BasePart
	ring.CFrame = root.CFrame * CFrame.new(0, 0.1, 0) * CFrame.Angles(0, 0, math.rad(90))
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanTouch = false
	ring.CanQuery = false
	ring.CastShadow = false
	ring.Parent = model

	local light = Instance.new("PointLight")
	light.Name = "AuraLight"
	light.Color = auraColor
	light.Brightness = 2
	light.Range = footprint * 2
	light.Parent = attachment

	model:SetAttribute("HasAura", true)
end

-- Electrified (Storm mutation): yellow sparks crackle around the pet.
function ModifierEffects.applyElectrified(model: Model)
	local boundsCFrame, boundsSize = model:GetBoundingBox()
	local sizeFactor = math.clamp(math.max(boundsSize.X, boundsSize.Y, boundsSize.Z) / SHINY_REFERENCE_SIZE, 1, SHINY_MAX_SIZE_FACTOR)
	local shell = Instance.new("Part")
	shell.Name = "ElectricShell"
	shell.Size = boundsSize
	shell.CFrame = boundsCFrame
	shell.Transparency = 1
	shell.Anchored = true
	shell.CanCollide = false
	shell.CanTouch = false
	shell.CanQuery = false
	shell.CastShadow = false
	shell.Massless = true
	shell.Parent = model

	local sparks = Instance.new("ParticleEmitter")
	sparks.Name = "ElectricSparks"
	sparks.Texture = SPARKLE_TEXTURE
	sparks.LightEmission = 1
	sparks.Color = ColorSequence.new(Color3.fromRGB(255, 255, 200), ELECTRIC_COLOR)
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.5 * sizeFactor ^ 0.5),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Lifetime = NumberRange.new(0.12, 0.3)
	sparks.Rate = 8 * sizeFactor
	sparks.Speed = NumberRange.new(4, 8)
	sparks.Shape = Enum.ParticleEmitterShape.Box
	sparks.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	sparks.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	sparks.Parent = shell

	local light = Instance.new("PointLight")
	light.Name = "ElectricLight"
	light.Color = ELECTRIC_COLOR
	light.Brightness = 1
	light.Range = 6 + (sizeFactor - 1) * 2
	light.Parent = shell
	model:SetAttribute("IsElectrified", true)
end

function ModifierEffects.apply(model: Model, modifiers: { [string]: boolean }, auraColor: Color3)
	-- Gold first so Shiny's reflectance boost applies on top of the gold material.
	if modifiers.Gold then
		ModifierEffects.applyGold(model)
	end
	if modifiers.Shiny then
		ModifierEffects.applyShiny(model)
	end
	if modifiers.Rainbow then
		ModifierEffects.applyRainbow(model)
	end
	if modifiers.Aura then
		ModifierEffects.applyAura(model, auraColor)
	end
	if modifiers.Electrified then
		ModifierEffects.applyElectrified(model)
	end
end

return table.freeze(ModifierEffects)
