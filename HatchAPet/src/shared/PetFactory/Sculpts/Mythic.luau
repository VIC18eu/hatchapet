--[[
	Mythic sculpts: legendary beasts with a glowing power of their own (lightning, sails,
	rockets, magic), ~7-8 studs tall.
]]

local Anatomy = require(script.Parent.Anatomy)

local function rgb(red: number, green: number, blue: number): Color3
	return Color3.fromRGB(red, green, blue)
end

local DARK = rgb(40, 36, 46)
local WHITE = Color3.new(1, 1, 1)
local NEON = { material = Enum.Material.Neon }

local Mythic = {}

function Mythic.ThunderBison(s)
	local fur = rgb(118, 78, 52)
	local mane = rgb(72, 50, 38)
	local muzzle = rgb(160, 120, 88)
	local horn = rgb(238, 228, 204)
	local bolt = rgb(255, 230, 60)
	local spark = rgb(110, 200, 255)
	s:setScale(1.2)

	s:mirror(function(side)
		Anatomy.leg(s, Vector3.new(side * 0.95, 2, -1.25), 0.85, mane, DARK, { hoof = true })
		Anatomy.leg(s, Vector3.new(side * 0.95, 2, 1.7), 0.8, fur, DARK, { hoof = true })
	end)
	s:roundBox("Body", Vector3.new(2.9, 2.3, 4.4), Vector3.new(0, 3.1, 0.5), fur, 0.4)
	-- Huge shaggy hump over the shoulders.
	s:roundBox("Hump", Vector3.new(3.4, 3, 2.6), Vector3.new(0, 4, -0.9), mane, 0.5)
	s:roundBox("Hump", Vector3.new(2.6, 1, 2), Vector3.new(0, 5.6, -0.6), mane, 0.3)
	s:mirror(function(side)
		for index = 0, 3 do
			s:box("Shag", Vector3.new(0.3, 0.8, 0.5), Vector3.new(side * 1.62, 2.65 - (index % 2) * 0.12, -1.8 + index * 0.55), mane)
		end
	end)

	-- Head held low, with a fluffy fringe and a beard.
	s:roundBox("Head", Vector3.new(2.2, 1.9, 1.6), Vector3.new(0, 3.7, -2.7), fur, 0.35)
	s:roundBox("Fringe", Vector3.new(2, 0.9, 1.2), Vector3.new(0, 4.75, -2.75), mane, 0.25)
	s:roundBox("Beard", Vector3.new(1.3, 0.9, 0.8), Vector3.new(0, 2.6, -3), mane, 0.2)
	s:roundBox("Muzzle", Vector3.new(1.6, 0.9, 0.5), Vector3.new(0, 3.2, -3.6), muzzle, 0.15)
	s:mirror(function(side)
		s:box("Nostril", Vector3.new(0.2, 0.14, 0.05), Vector3.new(side * 0.32, 3.38, -3.86), DARK)
	end)
	Anatomy.smile(s, Vector3.new(0, 3.0, -3.86), 0.4, DARK)
	s:eyes({ center = Vector3.new(0, 4.1, -3.52), spacing = 1.15, size = Vector2.new(0.4, 0.52), color = rgb(30, 70, 160) })
	Anatomy.blush(s, Vector3.new(0, 3.65, -3.52), 1.75)

	-- Curved horns with electric tips.
	s:group("Headgear", function()
		s:mirror(function(side)
			s:piece(function()
				s:chain("Horn", {
					Vector3.new(side * 0.95, 4.4, -2.7),
					Vector3.new(side * 1.65, 4.55, -2.75),
					Vector3.new(side * 2.0, 5.1, -2.85),
					Vector3.new(side * 1.85, 5.7, -2.95),
				}, { 0.5, 0.42, 0.32, 0.22 }, horn)
				s:box("HornTip", Vector3.new(0.22, 0.4, 0.22), Vector3.new(side * 1.8, 5.95, -2.97), spark, NEON)
			end)
		end)
	end)
	s:mirror(function(side)
		s:roundBox("Ear", Vector3.new(0.5, 0.35, 0.4), Vector3.new(side * 1.2, 4.05, -2.4), fur, 0.08)
	end)

	-- Glowing lightning bolts on both flanks.
	s:mirror(function(side)
		local x = side * 1.47
		s:chain("Bolt", {
			Vector3.new(x, 4.05, 0.7),
			Vector3.new(x, 3.0, 1.35),
			Vector3.new(x, 3.45, 1.65),
			Vector3.new(x, 2.2, 2.5),
		}, { Vector2.new(0.08, 0.4), Vector2.new(0.08, 0.4), Vector2.new(0.08, 0.34), Vector2.new(0.08, 0.18) }, bolt, NEON)
	end)

	s:group("Tail", function()
		Anatomy.tail(s, {
			Vector3.new(0, 3.7, 2.7),
			Vector3.new(0, 3.2, 3.1),
			Vector3.new(0, 2.6, 3.2),
		}, { 0.3, 0.26, 0.24 }, fur, { size = Vector3.new(0.5, 0.7, 0.5), color = spark, material = Enum.Material.Neon })
	end)

	s:group("Aura", function()
		s:emit("Sparks", Vector3.new(0, 5, -0.5), "sparkle", { color = spark, rate = 9, size = 0.5 })
		s:emit("Bolts", Vector3.new(0, 5.8, -0.6), "stars", { color = bolt, rate = 3, size = 0.6 })
		s:light(Vector3.new(0, 5, -1), spark, 10, 1.4)
	end)

	s:socket("Headgear", Vector3.new(0, 4.65, -2.7), 2.2, { "Head", "Fringe" })
	s:socket("Wings", Vector3.new(1.3, 4.3, 0.2), 4.4)
	s:socket("Tail", Vector3.new(0, 3.7, 2.6), 2.3)
	s:socket("Back", Vector3.new(0, 6.1, -0.6), 4.4, { "Body", "Hump" })
	s:socket("Aura", Vector3.new(0, 4, 0), 4.4)
