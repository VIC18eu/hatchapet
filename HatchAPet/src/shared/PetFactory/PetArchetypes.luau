--[[
	Body plans for voxel pets. Each archetype builds the base body and records
	anchors (head, body, tail, feet) that features attach to.

	`proportions` lets a pet tweak sizes without a new archetype:
	  bodySize, headSize: Vector3
	  legHeight: number (0 = no legs)
	Defaults (and the safe ranges fusions use) live in ArchetypeProportions.
]]

local ArchetypeProportions = require(script.Parent.ArchetypeProportions)

export type Proportions = {
	bodySize: Vector3?,
	headSize: Vector3?,
	legHeight: number?,
}

local LEG_THICKNESS = 0.8

local PetArchetypes = {}

local function addLegs(context, legHeight: number, footPositions: { Vector3 }, legSize: Vector3)
	local feet = {}
	for index, footPosition in footPositions do
		local legCenter = footPosition + Vector3.new(0, legHeight / 2, 0)
		context:addBlock(`Leg{index}`, legSize, legCenter, context:legColor(), { tag = "Leg" })
		table.insert(feet, footPosition)
	end
	return feet
end

function PetArchetypes.quadruped(context, proportions: Proportions)
	local resolved = ArchetypeProportions.resolve("quadruped", proportions)
	local bodySize = resolved.bodySize
	local headSize = resolved.headSize
	local legHeight = resolved.legHeight

	local bodyCenter = Vector3.new(0, legHeight + bodySize.Y / 2, 0)
	local headCenter = Vector3.new(
		0,
		bodyCenter.Y + bodySize.Y / 2 + headSize.Y / 2 - 0.7,
		-bodySize.Z / 2 - headSize.Z / 2 + 0.7
	)

	context:addBlock("Body", bodySize, bodyCenter, context.palette.primary, { tag = "Body" })
	context:addBlock("Head", headSize, headCenter, context:headColor(), { tag = "Head" })

	local legX = bodySize.X / 2 - LEG_THICKNESS / 2 - 0.05
	local legZ = bodySize.Z / 2 - LEG_THICKNESS / 2 - 0.1
	local feet = {}
	if legHeight > 0 then
		feet = addLegs(context, legHeight, {
			Vector3.new(-legX, 0, -legZ),
			Vector3.new(legX, 0, -legZ),
			Vector3.new(-legX, 0, legZ),
			Vector3.new(legX, 0, legZ),
		}, Vector3.new(LEG_THICKNESS, legHeight, LEG_THICKNESS))
	end

	context.anchors = {
		bodyCenter = bodyCenter,
		bodySize = bodySize,
		headCenter = headCenter,
		headSize = headSize,
		tailBase = Vector3.new(0, bodyCenter.Y + bodySize.Y * 0.2, bodySize.Z / 2),
		feet = feet,
		footSize = Vector3.new(LEG_THICKNESS, 0, LEG_THICKNESS),
	}
end

-- Upright creatures: birds, penguins, gorillas, standing sharks.
function PetArchetypes.biped(context, proportions: Proportions)
	local resolved = ArchetypeProportions.resolve("biped", proportions)
	local bodySize = resolved.bodySize
	local headSize = resolved.headSize
	local legHeight = resolved.legHeight

	local bodyCenter = Vector3.new(0, legHeight + bodySize.Y / 2, 0)
	local headCenter = Vector3.new(0, bodyCenter.Y + bodySize.Y / 2 + headSize.Y / 2 - 0.2, -0.2)

	context:addBlock("Body", bodySize, bodyCenter, context.palette.primary, { tag = "Body" })
	context:addBlock("Head", headSize, headCenter, context:headColor(), { tag = "Head" })

	local legX = bodySize.X * 0.25
	local legSize = Vector3.new(0.7, legHeight, 0.7)
	local feet = {}
	if legHeight > 0 then
		feet = addLegs(context, legHeight, { Vector3.new(-legX, 0, 0), Vector3.new(legX, 0, 0) }, legSize)
	end

	context.anchors = {
		bodyCenter = bodyCenter,
		bodySize = bodySize,
		headCenter = headCenter,
		headSize = headSize,
		tailBase = Vector3.new(0, bodyCenter.Y - bodySize.Y * 0.2, bodySize.Z / 2),
		feet = feet,
		footSize = Vector3.new(legSize.X, 0, legSize.Z),
	}
end

