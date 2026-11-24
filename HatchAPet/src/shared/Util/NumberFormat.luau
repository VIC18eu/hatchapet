--[[
	Human-friendly number and time formatting: 1.25K, 3.4M, 12B, 1.5T, ...
]]

local SUFFIXES = {
	"", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc",
	"Ud", "Dd", "Td", "Qad", "Qid", "Sxd", "Spd", "Ocd", "Nod", "Vg",
}

local NumberFormat = {}

function NumberFormat.abbreviate(value: number): string
	if value ~= value then
		return "0"
	end
	local isNegative = value < 0
	local magnitude = math.abs(value)
	if magnitude == math.huge then
		return (if isNegative then "-" else "") .. "∞"
	end

	if magnitude < 1000 then
		local rounded = if magnitude < 10 and magnitude % 1 ~= 0
			then string.format("%.1f", magnitude)
			else tostring(math.floor(magnitude))
		return (if isNegative then "-" else "") .. rounded
	end

	local maxTier = #SUFFIXES - 1
	local tier = math.floor(math.log10(magnitude) / 3)
	-- Beyond the last suffix (endless fusions get there) switch to scientific notation.
	if tier > maxTier then
		local exponent = math.floor(math.log10(magnitude))
		local mantissa = magnitude / 10 ^ exponent
		if mantissa >= 9.995 then
			mantissa /= 10
			exponent += 1
		end
		return (if isNegative then "-" else "") .. string.format("%.2fe%d", mantissa, exponent)
	end
	local scaled = magnitude / 10 ^ (tier * 3)
	-- 999,999 would otherwise print as "1000K".
	if scaled >= 999.5 and tier < maxTier then
		tier += 1
		scaled /= 1000
	end

	local decimals = if scaled < 10 then 2 elseif scaled < 100 then 1 else 0
	local text = string.format("%." .. decimals .. "f", scaled)
	if decimals > 0 then
		-- Drop trailing zeros so 1.50K reads as 1.5K and 2.00M as 2M.
		text = string.gsub(text, "0+$", "")
		text = string.gsub(text, "%.$", "")
	end
	return (if isNegative then "-" else "") .. text .. SUFFIXES[tier + 1]
end

function NumberFormat.money(value: number): string
	return "$" .. NumberFormat.abbreviate(value)
end

function NumberFormat.moneyPerSecond(value: number): string
	return "$" .. NumberFormat.abbreviate(value) .. "/s"
end

function NumberFormat.duration(totalSeconds: number): string
	local seconds = math.max(0, math.floor(totalSeconds))
	local hours = seconds // 3600
	local minutes = (seconds % 3600) // 60
	local remainder = seconds % 60
	if hours > 0 then
		return string.format("%dh %02dm", hours, minutes)
	end
	return string.format("%d:%02d", minutes, remainder)
end

function NumberFormat.weightKg(kilograms: number): string
	if kilograms < 1 then
		return string.format("%.2fkg", kilograms)
	end
	return NumberFormat.abbreviate(kilograms) .. "kg"
end

return table.freeze(NumberFormat)
