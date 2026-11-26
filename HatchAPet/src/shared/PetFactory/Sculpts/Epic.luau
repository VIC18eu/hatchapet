--[[
	Epic sculpts: real animals with a touch of fantasy, ~5-6 studs tall.

	Every sculpt groups its swappable parts (s:group) and declares its sockets (s:socket)
	so fusions can trade horns, wings, tails, back pieces and auras (see Sculpt).
]]

local Anatomy = require(script.Parent.Anatomy)

local function rgb(red: number, green: number, blue: number): Color3
	return Color3.fromRGB(red, green, blue)
end

local DARK = rgb(45, 40, 50)

local Epic = {}

function Epic.Lion(s)
	local fur = rgb(242, 180, 78)
	local furLight = rgb(255, 224, 155)
	local mane = rgb(200, 100, 38)
	local maneDark = rgb(158, 70, 28)
	local nose = rgb(120, 62, 52)

	-- Body, chest and haunches.
	s:roundBox("Body", Vector3.new(2.8, 2.3, 4), Vector3.new(0, 2.75, 0.2), fur, 0.3)
	s:roundBox("Chest", Vector3.new(2.6, 2.4, 1.4), Vector3.new(0, 3, -1.6), fur, 0.3)
	s:box("Belly", Vector3.new(2, 0.1, 3), Vector3.new(0, 1.58, 0.3), furLight)
	s:mirror(function(side)
		s:roundBox("Haunch", Vector3.new(0.9, 1.5, 1.7), Vector3.new(side * 1.12, 2.6, 1.3), fur, 0.25)
		Anatomy.leg(s, Vector3.new(side * 0.85, 1.9, -1.3), 0.8, fur, furLight)
		Anatomy.leg(s, Vector3.new(side * 0.95, 1.9, 1.5), 0.8, fur, furLight)
	end)

	-- Mane: a layered ring behind the face, with tufts all around.
	s:roundBox("Mane", Vector3.new(3.5, 3.4, 1.4), Vector3.new(0, 4.35, -1.75), mane, 0.4)
	s:roundBox("Mane", Vector3.new(3, 3, 0.9), Vector3.new(0, 4.4, -1.1), maneDark, 0.3)
	s:roundBox("Mane", Vector3.new(2.3, 0.7, 1.2), Vector3.new(0, 6.05, -1.8), mane, 0.2)
	s:roundBox("Mane", Vector3.new(2.2, 0.8, 1.2), Vector3.new(0, 2.75, -1.9), mane, 0.2)
	s:mirror(function(side)
		s:roundBox("Mane", Vector3.new(0.7, 2.3, 1.2), Vector3.new(side * 1.95, 4.35, -1.8), mane, 0.2)
		s:roundBox("Mane", Vector3.new(0.8, 0.8, 1.1), CFrame.new(side * 1.55, 5.75, -1.8) * CFrame.Angles(0, 0, math.rad(side * 45)), mane, 0.15)
		s:roundBox("Mane", Vector3.new(0.8, 0.8, 1.1), CFrame.new(side * 1.55, 2.95, -1.8) * CFrame.Angles(0, 0, math.rad(side * 45)), mane, 0.15)
	end)

	-- Head and face.
	s:roundBox("Head", Vector3.new(2.3, 2.1, 1.9), Vector3.new(0, 4.5, -2.4), fur, 0.3)
	s:roundBox("Muzzle", Vector3.new(1.3, 0.85, 0.6), Vector3.new(0, 4.02, -3.45), furLight, 0.15)
	s:box("Nose", Vector3.new(0.5, 0.28, 0.2), Vector3.new(0, 4.32, -3.78), nose)
	s:box("Nose", Vector3.new(0.26, 0.16, 0.2), Vector3.new(0, 4.14, -3.78), nose)
	Anatomy.smile(s, Vector3.new(0, 3.86, -3.77), 0.36, nose)
	s:eyes({ center = Vector3.new(0, 4.78, -3.37), spacing = 1.02, size = Vector2.new(0.42, 0.56) })
	Anatomy.blush(s, Vector3.new(0, 4.38, -3.37), 1.72)
	Anatomy.roundEars(s, Vector3.new(0, 5.55, -2.25), 1.7, 0.62, fur, maneDark)

	s:group("Tail", function()
		Anatomy.tail(s, {
			Vector3.new(0, 3.4, 2.1),
			Vector3.new(0, 3.5, 3),
			Vector3.new(0, 4.1, 3.6),
			Vector3.new(0, 4.8, 3.8),
		}, { 0.38, 0.34, 0.32, 0.3 }, fur, { size = Vector3.new(0.75, 0.75, 0.85), color = mane })
	end)

	s:socket("Headgear", Vector3.new(0, 5.55, -2.4), 2.3, { "Head", "Mane" })
	s:socket("Wings", Vector3.new(1.15, 3.7, -0.4), 4)
	s:socket("Tail", Vector3.new(0, 3.4, 2.1), 2.3)
	s:socket("Back", Vector3.new(0, 3.9, 0.6), 4)
	s:socket("Aura", Vector3.new(0, 3.5, 0), 4)
