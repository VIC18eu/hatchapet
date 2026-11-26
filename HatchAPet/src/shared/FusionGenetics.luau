--[[
	Pure fusion maths, shared by the server (authoritative) and the client (preview).

	The result of fusing two pets is deterministic: it is seeded by the two pet uids, so
	the Fusion panel can show the exact pet (look, name, tier, income) before the player
	pays, and the server computes the very same pet. Only mutations (a modifier neither
	parent had) are rolled when the fusion is collected.

	Categories: two pets of the same category make a pet of that category with its ability
	(Config/Traits) one level higher than the best parent's. Two different categories
	make a Hybrid that keeps the parents' abilities (at most MAX_PER_PET) without levelling.

	Looks:
	  - Sculpted parents (Epic and above, or fusions of them): the result is one parent's
	    hand-made sculpt (the host) with body slots taken from the other parent's sculpt
	    (horns/crowns, wings, tail, back, aura; see PetFactory/SculptBuilder) and
	    sometimes the other parent's coat colour. The host is the dominant parent's.
	    A voxel parent (Super Rare) paired with a sculpted one passes on its colour.
	  - Two voxel parents: combined slot by slot (see PetFactory/FeatureCatalog): the
	    body plan comes from one parent, colours and features from both, and every
	    feature is checked against the body it lands on.
	Either way fused pets never have floating or doubled parts, and fusions of fusions
	work the same way, forever: a fusion stores its own look, not its ancestry.
]]

local Shared = script.Parent
local Config = Shared.Config
local Categories = require(Config.Categories)
local FusionConfig = require(Config.Fusion)
local Modifiers = require(Config.Modifiers)
local Rarities = require(Config.Rarities)
local Pets = require(Config.Pets)
local Traits = require(Config.Traits)
local PetMath = require(Shared.PetMath)
local PetInfo = require(Shared.PetInfo)
local ArchetypeProportions = require(Shared.PetFactory.ArchetypeProportions)
local FeatureCatalog = require(Shared.PetFactory.FeatureCatalog)
local LookCodec = require(Shared.PetFactory.LookCodec)
local PetAppearances = require(Shared.PetFactory.PetAppearances)
local Sculpt = require(Shared.PetFactory.Sculpt)
local SculptBuilder = require(Shared.PetFactory.SculptBuilder)

export type FusionResult = {
	tier: number,
	weight: number,
	modifiers: { [string]: boolean },
	fusion: PetMath.FusionData,
}

export type MutationChance = { modifierId: string, chance: number }

-- A sculpted look: the host species and the species shown in each slot (its own or grafted).
type SculptGenes = {
	host: string,
	slots: { [string]: string },
	coat: Color3?,
}

type ParentGenes = {
	pet: PetMath.PetRecord,
	name: string,
	-- Exactly one of these is set: voxel pets have an appearance, sculpted ones sculpt genes.
	appearance: LookCodec.Appearance?,
	sculpt: SculptGenes?,
	-- Main body colour (what a fusion inherits as a coat).
	coatColor: Color3,
	rawIncome: number,
	weightKg: number,
	tier: number,
	lineage: { string },
}

type FeatureCandidate = { name: string, origin: number }

