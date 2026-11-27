--[[
	AdminText: rich-text helpers for the admin panel (escaping, colours, times, role chips)
	and the "best pets" summary shown for online players and offline accounts.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local AdminConfig = require(Shared.Config.Admin)
local NumberFormat = require(Shared.Util.NumberFormat)
local Rarities = require(Shared.Config.Rarities)

local Theme = require(script.Parent.Parent.Theme)

local RICH_TEXT_ESCAPES = { ["&"] = "&amp;", ["<"] = "&lt;", [">"] = "&gt;" }
local JUST_NOW_SECONDS = 60

local AdminText = {}

-- Names, reasons and log details are typed by people: escape them before showing them as rich text.
function AdminText.escape(text: string): string
	return (string.gsub(text, "[&<>]", RICH_TEXT_ESCAPES))
end

function AdminText.color(text: string, color: Color3): string
	return `<font color="#{color:ToHex()}">{text}</font>`
end

-- "just now" or "3m ago".
function AdminText.ago(seconds: number): string
	if seconds < JUST_NOW_SECONDS then
		return "just now"
	end
	return `{NumberFormat.duration(seconds)} ago`
end

-- "permanent" (expiresAt 0) or "2h left".
function AdminText.expiry(expiresAt: number, now: number): string
	if expiresAt == 0 then
		return "permanent"
	end
	return `{NumberFormat.duration(math.max(0, expiresAt - now))} left`
end

-- "[Owner]" in the role's colour, or "" for players without a role.
function AdminText.roleChip(role: string?): string
	if not role then
		return ""
	end
	return AdminText.color(`[{role}]`, (AdminConfig.ROLE_COLORS :: any)[role] or Theme.GREY)
end

-- Fusions and retired rarities are not in Rarities: the server sends their name and colour.
local function getPetRarity(pet)
	return Rarities.ById[pet.rarityId]
		or { displayName = pet.rarityName or pet.rarityId, color = Color3.fromHex(pet.rarityColor or "FFFFFF") }
end

local function describePet(pet): string
	local rarity = getPetRarity(pet)
	local prefix = table.concat({ pet.weightLabel or "", pet.modifiers }, " ")
	local storedNote = if pet.isInPen then "" else " (stored)"
	return `• {AdminText.color(rarity.displayName, rarity.color)} {AdminText.escape(prefix)} {pet.name}  {NumberFormat.moneyPerSecond(pet.income)}{storedNote}`
end

-- "Best pets" followed by one line per pet of the summary (or "No pets yet.").
function AdminText.describeTopPets(summary): string
	if #summary.topPets == 0 then
		return "No pets yet."
	end
	local lines = { "<b>Best pets</b>" }
	for _, pet in summary.topPets do
		table.insert(lines, describePet(pet))
	end
	return table.concat(lines, "\n")
end

return table.freeze(AdminText)
