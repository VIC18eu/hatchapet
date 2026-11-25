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

	-- Mythic
	Dragon = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(3, 2.4, 4.4), headSize = Vector3.new(2.2, 2, 2.6) },
		palette = { primary = rgb(220, 50, 55), secondary = rgb(255, 205, 95), accent = rgb(255, 150, 40) },
		features = { "wingsBig", "spikes", "hornsBack", "tailLong", "belly", "teeth", "fireBreath", "talons" },
	},
	Kraken = {
		archetype = "floater",
		proportions = { bodySize = Vector3.new(3.4, 3.6, 3.4), legHeight = 2.2 },
		palette = { primary = rgb(150, 60, 205), secondary = rgb(235, 155, 255), accent = rgb(255, 90, 200) },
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
		palette = { primary = rgb(60, 120, 175), secondary = CREAM, accent = rgb(235, 80, 60) },
		features = { "glowSail", "snoutLong", "teeth", "talons" },
	},
	RocketCroc = {
		archetype = "lowlong",
		palette = { primary = rgb(80, 165, 70), secondary = CREAM, accent = rgb(50, 120, 45) },
		features = { "snoutLong", "teeth", "rockets", "spikes" },
	},
	ThunderBison = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(3.6, 3, 4.4), headSize = Vector3.new(2.6, 2.4, 2.2), legHeight = 1.2 },
		palette = { primary = rgb(110, 72, 45), secondary = rgb(72, 46, 30), accent = rgb(255, 230, 80) },
		features = { "hornsBack", "mane", "muzzle", "neonStripes", "hooves", "tailLong" },
	},

	-- GOD
	CosmicWhale = {
		archetype = "floater",
		proportions = { bodySize = Vector3.new(3.8, 3.2, 6) },
		palette = { primary = rgb(30, 30, 95), secondary = rgb(125, 95, 255), accent = rgb(110, 240, 255), eye = rgb(110, 240, 255) },
		features = { "whaleTail", "tailFin", "sideFins", "belly", "stars", "glowSpots", "halo", "glowEyes" },
	},
	GalaxyKitsune = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(2.6, 2.2, 3.8), headSize = Vector3.new(2.2, 2, 2.2), legHeight = 1.4 },
		palette = { primary = rgb(65, 35, 120), secondary = rgb(255, 125, 235), accent = rgb(110, 240, 255), eye = rgb(255, 125, 235) },
		features = { "earsPointy", "nineTails", "stars", "glowEyes", "crown" },
	},
	OmegaRex = {
		archetype = "dino",
		proportions = { bodySize = Vector3.new(2.8, 2.8, 4), headSize = Vector3.new(2.6, 2.2, 3.2), legHeight = 1.8 },
		palette = { primary = rgb(30, 30, 42), secondary = rgb(255, 60, 60), accent = rgb(255, 60, 60), eye = rgb(255, 60, 60) },
		features = { "glowSpikes", "jaw", "neonStripes", "glowEyes", "crown", "talons" },
	},
	TitanElephant = {
		archetype = "quadruped",
		proportions = { bodySize = Vector3.new(4, 3.4, 4.8), headSize = Vector3.new(3, 2.8, 2.4), legHeight = 1.6 },
		palette = { primary = rgb(150, 160, 178), secondary = rgb(110, 118, 138), accent = rgb(255, 205, 60), eye = rgb(255, 205, 60) },
		features = { "trunk", "tusks", "earsRound", "crown", "glowSpots", "glowEyes", "tailLong" },
	},
})
