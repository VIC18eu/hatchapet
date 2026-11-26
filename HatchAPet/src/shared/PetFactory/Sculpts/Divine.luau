--[[
	Divine sculpts: majestic beings dressed in gold (crowns, armour, jewels), ~9-10 studs
	tall.
]]

local Anatomy = require(script.Parent.Anatomy)

local function rgb(red: number, green: number, blue: number): Color3
	return Color3.fromRGB(red, green, blue)
end

local DARK = rgb(40, 36, 46)
local WHITE = Color3.new(1, 1, 1)
local NEON = { material = Enum.Material.Neon }
local GOLD = rgb(255, 204, 70)
local GOLD_DARK = rgb(214, 156, 40)

local Divine = {}

-- A small golden crown resting on a head whose top is at `top`.
local function crown(s, top: Vector3, width: number, jewel: Color3)
	s:box("Crown", Vector3.new(width, 0.35, width * 0.8), top + Vector3.new(0, 0.17, 0), GOLD)
	for index = -1, 1 do
		local height = if index == 0 then 0.55 else 0.4
		s:box("CrownPoint", Vector3.new(0.22, height, 0.22), top + Vector3.new(index * width * 0.38, 0.35 + height / 2, -width * 0.4 + 0.11), GOLD)
	end
	s:box("CrownJewel", Vector3.new(0.24, 0.2, 0.08), top + Vector3.new(0, 0.18, -width * 0.4 - 0.03), jewel, NEON)
end

function Divine.SeraphEagle(s)
	local feather = rgb(252, 250, 246)
	local cream = rgb(255, 240, 205)
	local wing = { feather, rgb(255, 236, 190), GOLD }
	s:setScale(1.45)

	-- Golden legs and talons.
	s:mirror(function(side)
		s:box("Thigh", Vector3.new(0.8, 0.7, 0.8), Vector3.new(side * 0.55, 1.95, 0.2), feather)
		s:box("Leg", Vector3.new(0.38, 1.5, 0.38), Vector3.new(side * 0.55, 1.05, 0.2), GOLD)
		s:box("Foot", Vector3.new(0.7, 0.3, 0.9), Vector3.new(side * 0.55, 0.15, 0.0), GOLD_DARK)
	end)

	-- Upright body and proud chest.
	s:roundBox("Body", Vector3.new(2.2, 2.8, 2), Vector3.new(0, 3.2, 0.2), feather, 0.35)
	s:box("Chest", Vector3.new(1.7, 2, 0.3), Vector3.new(0, 3.2, -0.85), cream)
	s:roundBox("Head", Vector3.new(1.7, 1.6, 1.6), Vector3.new(0, 5.3, -0.2), feather, 0.3)
	s:box("Beak", Vector3.new(0.7, 0.5, 0.7), Vector3.new(0, 5.05, -1.3), GOLD)
	s:box("BeakTip", Vector3.new(0.5, 0.35, 0.3), Vector3.new(0, 4.82, -1.6), GOLD_DARK)
	s:eyes({ center = Vector3.new(0, 5.5, -1.01), spacing = 0.92, size = Vector2.new(0.36, 0.48), color = rgb(40, 110, 200) })
	Anatomy.blush(s, Vector3.new(0, 5.1, -1.01), 1.3)
	s:group("Headgear", function()
		s:piece(function()
			crown(s, Vector3.new(0, 6.1, -0.2), 1.3, rgb(110, 220, 255))
		end)
	end)

	-- Four wings: a great upper pair and a smaller lower pair.
	s:group("Wings", function()
		s:mirror(function(side)
			Anatomy.featherWing(s, side, Vector3.new(side * 0.8, 4.2, 0.4), 4.2, 2.3, wing, { lift = 45, sweep = 15, neonTips = true })
			Anatomy.featherWing(s, side, Vector3.new(side * 0.8, 2.6, 0.5), 2.6, 1.6, wing, { lift = -15, sweep = 20 })
		end)
	end)

	-- Fanned tail feathers.
	s:group("Tail", function()
		local tailAnim = { kind = "Tail", hinge = Vector3.new(0, 2.1, 1.1) }
		for index = -1, 1 do
			local frame = CFrame.new(index * 0.4, 2.3, 1.75) * CFrame.Angles(math.rad(-20), math.rad(index * 18), 0)
			s:box("TailFeather", Vector3.new(0.55, 0.15, 1.6), frame, if index == 0 then GOLD else feather, { anim = tailAnim })
		end
	end)

	s:group("Aura", function()
		s:emit("Light", Vector3.new(0, 4, 0.3), "sparkle", { color = rgb(255, 235, 160), rate = 10, size = 0.5 })
		s:emit("Feathers", Vector3.new(0, 6.5, -0.2), "stars", { color = GOLD, rate = 3, size = 0.6 })
		s:light(Vector3.new(0, 5.5, 0), rgb(255, 230, 160), 12, 1.6)
	end)

	s:socket("Headgear", Vector3.new(0, 6.1, -0.2), 1.7)
	s:socket("Wings", Vector3.new(0.8, 4.2, 0.4), 2)
	s:socket("Tail", Vector3.new(0, 2.3, 1.1), 2.8)
	s:socket("Aura", Vector3.new(0, 3.5, 0.2), 2)
