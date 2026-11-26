--[[
	Legendary sculpts: iconic creatures with a signature detail each (glowing eyes, fire,
	rainbow mane...), ~6-7 studs tall.
]]

local Anatomy = require(script.Parent.Anatomy)

local function rgb(red: number, green: number, blue: number): Color3
	return Color3.fromRGB(red, green, blue)
end

local DARK = rgb(40, 36, 46)
local WHITE = Color3.new(1, 1, 1)
local NEON = { material = Enum.Material.Neon }

local Legendary = {}

function Legendary.AlphaWolf(s)
	local fur = rgb(132, 142, 164)
	local furDark = rgb(78, 86, 110)
	local furLight = rgb(236, 240, 250)
	local ice = rgb(120, 220, 255)
	s:setScale(1.12)

	s:mirror(function(side)
		Anatomy.leg(s, Vector3.new(side * 0.8, 2.1, -1.2), 0.7, fur, furLight)
		Anatomy.leg(s, Vector3.new(side * 0.85, 2.1, 1.5), 0.75, fur, furLight)
	end)
	s:roundBox("Body", Vector3.new(2.4, 2.1, 4), Vector3.new(0, 3.05, 0.2), fur, 0.35)
	s:roundBox("Saddle", Vector3.new(2.2, 0.6, 3), Vector3.new(0, 3.95, 0.5), furDark, 0.2)
	s:box("Belly", Vector3.new(1.7, 0.1, 3), Vector3.new(0, 1.98, 0.3), furLight)

	-- Fluffy chest ruff.
	s:roundBox("Ruff", Vector3.new(2.3, 2.2, 1.3), Vector3.new(0, 3.3, -1.65), furLight, 0.35)
	for _, tuft in { Vector3.new(-0.7, 2.35, -2.05), Vector3.new(0, 2.2, -2.1), Vector3.new(0.7, 2.35, -2.05) } do
		s:roundBox("Ruff", Vector3.new(0.7, 0.8, 0.6), tuft, furLight, 0.12)
	end

	-- Neck and head.
	s:box("Neck", Vector3.new(1.4, 1.4, 1.3), Vector3.new(0, 4.3, -2.0), fur)
	s:roundBox("Head", Vector3.new(2, 1.8, 1.8), Vector3.new(0, 5.05, -2.6), fur, 0.3)
	s:box("Mask", Vector3.new(2.02, 0.55, 1.4), Vector3.new(0, 5.71, -2.5), furDark)
	s:roundBox("Snout", Vector3.new(1.05, 0.8, 1.05), Vector3.new(0, 4.6, -3.8), furLight, 0.18)
	s:box("Nose", Vector3.new(0.42, 0.3, 0.26), Vector3.new(0, 4.87, -4.3), DARK)
	Anatomy.smile(s, Vector3.new(0, 4.37, -4.34), 0.32, DARK)
	s:mirror(function(side)
		s:roundBox("Cheek", Vector3.new(0.4, 0.6, 0.8), Vector3.new(side * 1.05, 4.55, -2.9), furLight, 0.1)
	end)
	s:eyes({ center = Vector3.new(0, 5.17, -3.52), spacing = 1, size = Vector2.new(0.4, 0.5), color = rgb(30, 90, 160) })
	Anatomy.pointyEars(s, Vector3.new(0, 5.87, -2.35), 1.25, 1.05, 0.62, fur, furLight, 8)

	s:group("Tail", function()
		Anatomy.tail(s, {
			Vector3.new(0, 3.6, 2.1),
			Vector3.new(0, 4.1, 2.9),
			Vector3.new(0, 4.9, 3.3),
		}, { Vector2.new(0.75, 0.75), Vector2.new(0.95, 0.95), Vector2.new(0.9, 0.9) }, fur, { size = Vector3.new(0.85, 0.85, 0.9), color = furLight })
	end)

	s:group("Aura", function()
		s:emit("Frost", Vector3.new(0, 4, 0), "sparkle", { color = ice, rate = 4, size = 0.4 })
	end)

	s:socket("Headgear", Vector3.new(0, 5.95, -2.6), 2, { "Head", "Mask" })
	s:socket("Wings", Vector3.new(1, 3.8, -0.4), 4)
	s:socket("Tail", Vector3.new(0, 3.6, 2.1), 2.1)
	s:socket("Back", Vector3.new(0, 4.25, 0.5), 4, { "Body", "Saddle" })
	s:socket("Aura", Vector3.new(0, 3.5, 0), 4)
