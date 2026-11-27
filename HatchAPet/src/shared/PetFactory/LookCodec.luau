--[[
	Converts a pet appearance (archetype, proportions, palette, features) to and from a
	"look": the same data using only numbers, strings and arrays, so it can be saved in
	DataStores and sent over remotes. Fusions store their look this way.

	Decoding is defensive: saved data is never trusted to be well-formed, so unknown
	archetypes, bad numbers or unknown features fall back to safe values instead of
	breaking the model.

	Two kinds of look:
	  sculpt - { kind = "sculpt", host, grafts = { [slot] = petId }, coat? } (every fusion,
	           built by SculptBuilder)
	  voxel  - archetype + proportions + palette + features (old fusions of two voxel pets,
	           made before every species became a sculpt; built by VoxelBuilder)
]]

local ArchetypeProportions = require(script.Parent.ArchetypeProportions)
local FeatureCatalog = require(script.Parent.FeatureCatalog)
local Sculpt = require(script.Parent.Sculpt)
local SculptBuilder = require(script.Parent.SculptBuilder)

export type Look = {
	archetype: string,
	bodySize: { number },
	headSize: { number },
	legHeight: number,
	palette: { [string]: string },
	features: { string },
}

export type Appearance = {
	archetype: string,
	proportions: { bodySize: Vector3, headSize: Vector3, legHeight: number },
	palette: { [string]: Color3 },
	features: { string },
}

local FALLBACK_ARCHETYPE = "quadruped"
local FALLBACK_COLOR = Color3.fromRGB(200, 200, 210)
local PALETTE_KEYS = { "primary", "secondary", "accent", "eye", "head", "legs", "ears" }
local REQUIRED_PALETTE_KEYS = { "primary", "secondary", "accent" }
local MAX_FEATURES = 16

export type SculptLook = {
	host: string,
	grafts: { [string]: string },
	coat: Color3?,
}

local SCULPT_KIND = "sculpt"

local LookCodec = {}

local function encodeVector(vector: Vector3): { number }
	local function round(value: number): number
		return math.floor(value * 1000 + 0.5) / 1000
	end
	return { round(vector.X), round(vector.Y), round(vector.Z) }
end

local function isFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

local function decodeVector(value: any, fallback: Vector3): Vector3
	if type(value) ~= "table" or not isFiniteNumber(value[1]) or not isFiniteNumber(value[2]) or not isFiniteNumber(value[3]) then
		return fallback
	end
	return Vector3.new(value[1], value[2], value[3])
end

local function decodeColor(value: any): Color3?
	if type(value) ~= "string" or not string.match(value, "^%x%x%x%x%x%x$") then
		return nil
	end
	return Color3.fromHex(value)
end

-- Species appearance (PetAppearances entry) -> look.
function LookCodec.encode(appearance: { [string]: any }): Look
	local proportions = ArchetypeProportions.resolve(appearance.archetype, appearance.proportions)
	local palette = {}
	for _, key in PALETTE_KEYS do
		local color = appearance.palette[key]
		if color then
			palette[key] = color:ToHex()
		end
	end
	return {
		archetype = appearance.archetype,
		bodySize = encodeVector(proportions.bodySize),
		headSize = encodeVector(proportions.headSize),
		legHeight = math.floor(proportions.legHeight * 1000 + 0.5) / 1000,
		palette = palette,
		features = table.clone(appearance.features),
	}
end

-- Look -> appearance ready for PetFactory (always valid, clamped to the archetype's limits).
function LookCodec.decode(look: any): Appearance
	local archetype = if type(look) == "table" and type(look.archetype) == "string" and ArchetypeProportions.isKnown(look.archetype)
		then look.archetype
		else FALLBACK_ARCHETYPE
	local defaults = ArchetypeProportions.getDefaults(archetype)
	local source = if type(look) == "table" then look else {}

	local proportions = ArchetypeProportions.clamp(archetype, {
		bodySize = decodeVector(source.bodySize, defaults.bodySize),
		headSize = decodeVector(source.headSize, defaults.headSize),
		legHeight = if isFiniteNumber(source.legHeight) then source.legHeight else defaults.legHeight,
	})

	local palette = {}
	local sourcePalette = if type(source.palette) == "table" then source.palette else {}
	for _, key in PALETTE_KEYS do
		palette[key] = decodeColor(sourcePalette[key])
	end
	for _, key in REQUIRED_PALETTE_KEYS do
		palette[key] = palette[key] or palette.primary or FALLBACK_COLOR
	end

	local features = {}
	if type(source.features) == "table" then
		for _, featureName in source.features do
			if type(featureName) == "string" and FeatureCatalog.get(featureName) and not table.find(features, featureName) then
				table.insert(features, featureName)
			end
			if #features >= MAX_FEATURES then
				break
			end
		end
	end

	return {
		archetype = archetype,
		proportions = proportions,
		palette = palette,
		features = FeatureCatalog.sortForBuild(features),
	}
end

-- Sculpt looks ---------------------------------------------------------------------------

function LookCodec.encodeSculpt(look: SculptLook): { [string]: any }
	local grafts = {}
	for slot, petId in look.grafts do
		grafts[slot] = petId
	end
	return {
		kind = SCULPT_KIND,
		host = look.host,
		grafts = grafts,
		coat = if look.coat then look.coat:ToHex() else nil,
	}
end

function LookCodec.isSculpt(look: any): boolean
	return type(look) == "table" and look.kind == SCULPT_KIND
end

-- Saved sculpt look -> SculptLook, or nil when it is not a (usable) sculpt look.
function LookCodec.decodeSculpt(look: any): SculptLook?
	if not LookCodec.isSculpt(look) or type(look.host) ~= "string" or not SculptBuilder.hasSculpt(look.host) then
		return nil
	end
	local grafts = {}
	if type(look.grafts) == "table" then
		for _, slot in Sculpt.SLOTS do
			local petId = look.grafts[slot]
			if type(petId) == "string" and SculptBuilder.hasSculpt(petId) then
				grafts[slot] = petId
			end
		end
	end
	return {
		host = look.host,
		grafts = grafts,
		coat = decodeColor(look.coat),
	}
end

return table.freeze(LookCodec)