end

function Divine.MechaShark(s)
	local metal = rgb(128, 142, 168)
	local metalDark = rgb(82, 92, 116)
	local belly = rgb(208, 216, 232)
	local glow = rgb(80, 230, 255)
	local y = 3
	s:setFloating(true)
	s:setScale(1.45)

	s:roundBox("Body", Vector3.new(2.6, 2.4, 4.6), Vector3.new(0, y, 0.2), metal, 0.4)
	s:box("Belly", Vector3.new(2, 0.9, 4.4), Vector3.new(0, y - 0.85, -0.1), belly)
	s:roundBox("Head", Vector3.new(2.4, 2.1, 1.6), Vector3.new(0, y - 0.05, -2.5), metal, 0.35)
	s:box("Snout", Vector3.new(1.8, 1.4, 0.6), Vector3.new(0, y - 0.1, -3.5), metal)
	s:box("Mouth", Vector3.new(1.5, 0.28, 0.1), Vector3.new(0, y - 0.55, -3.82), DARK)
	for index = -2, 2 do
		s:box("Tooth", Vector3.new(0.16, 0.2, 0.08), Vector3.new(index * 0.3, y - 0.5, -3.86), WHITE)
	end
	s:eyes({ center = Vector3.new(0, y + 0.3, -3.81), spacing = 1.1, size = Vector2.new(0.42, 0.52), color = rgb(20, 120, 180) })

	-- Glowing panel lines, a golden fin and side fins.
	s:mirror(function(side)
		s:box("PanelLine", Vector3.new(0.08, 0.16, 3.6), Vector3.new(side * 1.31, y + 0.35, 0.2), glow, NEON)
		s:box("PanelLine", Vector3.new(0.08, 0.6, 0.16), Vector3.new(side * 1.21, y + 0.1, -2.2), glow, NEON)
		s:box("Fin", Vector3.new(1.6, 0.25, 1.0), CFrame.new(side * 1.85, y - 0.6, -0.6) * CFrame.Angles(0, 0, math.rad(side * -30)), metalDark, { anim = { kind = "Fin", hinge = Vector3.new(side * 1.3, y - 0.4, -0.6) } })
		-- Jet thrusters on the hips.
		s:box("Thruster", Vector3.new(0.7, 0.7, 1.0), Vector3.new(side * 1.2, y - 0.4, 1.9), metalDark)
		s:box("ThrusterGlow", Vector3.new(0.5, 0.5, 0.08), Vector3.new(side * 1.2, y - 0.4, 2.42), rgb(255, 150, 60), NEON)
		s:emit("Thrust", CFrame.new(side * 1.2, y - 0.4, 2.5), "fire", { color = ColorSequence.new(rgb(255, 220, 120), rgb(255, 90, 30)), rate = 12, size = 0.7, direction = Enum.NormalId.Back })
	end)
	s:group("Back", function()
		s:wedge("DorsalFin", Vector3.new(0.3, 1.6, 1.6), CFrame.new(0, y + 2.0, 0.4), GOLD)
	end)

	-- Tail with two lobes.
	local tailAnim = { kind = "Tail", hinge = Vector3.new(0, y, 2.3) }
	s:box("Tail", Vector3.new(1.4, 1.4, 1.4), Vector3.new(0, y + 0.1, 2.9), metal, { anim = tailAnim })
	s:beam("TailFin", Vector3.new(0, y + 0.3, 3.3), Vector3.new(0, y + 1.8, 4.3), Vector2.new(0.3, 0.9), metalDark, { anim = tailAnim })
	s:beam("TailFin", Vector3.new(0, y - 0.1, 3.3), Vector3.new(0, y - 1.0, 4.0), Vector2.new(0.3, 0.7), metalDark, { anim = tailAnim })

	s:group("Aura", function()
		s:emit("Sparks", Vector3.new(0, y + 1, 0), "sparkle", { color = glow, rate = 6 })
		s:light(Vector3.new(0, y, -2), glow, 10, 1.3)
	end)

	s:socket("Headgear", Vector3.new(0, y + 1, -2.5), 2.4, { "Head", "Body" })
	s:socket("Wings", Vector3.new(1.15, y + 0.3, -0.3), 4.6)
	s:socket("Back", Vector3.new(0, y + 1.2, 0.2), 4.6)
	s:socket("Aura", Vector3.new(0, y, 0.2), 4.6)