end

function Epic.Narwhal(s)
	local skin = rgb(112, 146, 198)
	local skinDark = rgb(78, 104, 160)
	local belly = rgb(236, 242, 250)
	local tusk = rgb(252, 244, 220)
	local tuskDark = rgb(222, 206, 168)
	local y = 2.5
	s:setFloating(true)
	s:setScale(1.25)

	s:roundBox("Body", Vector3.new(2.7, 2.5, 3.6), Vector3.new(0, y, 0.1), skin, 0.4)
	s:roundBox("Head", Vector3.new(2.5, 2.3, 1.6), Vector3.new(0, y + 0.05, -2.2), skin, 0.4)
	s:roundBox("Belly", Vector3.new(2.1, 1, 4.6), Vector3.new(0, y - 0.85, -0.55), belly, 0.3)
	for _, spot in { Vector3.new(-0.6, 1.26, -0.4), Vector3.new(0.5, 1.26, 0.6), Vector3.new(0.1, 1.26, -1.4), Vector3.new(-0.3, 1.2, 1.4), Vector3.new(0.7, 1.15, -0.9) } do
		s:box("Spot", Vector3.new(0.42, 0.08, 0.42), Vector3.new(spot.X, y + spot.Y, spot.Z), skinDark)
	end
	s:mirror(function(side)
		s:box("Spot", Vector3.new(0.08, 0.36, 0.36), Vector3.new(side * 1.36, y + 0.5, 0.4), skinDark)
		s:box("Spot", Vector3.new(0.08, 0.3, 0.3), Vector3.new(side * 1.36, y + 0.1, 1.2), skinDark)
		s:roundBox("Flipper", Vector3.new(1.3, 0.26, 0.85), CFrame.new(side * 1.7, y - 0.55, -1) * CFrame.Angles(0, 0, math.rad(side * -28)), skinDark, 0.08, { anim = { kind = "Fin", hinge = Vector3.new(side * 1.3, y - 0.4, -1) } })
	end)

	-- Tail stock and flukes sway together.
	local tailAnim = { kind = "Tail", hinge = Vector3.new(0, y, 1.8) }
	s:roundBox("Tail", Vector3.new(1.7, 1.6, 1.4), Vector3.new(0, y + 0.2, 2.4), skin, 0.3, { anim = tailAnim })
	s:roundBox("Tail", Vector3.new(1, 1, 1.2), Vector3.new(0, y + 0.45, 3.4), skin, 0.2, { anim = tailAnim })
	s:mirror(function(side)
		s:roundBox("TailFluke", Vector3.new(1.4, 0.24, 0.9), CFrame.new(side * 0.75, y + 0.55, 4.2) * CFrame.Angles(0, math.rad(side * -25), 0), skinDark, 0.08, { anim = tailAnim })
	end)

	s:eyes({ center = Vector3.new(0, y + 0.35, -3.02), spacing = 1.15, size = Vector2.new(0.44, 0.58) })
	Anatomy.blush(s, Vector3.new(0, y - 0.08, -3.02), 1.75)
	Anatomy.smile(s, Vector3.new(0, y - 0.3, -3.02), 0.3, DARK)

	-- Spiral tusk: alternating bands read as a twist.
	local tuskPoints, tuskWidths, tuskColors = {}, {}, {}
	for index = 0, 6 do
		local t = index / 6
		table.insert(tuskPoints, Vector3.new(0, y + 0.6 + t * 1.1, -2.95 - t * 3.1))
		table.insert(tuskWidths, 0.46 - t * 0.34)
		table.insert(tuskColors, if index % 2 == 0 then tusk else tuskDark)
	end
	s:group("Headgear", function()
		s:chain("Tusk", tuskPoints, tuskWidths, tuskColors)
	end)
	s:group("Aura", function()
		s:emit("Bubbles", Vector3.new(0, y + 1.4, 0), "sparkle", { color = rgb(190, 235, 255), rate = 2 })
	end)

	s:socket("Headgear", Vector3.new(0, y + 1.2, -2.2), 2.5, { "Head", "Body" })
	s:socket("Wings", Vector3.new(1.15, y + 0.3, -0.2), 3.6)
	s:socket("Back", Vector3.new(0, y + 1.25, 0.1), 3.6)
	s:socket("Aura", Vector3.new(0, y, 0), 3.6)