end

function Legendary.Orca(s)
	local black = rgb(34, 36, 48)
	local white = rgb(245, 248, 255)
	local y = 2.6
	s:setFloating(true)
	s:setScale(1.3)

	s:roundBox("Body", Vector3.new(2.9, 2.6, 3.8), Vector3.new(0, y, 0.1), black, 0.45)
	s:roundBox("Head", Vector3.new(2.7, 2.4, 1.6), Vector3.new(0, y + 0.02, -2.3), black, 0.45)
	s:roundBox("Belly", Vector3.new(2.2, 1, 4.6), Vector3.new(0, y - 0.9, -0.5), white, 0.3)
	s:roundBox("Chin", Vector3.new(2.3, 0.8, 0.4), Vector3.new(0, y - 0.55, -3.0), white, 0.15)
	s:mirror(function(side)
		-- Classic white patch above each eye, and a grey saddle behind the fin.
		s:roundBox("EyePatch", Vector3.new(0.06, 0.6, 1), Vector3.new(side * 1.37, y + 0.45, -2.55), white, 0.02)
		s:box("Saddle", Vector3.new(0.06, 0.7, 1.4), Vector3.new(side * 1.46, y + 0.6, 1), rgb(120, 126, 140))
		s:roundBox("Flipper", Vector3.new(1.5, 0.28, 1), CFrame.new(side * 1.85, y - 0.7, -1) * CFrame.Angles(0, 0, math.rad(side * -30)), black, 0.1, { anim = { kind = "Fin", hinge = Vector3.new(side * 1.4, y - 0.5, -1) } })
	end)
	-- Tall dorsal fin.
	s:group("Back", function()
		s:piece(function()
			s:wedge("DorsalFin", Vector3.new(0.34, 2.1, 1.5), CFrame.new(0, y + 2.25, 0.25), black)
			s:box("DorsalFin", Vector3.new(0.34, 1.2, 0.5), Vector3.new(0, y + 1.8, 1.25), black)
		end)
	end)

	local tailAnim = { kind = "Tail", hinge = Vector3.new(0, y, 1.9) }
	s:roundBox("Tail", Vector3.new(1.8, 1.7, 1.4), Vector3.new(0, y + 0.2, 2.5), black, 0.3, { anim = tailAnim })
	s:roundBox("Tail", Vector3.new(1.1, 1.1, 1.3), Vector3.new(0, y + 0.45, 3.6), black, 0.2, { anim = tailAnim })
	s:mirror(function(side)
		s:roundBox("TailFluke", Vector3.new(1.6, 0.26, 1), CFrame.new(side * 0.85, y + 0.55, 4.45) * CFrame.Angles(0, math.rad(side * -25), 0), black, 0.08, { anim = tailAnim })
	end)

	s:eyes({ center = Vector3.new(0, y + 0.35, -3.12), spacing = 1.25, size = Vector2.new(0.46, 0.6) })
	Anatomy.blush(s, Vector3.new(0, y - 0.1, -3.12), 1.9)
	Anatomy.smile(s, Vector3.new(0, y - 0.32, -3.21), 0.4, rgb(255, 120, 150))
	s:group("Aura", function()
		s:emit("Bubbles", Vector3.new(0, y + 1.6, -0.5), "sparkle", { color = rgb(170, 225, 255), rate = 3 })
	end)

	s:socket("Headgear", Vector3.new(0, y + 1.22, -2.3), 2.7, { "Head", "Body" })
	s:socket("Wings", Vector3.new(1.25, y + 0.3, -0.3), 3.8)
	s:socket("Back", Vector3.new(0, y + 1.3, 0.25), 3.8)
	s:socket("Aura", Vector3.new(0, y, 0), 3.8)
end

