--[[
	Body parts shared by many sculpted pets (legs, paws, ears, tails, wings), so every
	sculpt keeps the same proportions and finish. All coordinates are model-local
	(see Sculpt): +Y up, the pet faces -Z.
]]

local Sculpt = require(script.Parent.Parent.Sculpt)

type Sculpt = Sculpt.Sculpt

local Anatomy = {}

function Anatomy.shade(color: Color3, amount: number): Color3
	return if amount >= 0 then color:Lerp(Color3.new(1, 1, 1), amount) else color:Lerp(Color3.new(0, 0, 0), -amount)
end

--[[
	A leg from the body down to the ground: one block plus a paw (poking forward) or a hoof.
	`top` is where the leg meets the body.
]]
function Anatomy.leg(s: Sculpt, top: Vector3, width: number, color: Color3, pawColor: Color3?, options: { pawLength: number?, hoof: boolean?, toes: Color3? }?)
	local height = top.Y
	s:box("Leg", Vector3.new(width, height - 0.3, width), Vector3.new(top.X, (height + 0.3) / 2, top.Z), color)
	local pawLength = options and options.pawLength or width * 1.25
	local isHoof = options and options.hoof
	local paw = pawColor or Anatomy.shade(color, 0.25)
	if isHoof then
		s:box("Hoof", Vector3.new(width * 1.08, 0.42, width * 1.08), Vector3.new(top.X, 0.21, top.Z), paw)
	else
		local pawCenterZ = top.Z - (pawLength - width) / 2
		s:box("Paw", Vector3.new(width * 1.12, 0.42, pawLength), Vector3.new(top.X, 0.21, pawCenterZ), paw)
		if options and options.toes then
			Anatomy.toes(s, Vector3.new(top.X, 0.21, pawCenterZ - pawLength / 2), width, options.toes)
		end
	end
end

-- Two small claw lines set into the front face of a paw (`pawFront` = centre of that face).
function Anatomy.toes(s: Sculpt, pawFront: Vector3, width: number, color: Color3)
	for index = -1, 1, 2 do
		s:box("Toe", Vector3.new(0.06, 0.22, 0.08), pawFront + Vector3.new(index * width * 0.18, 0.02, -0.02), color)
	end
end

-- Rounded ears with a darker inner patch, tilted outwards.
function Anatomy.roundEars(s: Sculpt, center: Vector3, spacing: number, size: number, color: Color3, inner: Color3)
	s:mirror(function(side)
		local frame = CFrame.new(center + Vector3.new(side * spacing / 2, 0, 0)) * CFrame.Angles(0, 0, -side * math.rad(12))
		s:box("Ear", Vector3.new(size, size, size * 0.45), frame, color)
		s:box("EarInner", Vector3.new(size * 0.55, size * 0.55, 0.06), frame * CFrame.new(0, -size * 0.05, -size * 0.23), inner)
	end)
end

-- Tall pointed ears: a block with a narrower tip and an inner patch.
function Anatomy.pointyEars(s: Sculpt, center: Vector3, spacing: number, height: number, width: number, color: Color3, inner: Color3, tilt: number?)
	s:mirror(function(side)
		local frame = CFrame.new(center + Vector3.new(side * spacing / 2, 0, 0)) * CFrame.Angles(0, 0, -side * math.rad(tilt or 10))
		s:box("Ear", Vector3.new(width, height * 0.65, width * 0.5), frame * CFrame.new(0, height * 0.325, 0), color)
		s:box("EarTip", Vector3.new(width * 0.5, height * 0.35, width * 0.45), frame * CFrame.new(0, height * 0.82, 0), color)
		s:box("EarInner", Vector3.new(width * 0.5, height * 0.5, 0.06), frame * CFrame.new(0, height * 0.35, -width * 0.26), inner)
	end)
end