end

function Mythic.Kraken(s)
	local skin = rgb(146, 70, 196)
	local skinLight = rgb(196, 140, 240)
	local skinDark = rgb(104, 46, 150)
	local glow = rgb(90, 240, 230)
	local y = 3.4
	s:setFloating(true)
	s:setScale(1.2)

	-- Tall mantle and round face.
	s:roundBox("Mantle", Vector3.new(3.2, 3.2, 3), Vector3.new(0, y + 0.7, 0.4), skin, 0.55)
	s:roundBox("Mantle", Vector3.new(2.4, 1.1, 2.2), Vector3.new(0, y + 2.6, 0.6), skin, 0.35)
	s:roundBox("Face", Vector3.new(2.9, 2, 0.4), Vector3.new(0, y + 0.3, -1.15), skinLight, 0.15)
	s:roundBox("Skirt", Vector3.new(3, 1, 2.8), Vector3.new(0, y - 1.1, 0.3), skinDark, 0.3)
	s:mirror(function(side)
		s:wedge("Fin", Vector3.new(0.25, 1.2, 1.4), CFrame.new(side * 1.55, y + 2.4, 1) * CFrame.Angles(0, 0, math.rad(side * -25)), skinDark)
	end)
	-- Glowing freckles.
	for _, spot in { Vector3.new(-0.95, 1.55, 0), Vector3.new(0.2, 1.62, 0), Vector3.new(1.0, 1.5, 0) } do
		s:box("Freckle", Vector3.new(0.3, 0.3, 0.08), Vector3.new(spot.X, y + spot.Y, -1.1), glow, NEON)
	end
	s:mirror(function(side)
		for index = 0, 2 do
			s:box("Freckle", Vector3.new(0.08, 0.3, 0.3), Vector3.new(side * 1.61, y + 0.4 + index * 0.65, -0.2 + index * 0.55), glow, NEON)
		end
	end)

	s:eyes({ center = Vector3.new(0, y + 0.55, -1.36), spacing = 1.45, size = Vector2.new(0.58, 0.74) })
	Anatomy.blush(s, Vector3.new(0, y - 0.05, -1.36), 2.2)
	Anatomy.smile(s, Vector3.new(0, y - 0.15, -1.36), 0.42, skinDark)

	-- Eight curling tentacles with pale suckers.
	for index = 0, 7 do
		local angle = math.rad(22.5 + index * 45)
		local dir = Vector3.new(math.sin(angle), 0, -math.cos(angle))
		local base = Vector3.new(0, y - 1.4, 0.3) + dir * 0.9
		local points = {
			base,
			base + dir * 0.9 + Vector3.new(0, -0.8, 0),
			base + dir * 1.7 + Vector3.new(0, -1.25, 0),
			base + dir * 2.35 + Vector3.new(0, -1.0, 0),
			base + dir * 2.6 + Vector3.new(0, -0.35, 0),
		}
		Anatomy.tail(s, points, { 0.85, 0.72, 0.56, 0.42, 0.26 }, { skin, skin, skinDark, skinDark })
		for step = 2, 3 do
			s:box("Sucker", Vector3.new(0.26, 0.08, 0.26), points[step] + Vector3.new(0, -0.38 + step * 0.06, 0), skinLight, { anim = { kind = "Tail", hinge = base } })
		end
	end

	s:group("Aura", function()
		s:emit("Bubbles", Vector3.new(0, y + 2, 0.3), "sparkle", { color = rgb(170, 225, 255), rate = 5, size = 0.45 })
		s:light(Vector3.new(0, y + 1, -1.2), glow, 9, 1.2)
	end)

	s:socket("Headgear", Vector3.new(0, y + 3.15, 0.6), 2.4, { "Mantle" })
	s:socket("Wings", Vector3.new(1.3, y + 1, 0.6), 3)
	s:socket("Aura", Vector3.new(0, y + 0.7, 0.4), 3)
