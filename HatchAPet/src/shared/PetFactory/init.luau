--[[
	PetFactory: builds the 3D model for a pet.

	Lookup order:
	  1. ReplicatedStorage.PetModels[petId] (hand-made or ForgeGUI-generated model)
	  2. Hand-sculpted voxel model from Sculpts (Epic and above)
	  3. Procedural voxel model from PetAppearances (archetype + features)

	PetAppearances stays the source for fusions: sculpted species also keep an archetype
	look there, which is what their fused offspring inherit.

	So dropping a model named after a pet id into ReplicatedStorage.PetModels
	replaces the voxel version everywhere (pen, index, spin, hatch reveal).

	Fused pets have no species: buildPet builds them from the look stored in their
	record (see FusionGenetics and LookCodec), always as voxel models.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local BuildContext = require(script.BuildContext)
local LookCodec = require(script.LookCodec)
local ModifierEffects = require(script.ModifierEffects)
local PetAppearances = require(script.PetAppearances)
local PetArchetypes = require(script.PetArchetypes)
local PetFeatures = require(script.PetFeatures)
local PetInfo = require(script.Parent.PetInfo)
local PetMath = require(script.Parent.PetMath)
local Sculpt = require(script.Sculpt)
local Sculpts = require(script.Sculpts)
local Pets = require(script.Parent.Config.Pets)
local Rarities = require(script.Parent.Config.Rarities)

local CUSTOM_MODELS_FOLDER = "PetModels"
-- Big, glossy eyes read as "cute" from far away; two highlights give them life.
local EYE_SIZE = Vector3.new(0.46, 0.62, 0.08)
local EYE_SHINE_SIZE = Vector3.new(0.17, 0.17, 0.04)
local EYE_SMALL_SHINE_SIZE = Vector3.new(0.08, 0.08, 0.04)
-- Features that replace the default darker paws on the feet.
local CUSTOM_FOOT_FEATURES = { "sneakers", "hooves", "talons" }
local DEFAULT_EYE_COLOR = Color3.fromRGB(25, 25, 35)
local SPARKLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local FUSION_SHELL_NAME = "FusionShell"
-- Species models dip a hair below the floor by design (paws); only lift deeper than this.
local GROUND_TOLERANCE = 0.1

export type BuildOptions = {
	weight: number?,
	modifiers: { [string]: boolean }?,
}

local PetFactory = {}

local function createRoot(model: Model): BasePart
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.CFrame = CFrame.identity
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanTouch = false
	root.CanQuery = false
	root.Parent = model
	model.PrimaryPart = root
	return root
end

local function addEyes(context)
	local anchors = context:getAnchors()
	local eyeColor = context.palette.eye or DEFAULT_EYE_COLOR
	local eyeMaterial = if context.isEyeGlowing then Enum.Material.Neon else Enum.Material.SmoothPlastic
	local eyeZ = context:headFrontZ() - 0.05
	local eyeY = anchors.headCenter.Y + anchors.headSize.Y * 0.1

	for _, side in { -1, 1 } do
		local eyePosition = Vector3.new(side * anchors.headSize.X * 0.22, eyeY, eyeZ)
		context:addBlock("Eye", EYE_SIZE, eyePosition, eyeColor, { material = eyeMaterial, tag = "Eye" })
		if not context.isEyeGlowing then
			local shinePosition = eyePosition + Vector3.new(-0.1, 0.15, -0.05)
			context:addBlock("EyeShine", EYE_SHINE_SIZE, shinePosition, Color3.new(1, 1, 1), { tag = "Eye" })
			local smallShinePosition = eyePosition + Vector3.new(0.1, -0.14, -0.05)
			context:addBlock("EyeShine", EYE_SMALL_SHINE_SIZE, smallShinePosition, Color3.new(1, 1, 1), { tag = "Eye" })
		end
	end
end

local function buildVoxelModel(appearance, label: string): Model
	local buildArchetype = PetArchetypes[appearance.archetype]
	assert(buildArchetype, `Unknown archetype {appearance.archetype} for pet {label}`)

	local model = Instance.new("Model")
	createRoot(model)

	local context = BuildContext.new(model, appearance.archetype, appearance.palette)
	buildArchetype(context, appearance.proportions or {})

	for _, featureName in appearance.features do
		local applyFeature = PetFeatures[featureName]
		if applyFeature then
			applyFeature(context)
		else
			warn(`[PetFactory] Unknown feature "{featureName}" on pet {label}`)
		end
	end

	local hasCustomFeet = false
	for _, featureName in CUSTOM_FOOT_FEATURES do
		if table.find(appearance.features, featureName) then
			hasCustomFeet = true
		end
	end
	if not hasCustomFeet then
		PetFeatures.paws(context)
	end

	if not context.isSkippingDefaultEyes then
		addEyes(context)
	end
	-- Hovering creatures bob in the air instead of hopping (see WorldController).
	model:SetAttribute("Floats", appearance.archetype == "floater")
	return model
end

local function cloneCustomModel(petId: string): Model?
	local folder = ReplicatedStorage:FindFirstChild(CUSTOM_MODELS_FOLDER)
	local template = folder and folder:FindFirstChild(petId)
	if not template or not template:IsA("Model") then
		return nil
	end

	local model = template:Clone()
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanTouch = false
		end
	end
	-- Re-root custom models so their pivot sits on the ground under their centre.
	local boundingCFrame, boundingSize = model:GetBoundingBox()
	local groundPivot = CFrame.new(boundingCFrame.Position - Vector3.new(0, boundingSize.Y / 2, 0))
	model:PivotTo(CFrame.identity * groundPivot:Inverse() * model:GetPivot())
	createRoot(model)
	return model
end

local function buildSculptedModel(petId: string): Model?
	local sculptSpecies = Sculpts[petId]
	if not sculptSpecies then
		return nil
	end
	local model = Instance.new("Model")
	createRoot(model)
	local sculpt = Sculpt.new(model, PetAppearances[petId] and PetAppearances[petId].palette or {})
	sculptSpecies(sculpt)
	if math.abs(sculpt.scale - 1) > 0.001 then
		model:ScaleTo(sculpt.scale)
	end
	model:SetAttribute("Floats", sculpt.isFloating)
	model:SetAttribute("Sculpted", true)
	return model
end

local function buildSpeciesVoxelModel(petId: string): Model
	local appearance = PetAppearances[petId]
	assert(appearance, `No appearance defined for pet {petId}`)
	return buildVoxelModel(appearance, petId)
end

-- Two-colour sparkles drifting off every fused pet, so fusions read as special at a glance.
-- They spawn on an invisible shell around the pet (like Shiny) so they are never hidden inside it.
local function addFusionSparks(model: Model, color: Color3, tier: number)
	local boundsCFrame, boundsSize = model:GetBoundingBox()
	local shell = Instance.new("Part")
	shell.Name = FUSION_SHELL_NAME
	shell.Size = boundsSize + Vector3.one * 0.6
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
	sparks.Name = "FusionSparks"
	sparks.Texture = SPARKLE_TEXTURE
	sparks.LightEmission = 1
	sparks.Color = ColorSequence.new(color, Color3.fromRGB(120, 245, 255))
	sparks.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.4, 0.45),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparks.Lifetime = NumberRange.new(0.8, 1.4)
	sparks.Rate = math.min(4 + tier, 12)
	sparks.Speed = NumberRange.new(0.4, 1)
	sparks.Shape = Enum.ParticleEmitterShape.Box
	sparks.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	sparks.ShapeInOut = Enum.ParticleEmitterShapeInOut.Outward
	sparks.Parent = shell
end

-- Lowest point of the visible parts (rotated parts included), in model space.
local function getLowestPoint(model: Model): number
	local lowest = math.huge
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 1 then
			local cframe, size = part.CFrame, part.Size
			local halfHeight = (math.abs(cframe.RightVector.Y) * size.X + math.abs(cframe.UpVector.Y) * size.Y + math.abs(cframe.LookVector.Y) * size.Z) / 2
			lowest = math.min(lowest, cframe.Position.Y - halfHeight)
		end
	end
	return lowest
end

--[[
	Fused bodies can be low (a snail body) while inherited features hang down (a lion's
	mane, a T-Rex jaw). Rather than letting them sink into the floor, the whole pet is
	lifted until its lowest part rests on the ground. Runs before scaling, while the
	root still sits at the origin.
]]
local function restOnGround(model: Model)
	local lowest = getLowestPoint(model)
	if lowest >= -GROUND_TOLERANCE or lowest == math.huge then
		return
	end
	local lift = Vector3.new(0, -lowest, 0)
	local root = model.PrimaryPart
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant ~= root then
			descendant.CFrame += lift
		elseif descendant:IsA("Attachment") and descendant.Parent == root then
			descendant.Position += lift
		end
	end
end

local function finishModel(model: Model, weight: number, modifiers: { [string]: boolean }, rarityColor: Color3)
	-- Relative to the model's own scale (sculpts may already be scaled to their tier size).
	local scale = PetMath.getVisualScale(weight)
	if math.abs(scale - 1) > 0.01 then
		model:ScaleTo(model:GetScale() * scale)
	end
	ModifierEffects.apply(model, modifiers, rarityColor)
end

function PetFactory.build(petId: string, options: BuildOptions?): Model
	local species = Pets.get(petId)
	local weight = if options and options.weight then options.weight else 1
	local modifiers = if options and options.modifiers then options.modifiers else {}

	local model = cloneCustomModel(petId) or buildSculptedModel(petId) or buildSpeciesVoxelModel(petId)
	model.Name = species.displayName
	model:SetAttribute("PetId", petId)

	local rarity = Rarities.get(species.rarityId)
	finishModel(model, weight, modifiers, rarity.color)
	return model
end

--[[
	Builds the model of an owned pet record (species or fusion).
	`weight` overrides the record's weight (UI previews use 1 so every card is framed alike).
]]
function PetFactory.buildPet(pet, options: { weight: number? }?): Model
	local weight = if options and options.weight then options.weight else pet.weight or 1
	if not PetInfo.isFusion(pet) then
		return PetFactory.build(pet.petId, { weight = weight, modifiers = pet.modifiers })
	end

	local appearance = LookCodec.decode(pet.fusion.look)
	local model = buildVoxelModel(appearance, PetInfo.getDisplayName(pet))
	restOnGround(model)
	model.Name = PetInfo.getDisplayName(pet)
	model:SetAttribute("PetId", PetInfo.FUSION_PET_ID)
	model:SetAttribute("FusionTier", PetInfo.getTier(pet))

	local rarity = PetInfo.getRarity(pet)
	addFusionSparks(model, rarity.color, PetInfo.getTier(pet))
	finishModel(model, weight, pet.modifiers or {}, rarity.color)
	return model
end

-- Plain model without modifiers, for UI previews of undiscovered/offer pets.
function PetFactory.buildPreview(petId: string): Model
	return PetFactory.build(petId, { weight = 1, modifiers = {} })
end

return table.freeze(PetFactory)
