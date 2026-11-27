--[[
	SculptBuilder: builds every species and every fusion (old fusions of two voxel pets
	aside, see PetFactory).

	Every species is a sculpt: Epic and above are hand-sculpted (Sculpts/), Super Rare and
	below are their voxel model with fusion slots and sockets (VoxelSculpt).

	A fusion is the host parent's sculpt with some of its slots (see Sculpt: Headgear,
	Wings, Tail, Back, Aura) replaced by the same slot of other species, and optionally a
	new coat colour. Grafting a slot:
	  1. removes the host's own parts of that slot (if any);
	  2. copies the donor's parts, moved from the donor's socket to the host's socket and
	     scaled by the ratio of the two sockets' sizes;
	  3. fits them so nothing floats:
	       Headgear / Back - every piece settles down (or up) onto the host's surface
	                          parts named by the socket, and is dropped if none is below it;
	       Wings / Tail     - rigid; lifted off the ground if they would touch it, and
	                          dropped if they do not touch the host's body;
	       Aura             - particles and light, no contact needed.
	The host's palette (coat) is recoloured before grafting, so grafted parts keep the
	donor's own colours and both parents stay recognisable.

	Donor parts come from one cached, unscaled model per species (templates), so fusions
	cost a clone, not a full rebuild. `getInfo` exposes each species' slots, sockets and
	coat colour to FusionGenetics.

	Sculpts come from the species models saved in the place (PetModelLibrary, editable in
	Studio); species without one use their code sculpt (Sculpts/ or VoxelSculpt).
]]

local PetAppearances = require(script.Parent.PetAppearances)
local PetModelLibrary = require(script.Parent.PetModelLibrary)
local Sculpt = require(script.Parent.Sculpt)
local SculptGeometry = require(script.Parent.SculptGeometry)
local Sculpts = require(script.Parent.Sculpts)
local VoxelSculpt = require(script.Parent.VoxelSculpt)

type Box = SculptGeometry.Box
type SculptData = PetModelLibrary.SculptData

export type SculptLook = {
	host: string,
	-- Slot -> species id whose parts replace the host's in that slot.
	grafts: { [string]: string },
	-- New colour for the host's coat (its body colour and the shades around it).
	coat: Color3?,
}

export type SculptInfo = {
	sockets: { [string]: Sculpt.Socket },
	-- Slots this species has parts in (what it can pass on).
	slots: { [string]: boolean },
	coat: Color3,
	scale: number,
	isFloating: boolean,
}

type Template = {
	model: Model,
	info: SculptInfo,
}

local GROUP_ATTRIBUTE = Sculpt.GROUP_ATTRIBUTE
local PIECE_ATTRIBUTE = Sculpt.PIECE_ATTRIBUTE
-- Donor species of a grafted part (debugging and tests).
local GRAFT_ATTRIBUTE = "SculptGraft"

-- Grafts are scaled to the host, but never so much that they stop looking like the donor's.
local MIN_GRAFT_SCALE = 0.75
local MAX_GRAFT_SCALE = 1.3
-- How deep settled pieces sink into the surface they rest on.
local SETTLE_SINK = 0.12
-- Parts intersecting by more than this move as one piece when settling.
local PIECE_MARGIN = 0.03
-- Rigid grafts must intersect the host by at least this much to count as attached.
local ATTACH_MARGIN = 0.02
local SETTLE_GRID = 5
-- A piece with no named surface under it (a nose horn past the head, spikes past the back)
-- may rest on another body part instead, if that is at most this share of the socket size away.
local FALLBACK_SETTLE_FRACTION = 0.5
-- Rows of pieces wider or longer than the surface they land on (spikes along a back, a
-- nose horn past a short head) are squeezed so every piece's centre is this far inside it.
local SQUEEZE_INSET = 0.15
local SETTLE_RAY_HEIGHT = 200
local GROUND_CLEARANCE = 0.15
local LIFT_STEP = math.rad(5)
local MAX_LIFT = math.rad(70)
-- Rigid grafts that end up short of the body slide towards it, at most this share of the socket size.
local SNAP_STEP = 0.05
local MAX_SNAP_FRACTION = 0.4
local MAX_LIGHTS = 2
local DEFAULT_SURFACES: { [string]: { string } } = {
	Headgear = { "Head" },
	Back = { "Body" },
}
local SETTLED_SLOTS = { Headgear = true, Back = true }
-- Coat recolouring leaves the face alone.
local FACE_PARTS = {
	Eye = true, EyeShine = true, Cheek = true, Mouth = true, Nose = true, Nostril = true,
	Tongue = true, Lash = true, Tooth = true, Fang = true,
}
-- Colours this close in hue to the body colour are shades of the coat.
local COAT_HUE_RANGE = 0.08
local COAT_MIN_SATURATION = 0.12
-- Below this saturation the body is "grey" and shades are matched by colour distance.
local GREY_COAT_SATURATION = 0.15
local GREY_COAT_DISTANCE = 0.22
local COAT_PART_NAMES = { "Body", "Mantle" }

