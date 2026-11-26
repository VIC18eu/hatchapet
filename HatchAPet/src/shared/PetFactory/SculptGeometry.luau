--[[
	SculptGeometry: oriented-box maths used to fit grafted body parts onto a sculpted pet.

	Pet models are built outside the 3D world (no physics, no raycasts), so fitting is done
	by hand on the parts' boxes:
	  - raycast    : where a ray first enters a part (blocks, wedges and balls are exact,
	                 cylinders and corner wedges count as their box)
	  - overlaps   : whether two parts intersect (separating-axis test on their boxes)
	  - components : groups of parts that touch each other (pieces that move as one)
	  - bounds     : axis-aligned bounds of a set of parts
]]

export type Box = {
	cframe: CFrame,
	half: Vector3,
	kind: "Block" | "Wedge" | "Ball",
}

local EPSILON = 1e-6

local SculptGeometry = {}

function SculptGeometry.fromPart(part: BasePart): Box
	local kind: "Block" | "Wedge" | "Ball" = "Block"
	if part:IsA("WedgePart") then
		kind = "Wedge"
	elseif part:IsA("Part") and part.Shape == Enum.PartType.Ball then
		kind = "Ball"
	end
	return { cframe = part.CFrame, half = part.Size / 2, kind = kind }
end

-- Distance along `direction` (unit) at which the ray enters `box`, or nil when it misses.
function SculptGeometry.raycast(box: Box, origin: Vector3, direction: Vector3): number?
	if box.kind == "Ball" then
		local radius = math.min(box.half.X, box.half.Y, box.half.Z)
		local toCenter = box.cframe.Position - origin
		local along = toCenter:Dot(direction)
		local distanceSquared = toCenter:Dot(toCenter) - along * along
		if distanceSquared > radius * radius then
			return nil
		end
		local entry = along - math.sqrt(radius * radius - distanceSquared)
		local exit = along + math.sqrt(radius * radius - distanceSquared)
		if exit < 0 then
			return nil
		end
		return math.max(entry, 0)
	end

	local localOrigin = box.cframe:PointToObjectSpace(origin)
	local localDirection = box.cframe:VectorToObjectSpace(direction)
	local enter, leave = -math.huge, math.huge
	local half = { box.half.X, box.half.Y, box.half.Z }
	local from = { localOrigin.X, localOrigin.Y, localOrigin.Z }
	local step = { localDirection.X, localDirection.Y, localDirection.Z }
	for axis = 1, 3 do
		if math.abs(step[axis]) < EPSILON then
			if math.abs(from[axis]) > half[axis] then
				return nil
			end
		else
			local first = (-half[axis] - from[axis]) / step[axis]
			local second = (half[axis] - from[axis]) / step[axis]
			enter = math.max(enter, math.min(first, second))
			leave = math.min(leave, math.max(first, second))
		end
	end

	if box.kind == "Wedge" then
		-- The solid lies under the slope from the front-bottom edge to the back-top edge:
		-- y / halfY - z / halfZ <= 0.
		local normal = Vector3.new(0, 1 / box.half.Y, -1 / box.half.Z)
		local start, rate = normal:Dot(localOrigin), normal:Dot(localDirection)
		if math.abs(rate) < EPSILON then
			if start > 0 then
				return nil
			end
		elseif rate > 0 then
			leave = math.min(leave, -start / rate)
		else
			enter = math.max(enter, -start / rate)
		end
	end

	if leave < math.max(enter, 0) then
		return nil
	end
	return math.max(enter, 0)
end

--[[
	Height of the highest surface under (x, z) among `boxes`, casting down from `fromY`,
	or nil when nothing is below.
]]
function SculptGeometry.surfaceBelow(boxes: { Box }, x: number, z: number, fromY: number): number?
	local origin = Vector3.new(x, fromY, z)
	local nearest = math.huge
	for _, box in boxes do
		local distance = SculptGeometry.raycast(box, origin, -Vector3.yAxis)
		if distance and distance < nearest then
			nearest = distance
		end
	end
	return if nearest < math.huge then fromY - nearest else nil
end

local function getAxes(box: Box): { Vector3 }
	return { box.cframe.RightVector, box.cframe.UpVector, box.cframe.LookVector }
end

local function getExtents(box: Box): { number }
	if box.kind == "Ball" then
		local radius = math.min(box.half.X, box.half.Y, box.half.Z)
		return { radius, radius, radius }
	end
	return { box.half.X, box.half.Y, box.half.Z }