function Legendary.Mammoth(s)
	local fur = rgb(152, 96, 60)
	local furDark = rgb(112, 68, 42)
	local skin = rgb(176, 120, 84)
	local tusk = rgb(252, 244, 222)
	s:setScale(1.15)

	s:mirror(function(side)
		Anatomy.leg(s, Vector3.new(side * 1.05, 1.9, -1.2), 1.05, fur, furDark, { hoof = true })
		Anatomy.leg(s, Vector3.new(side * 1.05, 1.9, 1.5), 1.05, fur, furDark, { hoof = true })
	end)
	s:roundBox("Body", Vector3.new(3.4, 2.8, 4.4), Vector3.new(0, 3.3, 0.2), fur, 0.5)
	s:roundBox("Hump", Vector3.new(2.8, 1, 2.4), Vector3.new(0, 4.8, -0.6), fur, 0.35)
	-- Shaggy fringe hanging all around the belly.
	for index = 0, 9 do
		local z = -1.8 + index * 0.45
		s:mirror(function(side)
			s:box("Fringe", Vector3.new(0.3, 1.1, 0.42), Vector3.new(side * 1.62, 1.95 + (index % 2) * 0.12, z), furDark)
		end)
	end
	for index = -2, 2 do
		s:box("Fringe", Vector3.new(0.5, 1, 0.3), Vector3.new(index * 0.6, 2, 2.35), furDark)
	end

	-- Head with domed top, small ears, trunk and tusks.
	s:roundBox("Head", Vector3.new(2.6, 2.4, 2), Vector3.new(0, 4.3, -2.45), fur, 0.4)
	s:roundBox("Dome", Vector3.new(2, 0.9, 1.5), Vector3.new(0, 5.65, -2.35), furDark, 0.3)
	s:mirror(function(side)
		s:roundBox("Ear", Vector3.new(0.4, 1, 0.9), Vector3.new(side * 1.45, 4.6, -2.1), furDark, 0.12)
		s:chain("Tusk", {
			Vector3.new(side * 0.75, 3.55, -3.35),
			Vector3.new(side * 0.95, 2.9, -4.1),
			Vector3.new(side * 1.05, 2.75, -4.9),
			Vector3.new(side * 0.9, 3.25, -5.5),
			Vector3.new(side * 0.6, 3.85, -5.6),
		}, { 0.44, 0.4, 0.34, 0.26, 0.14 }, tusk)
	end)
	s:chain("Trunk", {
		Vector3.new(0, 3.9, -3.4),
		Vector3.new(0, 3.1, -3.75),
		Vector3.new(0, 2.3, -3.85),
		Vector3.new(0, 1.7, -3.65),
		Vector3.new(0, 1.55, -3.2),
	}, { 0.9, 0.8, 0.7, 0.6, 0.5 }, skin)
	s:eyes({ center = Vector3.new(0, 4.75, -3.47), spacing = 1.3, size = Vector2.new(0.4, 0.52) })
	Anatomy.blush(s, Vector3.new(0, 4.25, -3.47), 1.95)

	s:group("Tail", function()
		Anatomy.tail(s, { Vector3.new(0, 3.6, 2.4), Vector3.new(0, 3, 2.9) }, { 0.35, 0.3 }, fur, { size = Vector3.new(0.5, 0.6, 0.5), color = furDark })
	end)
	s:group("Aura", function()
		s:emit("Snow", Vector3.new(0, 6, 0), "sparkle", { color = rgb(235, 245, 255), rate = 3, size = 0.35 })
	end)

	s:socket("Headgear", Vector3.new(0, 6.1, -2.35), 2.6, { "Head", "Dome" })
	s:socket("Wings", Vector3.new(1.4, 4.2, -0.4), 4.4)
	s:socket("Tail", Vector3.new(0, 3.6, 2.4), 2.8)
	s:socket("Back", Vector3.new(0, 5.3, -0.4), 4.4, { "Body", "Hump" })
	s:socket("Aura", Vector3.new(0, 3.8, 0), 4.4)
end

