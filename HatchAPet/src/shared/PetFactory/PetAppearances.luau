--[[
	Voxel look of every pet: archetype + palette + features (+ optional proportions).
	Used whenever no hand-made / ForgeGUI model exists in ReplicatedStorage.PetModels.
]]

local function rgb(red: number, green: number, blue: number): Color3
	return Color3.fromRGB(red, green, blue)
end

local WHITE = rgb(248, 248, 252)
local CREAM = rgb(245, 230, 195)
local DARK = rgb(45, 45, 55)

return table.freeze({
	-- Common
	Bunny = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(2.4, 2, 2.8), headSize = Vector3.new(2.2, 2, 2), legHeight = 0.8 },
		palette = { primary = WHITE, secondary = WHITE, accent = rgb(255, 160, 200) },
		features = { "earsLong", "tailPuff", "cheeks" },
	},
	Chick = {
		archetype = "biped",
		proportions = { bodySize = Vector3.new(2.4, 2.2, 2.2), headSize = Vector3.new(2, 1.8, 1.8), legHeight = 0.5 },
		palette = { primary = rgb(255, 222, 60), secondary = rgb(255, 240, 150), accent = rgb(255, 140, 30), legs = rgb(255, 140, 30) },
		features = { "beak", "wingsSmall", "cheeks" },
	},
	Piglet = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(3, 2.2, 3.6), headSize = Vector3.new(2.4, 2.2, 2) },
		palette = { primary = rgb(255, 175, 195), secondary = rgb(255, 135, 165), accent = rgb(255, 135, 165) },
		features = { "snoutPig", "earsPointy", "tailCurly" },
	},
	Frog = {
		archetype = "blob",
		proportions = { bodySize = Vector3.new(3.2, 2.2, 3) },
		palette = { primary = rgb(90, 205, 70), secondary = rgb(205, 245, 130), accent = rgb(255, 120, 150) },
		features = { "frogEyes", "belly", "cheeks" },
	},
	Hamster = {
		archetype = "blob",
		proportions = { bodySize = Vector3.new(3, 2.6, 3) },
		palette = { primary = rgb(240, 170, 90), secondary = CREAM, accent = rgb(255, 150, 180) },
		features = { "earsRound", "belly", "cheeks" },
	},
	Snail = {
		archetype = "lowlong",
		proportions = { bodySize = Vector3.new(1.8, 1, 3.6), headSize = Vector3.new(1.6, 1.4, 1.4), legHeight = 0 },
		palette = { primary = rgb(195, 230, 125), secondary = rgb(255, 225, 120), accent = rgb(255, 130, 60) },
		features = { "snailShell", "antennae" },
	},

	-- Uncommon
	Raccoon = {
		archetype = "quadruped",
		palette = { primary = rgb(135, 135, 148), secondary = rgb(230, 230, 236), accent = DARK },
		features = { "earsPointy", "mask", "muzzle", "tailBushy" },
	},
	Fox = {
		archetype = "quadruped",
		palette = { primary = rgb(255, 130, 40), secondary = WHITE, accent = DARK, legs = DARK },
		features = { "earsPointy", "muzzle", "tailBushy" },
	},
	Penguin = {
		archetype = "biped",
		proportions = { bodySize = Vector3.new(2.6, 3, 2.4), legHeight = 0.5 },
		palette = { primary = rgb(40, 42, 60), secondary = WHITE, accent = rgb(255, 160, 30), legs = rgb(255, 160, 30) },
		features = { "belly", "beak", "wingsSmall", "cheeks" },
	},
	Turtle = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(3, 1.4, 3.6), headSize = Vector3.new(1.6, 1.5, 1.6), legHeight = 0.8 },
		palette = { primary = rgb(130, 205, 95), secondary = rgb(205, 185, 90), accent = rgb(60, 140, 65) },
		features = { "shell" },
	},
	ToastieCat = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(2.6, 2, 3.4) },
		palette = { primary = rgb(255, 175, 85), secondary = CREAM, accent = rgb(240, 200, 130) },
		features = { "toast", "earsPointy", "muzzle", "tailLong" },
	},
	MushroomBlob = {
		archetype = "blob",
		proportions = { bodySize = Vector3.new(2.8, 2.6, 2.8) },
		palette = { primary = CREAM, secondary = WHITE, accent = rgb(235, 50, 55) },
		features = { "mushroomCap", "cheeks" },
	},

	-- Rare
	Panda = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(3.2, 2.6, 3.8), headSize = Vector3.new(2.6, 2.4, 2.2) },
		palette = { primary = WHITE, secondary = DARK, accent = DARK, legs = DARK, ears = DARK },
		features = { "earsRound", "eyePatches", "muzzle" },
	},
	Owl = {
		archetype = "biped",
		proportions = { bodySize = Vector3.new(2.6, 2.8, 2.4), headSize = Vector3.new(2.6, 2.2, 2.2), legHeight = 0.5 },
		palette = { primary = rgb(150, 100, 60), secondary = CREAM, accent = rgb(255, 160, 30), legs = rgb(255, 160, 30) },
		features = { "eyeRings", "beak", "wingsSmall", "tufts", "belly", "talons" },
	},
	Capybara = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(3.2, 2.4, 4.2), headSize = Vector3.new(2.4, 2.2, 2.6), legHeight = 0.9 },
		palette = { primary = rgb(175, 125, 75), secondary = rgb(135, 92, 52), accent = rgb(135, 92, 52) },
		features = { "muzzle", "earsRound", "hatOrange" },
	},
	Raptor = {
		archetype = "dino",
		proportions = { bodySize = Vector3.new(2, 2, 3.2), headSize = Vector3.new(1.8, 1.5, 2.4), legHeight = 1.4 },
		palette = { primary = rgb(60, 175, 145), secondary = CREAM, accent = rgb(235, 95, 45) },
		features = { "spikes", "teeth", "talons" },
	},
	SharkoSneakers = {
		archetype = "biped",
		proportions = { bodySize = Vector3.new(2.6, 3.2, 2.6), headSize = Vector3.new(2.6, 1.8, 2.6), legHeight = 1 },
		palette = { primary = rgb(95, 140, 200), secondary = WHITE, accent = rgb(255, 60, 60) },
		features = { "dorsalFin", "teeth", "sneakers", "belly", "tailFin" },
	},
	LuckyCat = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(2.6, 2.2, 3), headSize = Vector3.new(2.6, 2.4, 2.2), legHeight = 0.9 },
		palette = { primary = WHITE, secondary = rgb(255, 170, 70), accent = rgb(230, 50, 60) },
		features = { "earsPointy", "bellCollar", "muzzle", "cheeks", "tailLong" },
	},

	-- Super Rare
	Axolotl = {
		archetype = "lowlong",
		palette = { primary = rgb(255, 175, 205), secondary = rgb(255, 225, 235), accent = rgb(255, 80, 160) },
		features = { "gills", "belly", "cheeks" },
	},
	PolarBear = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(3.4, 2.8, 4.4), headSize = Vector3.new(2.4, 2.2, 2.4) },
		palette = { primary = rgb(242, 246, 255), secondary = rgb(215, 225, 240), accent = DARK },
		features = { "earsRound", "muzzle", "scarf" },
	},
	JellySlime = {
		archetype = "blob",
		palette = { primary = rgb(90, 220, 255), secondary = rgb(230, 255, 255), accent = rgb(255, 120, 230) },
		features = { "jelly", "cheeks" },
	},
	Flamingo = {
		archetype = "biped",
		proportions = { bodySize = Vector3.new(2.4, 2.4, 2.8), headSize = Vector3.new(1.8, 1.8, 1.8), legHeight = 2.2 },
		palette = { primary = rgb(255, 130, 170), secondary = rgb(255, 190, 210), accent = rgb(40, 40, 50), legs = rgb(255, 110, 150) },
		features = { "beak", "wingsSmall", "cheeks", "tailFeathers" },
	},
	WitchCat = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(2.4, 2, 3.2), headSize = Vector3.new(2.4, 2.2, 2) },
		palette = { primary = rgb(52, 48, 66), secondary = rgb(150, 90, 210), accent = rgb(150, 255, 120), eye = rgb(150, 255, 120) },
		features = { "earsPointy", "witchHat", "muzzle", "tailLong", "glowEyes" },
	},
	Stegosaurus = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(3.2, 2.6, 4.6), headSize = Vector3.new(1.8, 1.6, 2), legHeight = 1.1 },
		palette = { primary = rgb(120, 180, 90), secondary = rgb(230, 220, 160), accent = rgb(230, 110, 60) },
		features = { "sail", "tailLong", "belly", "cheeks" },
	},

	-- Epic
	Triceratops = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(3.4, 2.6, 4.6), headSize = Vector3.new(2.6, 2.2, 2.4) },
		palette = { primary = rgb(235, 150, 60), secondary = CREAM, accent = rgb(205, 80, 60) },
		features = { "hornsTrike", "tailLong", "belly" },
	},
	Lion = {
		archetype = "quadruped",
		palette = { primary = rgb(245, 185, 70), secondary = CREAM, accent = rgb(175, 90, 30) },
		features = { "mane", "earsRound", "muzzle", "tailLong" },
	},
	Narwhal = {
		archetype = "floater",
		proportions = { bodySize = Vector3.new(3, 2.6, 4.4) },
		palette = { primary = rgb(112, 146, 198), secondary = rgb(236, 242, 250), accent = rgb(252, 244, 220) },
		features = { "hornSingle", "sideFins", "tailFin", "belly", "cheeks" },
	},
	Peacock = {
		archetype = "biped",
		proportions = { bodySize = Vector3.new(2.4, 2.6, 2.4), headSize = Vector3.new(1.8, 1.8, 1.8), legHeight = 1 },
		palette = { primary = rgb(40, 120, 220), secondary = rgb(60, 200, 150), accent = rgb(255, 200, 60), legs = rgb(150, 150, 160) },
		features = { "beak", "comb", "tailFeathers", "wingsSmall", "talons" },
	},
	SpiritStag = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(2.6, 2.2, 3.8), headSize = Vector3.new(1.9, 2, 2.2), legHeight = 1.7 },
		palette = { primary = rgb(230, 246, 255), secondary = rgb(150, 230, 240), accent = rgb(120, 255, 230), eye = rgb(120, 255, 230) },
		features = { "hornsBack", "glowSpots", "hooves", "tailPuff", "glowEyes", "muzzle" },
	},
	DiscoLlama = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(2.6, 2.4, 3.6), headSize = Vector3.new(1.8, 2.4, 2), legHeight = 1.5 },
		palette = { primary = rgb(250, 200, 230), secondary = rgb(255, 240, 248), accent = rgb(180, 90, 255) },
		features = { "earsLong", "muzzle", "hooves", "stars", "neonStripes", "tailPuff" },
	},

	-- Legendary
	TRex = {
		archetype = "dino",
		palette = { primary = rgb(95, 175, 65), secondary = rgb(230, 220, 150), accent = rgb(60, 115, 45) },
		features = { "jaw", "spikes", "talons" },
	},
	Unicorn = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(2.8, 2.4, 4), headSize = Vector3.new(2, 2.2, 2.4), legHeight = 1.6 },
		palette = { primary = WHITE, secondary = rgb(255, 200, 230), accent = rgb(255, 215, 60) },
		features = { "hornSingle", "maneRainbow", "tailRainbow", "muzzle", "hooves" },
	},
	Mammoth = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(3.8, 3.2, 4.6), headSize = Vector3.new(2.8, 2.6, 2.2), legHeight = 1.4 },
		palette = { primary = rgb(140, 90, 55), secondary = rgb(105, 68, 42), accent = rgb(105, 68, 42) },
		features = { "trunk", "tusks", "earsRound", "tailLong" },
	},
	Phoenix = {
		archetype = "biped",
		proportions = { bodySize = Vector3.new(2.4, 2.6, 2.6), headSize = Vector3.new(1.9, 1.8, 1.8), legHeight = 0.8 },
		palette = { primary = rgb(255, 90, 40), secondary = rgb(255, 215, 60), accent = rgb(255, 150, 30), legs = rgb(255, 200, 60) },
		features = { "wingsBig", "beak", "tailFeathers", "fireTrail", "comb", "talons" },
	},
	BananaGorilla = {
		archetype = "biped",
		proportions = { bodySize = Vector3.new(3, 3, 2.4), headSize = Vector3.new(2.2, 2, 2), legHeight = 1 },
		palette = { primary = rgb(70, 70, 82), secondary = rgb(160, 145, 130), accent = rgb(255, 225, 50) },
		features = { "arms", "muzzle", "banana", "belly" },
	},
	AlphaWolf = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(2.6, 2.2, 3.8), headSize = Vector3.new(2, 2, 2.2), legHeight = 1.4 },
		palette = { primary = rgb(120, 130, 150), secondary = WHITE, accent = rgb(55, 62, 82), eye = rgb(120, 220, 255) },
		features = { "earsPointy", "muzzle", "mask", "tailBushy", "glowEyes" },
	},
	Orca = {
		archetype = "floater",
		proportions = { bodySize = Vector3.new(3.2, 2.8, 4.8) },
		palette = { primary = rgb(34, 36, 48), secondary = rgb(245, 248, 255), accent = rgb(120, 126, 140) },
		features = { "dorsalFin", "sideFins", "whaleTail", "tailFin", "belly", "cheeks" },
	},


	-- Mythic
	Dragon = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(3, 2.4, 4.4), headSize = Vector3.new(2.2, 2, 2.6) },
		palette = { primary = rgb(96, 64, 196), secondary = rgb(255, 206, 96), accent = rgb(232, 90, 200) },
		features = { "wingsBig", "spikes", "hornsBack", "tailLong", "belly", "teeth", "fireBreath", "talons" },
	},
	Kraken = {
		archetype = "floater",
		proportions = { bodySize = Vector3.new(3.4, 3.6, 3.4), legHeight = 2.2 },
		palette = { primary = rgb(150, 60, 205), secondary = rgb(235, 155, 255), accent = rgb(90, 240, 230) },
		features = { "tentacles", "glowSpots", "cheeks" },
	},
	Griffin = {
		archetype = "quadruped",
		proportions = { headSize = Vector3.new(2.2, 2.2, 2.2) },
		palette = { primary = rgb(210, 160, 80), secondary = rgb(255, 240, 180), accent = rgb(255, 200, 60), head = WHITE },
		features = { "beak", "wingsBig", "tufts", "tailLong", "talons" },
	},
	Spinosaurus = {
		archetype = "dino",
		palette = { primary = rgb(52, 150, 168), secondary = rgb(170, 224, 222), accent = rgb(255, 130, 50) },
		features = { "glowSail", "snoutLong", "teeth", "talons" },
	},
	RocketCroc = {
		archetype = "lowlong",
		palette = { primary = rgb(64, 186, 110), secondary = rgb(246, 232, 150), accent = rgb(40, 130, 76) },
		features = { "snoutLong", "teeth", "rockets", "spikes" },
	},
	ThunderBison = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(3.6, 3, 4.4), headSize = Vector3.new(2.6, 2.4, 2.2), legHeight = 1.2 },
		palette = { primary = rgb(110, 72, 45), secondary = rgb(72, 46, 30), accent = rgb(255, 230, 80) },
		features = { "hornsBack", "mane", "muzzle", "neonStripes", "hooves", "tailLong" },
	},

	-- Celestial
	StarPegasus = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(2.8, 2.4, 4), headSize = Vector3.new(2, 2.2, 2.4), legHeight = 1.6 },
		palette = { primary = rgb(58, 66, 150), secondary = rgb(200, 130, 255), accent = rgb(255, 240, 150) },
		features = { "wingsBig", "maneRainbow", "tailRainbow", "stars", "muzzle", "hooves" },
	},
	AstroCorgi = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(2.6, 2, 3.8), headSize = Vector3.new(2.2, 2, 2), legHeight = 0.7 },
		palette = { primary = rgb(240, 158, 70), secondary = WHITE, accent = rgb(90, 200, 255) },
		features = { "earsPointy", "muzzle", "rockets", "antennae", "tailPuff", "cheeks" },
	},
	SolarLion = {
		archetype = "quadruped",
		palette = { primary = rgb(255, 206, 90), secondary = rgb(255, 238, 180), accent = rgb(255, 140, 30), eye = rgb(255, 120, 30) },
		features = { "mane", "earsRound", "muzzle", "tailLong", "glowEyes", "fireTrail" },
	},
	MeteorAnkylo = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(3.6, 2.4, 4.6), headSize = Vector3.new(2.2, 1.8, 2), legHeight = 1 },
		palette = { primary = rgb(126, 104, 160), secondary = rgb(70, 62, 76), accent = rgb(255, 120, 30) },
		features = { "glowSpikes", "tailLong", "neonStripes", "cheeks", "fireTrail" },
	},
	CosmicWhale = {
		archetype = "floater",
		proportions = { bodySize = Vector3.new(3.8, 3.2, 6) },
		palette = { primary = rgb(52, 62, 150), secondary = rgb(196, 176, 246), accent = rgb(255, 120, 220), eye = rgb(110, 240, 255) },
		features = { "whaleTail", "tailFin", "sideFins", "belly", "stars", "glowSpots", "glowEyes" },
	},
	MoonRabbit = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(2.4, 2.2, 2.6), headSize = Vector3.new(2.2, 2, 2), legHeight = 0.8 },
		palette = { primary = rgb(246, 246, 255), secondary = rgb(214, 216, 240), accent = rgb(255, 236, 150) },
		features = { "earsLong", "tailPuff", "cheeks", "stars", "glowSpots" },
	},

	-- Divine
	SeraphEagle = {
		archetype = "biped",
		proportions = { bodySize = Vector3.new(2.6, 3, 2.4), headSize = Vector3.new(2.2, 2, 2), legHeight = 1 },
		palette = { primary = rgb(252, 250, 246), secondary = rgb(255, 240, 205), accent = rgb(255, 204, 70), legs = rgb(255, 204, 70) },
		features = { "beak", "wingsBig", "crown", "tailFeathers", "talons", "belly" },
	},
	MechaShark = {
		archetype = "floater",
		proportions = { bodySize = Vector3.new(3, 2.6, 5) },
		palette = { primary = rgb(128, 142, 168), secondary = rgb(208, 216, 232), accent = rgb(80, 230, 255), eye = rgb(80, 230, 255) },
		features = { "dorsalFin", "sideFins", "tailFin", "teeth", "neonStripes", "glowEyes", "rockets" },
	},
	Leviathan = {
		archetype = "lowlong",
		proportions = { bodySize = Vector3.new(2.4, 2, 5.6), headSize = Vector3.new(2.2, 1.8, 2.4) },
		palette = { primary = rgb(28, 140, 156), secondary = rgb(255, 204, 70), accent = rgb(240, 90, 190), eye = rgb(120, 255, 230) },
		features = { "snoutLong", "hornsBack", "dorsalFin", "glowSpots", "tailFin", "teeth", "glowEyes" },
	},
	TitanElephant = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(4, 3.4, 4.8), headSize = Vector3.new(3, 2.8, 2.4), legHeight = 1.6 },
		palette = { primary = rgb(170, 178, 202), secondary = rgb(250, 245, 232), accent = rgb(255, 204, 70), eye = rgb(90, 220, 255) },
		features = { "trunk", "tusks", "earsRound", "crown", "glowSpots", "tailLong" },
	},
	GalaxyKitsune = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(2.6, 2.2, 3.8), headSize = Vector3.new(2.2, 2, 2.2), legHeight = 1.4 },
		palette = { primary = rgb(92, 62, 170), secondary = rgb(255, 130, 220), accent = rgb(255, 225, 250), eye = rgb(255, 200, 60) },
		features = { "earsPointy", "nineTails", "stars", "glowEyes", "muzzle" },
	},

	-- GOD
	GlitchCat = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(2.6, 2.2, 3.6), headSize = Vector3.new(2.4, 2.2, 2.2), legHeight = 1.4 },
		palette = { primary = rgb(30, 30, 42), secondary = rgb(255, 50, 200), accent = rgb(40, 240, 255), eye = rgb(70, 255, 120) },
		features = { "earsPointy", "neonStripes", "glowSpots", "glowEyes", "tailLong", "muzzle" },
	},
	WorldTurtle = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(4, 2, 4.6), headSize = Vector3.new(2, 1.8, 2), legHeight = 1.2 },
		palette = { primary = rgb(110, 190, 140), secondary = rgb(50, 130, 220), accent = rgb(90, 190, 80) },
		features = { "shell", "glowSpots", "cheeks", "tailPuff", "maneRainbow" },
	},
	InfinityDragon = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(3, 2.4, 4.4), headSize = Vector3.new(2.2, 2, 2.6) },
		palette = { primary = rgb(44, 34, 92), secondary = rgb(255, 204, 70), accent = rgb(180, 90, 255), eye = rgb(255, 120, 240) },
		features = { "wingsBig", "glowSpikes", "hornsBack", "tailRainbow", "belly", "glowEyes", "fireBreath", "talons" },
	},
	OmegaRex = {
		archetype = "dino",
		proportions = { bodySize = Vector3.new(2.8, 2.8, 4), headSize = Vector3.new(2.6, 2.2, 3.2), legHeight = 1.8 },
		palette = { primary = rgb(46, 44, 62), secondary = rgb(255, 204, 70), accent = rgb(255, 60, 200), eye = rgb(220, 40, 60) },
		features = { "glowSpikes", "jaw", "neonStripes", "glowEyes", "crown", "talons" },
	},
})
