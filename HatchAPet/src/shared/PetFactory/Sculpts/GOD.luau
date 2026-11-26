--[[
	GOD sculpts: the rarest pets in the game. Big (~10-12 studs tall), loud and covered in
	rainbow light so hatching one feels like a party.
]]

local Anatomy = require(script.Parent.Anatomy)

local function rgb(red: number, green: number, blue: number): Color3
	return Color3.fromRGB(red, green, blue)
end

local WHITE = Color3.new(1, 1, 1)
local NEON = { material = Enum.Material.Neon }
local GOLD = rgb(255, 204, 70)
local RAINBOW = {
	rgb(255, 70, 70),
	rgb(255, 160, 40),
	rgb(255, 235, 60),
	rgb(80, 230, 90),
	rgb(60, 170, 255),
	rgb(180, 90, 255),
}
local RAINBOW_SEQUENCE = ColorSequence.new({
	ColorSequenceKeypoint.new(0, RAINBOW[1]),
	ColorSequenceKeypoint.new(0.2, RAINBOW[2]),
	ColorSequenceKeypoint.new(0.4, RAINBOW[3]),
	ColorSequenceKeypoint.new(0.6, RAINBOW[4]),
	ColorSequenceKeypoint.new(0.8, RAINBOW[5]),
	ColorSequenceKeypoint.new(1, RAINBOW[6]),
})

local GOD = {}

function GOD.GlitchCat(s)
	local fur = rgb(30, 30, 42)
	local furLight = rgb(62, 62, 80)
	local cyan = rgb(40, 240, 255)
	local magenta = rgb(255, 50, 200)
	local green = rgb(70, 255, 120)
	s:setScale(1.75)

	s:mirror(function(side)
		Anatomy.leg(s, Vector3.new(side * 0.6, 2.0, -0.9), 0.6, fur, furLight)
		Anatomy.leg(s, Vector3.new(side * 0.62, 2.0, 1.3), 0.62, fur, furLight)
	end)
	s:roundBox("Body", Vector3.new(2, 1.8, 3.4), Vector3.new(0, 2.9, 0.3), fur, 0.3)

	-- Glitch: colour-split slices and stray pixels stuck to the body.
	s:mirror(function(side)
		s:box("Glitch", Vector3.new(0.08, 0.5, 1.6), Vector3.new(side * 1.01, 3.2, -0.2), if side > 0 then cyan else magenta, NEON)
		s:box("Glitch", Vector3.new(0.08, 0.3, 1.0), Vector3.new(side * 1.01, 2.55, 0.9), if side > 0 then magenta else cyan, NEON)
	end)
	s:box("Pixel", Vector3.new(0.5, 0.5, 0.5), Vector3.new(0.85, 3.7, 1.6), cyan, NEON)
	s:box("Pixel", Vector3.new(0.4, 0.4, 0.4), Vector3.new(-0.85, 2.2, -0.9), magenta, NEON)
	s:box("Pixel", Vector3.new(0.35, 0.35, 0.35), Vector3.new(-0.5, 3.85, 0.9), green, NEON)

	-- Head with a glitched slice and glowing green eyes.
	s:roundBox("Head", Vector3.new(2, 1.7, 1.7), Vector3.new(0, 4.3, -1.5), fur, 0.3)
	s:box("HeadGlitch", Vector3.new(0.25, 0.45, 1.5), Vector3.new(-1.05, 4.55, -1.5), magenta, NEON)
	s:box("HeadGlitch", Vector3.new(0.2, 0.3, 1.2), Vector3.new(1.03, 4.1, -1.4), cyan, NEON)
	s:box("Muzzle", Vector3.new(0.9, 0.5, 0.3), Vector3.new(0, 3.95, -2.45), furLight)
	s:box("Nose", Vector3.new(0.26, 0.18, 0.08), Vector3.new(0, 4.12, -2.63), magenta, NEON)
	s:mirror(function(side)
		s:box("Whisker", Vector3.new(0.6, 0.05, 0.05), Vector3.new(side * 0.6, 3.95, -2.62), cyan, NEON)
	end)
	s:eyes({ center = Vector3.new(0, 4.55, -2.36), spacing = 1.0, size = Vector2.new(0.42, 0.52), color = green })
	Anatomy.pointyEars(s, Vector3.new(0, 5.05, -1.4), 1.3, 0.8, 0.7, fur, magenta, 16)

	-- Staircase tail, like a broken pixel line.
	s:group("Tail", function()
		Anatomy.tail(s, {
			Vector3.new(0, 3.3, 1.9),
			Vector3.new(0, 4.0, 2.4),
			Vector3.new(0.4, 4.6, 2.4),
			Vector3.new(0.4, 5.3, 2.8),
		}, { 0.42, 0.42, 0.4, 0.38 }, { fur, magenta, fur }, { size = Vector3.new(0.6, 0.6, 0.6), color = cyan, material = Enum.Material.Neon })
	end)

	s:group("Aura", function()
		s:emit("Glitch", Vector3.new(0, 3.5, 0), "sparkle", { color = RAINBOW_SEQUENCE, rate = 14, size = 0.6 })
		s:emit("Pixels", Vector3.new(0, 5, -1), "stars", { color = ColorSequence.new(cyan, magenta), rate = 4, size = 0.6 })
		s:light(Vector3.new(0, 4, -1), magenta, 14, 1.6)
	end)

	s:socket("Headgear", Vector3.new(0, 5.15, -1.5), 2)
	s:socket("Wings", Vector3.new(0.75, 3.3, 0), 3.4)
	s:socket("Tail", Vector3.new(0, 3.3, 1.9), 1.8)
	s:socket("Back", Vector3.new(0, 3.8, 0.4), 3.4, { "Body", "Pixel" })
	s:socket("Aura", Vector3.new(0, 3.2, 0.3), 3.4)
