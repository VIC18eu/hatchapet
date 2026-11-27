--[[
	VoxelSculpt: builds a voxel species (PetAppearances, Super Rare and below) as a sculpt,
	so every species goes through the same fusion system (SculptBuilder).

	The pet looks exactly like its voxel model (VoxelBuilder); its parts are only grouped
	into fusion slots and the slots get sockets:
	  - parts added by a feature go to that feature's `sculptSlot` (FeatureCatalog);
	  - the archetype's own tail (dino, lowlong) goes to Tail;
	  - everything else (body, head, face, ears, legs, marks...) always stays with the pet.
	Sockets sit on the archetype anchors, where voxel features attach (head top, body sides,
	tail base, back, body centre), so grafted parts land where the pet's own parts would.

	Wings, fins and tails get sculpt animation hinges (AnimKind / AnimHinge / AnimSide): the
	same swing WorldController gives voxel parts by name, with one hinge per wing so each
	wing moves (and is grafted) as one piece.
]]

local FeatureCatalog = require(script.Parent.FeatureCatalog)
local PetAppearances = require(script.Parent.PetAppearances)
local Sculpt = require(script.Parent.Sculpt)
local VoxelBuilder = require(script.Parent.VoxelBuilder)

-- Same data SculptBuilder gets from a code sculpt (see PetModelLibrary.SculptData).
export type SculptData = {
	sockets: { [string]: Sculpt.Socket },
	scale: number,
	isFloating: boolean,
	coatColor: Color3?,
}

local FEATURE_ATTRIBUTE = "VoxelFeature"
-- Archetype parts (not added by a feature) that are the pet's tail.
local ARCHETYPE_TAIL_PARTS = { Tail = true, TailTip = true }
-- Body plans whose head is the body itself (headgear rests on the body).
local HEADLESS_ARCHETYPES = { blob = true, floater = true }
-- Upright bodies carry the head on top, so they only take Back grafts if they have their own.
local UPRIGHT_ARCHETYPES = { biped = true }

local VoxelSculpt = {}

-- Animation of a voxel part, by name (as WorldController animates voxel pets).
local function getAnimationKind(partName: string): string?
	if partName == "Wing" or partName == "WingTip" then
		return "Wing"
	elseif partName == "Fin" then
		return "Fin"
	elseif string.sub(partName, 1, 4) == "Tail" or partName == "Feather" then
		return "Tail"
	end
	return nil
end

local function getSide(position: Vector3): number
	return if position.X < 0 then -1 else 1
end

-- Puts every part and attachment a feature made into that feature's fusion slot.
local function groupSlots(model: Model, root: BasePart): { [string]: boolean }
	local usedSlots = {}
	for _, container in { model, root } do
		for _, child in container:GetChildren() do
			if child == root or not (child:IsA("BasePart") or child:IsA("Attachment")) then
				continue
			end
			local featureName = child:GetAttribute(FEATURE_ATTRIBUTE)
			child:SetAttribute(FEATURE_ATTRIBUTE, nil)
			local slot = nil
			if type(featureName) == "string" then
				slot = FeatureCatalog.getSculptSlot(featureName)
			elseif child:IsA("BasePart") and ARCHETYPE_TAIL_PARTS[child.Name] then
				slot = "Tail"
			end
			if slot then
				child:SetAttribute(Sculpt.GROUP_ATTRIBUTE, slot)
				usedSlots[slot] = true
			end
		end
	end
	return usedSlots
end

local function addAnimationHinges(model: Model, anchors, tailHinge: Vector3)
	local halfWidth = anchors.bodySize.X / 2
	-- Each side's wing turns around one hinge, level with its main Wing part.
	local wingHinges: { [number]: Vector3 } = {}
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") and part.Name == "Wing" then
			local side = getSide(part.Position)
			wingHinges[side] = wingHinges[side] or Vector3.new(side * halfWidth, part.Position.Y, part.Position.Z)
		end
	end
	for _, part in model:GetChildren() do
		local kind = if part:IsA("BasePart") then getAnimationKind(part.Name) else nil
		if kind then
			local side = getSide(part.Position)
			local hinge
			if kind == "Tail" then
				hinge = tailHinge
			elseif kind == "Wing" then
				hinge = wingHinges[side] or Vector3.new(side * halfWidth, part.Position.Y, part.Position.Z)
			else
				hinge = Vector3.new(side * halfWidth, part.Position.Y, part.Position.Z)
			end
			part:SetAttribute("AnimKind", kind)
			part:SetAttribute("AnimHinge", hinge)
			part:SetAttribute("AnimSide", side)
		end
	end
end

local function getSockets(archetype: string, anchors, tailRoot: Vector3, usedSlots: { [string]: boolean }): { [string]: Sculpt.Socket }
	local bodyCenter, bodySize = anchors.bodyCenter, anchors.bodySize
	local headCenter, headSize = anchors.headCenter, anchors.headSize
	local sockets: { [string]: Sculpt.Socket } = {
		Headgear = {
			position = Vector3.new(0, headCenter.Y + headSize.Y / 2, headCenter.Z),
			size = headSize.X,
			surfaces = if HEADLESS_ARCHETYPES[archetype] then { "Body" } else { "Head" },
		},
		-- Root of the right wing: the upper side of the body.
		Wings = {
			position = Vector3.new(bodySize.X / 2, bodyCenter.Y + bodySize.Y * 0.25, bodyCenter.Z),
			size = bodySize.Z,
		},
		Tail = { position = tailRoot, size = bodySize.Y },
		Aura = { position = bodyCenter, size = bodySize.Z },
	}
	if not UPRIGHT_ARCHETYPES[archetype] or usedSlots.Back then
		sockets.Back = {
			position = Vector3.new(0, bodyCenter.Y + bodySize.Y / 2, bodyCenter.Z),
			size = bodySize.Z,
			surfaces = { "Body" },
		}
	end
	return sockets
end

function VoxelSculpt.has(petId: string): boolean
	return PetAppearances[petId] ~= nil
end

-- The voxel species `petId` as a sculpt at scale 1 (root at the origin), with its sockets.
function VoxelSculpt.build(petId: string): (Model, SculptData)
	local appearance = PetAppearances[petId]
	assert(appearance, `No appearance defined for pet {petId}`)
	local model, context = VoxelBuilder.build(appearance, petId, { featureAttribute = FEATURE_ATTRIBUTE })
	local anchors = context:getAnchors()
	local root = model.PrimaryPart :: BasePart

	-- Where the tail leaves the body (tail features may hang further back, e.g. on a whale's stock).
	local tailRoot = Vector3.new(0, anchors.tailBase.Y, anchors.bodyCenter.Z + anchors.bodySize.Z / 2)
	local usedSlots = groupSlots(model, root)
	addAnimationHinges(model, anchors, tailRoot)

	return model, {
		sockets = getSockets(appearance.archetype, anchors, tailRoot, usedSlots),
		scale = 1,
		isFloating = appearance.archetype == "floater",
		coatColor = nil,
	}
end

return table.freeze(VoxelSculpt)