end

function Epic.Peacock(s)
	local blue = rgb(32, 108, 218)
	local teal = rgb(20, 170, 172)
	local green = rgb(44, 168, 96)
	local greenDark = rgb(28, 124, 76)
	local gold = rgb(245, 196, 64)
	local spotBlue = rgb(28, 58, 160)
	local beak = rgb(232, 204, 156)
	local legColor = rgb(150, 130, 120)

	s:mirror(function(side)
		s:box("Leg", Vector3.new(0.28, 1.4, 0.28), Vector3.new(side * 0.45, 0.8, 0), legColor)
		s:box("Foot", Vector3.new(0.5, 0.14, 0.75), Vector3.new(side * 0.45, 0.07, -0.12), legColor)
	end)
	s:roundBox("Body", Vector3.new(2, 2, 2.6), Vector3.new(0, 2.4, 0.15), blue, 0.35)
	s:roundBox("Chest", Vector3.new(1.7, 1.8, 1), Vector3.new(0, 2.6, -1), blue, 0.3)
	s:mirror(function(side)
		s:roundBox("Wing", Vector3.new(0.36, 1.4, 2.1), CFrame.new(side * 1.05, 2.5, 0.35) * CFrame.Angles(math.rad(-8), 0, 0), teal, 0.1)
		s:box("Wing", Vector3.new(0.38, 0.6, 0.9), Vector3.new(side * 1.06, 2.05, 1.2), greenDark)
	end)

	s:chain("Neck", { Vector3.new(0, 3, -1), Vector3.new(0, 4, -1.25), Vector3.new(0, 4.6, -1.2) }, { 1, 0.82, 0.78 }, blue)
	s:roundBox("Head", Vector3.new(1.4, 1.3, 1.4), Vector3.new(0, 5.05, -1.25), blue, 0.25)
	s:mirror(function(side)
		s:box("FaceStripe", Vector3.new(0.18, 0.1, 0.06), Vector3.new(side * 0.52, 5.36, -1.96), rgb(250, 250, 255))
	end)
	s:eyes({ center = Vector3.new(0, 5.12, -1.96), spacing = 0.64, size = Vector2.new(0.3, 0.4) })
	s:box("Beak", Vector3.new(0.34, 0.26, 0.4), Vector3.new(0, 4.82, -2.1), beak)
	s:box("Beak", Vector3.new(0.2, 0.16, 0.24), Vector3.new(0, 4.76, -2.36), beak)
	s:group("Headgear", function()
		for index = -1, 1 do
			s:piece(function()
				local tip = Vector3.new(index * 0.38, 6.35, -1.05)
				s:beam("Crest", Vector3.new(index * 0.18, 5.62, -1.2), tip, 0.08, greenDark)
				s:ball("CrestTip", 0.28, tip, teal, { material = Enum.Material.Neon })
			end)
		end
	end)

	-- The fan: two rows of feathers radiating from the rump, leaning back.
	local center = Vector3.new(0, 2.7, 1.55)
	local lean = math.rad(18)
	local normal = Vector3.new(0, -math.sin(lean), math.cos(lean))
	local function feather(angle: number, radius: number, width: number, color: Color3, withSpot: boolean)
		local flat = Vector3.new(math.sin(angle), math.cos(angle), 0)
		local direction = Vector3.new(flat.X, flat.Y * math.cos(lean), flat.Y * math.sin(lean))
		local from = center + direction * 0.5
		local to = center + direction * radius
		s:beam("Feather", from, to, Vector2.new(width, 0.12), color, nil, normal)
		if withSpot then
			local spot = center + direction * (radius - 0.42)
			-- On the front face of the fan (local -Y points forward).
			local frame = CFrame.lookAt(spot, spot + direction, normal) * CFrame.new(0, -0.06, 0)
			s:box("FeatherEye", Vector3.new(0.62, 0.06, 0.62), frame, gold)
			s:box("FeatherEye", Vector3.new(0.42, 0.08, 0.42), frame, teal)
			s:box("FeatherEye", Vector3.new(0.22, 0.1, 0.22), frame, spotBlue)
		end
	end
	s:group("Tail", function()
		s:roundBox("FanBase", Vector3.new(1.3, 1.1, 0.7), center, greenDark, 0.2)
		for index = 0, 10 do
			local angle = math.rad(-84 + index * 16.8)
			feather(angle, 3.5 + 0.6 * math.cos(angle), 0.7, green, true)
		end
		for index = 0, 8 do
			local angle = math.rad(-76 + index * 19)
			feather(angle, 2.3 + 0.35 * math.cos(angle), 0.6, teal, false)
		end
	end)

	s:socket("Headgear", Vector3.new(0, 5.7, -1.25), 1.4)
	s:socket("Wings", Vector3.new(0.85, 2.9, 0.1), 2.6)
	s:socket("Tail", Vector3.new(0, 2.7, 1.3), 2)
	s:socket("Back", Vector3.new(0, 3.4, 0.4), 2.6)
	s:socket("Aura", Vector3.new(0, 2.6, 0), 2.6)