end

function GOD.WorldTurtle(s)
	local skin = rgb(110, 190, 140)
	local skinLight = rgb(170, 225, 185)
	local rim = rgb(196, 154, 84)
	local ocean = rgb(50, 130, 220)
	local land = rgb(90, 190, 80)
	local landDark = rgb(50, 140, 60)
	local stone = rgb(150, 150, 160)
	s:setScale(1.6)
	s:setCoat(skin)

	s:mirror(function(side)
		Anatomy.leg(s, Vector3.new(side * 1.6, 2.0, -1.5), 1.1, skin, skinLight)
		Anatomy.leg(s, Vector3.new(side * 1.6, 2.0, 1.8), 1.1, skin, skinLight)
	end)

	-- Shell: a gold rim and an ocean dome with continents.
	s:roundBox("ShellRim", Vector3.new(4.4, 1.4, 5.2), Vector3.new(0, 2.6, 0.2), rim, 0.3)
	s:roundBox("Shell", Vector3.new(3.8, 1.4, 4.4), Vector3.new(0, 3.8, 0.2), ocean, 0.35)
	s:roundBox("Shell", Vector3.new(2.8, 0.9, 3.2), Vector3.new(0, 4.8, 0.2), ocean, 0.2)
	s:box("Land", Vector3.new(1.4, 0.16, 1.2), Vector3.new(-0.6, 5.28, -0.9), land)
	s:box("Land", Vector3.new(1.0, 0.16, 0.9), Vector3.new(0.7, 5.28, 1.1), land)
	s:mirror(function(side)
		s:box("Land", Vector3.new(0.1, 0.7, 1.3), Vector3.new(side * 1.91, 3.9, side * 0.6), land)
	end)

	-- A tiny world on top: a tree, a snowy mountain and a rainbow arch.
	s:group("Back", function()
		s:piece(function()
			s:box("Trunk", Vector3.new(0.3, 0.8, 0.3), Vector3.new(-0.6, 5.75, -0.9), rgb(130, 86, 50))
			s:box("Leaves", Vector3.new(1.0, 0.9, 1.0), Vector3.new(-0.6, 6.5, -0.9), landDark)
		end)
		s:piece(function()
			s:box("Mountain", Vector3.new(1.0, 0.6, 1.0), Vector3.new(0.7, 5.65, 1.1), stone)
			s:box("Mountain", Vector3.new(0.6, 0.5, 0.6), Vector3.new(0.7, 6.15, 1.1), stone)
			s:box("Snow", Vector3.new(0.42, 0.3, 0.42), Vector3.new(0.7, 6.5, 1.1), WHITE)
		end)
		s:piece(function()
			for index, color in RAINBOW do
				local points, widths = {}, {}
				local z = 0.1 + (index - 3.5) * 0.17
				for step = 0, 6 do
					local t = step / 6
					table.insert(points, Vector3.new(-1.3 + t * 2.6, 5.1 + math.sin(t * math.pi) * 1.6, z))
					table.insert(widths, 0.18)
				end
				s:chain("Rainbow", points, widths, color, NEON)
			end
		end)
	end)

	-- Head, face and a stubby tail.
	s:roundBox("Head", Vector3.new(1.8, 1.6, 1.9), Vector3.new(0, 2.9, -3.0), skin, 0.3)
	s:eyes({ center = Vector3.new(0, 3.15, -3.96), spacing = 1.0, size = Vector2.new(0.4, 0.5) })
	Anatomy.blush(s, Vector3.new(0, 2.75, -3.96), 1.45)
	Anatomy.smile(s, Vector3.new(0, 2.55, -3.96), 0.36, rgb(40, 90, 60))
	s:group("Tail", function()
		s:box("Tail", Vector3.new(0.6, 0.5, 0.8), Vector3.new(0, 2.3, 3.1), skin)
	end)

	s:group("Aura", function()
		s:emit("Sparkles", Vector3.new(0, 6, 0.2), "sparkle", { color = RAINBOW_SEQUENCE, rate = 12, size = 0.5 })
		s:emit("Stars", Vector3.new(0, 4, 0.2), "stars", { color = WHITE, rate = 4, size = 0.6 })
		s:light(Vector3.new(0, 6, 0.2), rgb(255, 245, 200), 14, 1.4)
	end)

	s:socket("Headgear", Vector3.new(0, 3.7, -3), 1.8)
	s:socket("Wings", Vector3.new(1.6, 3.6, -0.3), 5.2)
	s:socket("Tail", Vector3.new(0, 2.3, 2.75), 2.6)
	s:socket("Back", Vector3.new(0, 5.25, 0.2), 4.4, { "Shell", "Land" })
	s:socket("Aura", Vector3.new(0, 3.5, 0.2), 4.4)
