--[[
	Shared state while assembling one voxel pet.

	Coordinates are model-local: origin = ground point under the pet's centre,
	+Y up, the pet faces -Z (Roblox's forward direction).
]]

export type Palette = {
	primary: Color3,
	secondary: Color3,
	accent: Color3,
	eye: Color3?,
	head: Color3?,
	legs: Color3?,
	ears: Color3?,
}

export type Anchors = {
	bodyCenter: Vector3,
	bodySize: Vector3,
	headCenter: Vector3,
	headSize: Vector3,
	tailBase: Vector3,
	feet: { Vector3 },
	footSize: Vector3,
}

export type BlockOptions = {
	material: Enum.Material?,
	transparency: number?,
	shape: Enum.PartType?,
	tag: string?,
}

local BuildContext = {}
BuildContext.__index = BuildContext

function BuildContext.new(model: Model, archetype: string, palette: Palette)
	local self = setmetatable({}, BuildContext)
	self.model = model
	self.archetype = archetype
	self.palette = palette
	self.anchors = nil :: Anchors?
	self.isSkippingDefaultEyes = false
	self.isEyeGlowing = false
	return self
end

--[[
	Adds an anchored, non-colliding block. `placement` is either a position
	(axis-aligned) or a full CFrame (for rotated blocks).
]]
function BuildContext:addBlock(
	name: string,
	size: Vector3,
	placement: Vector3 | CFrame,
	color: Color3,
	options: BlockOptions?
): BasePart
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = if typeof(placement) == "CFrame" then placement else CFrame.new(placement)
	part.Color = color
	part.Material = if options and options.material then options.material else Enum.Material.SmoothPlastic
	part.Transparency = if options and options.transparency then options.transparency else 0
	if options and options.shape then
		part.Shape = options.shape
	end
	if options and options.tag then
		part:SetAttribute("PetPartTag", options.tag)
	end
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CastShadow = true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = self.model
	return part
end

function BuildContext:getAnchors(): Anchors
	assert(self.anchors, "Archetype must set anchors before features run")
	return self.anchors :: Anchors
end

function BuildContext:headColor(): Color3
	return self.palette.head or self.palette.primary
end

function BuildContext:legColor(): Color3
	return self.palette.legs or self.palette.primary
end

function BuildContext:earColor(): Color3
	return self.palette.ears or self:headColor()
end

-- Front face Z of the head (the head faces -Z).
function BuildContext:headFrontZ(): number
	local anchors = self:getAnchors()
	return anchors.headCenter.Z - anchors.headSize.Z / 2
end

function BuildContext:headTopY(): number
	local anchors = self:getAnchors()
	return anchors.headCenter.Y + anchors.headSize.Y / 2
end

function BuildContext:bodyTopY(): number
	local anchors = self:getAnchors()
	return anchors.bodyCenter.Y + anchors.bodySize.Y / 2
end

return BuildContext