end

function Epic.Triceratops(s)
	local skin = rgb(236, 152, 72)
	local skinDark = rgb(196, 108, 52)
	local belly = rgb(252, 226, 172)
	local frill = rgb(72, 166, 142)
	local frillSpot = rgb(255, 222, 92)
	local horn = rgb(252, 242, 218)
	local beak = rgb(112, 96, 88)

	s:mirror(function(side)
		Anatomy.leg(s, Vector3.new(side * 1, 1.6, -1.2), 1, skin, skinDark)
		Anatomy.leg(s, Vector3.new(side * 1.1, 1.6, 1.5), 1.05, skin, skinDark)
	end)
	s:roundBox("Body", Vector3.new(3, 2.4, 4.4), Vector3.new(0, 2.7, 0.2), skin, 0.4)
	s:box("Belly", Vector3.new(2.3, 0.1, 3.4), Vector3.new(0, 1.48, 0.3), belly)
	for _, z in { -0.9, 0.2, 1.3 } do
		s:box("Stripe", Vector3.new(2.2, 0.1, 0.45), Vector3.new(0, 3.92, z), skinDark)
		s:mirror(function(side)
			s:box("Stripe", Vector3.new(0.1, 0.9, 0.45), Vector3.new(side * 1.5, 3.3, z), skinDark)
		end)
	end

	-- Head with frill, horns and beak.
	s:roundBox("Head", Vector3.new(2.4, 2, 2.2), Vector3.new(0, 3, -2.6), skin, 0.35)
	local frillFrame = CFrame.new(0, 4.05, -1.55) * CFrame.Angles(math.rad(-22), 0, 0)
	s:roundBox("Frill", Vector3.new(3.9, 2.8, 0.45), frillFrame, frill, 0.18)
	for index = -3, 3 do
		local angle = index / 3 * math.rad(75)
		s:ball("FrillKnob", 0.42, frillFrame * CFrame.new(math.sin(angle) * 1.95, 0.25 + math.cos(angle) * 1.25, 0), horn)
	end
	for _, offset in { Vector3.new(-1, 0.5, -0.24), Vector3.new(1, 0.5, -0.24), Vector3.new(0, 0.95, -0.24) } do
		s:box("FrillSpot", Vector3.new(0.55, 0.55, 0.06), frillFrame * CFrame.new(offset), frillSpot)
	end
	s:roundBox("Snout", Vector3.new(1.3, 1.1, 0.9), Vector3.new(0, 2.62, -3.95), skin, 0.2)
	s:box("Beak", Vector3.new(0.9, 0.55, 0.45), Vector3.new(0, 2.3, -4.45), beak)
	s:group("Headgear", function()
		s:mirror(function(side)
			s:chain("Horn", { Vector3.new(side * 0.62, 3.75, -3), Vector3.new(side * 0.72, 4.3, -3.75), Vector3.new(side * 0.78, 4.7, -4.5) }, { 0.38, 0.26, 0.1 }, horn)
		end)
		s:chain("Horn", { Vector3.new(0, 3.05, -4.3), Vector3.new(0, 3.55, -4.62) }, { 0.32, 0.1 }, horn)
	end)
	s:eyes({ center = Vector3.new(0, 3.3, -3.72), spacing = 1.3, size = Vector2.new(0.42, 0.54) })
	Anatomy.blush(s, Vector3.new(0, 2.9, -3.72), 1.8)

	s:group("Tail", function()
		Anatomy.tail(s, { Vector3.new(0, 2.8, 2.3), Vector3.new(0, 2.5, 3.5), Vector3.new(0, 2, 4.5) }, { 1.3, 0.8, 0.35 }, skin)
	end)

	s:socket("Headgear", Vector3.new(0, 4, -2.6), 2.4, { "Head", "Snout" })
	s:socket("Wings", Vector3.new(1.25, 3.4, -0.5), 4.4)
	s:socket("Tail", Vector3.new(0, 2.8, 2.3), 2.4)
	s:socket("Back", Vector3.new(0, 3.9, 0.4), 4.4, { "Body", "Stripe" })
	s:socket("Aura", Vector3.new(0, 3, 0), 4.4)