local SculptBuilder = {}

local templates: { [string]: Template } = {}
-- "host/slot/donor" -> whether that graft fits whole (see canGraft).
local graftFits: { [string]: boolean } = {}

-- Models ------------------------------------------------------------------------------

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

-- Builds the code sculpt of `petId` at its authored size (before Sculpt.setScale).
local function buildCodeRaw(petId: string): (Model, SculptData)
	if not Sculpts[petId] then
		return VoxelSculpt.build(petId)
	end
	local model = Instance.new("Model")
	createRoot(model)
	local appearance = PetAppearances[petId]
	local sculpt = Sculpt.new(model, if appearance then appearance.palette else {})
	Sculpts[petId](sculpt)
	return model, {
		sockets = sculpt.sockets,
		scale = sculpt.scale,
		isFloating = sculpt.isFloating,
		coatColor = sculpt.coatColor,
	}
end

-- The sculpt of `petId` at scale 1: its saved model when the place has one, else its code sculpt.
local function buildRaw(petId: string): (Model, SculptData)
	local model, data = PetModelLibrary.loadSculpt(petId)
	if model and data then
		return model, data
	end
	return buildCodeRaw(petId)
end

local function finishModel(model: Model, scale: number, isFloating: boolean)
	if math.abs(scale - 1) > 0.001 then
		model:ScaleTo(scale)
	end
	model:SetAttribute("Floats", isFloating)
	model:SetAttribute("Sculpted", true)
end

local function getGroupedParts(model: Model, slot: string): { BasePart }
	local parts = {}
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute(GROUP_ATTRIBUTE) == slot then
			table.insert(parts, child)
		end
	end
	return parts
end

local function getGroupedAttachments(model: Model, slot: string): { Attachment }
	local attachments = {}
	local root = model.PrimaryPart
	if root then
		for _, child in root:GetChildren() do
			if child:IsA("Attachment") and child:GetAttribute(GROUP_ATTRIBUTE) == slot then
				table.insert(attachments, child)
			end
		end
	end
	return attachments
end

local function findCoatPart(model: Model): BasePart?
	for _, name in COAT_PART_NAMES do
		for _, child in model:GetChildren() do
			if child:IsA("BasePart") and child.Name == name and child:GetAttribute(GROUP_ATTRIBUTE) == nil then
				return child
			end
		end
	end
	local largest, largestVolume = nil, 0
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child ~= model.PrimaryPart then
			local volume = child.Size.X * child.Size.Y * child.Size.Z
			if volume > largestVolume then
				largest, largestVolume = child, volume
			end
		end
	end
	return largest
end

local function getTemplate(petId: string): Template?
	local cached = templates[petId]
	if cached then
		return cached
	end
	if not SculptBuilder.hasSculpt(petId) then
		return nil
	end
	if PetModelLibrary.getKind(petId) == "Voxel" then
		-- Saved before voxel species became sculpts: fusions use the code look until it is upgraded.
		warn(`[SculptBuilder] The Pet Gallery model of {petId} is an old voxel model; run PetGalleryExporter.upgradeVoxels() so fusions use it`)
	end
	local model, data = buildRaw(petId)
	local slots = {}
	for _, descendant in model:GetDescendants() do
		local slot = descendant:GetAttribute(GROUP_ATTRIBUTE)
		if type(slot) == "string" then
			if data.sockets[slot] then
				slots[slot] = true
			else
				-- Saved models may lose a socket in Studio: that slot just stops being swappable.
				warn(`[SculptBuilder] {petId} has {slot} parts but no Socket{slot}; they are not passed on in fusions`)
			end
		end
	end
	local coatPart = findCoatPart(model)
	local template = {
		model = model,
		info = table.freeze({
			sockets = table.freeze(table.clone(data.sockets)),
			slots = table.freeze(slots),
			coat = data.coatColor or (if coatPart then coatPart.Color else Color3.new(1, 1, 1)),
			scale = data.scale,
			isFloating = data.isFloating,
		}),
	}
	templates[petId] = template
	return template
