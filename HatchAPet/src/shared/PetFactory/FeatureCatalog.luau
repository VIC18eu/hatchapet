--[[
	Where every PetFeature lives on the body, used to combine two pets' features into
	one coherent fusion.

	- Each feature belongs to one slot. A slot holds at most `maxFeatures` features, so a
	  fusion never gets two tails, two beaks or two sets of ears on top of each other.
	- `archetypes` limits a feature to body plans where it attaches properly (e.g. tentacles
	  hang under a floater but would sink into the ground under a blob).
	- `requires` names a feature that must also be present (the banana is held by arms).
	- `needsFeet` features decorate feet; bodies without legs skip them.
	- `hangBelowHead` is how far (studs) a feature reaches below the head; it is skipped
	  when the head is too close to the floor, so nothing sinks into the ground.
	- SLOT_ORDER is the build order: features that move anchors (whaleTail moves the tail
	  anchor) or recolour parts (jelly) run before the features that depend on them.
]]

export type FeatureInfo = {
	slot: string,
	archetypes: { string }?,
	requires: string?,
	needsFeet: boolean?,
	hangBelowHead: number?,
}

local NOT_BIPED = { "quadruped", "dino", "blob", "floater", "lowlong" }
local HEADED_WALKERS = { "quadruped", "biped", "dino" }

local SLOTS: { { id: string, maxFeatures: number } } = {
	{ id = "bodyMaterial", maxFeatures = 1 },
	{ id = "tailStock", maxFeatures = 1 },
	{ id = "eyes", maxFeatures = 1 },
	{ id = "eyeStyle", maxFeatures = 1 },
	{ id = "ears", maxFeatures = 1 },
	{ id = "nose", maxFeatures = 1 },
	{ id = "mouth", maxFeatures = 1 },
	{ id = "tusks", maxFeatures = 1 },
	{ id = "faceMark", maxFeatures = 1 },
	{ id = "cheeks", maxFeatures = 1 },
	{ id = "headTop", maxFeatures = 1 },
	{ id = "headBack", maxFeatures = 1 },
	{ id = "headSides", maxFeatures = 1 },
	{ id = "neck", maxFeatures = 1 },
	{ id = "belly", maxFeatures = 1 },
	{ id = "back", maxFeatures = 1 },
	{ id = "marks", maxFeatures = 2 },
	{ id = "sides", maxFeatures = 1 },
	{ id = "held", maxFeatures = 1 },
	{ id = "underside", maxFeatures = 1 },
	{ id = "tail", maxFeatures = 1 },
	{ id = "feet", maxFeatures = 1 },
	{ id = "breath", maxFeatures = 1 },
	{ id = "trail", maxFeatures = 1 },
}