end

function Divine.Leviathan(s)
	local scale = rgb(28, 140, 156)
	local scaleDark = rgb(18, 100, 120)
	local frill = rgb(240, 90, 190)
	local glow = rgb(120, 255, 230)
	s:setFloating(true)
	s:setScale(1.35)

	-- Long serpent body coiling in an S, banded in two shades.
	local bodyPoints = {
		Vector3.new(0, 4.6, -1.7),
		Vector3.new(0.2, 3.4, -0.9),
		Vector3.new(0.6, 2.3, 0.2),
		Vector3.new(0.2, 2.6, 1.5),
		Vector3.new(-0.6, 3.6, 2.3),
		Vector3.new(-0.9, 3.0, 3.4),
	}
	local bodyWidths = { 1.8, 1.9, 1.9, 1.8, 1.6, 1.4 }
	s:chain("Body", bodyPoints, bodyWidths, { scale, scaleDark, scale, scaleDark, scale })
	-- Dorsal frills along the back and glowing spots on the sides.
	for index = 2, 5 do
		local point = bodyPoints[index]
		s:wedge("Frill", Vector3.new(0.2, 0.8, 0.9), Vector3.new(point.X, point.Y + bodyWidths[index] / 2 + 0.3, point.Z), frill)
		s:mirror(function(side)
			s:box("Glow", Vector3.new(0.1, 0.3, 0.3), Vector3.new(point.X + side * (bodyWidths[index] / 2 + 0.02), point.Y, point.Z), glow, NEON)
		end)
	end
	Anatomy.tail(s, {
		Vector3.new(-0.9, 3.0, 3.4),
		Vector3.new(-0.4, 1.9, 4.2),
		Vector3.new(0.4, 1.8, 5.0),
	}, { 1.3, 0.9, 0.5 }, scaleDark, { size = Vector3.new(0.2, 1.4, 1.2), color = frill })

	-- Head with golden horns and finned cheeks.
	s:roundBox("Head", Vector3.new(2, 1.6, 2.2), Vector3.new(0, 5.2, -2.4), scale, 0.3)
	s:box("Snout", Vector3.new(1.4, 0.9, 1.0), Vector3.new(0, 4.95, -3.95), scale)
	s:box("Jaw", Vector3.new(1.3, 0.3, 1.0), Vector3.new(0, 4.4, -3.9), GOLD)
	s:mirror(function(side)
		s:box("Nostril", Vector3.new(0.14, 0.1, 0.05), Vector3.new(side * 0.3, 5.2, -4.46), scaleDark)
		s:box("Fang", Vector3.new(0.12, 0.2, 0.1), Vector3.new(side * 0.42, 4.45, -4.42), WHITE)
		s:wedge("CheekFin", Vector3.new(0.2, 1.0, 1.1), CFrame.new(side * 1.05, 5.2, -2.0) * CFrame.Angles(0, 0, math.rad(side * -40)), frill)
	end)
	s:group("Headgear", function()
		s:mirror(function(side)
			s:chain("Horn", {
				Vector3.new(side * 0.6, 5.85, -2.0),
				Vector3.new(side * 0.85, 6.5, -1.3),
				Vector3.new(side * 0.95, 6.8, -0.6),
			}, { 0.4, 0.3, 0.15 }, GOLD)
		end)
		s:box("Pearl", Vector3.new(0.4, 0.3, 0.4), Vector3.new(0, 6.1, -2.9), glow, NEON)
	end)
	s:eyes({ center = Vector3.new(0, 5.55, -3.51), spacing = 1.2, size = Vector2.new(0.42, 0.54) })
	Anatomy.blush(s, Vector3.new(0, 5.1, -3.51), 1.75)

	s:group("Aura", function()
		s:emit("Bubbles", Vector3.new(0, 3.5, 0.8), "sparkle", { color = rgb(170, 240, 255), rate = 8, size = 0.5 })
		s:light(Vector3.new(0, 4, 0), glow, 12, 1.3)
	end)

	s:socket("Headgear", Vector3.new(0, 6, -2.4), 2)
	s:socket("Wings", Vector3.new(0.5, 3.3, -0.9), 4)
	s:socket("Aura", Vector3.new(0, 3.4, 0.5), 4)