local DOMINANT, RECESSIVE = 1, 2
-- The parent that earns more is a bit more likely to pass on its body plan.
local DOMINANCE_RICHER_CHANCE = 0.6
local SAME_ARCHETYPE_BLEND = { 0.25, 0.75 }
local SIZE_VARIATION = { 0.95, 1.07 }
-- A lone parent's feature is inherited with this chance (both parents always contribute).
local SINGLE_FEATURE_KEEP_CHANCE = 0.85
local RECESSIVE_FIRST_CHANCE = 0.45
local MAX_FEATURES = 12
local RECESSIVE_HEAD_COLOR_CHANCE = 0.35
local RECESSIVE_ACCENT_CHANCE = 0.6
local MIN_COLOR_DISTANCE = 0.18
local HEADED_ARCHETYPES = { quadruped = true, biped = true, dino = true, lowlong = true }
-- Sculpted fusions: chance that the other parent's part takes an empty slot of the host,
-- or replaces one the host already shows.
local GRAFT_EMPTY_SLOT_CHANCE = 0.65
local GRAFT_SWAP_CHANCE = 0.5
-- An inherited graft is passed on again with this chance (else the host's own slot returns).
local KEEP_GRAFT_CHANCE = 0.9
-- Chance of taking the other parent's coat colour (when it differs enough).
local COAT_CHANCE = 0.35
local MIN_COAT_DISTANCE = 0.2
local VOWELS = "aeiouy"

local FusionGenetics = {}

-- Helpers ---------------------------------------------------------------------------

local function hashString(text: string): number
	-- 32-bit FNV-1a, split into 16-bit halves so every product stays exact in a double.
	local hash = 2166136261
	local prime = 16777619
	for index = 1, #text do
		hash = bit32.bxor(hash, string.byte(text, index))
		local low = hash % 65536
		local high = (hash - low) / 65536
		hash = (low * prime + ((high * prime) % 65536) * 65536) % 4294967296
	end
	return hash
end

local function clampValue(value: number): number
	if value ~= value then
		return 0
	end
	return math.clamp(value, 0, FusionConfig.MAX_VALUE)
end

-- Rounds big prices to 3 significant digits so they read nicely ($1.23T, not $1.2347T).
local function roundSignificant(value: number): number
	if value < 1000 then
		return math.floor(value)
	end
	local step = 10 ^ (math.floor(math.log10(value)) - 2)
	return math.floor(value / step + 0.5) * step
end

local function colorDistance(first: Color3, second: Color3): number
	local red, green, blue = first.R - second.R, first.G - second.G, first.B - second.B
	return math.sqrt(red * red + green * green + blue * blue)
end

local function pickDistinctColor(reference: Color3, candidates: { Color3? }): Color3
	local fallback = nil
	for _, candidate in candidates do
		if candidate then
			fallback = fallback or candidate
			if colorDistance(candidate, reference) >= MIN_COLOR_DISTANCE then
				return candidate
			end
		end
	end
	return fallback or reference
end

local function hasFeet(appearance: LookCodec.Appearance): boolean
	local archetype = appearance.archetype
	if archetype == "blob" or archetype == "floater" then
		return false
	end
	-- Dinos always grow legs; other walkers have none at leg height 0.
	return archetype == "dino" or appearance.proportions.legHeight > 0
end

-- Parents -------------------------------------------------------------------------------

local function getSpeciesAppearance(petId: string): LookCodec.Appearance
	local appearance = PetAppearances[petId]
	assert(appearance, `No appearance defined for pet {petId}`)
	return LookCodec.decode(LookCodec.encode(appearance))
end

-- Slot -> species shown there, for a sculpted host with `grafts` (invalid grafts ignored).
local function describeSculpt(host: string, grafts: { [string]: string }, coat: Color3?): SculptGenes
	local hostInfo = SculptBuilder.getInfo(host) :: SculptBuilder.SculptInfo
	local slots = {}
	for slot in hostInfo.slots do
		slots[slot] = host
	end
	for slot, donorId in grafts do
		if SculptBuilder.canGraft(host, slot, donorId) then
			slots[slot] = donorId
		end
	end
	return { host = host, slots = slots, coat = coat }
end

-- Voxel appearance or sculpt genes of a pet, plus its main body colour.
local function describeLook(pet: PetMath.PetRecord): (LookCodec.Appearance?, SculptGenes?, Color3)
	if PetInfo.isFusion(pet) then
		local look = (pet.fusion :: PetMath.FusionData).look
		local sculptLook = LookCodec.decodeSculpt(look)
		if sculptLook then
			local hostInfo = SculptBuilder.getInfo(sculptLook.host) :: SculptBuilder.SculptInfo
			return nil, describeSculpt(sculptLook.host, sculptLook.grafts, sculptLook.coat), sculptLook.coat or hostInfo.coat
		end
		local appearance = LookCodec.decode(look)
		return appearance, nil, appearance.palette.primary
	end
	local info = SculptBuilder.getInfo(pet.petId)
	if info then
		return nil, describeSculpt(pet.petId, {}, nil), info.coat
	end
	local appearance = getSpeciesAppearance(pet.petId)
	return appearance, nil, appearance.palette.primary
end

local function describeParent(pet: PetMath.PetRecord): ParentGenes
	local appearance, sculpt, coatColor = describeLook(pet)
	if PetInfo.isFusion(pet) then
		local fusion = pet.fusion :: PetMath.FusionData
		local lineage = {}
		for _, petId in (if type(fusion.lineage) == "table" then fusion.lineage else {}) do
			if type(petId) == "string" and Pets.ById[petId] then
				table.insert(lineage, petId)
			end
		end
		return {
			pet = pet,
			name = PetInfo.getDisplayName(pet),
			appearance = appearance,
			sculpt = sculpt,
			coatColor = coatColor,
			rawIncome = PetMath.getPetRawIncome(pet),
			weightKg = PetMath.getPetWeightKg(pet),
			tier = PetInfo.getTier(pet),
			lineage = lineage,
		}
	end
	return {
		pet = pet,
		name = PetInfo.getDisplayName(pet),
		appearance = appearance,
		sculpt = sculpt,
		coatColor = coatColor,
		rawIncome = PetMath.getPetRawIncome(pet),
		weightKg = PetMath.getPetWeightKg(pet),
		tier = 0,
		lineage = { pet.petId },
	}
end

-- Names ---------------------------------------------------------------------------------

local function isVowel(character: string): boolean
	return string.find(VOWELS, string.lower(character), 1, true) ~= nil
end

local function getWords(name: string): { string }
	local words = {}
	for word in string.gmatch(name, "%a+") do
		table.insert(words, word)
	end
	return words
end

local function pickWord(name: string, isFirst: boolean): string
	local words = getWords(name)
	if #words == 0 then
		return "Mix"
	end
	local from, to, step = 1, #words, 1
	if not isFirst then
		from, to, step = #words, 1, -1
	end
	for index = from, to, step do
		if #words[index] >= 3 then
			return words[index]
		end
	end
	return words[if isFirst then 1 else #words]
end

-- Start of a name, cut right after a vowel ("Dra|gon", "Uni|corn", "Ome|ga").
local function frontPart(word: string): string
	local latestCut = math.ceil(#word * 0.6)
	for index = 2, latestCut do
		local current, following = string.sub(word, index, index), string.sub(word, index + 1, index + 1)
		if isVowel(current) and following ~= "" and not isVowel(following) then
			return string.sub(word, 1, index)
		end
	end
	return string.sub(word, 1, math.max(2, math.ceil(#word / 2)))
end

-- End of a name, starting on a consonant followed by a vowel ("Uni|corn", "Dra|gon").
local function backPart(word: string): string
	for index = math.max(1, math.floor(#word / 2)), #word - 1 do
		local current, following = string.sub(word, index, index), string.sub(word, index + 1, index + 1)
		if not isVowel(current) and isVowel(following) then
			return string.sub(word, index)
		end
	end
	return string.sub(word, math.floor(#word / 2) + 1)
end

function FusionGenetics.makeName(firstName: string, secondName: string): string
	local front = frontPart(pickWord(firstName, true))
	local back = backPart(pickWord(secondName, false))
	if string.lower(string.sub(front, -1)) == string.lower(string.sub(back, 1, 1)) then
		back = string.sub(back, 2)
	end
	local joined = string.lower(front .. back)
	joined = string.sub(joined, 1, FusionConfig.MAX_NAME_LENGTH)
	if #joined < 3 then
		joined = string.lower(pickWord(firstName, true))
	end
	return string.upper(string.sub(joined, 1, 1)) .. string.sub(joined, 2)
end

-- Looks ---------------------------------------------------------------------------------

local function mixProportions(dominant: LookCodec.Appearance, recessive: LookCodec.Appearance, random: Random)
	local archetype = dominant.archetype
	local body, head, legHeight = dominant.proportions.bodySize, dominant.proportions.headSize, dominant.proportions.legHeight
	if recessive.archetype == archetype then
		local blend = random:NextNumber(SAME_ARCHETYPE_BLEND[1], SAME_ARCHETYPE_BLEND[2])
		body = body:Lerp(recessive.proportions.bodySize, blend)
		head = head:Lerp(recessive.proportions.headSize, blend)
		legHeight += (recessive.proportions.legHeight - legHeight) * blend
	end
	local variation = Vector3.new(
		random:NextNumber(SIZE_VARIATION[1], SIZE_VARIATION[2]),
		random:NextNumber(SIZE_VARIATION[1], SIZE_VARIATION[2]),
		random:NextNumber(SIZE_VARIATION[1], SIZE_VARIATION[2])
	)
	return ArchetypeProportions.clamp(archetype, {
		bodySize = body * variation,
		headSize = head,
		legHeight = legHeight,
	})
end

local function mixPalette(archetype: string, dominant: { [string]: Color3 }, recessive: { [string]: Color3 }, random: Random)
	local primary = dominant.primary
	local secondaryOrder = if random:NextNumber() < 0.5
		then { recessive.secondary, recessive.primary, dominant.secondary }
		else { recessive.primary, recessive.secondary, dominant.secondary }
	local accentOrder = if random:NextNumber() < RECESSIVE_ACCENT_CHANCE
		then { recessive.accent, dominant.accent, recessive.secondary }
		else { dominant.accent, recessive.accent, recessive.secondary }

	local palette = {
		primary = primary,
		secondary = pickDistinctColor(primary, secondaryOrder),
		accent = pickDistinctColor(primary, accentOrder),
		eye = dominant.eye or recessive.eye,
		legs = dominant.legs,
		ears = dominant.ears,
		head = dominant.head,
	}
	-- Two-tone fusions: sometimes the head takes the other parent's main colour.
	if HEADED_ARCHETYPES[archetype] and random:NextNumber() < RECESSIVE_HEAD_COLOR_CHANCE then
		if colorDistance(recessive.primary, primary) >= MIN_COLOR_DISTANCE then
			palette.head = recessive.primary
			palette.ears = nil
		end
	end
	return palette
end

local function collectCandidates(parents: { LookCodec.Appearance }, archetype: string, canUseFeet: boolean, headBottom: number)
	local bySlot: { [string]: { FeatureCandidate } } = {}
	local seen: { [string]: boolean } = {}
	for origin, appearance in parents do
		for _, featureName in appearance.features do
			local info = FeatureCatalog.get(featureName)
			if info and not seen[featureName] and FeatureCatalog.isCompatible(featureName, archetype, canUseFeet, headBottom) then
				seen[featureName] = true
				bySlot[info.slot] = bySlot[info.slot] or {}
				table.insert(bySlot[info.slot], { name = featureName, origin = origin })
			end
		end
	end
	return bySlot
end

local function countOrigins(candidates: { FeatureCandidate }): (boolean, boolean)
	local hasDominant, hasRecessive = false, false
	for _, candidate in candidates do
		if candidate.origin == DOMINANT then
			hasDominant = true
		else
			hasRecessive = true
		end
	end
	return hasDominant, hasRecessive
end

-- Adds the first compatible feature of `origin` when that parent shows nothing yet.
local function ensureContribution(chosen: { FeatureCandidate }, bySlot, origin: number, random: Random)
	for _, entry in chosen do
		if entry.origin == origin then
			return
		end
	end
	local options = {}
	for _, slot in FeatureCatalog.SLOTS do
		for _, candidate in bySlot[slot.id] or {} do
			if candidate.origin == origin then
				table.insert(options, candidate)
			end
		end
	end
	if #options == 0 then
		return
	end
	local pick = options[random:NextInteger(1, #options)]
	local pickSlot = (FeatureCatalog.get(pick.name) :: FeatureCatalog.FeatureInfo).slot
	-- Replace a feature in the same slot if the slot is full, otherwise just add it.
	local inSlot = {}
	for index, entry in chosen do
		if (FeatureCatalog.get(entry.name) :: FeatureCatalog.FeatureInfo).slot == pickSlot then
			table.insert(inSlot, index)
		end
	end
	if #inSlot >= FeatureCatalog.getSlotLimit(pickSlot) then
		chosen[inSlot[1]] = pick
	else
		table.insert(chosen, pick)
	end
end

local function mixFeatures(dominant: LookCodec.Appearance, recessive: LookCodec.Appearance, body: LookCodec.Appearance, random: Random): { string }
	local headBottom = ArchetypeProportions.getHeadBottom(body.archetype, body.proportions)
	local bySlot = collectCandidates({ dominant, recessive }, body.archetype, hasFeet(body), headBottom)
	local chosen: { FeatureCandidate } = {}

	for _, slot in FeatureCatalog.SLOTS do
		local candidates = bySlot[slot.id]
		if candidates then
			local hasDominant, hasRecessive = countOrigins(candidates)
			local ordered = table.clone(candidates)
			if hasDominant and hasRecessive and random:NextNumber() < RECESSIVE_FIRST_CHANCE then
				table.sort(ordered, function(first, second)
					return first.origin > second.origin
				end)
			end
			local keepChance = if hasDominant and hasRecessive then 1 else SINGLE_FEATURE_KEEP_CHANCE
			local taken = 0
			for _, candidate in ordered do
				if taken >= slot.maxFeatures then
					break
				end
				if random:NextNumber() < keepChance then
					table.insert(chosen, candidate)
					taken += 1
				end
			end
		end
	end

	ensureContribution(chosen, bySlot, DOMINANT, random)
	ensureContribution(chosen, bySlot, RECESSIVE, random)

	-- Drop features whose partner is missing (a banana needs arms to hold it).
	local names = {}
	for _, entry in chosen do
		table.insert(names, entry.name)
	end
	local valid = {}
	for _, featureName in names do
		local info = FeatureCatalog.get(featureName) :: FeatureCatalog.FeatureInfo
		if not info.requires or table.find(names, info.requires) then
			table.insert(valid, featureName)
		end
	end

	local sorted = FeatureCatalog.sortForBuild(valid)
	while #sorted > MAX_FEATURES do
		table.remove(sorted)
	end
	return sorted
end

local function mixLooks(dominant: LookCodec.Appearance, recessive: LookCodec.Appearance, random: Random): LookCodec.Look
	local archetype = dominant.archetype
	local proportions = mixProportions(dominant, recessive, random)
	local palette = mixPalette(archetype, dominant.palette, recessive.palette, random)
	local appearance = {
		archetype = archetype,
		proportions = proportions,
		palette = palette,
		features = {},
	}
	appearance.features = mixFeatures(dominant, recessive, appearance, random)
	return LookCodec.encode(appearance)
end

--[[
	Sculpted fusion look: the host parent's sculpt (the dominant parent's, or the only
	sculpted one) with slots taken from the other parent. The other parent always shows:
	at least one of its body parts (horns, wings, tail, back), or else its aura and its
	coat colour (always the coat, for a voxel parent). Only grafts that fit the host whole
	are picked (SculptBuilder.canGraft).
]]
local function mixSculptLooks(dominant: ParentGenes, recessive: ParentGenes, random: Random): { [string]: any }
	local hostParent = if dominant.sculpt then dominant else recessive
	local otherParent = if hostParent == dominant then recessive else dominant
	local hostGenes = hostParent.sculpt :: SculptGenes
	local otherGenes = otherParent.sculpt
	local host = hostGenes.host
	local hostInfo = SculptBuilder.getInfo(host) :: SculptBuilder.SculptInfo

	local function getNative(slot: string): string?
		return if hostInfo.slots[slot] then host else nil
	end

	local slots: { [string]: string } = {}
	-- Whether a body part (not just the aura) of the other parent shows.
	local hasOtherPart = false
	for _, slot in Sculpt.SLOTS do
		if hostInfo.sockets[slot] then
			local own = hostGenes.slots[slot]
			local other = otherGenes and otherGenes.slots[slot]
			if other and not SculptBuilder.canGraft(host, slot, other) then
				other = nil
			end
			local choice = own
			if other and other ~= own then
				if random:NextNumber() < (if own then GRAFT_SWAP_CHANCE else GRAFT_EMPTY_SLOT_CHANCE) then
					choice = other
					hasOtherPart = hasOtherPart or slot ~= "Aura"
				end
			elseif own and own ~= getNative(slot) and random:NextNumber() >= KEEP_GRAFT_CHANCE then
				choice = getNative(slot)
			end
			slots[slot] = choice
		end
	end

	-- No body part of the other parent shows: give it one, or else its aura and its coat.
	local mustTakeCoat = otherGenes == nil
	if otherGenes and not hasOtherPart then
		local options = {}
		for _, slot in Sculpt.SLOTS do
			local other = otherGenes.slots[slot]
			if slot ~= "Aura" and other and other ~= slots[slot] and SculptBuilder.canGraft(host, slot, other) then
				table.insert(options, slot)
			end
		end
		if #options > 0 then
			local slot = options[random:NextInteger(1, #options)]
			slots[slot] = otherGenes.slots[slot]
		else
			local otherAura = otherGenes.slots.Aura
			if otherAura and SculptBuilder.canGraft(host, "Aura", otherAura) then
				slots.Aura = otherAura
			end
			mustTakeCoat = true
		end
	end

	local coat = hostGenes.coat
	local takesCoat = random:NextNumber() < COAT_CHANCE and colorDistance(otherParent.coatColor, hostParent.coatColor) >= MIN_COAT_DISTANCE
	if mustTakeCoat or takesCoat then
		coat = otherParent.coatColor
	end

	local grafts = {}
	for slot, source in slots do
		if source ~= getNative(slot) then
			grafts[slot] = source
		end
	end
	return LookCodec.encodeSculpt({ host = host, grafts = grafts, coat = coat })
end

-- Categories & traits -----------------------------------------------------------------------

local function getTraitLevels(pet): { [string]: number }
	local levels = {}
	for _, entry in PetInfo.getTraits(pet) do
		levels[entry.trait.id] = entry.level
	end
	return levels
end

--[[
	Category (false = Hybrid) and traits of the fusion of petA and petB. Same category:
	its trait goes to (best parent level + 1). Every parent trait is kept, best levels
	first, up to Traits.MAX_PER_PET; the levelled-up category trait always stays.
]]
function FusionGenetics.combineTraits(petA, petB): (string | false, { [string]: number })
	local categoryA, categoryB = PetInfo.getCategoryId(petA), PetInfo.getCategoryId(petB)
	local merged = getTraitLevels(petA)
	for traitId, level in getTraitLevels(petB) do
		merged[traitId] = math.max(merged[traitId] or 0, level)
	end

	local category: string | false = if categoryA and categoryA == categoryB then categoryA else false
	local levelledTraitId = if category then Categories.get(category).traitId else nil
	if levelledTraitId then
		merged[levelledTraitId] = math.min(Traits.MAX_LEVEL, (merged[levelledTraitId] or 0) + 1)
	end

	local traitIds = {}
	for traitId in merged do
		table.insert(traitIds, traitId)
	end
	table.sort(traitIds, function(first, second)
		if (first == levelledTraitId) ~= (second == levelledTraitId) then
			return first == levelledTraitId
		end
		if merged[first] ~= merged[second] then
			return merged[first] > merged[second]
		end
		return first < second
	end)
	local traits = {}
	for index = 1, math.min(#traitIds, Traits.MAX_PER_PET) do
		traits[traitIds[index]] = merged[traitIds[index]]
	end
	return category, traits
end

-- Public API ------------------------------------------------------------------------------

-- Whether a pet may enter the machine (Legendary or better, or any fusion).
function FusionGenetics.isEligible(pet): (boolean, string?)
	if not PetInfo.isKnown(pet) then
		return false, "Unknown pet"
	end
	if PetInfo.isFusion(pet) then
		return true
	end
	local rarity = PetInfo.getRarity(pet)
	if rarity.order < FusionConfig.MIN_RARITY_ORDER then
		local minimum = Rarities.List[FusionConfig.MIN_RARITY_ORDER]
		return false, `Only {minimum and minimum.displayName or "rare"} or better pets can be fused`
	end
	return true
end

function FusionGenetics.getResultTier(petA, petB): number
	return math.max(PetInfo.getTier(petA), PetInfo.getTier(petB)) + 1
end

function FusionGenetics.getIncomeBonus(tier: number): number
	local bonus = FusionConfig.INCOME_BONUS_BASE + (tier - 1) * FusionConfig.INCOME_BONUS_PER_TIER
	return math.min(bonus, FusionConfig.INCOME_BONUS_MAX)
end

function FusionGenetics.getDurationSeconds(tier: number): number
	local duration = FusionConfig.BASE_DURATION_SECONDS + (tier - 1) * FusionConfig.DURATION_PER_TIER_SECONDS
	return math.min(duration, FusionConfig.MAX_DURATION_SECONDS)
end

-- Price in money: hours of both pets' income (rarity, weight and modifiers included).
function FusionGenetics.getCost(petA, petB): number
	local tier = FusionGenetics.getResultTier(petA, petB)
	local parentsIncome = PetMath.getPetIncome(petA) + PetMath.getPetIncome(petB)
	local cost = parentsIncome * FusionConfig.COST_INCOME_SECONDS * FusionConfig.COST_TIER_GROWTH ^ (tier - 1)
	return clampValue(roundSignificant(math.max(cost, FusionConfig.MIN_COST)))
end

function FusionGenetics.getSeed(uidA: string, uidB: string): number
	local first, second = uidA, uidB
	if second < first then
		first, second = second, first
	end
	return hashString(first .. "|" .. second)
end

-- The fused pet (without uid and mutations), identical on server and client.
function FusionGenetics.createResult(petA, petB): FusionResult
	-- Canonical order so fusing A+B and B+A gives the same pet.
	local first, second = petA, petB
	if second.uid < first.uid then
		first, second = second, first
	end
	local random = Random.new(FusionGenetics.getSeed(first.uid, second.uid))
	local genesFirst, genesSecond = describeParent(first), describeParent(second)

	local richer = if genesFirst.rawIncome >= genesSecond.rawIncome then genesFirst else genesSecond
	local poorer = if richer == genesFirst then genesSecond else genesFirst
	local isRicherDominant = random:NextNumber() < DOMINANCE_RICHER_CHANCE
	local dominant = if isRicherDominant then richer else poorer
	local recessive = if isRicherDominant then poorer else richer

	local tier = math.max(genesFirst.tier, genesSecond.tier) + 1
	local look = if dominant.sculpt or recessive.sculpt
		then mixSculptLooks(dominant, recessive, random)
		else mixLooks(dominant.appearance :: LookCodec.Appearance, recessive.appearance :: LookCodec.Appearance, random)

	local modifiers = {}
	for _, modifier in Modifiers.List do
		if first.modifiers[modifier.id] or second.modifiers[modifier.id] then
			modifiers[modifier.id] = true
		end
	end

	local lineageSet, lineage = {}, {}
	for _, genes in { genesFirst, genesSecond } do
		for _, petId in genes.lineage do
			if not lineageSet[petId] then
				lineageSet[petId] = true
				table.insert(lineage, petId)
			end
		end
	end
	table.sort(lineage)

	local category, traits = FusionGenetics.combineTraits(first, second)

	local heavier = math.max(first.weight, second.weight)
	local lighter = math.min(first.weight, second.weight)
	local weight = math.clamp(heavier * 0.6 + lighter * 0.4 + FusionConfig.WEIGHT_BONUS, FusionConfig.WEIGHT_MIN, FusionConfig.WEIGHT_MAX)

	return {
		tier = tier,
		weight = math.floor(weight * 100 + 0.5) / 100,
		modifiers = modifiers,
		fusion = {
			name = FusionGenetics.makeName(dominant.name, recessive.name),
			tier = tier,
			baseIncome = clampValue((genesFirst.rawIncome + genesSecond.rawIncome) * FusionGenetics.getIncomeBonus(tier)),
			weightKg = clampValue(genesFirst.weightKg + genesSecond.weightKg),
			look = look,
			parentNames = { dominant.name, recessive.name },
			lineage = lineage,
			category = category,
			traits = traits,
		},
	}
end

-- Income of the result before mutations (the panel shows this as the promised income).
function FusionGenetics.getResultIncome(result: FusionResult): number
	return clampValue(result.fusion.baseIncome * PetMath.getModifierMultiplier(result.modifiers))
end

--[[
	Chance of each modifier the result does not have yet to appear when it is collected.
	Weather mutations only show up while their event (`activeEventId`) is running.
]]
function FusionGenetics.getMutationChances(modifiers: { [string]: boolean }, luckFactor: number, activeEventId: string?): { MutationChance }
	local chances = {}
	for _, modifier in Modifiers.List do
		if not modifiers[modifier.id] and Modifiers.isAvailable(modifier, activeEventId) then
			local chance = math.min(FusionConfig.MUTATION_MAX_CHANCE, Modifiers.getChance(modifier, activeEventId) * FusionConfig.MUTATION_CHANCE_MULTIPLIER * math.max(1, luckFactor))
			table.insert(chances, { modifierId = modifier.id, chance = chance })
		end
	end
	return chances
end

function FusionGenetics.rollMutations(modifiers: { [string]: boolean }, luckFactor: number, random: Random, activeEventId: string?): { string }
	local mutated = {}
	for _, entry in FusionGenetics.getMutationChances(modifiers, luckFactor, activeEventId) do
		if random:NextNumber() < entry.chance then
			table.insert(mutated, entry.modifierId)
		end
	end
	return mutated
end

return table.freeze(FusionGenetics)
