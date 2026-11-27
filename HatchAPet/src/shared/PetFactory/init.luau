--[[
	PetFactory: builds the 3D model for a pet.

	Every species is a sculpt (SculptBuilder). Lookup order:
	  1. The species model saved in the place (Pet Gallery, see PetModelLibrary), edited in
	     Studio: a sculpt, or a hand-made model (never grafted)
	  2. Its code sculpt: hand-sculpted (Sculpts, Epic and above) or its voxel model with
	     fusion slots (VoxelSculpt, from PetAppearances, Super Rare and below)

	So editing (or replacing) a species model in Workspace.PetGallery changes that pet
	everywhere: pen, index, spin, hatch reveal and fusions.

	Fused pets have no species: buildPet builds them from the look stored in their record
	(see FusionGenetics and LookCodec): the host parent's sculpt with grafted parts of the
	other parent (SculptBuilder). Old fusions of two voxel pets, made before every species
	became a sculpt, store a voxel appearance and are still built from it (VoxelBuilder).
]]

local LookCodec = require(script.LookCodec)
local ModifierEffects = require(script.ModifierEffects)
local PetInfo = require(script.Parent.PetInfo)
local PetMath = require(script.Parent.PetMath)
local PetModelLibrary = require(script.PetModelLibrary)
local SculptBuilder = require(script.SculptBuilder)
local VoxelBuilder = require(script.VoxelBuilder)
local Pets = require(script.Parent.Config.Pets)
local Rarities = require(script.Parent.Config.Rarities)

local SPARKLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local FUSION_SHELL_NAME = "FusionShell"
-- Species models dip a hair below the floor by design (paws); only lift deeper than this.
local GROUND_TOLERANCE = 0.1

export type BuildOptions = {
	weight: number?,
	modifiers: { [string]: boolean }?,
}

local PetFactory = {}

-- The species' sculpt (saved in the place or from code), or its hand-made saved model.
local function buildSpeciesModel(petId: string): Model
	if PetModelLibrary.getKind(petId) ~= "Sculpt" then
		local saved = PetModelLibrary.loadModel(petId)
		if saved then
			return saved
		end
	end
	local model = SculptBuilder.buildSpecies(petId)
	assert(model, `No model for pet {petId}`)
	return model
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

	local model = buildSpeciesModel(petId)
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

	local sculptLook = LookCodec.decodeSculpt(pet.fusion.look)
	local model = if sculptLook then SculptBuilder.buildFusion(sculptLook) else nil
	if not model then
		model = VoxelBuilder.build(LookCodec.decode(pet.fusion.look), PetInfo.getDisplayName(pet))
		restOnGround(model)
	end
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