-- Big-headed theropods: T-Rex, raptors, spinosaurus.
function PetArchetypes.dino(context, proportions: Proportions)
	local resolved = ArchetypeProportions.resolve("dino", proportions)
	local bodySize = resolved.bodySize
	local headSize = resolved.headSize
	local legHeight = resolved.legHeight

	local bodyCenter = Vector3.new(0, legHeight + bodySize.Y / 2 - 0.2, 0.2)
	local headCenter = Vector3.new(
		0,
		bodyCenter.Y + bodySize.Y / 2 + headSize.Y / 2 - 0.4,
		bodyCenter.Z - bodySize.Z / 2 - headSize.Z / 2 + 1.2
	)

	context:addBlock("Body", bodySize, bodyCenter, context.palette.primary, { tag = "Body" })
	context:addBlock("Head", headSize, headCenter, context:headColor(), { tag = "Head" })

	local legX = bodySize.X / 2 - 0.35
	local legSize = Vector3.new(1, legHeight, 1.2)
	local feet = addLegs(context, legHeight, {
		Vector3.new(-legX, 0, bodyCenter.Z + 0.4),
		Vector3.new(legX, 0, bodyCenter.Z + 0.4),
	}, legSize)

	local armZ = bodyCenter.Z - bodySize.Z / 2 + 0.5
	for side = -1, 1, 2 do
		context:addBlock(
			"Arm",
			Vector3.new(0.4, 0.4, 0.9),
			Vector3.new(side * (bodySize.X / 2 + 0.15), bodyCenter.Y - 0.2, armZ - 0.3),
			context.palette.primary
		)
	end

	local tailStartZ = bodyCenter.Z + bodySize.Z / 2
	context:addBlock("Tail", Vector3.new(1.6, 1.4, 2.6), Vector3.new(0, bodyCenter.Y, tailStartZ + 1.2), context.palette.primary)
	context:addBlock("TailTip", Vector3.new(0.9, 0.8, 2), Vector3.new(0, bodyCenter.Y - 0.2, tailStartZ + 3.4), context.palette.primary)

	context.anchors = {
		bodyCenter = bodyCenter,
		bodySize = bodySize,
		headCenter = headCenter,
		headSize = headSize,
		tailBase = Vector3.new(0, bodyCenter.Y, tailStartZ + 4.4),
		feet = feet,
		footSize = Vector3.new(legSize.X, 0, legSize.Z),
	}
end

-- Round creatures with no separate head: frogs, slimes, mushrooms, hamsters.
function PetArchetypes.blob(context, proportions: Proportions)
	local resolved = ArchetypeProportions.resolve("blob", proportions)
	local bodySize = resolved.bodySize
	local bodyCenter = Vector3.new(0, bodySize.Y / 2, 0)

	context:addBlock("Body", bodySize, bodyCenter, context.palette.primary, { tag = "Body" })

	-- The face sits on the upper front of the body.
	local faceSize = Vector3.new(bodySize.X, bodySize.Y * 0.6, bodySize.Z)
	context.anchors = {
		bodyCenter = bodyCenter,
		bodySize = bodySize,
		headCenter = Vector3.new(0, bodyCenter.Y + bodySize.Y * 0.2, 0),
		headSize = faceSize,
		tailBase = Vector3.new(0, bodyCenter.Y, bodySize.Z / 2),
		feet = {},
		footSize = Vector3.zero,
	}
end

-- Hovering creatures: whales, krakens.
function PetArchetypes.floater(context, proportions: Proportions)
	local resolved = ArchetypeProportions.resolve("floater", proportions)
	local bodySize = resolved.bodySize
	local hoverHeight = resolved.legHeight
	local bodyCenter = Vector3.new(0, hoverHeight + bodySize.Y / 2, 0)

	context:addBlock("Body", bodySize, bodyCenter, context.palette.primary, { tag = "Body" })

	local faceDepth = math.min(bodySize.Z, 2.4)
	context.anchors = {
		bodyCenter = bodyCenter,
		bodySize = bodySize,
		-- The face spans the whole body height so head-top features sit on the body.
		headCenter = Vector3.new(0, bodyCenter.Y, -bodySize.Z / 2 + faceDepth / 2),
		headSize = Vector3.new(bodySize.X, bodySize.Y, faceDepth),
		tailBase = Vector3.new(0, bodyCenter.Y, bodySize.Z / 2),
		feet = {},
		footSize = Vector3.zero,
	}
end

-- Low, long bodies: crocodiles, axolotls, snails.
function PetArchetypes.lowlong(context, proportions: Proportions)
	local resolved = ArchetypeProportions.resolve("lowlong", proportions)
	local bodySize = resolved.bodySize
	local headSize = resolved.headSize
	local legHeight = resolved.legHeight

	local bodyCenter = Vector3.new(0, legHeight + bodySize.Y / 2, 0)
	local headCenter = Vector3.new(0, bodyCenter.Y + 0.15, -bodySize.Z / 2 - headSize.Z / 2 + 0.3)

	context:addBlock("Body", bodySize, bodyCenter, context.palette.primary, { tag = "Body" })
	context:addBlock("Head", headSize, headCenter, context:headColor(), { tag = "Head" })

	local feet = {}
	if legHeight > 0 then
		local legX = bodySize.X / 2 + 0.2
		local legZ = bodySize.Z / 2 - 0.7
		feet = addLegs(context, legHeight, {
			Vector3.new(-legX, 0, -legZ),
			Vector3.new(legX, 0, -legZ),
			Vector3.new(-legX, 0, legZ),
			Vector3.new(legX, 0, legZ),
		}, Vector3.new(0.6, legHeight, 0.6))
	end

	local tailStartZ = bodySize.Z / 2
	context:addBlock("Tail", Vector3.new(1.2, 0.9, 2.6), Vector3.new(0, bodyCenter.Y - 0.1, tailStartZ + 1.1), context.palette.primary)

	context.anchors = {
		bodyCenter = bodyCenter,
		bodySize = bodySize,
		headCenter = headCenter,
		headSize = headSize,
		tailBase = Vector3.new(0, bodyCenter.Y, tailStartZ + 2.4),
		feet = feet,
		footSize = Vector3.new(0.6, 0, 0.6),
	}
end

return table.freeze(PetArchetypes)