--[[
	A tail along `points` that sways in the pen (hinged at the first point). `tip` adds a
	bigger tuft at the end.
]]
function Anatomy.tail(s: Sculpt, points: { Vector3 }, widths: { number | Vector2 }, color: Color3 | { Color3 }, tip: { size: Vector3, color: Color3, material: Enum.Material? }?)
	local anim = { kind = "Tail" :: "Tail", hinge = points[1] }
	s:chain("Tail", points, widths, color, { anim = anim })
	if tip then
		local last, before = points[#points], points[#points - 1]
		s:roundBox("TailTip", tip.size, CFrame.lookAt(last, last + (last - before)), tip.color, nil, { anim = anim, material = tip.material })
	end
end

--[[
	A feathered wing that spreads sideways from `root` (on the body side) and flaps around
	it. Rows of feathers get longer towards the tip; `colors` runs from the wing's base
	(coverts) to its tip (flight feathers).
]]
function Anatomy.featherWing(s: Sculpt, side: number, root: Vector3, span: number, depth: number, colors: { Color3 }, options: { lift: number?, sweep: number?, material: Enum.Material?, neonTips: boolean? }?)
	local lift = math.rad(options and options.lift or 20)
	local sweep = math.rad(options and options.sweep or 12)
	local anim = { kind = "Wing" :: "Wing", hinge = root, side = side }
	local base = CFrame.new(root) * CFrame.Angles(0, side * sweep, side * lift)
	local thickness = 0.22
	-- Arm of the wing.
	s:roundBox("Wing", Vector3.new(span * 0.55, thickness * 2.2, depth * 0.45), base * CFrame.new(side * span * 0.27, 0, -depth * 0.2), colors[1], 0.08, { anim = anim, material = options and options.material })
	local rows = #colors
	for row = 1, rows do
		local progress = row / rows
		local feathers = 1 + row
		for index = 1, feathers do
			local along = (index - 0.5) / feathers
			local length = depth * (0.45 + 0.55 * progress) * (1 - along * 0.25)
			local x = side * span * along * (0.55 + 0.45 * progress)
			local z = -depth * 0.2 + length / 2 + (row - 1) * 0.05
			local y = -0.02 * row
			local frame = base * CFrame.new(x, y, z) * CFrame.Angles(0, side * math.rad(-10 + along * 30), 0)
			local isTip = row == rows and options and options.neonTips
			s:box("Wing", Vector3.new(span / feathers * 1.15, thickness, length), frame, colors[row], { anim = anim, material = if isTip then Enum.Material.Neon else options and options.material })
		end
	end
end

--[[
	Bat/dragon wing: a bone along the leading edge, a stepped membrane that narrows towards
	the tip and two finger bones on top. Few, large parts so it reads clearly.
]]
function Anatomy.membraneWing(s: Sculpt, side: number, root: Vector3, span: number, depth: number, bone: Color3, membrane: Color3 | { Color3 }, options: { lift: number?, material: Enum.Material? }?)
	local lift = math.rad(options and options.lift or 25)
	local anim = { kind = "Wing" :: "Wing", hinge = root, side = side }
	local partOptions = { anim = anim, material = options and options.material }
	local base = CFrame.new(root) * CFrame.Angles(0, 0, side * lift)
	local thickness = 0.16
	-- One colour, or one per panel (inner, middle, tip).
	local function panelColor(index: number): Color3
		return if typeof(membrane) == "table" then membrane[math.min(index, #membrane)] else membrane
	end
	-- Membrane: inner, middle and tip panels, each shorter towards the back.
	s:box("Wing", Vector3.new(span * 0.45, thickness, depth), base * CFrame.new(side * span * 0.225, 0, depth * 0.3), panelColor(1), partOptions)
	s:box("Wing", Vector3.new(span * 0.35, thickness, depth * 0.7), base * CFrame.new(side * span * 0.6, 0, depth * 0.15), panelColor(2), partOptions)
	s:box("Wing", Vector3.new(span * 0.22, thickness, depth * 0.4), base * CFrame.new(side * span * 0.88, 0, 0), panelColor(3), partOptions)
	-- Leading-edge bone, finger bones and a claw at the wrist.
	local boneOptions = { anim = anim }
	local tip = (base * CFrame.new(side * span, 0.12, -depth * 0.2)).Position
	s:beam("WingBone", root + Vector3.new(0, 0.12, -depth * 0.2), tip, 0.32, bone, boneOptions)
	local wrist = (base * CFrame.new(side * span * 0.45, 0.12, -depth * 0.2)).Position
	s:beam("WingBone", wrist, (base * CFrame.new(side * span * 0.45, 0.12, depth * 0.75)).Position, 0.2, bone, boneOptions)
	s:beam("WingBone", wrist, (base * CFrame.new(side * span * 0.78, 0.12, depth * 0.48)).Position, 0.2, bone, boneOptions)
	s:box("WingClaw", Vector3.new(0.25, 0.25, 0.35), base * CFrame.new(side * span * 0.45, 0.32, -depth * 0.3), Anatomy.shade(bone, 0.6), boneOptions)
end

-- A small, closed smile under the nose.
function Anatomy.smile(s: Sculpt, center: Vector3, width: number, color: Color3)
	s:box("Mouth", Vector3.new(width, 0.08, 0.05), center, color)
	s:mirror(function(side)
		s:box("Mouth", Vector3.new(0.08, 0.14, 0.05), center + Vector3.new(side * width / 2, 0.05, 0), color)
	end)
end

function Anatomy.blush(s: Sculpt, center: Vector3, spacing: number, color: Color3?)
	s:mirror(function(side)
		s:box("Cheek", Vector3.new(0.42, 0.24, 0.05), center + Vector3.new(side * spacing / 2, 0, 0), color or Color3.fromRGB(255, 150, 175))
	end)
end

return table.freeze(Anatomy)
