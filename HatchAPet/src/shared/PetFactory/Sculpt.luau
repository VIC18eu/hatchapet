--[[
	Sculpt: toolkit for hand-built species models (Epic and above, see Sculpts/).

	Archetype pets (PetArchetypes + PetFeatures) are generic body plans that fusions can
	recombine. Sculpted pets are drawn one by one, so each can have its own anatomy,
	shading and effects while keeping the chunky voxel style.

	Coordinates are model-local, like BuildContext: origin = ground point under the pet's
	centre, +Y up, the pet faces -Z. Every part is anchored and non-colliding.

	Main helpers:
	  part / box / wedge / ball / cylinder   - single parts (Vector3 position or CFrame)
	  roundBox                               - a block with stepped (bevelled) edges
	  beam / chain                           - limbs, necks, tails and tentacles between points
	  mirror                                 - builds something on both sides (side = -1, 1)
	  eyes                                   - the cute glossy eyes every pet shares
	  emit / light                           - particles and lights for the top tiers

	Animation: parts given `anim = { kind, hinge }` swing around `hinge` in the pen (see
	WorldController): "Wing" and "Fin" flap around the forward axis, "Tail" sways around
	the vertical axis. Every part of one wing shares the same hinge so it moves as one.

	Fusions (see SculptBuilder): a sculpt marks its swappable body parts with
	`group(slot, build)` and declares where each slot attaches with `socket(...)`. A fused
	pet is one parent's sculpt with some slots taken from the other parent's sculpt, moved
	from the donor's socket to the host's socket. Slots:
	  Headgear - horns, antlers, crests and crowns on top of the head
	  Wings    - wings (socket = root of the right wing, the left one is mirrored)
	  Tail     - the tail, from where it leaves the body
	  Back     - spikes, sails, fins and gadgets on top of the back
	  Aura     - the pet's own particles and light, around the body centre
	Parts outside every group (body, head, face, legs...) always belong to the host.
]]

local SPARKLE_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"
local FIRE_TEXTURE = "rbxasset://textures/particles/fire_main.dds"
local SMOKE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds"
local STAR_TEXTURE = "rbxassetid://6490035152"

-- roundBox only bevels shapes whose smallest side is at least this big (studs).
local MIN_BEVEL_SIZE = 1

local EYE_COLOR = Color3.fromRGB(25, 25, 35)
local WHITE = Color3.new(1, 1, 1)

export type AnimSpec = {
	kind: "Wing" | "Fin" | "Tail",
	hinge: Vector3,
	side: number?,
}

export type PartOptions = {
	material: Enum.Material?,
	transparency: number?,
	reflectance: number?,
	shape: ("Block" | "Ball" | "Cylinder")?,
	tag: string?,
	anim: AnimSpec?,
	castShadow: boolean?,
}

export type EyeOptions = {
	-- Point between the two eyes, on the face surface.
	center: Vector3,
	spacing: number,
	size: Vector2?,
	color: Color3?,
	isGlowing: boolean?,
	-- Rotates the eyes with the face (e.g. a head turned or tilted); applied around `center`.
	facing: CFrame?,
	-- Eyes looking slightly outwards on wide heads.
	yawOut: number?,
}

export type SlotId = "Headgear" | "Wings" | "Tail" | "Back" | "Aura"

