--[[
	Small helpers for building static world geometry in code.
]]

export type PartProperties = {
	name: string?,
	size: Vector3,
	cframe: CFrame,
	color: Color3?,
	material: Enum.Material?,
	shape: Enum.PartType?,
	transparency: number?,
	canCollide: boolean?,
	canQuery: boolean?,
	castShadow: boolean?,
	parent: Instance?,
}

local WorldParts = {}

function WorldParts.part(properties: PartProperties): Part
	local part = Instance.new("Part")
	part.Name = properties.name or "Part"
	part.Size = properties.size
	part.CFrame = properties.cframe
	part.Color = properties.color or Color3.fromRGB(200, 200, 200)
	part.Material = properties.material or Enum.Material.SmoothPlastic
	if properties.shape then
		part.Shape = properties.shape
	end
	part.Transparency = properties.transparency or 0
	part.Anchored = true
	part.CanCollide = if properties.canCollide == nil then true else properties.canCollide
	part.CanQuery = if properties.canQuery == nil then true else properties.canQuery
	part.CastShadow = if properties.castShadow == nil then true else properties.castShadow
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = properties.parent
	return part
end

function WorldParts.model(name: string, parent: Instance?): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	return model
end

function WorldParts.folder(name: string, parent: Instance?): Folder
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = parent
	return folder
end

-- A cylinder lying flat on the ground (Roblox cylinders run along X, so rotate 90° on Z).
function WorldParts.disc(properties: PartProperties & { radius: number, thickness: number }): Part
	local diameter = properties.radius * 2
	return WorldParts.part({
		name = properties.name,
		size = Vector3.new(properties.thickness, diameter, diameter),
		cframe = properties.cframe * CFrame.Angles(0, 0, math.rad(90)),
		color = properties.color,
		material = properties.material,
		shape = Enum.PartType.Cylinder,
		transparency = properties.transparency,
		canCollide = properties.canCollide,
		canQuery = properties.canQuery,
		castShadow = properties.castShadow,
		parent = properties.parent,
	})
end

--[[
	BillboardGui with a single bold text label. Returns the label so callers can update it.
]]
function WorldParts.billboardLabel(adornee: Instance, options: {
	name: string?,
	text: string,
	size: UDim2?,
	offset: Vector3?,
	textColor: Color3?,
	maxDistance: number?,
	-- Draw over geometry so nearby parts (domes, machines) never hide the text.
	alwaysOnTop: boolean?,
}): TextLabel
	local billboard = Instance.new("BillboardGui")
	billboard.Name = options.name or "Billboard"
	billboard.Size = options.size or UDim2.fromScale(8, 2)
	billboard.StudsOffset = options.offset or Vector3.new(0, 3, 0)
	billboard.AlwaysOnTop = options.alwaysOnTop == true
	billboard.LightInfluence = 0
	billboard.MaxDistance = options.maxDistance or 120
	billboard.Adornee = adornee
	billboard.Parent = adornee

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.RichText = true
	label.Text = options.text
	label.TextColor3 = options.textColor or Color3.new(1, 1, 1)
	label.Parent = billboard

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.fromRGB(27, 27, 58)
	stroke.Parent = label
	return label
end

function WorldParts.surfaceLabel(part: BasePart, face: Enum.NormalId, text: string, textColor: Color3?): TextLabel
	local surface = Instance.new("SurfaceGui")
	surface.Face = face
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.PixelsPerStud = 40
	surface.LightInfluence = 0
	surface.Parent = part

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.RichText = true
	label.Text = text
	label.TextColor3 = textColor or Color3.new(1, 1, 1)
	label.Parent = surface

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 4
	stroke.Color = Color3.fromRGB(27, 27, 58)
	stroke.Parent = label
	return label
end

function WorldParts.prompt(parent: Instance, options: {
	name: string,
	actionText: string,
	objectText: string?,
	holdDuration: number?,
	maxDistance: number?,
}): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = options.name
	prompt.ActionText = options.actionText
	prompt.ObjectText = options.objectText or ""
	prompt.HoldDuration = options.holdDuration or 0
	prompt.MaxActivationDistance = options.maxDistance or 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = parent
	return prompt
end

return table.freeze(WorldParts)
