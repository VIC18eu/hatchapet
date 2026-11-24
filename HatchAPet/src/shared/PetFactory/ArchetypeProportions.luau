--[[
	Default proportions of every archetype plus the safe range of each value.

	PetArchetypes uses the defaults when a pet does not override them; fusions use the
	ranges so blended or inherited proportions always produce a well-formed body
	(features attach to anchors computed from these sizes, so nothing can float).

	legHeight means leg length for walkers and hover height for floaters; blobs ignore it.
]]

export type Proportions = {
	bodySize: Vector3,
	headSize: Vector3,
	legHeight: number,
}

export type Limits = {
	bodyMin: Vector3,
	bodyMax: Vector3,
	headMin: Vector3,
	headMax: Vector3,
	legMin: number,
	legMax: number,
}

local DEFAULTS: { [string]: Proportions } = {
	quadruped = { bodySize = Vector3.new(3, 2.2, 4), headSize = Vector3.new(2.4, 2.2, 2.2), legHeight = 1.2 },
	biped = { bodySize = Vector3.new(2.6, 2.6, 2.4), headSize = Vector3.new(2.2, 2, 2), legHeight = 0.8 },
	dino = { bodySize = Vector3.new(2.4, 2.4, 3.6), headSize = Vector3.new(2.2, 1.9, 2.8), legHeight = 1.6 },
	blob = { bodySize = Vector3.new(3.4, 2.8, 3.4), headSize = Vector3.new(3.4, 1.7, 3.4), legHeight = 0 },
	floater = { bodySize = Vector3.new(3.6, 3, 5.4), headSize = Vector3.new(3.6, 3, 2.4), legHeight = 1.6 },
	lowlong = { bodySize = Vector3.new(2.4, 1.4, 4.6), headSize = Vector3.new(2.2, 1.3, 2.4), legHeight = 0.6 },
}

local LIMITS: { [string]: Limits } = {
	quadruped = {
		bodyMin = Vector3.new(2.2, 1.4, 2.6),
		bodyMax = Vector3.new(4, 3.4, 5),
		headMin = Vector3.new(1.6, 1.5, 1.6),
		headMax = Vector3.new(3, 2.8, 2.8),
		legMin = 0,
		legMax = 1.8,
	},
	biped = {
		bodyMin = Vector3.new(2.2, 2.2, 2.2),
		bodyMax = Vector3.new(3.2, 3.4, 2.8),
		headMin = Vector3.new(1.8, 1.6, 1.6),
		headMax = Vector3.new(2.8, 2.4, 2.8),
		legMin = 0.5,
		legMax = 1.2,
	},
	dino = {
		bodyMin = Vector3.new(2, 2, 3),
		bodyMax = Vector3.new(3, 3, 4.4),
		headMin = Vector3.new(1.8, 1.5, 2.2),
		headMax = Vector3.new(2.8, 2.4, 3.4),
		legMin = 1.2,
		legMax = 2,
	},
	blob = {
		bodyMin = Vector3.new(2.6, 2.2, 2.6),
		bodyMax = Vector3.new(3.8, 3.2, 3.8),
		headMin = Vector3.new(2.6, 1.3, 2.6),
		headMax = Vector3.new(3.8, 1.9, 3.8),
		legMin = 0,
		legMax = 0,
	},
	floater = {
		bodyMin = Vector3.new(3, 2.8, 3.2),
		bodyMax = Vector3.new(4, 3.8, 6.2),
		headMin = Vector3.new(3, 2.8, 2.4),
		headMax = Vector3.new(4, 3.8, 2.4),
		legMin = 1.4,
		legMax = 2.4,
	},
	lowlong = {
		bodyMin = Vector3.new(1.8, 1, 3.4),
		bodyMax = Vector3.new(2.8, 1.6, 5),
		headMin = Vector3.new(1.6, 1.2, 1.4),
		headMax = Vector3.new(2.4, 1.5, 2.6),
		legMin = 0,
		legMax = 0.8,
	},
}

local ArchetypeProportions = {}

function ArchetypeProportions.isKnown(archetype: string): boolean
	return DEFAULTS[archetype] ~= nil
end

function ArchetypeProportions.getDefaults(archetype: string): Proportions
	local defaults = DEFAULTS[archetype]
	assert(defaults, `Unknown archetype {archetype}`)
	return defaults
end

function ArchetypeProportions.getLimits(archetype: string): Limits
	local limits = LIMITS[archetype]
	assert(limits, `Unknown archetype {archetype}`)
	return limits
end

-- Fills the values a pet left out with the archetype defaults.
function ArchetypeProportions.resolve(archetype: string, overrides: { bodySize: Vector3?, headSize: Vector3?, legHeight: number? }?): Proportions
	local defaults = ArchetypeProportions.getDefaults(archetype)
	return {
		bodySize = if overrides and overrides.bodySize then overrides.bodySize else defaults.bodySize,
		headSize = if overrides and overrides.headSize then overrides.headSize else defaults.headSize,
		legHeight = if overrides and overrides.legHeight then overrides.legHeight else defaults.legHeight,
	}
end

--[[
	Height of the bottom of the head above the ground. Mirrors the head placement in
	PetArchetypes (keep them in sync); used to skip features that hang below the head
	(manes, jaws, trunks...) on bodies whose head is too close to the floor.
]]
function ArchetypeProportions.getHeadBottom(archetype: string, proportions: Proportions): number
	local body, head, legHeight = proportions.bodySize, proportions.headSize, proportions.legHeight
	if archetype == "quadruped" then
		return legHeight + body.Y - 0.7
	elseif archetype == "biped" then
		return legHeight + body.Y - 0.2
	elseif archetype == "dino" then
		return legHeight + body.Y - 0.6
	elseif archetype == "blob" then
		return body.Y * 0.4
	elseif archetype == "floater" then
		return legHeight
	elseif archetype == "lowlong" then
		return legHeight + body.Y / 2 + 0.15 - head.Y / 2
	end
	return 0
end

-- Keeps every value inside the archetype's safe range.
function ArchetypeProportions.clamp(archetype: string, proportions: Proportions): Proportions
	local limits = ArchetypeProportions.getLimits(archetype)
	return {
		bodySize = proportions.bodySize:Max(limits.bodyMin):Min(limits.bodyMax),
		headSize = proportions.headSize:Max(limits.headMin):Min(limits.headMax),
		legHeight = math.clamp(proportions.legHeight, limits.legMin, limits.legMax),
	}
end

return table.freeze(ArchetypeProportions)