end

--[[
	Whether two boxes intersect by more than `margin` studs (a negative margin also accepts
	boxes that are up to that far apart). Separating-axis test with all 15 axes.
]]
function SculptGeometry.overlaps(first: Box, second: Box, margin: number): boolean
	local firstAxes, secondAxes = getAxes(first), getAxes(second)
	local firstExtents, secondExtents = getExtents(first), getExtents(second)
	local offset = second.cframe.Position - first.cframe.Position

	local function isSeparated(axis: Vector3): boolean
		local length = axis.Magnitude
		if length < EPSILON then
			return false
		end
		local unit = axis / length
		local firstRadius, secondRadius = 0, 0
		for index = 1, 3 do
			firstRadius += math.abs(firstAxes[index]:Dot(unit)) * firstExtents[index]
			secondRadius += math.abs(secondAxes[index]:Dot(unit)) * secondExtents[index]
		end
		return math.abs(offset:Dot(unit)) > firstRadius + secondRadius - margin
	end

	for index = 1, 3 do
		if isSeparated(firstAxes[index]) or isSeparated(secondAxes[index]) then
			return false
		end
	end
	for firstIndex = 1, 3 do
		for secondIndex = 1, 3 do
			if isSeparated(firstAxes[firstIndex]:Cross(secondAxes[secondIndex])) then
				return false
			end
		end
	end
	return true
end

-- Axis-aligned bounds (min, max) of a box.
function SculptGeometry.boxBounds(box: Box): (Vector3, Vector3)
	local extents = getExtents(box)
	local axes = getAxes(box)
	local reach = Vector3.zero
	for index = 1, 3 do
		local axis = axes[index]
		reach += Vector3.new(math.abs(axis.X), math.abs(axis.Y), math.abs(axis.Z)) * extents[index]
	end
	return box.cframe.Position - reach, box.cframe.Position + reach
end

function SculptGeometry.bounds(boxes: { Box }): (Vector3, Vector3)
	local low, high = Vector3.one * math.huge, -Vector3.one * math.huge
	for _, box in boxes do
		local boxLow, boxHigh = SculptGeometry.boxBounds(box)
		low = low:Min(boxLow)
		high = high:Max(boxHigh)
	end
	return low, high
end

local function boundsOverlap(lowA: Vector3, highA: Vector3, lowB: Vector3, highB: Vector3, margin: number): boolean
	return lowA.X < highB.X - margin and lowB.X < highA.X - margin
		and lowA.Y < highB.Y - margin and lowB.Y < highA.Y - margin
		and lowA.Z < highB.Z - margin and lowB.Z < highA.Z - margin
end

--[[
	Splits `boxes` into groups of boxes that intersect each other by more than `margin`
	(directly or through other boxes). Returns lists of indices into `boxes`.
]]
function SculptGeometry.components(boxes: { Box }, margin: number): { { number } }
	local parent = {}
	for index in boxes do
		parent[index] = index
	end
	local function find(index: number): number
		while parent[index] ~= index do
			parent[index] = parent[parent[index]]
			index = parent[index]
		end
		return index
	end

	local lows, highs = {}, {}
	for index, box in boxes do
		lows[index], highs[index] = SculptGeometry.boxBounds(box)
	end
	for first = 1, #boxes do
		for second = first + 1, #boxes do
			if find(first) ~= find(second)
				and boundsOverlap(lows[first], highs[first], lows[second], highs[second], margin)
				and SculptGeometry.overlaps(boxes[first], boxes[second], margin)
			then
				parent[find(second)] = find(first)
			end
		end
	end

	local byRoot, groups = {}, {}
	for index in boxes do
		local root = find(index)
		if not byRoot[root] then
			byRoot[root] = {}
			table.insert(groups, byRoot[root])
		end
		table.insert(byRoot[root], index)
	end
	return groups
end

-- Whether any box of `pieces` intersects any box of `targets` by more than `margin`.
function SculptGeometry.touchesAny(pieces: { Box }, targets: { Box }, margin: number): boolean
	for _, piece in pieces do
		local pieceLow, pieceHigh = SculptGeometry.boxBounds(piece)
		for _, target in targets do
			local targetLow, targetHigh = SculptGeometry.boxBounds(target)
			if boundsOverlap(pieceLow, pieceHigh, targetLow, targetHigh, margin) and SculptGeometry.overlaps(piece, target, margin) then
				return true
			end
		end
	end
	return false
end

return table.freeze(SculptGeometry)