end

-- Coat ----------------------------------------------------------------------------------

local function hueDistance(first: number, second: number): number
	local distance = math.abs(first - second) % 1
	return math.min(distance, 1 - distance)
end

local function colorDistance(first: Color3, second: Color3): number
	local red, green, blue = first.R - second.R, first.G - second.G, first.B - second.B
	return math.sqrt(red * red + green * green + blue * blue)
end

local function isCoatShade(color: Color3, coat: Color3): boolean
	local coatHue, coatSaturation = coat:ToHSV()
	local hue, saturation = color:ToHSV()
	if coatSaturation < GREY_COAT_SATURATION then
		return saturation < GREY_COAT_SATURATION * 2 and colorDistance(color, coat) <= GREY_COAT_DISTANCE
	end
	return saturation >= COAT_MIN_SATURATION and hueDistance(hue, coatHue) <= COAT_HUE_RANGE
end

--[[
	Moves every shade of the host's coat to the new coat colour, keeping how much lighter,
	darker or paler each shade is than the body (so fur, belly and mane stay distinct).
]]
local function recolorCoat(model: Model, hostCoat: Color3, newCoat: Color3)
	local hostHue, hostSaturation, hostValue = hostCoat:ToHSV()
	local newHue, newSaturation, newValue = newCoat:ToHSV()
	local isGreyHost = hostSaturation < GREY_COAT_SATURATION
	for _, child in model:GetChildren() do
		if child:IsA("BasePart")
			and child ~= model.PrimaryPart
			and child.Material ~= Enum.Material.Neon
			and child.Transparency < 0.5
			and not FACE_PARTS[child.Name]
			and child:GetAttribute("PetPartTag") ~= "Eye"
			and isCoatShade(child.Color, hostCoat)
		then
			local hue, saturation, value = child.Color:ToHSV()
			local shiftedHue = if isGreyHost then newHue else (newHue + (hue - hostHue)) % 1
			child.Color = Color3.fromHSV(
				shiftedHue,
				math.clamp(newSaturation + (saturation - hostSaturation), 0, 1),
				math.clamp(newValue + (value - hostValue), 0.06, 1)
			)
		end
	end
end

-- Moving grafts -------------------------------------------------------------------------

local function transformGraft(parts: { BasePart }, attachments: { Attachment }, mapCFrame: (CFrame) -> CFrame)
	for _, part in parts do
		part.CFrame = mapCFrame(part.CFrame)
		local hinge = part:GetAttribute("AnimHinge")
		if typeof(hinge) == "Vector3" then
			part:SetAttribute("AnimHinge", mapCFrame(CFrame.new(hinge)).Position)
		end
	end
	for _, attachment in attachments do
		attachment.CFrame = mapCFrame(attachment.CFrame)
	end
end

-- Moves a socket-relative graft: `from` (donor socket) goes to `to` (host socket), offsets scale by `scale`.
local function relocate(from: Vector3, to: Vector3, scale: number): (CFrame) -> CFrame
	return function(cframe: CFrame): CFrame
		return cframe.Rotation + (to + (cframe.Position - from) * scale)
	end
end

local function rotateAround(pivot: Vector3, rotation: CFrame): (CFrame) -> CFrame
	local frame = CFrame.new(pivot)
	return function(cframe: CFrame): CFrame
		return frame * rotation * frame:Inverse() * cframe
	end
end