local FEATURES: { [string]: FeatureInfo } = {
	-- Body material / shape changers
	jelly = { slot = "bodyMaterial" },
	whaleTail = { slot = "tailStock" },

	-- Eyes
	frogEyes = { slot = "eyes", archetypes = { "blob" } },
	glowEyes = { slot = "eyeStyle" },

	-- Head
	earsLong = { slot = "ears" },
	earsRound = { slot = "ears" },
	earsPointy = { slot = "ears" },
	tufts = { slot = "ears" },

	snoutPig = { slot = "nose" },
	muzzle = { slot = "nose" },
	snoutLong = { slot = "nose" },
	beak = { slot = "nose" },
	trunk = { slot = "nose", archetypes = HEADED_WALKERS, hangBelowHead = 1.1 },

	teeth = { slot = "mouth" },
	jaw = { slot = "mouth", hangBelowHead = 0.4 },
	tusks = { slot = "tusks", hangBelowHead = 0.5 },

	mask = { slot = "faceMark" },
	eyePatches = { slot = "faceMark" },
	eyeRings = { slot = "faceMark" },
	cheeks = { slot = "cheeks" },

	comb = { slot = "headTop" },
	antennae = { slot = "headTop" },
	hornSingle = { slot = "headTop" },
	hornsBack = { slot = "headTop" },
	crown = { slot = "headTop" },
	halo = { slot = "headTop" },
	hatOrange = { slot = "headTop" },
	witchHat = { slot = "headTop" },

	mane = { slot = "headBack", hangBelowHead = 0.6 },
	maneRainbow = { slot = "headBack" },
	toast = { slot = "headBack", hangBelowHead = 0.45 },
	hornsTrike = { slot = "headBack" },

	gills = { slot = "headSides" },
	scarf = { slot = "neck", hangBelowHead = 0.9 },
	bellCollar = { slot = "neck", hangBelowHead = 0.6 },

	-- Body
	belly = { slot = "belly" },
	shell = { slot = "back", archetypes = NOT_BIPED },
	snailShell = { slot = "back", archetypes = { "quadruped", "blob", "lowlong" } },
	mushroomCap = { slot = "back", archetypes = { "blob" } },
	spikes = { slot = "back", archetypes = NOT_BIPED },
	glowSpikes = { slot = "back", archetypes = NOT_BIPED },
	sail = { slot = "back", archetypes = NOT_BIPED },
	glowSail = { slot = "back", archetypes = NOT_BIPED },
	rockets = { slot = "back", archetypes = NOT_BIPED },
	dorsalFin = { slot = "back" },

	glowSpots = { slot = "marks" },
	stars = { slot = "marks" },
	neonStripes = { slot = "marks" },

	wingsSmall = { slot = "sides" },
	wingsBig = { slot = "sides" },
	arms = { slot = "sides" },
	sideFins = { slot = "sides" },
	banana = { slot = "held", requires = "arms" },

	tentacles = { slot = "underside", archetypes = { "floater" } },

	-- Tails
	tailPuff = { slot = "tail" },
	tailLong = { slot = "tail" },
	tailBushy = { slot = "tail" },
	tailCurly = { slot = "tail" },
	tailFin = { slot = "tail" },
	tailFeathers = { slot = "tail" },
	tailRainbow = { slot = "tail" },
	nineTails = { slot = "tail" },

	-- Feet
	hooves = { slot = "feet", needsFeet = true },
	talons = { slot = "feet", needsFeet = true },
	sneakers = { slot = "feet", needsFeet = true },

	-- Effects
	fireBreath = { slot = "breath" },
	fireTrail = { slot = "trail" },
}

local slotIndexById: { [string]: number } = {}
local slotLimitById: { [string]: number } = {}
for index, slot in SLOTS do
	slotIndexById[slot.id] = index
	slotLimitById[slot.id] = slot.maxFeatures
end
for featureName, info in FEATURES do
	assert(slotIndexById[info.slot], `Feature {featureName} uses unknown slot {info.slot}`)
end

local FeatureCatalog = {
	SLOTS = SLOTS,
}

function FeatureCatalog.get(featureName: string): FeatureInfo?
	return FEATURES[featureName]
end

function FeatureCatalog.getSlotLimit(slotId: string): number
	return slotLimitById[slotId] or 1
end

function FeatureCatalog.getSlotIndex(slotId: string): number
	return slotIndexById[slotId] or #SLOTS + 1
end

-- Whether the feature attaches properly to this body (archetype, legs, head height).
function FeatureCatalog.isCompatible(featureName: string, archetype: string, hasFeet: boolean, headBottom: number?): boolean
	local info = FEATURES[featureName]
	if not info then
		return false
	end
	if info.hangBelowHead and headBottom and headBottom - info.hangBelowHead < 0 then
		return false
	end
	if info.archetypes and not table.find(info.archetypes, archetype) then
		return false
	end
	if info.needsFeet and not hasFeet then
		return false
	end
	return true
end

-- Sorts feature names into build order (stable for features sharing a slot).
function FeatureCatalog.sortForBuild(featureNames: { string }): { string }
	local indexed = {}
	for position, featureName in featureNames do
		local info = FEATURES[featureName]
		local slotIndex = if info then FeatureCatalog.getSlotIndex(info.slot) else #SLOTS + 1
		table.insert(indexed, { name = featureName, slotIndex = slotIndex, position = position })
	end
	table.sort(indexed, function(first, second)
		if first.slotIndex ~= second.slotIndex then
			return first.slotIndex < second.slotIndex
		end
		return first.position < second.position
	end)
	local sorted = {}
	for _, entry in indexed do
		table.insert(sorted, entry.name)
	end
	return sorted
end

return table.freeze(FeatureCatalog)
