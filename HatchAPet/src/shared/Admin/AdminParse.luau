--[[
	Turns raw admin input (panel text boxes or chat command words) into typed values,
	and validates a whole argument list against an action's parameter schema.

	Shared so the panel can reject bad input before sending, while the server runs
	the very same checks as the authority.
]]

local Shared = script.Parent.Parent
local Events = require(Shared.Config.Events)
local Modifiers = require(Shared.Config.Modifiers)
local Pets = require(Shared.Config.Pets)
local Products = require(Shared.Config.Products)
local Rarities = require(Shared.Config.Rarities)

export type ParamType =
	"number"
	| "amount"
	| "text"
	| "duration"
	| "boolean"
	| "pet"
	| "rarity"
	| "event"
	| "pass"
	| "modifiers"
	| "role"
	| "user"

export type Param = {
	key: string,
	label: string,
	type: ParamType,
	default: any?,
	min: number?,
	max: number?,
	isInteger: boolean?,
	maxLength: number?,
	-- Text params: swallow every remaining chat word (reasons, messages).
	isRest: boolean?,
	isOptional: boolean?,
}

export type Option = { value: string, label: string, color: Color3? }

-- Suffixes NumberFormat prints, so admins can type back what they see ("1.5Qa").
local AMOUNT_SUFFIXES = {
	K = 1e3,
	M = 1e6,
	B = 1e9,
	T = 1e12,
	QA = 1e15,
	QI = 1e18,
	SX = 1e21,
	SP = 1e24,
	OC = 1e27,
	NO = 1e30,
	DC = 1e33,
}

local DURATION_UNITS = {
	s = 1,
	m = 60,
	h = 3600,
	d = 86400,
	w = 604800,
}

-- Longest text a text param keeps when it sets no maxLength of its own.
local DEFAULT_TEXT_LENGTH = 200
-- Roblox usernames are at most 20 characters; anything much longer is not a user.
local MAX_USER_TEXT_LENGTH = 40

local PERMANENT_WORDS = { perm = true, permanent = true, forever = true, inf = true }
local TRUE_WORDS = { ["true"] = true, on = true, yes = true, ["1"] = true }
local FALSE_WORDS = { ["false"] = true, off = true, no = true, ["0"] = true }

local ROLE_OPTIONS: { Option } = {
	{ value = "None", label = "None (remove)" },
	{ value = "Moderator", label = "Moderator" },
	{ value = "Admin", label = "Admin" },
}

local AdminParse = {}

-- "1.5M" -> 1500000, "2e12" -> 2e12, "1,000" -> 1000. Nil when not a number.
function AdminParse.parseAmount(raw: string): number?
	local text = string.upper((string.gsub(raw, "[%s,_$]", "")))
	local direct = tonumber(text)
	if direct then
		return direct
	end
	local numberPart, suffix = string.match(text, "^([%d%.]+)(%a+)$")
	local multiplier = suffix and AMOUNT_SUFFIXES[suffix]
	local base = numberPart and tonumber(numberPart)
	if base and multiplier then
		return base * multiplier
	end
	return nil
end

-- "90" (seconds), "10m", "2h", "1d12h", "perm" -> seconds; 0 means permanent.
function AdminParse.parseDuration(raw: string): number?
	local text = string.lower((string.gsub(raw, "%s", "")))
	if PERMANENT_WORDS[text] then
		return 0
	end
	local plain = tonumber(text)
	if plain then
		return if plain >= 0 then plain else nil
	end
	local total = 0
	local consumed = 0
	for amount, unit in string.gmatch(text, "(%d+%.?%d*)(%a)") do
		local seconds = DURATION_UNITS[unit]
		if not seconds then
			return nil
		end
		total += (tonumber(amount) :: number) * seconds
		consumed += #amount + #unit
	end
	return if consumed == #text and total > 0 then total else nil
end

function AdminParse.parseBoolean(raw: string): boolean?
	local text = string.lower(raw)
	if TRUE_WORDS[text] then
		return true
	elseif FALSE_WORDS[text] then
		return false
	end
	return nil
end

