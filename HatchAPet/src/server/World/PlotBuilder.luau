--[[
	Builds one player plot: ground, owner sign, pen, incubators, DNA machine,
	collect pad and expansion sign. Returns handles the services update at runtime.
]]

local Economy = require(game:GetService("ReplicatedStorage").Shared.Config.Economy)
local PlotLayout = require(script.Parent.PlotLayout)
local WorldParts = require(script.Parent.WorldParts)

local GRASS = Color3.fromRGB(110, 215, 70)
local PEN_GRASS = Color3.fromRGB(140, 235, 95)
local WOOD = Color3.fromRGB(190, 110, 55)
local WOOD_DARK = Color3.fromRGB(95, 62, 45)
local NAVY = Color3.fromRGB(27, 27, 58)
local GLASS = Color3.fromRGB(190, 240, 255)

local FENCE_POST_SPACING = 4
local FENCE_HEIGHT = 3.2
local GATE_WIDTH = 6
local HELP_PROMPT_NAME = "HelpPrompt"

export type IncubatorHandle = {
	number: number,
	model: Model,
	base: BasePart,
	dome: BasePart,
	capsule: BasePart,
	pad: BasePart,
	prompt: ProximityPrompt,
	helpPrompt: ProximityPrompt,
	label: TextLabel,
}

export type Plot = {
	index: number,
	cframe: CFrame,
	color: Color3,
	model: Model,
	penModel: Model?,
	petsFolder: Folder,
	incubators: { IncubatorHandle },
	collectPad: BasePart,
	collectLabel: TextLabel,
	expandPrompt: ProximityPrompt,
	expandLabel: TextLabel,
	spinPrompt: ProximityPrompt,
	ownerLabel: TextLabel,
	spawnCFrame: CFrame,
}

local PlotBuilder = {}

local function localCFrame(plotCFrame: CFrame, position: Vector3): CFrame
	return plotCFrame * CFrame.new(position)
end

local function buildGround(plotCFrame: CFrame, color: Color3, parent: Instance)
	local size = PlotLayout.PLOT_SIZE
	WorldParts.part({
		name = "Ground",
		size = Vector3.new(size, 2, size),
		cframe = localCFrame(plotCFrame, Vector3.new(0, -1, 0)),
		color = GRASS,
		material = Enum.Material.Grass,
		parent = parent,
	})

	local half = size / 2
	local borderWidth = 2
	local borders = {
		{ Vector3.new(0, 0.05, -half + borderWidth / 2), Vector3.new(size, 0.3, borderWidth) },
		{ Vector3.new(0, 0.05, half - borderWidth / 2), Vector3.new(size, 0.3, borderWidth) },
		{ Vector3.new(-half + borderWidth / 2, 0.05, 0), Vector3.new(borderWidth, 0.3, size) },
		{ Vector3.new(half - borderWidth / 2, 0.05, 0), Vector3.new(borderWidth, 0.3, size) },
	}
	for _, border in borders do
		WorldParts.part({
			name = "Border",
			size = border[2],
			cframe = localCFrame(plotCFrame, border[1]),
			color = color,
			material = Enum.Material.Neon,
			parent = parent,
		})
	end
end

-- Z offset that puts a post flush behind a board (+Z is the back; the text is on -Z, Front).
local function postBehindBoardOffset(boardThickness: number, postThickness: number): number
	return (boardThickness + postThickness) / 2
end

local function buildOwnerSign(plotCFrame: CFrame, color: Color3, parent: Instance): TextLabel
	local signModel = WorldParts.model("OwnerSign", parent)
	local position = PlotLayout.SIGN_POSITION
	local boardThickness = 1
	local postThickness = 1.5
	local postZ = postBehindBoardOffset(boardThickness, postThickness)
	for _, side in { -1, 1 } do
		WorldParts.part({
			name = "Post",
			size = Vector3.new(postThickness, 14, postThickness),
			cframe = localCFrame(plotCFrame, position + Vector3.new(side * 12, 7, postZ)),
			color = WOOD_DARK,
			parent = signModel,
		})
	end
	local board = WorldParts.part({
		name = "Board",
		size = Vector3.new(26, 5, boardThickness),
		cframe = localCFrame(plotCFrame, position + Vector3.new(0, 13, 0)),
		color = color,
		parent = signModel,
	})
	return WorldParts.surfaceLabel(board, Enum.NormalId.Front, "Empty Plot")
end