function Legendary.Unicorn(s)
	local coat = rgb(250, 248, 255)
	local coatShade = rgb(228, 222, 246)
	local gold = rgb(255, 210, 70)
	local rainbow = {
		rgb(255, 110, 150),
		rgb(255, 170, 90),
		rgb(255, 230, 110),
		rgb(130, 230, 150),
		rgb(110, 190, 255),
		rgb(185, 140, 255),
	}
	s:setScale(1.1)

	s:mirror(function(side)
		Anatomy.leg(s, Vector3.new(side * 0.7, 2.5, -1.2), 0.62, coat, gold, { hoof = true })
		Anatomy.leg(s, Vector3.new(side * 0.72, 2.5, 1.3), 0.66, coat, gold, { hoof = true })
	end)
	s:roundBox("Body", Vector3.new(2.2, 2, 3.8), Vector3.new(0, 3.4, 0.1), coat, 0.35)
	s:box("Belly", Vector3.new(1.6, 0.1, 2.8), Vector3.new(0, 2.38, 0.2), coatShade)

	-- Neck and head, leaning forward.
	s:chain("Neck", { Vector3.new(0, 3.8, -1.4), Vector3.new(0, 5, -1.9) }, { Vector2.new(1.1, 1.3), Vector2.new(0.95, 1.1) }, coat)
	s:roundBox("Head", Vector3.new(1.5, 1.5, 1.8), Vector3.new(0, 5.6, -2.3), coat, 0.25)
	s:roundBox("Muzzle", Vector3.new(1.1, 0.85, 0.8), Vector3.new(0, 5.15, -3.3), coatShade, 0.18)
	s:mirror(function(side)
		s:box("Nostril", Vector3.new(0.14, 0.1, 0.05), Vector3.new(side * 0.22, 5.3, -3.71), rgb(200, 150, 190))
	end)
	Anatomy.smile(s, Vector3.new(0, 4.95, -3.71), 0.3, rgb(200, 150, 190))
	s:eyes({ center = Vector3.new(0, 5.82, -3.21), spacing = 0.86, size = Vector2.new(0.38, 0.5) })
	s:mirror(function(side)
		s:box("Lash", Vector3.new(0.1, 0.16, 0.05), Vector3.new(side * 0.68, 6.12, -3.22), DARK)
	end)
	Anatomy.blush(s, Vector3.new(0, 5.45, -3.21), 1.2)
	Anatomy.pointyEars(s, Vector3.new(0, 6.3, -2.05), 0.95, 0.75, 0.42, coat, rgb(255, 200, 225), 6)

	-- Golden spiral horn.
	local hornPoints, hornWidths, hornColors = {}, {}, {}
	for index = 0, 4 do
		local t = index / 4
		table.insert(hornPoints, Vector3.new(0, 6.3 + t * 1.5, -2.65 - t * 0.7))
		table.insert(hornWidths, 0.42 - t * 0.32)
		table.insert(hornColors, if index % 2 == 0 then gold else rgb(255, 240, 160))
	end
	s:group("Headgear", function()
		s:chain("Horn", hornPoints, hornWidths, hornColors, { material = Enum.Material.Neon })
		s:light(Vector3.new(0, 7.4, -2.9), gold, 7, 1)
	end)

	-- Rainbow mane down the neck and a rainbow tail.
	for index, color in rainbow do
		local t = (index - 1) / (#rainbow - 1)
		local height = 6.4 - t * 2.5
		-- Along the back of the head, then down the back of the neck.
		local z = if height > 5.2 then -1.38 else -1.4 - (height - 3.8) / 1.2 * 0.5 + 0.62
		local position = Vector3.new(0, height, z)
		s:roundBox("Mane", Vector3.new(1.25, 0.6, 0.62), position, color, 0.1)
		s:roundBox("Mane", Vector3.new(0.3, 0.5, 0.5), position + Vector3.new(0.7, -0.22, 0.05), color, 0.06)
	end
	s:roundBox("Forelock", Vector3.new(0.9, 0.5, 0.5), Vector3.new(0, 6.42, -2.9), rainbow[1], 0.1)
	local tailPoints = {
		Vector3.new(0, 4, 2),
		Vector3.new(0, 4, 2.7),
		Vector3.new(0, 3.5, 3.2),
		Vector3.new(0, 2.8, 3.4),
		Vector3.new(0, 2.1, 3.35),
		Vector3.new(0, 1.5, 3.2),
		Vector3.new(0, 1, 3),
	}
	s:group("Tail", function()
		Anatomy.tail(s, tailPoints, { 0.55, 0.75, 0.8, 0.8, 0.75, 0.65, 0.5 }, rainbow)
	end)

	s:group("Aura", function()
		s:emit("Sparkles", Vector3.new(0, 4.5, 0), "sparkle", { color = rgb(255, 210, 245), rate = 6, size = 0.4 })
	end)

	s:socket("Headgear", Vector3.new(0, 6.35, -2.3), 1.5, { "Head", "Forelock", "Mane" })
	s:socket("Wings", Vector3.new(0.85, 4, -0.3), 3.8)
	s:socket("Tail", Vector3.new(0, 4, 2), 2)
	s:socket("Back", Vector3.new(0, 4.4, 0.4), 3.8)
	s:socket("Aura", Vector3.new(0, 3.8, 0), 3.8)
end

function Legendary.Phoenix(s)
	local red = rgb(240, 70, 40)
	local orange = rgb(255, 140, 30)
	local gold = rgb(255, 210, 60)
	local flame = rgb(255, 235, 120)
	local y = 3.2
	s:setFloating(true)
	s:setScale(1.15)

	s:roundBox("Body", Vector3.new(2, 2.2, 2.6), Vector3.new(0, y, 0.2), red, 0.4)
	s:roundBox("Chest", Vector3.new(1.6, 1.8, 0.9), Vector3.new(0, y + 0.1, -1), gold, 0.3)
	s:roundBox("Head", Vector3.new(1.6, 1.5, 1.6), Vector3.new(0, y + 1.75, -0.9), red, 0.3)
	s:box("Beak", Vector3.new(0.42, 0.32, 0.5), Vector3.new(0, y + 1.5, -1.9), gold)
	s:box("Beak", Vector3.new(0.24, 0.2, 0.3), Vector3.new(0, y + 1.42, -2.25), orange)
	s:eyes({ center = Vector3.new(0, y + 1.85, -1.71), spacing = 0.72, size = Vector2.new(0.34, 0.46) })
	Anatomy.blush(s, Vector3.new(0, y + 1.5, -1.71), 1.1, rgb(255, 200, 120))

	-- Flame crest.
	s:group("Headgear", function()
		for index, offset in { Vector3.new(0, 0.55, -0.1), Vector3.new(0, 0.75, 0.35), Vector3.new(0, 0.45, 0.75) } do
			local base = Vector3.new(0, y + 2.5, -0.9) + offset
			s:beam("Crest", Vector3.new(0, y + 2.3, base.Z), base + Vector3.new(0, 0.5, 0.25 * index), 0.28, if index == 2 then flame else orange, NEON)
		end
	end)

	-- Wings spread wide, burning at the tips.
	s:group("Wings", function()
		s:mirror(function(side)
			Anatomy.featherWing(s, side, Vector3.new(side * 0.9, y + 0.6, 0.1), 3.6, 2.4, { red, orange, gold }, { lift = 25, sweep = 10, neonTips = true })
		end)
	end)

	-- Long trailing tail feathers.
	s:group("Tail", function()
		for index = -1, 1 do
			local start = Vector3.new(index * 0.35, y - 0.3, 1.3)
			local points = {
				start,
				start + Vector3.new(index * 0.3, -0.5, 1.2),
				start + Vector3.new(index * 0.6, -0.7, 2.4),
				start + Vector3.new(index * 0.8, -0.4, 3.3),
			}
			Anatomy.tail(s, points, { 0.4, 0.4, 0.34, 0.24 }, { red, orange, flame }, { size = Vector3.new(0.6, 0.2, 0.8), color = flame, material = Enum.Material.Neon })
		end
	end)
	s:mirror(function(side)
		s:box("Talon", Vector3.new(0.3, 0.6, 0.3), Vector3.new(side * 0.45, y - 1.3, 0.2), gold)
	end)

	s:group("Aura", function()
		s:emit("Fire", Vector3.new(0, y - 0.4, 0.6), "fire", { color = ColorSequence.new(rgb(255, 230, 90), rgb(255, 70, 30)), rate = 14, size = 1 })
		s:emit("Embers", Vector3.new(0, y + 1, 0), "sparkle", { color = rgb(255, 200, 80), rate = 6 })
		s:light(Vector3.new(0, y, 0), orange, 10, 1.6)
	end)

	s:socket("Headgear", Vector3.new(0, y + 2.5, -0.9), 1.6)
	s:socket("Wings", Vector3.new(0.9, y + 0.6, 0.1), 2.6)
	s:socket("Tail", Vector3.new(0, y - 0.3, 1.3), 2.2)
	s:socket("Back", Vector3.new(0, y + 1.1, 0.5), 2.6)
	s:socket("Aura", Vector3.new(0, y, 0.2), 2.6)
end

function Legendary.TRex(s)
	local skin = rgb(98, 182, 70)
	local skinDark = rgb(62, 128, 50)
	local belly = rgb(236, 226, 160)
	local mouth = rgb(205, 60, 80)
	s:setScale(1.18)

	-- Powerful legs and a leaning body.
	s:mirror(function(side)
		s:roundBox("Thigh", Vector3.new(1.2, 2, 1.8), Vector3.new(side * 1.05, 2.4, 0.6), skin, 0.3)
		Anatomy.leg(s, Vector3.new(side * 1.05, 1.6, 0.4), 0.85, skin, skinDark, { toes = WHITE })
	end)
	local bodyFrame = CFrame.new(0, 3.5, 0.4) * CFrame.Angles(math.rad(-18), 0, 0)
	s:roundBox("Body", Vector3.new(2.4, 2.6, 3.4), bodyFrame, skin, 0.4)
	s:roundBox("Belly", Vector3.new(1.8, 2, 0.4), bodyFrame * CFrame.new(0, -0.1, -1.6), belly, 0.15)
	for index = 0, 3 do
		s:box("Stripe", Vector3.new(2.42, 0.3, 0.4), bodyFrame * CFrame.new(0, 1.15, -0.9 + index * 0.65), skinDark)
	end
	-- Tiny arms.
	s:mirror(function(side)
		s:beam("Arm", Vector3.new(side * 1.1, 3.8, -1.2), Vector3.new(side * 1.15, 3.3, -1.75), 0.38, skin)
		s:box("Claw", Vector3.new(0.3, 0.2, 0.2), Vector3.new(side * 1.15, 3.18, -1.86), WHITE)
	end)

	-- Big head with an open, smiling jaw.
	s:roundBox("Neck", Vector3.new(1.8, 1.6, 1.4), Vector3.new(0, 4.9, -1.1), skin, 0.3)
	s:roundBox("Head", Vector3.new(2.3, 1.7, 2.8), Vector3.new(0, 5.8, -2.1), skin, 0.35)
	s:roundBox("Jaw", Vector3.new(2, 0.6, 2.3), Vector3.new(0, 4.65, -2.35), belly, 0.15)
	s:box("Mouth", Vector3.new(1.8, 0.4, 2), Vector3.new(0, 5, -2.3), mouth)
	s:box("Tongue", Vector3.new(0.8, 0.12, 0.9), Vector3.new(0, 4.98, -2.7), rgb(255, 120, 140))
	for index = -2, 2 do
		s:box("Tooth", Vector3.new(0.18, 0.28, 0.14), Vector3.new(index * 0.38, 4.86, -3.42), WHITE)
	end
	s:mirror(function(side)
		s:box("Nostril", Vector3.new(0.16, 0.1, 0.05), Vector3.new(side * 0.35, 6.05, -3.52), skinDark)
		s:roundBox("Brow", Vector3.new(0.75, 0.3, 0.6), Vector3.new(side * 0.6, 6.7, -2.6), skinDark, 0.08)
	end)
	s:eyes({ center = Vector3.new(0, 6.25, -3.52), spacing = 1.25, size = Vector2.new(0.42, 0.54) })
	Anatomy.blush(s, Vector3.new(0, 5.82, -3.52), 1.8)
	-- Rounded spikes down the back.
	s:group("Back", function()
		for index = 0, 5 do
			local position = Vector3.new(0, 6.65 - index * 0.55, -1.6 + index * 0.75)
			s:roundBox("Spike", Vector3.new(0.3, 0.55, 0.55), position, skinDark, 0.08)
		end
	end)

	s:group("Tail", function()
		Anatomy.tail(s, {
			Vector3.new(0, 3.2, 2),
			Vector3.new(0, 2.8, 3.3),
			Vector3.new(0, 2.6, 4.5),
			Vector3.new(0, 2.7, 5.5),
		}, { 1.6, 1.2, 0.8, 0.4 }, skin)
	end)

	s:socket("Headgear", Vector3.new(0, 6.65, -2.1), 2.3, { "Head", "Brow" })
	s:socket("Wings", Vector3.new(1, 4.3, -0.1), 3.4)
	s:socket("Tail", Vector3.new(0, 3.2, 2), 2.6)
	s:socket("Back", Vector3.new(0, 4.74, 0), 3.4, { "Body", "Stripe", "Neck" })
	s:socket("Aura", Vector3.new(0, 4, 0.3), 3.4)
end

function Legendary.BananaGorilla(s)
	local fur = rgb(64, 64, 78)
	local furLight = rgb(120, 122, 138)
	local face = rgb(150, 136, 128)
	local banana = rgb(255, 222, 50)
	local bananaTip = rgb(110, 80, 40)
	s:setScale(1.12)

	-- Knuckle-walking stance: short legs, long arms down to the ground.
	s:mirror(function(side)
		Anatomy.leg(s, Vector3.new(side * 0.8, 2.0, 1.1), 0.85, fur, face)
		s:roundBox("Shoulder", Vector3.new(1.2, 1.3, 1.3), Vector3.new(side * 1.55, 4.3, -0.6), fur, 0.25)
		s:box("Arm", Vector3.new(0.95, 3.7, 0.95), Vector3.new(side * 1.65, 2.4, -0.85), fur)
		s:roundBox("Hand", Vector3.new(1.05, 0.6, 1.1), Vector3.new(side * 1.65, 0.3, -1), face, 0.14)
	end)
	s:roundBox("Body", Vector3.new(2.8, 2.9, 2.6), Vector3.new(0, 3.3, 0.3), fur, 0.45)
	s:roundBox("SilverBack", Vector3.new(2.4, 1.4, 1.6), Vector3.new(0, 4.25, 0.9), furLight, 0.3)
	s:roundBox("Chest", Vector3.new(2, 1.8, 0.4), Vector3.new(0, 3.5, -1.0), face, 0.12)

	-- Head.
	s:roundBox("Head", Vector3.new(2.1, 2, 1.8), Vector3.new(0, 5.4, -0.6), fur, 0.35)
	s:roundBox("Brow", Vector3.new(1.9, 0.4, 0.5), Vector3.new(0, 5.95, -1.45), fur, 0.1)
	s:roundBox("Face", Vector3.new(1.7, 1.3, 0.4), Vector3.new(0, 5.35, -1.55), face, 0.15)
	s:roundBox("Muzzle", Vector3.new(1.2, 0.7, 0.45), Vector3.new(0, 4.95, -1.85), face, 0.12)
	s:mirror(function(side)
		s:box("Nostril", Vector3.new(0.16, 0.12, 0.05), Vector3.new(side * 0.18, 5.15, -2.08), DARK)
		s:roundBox("Ear", Vector3.new(0.3, 0.55, 0.5), Vector3.new(side * 1.12, 5.45, -0.5), face, 0.08)
	end)
	Anatomy.smile(s, Vector3.new(0, 4.82, -2.09), 0.44, DARK)
	s:eyes({ center = Vector3.new(0, 5.58, -1.76), spacing = 0.8, size = Vector2.new(0.36, 0.46) })

	-- Banana peel hat and a banana in hand.
	s:group("Headgear", function()
		s:piece(function()
			s:roundBox("BananaHat", Vector3.new(0.7, 0.7, 0.7), Vector3.new(0, 6.65, -0.6), banana, 0.12)
			s:box("BananaStem", Vector3.new(0.2, 0.3, 0.2), Vector3.new(0, 7.1, -0.6), bananaTip)
			for index, angle in { 0, 90, 180, 270 } do
				local frame = CFrame.new(0, 6.5, -0.6) * CFrame.Angles(0, math.rad(angle + 45), 0) * CFrame.new(0, 0, -0.55) * CFrame.Angles(math.rad(-50), 0, 0)
				s:box("BananaPeel", Vector3.new(0.4, 0.12, 0.8), frame, if index % 2 == 0 then banana else rgb(250, 235, 120))
			end
		end)
		s:emit("Bananas", Vector3.new(0, 7, -0.6), "sparkle", { color = banana, rate = 4, size = 0.4 })
	end)
	s:chain("Banana", {
		Vector3.new(1.65, 0.45, -1.35),
		Vector3.new(1.75, 1.1, -1.95),
		Vector3.new(1.7, 1.85, -2.25),
		Vector3.new(1.6, 2.5, -2.2),
	}, { 0.36, 0.42, 0.4, 0.3 }, banana)
	s:box("BananaTip", Vector3.new(0.16, 0.22, 0.16), Vector3.new(1.59, 2.65, -2.19), bananaTip)

	s:socket("Headgear", Vector3.new(0, 6.4, -0.6), 2.1, { "Head", "Brow" })
	s:socket("Wings", Vector3.new(1.15, 4.2, 0.6), 2.6)
	s:socket("Tail", Vector3.new(0, 3, 1.5), 2.9)
	s:socket("Back", Vector3.new(0, 4.95, 0.9), 2.6, { "Body", "SilverBack" })
	s:socket("Aura", Vector3.new(0, 3.5, 0.3), 2.6)
end

return table.freeze(Legendary)