end

function Divine.TitanElephant(s)
	local skin = rgb(170, 178, 202)
	local skinDark = rgb(140, 148, 176)
	local cloth = rgb(250, 245, 232)
	local jewel = rgb(90, 220, 255)
	s:setScale(1.35)

	s:mirror(function(side)
		Anatomy.leg(s, Vector3.new(side * 1.1, 2.3, -1.3), 1.2, skin, cloth, { hoof = true })
		Anatomy.leg(s, Vector3.new(side * 1.1, 2.3, 1.7), 1.2, skin, cloth, { hoof = true })
		s:box("Anklet", Vector3.new(1.3, 0.25, 1.3), Vector3.new(side * 1.1, 0.75, -1.3), GOLD)
	end)
	s:roundBox("Body", Vector3.new(3.4, 2.9, 4.6), Vector3.new(0, 3.6, 0.3), skin, 0.45)

	-- Royal blanket with gold trim and jewels.
	s:box("Blanket", Vector3.new(3.5, 1.5, 2.4), Vector3.new(0, 4.45, 0.4), cloth)
	s:box("Trim", Vector3.new(3.56, 0.25, 2.46), Vector3.new(0, 3.75, 0.4), GOLD)
	s:box("Trim", Vector3.new(2.6, 0.25, 2.46), Vector3.new(0, 5.22, 0.4), GOLD)
	s:mirror(function(side)
		s:box("Jewel", Vector3.new(0.08, 0.45, 0.45), Vector3.new(side * 1.78, 4.45, 0.4), jewel, NEON)
	end)

	-- Head, ears, trunk and tusks.
	s:roundBox("Head", Vector3.new(2.6, 2.4, 2), Vector3.new(0, 4.7, -2.5), skin, 0.4)
	s:mirror(function(side)
		local earFrame = CFrame.new(side * 1.55, 4.8, -2.0) * CFrame.Angles(0, math.rad(side * 25), 0)
		s:box("Ear", Vector3.new(0.3, 2.2, 2.0), earFrame, skinDark)
		s:box("EarInner", Vector3.new(0.06, 1.6, 1.4), earFrame * CFrame.new(-side * 0.17, -0.05, 0), rgb(230, 180, 200))
		s:chain("Tusk", {
			Vector3.new(side * 0.7, 3.85, -3.3),
			Vector3.new(side * 0.85, 3.2, -4.0),
			Vector3.new(side * 0.8, 3.4, -4.7),
		}, { 0.4, 0.32, 0.2 }, cloth)
		s:box("TuskCap", Vector3.new(0.28, 0.28, 0.3), Vector3.new(side * 0.8, 3.45, -4.75), GOLD)
	end)
	s:chain("Trunk", {
		Vector3.new(0, 4.1, -3.4),
		Vector3.new(0, 3.0, -3.8),
		Vector3.new(0, 2.0, -3.9),
		Vector3.new(0, 1.4, -3.6),
	}, { 0.95, 0.8, 0.7, 0.6 }, skin)
	s:eyes({ center = Vector3.new(0, 5.05, -3.51), spacing = 1.3, size = Vector2.new(0.4, 0.52) })
	Anatomy.blush(s, Vector3.new(0, 4.6, -3.51), 1.95)
	s:box("Headpiece", Vector3.new(1.3, 0.45, 0.1), Vector3.new(0, 5.6, -3.52), GOLD)
	s:box("HeadJewel", Vector3.new(0.32, 0.32, 0.08), Vector3.new(0, 5.6, -3.6), jewel, NEON)

	s:group("Tail", function()
		Anatomy.tail(s, { Vector3.new(0, 4, 2.6), Vector3.new(0, 3.3, 3.0) }, { 0.35, 0.3 }, skin, { size = Vector3.new(0.5, 0.6, 0.5), color = GOLD })
	end)

	s:group("Aura", function()
		s:emit("Glitter", Vector3.new(0, 5.5, 0.4), "sparkle", { color = GOLD, rate = 8, size = 0.5 })
		s:light(Vector3.new(0, 5.5, -1), rgb(255, 225, 150), 12, 1.4)
	end)

	s:socket("Headgear", Vector3.new(0, 5.9, -2.5), 2.6)
	s:socket("Wings", Vector3.new(1.45, 4.4, -0.4), 4.6)
	s:socket("Tail", Vector3.new(0, 4, 2.6), 2.9)
	s:socket("Back", Vector3.new(0, 5.35, 0.4), 4.6, { "Body", "Blanket", "Trim" })
	s:socket("Aura", Vector3.new(0, 4, 0.3), 4.6)