-- Case-insensitive match on id or display name; exact matches win over prefixes.
local function matchOption(options: { Option }, raw: string): string?
	local needle = string.lower((string.gsub(raw, "%s", "")))
	local prefixMatch = nil
	for _, option in options do
		local value = string.lower(option.value)
		local label = string.lower((string.gsub(option.label, "%s", "")))
		if value == needle or label == needle then
			return option.value
		end
		if not prefixMatch and (string.sub(value, 1, #needle) == needle or string.sub(label, 1, #needle) == needle) then
			prefixMatch = option.value
		end
	end
	return prefixMatch
end

-- Choices for list-like params, used by the panel dropdowns and the validator.
function AdminParse.getOptions(paramType: ParamType): { Option }
	local options = {}
	if paramType == "pet" then
		for _, species in Pets.List do
			local rarity = Rarities.get(species.rarityId)
			table.insert(options, { value = species.id, label = `{species.displayName} ({rarity.displayName})`, color = rarity.color })
		end
	elseif paramType == "rarity" then
		for _, rarity in Rarities.List do
			table.insert(options, { value = rarity.id, label = rarity.displayName, color = rarity.color })
		end
	elseif paramType == "event" then
		for _, serverEvent in Events.List do
			table.insert(options, { value = serverEvent.id, label = serverEvent.displayName, color = serverEvent.color })
		end
	elseif paramType == "pass" then
		for _, gamePass in Products.GamePasses do
			table.insert(options, { value = gamePass.key, label = gamePass.displayName })
		end
	elseif paramType == "modifiers" then
		for _, modifier in Modifiers.List do
			table.insert(options, { value = modifier.id, label = modifier.displayName, color = modifier.color })
		end
	elseif paramType == "role" then
		return ROLE_OPTIONS
	end
	return options
end

function AdminParse.isListType(paramType: ParamType): boolean
	return paramType == "pet" or paramType == "rarity" or paramType == "event" or paramType == "pass" or paramType == "role"
end

local function checkRange(param: Param, value: number): (number?, string?)
	if value ~= value or value == math.huge or value == -math.huge then
		return nil, `{param.label} must be a real number`
	end
	if param.isInteger then
		value = math.floor(value)
	end
	if param.min and value < param.min then
		return nil, `{param.label} must be at least {param.min}`
	end
	if param.max and value > param.max then
		return nil, `{param.label} must be at most {param.max}`
	end
	return value, nil
end

-- Parsers per param type: (param, raw) -> value, or nil + error message. `raw` is never nil or "".
type Parser = (Param, any) -> (any, string?)

local function parseNumberParam(param: Param, raw: any): (any, string?)
	local value = if type(raw) == "number" then raw elseif type(raw) == "string" then AdminParse.parseAmount(raw) else nil
	if not value then
		return nil, `{param.label} must be a number (e.g. 250, 1.5M, 2e9)`
	end
	return checkRange(param, value)
end

local function parseTextParam(param: Param, raw: any): (any, string?)
	if type(raw) ~= "string" then
		return nil, `{param.label} must be text`
	end
	return string.sub(raw, 1, param.maxLength or DEFAULT_TEXT_LENGTH), nil
end

local function parseDurationParam(param: Param, raw: any): (any, string?)
	local value = if type(raw) == "number" then raw elseif type(raw) == "string" then AdminParse.parseDuration(raw) else nil
	if not value then
		return nil, `{param.label}: use 30s, 10m, 2h, 7d or perm`
	end
	return value, nil
end

local function parseBooleanParam(param: Param, raw: any): (any, string?)
	if type(raw) == "boolean" then
		return raw, nil
	end
	local value = if type(raw) == "string" then AdminParse.parseBoolean(raw) else nil
	if value == nil then
		return nil, `{param.label} must be on or off`
	end
	return value, nil
end

-- Modifier ids from the panel ({ Shiny = true } or { "Shiny" }) or from chat ("shiny,gold" / "none").
local function readModifierIds(raw: any): { string }
	local ids: { string } = {}
	if type(raw) == "table" then
		for key, value in raw do
			if type(key) == "string" and value == true then
				table.insert(ids, key)
			elseif type(value) == "string" then
				table.insert(ids, value)
			end
		end
	elseif type(raw) == "string" and string.lower(raw) ~= "none" then
		for word in string.gmatch(raw, "[^,%s]+") do
			table.insert(ids, word)
		end
	end
	return ids
end

local function parseModifiersParam(_param: Param, raw: any): (any, string?)
	local options = AdminParse.getOptions("modifiers")
	local chosen = {}
	for _, id in readModifierIds(raw) do
		local matched = matchOption(options, id)
		if not matched then
			return nil, `Unknown modifier "{id}"`
		end
		chosen[matched] = true
	end
	return chosen, nil
end

-- A UserId (number) or a username to look up later (text).
local function parseUserParam(param: Param, raw: any): (any, string?)
	if type(raw) == "number" then
		return math.floor(raw), nil
	end
	if type(raw) ~= "string" or #raw > MAX_USER_TEXT_LENGTH then
		return nil, `{param.label} must be a username or UserId`
	end
	return tonumber(raw) or raw, nil
end

-- Pet, rarity, event, pass, role: one of the options of that list.
local function parseListParam(param: Param, raw: any): (any, string?)
	if type(raw) ~= "string" then
		return nil, `{param.label} must be text`
	end
	local matched = matchOption(AdminParse.getOptions(param.type), raw)
	if not matched then
		return nil, `Unknown {string.lower(param.label)} "{raw}"`
	end
	return matched, nil
end

local PARSERS: { [string]: Parser } = {
	number = parseNumberParam,
	amount = parseNumberParam,
	text = parseTextParam,
	duration = parseDurationParam,
	boolean = parseBooleanParam,
	modifiers = parseModifiersParam,
	user = parseUserParam,
}

-- The value used when the param was left empty, or nil + error when it is required.
local function getEmptyValue(param: Param): (any, string?)
	if param.default ~= nil then
		-- Copy table defaults so two results never share (and mutate) one table.
		return if type(param.default) == "table" then table.clone(param.default) else param.default, nil
	end
	if param.isOptional then
		return nil, nil
	end
	return nil, `Missing {param.label}`
end

--[[
	Converts one raw value (string from chat, or an already-typed value from the
	panel) to the param's type. Returns value, or nil + error message.
]]
function AdminParse.parseValue(param: Param, raw: any): (any, string?)
	if raw == nil or raw == "" then
		return getEmptyValue(param)
	end
	local parser = PARSERS[param.type] or (if AdminParse.isListType(param.type) then parseListParam else nil)
	if not parser then
		return nil, `Unsupported parameter type {param.type}`
	end
	return parser(param, raw)
end

-- Validates a { [key] = raw } map against `params`. Returns typed args or an error.
function AdminParse.parseArgs(params: { Param }, rawArgs: { [string]: any }?): ({ [string]: any }?, string?)
	local parsed = {}
	for _, param in params do
		local value, failure = AdminParse.parseValue(param, rawArgs and rawArgs[param.key])
		if failure then
			return nil, failure
		end
		parsed[param.key] = value
	end
	return parsed, nil
end

return table.freeze(AdminParse)