end

function Epic.SpiritStag(s)
	local fur = rgb(242, 238, 255)
	local furShade = rgb(208, 198, 242)
	local glow = rgb(110, 240, 255)
	local hoof = rgb(150, 128, 205)
	local white = Color3.new(1, 1, 1)
	local neon = { material = Enum.Material.Neon }

	s:mirror(function(side)
		Anatomy.leg(s, Vector3.new(side * 0.6, 2.2, -1.1), 0.5, fur, hoof, { hoof = true })
		Anatomy.leg(s, Vector3.new(side * 0.65, 2.2, 1.2), 0.55, fur, hoof, { hoof = true })
	end)
	s:roundBox("Body", Vector3.new(1.9, 1.8, 3.4), Vector3.new(0, 2.95, 0.1), fur, 0.3)
	s:roundBox("Chest", Vector3.new(1.6, 1.5, 0.9), Vector3.new(0, 3.1, -1.5), white, 0.25)
	s:box("Belly", Vector3.new(1.4, 0.1, 2.6), Vector3.new(0, 2.04, 0.2), furShade)
	for _, spot in { Vector3.new(-0.45, 3.86, -0.2), Vector3.new(0.4, 3.86, 0.5), Vector3.new(-0.2, 3.86, 1.2), Vector3.new(0.5, 3.86, -0.9) } do
		s:box("GlowSpot", Vector3.new(0.26, 0.06, 0.26), spot, glow, neon)
	end
	s:mirror(function(side)
		s:box("GlowSpot", Vector3.new(0.06, 0.22, 0.22), Vector3.new(side * 0.96, 3.3, 0.7), glow, neon)
		s:box("GlowSpot", Vector3.new(0.06, 0.18, 0.18), Vector3.new(side * 0.96, 3, 1.3), glow, neon)
	end)

	s:chain("Neck", { Vector3.new(0, 3.4, -1.3), Vector3.new(0, 4.45, -1.7) }, { 0.95, 0.8 }, fur)
	s:roundBox("Head", Vector3.new(1.5, 1.4, 1.5), Vector3.new(0, 4.85, -1.9), fur, 0.25)
	s:roundBox("Muzzle", Vector3.new(0.92, 0.66, 0.62), Vector3.new(0, 4.56, -2.78), white, 0.12)
	s:box("Nose", Vector3.new(0.32, 0.2, 0.12), Vector3.new(0, 4.76, -3.1), rgb(120, 100, 150))
	s:eyes({ center = Vector3.new(0, 5.05, -2.66), spacing = 0.8, size = Vector2.new(0.36, 0.48) })
	Anatomy.blush(s, Vector3.new(0, 4.72, -2.66), 1.15, rgb(200, 170, 255))
	s:mirror(function(side)
		local earFrame = CFrame.new(side * 0.98, 5.25, -1.8) * CFrame.Angles(0, 0, math.rad(side * 22))
		s:roundBox("Ear", Vector3.new(0.8, 0.34, 0.3), earFrame, fur, 0.08)
		s:box("EarInner", Vector3.new(0.5, 0.18, 0.06), earFrame * CFrame.new(0, 0, -0.16), furShade)
	end)

	-- Glowing antlers with two tines each.
	s:group("Headgear", function()
		s:mirror(function(side)
			s:piece(function()
				local antler = { material = Enum.Material.Neon, transparency = 0.05 }
				local base, mid, top = Vector3.new(side * 0.42, 5.5, -1.8), Vector3.new(side * 0.8, 6.4, -1.6), Vector3.new(side * 1.02, 7.2, -1.3)
				s:chain("Antler", { base, mid, top }, { 0.22, 0.18, 0.14 }, glow, antler)
				s:beam("Antler", mid, Vector3.new(side * 1.45, 6.85, -2.05), 0.14, glow, antler)
				s:beam("Antler", Vector3.new(side * 0.95, 6.95, -1.4), Vector3.new(side * 1.6, 7.45, -1.25), 0.12, glow, antler)
			end)
		end)
		s:light(Vector3.new(0, 6.6, -1.5), glow, 9, 1.2)
	end)
	s:group("Tail", function()
		Anatomy.tail(s, { Vector3.new(0, 3.4, 1.8), Vector3.new(0, 3.7, 2.2) }, { 0.55, 0.45 }, white)
	end)
	s:group("Aura", function()
		s:emit("Spirit", Vector3.new(0, 4, 0), "sparkle", { color = glow, rate = 5, size = 0.35 })
	end)

	s:socket("Headgear", Vector3.new(0, 5.55, -1.9), 1.5)
	s:socket("Wings", Vector3.new(0.75, 3.5, -0.2), 3.4)
	s:socket("Tail", Vector3.new(0, 3.4, 1.8), 1.8)
	s:socket("Back", Vector3.new(0, 3.85, 0.3), 3.4, { "Body", "GlowSpot" })
	s:socket("Aura", Vector3.new(0, 3.5, 0), 3.4)
