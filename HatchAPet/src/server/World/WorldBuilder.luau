--[[
	Builds the shared world: lighting, baseplate, central hub, paths and decoration.
	Plots are built separately by PlotBuilder (see PlotService).

	When the place already has a saved workspace.World (see MapExporter), that map is
	used as-is so it can be edited in Studio; only the lighting is still set from code,
	and the Fusion Machine, Trade Plaza portal and Potion Stall are added to the hub if
	that saved map predates them.
]]

local Lighting = game:GetService("Lighting")

local FusionMachineBuilder = require(script.Parent.FusionMachineBuilder)
local PlotLayout = require(script.Parent.PlotLayout)
local PotionStallBuilder = require(script.Parent.PotionStallBuilder)
local PotionStallNpc = require(script.Parent.PotionStallNpc)
local TravelPortalBuilder = require(script.Parent.TravelPortalBuilder)
local WorldParts = require(script.Parent.WorldParts)

local HUB_RADIUS = 55
local WORLD_SIZE = 2048
local NAVY = Color3.fromRGB(27, 27, 58)
-- The Fusion Machine stands on the hub's centre; the spawn sits in front of it.
local FUSION_MACHINE_ORIGIN = CFrame.new(0, 0.5, 0)
local HUB_SPAWN_POSITION = Vector3.new(0, 0.6, -30)
-- The Trade Plaza portal stands in the gap between two plot paths, facing the centre.
local TRADE_PORTAL_ANGLE = math.rad(150)
local TRADE_PORTAL_DISTANCE = 43
local TRADE_PORTAL_NAME = "TradePortal"
--[[
	The Potion Stall mirrors the Trade Plaza portal across the spawn (like the two
	leaderboards on the other side), with its back to the hub ring, facing the centre.
]]
local POTION_STALL_ANGLE = math.rad(210)
local POTION_STALL_DISTANCE = 41

local function getPotionStallOrigin(): CFrame
	local position = Vector3.new(math.sin(POTION_STALL_ANGLE), 0, math.cos(POTION_STALL_ANGLE)) * POTION_STALL_DISTANCE + Vector3.new(0, 0.5, 0)
	return CFrame.lookAt(position, Vector3.new(0, 0.5, 0))
end

local function getTradePortalOrigin(): CFrame
	local position = Vector3.new(math.sin(TRADE_PORTAL_ANGLE), 0, math.cos(TRADE_PORTAL_ANGLE)) * TRADE_PORTAL_DISTANCE + Vector3.new(0, 0.5, 0)
	return CFrame.lookAt(position, Vector3.new(0, 0.5, 0))
end

local function buildTradePortal(hub: Instance)
	TravelPortalBuilder.build(hub, getTradePortalOrigin(), {
		name = TRADE_PORTAL_NAME,
		destination = "Trade",
		title = "TRADE PLAZA",
		subtitle = "Trade pets & open your booth!",
		actionText = "Travel",
		color = Color3.fromRGB(255, 170, 30),
		secondaryColor = Color3.fromRGB(255, 240, 120),
	})
end

local WorldBuilder = {
	FOLDER_NAME = "World",
}

--[[
	Creates a Lighting effect after removing any of the same class already in the place
	(new places ship with a default Bloom/Atmosphere). Effects of one class stack, so
	leaving those in would double the glow.
]]
local function createLightingEffect(className: string): Instance
	for _, child in Lighting:GetChildren() do
		if child.ClassName == className then
			child:Destroy()
		end
	end
	local effect = Instance.new(className)
	effect.Parent = Lighting
	return effect
end

local function configureLighting()
	Lighting.ClockTime = 14
	Lighting.Brightness = 3
	Lighting.Ambient = Color3.fromRGB(120, 120, 140)
	Lighting.OutdoorAmbient = Color3.fromRGB(170, 170, 190)
	Lighting.EnvironmentDiffuseScale = 0.6
	Lighting.EnvironmentSpecularScale = 0.6
	Lighting.GlobalShadows = true

	local colorCorrection = createLightingEffect("ColorCorrectionEffect") :: ColorCorrectionEffect
	colorCorrection.Saturation = 0.25
	colorCorrection.Contrast = 0.08

	-- Soft glow on neon parts; strong enough to read as "glowing" without washing out the map.
	local bloom = createLightingEffect("BloomEffect") :: BloomEffect
	bloom.Intensity = 0.3
	bloom.Size = 18
	bloom.Threshold = 1.8

	local atmosphere = createLightingEffect("Atmosphere") :: Atmosphere
	atmosphere.Density = 0.25
	atmosphere.Color = Color3.fromRGB(200, 230, 255)
	atmosphere.Decay = Color3.fromRGB(140, 200, 255)
	atmosphere.Haze = 0.5