--[[
	Prompt that lets visitors help an incubator (IncubatorService). Only visitors ever
	see it (WorldController). Created at runtime when a saved plot predates it, so old
	saved maps keep working without a rebuild.
]]
local function getOrCreateHelpPrompt(base: BasePart, number: number): ProximityPrompt
	local existing = base:FindFirstChild(HELP_PROMPT_NAME)
	if existing and existing:IsA("ProximityPrompt") then
		return existing
	end
	local prompt = WorldParts.prompt(base, {
		name = HELP_PROMPT_NAME,
		actionText = `Help (-{math.round(Economy.INCUBATOR_HELP_TIME_REDUCTION * 100)}% time)`,
		objectText = `Incubator {number}`,
		holdDuration = 0.5,
		maxDistance = 12,
	})
	prompt.KeyboardKeyCode = Enum.KeyCode.F
	return prompt
end

local function buildIncubator(plotCFrame: CFrame, number: number, color: Color3, parent: Instance): IncubatorHandle
	local model = WorldParts.model(`Incubator{number}`, parent)
	model:SetAttribute("IncubatorNumber", number)
	local origin = localCFrame(plotCFrame, PlotLayout.INCUBATOR_POSITIONS[number])

	local pad = WorldParts.disc({
		name = "Pad",
		radius = 5.5,
		thickness = 0.4,
		cframe = origin * CFrame.new(0, 0.2, 0),
		color = color,
		material = Enum.Material.Neon,
		parent = model,
	})
	local base = WorldParts.disc({
		name = "Base",
		radius = 3.6,
		thickness = 1.6,
		cframe = origin * CFrame.new(0, 1.1, 0),
		color = Color3.fromRGB(240, 240, 250),
		parent = model,
	})
	local dome = WorldParts.part({
		name = "Dome",
		size = Vector3.new(6.4, 6.4, 6.4),
		cframe = origin * CFrame.new(0, 4.6, 0),
		color = GLASS,
		material = Enum.Material.Glass,
		shape = Enum.PartType.Ball,
		transparency = 0.55,
		canCollide = true,
		parent = model,
	})
	local capsule = WorldParts.part({
		name = "Capsule",
		size = Vector3.new(1.6, 2.8, 1.6),
		cframe = origin * CFrame.new(0, 4.4, 0),
		color = Color3.new(1, 1, 1),
		material = Enum.Material.Neon,
		transparency = 1,
		canCollide = false,
		parent = model,
	})
	WorldParts.disc({
		name = "Cap",
		radius = 1.4,
		thickness = 0.6,
		cframe = origin * CFrame.new(0, 7.9, 0),
		color = color,
		parent = model,
	})

	local prompt = WorldParts.prompt(base, { name = "IncubatorPrompt", actionText = "Locked", objectText = `Incubator {number}`, maxDistance = 12 })
	local helpPrompt = getOrCreateHelpPrompt(base, number)
	local label = WorldParts.billboardLabel(dome, {
		name = "StatusBillboard",
		text = "",
		-- Studs + pixels: grows when close, but never shrinks below readable from across the plot.
		size = UDim2.new(4, 120, 1.6, 48),
		offset = Vector3.new(0, 6, 0),
		-- The owner sees every incubator from anywhere on the plot (WorldController
		-- shortens this for other players' plots).
		maxDistance = 150,
		alwaysOnTop = true,
	})
	return {
		number = number,
		model = model,
		base = base,
		dome = dome,
		capsule = capsule,
		pad = pad,
		prompt = prompt,
		helpPrompt = helpPrompt,
		label = label,
	}
end

local function buildMachine(plotCFrame: CFrame, color: Color3, parent: Instance): ProximityPrompt
	local machine = WorldParts.model("DnaMachine", parent)
	local origin = localCFrame(plotCFrame, PlotLayout.MACHINE_POSITION)

	WorldParts.part({ name = "Foot", size = Vector3.new(11, 1.5, 7), cframe = origin * CFrame.new(0, 0.75, 0), color = NAVY, parent = machine })
	local body = WorldParts.part({
		name = "Body",
		size = Vector3.new(9, 9, 5.5),
		cframe = origin * CFrame.new(0, 6, 0),
		color = Color3.fromRGB(255, 63, 164),
		parent = machine,
	})
	local screen = WorldParts.part({
		name = "Screen",
		size = Vector3.new(7, 3, 0.3),
		cframe = origin * CFrame.new(0, 8, -2.85),
		color = NAVY,
		parent = machine,
	})
	WorldParts.surfaceLabel(screen, Enum.NormalId.Front, "🧬 DNA SPIN", Color3.fromRGB(120, 255, 240))
	WorldParts.part({
		name = "Button",
		size = Vector3.new(2.6, 2.6, 2.6),
		cframe = origin * CFrame.new(0, 4.2, -2.9),
		color = Color3.fromRGB(255, 220, 40),
		material = Enum.Material.Neon,
		shape = Enum.PartType.Ball,
		parent = machine,
	})

	-- Glass tube on top with a helix the client spins (see PetAnimator / MachineAnimator).
	local tubeCenter = origin * CFrame.new(0, 14.5, 0)
	WorldParts.part({
		name = "Tube",
		size = Vector3.new(8, 5, 5),
		cframe = tubeCenter * CFrame.Angles(0, 0, math.rad(90)),
		color = GLASS,
		material = Enum.Material.Glass,
		shape = Enum.PartType.Cylinder,
		transparency = 0.6,
		canCollide = false,
		parent = machine,
	})
	local helix = WorldParts.model("Helix", machine)
	local strandColors = { Color3.fromRGB(30, 200, 255), Color3.fromRGB(255, 63, 164) }
	for step = 0, 11 do
		local height = -3.3 + step * 0.6
		local angle = step * math.rad(40)
		for strandIndex, strandColor in strandColors do
			local strandAngle = angle + (strandIndex - 1) * math.pi
			WorldParts.part({
				name = "Bead",
				size = Vector3.new(0.7, 0.7, 0.7),
				cframe = tubeCenter * CFrame.new(math.cos(strandAngle) * 1.4, height, math.sin(strandAngle) * 1.4),
				color = strandColor,
				material = Enum.Material.Neon,
				shape = Enum.PartType.Ball,
				canCollide = false,
				parent = helix,
			})
		end
	end
	helix:SetAttribute("SpinSpeed", 1.5)
	WorldParts.disc({ name = "TubeCap", radius = 2.8, thickness = 0.8, cframe = tubeCenter * CFrame.new(0, 4.3, 0), color = color, parent = machine })

	return WorldParts.prompt(body, { name = "SpinPrompt", actionText = "Spin DNA", objectText = "DNA Machine", maxDistance = 14 })
end

local function buildCollectPad(plotCFrame: CFrame, parent: Instance): (BasePart, TextLabel)
	local pad = WorldParts.part({
		name = "CollectPad",
		size = Vector3.new(8, 0.6, 8),
		cframe = localCFrame(plotCFrame, PlotLayout.COLLECT_PAD_POSITION + Vector3.new(0, 0.3, 0)),
		color = Color3.fromRGB(82, 224, 46),
		material = Enum.Material.Neon,
		parent = parent,
	})
	local label = WorldParts.billboardLabel(pad, {
		name = "CollectBillboard",
		text = "$0",
		size = UDim2.new(4, 120, 1.4, 42),
		offset = Vector3.new(0, 4, 0),
		textColor = Color3.fromRGB(120, 255, 90),
		alwaysOnTop = true,
	})
	return pad, label
end

local function buildExpandSign(plotCFrame: CFrame, color: Color3, parent: Instance): (ProximityPrompt, TextLabel)
	local sign = WorldParts.model("ExpandSign", parent)
	local origin = localCFrame(plotCFrame, PlotLayout.EXPAND_SIGN_POSITION)
	local boardThickness = 0.6
	local postThickness = 1
	local postHeight = 7
	WorldParts.part({
		name = "Post",
		size = Vector3.new(postThickness, postHeight, postThickness),
		cframe = origin * CFrame.new(0, postHeight / 2, postBehindBoardOffset(boardThickness, postThickness)),
		color = WOOD_DARK,
		parent = sign,
	})
	local board = WorldParts.part({
		name = "Board",
		size = Vector3.new(10, 5, boardThickness),
		cframe = origin * CFrame.new(0, 6.5, 0),
		color = color,
		parent = sign,
	})
	local label = WorldParts.surfaceLabel(board, Enum.NormalId.Front, "EXPAND PEN")
	local prompt = WorldParts.prompt(board, { name = "ExpandPrompt", actionText = "Expand Pen", objectText = "Pen", maxDistance = 12 })
	return prompt, label
end

local function addFenceSide(penModel: Model, penCFrame: CFrame, from: Vector3, to: Vector3, hasGate: boolean)
	local direction = to - from
	local length = direction.Magnitude
	local unit = direction.Unit
	local postCount = math.max(1, math.floor(length / FENCE_POST_SPACING))
	local gateStart = length / 2 - GATE_WIDTH / 2
	local gateEnd = length / 2 + GATE_WIDTH / 2

	for index = 0, postCount do
		local distance = index / postCount * length
		if not (hasGate and distance > gateStart and distance < gateEnd) then
			WorldParts.part({
				name = "Post",
				size = Vector3.new(0.8, FENCE_HEIGHT, 0.8),
				cframe = penCFrame * CFrame.new(from + unit * distance + Vector3.new(0, FENCE_HEIGHT / 2, 0)),
				color = WOOD_DARK,
				parent = penModel,
			})
		end
	end

	local segments = if hasGate then { { 0, gateStart }, { gateEnd, length } } else { { 0, length } }
	for _, segment in segments do
		local segmentLength = segment[2] - segment[1]
		local middle = from + unit * (segment[1] + segmentLength / 2)
		local yaw = math.atan2(-unit.X, -unit.Z)
		for _, railHeight in { 1.2, 2.5 } do
			WorldParts.part({
				name = "Rail",
				size = Vector3.new(0.35, 0.45, segmentLength),
				cframe = penCFrame * CFrame.new(middle + Vector3.new(0, railHeight, 0)) * CFrame.Angles(0, yaw, 0),
				color = WOOD,
				parent = penModel,
			})
		end
	end
end

function PlotBuilder.rebuildPen(plot: Plot, capacity: number)
	if plot.penModel then
		plot.penModel:Destroy()
	end
	local penModel = WorldParts.model("Pen", plot.model)
	local penCFrame = localCFrame(plot.cframe, PlotLayout.PEN_CENTER)
	local side = PlotLayout.getPenSide(capacity)
	local half = side / 2

	WorldParts.part({
		name = "Floor",
		size = Vector3.new(side, 0.2, side),
		cframe = penCFrame * CFrame.new(0, 0.1, 0),
		color = PEN_GRASS,
		material = Enum.Material.Grass,
		parent = penModel,
	})

	local corners = {
		frontLeft = Vector3.new(-half, 0, -half),
		frontRight = Vector3.new(half, 0, -half),
		backLeft = Vector3.new(-half, 0, half),
		backRight = Vector3.new(half, 0, half),
	}
	addFenceSide(penModel, penCFrame, corners.frontLeft, corners.frontRight, true)
	addFenceSide(penModel, penCFrame, corners.backLeft, corners.backRight, false)
	addFenceSide(penModel, penCFrame, corners.frontLeft, corners.backLeft, false)
	addFenceSide(penModel, penCFrame, corners.frontRight, corners.backRight, false)

	plot.penModel = penModel
	-- Wander bounds for the client-side pet animator.
	plot.petsFolder:SetAttribute("PenCenter", penCFrame.Position)
	plot.petsFolder:SetAttribute("PenHalfSize", half - 2)
end

function PlotBuilder.build(plotIndex: number, parent: Instance): Plot
	local plotCFrame = PlotLayout.getPlotCFrame(plotIndex)
	local color = PlotLayout.PLOT_COLORS[plotIndex]
	local model = WorldParts.model(`Plot{plotIndex}`, parent)
	model:SetAttribute("PlotIndex", plotIndex)
	model:SetAttribute("PlotColor", color)
	model:SetAttribute("OwnerUserId", 0)

	buildGround(plotCFrame, color, model)
	local ownerLabel = buildOwnerSign(plotCFrame, color, model)

	local incubatorsFolder = WorldParts.folder("Incubators", model)
	local incubators = {}
	for number = 1, Economy.INCUBATOR_MAX_COUNT do
		incubators[number] = buildIncubator(plotCFrame, number, color, incubatorsFolder)
	end

	local spinPrompt = buildMachine(plotCFrame, color, model)
	local collectPad, collectLabel = buildCollectPad(plotCFrame, model)
	local expandPrompt, expandLabel = buildExpandSign(plotCFrame, color, model)
	local petsFolder = WorldParts.folder("PenPets", model)

	local plot: Plot = {
		index = plotIndex,
		cframe = plotCFrame,
		color = color,
		model = model,
		penModel = nil,
		petsFolder = petsFolder,
		incubators = incubators,
		collectPad = collectPad,
		collectLabel = collectLabel,
		expandPrompt = expandPrompt,
		expandLabel = expandLabel,
		spinPrompt = spinPrompt,
		ownerLabel = ownerLabel,
		-- Face the pen (+Z in plot space) when spawning.
		spawnCFrame = localCFrame(plotCFrame, PlotLayout.SPAWN_POSITION) * CFrame.Angles(0, math.pi, 0),
	}
	PlotBuilder.rebuildPen(plot, Economy.PEN_START_CAPACITY)
	return plot
end

-- Follows a chain of child names; nil as soon as one is missing.
local function findPath(root: Instance, path: { string }): Instance?
	local current: Instance? = root
	for _, childName in path do
		current = current and current:FindFirstChild(childName)
	end
	return current
end

local function findTextLabel(root: Instance, path: { string }): TextLabel?
	local found = findPath(root, path)
	return if found and found:IsA("TextLabel") then found else nil
end

local function findPrompt(root: Instance, path: { string }): ProximityPrompt?
	local found = findPath(root, path)
	return if found and found:IsA("ProximityPrompt") then found else nil
end

local function findPart(root: Instance, path: { string }): BasePart?
	local found = findPath(root, path)
	return if found and found:IsA("BasePart") then found else nil
end

local function adoptIncubator(incubatorsFolder: Instance, number: number): IncubatorHandle?
	local model = incubatorsFolder:FindFirstChild(`Incubator{number}`)
	if not model or not model:IsA("Model") then
		return nil
	end
	local base = findPart(model, { "Base" })
	local dome = findPart(model, { "Dome" })
	local capsule = findPart(model, { "Capsule" })
	local pad = findPart(model, { "Pad" })
	local prompt = findPrompt(model, { "Base", "IncubatorPrompt" })
	local label = findTextLabel(model, { "Dome", "StatusBillboard", "Label" })
	if not (base and dome and capsule and pad and prompt and label) then
		return nil
	end
	return {
		number = number,
		model = model,
		base = base,
		dome = dome,
		capsule = capsule,
		pad = pad,
		prompt = prompt,
		helpPrompt = getOrCreateHelpPrompt(base, number),
		label = label,
	}
end

--[[
	Wraps a plot saved in the place (built by MapExporter, then possibly moved or
	decorated in Studio) in the same handles `build` returns. The plot's position comes
	from its Ground part, so a moved plot still spawns players and pens correctly.
	Returns nil, plus the reason, when a piece the game needs is missing; the caller
	then rebuilds that plot from code.
]]
function PlotBuilder.adopt(model: Model, plotIndex: number): (Plot?, string?)
	local ground = findPart(model, { "Ground" })
	if not ground then
		return nil, "Ground"
	end
	local plotCFrame = ground.CFrame * CFrame.new(0, 1, 0)

	local incubatorsFolder = model:FindFirstChild("Incubators")
	if not incubatorsFolder then
		return nil, "Incubators"
	end
	local incubators = {}
	for number = 1, Economy.INCUBATOR_MAX_COUNT do
		local incubator = adoptIncubator(incubatorsFolder, number)
		if not incubator then
			return nil, `Incubator{number}`
		end
		incubators[number] = incubator
	end

	local required = {
		ownerLabel = findTextLabel(model, { "OwnerSign", "Board", "SurfaceGui", "Label" }),
		spinPrompt = findPrompt(model, { "DnaMachine", "Body", "SpinPrompt" }),
		collectPad = findPart(model, { "CollectPad" }),
		collectLabel = findTextLabel(model, { "CollectPad", "CollectBillboard", "Label" }),
		expandPrompt = findPrompt(model, { "ExpandSign", "Board", "ExpandPrompt" }),
		expandLabel = findTextLabel(model, { "ExpandSign", "Board", "SurfaceGui", "Label" }),
	}
	for handleName, handle in required do
		if not handle then
			return nil, handleName
		end
	end

	local petsFolder = model:FindFirstChild("PenPets")
	if not petsFolder or not petsFolder:IsA("Folder") then
		petsFolder = WorldParts.folder("PenPets", model)
	end
	petsFolder:ClearAllChildren()

	local savedColor = model:GetAttribute("PlotColor")
	model:SetAttribute("PlotIndex", plotIndex)
	model:SetAttribute("OwnerUserId", 0)
	required.ownerLabel.Text = "Empty Plot"
	required.collectLabel.Text = "$0"

	local pen = model:FindFirstChild("Pen")
	local plot: Plot = {
		index = plotIndex,
		cframe = plotCFrame,
		color = if typeof(savedColor) == "Color3" then savedColor else PlotLayout.PLOT_COLORS[plotIndex],
		model = model,
		penModel = if pen and pen:IsA("Model") then pen else nil,
		petsFolder = petsFolder :: Folder,
		incubators = incubators,
		collectPad = required.collectPad,
		collectLabel = required.collectLabel,
		expandPrompt = required.expandPrompt,
		expandLabel = required.expandLabel,
		spinPrompt = required.spinPrompt,
		ownerLabel = required.ownerLabel,
		spawnCFrame = localCFrame(plotCFrame, PlotLayout.SPAWN_POSITION) * CFrame.Angles(0, math.pi, 0),
	}
	PlotBuilder.rebuildPen(plot, Economy.PEN_START_CAPACITY)
	return plot, nil
end

return table.freeze(PlotBuilder)
