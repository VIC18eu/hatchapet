--[[
	Builds the Fusion Machine that stands in the middle of the hub.

	The machine is shared by every player, but what it shows is personal: the client
	(FusionController) puts the local player's own pets in the two pods and their fused
	pet in the glass chamber, and draws their own status above it. So the server only
	builds the static machine and its prompt.

	Names the client relies on: Core, Ring1..3, PodAAnchor, PodBAnchor, ResultAnchor,
	StatusAnchor, PromptAnchor/FusionPrompt.

	Local space: origin = floor point under the chamber, +Y up.
]]

local WorldParts = require(script.Parent.WorldParts)

local NAVY = Color3.fromRGB(27, 27, 58)
local STEEL = Color3.fromRGB(70, 74, 110)
local MAGENTA = Color3.fromRGB(255, 60, 220)
local CYAN = Color3.fromRGB(70, 235, 255)
local GLASS = Color3.fromRGB(190, 240, 255)

local BASE_RADIUS = 11
local BASE_TOP = 0.8
local PEDESTAL_TOP = 2.4
local TUBE_RADIUS = 3.6
local TUBE_HEIGHT = 9
local POD_OFFSET = 8.5
local POD_TOP = 3.4
local RING_BEADS = 10
local RING_RADIUS = 4.4
local PROMPT_DISTANCE = 16

local FusionMachineBuilder = {
	MODEL_NAME = "FusionMachine",
	PROMPT_NAME = "FusionPrompt",
	-- Players and spawns keep this far from the machine's centre.
	FOOTPRINT_RADIUS = 12,
}

local function invisibleAnchor(name: string, cframe: CFrame, parent: Instance): Part
	return WorldParts.part({
		name = name,
		size = Vector3.new(0.4, 0.4, 0.4),
		cframe = cframe,
		transparency = 1,
		canCollide = false,
		canQuery = false,
		castShadow = false,
		parent = parent,
	})
end

local function buildBase(model: Model, origin: CFrame)
	WorldParts.disc({ name = "BaseRim", radius = BASE_RADIUS + 0.6, thickness = 0.5, cframe = origin * CFrame.new(0, 0.25, 0), color = MAGENTA, material = Enum.Material.Neon, parent = model })
	WorldParts.disc({ name = "Base", radius = BASE_RADIUS, thickness = BASE_TOP, cframe = origin * CFrame.new(0, BASE_TOP / 2, 0), color = NAVY, parent = model })
	WorldParts.disc({ name = "BaseInlay", radius = BASE_RADIUS - 2, thickness = 0.1, cframe = origin * CFrame.new(0, BASE_TOP + 0.02, 0), color = STEEL, parent = model })
	for index = 0, 5 do
		local angle = index / 6 * math.pi * 2
		local position = Vector3.new(math.sin(angle) * (BASE_RADIUS - 1), BASE_TOP + 0.08, math.cos(angle) * (BASE_RADIUS - 1))
		WorldParts.part({ name = "BaseLight", size = Vector3.new(1, 0.2, 1), cframe = origin * CFrame.new(position), color = CYAN, material = Enum.Material.Neon, canCollide = false, parent = model })
	end
end

local function buildChamber(model: Model, origin: CFrame)
	local pedestalHeight = PEDESTAL_TOP - BASE_TOP
	WorldParts.disc({ name = "Pedestal", radius = TUBE_RADIUS + 1, thickness = pedestalHeight, cframe = origin * CFrame.new(0, BASE_TOP + pedestalHeight / 2, 0), color = STEEL, material = Enum.Material.Metal, parent = model })
	WorldParts.disc({ name = "PedestalGlow", radius = TUBE_RADIUS + 0.2, thickness = 0.12, cframe = origin * CFrame.new(0, PEDESTAL_TOP + 0.05, 0), color = MAGENTA, material = Enum.Material.Neon, canCollide = false, parent = model })

	local tubeCenterY = PEDESTAL_TOP + TUBE_HEIGHT / 2
	WorldParts.disc({ name = "Tube", radius = TUBE_RADIUS, thickness = TUBE_HEIGHT, cframe = origin * CFrame.new(0, tubeCenterY, 0), color = GLASS, material = Enum.Material.Glass, transparency = 0.7, castShadow = false, parent = model })

	local core = WorldParts.part({ name = "Core", size = Vector3.new(2.6, 2.6, 2.6), cframe = origin * CFrame.new(0, tubeCenterY, 0), color = MAGENTA, material = Enum.Material.Neon, shape = Enum.PartType.Ball, canCollide = false, castShadow = false, parent = model })
	local light = Instance.new("PointLight")
	light.Name = "CoreLight"
	light.Color = MAGENTA
	light.Range = 18
	light.Brightness = 2
	light.Parent = core

	local tubeTop = PEDESTAL_TOP + TUBE_HEIGHT
	WorldParts.disc({ name = "CapRim", radius = TUBE_RADIUS + 1, thickness = 0.4, cframe = origin * CFrame.new(0, tubeTop + 0.2, 0), color = CYAN, material = Enum.Material.Neon, parent = model })
	WorldParts.disc({ name = "Cap", radius = TUBE_RADIUS + 0.8, thickness = 1.2, cframe = origin * CFrame.new(0, tubeTop + 1, 0), color = NAVY, parent = model })
	WorldParts.part({ name = "Antenna", size = Vector3.new(0.5, 3, 0.5), cframe = origin * CFrame.new(0, tubeTop + 3.1, 0), color = STEEL, material = Enum.Material.Metal, parent = model })
	WorldParts.part({ name = "AntennaTip", size = Vector3.new(1.3, 1.3, 1.3), cframe = origin * CFrame.new(0, tubeTop + 5.1, 0), color = CYAN, material = Enum.Material.Neon, shape = Enum.PartType.Ball, canCollide = false, parent = model })

	-- Orbiting orbs around the glass, one ring per fusion slot; the client spins and
	-- colours each ring (see FusionController).
	for ringIndex, height in { PEDESTAL_TOP + 1.8, tubeCenterY, tubeTop - 1.8 } do
		local ring = WorldParts.model(`Ring{ringIndex}`, model)
		ring:SetAttribute("SpinSpeed", if ringIndex == 2 then -1.4 else 1)
		for beadIndex = 1, RING_BEADS do
			local angle = beadIndex / RING_BEADS * math.pi * 2
			local position = Vector3.new(math.cos(angle) * RING_RADIUS, height, math.sin(angle) * RING_RADIUS)
			WorldParts.part({
				name = "Bead",
				size = Vector3.new(0.6, 0.6, 0.6),
				cframe = origin * CFrame.new(position),
				color = if ringIndex == 2 then MAGENTA else CYAN,
				material = Enum.Material.Neon,
				shape = Enum.PartType.Ball,
				canCollide = false,
				canQuery = false,
				castShadow = false,
				parent = ring,
			})
		end
	end

	invisibleAnchor("ResultAnchor", origin * CFrame.new(0, PEDESTAL_TOP + 0.1, 0), model)