end

function GOD.InfinityDragon(s)
	local scale = rgb(44, 34, 92)
	local scaleDark = rgb(28, 22, 64)
	local horn = GOLD
	s:setScale(1.55)

	s:mirror(function(side)
		Anatomy.leg(s, Vector3.new(side * 0.85, 2, -1.2), 0.75, scale, scaleDark, { toes = GOLD })
		s:roundBox("Haunch", Vector3.new(0.9, 1.5, 1.7), Vector3.new(side * 1.05, 2.6, 1.5), scale, 0.25)
		Anatomy.leg(s, Vector3.new(side * 0.95, 2, 1.6), 0.8, scale, scaleDark, { toes = GOLD })
	end)
	s:roundBox("Body", Vector3.new(2.4, 2.2, 4.2), Vector3.new(0, 3, 0.4), scale, 0.4)
	-- Rainbow belly plates and stars on the back.
	for index, color in RAINBOW do
		s:box("BellyPlate", Vector3.new(1.7, 0.14, 0.55), Vector3.new(0, 1.87, -1.45 + index * 0.55), color, NEON)
	end
	for _, spot in { Vector3.new(-0.5, 4.12, -0.6), Vector3.new(0.6, 4.12, 0.5), Vector3.new(-0.3, 4.12, 1.6) } do
		s:box("StarSpot", Vector3.new(0.24, 0.08, 0.24), spot, WHITE, NEON)
	end

	-- Neck with a rainbow mane, head and golden horns.
	s:chain("Neck", { Vector3.new(0, 3.6, -1.4), Vector3.new(0, 4.4, -1.9), Vector3.new(0, 5.0, -2.2) }, { 1.3, 1.15, 1.05 }, scale)
	for index, color in RAINBOW do
		local t = (index - 1) / (#RAINBOW - 1)
		s:box("Mane", Vector3.new(0.3, 0.55, 0.5), Vector3.new(0, 5.9 - t * 1.9, -1.9 + t * 0.9), color, NEON)
	end
	s:roundBox("Head", Vector3.new(1.9, 1.6, 1.8), Vector3.new(0, 5.45, -2.6), scale, 0.3)
	s:box("Snout", Vector3.new(1.35, 0.95, 1.1), Vector3.new(0, 5.05, -3.8), scale)
	s:box("Jaw", Vector3.new(1.2, 0.2, 1.0), Vector3.new(0, 4.5, -3.75), GOLD)
	s:mirror(function(side)
		s:box("Nostril", Vector3.new(0.16, 0.12, 0.05), Vector3.new(side * 0.3, 5.3, -4.36), RAINBOW[6], NEON)
		s:box("Fang", Vector3.new(0.12, 0.2, 0.1), Vector3.new(side * 0.4, 4.45, -4.3), WHITE)
	end)
	s:group("Headgear", function()
		s:mirror(function(side)
			s:chain("Horn", {
				Vector3.new(side * 0.6, 6.0, -2.3),
				Vector3.new(side * 0.8, 6.7, -1.8),
				Vector3.new(side * 0.9, 7.15, -1.0),
			}, { 0.42, 0.3, 0.16 }, horn)
		end)
	end)
	s:eyes({ center = Vector3.new(0, 5.72, -3.51), spacing = 1.05, size = Vector2.new(0.42, 0.54), color = rgb(150, 60, 220) })
	Anatomy.blush(s, Vector3.new(0, 5.25, -3.51), 1.55)
	-- Infinity sign on the forehead.
	s:mirror(function(side)
		s:box("Infinity", Vector3.new(0.26, 0.2, 0.08), CFrame.new(side * 0.17, 6.12, -3.52) * CFrame.Angles(0, 0, math.rad(side * 35)), GOLD, NEON)
	end)

	-- Wings with rainbow membranes.
	s:group("Wings", function()
		s:mirror(function(side)
			Anatomy.membraneWing(s, side, Vector3.new(side * 0.75, 3.75, -0.4), 5, 3, scaleDark, { RAINBOW[5], RAINBOW[6], RAINBOW[1] }, { lift = 32 })
		end)
	end)

	s:group("Tail", function()
		Anatomy.tail(s, {
			Vector3.new(0, 3.2, 2.4),
			Vector3.new(0, 2.8, 3.6),
			Vector3.new(0, 2.8, 4.8),
			Vector3.new(0, 3.3, 5.8),
		}, { 0.9, 0.7, 0.5, 0.35 }, scale, { size = Vector3.new(1, 0.25, 1), color = GOLD, material = Enum.Material.Neon })
	end)

	s:group("Aura", function()
		s:emit("Aura", Vector3.new(0, 4, 0.4), "sparkle", { color = RAINBOW_SEQUENCE, rate = 16, size = 0.6 })
		s:emit("Stars", Vector3.new(0, 6, -2), "stars", { color = WHITE, rate = 5, size = 0.6 })
		s:light(Vector3.new(0, 5, -1), rgb(200, 160, 255), 14, 1.6)
	end)

	s:socket("Headgear", Vector3.new(0, 6.25, -2.6), 1.9)
	s:socket("Wings", Vector3.new(0.75, 3.75, -0.4), 4.2)
	s:socket("Tail", Vector3.new(0, 3.2, 2.4), 2.2)
	s:socket("Back", Vector3.new(0, 4.1, 0.6), 4.2, { "Body", "StarSpot" })
	s:socket("Aura", Vector3.new(0, 3.5, 0.4), 4.2)
end

function GOD.OmegaRex(s)
	local skin = rgb(46, 44, 62)
	local skinDark = rgb(30, 28, 42)
	local belly = rgb(90, 86, 112)
	local mouth = rgb(205, 60, 80)
	s:setScale(1.6)

	s:mirror(function(side)
		s:roundBox("Thigh", Vector3.new(1.2, 2, 1.8), Vector3.new(side * 1.05, 2.4, 0.6), skin, 0.3)
		Anatomy.leg(s, Vector3.new(side * 1.05, 1.6, 0.4), 0.85, skin, skinDark, { toes = GOLD })
		s:beam("Arm", Vector3.new(side * 1.1, 3.8, -1.2), Vector3.new(side * 1.15, 3.3, -1.75), 0.38, skin)
		s:box("Claw", Vector3.new(0.3, 0.2, 0.2), Vector3.new(side * 1.15, 3.18, -1.86), GOLD)
	end)
	local bodyFrame = CFrame.new(0, 3.5, 0.4) * CFrame.Angles(math.rad(-18), 0, 0)
	s:roundBox("Body", Vector3.new(2.4, 2.6, 3.4), bodyFrame, skin, 0.4)
	s:box("ChestPlate", Vector3.new(1.8, 2, 0.35), bodyFrame * CFrame.new(0, -0.1, -1.65), GOLD)
	s:box("ChestGem", Vector3.new(0.5, 0.5, 0.1), bodyFrame * CFrame.new(0, 0.1, -1.85), RAINBOW[5], NEON)

	-- Big head with an open, grinning jaw and a golden crown.
	s:roundBox("Neck", Vector3.new(1.8, 1.6, 1.4), Vector3.new(0, 4.9, -1.1), skin, 0.3)
	s:roundBox("Head", Vector3.new(2.3, 1.7, 2.8), Vector3.new(0, 5.8, -2.1), skin, 0.35)
	s:box("Jaw", Vector3.new(2, 0.6, 2.3), Vector3.new(0, 4.65, -2.35), belly)
	s:box("Mouth", Vector3.new(1.8, 0.4, 2), Vector3.new(0, 5, -2.3), mouth)
	for index = -2, 2 do
		s:box("Tooth", Vector3.new(0.18, 0.28, 0.14), Vector3.new(index * 0.38, 4.86, -3.42), WHITE)
	end
	s:mirror(function(side)
		s:box("Brow", Vector3.new(0.75, 0.3, 0.6), Vector3.new(side * 0.6, 6.7, -2.6), skinDark)
	end)
	s:eyes({ center = Vector3.new(0, 6.25, -3.52), spacing = 1.25, size = Vector2.new(0.42, 0.54), color = rgb(220, 40, 60) })
	Anatomy.blush(s, Vector3.new(0, 5.82, -3.52), 1.8)
	s:group("Headgear", function()
		s:piece(function()
			s:box("Crown", Vector3.new(1.4, 0.35, 1.2), Vector3.new(0, 6.8, -1.6), GOLD)
			for index = -1, 1 do
				s:box("CrownPoint", Vector3.new(0.24, if index == 0 then 0.6 else 0.45, 0.24), Vector3.new(index * 0.5, 7.2, -2.08), GOLD)
			end
		end)
	end)

	-- Glowing rainbow spikes down the back.
	local spikePositions = {
		Vector3.new(0, 6.85, -1.4),
		Vector3.new(0, 5.95, -0.7),
		Vector3.new(0, 5.0, 0.0),
		Vector3.new(0, 5.35, 0.9),
		Vector3.new(0, 5.45, 1.3),
		Vector3.new(0, 4.1, 2.3),
	}
	for index, color in RAINBOW do
		-- The last spike rides on the tail and moves with it.
		local isOnTail = index == #RAINBOW
		s:group(if isOnTail then "Tail" else "Back", function()
			s:box("Spike", Vector3.new(0.36, 1.0, 0.7), spikePositions[index] + Vector3.new(0, 0.12, 0), color, {
				material = Enum.Material.Neon,
				anim = if isOnTail then { kind = "Tail", hinge = Vector3.new(0, 3.2, 2) } else nil,
			})
		end)
	end

	s:group("Tail", function()
		Anatomy.tail(s, {
			Vector3.new(0, 3.2, 2),
			Vector3.new(0, 2.8, 3.3),
			Vector3.new(0, 2.6, 4.5),
			Vector3.new(0, 2.7, 5.5),
		}, { 1.6, 1.2, 0.8, 0.4 }, skin)
	end)

	s:group("Aura", function()
		s:emit("Aura", Vector3.new(0, 4, 0.5), "fire", { color = RAINBOW_SEQUENCE, rate = 12, size = 1.2, spread = 180 })
		s:emit("Sparkles", Vector3.new(0, 6, 0), "sparkle", { color = RAINBOW_SEQUENCE, rate = 10, size = 0.5 })
		s:light(Vector3.new(0, 5, -1), rgb(255, 120, 200), 14, 1.6)
	end)

	s:socket("Headgear", Vector3.new(0, 6.65, -2.1), 2.3, { "Head", "Brow" })
	s:socket("Wings", Vector3.new(1, 4.3, -0.1), 3.4)
	s:socket("Tail", Vector3.new(0, 3.2, 2), 2.6)
	s:socket("Back", Vector3.new(0, 4.74, 0), 3.4, { "Body", "ChestPlate", "Neck" })
	s:socket("Aura", Vector3.new(0, 4, 0.3), 3.4)
end

return table.freeze(GOD)
