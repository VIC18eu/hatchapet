--[[
	VoxelBuilder: assembles a voxel pet from an appearance (archetype + proportions +
	palette + features, see PetAppearances): the archetype's body, every feature, the
	default paws and the shared glossy eyes.

	Voxel species are built through VoxelSculpt, which groups these parts into fusion slots.
	Old fusions of two voxel pets (made before every species became a sculpt) store such an
	appearance in their look and are still built straight from here by PetFactory.

	`featureAttribute`, when given, is set to the feature name on every part and attachment a
	feature creates (archetype parts, paws and eyes get none), so callers can tell them apart.
]]

local BuildContext = require(script.Parent.BuildContext)
local PetArchetypes = require(script.Parent.PetArchetypes)
local PetFeatures = require(script.Parent.PetFeatures)

-- Big, glossy eyes read as "cute" from far away; two highlights give them life.
local EYE_SIZE = Vector3.new(0.46, 0.62, 0.08)
local EYE_SHINE_SIZE = Vector3.new(0.17, 0.17, 0.04)
local EYE_SMALL_SHINE_SIZE = Vector3.new(0.08, 0.08, 0.04)
-- Features that replace the default darker paws on the feet.
local CUSTOM_FOOT_FEATURES = { "sneakers", "hooves", "talons" }
local DEFAULT_EYE_COLOR = Color3.fromRGB(25, 25, 35)

export type Appearance = {
	archetype: string,
	proportions: { [string]: any }?,
	palette: { [string]: Color3 },
	features: { string },
}

export type BuildOptions = {
	featureAttribute: string?,
}

local VoxelBuilder = {}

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

-- Parts of the model and attachments on its root, for spotting what a feature added.
local function snapshot(model: Model, root: BasePart): { [Instance]: boolean }
	local seen = {}
	for _, child in model:GetChildren() do
		seen[child] = true
	end
	for _, child in root:GetChildren() do
		seen[child] = true
	end
	return seen
end

local function tagNew(model: Model, root: BasePart, before: { [Instance]: boolean }, attribute: string, featureName: string)
	for _, container in { model, root } do
		for _, child in container:GetChildren() do
			if not before[child] and (child:IsA("BasePart") or child:IsA("Attachment")) then
				child:SetAttribute(attribute, featureName)
			end
		end
	end
end

--[[
	Builds the pet (root at the origin, the ground point under its centre) and returns it
	with its build context (anchors: body, head, tail base, feet).
]]
function VoxelBuilder.build(appearance: Appearance, label: string, options: BuildOptions?)
	local buildArchetype = PetArchetypes[appearance.archetype]
	assert(buildArchetype, `Unknown archetype {appearance.archetype} for pet {label}`)
	local featureAttribute = options and options.featureAttribute

	local model = Instance.new("Model")
	local root = createRoot(model)

	local context = BuildContext.new(model, appearance.archetype, appearance.palette)
	buildArchetype(context, appearance.proportions or {})

	for _, featureName in appearance.features do
		local applyFeature = PetFeatures[featureName]
		if applyFeature then
			local before = if featureAttribute then snapshot(model, root) else nil
			applyFeature(context)
			if featureAttribute and before then
				tagNew(model, root, before, featureAttribute, featureName)
			end
		else
			warn(`[VoxelBuilder] Unknown feature "{featureName}" on pet {label}`)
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
	return model, context
end

return table.freeze(VoxelBuilder)