end

function Mythic.Griffin(s)
	local fur = rgb(214, 168, 98)
	local furDark = rgb(170, 122, 64)
	local feather = rgb(252, 250, 244)
	local wingA = rgb(150, 98, 58)
	local wingB = rgb(118, 74, 44)
	local wingC = rgb(246, 236, 210)
	local gold = rgb(255, 196, 50)
	s:setScale(1.18)

	-- Eagle front legs (feathered thighs, golden talons) and lion hind legs.
	s:mirror(function(side)
		Anatomy.leg(s, Vector3.new(side * 0.8, 2.1, -1.3), 0.55, gold, rgb(220, 160, 30), { toes = DARK })
		s:roundBox("Feathers", Vector3.new(0.9, 1, 0.9), Vector3.new(side * 0.8, 1.85, -1.3), feather, 0.15)
		s:roundBox("Haunch", Vector3.new(0.9, 1.5, 1.7), Vector3.new(side * 1.05, 2.7, 1.5), fur, 0.25)
		Anatomy.leg(s, Vector3.new(side * 0.95, 2.1, 1.6), 0.75, fur, furDark)
	end)
	s:roundBox("Body", Vector3.new(2.4, 2.1, 4), Vector3.new(0, 3.05, 0.4), fur, 0.35)
	s:roundBox("Chest", Vector3.new(2.3, 2.4, 1.5), Vector3.new(0, 3.5, -1.3), feather, 0.35)

	-- Eagle head with a hooked golden beak.
	s:chain("Neck", { Vector3.new(0, 3.9, -1.3), Vector3.new(0, 4.8, -1.8) }, { 1.5, 1.3 }, feather)
	s:roundBox("Head", Vector3.new(1.8, 1.7, 1.8), Vector3.new(0, 5.3, -2.05), feather, 0.3)
	s:box("Beak", Vector3.new(0.75, 0.55, 0.65), Vector3.new(0, 5.05, -3.2), gold)
	s:box("Beak", Vector3.new(0.55, 0.4, 0.35), Vector3.new(0, 4.8, -3.5), rgb(230, 160, 30))
	s:box("Beak", Vector3.new(0.6, 0.25, 0.4), Vector3.new(0, 4.72, -3.05), rgb(230, 160, 30))
	s:eyes({ center = Vector3.new(0, 5.5, -2.96), spacing = 1.0, size = Vector2.new(0.38, 0.5) })
	s:mirror(function(side)
		s:box("Brow", Vector3.new(0.5, 0.16, 0.1), CFrame.new(side * 0.5, 5.86, -2.98) * CFrame.Angles(0, 0, math.rad(side * -12)), rgb(200, 190, 170))
		-- Feather tufts like ears.
		s:wedge("Tuft", Vector3.new(0.3, 0.8, 0.7), CFrame.new(side * 0.62, 6.35, -1.6) * CFrame.Angles(math.rad(-20), 0, 0), feather)
	end)
	Anatomy.blush(s, Vector3.new(0, 5.12, -2.96), 1.4)

	-- Big feathered wings.
	s:group("Wings", function()
		s:mirror(function(side)
			Anatomy.featherWing(s, side, Vector3.new(side * 1.0, 4.2, -0.3), 3.8, 2.5, { wingA, wingB, wingC }, { lift = 35, sweep = 14 })
		end)
	end)

	s:group("Tail", function()
		Anatomy.tail(s, {
			Vector3.new(0, 3.5, 2.4),
			Vector3.new(0, 3.7, 3.3),
			Vector3.new(0, 4.3, 3.9),
			Vector3.new(0, 5, 4.05),
		}, { 0.36, 0.32, 0.3, 0.28 }, fur, { size = Vector3.new(0.75, 0.85, 0.75), color = wingB })
	end)

	s:group("Aura", function()
		s:emit("Feathers", Vector3.new(0, 4.6, 0), "sparkle", { color = rgb(255, 230, 150), rate = 6, size = 0.45 })
		s:light(Vector3.new(0, 5.5, -2), gold, 8, 1)
	end)

	s:socket("Headgear", Vector3.new(0, 6.15, -2.05), 1.8)
	s:socket("Wings", Vector3.new(1, 4.2, -0.3), 4)
	s:socket("Tail", Vector3.new(0, 3.5, 2.4), 2.1)
	s:socket("Back", Vector3.new(0, 4.1, 0.8), 4)
	s:socket("Aura", Vector3.new(0, 3.5, 0), 4)