end

function Epic.DiscoLlama(s)
	local wool = rgb(252, 244, 230)
	local woolShade = rgb(232, 216, 196)
	local hoof = rgb(96, 74, 74)
	local pink = rgb(255, 78, 170)
	local gold = rgb(255, 205, 60)
	local metal = { material = Enum.Material.Metal, reflectance = 0.25 }
	local mirrorBall = { material = Enum.Material.Metal, reflectance = 0.5 }

	s:mirror(function(side)
		Anatomy.leg(s, Vector3.new(side * 0.62, 1.9, -1), 0.55, wool, hoof, { hoof = true })
		Anatomy.leg(s, Vector3.new(side * 0.66, 1.9, 1.1), 0.58, wool, hoof, { hoof = true })
	end)
	s:roundBox("Body", Vector3.new(2.1, 1.9, 3.2), Vector3.new(0, 2.8, 0.1), wool, 0.35)
	for _, puff in { Vector3.new(-0.5, 3.8, -0.9), Vector3.new(0.45, 3.85, 1.3), Vector3.new(0, 3.85, 1.45), Vector3.new(-0.7, 2.4, 1.4), Vector3.new(0.75, 2.3, -0.9) } do
		s:roundBox("Wool", Vector3.new(0.8, 0.7, 0.8), puff, wool, 0.15)
	end

	-- Party blanket with neon stripes.
	s:box("Blanket", Vector3.new(2.2, 1.1, 1.7), Vector3.new(0, 3.28, 0.25), pink)
	for index, color in { rgb(90, 240, 255), rgb(255, 240, 70), rgb(140, 255, 120) } do
		s:box("BlanketStripe", Vector3.new(2.24, 0.12, 1.74), Vector3.new(0, 2.85 + index * 0.24, 0.25), color, { material = Enum.Material.Neon })
	end

	s:chain("Neck", { Vector3.new(0, 3.3, -1.15), Vector3.new(0, 4.6, -1.45), Vector3.new(0, 5.3, -1.5) }, { 0.95, 0.85, 0.8 }, wool)
	s:roundBox("Collar", Vector3.new(1.3, 0.6, 1.2), Vector3.new(0, 3.95, -1.3), woolShade, 0.15)
	s:box("Chain", Vector3.new(1.06, 0.16, 1), Vector3.new(0, 4.45, -1.4), gold, metal)
	s:box("Medallion", Vector3.new(0.4, 0.4, 0.1), Vector3.new(0, 4.15, -1.95), gold, metal)

	s:roundBox("Head", Vector3.new(1.3, 1.25, 1.4), Vector3.new(0, 5.6, -1.6), wool, 0.22)
	s:roundBox("Snout", Vector3.new(0.85, 0.62, 0.6), Vector3.new(0, 5.3, -2.45), woolShade, 0.12)
	s:box("Nose", Vector3.new(0.3, 0.12, 0.06), Vector3.new(0, 5.45, -2.76), hoof)
	Anatomy.smile(s, Vector3.new(0, 5.18, -2.76), 0.34, hoof)
	-- Sunglasses with a neon rim.
	s:box("Glasses", Vector3.new(1.36, 0.08, 0.08), Vector3.new(0, 5.98, -2.34), rgb(30, 30, 40))
	s:mirror(function(side)
		s:box("GlassesRim", Vector3.new(0.6, 0.44, 0.05), Vector3.new(side * 0.34, 5.82, -2.33), pink, { material = Enum.Material.Neon, tag = "Eye" })
		s:box("GlassesLens", Vector3.new(0.5, 0.34, 0.06), Vector3.new(side * 0.34, 5.82, -2.36), rgb(25, 25, 35), { tag = "Eye", reflectance = 0.3 })
		s:roundBox("Ear", Vector3.new(0.3, 0.85, 0.26), CFrame.new(side * 0.45, 6.55, -1.5) * CFrame.Angles(0, 0, math.rad(side * -12)), wool, 0.06)
	end)
	s:roundBox("Tuft", Vector3.new(0.8, 0.4, 0.8), Vector3.new(0, 6.3, -1.55), wool, 0.12)

	-- Disco ball hat.
	s:group("Headgear", function()
		local ballCenter = Vector3.new(0, 7.05, -1.55)
		-- Faceted like a real mirror ball (and like the rest of the blocky world).
		s:box("DiscoBall", Vector3.new(0.95, 0.95, 0.95), CFrame.new(ballCenter) * CFrame.Angles(0, math.rad(45), 0), rgb(215, 222, 236), mirrorBall)
		s:box("DiscoBall", Vector3.new(0.95, 0.95, 0.95), CFrame.new(ballCenter) * CFrame.Angles(math.rad(45), 0, 0), rgb(200, 210, 228), mirrorBall)
		s:box("DiscoBall", Vector3.new(1.05, 0.7, 1.05), ballCenter, rgb(230, 236, 246), mirrorBall)
		for index, color in { rgb(255, 80, 200), rgb(90, 240, 255), rgb(255, 240, 70), rgb(140, 255, 120), rgb(255, 80, 200), rgb(90, 240, 255) } do
			local angle = index / 6 * math.pi * 2
			local tile = ballCenter + Vector3.new(math.cos(angle) * 0.5, ((index % 3) - 1) * 0.22, math.sin(angle) * 0.5)
			s:box("DiscoTile", Vector3.new(0.18, 0.18, 0.18), CFrame.lookAt(tile, ballCenter), color, { material = Enum.Material.Neon })
		end
		s:emit("Disco", Vector3.new(0, 6.95, -1.55), "sparkle", {
			color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, rgb(255, 80, 200)),
				ColorSequenceKeypoint.new(0.5, rgb(90, 240, 255)),
				ColorSequenceKeypoint.new(1, rgb(255, 240, 70)),
			}),
			rate = 8,
			size = 0.4,
		})
	end)
	s:group("Tail", function()
		Anatomy.tail(s, { Vector3.new(0, 3.4, 1.7), Vector3.new(0, 3.6, 2.1) }, { 0.6, 0.55 }, wool)
	end)

	s:socket("Headgear", Vector3.new(0, 6.22, -1.6), 1.3, { "Head", "Tuft" })
	s:socket("Wings", Vector3.new(0.85, 3.2, -0.2), 3.2)
	s:socket("Tail", Vector3.new(0, 3.4, 1.7), 1.9)
	s:socket("Back", Vector3.new(0, 3.83, 0.3), 3.2, { "Body", "Blanket", "BlanketStripe", "Wool" })
	s:socket("Aura", Vector3.new(0, 3, 0), 3.2)
end

return table.freeze(Epic)
