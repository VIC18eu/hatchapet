--[[
	Validate: small, readable checks for arguments that arrive from clients.

	Anything a client sends can be anything: a string where a number was expected,
	NaN, infinity, a 10 MB string, a table pretending to be a pet. Every remote
	handler checks its arguments with these helpers before touching player data:

	  if not Validate.isUid(uid) then
	      return false, "Pet not found"
	  end
]]

local MAX_UID_LENGTH = 64

local Validate = {}

-- A real number: not NaN and not +/- infinity.
function Validate.isFiniteNumber(value: unknown): boolean
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

-- A whole number between `minimum` and `maximum` (both included).
function Validate.isWholeNumber(value: unknown, minimum: number, maximum: number): boolean
	return Validate.isFiniteNumber(value)
		and value == math.floor(value :: number)
		and (value :: number) >= minimum
		and (value :: number) <= maximum
end

-- A string of at most `maxLength` characters.
function Validate.isText(value: unknown, maxLength: number): boolean
	return type(value) == "string" and #value <= maxLength
end

-- A pet / DNA uid (a GUID string). Only the shape is checked; ownership is up to the caller.
function Validate.isUid(value: unknown): boolean
	return type(value) == "string" and #value > 0 and #value <= MAX_UID_LENGTH
end

-- One of the allowed values, e.g. Validate.isOneOf(kind, { "Daily", "Weekly" }).
function Validate.isOneOf(value: unknown, allowedValues: { any }): boolean
	return table.find(allowedValues, value) ~= nil
end

return table.freeze(Validate)
