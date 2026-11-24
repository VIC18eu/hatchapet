--[[
	Builds the Trade Plaza: a round market square with a fountain in the middle, a ring
	of booths, lamp posts strung with bunting, benches, flower beds, trees, an info
	board and the portal back to the zoo.

	The ring has RING_SLOTS evenly spaced places facing the fountain: one holds the
	portal, one the info board, the rest are booths (Trade.BOOTH_COUNT of them).
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local TradeConfig = require(Shared.Config.Trade)

local BoothBuilder = require(script.Parent.BoothBuilder)
local TravelPortalBuilder = require(script.Parent.TravelPortalBuilder)
local WorldParts = require(script.Parent.WorldParts)

local WORLD_SIZE = 1600
local PLAZA_RADIUS = 84
local RING_RADIUS = 60
local RING_SLOTS = TradeConfig.BOOTH_COUNT + 2
local PORTAL_SLOT = RING_SLOTS / 2 -- far side from the info board
local INFO_SLOT = 0
local LAMP_RADIUS = 64
local BUNTING_FLAGS = 9
local TREE_COUNT = 34
local SPAWN_POSITION = Vector3.new(0, 0.6, 18)

local NAVY = Color3.fromRGB(27, 27, 58)
local STONE = Color3.fromRGB(205, 200, 190)
local WATER = Color3.fromRGB(80, 200, 255)
local LAMP_GLOW = Color3.fromRGB(255, 214, 120)

local BOOTH_COLORS = {
	Color3.fromRGB(255, 80, 100),
	Color3.fromRGB(40, 170, 255),
	Color3.fromRGB(255, 190, 40),
	Color3.fromRGB(155, 90, 255),
	Color3.fromRGB(60, 210, 120),
	Color3.fromRGB(255, 130, 40),
	Color3.fromRGB(255, 90, 200),
}
local FLAG_COLORS = {
	Color3.fromRGB(255, 80, 100),
	Color3.fromRGB(255, 210, 50),
	Color3.fromRGB(60, 200, 255),
	Color3.fromRGB(120, 230, 90),
	Color3.fromRGB(190, 110, 255),
}
local FLOWER_COLORS = {
	Color3.fromRGB(255, 90, 130),
	Color3.fromRGB(255, 220, 70),
	Color3.fromRGB(170, 110, 255),
	Color3.fromRGB(255, 150, 60),
}

local TradeWorldBuilder = {
	FOLDER_NAME = "TradeWorld",
	BOOTHS_FOLDER_NAME = "Booths",
}

local function getRingCFrame(slot: number, radius: number): CFrame
	local angle = slot / RING_SLOTS * math.pi * 2
	local position = Vector3.new(math.sin(angle) * radius, 0.5, math.cos(angle) * radius)
	return CFrame.lookAt(position, Vector3.new(0, 0.5, 0))
end

local function buildGround(world: Folder)
	WorldParts.part({ name = "Baseplate", size = Vector3.new(WORLD_SIZE, 2, WORLD_SIZE), cframe = CFrame.new(0, -1.1, 0), color = Color3.fromRGB(95, 200, 60), material = Enum.Material.Grass, parent = world })
	local plaza = WorldParts.model("Plaza", world)
	WorldParts.disc({ name = "PlazaEdge", radius = PLAZA_RADIUS + 2, thickness = 0.6, cframe = CFrame.new(0, 0, 0), color = Color3.fromRGB(150, 120, 95), parent = plaza })
	WorldParts.disc({ name = "PlazaFloor", radius = PLAZA_RADIUS, thickness = 0.8, cframe = CFrame.new(0, 0.1, 0), color = Color3.fromRGB(250, 236, 210), parent = plaza })
	WorldParts.disc({ name = "MarketRing", radius = RING_RADIUS + 9, thickness = 0.82, cframe = CFrame.new(0, 0.11, 0), color = Color3.fromRGB(235, 205, 160), parent = plaza })
	WorldParts.disc({ name = "MarketRingInner", radius = RING_RADIUS - 9, thickness = 0.84, cframe = CFrame.new(0, 0.12, 0), color = Color3.fromRGB(250, 236, 210), parent = plaza })
	WorldParts.disc({ name = "CentreRing", radius = 30, thickness = 0.86, cframe = CFrame.new(0, 0.13, 0), color = Color3.fromRGB(240, 150, 95), parent = plaza })
	WorldParts.disc({ name = "CentreFloor", radius = 28, thickness = 0.88, cframe = CFrame.new(0, 0.14, 0), color = Color3.fromRGB(255, 246, 228), parent = plaza })
	-- A compass star of coloured tiles around the fountain.
	for index = 0, 7 do
		local angle = index / 8 * math.pi * 2
		local position = Vector3.new(math.sin(angle) * 19, 0.6, math.cos(angle) * 19)
		WorldParts.part({ name = "Tile", size = Vector3.new(3, 0.1, 7), cframe = CFrame.lookAt(position, Vector3.new(0, 0.6, 0)), color = FLAG_COLORS[index % #FLAG_COLORS + 1], parent = plaza })
	end
end

local function buildFountain(world: Folder)
	local fountain = WorldParts.model("Fountain", world)
	WorldParts.disc({ name = "Basin", radius = 10, thickness = 1.8, cframe = CFrame.new(0, 1.4, 0), color = STONE, material = Enum.Material.Slate, parent = fountain })
	WorldParts.disc({ name = "Water", radius = 9, thickness = 0.4, cframe = CFrame.new(0, 2.2, 0), color = WATER, material = Enum.Material.Glass, transparency = 0.25, canCollide = false, parent = fountain })
	WorldParts.disc({ name = "Column", radius = 1.4, thickness = 6, cframe = CFrame.new(0, 4.5, 0), color = STONE, material = Enum.Material.Slate, parent = fountain })
	WorldParts.disc({ name = "UpperBowl", radius = 4, thickness = 0.9, cframe = CFrame.new(0, 7.6, 0), color = STONE, material = Enum.Material.Slate, parent = fountain })
	WorldParts.disc({ name = "UpperWater", radius = 3.5, thickness = 0.3, cframe = CFrame.new(0, 8.1, 0), color = WATER, material = Enum.Material.Glass, transparency = 0.2, canCollide = false, parent = fountain })
	local spout = WorldParts.part({ name = "Spout", size = Vector3.new(1.4, 1.4, 1.4), cframe = CFrame.new(0, 9, 0), color = Color3.fromRGB(150, 235, 255), material = Enum.Material.Neon, shape = Enum.PartType.Ball, canCollide = false, parent = fountain })

	local spray = Instance.new("ParticleEmitter")
	spray.Name = "Spray"
	spray.Color = ColorSequence.new(Color3.fromRGB(200, 245, 255), WATER)
	spray.LightEmission = 0.4
	spray.Size = NumberSequence.new(0.5, 0.15)
	spray.Transparency = NumberSequence.new(0.2, 1)
	spray.Lifetime = NumberRange.new(1.1, 1.5)
	spray.Rate = 60
	spray.Speed = NumberRange.new(9, 12)
	spray.SpreadAngle = Vector2.new(18, 18)
	spray.Acceleration = Vector3.new(0, -18, 0)
	spray.Parent = spout

	local light = Instance.new("PointLight")
	light.Color = WATER
	light.Range = 22
	light.Brightness = 1.5
	light.Parent = spout

	local titleAnchor = WorldParts.part({ name = "TitleAnchor", size = Vector3.new(1, 1, 1), cframe = CFrame.new(0, 26, 0), transparency = 1, canCollide = false, canQuery = false, parent = fountain })
	WorldParts.billboardLabel(titleAnchor, {
		name = "Title",
		text = "TRADE PLAZA",
		size = UDim2.fromScale(50, 10),
		offset = Vector3.zero,
		textColor = Color3.fromRGB(255, 205, 50),
		maxDistance = 1000,
	})
end

local function buildBench(parent: Instance, cframe: CFrame)
	local bench = WorldParts.model("Bench", parent)
	WorldParts.part({ name = "Seat", size = Vector3.new(6, 0.5, 2), cframe = cframe * CFrame.new(0, 1.6, 0), color = Color3.fromRGB(176, 120, 72), material = Enum.Material.WoodPlanks, parent = bench })
	WorldParts.part({ name = "Back", size = Vector3.new(6, 1.6, 0.4), cframe = cframe * CFrame.new(0, 2.6, 0.9), color = Color3.fromRGB(176, 120, 72), material = Enum.Material.WoodPlanks, parent = bench })
	for _, x in { -2.5, 2.5 } do
		WorldParts.part({ name = "Leg", size = Vector3.new(0.4, 1.4, 1.8), cframe = cframe * CFrame.new(x, 0.9, 0), color = NAVY, material = Enum.Material.Metal, parent = bench })
	end
end

local function buildPlanter(parent: Instance, cframe: CFrame, random: Random)
	local planter = WorldParts.model("Planter", parent)
	WorldParts.part({ name = "Box", size = Vector3.new(5, 1.6, 2.6), cframe = cframe * CFrame.new(0, 1.3, 0), color = Color3.fromRGB(150, 95, 60), material = Enum.Material.WoodPlanks, parent = planter })
	WorldParts.part({ name = "Soil", size = Vector3.new(4.6, 0.3, 2.2), cframe = cframe * CFrame.new(0, 2.2, 0), color = Color3.fromRGB(95, 65, 40), parent = planter })
	for index = 1, 6 do
		local x = -1.9 + (index - 1) * 0.76
		local z = if index % 2 == 0 then 0.5 else -0.5
		WorldParts.part({ name = "Stem", size = Vector3.new(0.2, 0.8, 0.2), cframe = cframe * CFrame.new(x, 2.7, z), color = Color3.fromRGB(60, 170, 60), canCollide = false, parent = planter })
		WorldParts.part({ name = "Flower", size = Vector3.new(0.8, 0.8, 0.8), cframe = cframe * CFrame.new(x, 3.3, z), color = FLOWER_COLORS[random:NextInteger(1, #FLOWER_COLORS)], shape = Enum.PartType.Ball, canCollide = false, parent = planter })
	end
end

local function buildCentreDecor(world: Folder)
	local decor = WorldParts.folder("Decor", world)
	local random = Random.new(12)
	for index = 0, 5 do
		local angle = (index + 0.5) / 6 * math.pi * 2
		local benchPosition = Vector3.new(math.sin(angle) * 22, 0.5, math.cos(angle) * 22)
		-- Benches face the fountain.
		buildBench(decor, CFrame.lookAt(benchPosition, Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, math.pi, 0))
		local planterAngle = index / 6 * math.pi * 2
		local planterPosition = Vector3.new(math.sin(planterAngle) * 26, 0.5, math.cos(planterAngle) * 26)
		buildPlanter(decor, CFrame.lookAt(planterPosition, Vector3.new(0, 0.5, 0)), random)
	end
end

local function buildLamp(parent: Instance, position: Vector3): BasePart
	local lamp = WorldParts.model("Lamp", parent)
	WorldParts.part({ name = "Base", size = Vector3.new(1.6, 0.8, 1.6), cframe = CFrame.new(position + Vector3.new(0, 0.9, 0)), color = NAVY, material = Enum.Material.Metal, parent = lamp })
	WorldParts.part({ name = "Pole", size = Vector3.new(0.6, 11, 0.6), cframe = CFrame.new(position + Vector3.new(0, 6.3, 0)), color = NAVY, material = Enum.Material.Metal, parent = lamp })
	local head = WorldParts.part({ name = "Glow", size = Vector3.new(1.6, 1.6, 1.6), cframe = CFrame.new(position + Vector3.new(0, 12.4, 0)), color = LAMP_GLOW, material = Enum.Material.Neon, shape = Enum.PartType.Ball, parent = lamp })
	WorldParts.part({ name = "Cap", size = Vector3.new(2, 0.4, 2), cframe = CFrame.new(position + Vector3.new(0, 13.4, 0)), color = NAVY, material = Enum.Material.Metal, parent = lamp })
	local light = Instance.new("PointLight")
	light.Color = LAMP_GLOW
	light.Range = 18
	light.Brightness = 1.4
	light.Parent = head
	return head
end

-- A sagging string of little flags between two lamp heads.
local function buildBunting(parent: Instance, from: Vector3, to: Vector3, colorOffset: number)
	local sag = 2.2
	for index = 1, BUNTING_FLAGS do
		local progress = index / (BUNTING_FLAGS + 1)
		local point = from:Lerp(to, progress) - Vector3.new(0, math.sin(progress * math.pi) * sag + 0.6, 0)
		local direction = (to - from) * Vector3.new(1, 0, 1)
		local flagCFrame = CFrame.lookAt(point, point + direction) * CFrame.Angles(0, math.rad(90), 0)
		WorldParts.part({
			name = "Flag",
			size = Vector3.new(0.1, 1.1, 0.9),
			cframe = flagCFrame * CFrame.Angles(math.rad(45), 0, 0),
			color = FLAG_COLORS[(index + colorOffset) % #FLAG_COLORS + 1],
			canCollide = false,
			canQuery = false,
			castShadow = false,
			parent = parent,
		})
	end
end

local function buildLampsAndBunting(world: Folder)
	local lamps = WorldParts.folder("Lamps", world)
	local heads = {}
	for slot = 0, RING_SLOTS - 1 do
		local angle = (slot + 0.5) / RING_SLOTS * math.pi * 2
		local position = Vector3.new(math.sin(angle) * LAMP_RADIUS, 0.5, math.cos(angle) * LAMP_RADIUS)
		table.insert(heads, buildLamp(lamps, position))
	end
	local bunting = WorldParts.folder("Bunting", world)
	for index, head in heads do
		local nextHead = heads[index % #heads + 1]
		buildBunting(bunting, head.Position, nextHead.Position, index)
	end
end

local function buildTree(parent: Instance, position: Vector3, scale: number)
	local tree = WorldParts.model("Tree", parent)
	WorldParts.part({ name = "Trunk", size = Vector3.new(2, 8, 2) * scale, cframe = CFrame.new(position + Vector3.new(0, 4 * scale, 0)), color = Color3.fromRGB(120, 80, 50), parent = tree })
	WorldParts.part({ name = "Leaves", size = Vector3.new(8, 6, 8) * scale, cframe = CFrame.new(position + Vector3.new(0, 10 * scale, 0)), color = Color3.fromRGB(60, 190, 70), material = Enum.Material.Grass, parent = tree })
	WorldParts.part({ name = "LeavesTop", size = Vector3.new(5, 3, 5) * scale, cframe = CFrame.new(position + Vector3.new(0, 14.5 * scale, 0)), color = Color3.fromRGB(80, 215, 80), material = Enum.Material.Grass, parent = tree })
end

local function buildTrees(world: Folder)
	local trees = WorldParts.folder("Trees", world)
	local random = Random.new(31)
	for index = 1, TREE_COUNT do
		local angle = index / TREE_COUNT * math.pi * 2 + random:NextNumber(-0.05, 0.05)
		local distance = random:NextNumber(PLAZA_RADIUS + 10, PLAZA_RADIUS + 45)
		buildTree(trees, Vector3.new(math.sin(angle) * distance, 0, math.cos(angle) * distance), random:NextNumber(0.9, 1.5))
	end
end

local INFO_TEXT = table.concat({
	'<font color="#FFD232">HOW TO TRADE</font>',
	"• Walk up to a player or press TRADE",
	"• Add pets and money, both press READY",
	"• It goes through after a short countdown",
	'<font color="#FFD232">BOOTHS</font>',
	"• Claim a free booth, list pets with a price",
	"• Others can buy them while you explore",
}, "\n")

local function buildInfoBoard(world: Folder)
	local origin = getRingCFrame(INFO_SLOT, RING_RADIUS)
	local board = WorldParts.model("InfoBoard", world)
	for _, x in { -6, 6 } do
		WorldParts.part({ name = "Post", size = Vector3.new(0.8, 12, 0.8), cframe = origin * CFrame.new(x, 6, 0.5), color = Color3.fromRGB(120, 78, 45), material = Enum.Material.Wood, parent = board })
	end
	local panel = WorldParts.part({ name = "Panel", size = Vector3.new(14, 9, 0.6), cframe = origin * CFrame.new(0, 7.5, 0), color = NAVY, parent = board })
	WorldParts.part({ name = "Frame", size = Vector3.new(14.8, 9.8, 0.4), cframe = origin * CFrame.new(0, 7.5, 0.3), color = Color3.fromRGB(255, 205, 60), material = Enum.Material.Neon, parent = board })
	local label = WorldParts.surfaceLabel(panel, Enum.NormalId.Front, INFO_TEXT)
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Size = UDim2.fromScale(0.92, 0.9)
	label.Position = UDim2.fromScale(0.04, 0.05)
end

local function buildBooths(world: Folder): Folder
	local booths = WorldParts.folder(TradeWorldBuilder.BOOTHS_FOLDER_NAME, world)
	local boothId = 0
	for slot = 0, RING_SLOTS - 1 do
		if slot ~= PORTAL_SLOT and slot ~= INFO_SLOT then
			boothId += 1
			local color = BOOTH_COLORS[(boothId - 1) % #BOOTH_COLORS + 1]
			BoothBuilder.build(booths, getRingCFrame(slot, RING_RADIUS), boothId, color, TradeConfig.BOOTH_MAX_LISTINGS)
		end
	end
	return booths
end

local function buildSpawn(world: Folder)
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "TradeSpawn"
	spawn.Size = Vector3.new(10, 1, 10)
	spawn.CFrame = CFrame.new(SPAWN_POSITION)
	spawn.Anchored = true
	spawn.Color = Color3.fromRGB(255, 170, 30)
	spawn.Material = Enum.Material.Neon
	spawn.Duration = 0
	spawn.Neutral = true
	spawn.Parent = world
end

function TradeWorldBuilder.build(): Folder
	local world = WorldParts.folder(TradeWorldBuilder.FOLDER_NAME, workspace)
	buildGround(world)
	buildFountain(world)
	buildCentreDecor(world)
	buildLampsAndBunting(world)
	buildTrees(world)
	buildInfoBoard(world)
	buildBooths(world)
	buildSpawn(world)
	TravelPortalBuilder.build(world, getRingCFrame(PORTAL_SLOT, RING_RADIUS + 2), {
		name = "ReturnPortal",
		destination = "Main",
		title = "BACK TO MY ZOO",
		subtitle = "Your pets are waiting!",
		actionText = "Go home",
		color = Color3.fromRGB(60, 200, 255),
		secondaryColor = Color3.fromRGB(190, 245, 255),
	})
	return world
end

return table.freeze(TradeWorldBuilder)