end

local function buildBaseplate(parent: Instance)
	WorldParts.part({
		name = "Baseplate",
		size = Vector3.new(WORLD_SIZE, 2, WORLD_SIZE),
		cframe = CFrame.new(0, -1.1, 0),
		color = Color3.fromRGB(95, 200, 60),
		material = Enum.Material.Grass,
		parent = parent,
	})
end

local function buildHub(parent: Instance): Model
	local hub = WorldParts.model("Hub", parent)
	WorldParts.disc({
		name = "HubFloor",
		radius = HUB_RADIUS,
		thickness = 0.6,
		cframe = CFrame.new(0, 0, 0),
		color = Color3.fromRGB(255, 240, 200),
		parent = hub,
	})
	WorldParts.disc({
		name = "HubRing",
		radius = HUB_RADIUS - 6,
		thickness = 0.7,
		cframe = CFrame.new(0, 0.05, 0),
		color = Color3.fromRGB(30, 200, 255),
		material = Enum.Material.Neon,
		parent = hub,
	})
	WorldParts.disc({
		name = "HubCenter",
		radius = HUB_RADIUS - 8,
		thickness = 0.8,
		cframe = CFrame.new(0, 0.1, 0),
		color = Color3.fromRGB(255, 250, 235),
		parent = hub,
	})

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "HubSpawn"
	spawn.Size = Vector3.new(12, 1, 12)
	spawn.CFrame = CFrame.new(HUB_SPAWN_POSITION)
	spawn.Anchored = true
	spawn.Color = Color3.fromRGB(255, 63, 164)
	spawn.Material = Enum.Material.Neon
	spawn.Duration = 0
	spawn.Parent = hub

	local titleAnchor = WorldParts.part({
		name = "TitleAnchor",
		size = Vector3.new(1, 1, 1),
		cframe = CFrame.new(0, 30, 0),
		transparency = 1,
		canCollide = false,
		canQuery = false,
		parent = hub,
	})
	WorldParts.billboardLabel(titleAnchor, {
		name = "Title",
		text = "HATCH A PET!",
		size = UDim2.fromScale(60, 12),
		offset = Vector3.zero,
		textColor = Color3.fromRGB(255, 220, 40),
		maxDistance = 1000,
	})

	-- Leaderboard boards; LeaderboardService fills their SurfaceGuis.
	for index, boardName in { "LeaderboardGlobal", "LeaderboardServer" } do
		local angle = math.rad(if index == 1 then 30 else -30)
		local position = Vector3.new(math.sin(angle) * (HUB_RADIUS - 12), 9, math.cos(angle) * (HUB_RADIUS - 12))
		local board = WorldParts.part({
			name = boardName,
			size = Vector3.new(16, 16, 1),
			cframe = CFrame.lookAt(position, Vector3.new(0, 9, 0)),
			color = NAVY,
			parent = hub,
		})
		WorldParts.part({
			name = "BoardStand",
			size = Vector3.new(2, 1, 2),
			cframe = CFrame.new(position.X, 0.5, position.Z),
			color = NAVY,
			parent = hub,
		})
		board:SetAttribute("IsLeaderboard", true)
	end

	FusionMachineBuilder.build(hub, FUSION_MACHINE_ORIGIN)
	buildTradePortal(hub)
	PotionStallBuilder.build(hub, getPotionStallOrigin())
	return hub
end

--[[
	Maps saved before the Fusion Machine existed get it at runtime. Their spawn sat on
	the hub centre, so it moves out of the machine's footprint.
]]
local function ensureHubAdditions(world: Instance)
	local hub = world:FindFirstChild("Hub")
	if not hub then
		return
	end
	if not hub:FindFirstChild(TRADE_PORTAL_NAME, true) then
		buildTradePortal(hub)
	end
	local potionStall = hub:FindFirstChild(PotionStallBuilder.MODEL_NAME, true)
	if not potionStall then
		PotionStallBuilder.build(hub, getPotionStallOrigin())
	else
		-- A stall saved into the place keeps its alchemist; animations only start at runtime.
		local alchemist = potionStall:FindFirstChild(PotionStallNpc.MODEL_NAME)
		if alchemist then
			PotionStallNpc.startIdle(alchemist)
		end
	end
	if hub:FindFirstChild(FusionMachineBuilder.MODEL_NAME, true) then
		return
	end
	FusionMachineBuilder.build(hub, FUSION_MACHINE_ORIGIN)

	local spawn = hub:FindFirstChild("HubSpawn")
	if spawn and spawn:IsA("BasePart") then
		local flatDistance = ((spawn.Position - FUSION_MACHINE_ORIGIN.Position) * Vector3.new(1, 0, 1)).Magnitude
		if flatDistance < FusionMachineBuilder.FOOTPRINT_RADIUS then
			spawn.CFrame = CFrame.new(HUB_SPAWN_POSITION)
		end
	end