end

local function buildPod(model: Model, origin: CFrame, podName: string, side: number, glowColor: Color3)
	local podHeight = POD_TOP - BASE_TOP
	local podCFrame = origin * CFrame.new(side * POD_OFFSET, 0, 0)
	WorldParts.disc({ name = `{podName}Base`, radius = 2.8, thickness = podHeight, cframe = podCFrame * CFrame.new(0, BASE_TOP + podHeight / 2, 0), color = STEEL, material = Enum.Material.Metal, parent = model })
	WorldParts.disc({ name = `{podName}Glow`, radius = 2.4, thickness = 0.3, cframe = podCFrame * CFrame.new(0, POD_TOP + 0.15, 0), color = glowColor, material = Enum.Material.Neon, canCollide = false, parent = model })
	WorldParts.part({ name = `{podName}Dome`, size = Vector3.new(6, 6, 6), cframe = podCFrame * CFrame.new(0, POD_TOP + 2.3, 0), color = GLASS, material = Enum.Material.Glass, shape = Enum.PartType.Ball, transparency = 0.8, castShadow = false, parent = model })
	invisibleAnchor(`{podName}Anchor`, podCFrame * CFrame.new(0, POD_TOP + 0.3, 0), model)

	-- Pipe feeding the pod's pet into the chamber.
	local pipeStart, pipeEnd = TUBE_RADIUS - 0.1, POD_OFFSET - 2.9
	local pipeLength = pipeEnd - pipeStart
	local pipeCenter = side * (pipeStart + pipeLength / 2)
	WorldParts.part({ name = "Pipe", size = Vector3.new(pipeLength, 1, 1), cframe = origin * CFrame.new(pipeCenter, PEDESTAL_TOP + 1.4, 0), color = STEEL, material = Enum.Material.Metal, parent = model })
	WorldParts.part({ name = "PipeGlow", size = Vector3.new(pipeLength, 0.2, 0.5), cframe = origin * CFrame.new(pipeCenter, PEDESTAL_TOP + 1.95, 0), color = glowColor, material = Enum.Material.Neon, canCollide = false, parent = model })
end

local function buildLabels(model: Model, origin: CFrame)
	local tubeTop = PEDESTAL_TOP + TUBE_HEIGHT
	local titleAnchor = invisibleAnchor("TitleAnchor", origin * CFrame.new(0, tubeTop + 8, 0), model)
	WorldParts.billboardLabel(titleAnchor, {
		name = "Title",
		text = `<font color="#{MAGENTA:ToHex()}">FUSION</font> <font color="#{CYAN:ToHex()}">MACHINE</font>`,
		size = UDim2.fromScale(20, 3.4),
		offset = Vector3.zero,
		maxDistance = 400,
	})
	invisibleAnchor("StatusAnchor", origin * CFrame.new(0, tubeTop + 5.6, 0), model)

	local promptAnchor = invisibleAnchor("PromptAnchor", origin * CFrame.new(0, PEDESTAL_TOP + 2, 0), model)
	WorldParts.prompt(promptAnchor, {
		name = FusionMachineBuilder.PROMPT_NAME,
		actionText = "Open",
		objectText = "Fusion Machine",
		maxDistance = PROMPT_DISTANCE,
	})
end

function FusionMachineBuilder.build(parent: Instance, origin: CFrame): Model
	local model = WorldParts.model(FusionMachineBuilder.MODEL_NAME)
	buildBase(model, origin)
	buildChamber(model, origin)
	buildPod(model, origin, "PodA", -1, CYAN)
	buildPod(model, origin, "PodB", 1, MAGENTA)
	buildLabels(model, origin)
	model.PrimaryPart = model:FindFirstChild("Base") :: BasePart
	-- The place uses StreamingEnabled: keep this landmark always loaded and whole, so the
	-- client's references to its parts (core, rings, anchors) never go missing or stale.
	model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
	model.Parent = parent
	return model
end

return table.freeze(FusionMachineBuilder)
