--[[
	EffectColors: the colours of the pet ability, mutation and meteor effects, shared by
	every TraitEffects module so a "money" popup always looks the same.
]]

local EffectColors = {
	WHITE = Color3.new(1, 1, 1),
	MONEY = Color3.fromRGB(120, 255, 90),
	GOLD = Color3.fromRGB(255, 210, 60),
	CRYSTAL = Color3.fromRGB(120, 220, 255),
	ELECTRIC = Color3.fromRGB(255, 240, 120),
	DIRT = Color3.fromRGB(122, 86, 52),
	DARK_DIRT = Color3.fromRGB(90, 62, 38),
	STORK = Color3.fromRGB(245, 245, 250),
	STORK_BEAK = Color3.fromRGB(255, 150, 50),
	FEATHER = Color3.fromRGB(220, 235, 255),
	TIME_SAVED = Color3.fromRGB(170, 225, 255),
	WATER = Color3.fromRGB(90, 190, 255),
	FOAM = Color3.fromRGB(225, 245, 255),
	STAR = Color3.fromRGB(255, 230, 110),
	DUST = Color3.fromRGB(196, 170, 120),
	DARK_DUST = Color3.fromRGB(160, 136, 96),
	ASTRAL = Color3.fromRGB(170, 160, 255),
	LAVA = Color3.fromRGB(255, 110, 30),
	LAVA_GLOW = Color3.fromRGB(255, 200, 60),
	STEAM = Color3.fromRGB(220, 220, 225),
	ICE = Color3.fromRGB(190, 235, 255),
	SHADOW = Color3.fromRGB(35, 15, 55),
	SHADOW_SPARK = Color3.fromRGB(120, 70, 200),
	SHADOW_MONEY = Color3.fromRGB(190, 150, 255),
	METEOR = Color3.fromRGB(255, 140, 60),
	METEOR_TRAIL = Color3.fromRGB(255, 200, 90),
	METEOR_ASH = Color3.fromRGB(90, 80, 80),
	METEOR_SPARK = Color3.fromRGB(255, 220, 120),
	ROCK = Color3.fromRGB(80, 70, 75),
	POPUP_OUTLINE = Color3.fromRGB(27, 27, 58),
	CONFETTI = table.freeze({
		Color3.fromRGB(255, 90, 160),
		Color3.fromRGB(255, 210, 60),
		Color3.fromRGB(70, 200, 255),
		Color3.fromRGB(120, 230, 90),
		Color3.fromRGB(190, 120, 255),
	}),
}

return table.freeze(EffectColors)
