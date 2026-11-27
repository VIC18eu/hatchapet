--[[
	Pure fusion maths, shared by the server (authoritative) and the client (preview).

	The result of fusing two pets is deterministic: it is seeded by the two pet uids, so
	the Fusion panel can show the exact pet (look, name, tier, income) before the player
	pays, and the server computes the very same pet. Only mutations (a modifier neither
	parent had) are rolled when the fusion is collected.

	Categories: two pets of the same category make a pet of that category with its ability
	(Config/Traits) one level higher than the best parent's. Two different categories
	make a Hybrid that keeps the parents' abilities (at most MAX_PER_PET) without levelling.

	Looks: every species is a sculpt (hand-sculpted for Epic and above, its voxel model with
	fusion slots for Super Rare and below; see PetFactory/SculptBuilder). The result is the
	dominant parent's sculpt (the host) with body slots taken from the other parent
	(horns/crowns, wings, tail, back, aura) and sometimes the other parent's coat colour.
	Only grafts that fit whole are picked, so fused pets never have floating or doubled
	parts, and fusions of fusions work the same way, forever: a fusion stores its own look
	(host + grafts), not its ancestry.

	Old fusions of two voxel pets (made before every species became a sculpt) keep their
	voxel look; as parents they count as the sculpt of a lineage species with their body
	plan, showing the lineage species whose parts they wear (describeVoxelFusion).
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
	sculpt: SculptGenes,
	-- Main body colour (what a fusion inherits as a coat).
	coatColor: Color3,
	rawIncome: number,
	weightKg: number,
	tier: number,
	lineage: { string },
}

-- The parent that earns more is a bit more likely to pass on its body plan.
local DOMINANCE_RICHER_CHANCE = 0.6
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

-- Parents -------------------------------------------------------------------------------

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

--[[
	Sculpt genes of an old voxel fusion (see the header): the host is a lineage species with
	the fusion's body plan, and each slot shows the lineage species owning the feature the
	fusion wears there. Lineage is sorted, so this is deterministic.
]]
local function describeVoxelFusion(appearance: LookCodec.Appearance, lineage: { string }): SculptGenes
	local host = nil
	for _, petId in lineage do
		local species = PetAppearances[petId]
		if species and species.archetype == appearance.archetype then
			host = petId
			break
		end
	end
	host = host or lineage[1] or Pets.List[1].id
	local grafts = {}
	for _, featureName in appearance.features do
		local slot = FeatureCatalog.getSculptSlot(featureName)
		if slot and not grafts[slot] then
			for _, petId in lineage do
				local species = PetAppearances[petId]
				if species and table.find(species.features, featureName) then
					grafts[slot] = petId
					break
				end
			end
		end
	end
	return describeSculpt(host, grafts, appearance.palette.primary)
end

local function getLineage(fusion: PetMath.FusionData): { string }
	local lineage = {}
	for _, petId in (if type(fusion.lineage) == "table" then fusion.lineage else {}) do
		if type(petId) == "string" and Pets.ById[petId] then
			table.insert(lineage, petId)
		end
	end
	return lineage
end

-- Sculpt genes of a pet, plus its main body colour.
local function describeLook(pet: PetMath.PetRecord): (SculptGenes, Color3)
	if PetInfo.isFusion(pet) then
		local fusion = pet.fusion :: PetMath.FusionData
		local sculptLook = LookCodec.decodeSculpt(fusion.look)
		if sculptLook then
			local hostInfo = SculptBuilder.getInfo(sculptLook.host) :: SculptBuilder.SculptInfo
			return describeSculpt(sculptLook.host, sculptLook.grafts, sculptLook.coat), sculptLook.coat or hostInfo.coat
		end
		local appearance = LookCodec.decode(fusion.look)
		return describeVoxelFusion(appearance, getLineage(fusion)), appearance.palette.primary
	end
	local info = SculptBuilder.getInfo(pet.petId) :: SculptBuilder.SculptInfo
	return describeSculpt(pet.petId, {}, nil), info.coat
end

local function describeParent(pet: PetMath.PetRecord): ParentGenes
	local sculpt, coatColor = describeLook(pet)
	if PetInfo.isFusion(pet) then
		local lineage = getLineage(pet.fusion :: PetMath.FusionData)
		return {
			pet = pet,
			name = PetInfo.getDisplayName(pet),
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

--[[
	Fusion look: the dominant parent's sculpt (the host) with slots taken from the other
	parent. The other parent always shows: at least one of its body parts (horns, wings,
	tail, back), or else its aura and its coat colour. Only grafts that fit the host whole
	are picked (SculptBuilder.canGraft).
]]
local function mixLooks(hostParent: ParentGenes, otherParent: ParentGenes, random: Random): { [string]: any }
	local hostGenes = hostParent.sculpt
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
			local other = otherGenes.slots[slot]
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
	local mustTakeCoat = false
	if not hasOtherPart then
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
	local look = mixLooks(dominant, recessive, random)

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
