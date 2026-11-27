--[[
	FusionText: the texts of the fusion result card - modifiers, mutation chances, the
	category ability and the lineage - and the preview record of a fusion result.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Categories = require(Shared.Config.Categories)
local FusionGenetics = require(Shared.FusionGenetics)
local Modifiers = require(Shared.Config.Modifiers)
local PetInfo = require(Shared.PetInfo)
local Pets = require(Shared.Config.Pets)

local MAX_LINEAGE_NAMES = 6

local FusionText = {}

-- A fusion result as a pet record, so the usual pet helpers (name, rarity, viewport) work on it.
function FusionText.asPetRecord(result)
	return {
		uid = "FusionPreview",
		petId = PetInfo.FUSION_PET_ID,
		weight = result.weight,
		modifiers = result.modifiers,
		isInPen = false,
		hatchedAt = 0,
		fusion = result.fusion,
	}
end

-- "Shiny Gold" (each in its colour) or "No modifiers".
function FusionText.describeModifiers(modifiers: { [string]: boolean }): string
	local names = {}
	for _, modifier in Modifiers.List do
		if modifiers[modifier.id] then
			table.insert(names, `<font color="#{modifier.color:ToHex()}">{modifier.displayName}</font>`)
		end
	end
	return if #names > 0 then table.concat(names, " ") else "No modifiers"
end

local function getActiveEventId(): string?
	local eventId = workspace:GetAttribute("EventId")
	return if type(eventId) == "string" and eventId ~= "" then eventId else nil
end

local function formatPercent(chance: number): string
	local percent = chance * 100
	return if percent >= 1 then string.format("%.0f%%", percent) else string.format("%.1f%%", percent)
end

-- "🎲 Mutation: Shiny 12% • Gold 2.5%", the chances of the modifiers the result lacks.
function FusionText.describeMutations(modifiers: { [string]: boolean }, luckFactor: number): string
	local parts = {}
	for _, entry in FusionGenetics.getMutationChances(modifiers, luckFactor, getActiveEventId()) do
		table.insert(parts, `{Modifiers.get(entry.modifierId).displayName} {formatPercent(entry.chance)}`)
	end
	return if #parts > 0 then "🎲 Mutation: " .. table.concat(parts, " • ") else "🎲 Has every modifier!"
end

--[[
	What the result's category means: "🦴 Primordial: Fossil Digger Lv2", a Hybrid that
	keeps its parents' abilities ("coming soon" is a fallback for a category without one).
]]
function FusionText.describeAbility(resultPet): string
	local category = PetInfo.getCategory(resultPet)
	local traitText = PetInfo.describeTraits(resultPet)
	if category == Categories.HYBRID then
		return if traitText ~= "" then `🧬 Hybrid: {traitText}` else "🧬 Hybrid (mixed categories): no ability"
	end
	if traitText ~= "" then
		return `{category.icon} {category.displayName}: {traitText}`
	end
	return `{category.icon} {category.displayName}: ability coming soon!`
end

-- "🧬 Bunny, Fox, Dragon, +3": the species in the result's family tree.
function FusionText.describeLineage(lineage: { string }): string
	local names = {}
	for index, petId in lineage do
		if index > MAX_LINEAGE_NAMES then
			table.insert(names, `+{#lineage - MAX_LINEAGE_NAMES}`)
			break
		end
		local species = Pets.ById[petId]
		table.insert(names, if species then species.displayName else petId)
	end
	return "🧬 " .. table.concat(names, ", ")
end

return table.freeze(FusionText)