local function getBoxes(parts: { BasePart }): { Box }
	local boxes = table.create(#parts)
	for index, part in parts do
		boxes[index] = SculptGeometry.fromPart(part)
	end
	return boxes
end

local function getLowestY(parts: { BasePart }): number
	if #parts == 0 then
		return math.huge
	end
	local low = SculptGeometry.bounds(getBoxes(parts))
	return low.Y
end

local function destroyAll(instances: { Instance })
	for _, instance in instances do
		instance:Destroy()
	end
end

local function getWingSide(part: BasePart): number
	local side = part:GetAttribute("AnimSide")
	if type(side) == "number" then
		return if side < 0 then -1 else 1
	end
	local hinge = part:GetAttribute("AnimHinge")
	local x = if typeof(hinge) == "Vector3" then hinge.X else part.Position.X
	return if x < 0 then -1 else 1
end

local function getHostBodyBoxes(model: Model): { Box }
	local boxes = {}
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child ~= model.PrimaryPart and child.Transparency < 1 and child:GetAttribute(GRAFT_ATTRIBUTE) == nil then
			table.insert(boxes, SculptGeometry.fromPart(child))
		end
	end
	return boxes
end

-- Tilts a rigid graft around `pivot` (step by step) until it clears the ground.
local function liftOffGround(parts: { BasePart }, attachments: { Attachment }, pivot: Vector3, axisRotation: (number) -> CFrame)
	local lifted = 0
	while getLowestY(parts) < GROUND_CLEARANCE and lifted < MAX_LIFT do
		transformGraft(parts, attachments, rotateAround(pivot, axisRotation(LIFT_STEP)))
		lifted += LIFT_STEP
	end
end

-- Slides a rigid graft from `from` towards `target` until `isAttached` holds (or it went too far).
local function snapTowards(
	parts: { BasePart },
	attachments: { Attachment },
	from: Vector3,
	target: Vector3,
	maxDistance: number,
	isAttached: () -> boolean
): boolean
	local direction = target - from
	if direction.Magnitude < 1e-3 then
		return isAttached()
	end
	local step = direction.Unit * SNAP_STEP
	local moved = 0
	while not isAttached() and moved < maxDistance do
		transformGraft(parts, attachments, function(cframe)
			return cframe + step
		end)
		moved += SNAP_STEP
	end
	return isAttached()
end

local function getBoxesCenter(boxes: { Box }): Vector3
	local low, high = SculptGeometry.bounds(boxes)
	return (low + high) / 2
end

-- Settling (Headgear, Back) -------------------------------------------------------------------

local function getPieces(parts: { BasePart }): { { BasePart } }
	local byId: { [number]: { BasePart } } = {}
	local pieces, loose = {}, {}
	for _, part in parts do
		local pieceId = part:GetAttribute(PIECE_ATTRIBUTE)
		if type(pieceId) == "number" then
			if not byId[pieceId] then
				byId[pieceId] = {}
				table.insert(pieces, byId[pieceId])
			end
			table.insert(byId[pieceId], part)
		else
			table.insert(loose, part)
		end
	end
	for _, indices in SculptGeometry.components(getBoxes(loose), PIECE_MARGIN) do
		local piece = {}
		for _, index in indices do
			table.insert(piece, loose[index])
		end
		table.insert(pieces, piece)
	end
	return pieces
end

local function matchesSurface(name: string, surfaces: { string }): boolean
	for _, surface in surfaces do
		if name == surface or name == surface .. "Edge" then
			return true
		end
	end
	return false
end

--[[
	How far a piece must move up (positive) or down (negative) to rest on `surfaces`: the
	piece "falls" until its first column touches. Nil when nothing is under the piece.
]]
local function getSettleOffset(pieceBoxes: { Box }, surfaces: { Box }): number?
	local low, high = SculptGeometry.bounds(pieceBoxes)
	local inset = Vector3.new(math.min(0.04, (high.X - low.X) / 4), 0, math.min(0.04, (high.Z - low.Z) / 4))
	local from, to = low + inset, high - inset
	local smallestGap: number? = nil
	for row = 0, SETTLE_GRID - 1 do
		for column = 0, SETTLE_GRID - 1 do
			local x = from.X + (to.X - from.X) * row / (SETTLE_GRID - 1)
			local z = from.Z + (to.Z - from.Z) * column / (SETTLE_GRID - 1)
			-- Bottom of the piece in this column: cast up into the piece from below it.
			local rayStart = Vector3.new(x, low.Y - 1, z)
			local bottomDistance = math.huge
			for _, box in pieceBoxes do
				local distance = SculptGeometry.raycast(box, rayStart, Vector3.yAxis)
				if distance and distance < bottomDistance then
					bottomDistance = distance
				end
			end
			if bottomDistance < math.huge then
				local surfaceY = SculptGeometry.surfaceBelow(surfaces, x, z, SETTLE_RAY_HEIGHT)
				if surfaceY then
					local gap = rayStart.Y + bottomDistance - surfaceY
					smallestGap = if smallestGap then math.min(smallestGap, gap) else gap
				end
			end
		end
	end
	return if smallestGap then -smallestGap - SETTLE_SINK else nil
end

-- Host parts a settled piece may rest on when none of the socket's surfaces is under it:
-- solid, still (not animated, not in a slot) and not part of the face.
local function isFallbackSurface(model: Model, part: BasePart): boolean
	return part ~= model.PrimaryPart
		and part.Transparency < 0.5
		and part:GetAttribute(GRAFT_ATTRIBUTE) == nil
		and part:GetAttribute(GROUP_ATTRIBUTE) == nil
		and part:GetAttribute("AnimKind") == nil
		and not FACE_PARTS[part.Name]
end

-- A graft split into pieces, with what the settling steps need to know about them.
type PieceBounds = { low: Vector3, high: Vector3 }
type PieceLayout = {
	pieces: { { BasePart } },
	boxes: { { Box } },
	bounds: { PieceBounds },
	order: { number }, -- piece indices, lowest piece first
	supports: { [number]: number }, -- rider piece -> the piece it sits on
}

--[[
	The host parts a settling slot may rest on: the socket's own surfaces (by name), and
	fallback surfaces that only catch pieces with none of those under them.
]]
local function collectSurfaces(model: Model, surfaceNames: { string }): ({ Box }, { Box })
	local surfaces: { Box } = {}
	local fallbackSurfaces: { Box } = {}
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child:GetAttribute(GRAFT_ATTRIBUTE) == nil then
			if matchesSurface(child.Name, surfaceNames) then
				table.insert(surfaces, SculptGeometry.fromPart(child))
			elseif isFallbackSurface(model, child) then
				table.insert(fallbackSurfaces, SculptGeometry.fromPart(child))
			end
		end
	end
	return surfaces, fallbackSurfaces
end

--[[
	A piece that sat on top of another piece of the graft (crown points on the band)
	rides on it and moves with it; the others settle on the host's surfaces alone, so
	pieces standing side by side (sail ribs, antlers) never stack on each other.
]]
local function findSupports(order: { number }, boxes: { { Box } }, bounds: { PieceBounds }): { [number]: number }
	local supports: { [number]: number } = {}
	for position, index in order do
		local pieceBounds = bounds[index]
		local supportTop = -math.huge
		for earlier = 1, position - 1 do
			local other = order[earlier]
			local otherBounds = bounds[other]
			local otherMiddle = (otherBounds.low.Y + otherBounds.high.Y) / 2
			if pieceBounds.low.Y >= otherMiddle
				and otherBounds.high.Y > supportTop
				and SculptGeometry.touchesAny(boxes[index], boxes[other], -PIECE_MARGIN)
			then
				supports[index], supportTop = other, otherBounds.high.Y
			end
		end
	end
	return supports
end

local function describePieces(pieces: { { BasePart } }): PieceLayout
	local boxes, bounds = {}, {}
	for index, piece in pieces do
		boxes[index] = getBoxes(piece)
		local low, high = SculptGeometry.bounds(boxes[index])
		bounds[index] = { low = low, high = high }
	end
	-- Lowest pieces first, so a piece riding on another one knows where that one went.
	local order = {}
	for index in pieces do
		table.insert(order, index)
	end
	table.sort(order, function(first, second)
		return bounds[first].low.Y < bounds[second].low.Y
	end)
	return {
		pieces = pieces,
		boxes = boxes,
		bounds = bounds,
		order = order,
		supports = findSupports(order, boxes, bounds),
	}
end

-- Each attachment (a particle emitter, a light) follows the piece nearest to it.
local function assignAttachmentsToPieces(attachments: { Attachment }, bounds: { PieceBounds }): { [Attachment]: number }
	local pieceOf = {}
	for _, attachment in attachments do
		local position, nearest, nearestDistance = attachment.Position, nil, math.huge
		for index, pieceBounds in bounds do
			local closest = position:Max(pieceBounds.low):Min(pieceBounds.high)
			local distance = (closest - position).Magnitude
			if distance < nearestDistance then
				nearest, nearestDistance = index, distance
			end
		end
		pieceOf[attachment] = nearest
	end
	return pieceOf
end

--[[
	Along one axis: how far each free-standing piece moves so that, together, they fit
	over the surfaces (drawn closer together when they spread wider than those).
]]
local function getAxisSqueeze(
	layout: PieceLayout,
	surfaceLow: Vector3,
	surfaceHigh: Vector3,
	getAxis: (Vector3) -> number
): { [number]: number }
	local centers, lowest, highest = {}, math.huge, -math.huge
	for index, bounds in layout.bounds do
		if not layout.supports[index] then
			local center = getAxis((bounds.low + bounds.high) / 2)
			centers[index] = center
			lowest, highest = math.min(lowest, center), math.max(highest, center)
		end
	end
	local from, to = getAxis(surfaceLow) + SQUEEZE_INSET, getAxis(surfaceHigh) - SQUEEZE_INSET
	local moves = {}
	local alreadyFits = lowest >= from and highest <= to
	if alreadyFits or to <= from then
		return moves
	end
	local factor = if highest - lowest > 1e-3 then math.min(1, (to - from) / (highest - lowest)) else 1
	local middle = (lowest + highest) / 2
	local halfSpan = (highest - lowest) / 2 * factor
	local newMiddle = if from + halfSpan < to - halfSpan
		then math.clamp(middle, from + halfSpan, to - halfSpan)
		else (from + to) / 2
	for index, center in centers do
		moves[index] = newMiddle + (center - middle) * factor - center
	end
	return moves
end

-- Sideways (X and Z) shift of every piece; riders follow the piece they sit on.
local function getSqueezeShifts(layout: PieceLayout, surfaces: { Box }): { [number]: Vector3 }
	local shifts: { [number]: Vector3 } = {}
	for index in layout.pieces do
		shifts[index] = Vector3.zero
	end
	if #surfaces == 0 then
		return shifts
	end
	local surfaceLow, surfaceHigh = SculptGeometry.bounds(surfaces)
	local movesX = getAxisSqueeze(layout, surfaceLow, surfaceHigh, function(vector)
		return vector.X
	end)
	local movesZ = getAxisSqueeze(layout, surfaceLow, surfaceHigh, function(vector)
		return vector.Z
	end)
	for _, index in layout.order do
		local support = layout.supports[index]
		shifts[index] = if support then shifts[support] else Vector3.new(movesX[index] or 0, 0, movesZ[index] or 0)
	end
	return shifts
end

local function shiftBoxes(boxes: { Box }, shift: Vector3): { Box }
	if shift.Magnitude == 0 then
		return boxes
	end
	local shifted = table.create(#boxes)
	for index, box in boxes do
		shifted[index] = { cframe = box.cframe + shift, half = box.half, kind = box.kind }
	end
	return shifted
end

--[[
	Drops every piece onto what is under it (riders move with their support) and
	destroys pieces with nothing to rest on. Adds the vertical moves to `shifts` and
	returns which pieces were placed.
]]
local function placePieces(
	layout: PieceLayout,
	shifts: { [number]: Vector3 },
	getRestingOffset: ({ Box }) -> number?
): { [number]: boolean }
	local placed: { [number]: boolean } = {}
	for _, index in layout.order do
		local support = layout.supports[index]
		local shift = shifts[index]
		local offset
		if support then
			offset = if placed[support] then shifts[support].Y else nil
		else
			offset = getRestingOffset(shiftBoxes(layout.boxes[index], shift))
		end
		if offset then
			shift = Vector3.new(shift.X, offset, shift.Z)
			shifts[index] = shift
			placed[index] = true
			transformGraft(layout.pieces[index], {}, function(cframe)
				return cframe + shift
			end)
		else
			destroyAll(layout.pieces[index])
		end
	end
	return placed
end

-- Attachments move with their piece, or go away with it.
local function moveAttachments(pieceOf: { [Attachment]: number }, placed: { [number]: boolean }, shifts: { [number]: Vector3 })
	for attachment, index in pieceOf do
		if placed[index] then
			attachment.Position += shifts[index]
		else
			attachment:Destroy()
		end
	end
end

--[[
	Headgear and Back grafts: squeeze the pieces over the socket's surfaces, then let each
	one fall until it rests on them (or, for short drops, on other still host parts).
]]
local function settlePieces(model: Model, parts: { BasePart }, attachments: { Attachment }, socket: Sculpt.Socket, slot: string)
	local surfaces, fallbackSurfaces = collectSurfaces(model, socket.surfaces or DEFAULT_SURFACES[slot])
	local maxFallbackOffset = socket.size * FALLBACK_SETTLE_FRACTION
	local function getRestingOffset(boxes: { Box }): number?
		local offset = getSettleOffset(boxes, surfaces)
		if offset then
			return offset
		end
		local fallback = getSettleOffset(boxes, fallbackSurfaces)
		return if fallback and math.abs(fallback) <= maxFallbackOffset then fallback else nil
	end

	local layout = describePieces(getPieces(parts))
	local pieceOfAttachment = assignAttachmentsToPieces(attachments, layout.bounds)
	local shifts = getSqueezeShifts(layout, surfaces)
	local placed = placePieces(layout, shifts, getRestingOffset)
	moveAttachments(pieceOfAttachment, placed, shifts)
end

-- Grafting ----------------------------------------------------------------------------------

local function removeSlot(model: Model, slot: string)
	destroyAll(getGroupedParts(model, slot))
	destroyAll(getGroupedAttachments(model, slot))
end

local function cloneSlot(template: Model, slot: string, model: Model, donorId: string): ({ BasePart }, { Attachment })
	local parts, attachments = {}, {}
	for _, part in getGroupedParts(template, slot) do
		local copy = part:Clone()
		copy:SetAttribute(GRAFT_ATTRIBUTE, donorId)
		copy.Parent = model
		table.insert(parts, copy)
	end
	local root = model.PrimaryPart :: BasePart
	for _, attachment in getGroupedAttachments(template, slot) do
		local copy = attachment:Clone()
		copy:SetAttribute(GRAFT_ATTRIBUTE, donorId)
		copy.Parent = root
		table.insert(attachments, copy)
	end
	return parts, attachments
end

local function scaleParts(parts: { BasePart }, scale: number)
	for _, part in parts do
		part.Size *= scale
	end
end

local function graftWings(model: Model, parts: { BasePart }, attachments: { Attachment }, from: Sculpt.Socket, to: Sculpt.Socket, scale: number)
	local bodyBoxes = getHostBodyBoxes(model)
	local bodyCenter = getBoxesCenter(bodyBoxes)
	local sides: { [number]: { BasePart } } = { [-1] = {}, [1] = {} }
	for _, part in parts do
		table.insert(sides[getWingSide(part)], part)
	end
	local isAttached = true
	for side, sideParts in sides do
		if #sideParts == 0 then
			continue
		end
		local donorRoot = Vector3.new(side * math.abs(from.position.X), from.position.Y, from.position.Z)
		local hostRoot = Vector3.new(side * math.abs(to.position.X), to.position.Y, to.position.Z)
		transformGraft(sideParts, {}, relocate(donorRoot, hostRoot, scale))
		liftOffGround(sideParts, {}, hostRoot, function(angle)
			return CFrame.Angles(0, 0, side * angle)
		end)
		-- Every wing (one per hinge) must start inside the body.
		local byHinge: { [string]: { BasePart } } = {}
		for _, part in sideParts do
			local hinge = part:GetAttribute("AnimHinge")
			local key = if typeof(hinge) == "Vector3" then string.format("%.2f,%.2f", math.abs(hinge.X), hinge.Y) else "none"
			byHinge[key] = byHinge[key] or {}
			table.insert(byHinge[key], part)
		end
		local function everyWingTouches(): boolean
			for _, wingParts in byHinge do
				if not SculptGeometry.touchesAny(getBoxes(wingParts), bodyBoxes, ATTACH_MARGIN) then
					return false
				end
			end
			return true
		end
		-- Short of the body: slide the wings in towards its middle line.
		local inward = Vector3.new(bodyCenter.X, hostRoot.Y, hostRoot.Z)
		if not snapTowards(sideParts, {}, hostRoot, inward, to.size * MAX_SNAP_FRACTION, everyWingTouches) then
			isAttached = false
		end
	end
	-- Wings come in pairs: if either side cannot attach, neither is kept.
	if not isAttached then
		destroyAll(parts)
	end
	destroyAll(attachments)
end

local function graftTail(model: Model, parts: { BasePart }, attachments: { Attachment }, from: Sculpt.Socket, to: Sculpt.Socket, scale: number)
	local bodyBoxes = getHostBodyBoxes(model)
	transformGraft(parts, attachments, relocate(from.position, to.position, scale))
	liftOffGround(parts, attachments, to.position, function(angle)
		return CFrame.Angles(-angle, 0, 0)
	end)
	local function touchesBody(): boolean
		return SculptGeometry.touchesAny(getBoxes(parts), bodyBoxes, ATTACH_MARGIN)
	end
	-- Short of the body: slide the tail in towards the body's centre.
	if not snapTowards(parts, attachments, to.position, getBoxesCenter(bodyBoxes), to.size * MAX_SNAP_FRACTION, touchesBody) then
		destroyAll(parts)
		destroyAll(attachments)
	end
end

-- Grafts one slot; true when every grafted part found a place (none had to be dropped).
local function graftSlot(model: Model, hostSockets: { [string]: Sculpt.Socket }, slot: string, donorId: string): boolean
	local hostSocket = hostSockets[slot]
	local template = getTemplate(donorId)
	if not hostSocket or not template or not template.info.slots[slot] then
		return false
	end
	local donorSocket = template.info.sockets[slot]
	local scale = math.clamp(hostSocket.size / donorSocket.size, MIN_GRAFT_SCALE, MAX_GRAFT_SCALE)

	removeSlot(model, slot)
	local parts, attachments = cloneSlot(template.model, slot, model, donorId)
	scaleParts(parts, scale)

	if slot == "Wings" then
		graftWings(model, parts, attachments, donorSocket, hostSocket, scale)
	elseif slot == "Tail" then
		graftTail(model, parts, attachments, donorSocket, hostSocket, scale)
	else
		transformGraft(parts, attachments, relocate(donorSocket.position, hostSocket.position, scale))
		if SETTLED_SLOTS[slot] then
			settlePieces(model, parts, attachments, hostSocket, slot)
		end
	end
	for _, part in parts do
		if part.Parent ~= model then
			return false
		end
	end
	return true
end

-- Keeps the host's lights first; extra grafted lights only add cost.
local function limitLights(model: Model)
	local root = model.PrimaryPart
	if not root then
		return
	end
	local own, grafted = {}, {}
	for _, attachment in root:GetChildren() do
		if attachment:IsA("Attachment") and attachment:FindFirstChildWhichIsA("PointLight") then
			table.insert(if attachment:GetAttribute(GRAFT_ATTRIBUTE) then grafted else own, attachment)
		end
	end
	local lights = table.move(grafted, 1, #grafted, #own + 1, own)
	for index = MAX_LIGHTS + 1, #lights do
		local light = lights[index]:FindFirstChildWhichIsA("PointLight")
		if light then
			light:Destroy()
		end
	end
end

-- Public API ------------------------------------------------------------------------------

function SculptBuilder.hasSculpt(petId: string): boolean
	return Sculpts[petId] ~= nil or VoxelSculpt.has(petId) or PetModelLibrary.getKind(petId) == "Sculpt"
end

--[[
	The code sculpt of `petId` at scale 1, root at the origin, with its sockets and scale.
	Used by the gallery exporter to write the species models into the place.
]]
function SculptBuilder.buildCodeSculpt(petId: string): (Model?, SculptData?)
	if not Sculpts[petId] and not VoxelSculpt.has(petId) then
		return nil, nil
	end
	return buildCodeRaw(petId)
end

-- Slots, sockets and coat colour of a species (nil for unknown ids).
function SculptBuilder.getInfo(petId: string): SculptInfo?
	local template = getTemplate(petId)
	return if template then template.info else nil
end

--[[
	Whether `donorId`'s `slot` parts fit on `host` whole: the host has that socket and no
	grafted piece has to be dropped (a horn with nothing under it, wings too far from the
	body). Deterministic and cached, so FusionGenetics only picks grafts that show fully.
]]
function SculptBuilder.canGraft(host: string, slot: string, donorId: string): boolean
	local key = `{host}/{slot}/{donorId}`
	local cached = graftFits[key]
	if cached ~= nil then
		return cached
	end
	local hostInfo, donorInfo = SculptBuilder.getInfo(host), SculptBuilder.getInfo(donorId)
	local fits = false
	if hostInfo and donorInfo and hostInfo.sockets[slot] and donorInfo.slots[slot] then
		if host == donorId then
			fits = true
		else
			local model, data = buildRaw(host)
			fits = graftSlot(model, data.sockets, slot, donorId)
			model:Destroy()
		end
	end
	graftFits[key] = fits
	return fits
end

function SculptBuilder.buildSpecies(petId: string): Model?
	if not SculptBuilder.hasSculpt(petId) then
		return nil
	end
	local model, data = buildRaw(petId)
	finishModel(model, data.scale, data.isFloating)
	return model
end

function SculptBuilder.buildFusion(look: SculptLook): Model?
	local hostInfo = SculptBuilder.getInfo(look.host)
	if not hostInfo then
		return nil
	end
	local model, data = buildRaw(look.host)
	if look.coat then
		recolorCoat(model, hostInfo.coat, look.coat)
	end
	for _, slot in Sculpt.SLOTS do
		local donorId = look.grafts[slot]
		if donorId and donorId ~= look.host then
			graftSlot(model, data.sockets, slot, donorId)
		end
	end
	limitLights(model)
	finishModel(model, data.scale, data.isFloating)
	return model
end

return table.freeze(SculptBuilder)