end

function Mythic.Spinosaurus(s)
	local skin = rgb(52, 150, 168)
	local skinDark = rgb(34, 104, 124)
	local belly = rgb(170, 224, 222)
	local sail = { rgb(255, 196, 70), rgb(255, 150, 50), rgb(255, 104, 50), rgb(230, 66, 70) }
	s:setScale(1.2)

	s:mirror(function(side)
		s:roundBox("Thigh", Vector3.new(1.15, 1.9, 1.7), Vector3.new(side * 1.05, 2.4, 0.7), skin, 0.3)
		Anatomy.leg(s, Vector3.new(side * 1.05, 1.6, 0.5), 0.8, skin, skinDark, { toes = WHITE })
		-- Small clawed arms.
		s:beam("Arm", Vector3.new(side * 1.05, 3.7, -1.1), Vector3.new(side * 1.15, 3.1, -1.6), 0.36, skin)
		s:box("Claw", Vector3.new(0.3, 0.2, 0.2), Vector3.new(side * 1.15, 2.98, -1.72), WHITE)
	end)
	local bodyFrame = CFrame.new(0, 3.5, 0.5) * CFrame.Angles(math.rad(-14), 0, 0)
	s:roundBox("Body", Vector3.new(2.3, 2.4, 3.6), bodyFrame, skin, 0.4)
	s:roundBox("Belly", Vector3.new(1.7, 1.9, 0.4), bodyFrame * CFrame.new(0, -0.15, -1.7), belly, 0.15)

	-- Long crocodile-like head.
	s:roundBox("Neck", Vector3.new(1.5, 1.4, 1.4), Vector3.new(0, 4.7, -1.2), skin, 0.3)
	s:roundBox("Head", Vector3.new(1.7, 1.4, 1.8), Vector3.new(0, 5.3, -2.0), skin, 0.3)
	s:roundBox("Snout", Vector3.new(1.1, 0.7, 2), Vector3.new(0, 4.95, -3.6), skin, 0.18)
	s:roundBox("Jaw", Vector3.new(1, 0.35, 2.2), Vector3.new(0, 4.5, -3.3), belly, 0.1)
	s:roundBox("NoseTip", Vector3.new(1.3, 0.8, 0.6), Vector3.new(0, 4.9, -4.55), skin, 0.15)
	s:box("Mouth", Vector3.new(1.02, 0.08, 2), Vector3.new(0, 4.62, -3.5), DARK)
	s:mirror(function(side)
		for index = 0, 3 do
			s:box("Tooth", Vector3.new(0.06, 0.18, 0.12), Vector3.new(side * 0.53, 4.53, -2.8 - index * 0.5), WHITE)
		end
		s:box("Nostril", Vector3.new(0.14, 0.1, 0.05), Vector3.new(side * 0.25, 5.15, -4.86), skinDark)
		s:roundBox("Brow", Vector3.new(0.55, 0.28, 0.6), Vector3.new(side * 0.55, 6.1, -2.5), skinDark, 0.08)
	end)
	s:eyes({ center = Vector3.new(0, 5.7, -2.91), spacing = 1.0, size = Vector2.new(0.38, 0.5) })
	Anatomy.blush(s, Vector3.new(0, 5.3, -2.91), 1.4)

	-- The great sail: tall ribs in a sunset gradient (each rib settles on its own when grafted).
	s:group("Back", function()
		local ribs = 9
		for index = 1, ribs do
			local t = (index - 1) / (ribs - 1)
			local height = 0.8 + math.sin(t * math.pi) * 2.6
			local z = -1.3 + t * 3.6
			local baseY = 4.65 - t * 0.9
			local color = sail[math.clamp(math.floor(height / 0.9) + 1, 1, #sail)]
			s:piece(function()
				s:box("Sail", Vector3.new(0.22, height, 0.46), Vector3.new(0, baseY + height / 2, z), color)
				s:box("SailRib", Vector3.new(0.3, height + 0.1, 0.1), Vector3.new(0, baseY + height / 2 + 0.05, z - 0.24), rgb(140, 50, 60))
			end)
		end
		s:emit("Spray", Vector3.new(0, 7, 0.5), "sparkle", { color = rgb(255, 190, 110), rate = 6, size = 0.45 })
		s:light(Vector3.new(0, 6.5, 0.5), sail[2], 9, 1)
	end)

	s:group("Tail", function()
		Anatomy.tail(s, {
			Vector3.new(0, 3.3, 2.2),
			Vector3.new(0, 2.9, 3.5),
			Vector3.new(0, 2.6, 4.7),
			Vector3.new(0, 2.6, 5.8),
		}, { 1.5, 1.1, 0.75, 0.4 }, skin)
		for index = 0, 3 do
			s:box("TailFin", Vector3.new(0.16, 0.6 - index * 0.1, 0.8), Vector3.new(0, 3.6 - index * 0.25, 3.2 + index * 0.9), sail[2], { anim = { kind = "Tail", hinge = Vector3.new(0, 3.3, 2.2) } })
		end
	end)

	s:socket("Headgear", Vector3.new(0, 6, -2), 1.7, { "Head", "Brow" })
	s:socket("Wings", Vector3.new(1, 4.1, 0.1), 3.6)
	s:socket("Tail", Vector3.new(0, 3.3, 2.2), 2.4)
	s:socket("Back", Vector3.new(0, 4.66, 0.2), 3.6, { "Body", "Neck" })
	s:socket("Aura", Vector3.new(0, 4, 0.3), 3.6)
end

function Mythic.Dragon(s)
	local scale = rgb(96, 64, 196)
	local scaleDark = rgb(64, 40, 140)
	local belly = rgb(255, 206, 96)
	local membrane = rgb(232, 90, 200)
	local horn = rgb(250, 238, 210)
	local magic = rgb(255, 130, 240)
	s:setScale(1.2)

	s:mirror(function(side)
		Anatomy.leg(s, Vector3.new(side * 0.85, 2, -1.2), 0.72, scale, scaleDark, { toes = WHITE })
		s:roundBox("Haunch", Vector3.new(0.9, 1.5, 1.7), Vector3.new(side * 1.05, 2.6, 1.5), scale, 0.25)
		Anatomy.leg(s, Vector3.new(side * 0.95, 2, 1.6), 0.78, scale, scaleDark, { toes = WHITE })
	end)
	s:roundBox("Body", Vector3.new(2.4, 2.2, 4.2), Vector3.new(0, 3, 0.4), scale, 0.4)
	s:roundBox("Chest", Vector3.new(1.8, 2, 0.5), Vector3.new(0, 3.1, -1.75), belly, 0.15)
	for index = 0, 3 do
		s:box("BellyPlate", Vector3.new(1.6, 0.12, 0.6), Vector3.new(0, 1.88, -0.9 + index * 0.75), belly)
	end

	-- Neck, head and horns.
	s:chain("Neck", { Vector3.new(0, 3.6, -1.4), Vector3.new(0, 4.4, -1.9), Vector3.new(0, 5.0, -2.2) }, { 1.3, 1.15, 1.05 }, scale)
	s:box("NeckPlate", Vector3.new(0.8, 1.6, 0.2), CFrame.new(0, 4.2, -2.3) * CFrame.Angles(math.rad(-25), 0, 0), belly)
	s:roundBox("Head", Vector3.new(1.9, 1.6, 1.8), Vector3.new(0, 5.45, -2.6), scale, 0.3)
	s:roundBox("Snout", Vector3.new(1.35, 0.95, 1.1), Vector3.new(0, 5.05, -3.8), scale, 0.2)
	s:box("Jaw", Vector3.new(1.2, 0.2, 1.0), Vector3.new(0, 4.6, -3.75), belly)
	s:mirror(function(side)
		s:box("Nostril", Vector3.new(0.16, 0.12, 0.05), Vector3.new(side * 0.3, 5.3, -4.36), scaleDark)
		s:box("Fang", Vector3.new(0.12, 0.2, 0.1), Vector3.new(side * 0.4, 4.52, -4.3), WHITE)
		s:wedge("Frill", Vector3.new(0.15, 0.7, 0.8), CFrame.new(side * 1.0, 5.6, -2.2) * CFrame.Angles(0, 0, math.rad(side * -35)), membrane)
	end)
	s:group("Headgear", function()
		s:mirror(function(side)
			s:chain("Horn", {
				Vector3.new(side * 0.6, 6.0, -2.3),
				Vector3.new(side * 0.75, 6.6, -1.8),
				Vector3.new(side * 0.8, 6.95, -1.1),
			}, { 0.4, 0.28, 0.14 }, horn)
		end)
	end)
	Anatomy.smile(s, Vector3.new(0, 4.82, -4.36), 0.36, scaleDark)
	s:eyes({ center = Vector3.new(0, 5.72, -3.51), spacing = 1.05, size = Vector2.new(0.4, 0.52), color = rgb(90, 20, 120) })
	Anatomy.blush(s, Vector3.new(0, 5.25, -3.51), 1.55)

	-- Spikes down the back.
	s:group("Back", function()
		for index = 0, 6 do
			s:roundBox("Spike", Vector3.new(0.25, 0.55 - index * 0.04, 0.5), Vector3.new(0, 4.3 - index * 0.12, -0.9 + index * 0.6), belly, 0.06)
		end
	end)

	-- Bat wings.
	s:group("Wings", function()
		s:mirror(function(side)
			Anatomy.membraneWing(s, side, Vector3.new(side * 0.75, 3.75, -0.4), 4.4, 2.8, scaleDark, membrane, { lift = 30 })
		end)
	end)

	-- Long tail with a spade tip.
	s:group("Tail", function()
		Anatomy.tail(s, {
			Vector3.new(0, 3.2, 2.4),
			Vector3.new(0, 2.8, 3.5),
			Vector3.new(0, 2.7, 4.6),
			Vector3.new(0, 3.1, 5.5),
		}, { 0.9, 0.7, 0.5, 0.35 }, scale, { size = Vector3.new(1, 0.25, 1), color = membrane })
	end)

	-- Magic breath stays with the dragon's own face.
	s:emit("Magic", Vector3.new(0, 5, -4.3), "sparkle", { color = magic, rate = 8, size = 0.5, direction = Enum.NormalId.Front })
	s:group("Aura", function()
		s:emit("Stars", Vector3.new(0, 5, 0), "stars", { color = magic, rate = 3, size = 0.6 })
		s:light(Vector3.new(0, 5, -3), magic, 10, 1.3)
	end)

	s:socket("Headgear", Vector3.new(0, 6.25, -2.6), 1.9)
	s:socket("Wings", Vector3.new(0.75, 3.75, -0.4), 4.2)
	s:socket("Tail", Vector3.new(0, 3.2, 2.4), 2.2)
	s:socket("Back", Vector3.new(0, 4.1, 0.6), 4.2)
	s:socket("Aura", Vector3.new(0, 3.5, 0.4), 4.2)
end

function Mythic.RocketCroc(s)
	local skin = rgb(64, 186, 110)
	local skinDark = rgb(40, 130, 76)
	local belly = rgb(246, 232, 150)
	local metal = rgb(210, 216, 228)
	local red = rgb(235, 60, 60)
	local leather = rgb(130, 80, 46)
	local lens = rgb(110, 220, 255)
	s:setScale(1.3)

	-- Sprawling short legs.
	s:mirror(function(side)
		for _, z in { -1.3, 1.4 } do
			s:roundBox("Leg", Vector3.new(0.8, 1.1, 0.8), Vector3.new(side * 1.25, 0.75, z), skin, 0.12)
			s:roundBox("Paw", Vector3.new(0.95, 0.36, 1.1), Vector3.new(side * 1.3, 0.18, z - 0.15), skinDark, 0.08)
			Anatomy.toes(s, Vector3.new(side * 1.3, 0.18, z - 0.7), 0.9, WHITE)
		end
	end)
	s:roundBox("Body", Vector3.new(2.5, 1.6, 4.4), Vector3.new(0, 1.95, 0.3), skin, 0.35)
	s:box("Belly", Vector3.new(2, 0.1, 3.8), Vector3.new(0, 1.12, 0.3), belly)
	-- Rows of back scutes.
	for row = 0, 4 do
		s:mirror(function(side)
			s:roundBox("Scute", Vector3.new(0.4, 0.3, 0.55), Vector3.new(side * 0.5, 2.85, -1.4 + row * 0.75), skinDark, 0.06)
		end)
	end

	-- Head with a long snout and toothy grin.
	s:roundBox("Head", Vector3.new(2.1, 1.5, 1.5), Vector3.new(0, 2.25, -2.4), skin, 0.3)
	s:roundBox("Snout", Vector3.new(1.6, 0.8, 2.1), Vector3.new(0, 1.85, -3.9), skin, 0.2)
	s:roundBox("Jaw", Vector3.new(1.5, 0.35, 2.2), Vector3.new(0, 1.35, -3.75), belly, 0.1)
	s:box("Mouth", Vector3.new(1.52, 0.07, 2.1), Vector3.new(0, 1.53, -3.8), DARK)
	s:mirror(function(side)
		for index = 0, 3 do
			s:box("Tooth", Vector3.new(0.06, 0.18, 0.12), Vector3.new(side * 0.78, 1.45 + (index % 2) * 0.12, -3.1 - index * 0.5), WHITE)
		end
		s:box("Nostril", Vector3.new(0.14, 0.1, 0.12), Vector3.new(side * 0.3, 2.3, -4.75), skinDark)
		s:roundBox("EyeBump", Vector3.new(0.75, 0.65, 0.7), Vector3.new(side * 0.55, 3.15, -2.55), skin, 0.12)
	end)
	s:eyes({ center = Vector3.new(0, 3.15, -2.91), spacing = 1.1, size = Vector2.new(0.4, 0.5) })
	Anatomy.blush(s, Vector3.new(0, 2.45, -3.16), 1.7)

	-- Flight goggles pushed up on the head.
	s:box("GoggleStrap", Vector3.new(2.16, 0.22, 1.2), Vector3.new(0, 2.72, -1.95), leather)
	s:mirror(function(side)
		s:roundBox("Goggle", Vector3.new(0.6, 0.5, 0.3), CFrame.new(side * 0.4, 3.12, -1.95) * CFrame.Angles(math.rad(-30), 0, 0), leather, 0.06)
		s:box("GoggleLens", Vector3.new(0.42, 0.34, 0.08), CFrame.new(side * 0.4, 3.12, -1.95) * CFrame.Angles(math.rad(-30), 0, 0) * CFrame.new(0, 0, -0.15), lens, NEON)
	end)

	-- Twin rockets strapped to the back, flames pointing back and down.
	s:box("Harness", Vector3.new(2.56, 0.3, 0.4), Vector3.new(0, 2.0, -0.5), leather)
	s:box("Harness", Vector3.new(2.56, 0.3, 0.4), Vector3.new(0, 2.0, 1.1), leather)
	s:group("Back", function()
		s:piece(function()
			s:roundBox("Pack", Vector3.new(1.6, 0.5, 1.8), Vector3.new(0, 3.0, 0.3), metal, 0.1)
			s:mirror(function(side)
				local rocket = CFrame.new(side * 0.72, 3.9, 0.55) * CFrame.Angles(math.rad(-35), 0, 0)
				s:roundBox("Rocket", Vector3.new(0.85, 2, 0.85), rocket, metal, 0.12)
				s:box("RocketStripe", Vector3.new(0.88, 0.3, 0.88), rocket * CFrame.new(0, 0.35, 0), red)
				s:roundBox("RocketNose", Vector3.new(0.6, 0.45, 0.6), rocket * CFrame.new(0, 1.2, 0), red, 0.1)
				s:box("RocketNose", Vector3.new(0.3, 0.25, 0.3), rocket * CFrame.new(0, 1.5, 0), red)
				s:box("Nozzle", Vector3.new(0.6, 0.35, 0.6), rocket * CFrame.new(0, -1.15, 0), rgb(70, 72, 84))
				s:wedge("RocketFin", Vector3.new(0.12, 0.6, 0.5), rocket * CFrame.new(side * 0.5, -0.65, 0), red)
				s:emit("Thrust", rocket * CFrame.new(0, -1.35, 0), "fire", { color = ColorSequence.new(rgb(255, 240, 120), rgb(255, 90, 30)), rate = 16, size = 0.8, direction = Enum.NormalId.Bottom })
			end)
		end)
		s:emit("Smoke", Vector3.new(0, 2.6, 1.6), "smoke", { color = rgb(200, 200, 210), rate = 4, size = 0.9, direction = Enum.NormalId.Back })
		s:light(Vector3.new(0, 2.6, 1.4), rgb(255, 150, 60), 9, 1.3)
	end)

	-- Long tail with a ridge.
	s:group("Tail", function()
		Anatomy.tail(s, {
			Vector3.new(0, 1.9, 2.3),
			Vector3.new(0, 1.6, 3.5),
			Vector3.new(0, 1.35, 4.6),
			Vector3.new(0, 1.2, 5.5),
		}, { Vector2.new(1.6, 1.2), Vector2.new(1.2, 0.95), Vector2.new(0.8, 0.7), Vector2.new(0.4, 0.4) }, skin)
		for index = 0, 3 do
			s:box("TailRidge", Vector3.new(0.2, 0.3, 0.45), Vector3.new(0, 2.4 - index * 0.3, 2.9 + index * 0.75), skinDark, { anim = { kind = "Tail", hinge = Vector3.new(0, 1.9, 2.3) } })
		end
	end)

	s:socket("Headgear", Vector3.new(0, 3, -2.4), 2.1, { "Head", "EyeBump", "GoggleStrap", "Goggle" })
	s:socket("Wings", Vector3.new(1, 2.3, -0.2), 4.4)
	s:socket("Tail", Vector3.new(0, 1.9, 2.3), 1.6)
	s:socket("Back", Vector3.new(0, 2.75, 0.3), 4.4, { "Body", "Scute", "Harness" })
	s:socket("Aura", Vector3.new(0, 2.2, 0.3), 4.4)
end

return table.freeze(Mythic)