end

function Divine.GalaxyKitsune(s)
	local fur = rgb(92, 62, 170)
	local furLight = rgb(150, 120, 230)
	local chest = rgb(246, 240, 255)
	local pink = rgb(255, 130, 220)
	local tailColors = { fur, rgb(160, 90, 220), pink }
	s:setScale(1.35)

	s:mirror(function(side)
		Anatomy.leg(s, Vector3.new(side * 0.65, 2.1, -1.0), 0.6, fur, chest)
		Anatomy.leg(s, Vector3.new(side * 0.7, 2.1, 1.4), 0.65, fur, chest)
	end)
	s:roundBox("Body", Vector3.new(2, 1.8, 3.4), Vector3.new(0, 2.9, 0.3), fur, 0.3)
	s:box("Chest", Vector3.new(1.6, 1.6, 0.4), Vector3.new(0, 3.1, -1.5), chest)
	for _, spot in { Vector3.new(-0.4, 3.82, -0.4), Vector3.new(0.5, 3.82, 0.5), Vector3.new(-0.2, 3.82, 1.3) } do
		s:box("StarSpot", Vector3.new(0.22, 0.06, 0.22), spot, rgb(255, 240, 160), NEON)
	end

	-- Head.
	s:roundBox("Head", Vector3.new(1.8, 1.6, 1.6), Vector3.new(0, 4.4, -1.8), fur, 0.3)
	s:box("Snout", Vector3.new(0.9, 0.6, 0.9), Vector3.new(0, 4.0, -3.0), chest)
	s:box("Nose", Vector3.new(0.3, 0.22, 0.12), Vector3.new(0, 4.22, -3.48), DARK)
	Anatomy.smile(s, Vector3.new(0, 3.86, -3.46), 0.26, DARK)
	s:eyes({ center = Vector3.new(0, 4.65, -2.61), spacing = 0.95, size = Vector2.new(0.36, 0.46), color = rgb(200, 140, 20) })
	Anatomy.blush(s, Vector3.new(0, 4.2, -2.61), 1.45)
	Anatomy.pointyEars(s, Vector3.new(0, 5.1, -1.7), 1.1, 1.2, 0.7, fur, pink, 10)
	s:box("Mark", Vector3.new(0.18, 0.4, 0.08), Vector3.new(0, 4.95, -2.62), pink, NEON)

	-- Five galaxy tails fanning out behind.
	s:group("Tail", function()
		for index = -2, 2 do
			local angle = math.rad(index * 28)
			local base = Vector3.new(index * 0.15, 3.3, 1.9)
			Anatomy.tail(s, {
				base,
				base + Vector3.new(math.sin(angle) * 1.0, 0.9, 0.9),
				base + Vector3.new(math.sin(angle) * 1.9, 2.2, 1.3),
			}, { 0.6, 0.9, 0.8 }, tailColors, { size = Vector3.new(0.9, 0.9, 0.9), color = rgb(255, 225, 250), material = Enum.Material.Neon })
		end
		s:emit("Stars", Vector3.new(0, 5.5, 3), "stars", { color = rgb(255, 230, 255), rate = 6, size = 0.6 })
		s:light(Vector3.new(0, 5, 3), pink, 12, 1.3)
	end)

	s:group("Aura", function()
		s:emit("Sparkles", Vector3.new(0, 3.5, 0), "sparkle", { color = pink, rate = 6 })
	end)

	s:socket("Headgear", Vector3.new(0, 5.2, -1.8), 1.8)
	s:socket("Wings", Vector3.new(0.75, 3.3, 0), 3.4)
	s:socket("Tail", Vector3.new(0, 3.3, 1.9), 1.8)
	s:socket("Back", Vector3.new(0, 3.8, 0.4), 3.4, { "Body", "StarSpot" })
	s:socket("Aura", Vector3.new(0, 3.2, 0.3), 3.4)
end

return table.freeze(Divine)