end

local function buildPaths(parent: Instance)
	local pathStart = HUB_RADIUS - 2
	local pathEnd = PlotLayout.HUB_DISTANCE - PlotLayout.PLOT_SIZE / 2 + 1
	local length = pathEnd - pathStart
	for plotIndex = 1, PlotLayout.PLOT_COUNT do
		local plotCFrame = PlotLayout.getPlotCFrame(plotIndex)
		local direction = (plotCFrame.Position * Vector3.new(1, 0, 1)).Unit
		local middle = direction * (pathStart + length / 2)
		WorldParts.part({
			name = "Path",
			size = Vector3.new(10, 0.4, length),
			cframe = CFrame.lookAt(middle, middle + direction) + Vector3.new(0, 0.05, 0),
			color = Color3.fromRGB(255, 225, 160),
			parent = parent,
		})
	end
end

local function buildTree(position: Vector3, scale: number, parent: Instance)
	local tree = WorldParts.model("Tree", parent)
	WorldParts.part({
		name = "Trunk",
		size = Vector3.new(2, 8, 2) * scale,
		cframe = CFrame.new(position + Vector3.new(0, 4 * scale, 0)),
		color = Color3.fromRGB(120, 80, 50),
		parent = tree,
	})
	WorldParts.part({
		name = "Leaves",
		size = Vector3.new(8, 6, 8) * scale,
		cframe = CFrame.new(position + Vector3.new(0, 10 * scale, 0)),
		color = Color3.fromRGB(60, 190, 70),
		material = Enum.Material.Grass,
		parent = tree,
	})
	WorldParts.part({
		name = "LeavesTop",
		size = Vector3.new(5, 3, 5) * scale,
		cframe = CFrame.new(position + Vector3.new(0, 14.5 * scale, 0)),
		color = Color3.fromRGB(80, 215, 80),
		material = Enum.Material.Grass,
		parent = tree,
	})
end

local function buildDecorations(parent: Instance)
	local decorations = WorldParts.folder("Decorations", parent)
	local random = Random.new(7)
	-- Trees cluster in the gaps between plots and around the hub edge.
	for plotIndex = 1, PlotLayout.PLOT_COUNT do
		local gapAngle = (plotIndex - 0.5) / PlotLayout.PLOT_COUNT * math.pi * 2
		for _ = 1, 4 do
			local distance = random:NextNumber(HUB_RADIUS + 25, PlotLayout.HUB_DISTANCE + 40)
			local angle = gapAngle + random:NextNumber(-0.08, 0.08)
			local position = Vector3.new(math.sin(angle) * distance, 0, math.cos(angle) * distance)
			buildTree(position, random:NextNumber(0.8, 1.4), decorations)
		end
	end
end

-- Lighting shared by every world (the Trade Plaza uses it too).
function WorldBuilder.applyLighting()
	configureLighting()
end

-- Builds the shared geometry (baseplate, hub, paths, trees) into workspace.World.
-- Also used in Edit mode by MapExporter to save an editable copy into the place.
function WorldBuilder.buildMap(): Folder
	local world = WorldParts.folder(WorldBuilder.FOLDER_NAME, workspace)
	buildBaseplate(world)
	buildHub(world)
	buildPaths(world)
	buildDecorations(world)
	return world
end

--[[
	Runtime entry point. Uses the map saved in the place when there is one, so edits
	made in Studio are kept; otherwise builds it from code.
]]
function WorldBuilder.build(): Folder
	configureLighting()
	local savedWorld = workspace:FindFirstChild(WorldBuilder.FOLDER_NAME)
	if savedWorld and savedWorld:IsA("Folder") then
		ensureHubAdditions(savedWorld)
		return savedWorld
	end
	return WorldBuilder.buildMap()
end

return table.freeze(WorldBuilder)