export type Socket = {
	-- Model-space point where the slot attaches (for Wings: the right wing's root).
	position: Vector3,
	-- Reference length grafts are scaled by: head width (Headgear), body height (Tail),
	-- body length (Wings, Back, Aura).
	size: number,
	-- Names of the parts grafts may rest on (Headgear and Back snap onto them).
	surfaces: { string }?,
}

local Sculpt = {}
Sculpt.__index = Sculpt

-- Build order of grafted slots (bodies first, so later slots can rest on earlier ones).
Sculpt.SLOTS = table.freeze({ "Back", "Wings", "Tail", "Headgear", "Aura" }) :: { SlotId }
-- Attribute holding the slot a part or attachment belongs to.
Sculpt.GROUP_ATTRIBUTE = "SculptGroup"
-- Attribute shared by the parts of one rigid piece (see Sculpt.piece).
Sculpt.PIECE_ATTRIBUTE = "SculptPiece"

export type Sculpt = typeof(setmetatable({} :: {
	model: Model,
	palette: { [string]: Color3 },
	isFloating: boolean,
	scale: number,
	sockets: { [string]: Socket },
	currentGroup: string?,
	currentPiece: number?,
	pieceCount: number,
	coatColor: Color3?,
}, Sculpt))

function Sculpt.new(model: Model, palette: { [string]: Color3 }): Sculpt
	return setmetatable({
		model = model,
		palette = palette,
		isFloating = false,
		scale = 1,
		sockets = {},
		currentGroup = nil,
		currentPiece = nil,
		pieceCount = 0,
		coatColor = nil,
	}, Sculpt)
end

local function toCFrame(placement: Vector3 | CFrame): CFrame
	return if typeof(placement) == "CFrame" then placement else CFrame.new(placement)
end

local function applyOptions(part: BasePart, options: PartOptions?)
	part.Material = if options and options.material then options.material else Enum.Material.SmoothPlastic
	part.Transparency = if options and options.transparency then options.transparency else 0
	part.Reflectance = if options and options.reflectance then options.reflectance else 0
	part.CastShadow = if options and options.castShadow ~= nil then options.castShadow else true
	if options and options.tag then
		part:SetAttribute("PetPartTag", options.tag)
	end
	local anim = options and options.anim
	if anim then
		part:SetAttribute("AnimKind", anim.kind)
		part:SetAttribute("AnimHinge", anim.hinge)
		part:SetAttribute("AnimSide", anim.side or (if anim.hinge.X < 0 then -1 else 1))
	end
end

local function finishPart(self: Sculpt, part: BasePart, name: string, size: Vector3, placement: Vector3 | CFrame, color: Color3, options: PartOptions?): BasePart
	part.Name = name
	part.Size = size
	part.CFrame = toCFrame(placement)
	part.Color = color
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	applyOptions(part, options)
	if self.currentGroup then
		part:SetAttribute(Sculpt.GROUP_ATTRIBUTE, self.currentGroup)
	end
	if self.currentPiece then
		part:SetAttribute(Sculpt.PIECE_ATTRIBUTE, self.currentPiece)
	end
	part.Parent = self.model
	return part
end

-- Basic parts ---------------------------------------------------------------------------

function Sculpt.part(self: Sculpt, name: string, size: Vector3, placement: Vector3 | CFrame, color: Color3, options: PartOptions?): BasePart
	local part = Instance.new("Part")
	if options and options.shape then
		part.Shape = Enum.PartType[options.shape]
	end
	return finishPart(self, part, name, size, placement, color, options)
end

Sculpt.box = Sculpt.part

-- Wedge: the slope rises from the front-bottom edge (-Z, -Y) to the back-top edge (+Z, +Y).
function Sculpt.wedge(self: Sculpt, name: string, size: Vector3, placement: Vector3 | CFrame, color: Color3, options: PartOptions?): BasePart
	return finishPart(self, Instance.new("WedgePart"), name, size, placement, color, options)
end

function Sculpt.cornerWedge(self: Sculpt, name: string, size: Vector3, placement: Vector3 | CFrame, color: Color3, options: PartOptions?): BasePart
	return finishPart(self, Instance.new("CornerWedgePart"), name, size, placement, color, options)
end

function Sculpt.ball(self: Sculpt, name: string, diameter: number, placement: Vector3 | CFrame, color: Color3, options: PartOptions?): BasePart
	local resolved = table.clone(options or {}) :: PartOptions
	resolved.shape = "Ball"
	return self:part(name, Vector3.one * diameter, placement, color, resolved)
end

-- Cylinder whose axis runs along the CFrame's X axis.
function Sculpt.cylinder(self: Sculpt, name: string, length: number, diameter: number, placement: Vector3 | CFrame, color: Color3, options: PartOptions?): BasePart
	local resolved = table.clone(options or {}) :: PartOptions
	resolved.shape = "Cylinder"
	return self:part(name, Vector3.new(length, diameter, diameter), placement, color, resolved)
end

--[[
	A block with stepped edges: three overlapping boxes, each inset by `bevel` on two axes.
	Reads as a softly rounded voxel shape from every angle. The first box keeps `name`
	(so a "Body" still exists for the animator); the others are named `name .. "Edge"`.
]]
function Sculpt.roundBox(self: Sculpt, name: string, size: Vector3, placement: Vector3 | CFrame, color: Color3, bevel: number?, options: PartOptions?): BasePart
	local cframe = toCFrame(placement)
	-- Only big shapes (bodies, heads) get bevelled edges; small parts stay one clean block.
	if math.min(size.X, size.Y, size.Z) < MIN_BEVEL_SIZE then
		return self:part(name, size, cframe, color, options)
	end
	local inset = (bevel or math.min(size.X, size.Y, size.Z) * 0.14) * 2
	local main = self:part(name, Vector3.new(size.X - inset, size.Y - inset, size.Z), cframe, color, options)
	self:part(`{name}Edge`, Vector3.new(size.X, size.Y - inset, size.Z - inset), cframe, color, options)
	self:part(`{name}Edge`, Vector3.new(size.X - inset, size.Y, size.Z - inset), cframe, color, options)
	return main
end

-- A box spanning from `from` to `to` (its Z axis along the segment). `width` is X (and Y)
-- or a Vector2 (X, Y). `up` orients the box's Y axis (world up by default).
function Sculpt.beam(self: Sculpt, name: string, from: Vector3, to: Vector3, width: number | Vector2, color: Color3, options: PartOptions?, up: Vector3?): BasePart
	local length = (to - from).Magnitude
	local size2 = if typeof(width) == "Vector2" then width else Vector2.new(width, width)
	local direction = (to - from).Unit
	local upVector = up or Vector3.yAxis
	if math.abs(direction:Dot(upVector)) > 0.99 then
		upVector = Vector3.zAxis
	end
	local cframe = CFrame.lookAt((from + to) / 2, to, upVector)
	return self:part(name, Vector3.new(size2.X, size2.Y, length), cframe, color, options)
end

--[[
	Segments through `points` (tails, necks, tentacles). `widths` gives the thickness at
	each point (numbers or Vector2); each segment uses the average of its two ends and
	overlaps the next a little so the chain has no gaps.
]]
function Sculpt.chain(self: Sculpt, name: string, points: { Vector3 }, widths: { number | Vector2 }, color: Color3 | { Color3 }, options: PartOptions?, up: Vector3?): { BasePart }
	local parts = {}
	for index = 1, #points - 1 do
		local from, to = points[index], points[index + 1]
		local a, b = widths[index], widths[index + 1] or widths[index]
		local width: number | Vector2
		if typeof(a) == "Vector2" or typeof(b) == "Vector2" then
			local va = if typeof(a) == "Vector2" then a else Vector2.new(a :: number, a :: number)
			local vb = if typeof(b) == "Vector2" then b else Vector2.new(b :: number, b :: number)
			width = (va + vb) / 2
		else
			width = ((a :: number) + (b :: number)) / 2
		end
		local overlap = (to - from).Unit * (if typeof(width) == "Vector2" then width.X else width) * 0.25
		local segmentColor = if typeof(color) == "table" then color[math.min(index, #color)] else color
		local isLast = index == #points - 1
		table.insert(parts, self:beam(name, from - (if index > 1 then overlap else Vector3.zero), to + (if isLast then Vector3.zero else overlap), width, segmentColor, options, up))
	end
	return parts
end

function Sculpt.mirror(_self: Sculpt, build: (side: number) -> ())
	build(-1)
	build(1)
end

-- Faces ---------------------------------------------------------------------------------

--[[
	Big glossy eyes (the shared "cute" look of every pet) with two white highlights, or a
	glowing slit when isGlowing. Eyes face -Z unless `facing` rotates them.
]]
function Sculpt.eyes(self: Sculpt, options: EyeOptions)
	local size = options.size or Vector2.new(0.46, 0.62)
	local color = options.color or EYE_COLOR
	local facing = options.facing or CFrame.identity
	local base = CFrame.new(options.center) * facing
	for _, side in { -1, 1 } do
		local eyeFrame = base * CFrame.new(side * options.spacing / 2, 0, 0) * CFrame.Angles(0, -side * (options.yawOut or 0), 0)
		if options.isGlowing then
			self:part("Eye", Vector3.new(size.X, size.Y, 0.08), eyeFrame, color, { material = Enum.Material.Neon, tag = "Eye" })
		else
			self:part("Eye", Vector3.new(size.X, size.Y, 0.08), eyeFrame, color, { tag = "Eye" })
			self:part("EyeShine", Vector3.new(size.X * 0.37, size.X * 0.37, 0.05), eyeFrame * CFrame.new(-size.X * 0.2, size.Y * 0.24, -0.04), WHITE, { tag = "Eye" })
			self:part("EyeShine", Vector3.new(size.X * 0.17, size.X * 0.17, 0.05), eyeFrame * CFrame.new(size.X * 0.2, -size.Y * 0.22, -0.04), WHITE, { tag = "Eye" })
		end
	end
end

-- Effects -------------------------------------------------------------------------------

function Sculpt.attachment(self: Sculpt, name: string, position: Vector3 | CFrame): Attachment
	local root = self.model:FindFirstChild("Root")
	assert(root, "Sculpted models need the Root part")
	local attachment = Instance.new("Attachment")
	attachment.Name = name
	attachment.CFrame = toCFrame(position)
	if self.currentGroup then
		attachment:SetAttribute(Sculpt.GROUP_ATTRIBUTE, self.currentGroup)
	end
	attachment.Parent = root
	return attachment
end

local EMITTER_PRESETS = {
	sparkle = { texture = SPARKLE_TEXTURE, lifetime = NumberRange.new(0.8, 1.4), rate = 6, speed = NumberRange.new(0.5, 1.2), size = 0.45, spread = 180, lightEmission = 1 },
	fire = { texture = FIRE_TEXTURE, lifetime = NumberRange.new(0.4, 0.8), rate = 18, speed = NumberRange.new(1, 2), size = 1.1, spread = 20, lightEmission = 1 },
	smoke = { texture = SMOKE_TEXTURE, lifetime = NumberRange.new(1, 1.8), rate = 6, speed = NumberRange.new(0.5, 1), size = 1.2, spread = 25, lightEmission = 0 },
	stars = { texture = STAR_TEXTURE, lifetime = NumberRange.new(1.2, 2.2), rate = 5, speed = NumberRange.new(0.3, 0.8), size = 0.5, spread = 180, lightEmission = 1 },
}

export type EmitOptions = {
	color: Color3 | ColorSequence | nil,
	rate: number?,
	size: number?,
	speed: NumberRange?,
	lifetime: NumberRange?,
	spread: number?,
	direction: Enum.NormalId?,
}

-- Particle emitter on an attachment at `position` (presets: sparkle, fire, smoke, stars).
function Sculpt.emit(self: Sculpt, name: string, position: Vector3 | CFrame, preset: string, options: EmitOptions?): ParticleEmitter
	local base = EMITTER_PRESETS[preset]
	assert(base, `Unknown emitter preset {preset}`)
	local attachment = self:attachment(`{name}Attachment`, position)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = name
	emitter.Texture = base.texture
	emitter.LightEmission = base.lightEmission
	local color = options and options.color
	emitter.Color = if typeof(color) == "ColorSequence" then color elseif typeof(color) == "Color3" then ColorSequence.new(color) else ColorSequence.new(WHITE)
	local size = options and options.size or base.size
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size * 0.3),
		NumberSequenceKeypoint.new(0.35, size),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new(0.1, 1)
	emitter.Lifetime = options and options.lifetime or base.lifetime
	emitter.Rate = options and options.rate or base.rate
	emitter.Speed = options and options.speed or base.speed
	local spread = options and options.spread or base.spread
	emitter.SpreadAngle = Vector2.new(spread, spread)
	emitter.EmissionDirection = options and options.direction or Enum.NormalId.Top
	emitter.Parent = attachment
	return emitter
end

function Sculpt.light(self: Sculpt, position: Vector3, color: Color3, range: number?, brightness: number?): PointLight
	local attachment = self:attachment("LightAttachment", position)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = range or 8
	light.Brightness = brightness or 1.5
	light.Shadows = false
	light.Parent = attachment
	return light
end

-- Fusion slots -------------------------------------------------------------------------

-- Everything built inside `build` (parts, particles, lights) belongs to `slot`.
function Sculpt.group(self: Sculpt, slot: SlotId, build: () -> ())
	local previous = self.currentGroup
	self.currentGroup = slot
	build()
	self.currentGroup = previous
end

--[[
	Parts built inside `build` stay together when grafted onto another pet (a crown with
	its points, one rib of a sail). Without it, grafted Headgear and Back parts are grouped
	by contact, and each group settles on its own onto the new pet.
]]
function Sculpt.piece(self: Sculpt, build: () -> ())
	local previous = self.currentPiece
	self.pieceCount += 1
	self.currentPiece = self.pieceCount
	build()
	self.currentPiece = previous
end

-- Where `slot` attaches on this pet (see Socket). Without a socket the slot never takes grafts.
function Sculpt.socket(self: Sculpt, slot: SlotId, position: Vector3, size: number, surfaces: { string }?)
	assert(table.find(Sculpt.SLOTS, slot), `Unknown sculpt slot {slot}`)
	self.sockets[slot] = { position = position, size = size, surfaces = surfaces }
end

-- Main body colour fusions recolour (defaults to the colour of the part named "Body").
function Sculpt.setCoat(self: Sculpt, color: Color3)
	self.coatColor = color
end

-- Uniform size of the finished sculpt (applied after building, so it is authored at 1).
function Sculpt.setScale(self: Sculpt, scale: number)
	self.scale = scale
end

-- Hovering creatures bob in the air instead of hopping (WorldController).
function Sculpt.setFloating(self: Sculpt, isFloating: boolean)
	self.isFloating = isFloating
end

return Sculpt
