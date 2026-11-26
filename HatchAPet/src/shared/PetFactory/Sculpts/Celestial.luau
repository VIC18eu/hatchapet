--[[
	Celestial sculpts: creatures from the night sky (stars, the sun, the moon, meteors),
	with glowing details and particles, ~8-9 studs tall.
]]

local Anatomy = require(script.Parent.Anatomy)

local function rgb(red: number, green: number, blue: number): Color3
	return Color3.fromRGB(red, green, blue)
end

local DARK = rgb(40, 36, 46)
local NEON = { material = Enum.Material.Neon }
local STAR = rgb(255, 240, 150)

local Celestial = {}

-- A small four-pointed star facing -Z (two crossed bars), glowing.
local function star(s, position: Vector3, size: number, color: Color3)
	local frame = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(45))
	s:box("Star", Vector3.new(size, size * 0.3, 0.1), frame, color, NEON)
	s:box("Star", Vector3.new(size * 0.3, size, 0.1), frame, color, NEON)
end

function Celestial.StarPegasus(s)
	-- A night-sky coat dotted with stars, so it never reads as the Unicorn.
	local coat = rgb(58, 66, 150)
	local coatShade = rgb(84, 96, 186)
	local gold = rgb(255, 210, 80)
	local mane = { rgb(255, 140, 220), rgb(200, 130, 255), rgb(130, 170, 255), rgb(100, 225, 255) }
	local wing = { rgb(110, 130, 220), rgb(170, 190, 255), rgb(240, 244, 255) }
	s:setScale(1.2)

	s:mirror(function(side)
		Anatomy.leg(s, Vector3.new(side * 0.7, 2.5, -1.2), 0.62, coat, gold, { hoof = true })
		Anatomy.leg(s, Vector3.new(side * 0.72, 2.5, 1.3), 0.66, coat, gold, { hoof = true })
		for _, spot in { Vector3.new(0, 3.7, -0.6), Vector3.new(0, 3.1, 0.5), Vector3.new(0, 3.8, 1.3) } do
			s:box("StarSpot", Vector3.new(0.08, 0.24, 0.24), Vector3.new(side * 1.11, spot.Y, spot.Z), STAR, NEON)
		end
	end)
	s:roundBox("Body", Vector3.new(2.2, 2, 3.8), Vector3.new(0, 3.4, 0.1), coat, 0.35)
	s:box("Belly", Vector3.new(1.6, 0.1, 2.8), Vector3.new(0, 2.38, 0.2), coatShade)

	-- Neck and head.
	s:chain("Neck", { Vector3.new(0, 3.8, -1.4), Vector3.new(0, 5, -1.9) }, { Vector2.new(1.1, 1.3), Vector2.new(0.95, 1.1) }, coat)
	s:roundBox("Head", Vector3.new(1.5, 1.5, 1.8), Vector3.new(0, 5.6, -2.3), coat, 0.25)
	s:box("Muzzle", Vector3.new(1.1, 0.85, 0.8), Vector3.new(0, 5.15, -3.3), coatShade)
	s:mirror(function(side)
		s:box("Nostril", Vector3.new(0.14, 0.1, 0.05), Vector3.new(side * 0.22, 5.3, -3.71), rgb(170, 150, 220))
	end)
	Anatomy.smile(s, Vector3.new(0, 4.95, -3.71), 0.3, rgb(170, 150, 220))
	s:eyes({ center = Vector3.new(0, 5.82, -3.21), spacing = 0.86, size = Vector2.new(0.38, 0.5), color = rgb(40, 50, 130) })
	Anatomy.blush(s, Vector3.new(0, 5.45, -3.21), 1.2)
	Anatomy.pointyEars(s, Vector3.new(0, 6.3, -2.05), 0.95, 0.75, 0.42, coat, rgb(200, 190, 255), 6)
	star(s, Vector3.new(0, 6.15, -3.22), 0.5, STAR)

	-- Starry mane along the back of the neck.
	for index = 1, 6 do
		local t = (index - 1) / 5
		local height = 6.4 - t * 2.5
		local z = if height > 5.2 then -1.38 else -1.4 - (height - 3.8) / 1.2 * 0.5 + 0.62
		local color = mane[math.min(#mane, math.floor(t * #mane) + 1)]
		s:box("Mane", Vector3.new(1.25, 0.6, 0.62), Vector3.new(0, height, z), color)
		s:box("Mane", Vector3.new(0.3, 0.5, 0.5), Vector3.new(0.7, height - 0.22, z + 0.05), color)
	end
	s:box("Forelock", Vector3.new(0.9, 0.5, 0.5), Vector3.new(0, 6.42, -2.75), mane[1])

	-- Wings with blue tips.
	s:group("Wings", function()
		s:mirror(function(side)
			Anatomy.featherWing(s, side, Vector3.new(side * 0.7, 4.0, -0.4), 3.6, 2.3, wing, { lift = 40, sweep = 12 })
		end)
	end)

	s:group("Tail", function()
		Anatomy.tail(s, {
			Vector3.new(0, 4, 2),
			Vector3.new(0, 4, 2.7),
			Vector3.new(0, 3.4, 3.2),
			Vector3.new(0, 2.6, 3.4),
			Vector3.new(0, 1.8, 3.3),
		}, { 0.6, 0.8, 0.8, 0.7, 0.5 }, mane)
	end)

	s:group("Aura", function()
		s:emit("Stars", Vector3.new(0, 4.5, 0), "stars", { color = STAR, rate = 6, size = 0.6 })
		s:emit("Sparkles", Vector3.new(0, 4, 2.5), "sparkle", { color = rgb(170, 200, 255), rate = 6, size = 0.4 })
		s:light(Vector3.new(0, 6.2, -3.2), rgb(200, 190, 255), 9, 1.2)
	end)

	s:socket("Headgear", Vector3.new(0, 6.35, -2.3), 1.5, { "Head", "Forelock", "Mane" })
	s:socket("Wings", Vector3.new(0.7, 4, -0.4), 3.8)
	s:socket("Tail", Vector3.new(0, 4, 2), 2)
	s:socket("Back", Vector3.new(0, 4.4, 0.4), 3.8)
	s:socket("Aura", Vector3.new(0, 3.8, 0), 3.8)
end

function Celestial.AstroCorgi(s)
	local fur = rgb(240, 158, 70)
	local white = rgb(252, 248, 240)
	local suit = rgb(235, 238, 248)
	local accent = rgb(90, 200, 255)
	local glass = rgb(190, 230, 255)
	s:setScale(1.4)

	-- Short legs and a long loaf of a body.
	s:mirror(function(side)
		Anatomy.leg(s, Vector3.new(side * 0.7, 1.3, -0.9), 0.6, fur, white)
		Anatomy.leg(s, Vector3.new(side * 0.72, 1.3, 1.4), 0.62, fur, white)
	end)
	s:roundBox("Body", Vector3.new(2.2, 1.6, 3.4), Vector3.new(0, 1.95, 0.3), fur, 0.3)
	s:box("Chest", Vector3.new(1.6, 1.3, 0.4), Vector3.new(0, 1.9, -1.4), white)
	s:box("Bum", Vector3.new(1.4, 1, 0.3), Vector3.new(0, 1.9, 2.05), white)
	s:group("Tail", function()
		s:box("TailStub", Vector3.new(0.5, 0.4, 0.4), Vector3.new(0, 2.5, 2.2), fur)
	end)

	-- Oxygen tank on the back.
	s:group("Back", function()
		s:piece(function()
			s:roundBox("Tank", Vector3.new(1.3, 1, 1.6), Vector3.new(0, 3.1, 0.6), suit, 0.15)
			s:box("TankStripe", Vector3.new(1.34, 0.22, 1.64), Vector3.new(0, 3.15, 0.6), accent, NEON)
			s:beam("Hose", Vector3.new(0, 3.1, -0.2), Vector3.new(0, 2.6, -0.85), 0.22, rgb(150, 160, 180))
		end)
	end)

	-- Head with a white blaze and big ears.
	s:roundBox("Head", Vector3.new(1.9, 1.7, 1.6), Vector3.new(0, 3.3, -1.5), fur, 0.3)
	s:box("Blaze", Vector3.new(0.5, 1.0, 0.1), Vector3.new(0, 3.6, -2.3), white)
	s:box("Muzzle", Vector3.new(1.0, 0.6, 0.7), Vector3.new(0, 2.85, -2.5), white)
	s:box("Nose", Vector3.new(0.34, 0.24, 0.12), Vector3.new(0, 3.08, -2.88), DARK)
	Anatomy.smile(s, Vector3.new(0, 2.7, -2.86), 0.28, DARK)
	s:eyes({ center = Vector3.new(0, 3.55, -2.31), spacing = 0.95, size = Vector2.new(0.36, 0.46) })
	Anatomy.blush(s, Vector3.new(0, 3.05, -2.31), 1.45)
	Anatomy.pointyEars(s, Vector3.new(0, 4.1, -1.4), 1.25, 0.95, 0.6, fur, white, 14)

	-- Bubble helmet with a collar and an antenna.
	s:box("Helmet", Vector3.new(2.6, 2.9, 2.4), Vector3.new(0, 3.65, -1.55), glass, { transparency = 0.7, reflectance = 0.1, castShadow = false })
	s:box("Collar", Vector3.new(2.7, 0.35, 2.5), Vector3.new(0, 2.25, -1.55), suit)
	s:group("Headgear", function()
		s:piece(function()
			s:box("Antenna", Vector3.new(0.12, 0.7, 0.12), Vector3.new(0.7, 5.45, -1.55), rgb(150, 160, 180))
			s:box("AntennaTip", Vector3.new(0.3, 0.3, 0.3), Vector3.new(0.7, 5.9, -1.55), accent, NEON)
		end)
		s:light(Vector3.new(0.7, 5.9, -1.55), accent, 8, 1)
	end)

	s:group("Aura", function()
		s:emit("Stars", Vector3.new(0, 3.5, 0), "stars", { color = STAR, rate = 5, size = 0.5 })
	end)

	s:socket("Headgear", Vector3.new(0, 5.1, -1.55), 1.9, { "Helmet" })
	s:socket("Wings", Vector3.new(0.85, 2.3, 0), 3.4)
	s:socket("Tail", Vector3.new(0, 2.5, 2), 1.6)
	s:socket("Back", Vector3.new(0, 2.75, 0.6), 3.4)
	s:socket("Aura", Vector3.new(0, 2.2, 0.3), 3.4)
end

function Celestial.SolarLion(s)
	local fur = rgb(255, 206, 90)
	local furLight = rgb(255, 238, 180)
	local mane = rgb(255, 140, 30)
	local ray = rgb(255, 230, 90)
	local nose = rgb(160, 80, 40)
	s:setScale(1.3)

	s:roundBox("Body", Vector3.new(2.8, 2.3, 4), Vector3.new(0, 2.75, 0.2), fur, 0.3)
	s:roundBox("Chest", Vector3.new(2.6, 2.4, 1.4), Vector3.new(0, 3, -1.6), fur, 0.3)
	s:box("Belly", Vector3.new(2, 0.1, 3), Vector3.new(0, 1.58, 0.3), furLight)
	s:mirror(function(side)
		Anatomy.leg(s, Vector3.new(side * 0.85, 1.9, -1.3), 0.8, fur, furLight)
		Anatomy.leg(s, Vector3.new(side * 0.95, 1.9, 1.5), 0.8, fur, furLight)
	end)

	-- Sun mane: a disc with glowing rays all around the face.
	s:roundBox("Mane", Vector3.new(3.4, 3.4, 1.2), Vector3.new(0, 4.4, -1.75), mane, 0.4)
	for index = 0, 9 do
		local angle = math.rad(index * 36 + 18)
		local frame = CFrame.new(0, 4.4, -1.7) * CFrame.Angles(0, 0, angle) * CFrame.new(0, 2.0, 0)
		s:box("Ray", Vector3.new(0.55, 1.1, 0.5), frame, ray, NEON)
	end

	-- Head and face.
	s:roundBox("Head", Vector3.new(2.3, 2.1, 1.9), Vector3.new(0, 4.5, -2.4), fur, 0.3)
	s:box("Muzzle", Vector3.new(1.3, 0.85, 0.6), Vector3.new(0, 4.02, -3.45), furLight)
	s:box("Nose", Vector3.new(0.5, 0.3, 0.2), Vector3.new(0, 4.32, -3.78), nose)
	Anatomy.smile(s, Vector3.new(0, 3.86, -3.77), 0.36, nose)
	s:eyes({ center = Vector3.new(0, 4.78, -3.37), spacing = 1.02, size = Vector2.new(0.42, 0.56), color = rgb(150, 70, 20) })
	Anatomy.blush(s, Vector3.new(0, 4.38, -3.37), 1.72, rgb(255, 150, 110))
	Anatomy.roundEars(s, Vector3.new(0, 5.55, -2.25), 1.7, 0.62, fur, mane)
	s:box("SunMark", Vector3.new(0.4, 0.4, 0.08), CFrame.new(0, 5.25, -3.37) * CFrame.Angles(0, 0, math.rad(45)), ray, NEON)

	s:group("Tail", function()
		Anatomy.tail(s, {
			Vector3.new(0, 3.4, 2.1),
			Vector3.new(0, 3.5, 3),
			Vector3.new(0, 4.1, 3.6),
			Vector3.new(0, 4.8, 3.8),
		}, { 0.38, 0.34, 0.32, 0.3 }, fur, { size = Vector3.new(0.8, 0.8, 0.85), color = ray, material = Enum.Material.Neon })
	end)

	s:group("Aura", function()
		s:emit("Flares", Vector3.new(0, 4.4, -1.6), "fire", { color = ColorSequence.new(rgb(255, 240, 120), rgb(255, 120, 30)), rate = 10, size = 1.2, spread = 180 })
		s:emit("Sparkles", Vector3.new(0, 4.5, 0), "sparkle", { color = ray, rate = 6 })
		s:light(Vector3.new(0, 4.5, -2.5), rgb(255, 190, 80), 12, 1.8)
	end)

	s:socket("Headgear", Vector3.new(0, 5.55, -2.4), 2.3, { "Head", "Mane" })
	s:socket("Wings", Vector3.new(1.15, 3.7, -0.4), 4)
	s:socket("Tail", Vector3.new(0, 3.4, 2.1), 2.3)
	s:socket("Back", Vector3.new(0, 3.9, 0.6), 4)
	s:socket("Aura", Vector3.new(0, 3.5, 0), 4)
end

function Celestial.MeteorAnkylo(s)
	local skin = rgb(126, 104, 160)
	local skinLight = rgb(176, 156, 206)
	local rock = rgb(70, 62, 76)
	local rockLight = rgb(98, 88, 104)
	local lava = rgb(255, 120, 30)
	s:setScale(1.5)

	s:mirror(function(side)
		Anatomy.leg(s, Vector3.new(side * 1.25, 1.9, -1.4), 0.9, skin, skinLight)
		Anatomy.leg(s, Vector3.new(side * 1.25, 1.9, 1.7), 0.95, skin, skinLight)
	end)
	s:roundBox("Body", Vector3.new(3.2, 2.2, 4.6), Vector3.new(0, 2.9, 0.3), skin, 0.4)

	-- Rocky armour shell with glowing lava cracks and side spikes.
	s:roundBox("Shell", Vector3.new(3.6, 1.1, 4.6), Vector3.new(0, 4.1, 0.3), rock, 0.3)
	for _, x in { -0.65, 0.65 } do
		s:box("Crack", Vector3.new(0.26, 0.12, 4.0), Vector3.new(x, 4.68, 0.3), lava, NEON)
	end
	for _, z in { -0.9, 0.5, 1.8 } do
		s:box("Crack", Vector3.new(3.0, 0.12, 0.26), Vector3.new(0, 4.68, z), lava, NEON)
	end
	s:mirror(function(side)
		for _, z in { -1.4, -0.2, 1.0, 2.2 } do
			s:box("Spike", Vector3.new(0.6, 0.5, 0.5), Vector3.new(side * 1.95, 3.75, z), rockLight)
		end
	end)

	-- Head with a rock cap.
	s:roundBox("Head", Vector3.new(2, 1.5, 1.6), Vector3.new(0, 2.9, -2.6), skin, 0.25)
	s:group("Headgear", function()
		s:piece(function()
			s:box("Cap", Vector3.new(2.2, 0.45, 1.5), Vector3.new(0, 3.8, -2.55), rock)
			s:mirror(function(side)
				s:box("Horn", Vector3.new(0.4, 0.4, 0.5), Vector3.new(side * 1.05, 3.85, -1.95), rockLight)
			end)
		end)
	end)
	s:box("Beak", Vector3.new(1.2, 0.55, 0.35), Vector3.new(0, 2.5, -3.5), skinLight)
	Anatomy.smile(s, Vector3.new(0, 2.38, -3.69), 0.4, DARK)
	s:eyes({ center = Vector3.new(0, 3.15, -3.41), spacing = 1.05, size = Vector2.new(0.38, 0.5) })
	Anatomy.blush(s, Vector3.new(0, 2.7, -3.41), 1.6)

	-- Tail ending in a burning meteor club.
	s:group("Tail", function()
		local tailAnim = { kind = "Tail", hinge = Vector3.new(0, 3, 2.4) }
		Anatomy.tail(s, {
			Vector3.new(0, 3, 2.4),
			Vector3.new(0, 2.8, 3.7),
			Vector3.new(0, 2.7, 4.9),
		}, { 1.1, 0.8, 0.6 }, skin)
		s:roundBox("Club", Vector3.new(1.7, 1.2, 1.4), Vector3.new(0, 2.7, 5.5), rock, 0.2, { anim = tailAnim })
		s:box("ClubCrack", Vector3.new(1.74, 0.14, 0.14), Vector3.new(0, 2.8, 5.5), lava, { material = Enum.Material.Neon, anim = tailAnim })
		s:box("ClubCrack", Vector3.new(0.14, 1.24, 0.14), Vector3.new(0.3, 2.7, 5.5), lava, { material = Enum.Material.Neon, anim = tailAnim })
		s:emit("Meteor", Vector3.new(0, 3.1, 5.6), "fire", { color = ColorSequence.new(rgb(255, 220, 90), rgb(255, 80, 20)), rate = 14, size = 1 })
	end)

	s:group("Aura", function()
		s:emit("Embers", Vector3.new(0, 4.8, 0.3), "sparkle", { color = lava, rate = 6, size = 0.4 })
		s:light(Vector3.new(0, 5, 0.3), lava, 10, 1.3)
	end)

	s:socket("Headgear", Vector3.new(0, 3.65, -2.6), 2, { "Head" })
	s:socket("Wings", Vector3.new(1.4, 3.5, -0.3), 4.6)
	s:socket("Tail", Vector3.new(0, 3, 2.4), 2.2)
	s:socket("Back", Vector3.new(0, 4.65, 0.3), 4.6, { "Shell", "Crack" })
	s:socket("Aura", Vector3.new(0, 3.5, 0.3), 4.6)
end

function Celestial.CosmicWhale(s)
	local skin = rgb(52, 62, 150)
	local skinDark = rgb(36, 42, 110)
	local belly = rgb(196, 176, 246)
	local nebula = rgb(255, 120, 220)
	local y = 3.2
	s:setFloating(true)
	s:setScale(1.6)

	s:roundBox("Body", Vector3.new(3.4, 3, 5.2), Vector3.new(0, y, 0.3), skin, 0.5)
	s:roundBox("Head", Vector3.new(3.2, 2.6, 1.4), Vector3.new(0, y + 0.05, -2.7), skin, 0.45)
	s:roundBox("Belly", Vector3.new(2.8, 1.1, 5.8), Vector3.new(0, y - 1.05, -0.3), belly, 0.3)
	for index = -2, 2 do
		s:box("Groove", Vector3.new(0.1, 0.06, 4), Vector3.new(index * 0.5, y - 1.6, -0.6), rgb(160, 140, 220))
	end
	-- Nebula stripes on the flanks and stars on the back.
	s:mirror(function(side)
		s:box("Nebula", Vector3.new(0.08, 0.5, 3), Vector3.new(side * 1.71, y + 0.5, 0.6), nebula, NEON)
		s:box("Nebula", Vector3.new(0.08, 0.3, 1.6), Vector3.new(side * 1.71, y + 0.05, 1.3), rgb(120, 200, 255), NEON)
		s:box("Flipper", Vector3.new(1.6, 0.3, 1.1), CFrame.new(side * 2.1, y - 0.8, -1.0) * CFrame.Angles(0, 0, math.rad(side * -30)), skinDark, { anim = { kind = "Fin", hinge = Vector3.new(side * 1.6, y - 0.5, -1) } })
	end)
	for _, spot in { Vector3.new(-0.8, 0, -1.2), Vector3.new(0.6, 0, -0.4), Vector3.new(-0.3, 0, 0.6), Vector3.new(0.9, 0, 1.4), Vector3.new(-0.9, 0, 1.9), Vector3.new(0.2, 0, 2.4) } do
		s:box("StarSpot", Vector3.new(0.28, 0.1, 0.28), Vector3.new(spot.X, y + 1.52, spot.Z), STAR, NEON)
	end

	s:eyes({ center = Vector3.new(0, y + 0.4, -3.41), spacing = 1.6, size = Vector2.new(0.52, 0.66) })
	Anatomy.blush(s, Vector3.new(0, y - 0.15, -3.41), 2.4)
	Anatomy.smile(s, Vector3.new(0, y - 0.35, -3.41), 0.5, rgb(255, 130, 170))

	-- Tail and flukes.
	local tailAnim = { kind = "Tail", hinge = Vector3.new(0, y, 2.6) }
	s:roundBox("Tail", Vector3.new(2, 1.8, 1.6), Vector3.new(0, y + 0.2, 3.4), skin, 0.3, { anim = tailAnim })
	s:box("Tail", Vector3.new(1.2, 1.1, 1.4), Vector3.new(0, y + 0.4, 4.6), skin, { anim = tailAnim })
	s:mirror(function(side)
		s:box("TailFluke", Vector3.new(1.8, 0.3, 1.1), CFrame.new(side * 0.95, y + 0.5, 5.5) * CFrame.Angles(0, math.rad(side * -25), 0), skinDark, { anim = tailAnim })
	end)

	-- A spout of stars from the blowhole.
	s:group("Back", function()
		s:box("Blowhole", Vector3.new(0.5, 0.1, 0.3), Vector3.new(0, y + 1.52, -1.8), skinDark)
		s:emit("Spout", Vector3.new(0, y + 1.6, -1.8), "stars", { color = STAR, rate = 8, size = 0.7, spread = 25, speed = NumberRange.new(3, 4) })
	end)
	s:group("Aura", function()
		s:emit("Sparkles", Vector3.new(0, y, 0), "sparkle", { color = nebula, rate = 5 })
		s:light(Vector3.new(0, y + 1, 0), rgb(160, 140, 255), 12, 1.2)
	end)

	s:socket("Headgear", Vector3.new(0, y + 1.35, -2.7), 3.2, { "Head", "Body" })
	s:socket("Wings", Vector3.new(1.5, y + 0.3, -0.3), 5.2)
	s:socket("Back", Vector3.new(0, y + 1.5, 0.3), 5.2)
	s:socket("Aura", Vector3.new(0, y, 0.3), 5.2)
end

function Celestial.MoonRabbit(s)
	local fur = rgb(246, 246, 255)
	local furShade = rgb(214, 216, 240)
	local pink = rgb(255, 180, 205)
	local moon = rgb(255, 236, 150)
	s:setFloating(true)
	s:setScale(1.35)

	-- The crescent moon it rides on.
	local moonPoints, moonWidths = {}, {}
	for index = -3, 3 do
		local x = index * 0.8
		table.insert(moonPoints, Vector3.new(x, 1.0 + x * x * 0.28, 0.2))
		local thickness = 0.85 - math.abs(index) * 0.15
		table.insert(moonWidths, Vector2.new(1.5 - math.abs(index) * 0.2, thickness))
	end
	s:chain("Moon", moonPoints, moonWidths, moon)
	s:emit("Moonlight", Vector3.new(0, 0.9, 0.2), "sparkle", { color = moon, rate = 6, size = 0.4, direction = Enum.NormalId.Bottom })

	-- Sitting rabbit.
	s:roundBox("Body", Vector3.new(2, 2, 2), Vector3.new(0, 2.45, 0.2), fur, 0.35)
	s:box("Chest", Vector3.new(1.3, 1.3, 0.3), Vector3.new(0, 2.45, -0.85), furShade)
	s:mirror(function(side)
		s:box("HindFoot", Vector3.new(0.65, 0.5, 1.4), Vector3.new(side * 0.85, 1.65, 0.0), fur)
		s:box("FrontPaw", Vector3.new(0.5, 0.45, 0.6), Vector3.new(side * 0.45, 1.75, -0.9), fur)
	end)
	s:group("Tail", function()
		s:box("Tail", Vector3.new(0.7, 0.7, 0.5), Vector3.new(0, 2.0, 1.35), fur)
	end)

	s:roundBox("Head", Vector3.new(1.9, 1.7, 1.7), Vector3.new(0, 4.2, -0.3), fur, 0.3)
	s:box("Muzzle", Vector3.new(0.8, 0.5, 0.3), Vector3.new(0, 3.85, -1.2), furShade)
	s:box("Nose", Vector3.new(0.24, 0.16, 0.08), Vector3.new(0, 4.02, -1.36), pink)
	Anatomy.smile(s, Vector3.new(0, 3.74, -1.36), 0.24, rgb(170, 120, 150))
	s:eyes({ center = Vector3.new(0, 4.4, -1.16), spacing = 0.95, size = Vector2.new(0.36, 0.46), color = rgb(120, 60, 160) })
	Anatomy.blush(s, Vector3.new(0, 4.0, -1.16), 1.4)
	-- Crescent mark on the forehead.
	s:box("MoonMark", Vector3.new(0.38, 0.12, 0.08), Vector3.new(0, 4.62, -1.17), moon, NEON)
	s:box("MoonMark", Vector3.new(0.12, 0.26, 0.08), Vector3.new(-0.2, 4.68, -1.17), moon, NEON)

	-- Long ears.
	s:mirror(function(side)
		local frame = CFrame.new(side * 0.45, 5.75, -0.2) * CFrame.Angles(0, 0, math.rad(-side * 8))
		s:box("Ear", Vector3.new(0.55, 2.0, 0.35), frame, fur)
		s:box("EarInner", Vector3.new(0.3, 1.5, 0.06), frame * CFrame.new(0, -0.05, -0.18), pink)
		s:box("EarTip", Vector3.new(0.55, 0.3, 0.37), frame * CFrame.new(0, 0.85, 0), rgb(190, 200, 255))
	end)

	s:group("Aura", function()
		s:emit("Stars", Vector3.new(0, 4, 0), "stars", { color = STAR, rate = 5, size = 0.5 })
	end)
	s:light(Vector3.new(0, 1.5, 0.2), moon, 10, 1.4)

	s:socket("Headgear", Vector3.new(0, 5.05, -0.3), 1.9)
	s:socket("Wings", Vector3.new(0.8, 2.8, 0.5), 2)
	s:socket("Tail", Vector3.new(0, 2, 1.15), 2)
	s:socket("Aura", Vector3.new(0, 3, 0.2), 2)
end

return table.freeze(Celestial)
