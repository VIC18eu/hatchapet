--[[
	Edit-mode tool: writes every species model into the place as the Pet Gallery
	(Workspace.PetGallery), one row per rarity, so pets can be seen and edited in Studio.
	The game then uses those models (see PetModelLibrary) instead of the code looks.

	Run from the Studio command bar (Edit mode), then save the place:
		require(game.ServerScriptService.Server.World.PetGalleryExporter).generate()
	  adds the species that are missing from the gallery (new pets), keeps the others.

		require(game.ServerScriptService.Server.World.PetGalleryExporter).resetPet("Dragon")
	  puts one species back to its code look (where it stands in the gallery).

		require(game.ServerScriptService.Server.World.PetGalleryExporter).generate(true)
	  rebuilds the whole gallery from code (every edit made in Studio is lost).

		require(game.ServerScriptService.Server.World.PetGalleryExporter).upgradeVoxels()
	  turns the old voxel models (Super Rare and below, saved before every species became
	  a sculpt) into sculpts with fusion slots and sockets, keeping their Studio edits.

	Every species is written as a sculpt (PetModelKind "Sculpt"): its slot sub-models and
	sockets let fusions graft its parts.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PetModelLibrary = require(Shared.PetFactory.PetModelLibrary)
local SculptBuilder = require(Shared.PetFactory.SculptBuilder)
local Pets = require(Shared.Config.Pets)
local Rarities = require(Shared.Config.Rarities)

--[[
	East of the map (it ends around X = 225), where nothing else is built. Rows start at
	ORIGIN (rarity sign) and run towards -X, so seen from the front (the pets face -Z)
	they read from left to right; rarities go back row by row, Common in front.
]]
local ORIGIN = Vector3.new(560, 0, -200)
local ROW_SPACING = 26
local PET_GAP = 5
local MIN_PET_WIDTH = 3
local ROW_MARGIN = 8
local FLOOR_THICKNESS = 1
local FLOOR_DEPTH = 18
local LABEL_HEIGHT = 1.8
local SIGN_SIZE = Vector3.new(12, 5, 0.6)
local SIGN_NAME = "RowSign"
local FLOOR_NAME = "RowFloor"
local LABEL_NAME = "PetLabel"

local PetGalleryExporter = {}

local function assertEditMode()
	assert(not RunService:IsRunning(), "PetGalleryExporter only runs in Edit mode (stop Play first).")
end

-- The species' code sculpt, packed as a gallery model (slot sub-models, sockets, attributes).
local function buildGalleryModel(petId: string): Model
	local sculptModel, sculptData = SculptBuilder.buildCodeSculpt(petId)
	assert(sculptModel and sculptData, `No code look for pet {petId}`)
	return PetModelLibrary.packSculpt(sculptModel, petId, sculptData)
end

local function createDisplayPart(name: string, size: Vector3, cframe: CFrame, color: Color3, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	-- Locked so clicking around the gallery selects the pets, not the floor and signs.
	part.Locked = true
	part.Parent = parent
	return part
end

local function addText(part: BasePart, text: string, textColor: Color3, isBillboard: boolean)
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextScaled = true
	label.Font = Enum.Font.FredokaOne
	label.TextColor3 = textColor
	label.TextStrokeTransparency = 0.2
	if isBillboard then
		-- Sized in studs (the width of the pet's spot), so neighbouring names never overlap.
		local billboard = Instance.new("BillboardGui")
		billboard.Size = UDim2.fromScale(part:GetAttribute("LabelWidth") or 4, 1)
		billboard.MaxDistance = 140
		billboard.Adornee = part
		label.Parent = billboard
		billboard.Parent = part
	else
		local surface = Instance.new("SurfaceGui")
		surface.Face = Enum.NormalId.Front
		surface.PixelsPerStud = 15
		label.Parent = surface
		surface.Parent = part
	end
end

local function getRowZ(rowIndex: number): number
	return ORIGIN.Z + (rowIndex - 1) * ROW_SPACING
end

local function getDisplayFolder(gallery: Instance): Folder
	local display = gallery:FindFirstChild(PetModelLibrary.DISPLAY_FOLDER_NAME)
	if not display then
		display = Instance.new("Folder")
		display.Name = PetModelLibrary.DISPLAY_FOLDER_NAME
		display.Parent = gallery
	end
	return display :: Folder
end

local function addLabel(display: Folder, model: Model, displayName: string)
	local boundsCFrame, boundsSize = model:GetBoundingBox()
	local top = boundsCFrame.Position + Vector3.new(0, boundsSize.Y / 2 + LABEL_HEIGHT, 0)
	local anchor = createDisplayPart(LABEL_NAME, Vector3.one * 0.2, CFrame.new(top), Color3.new(1, 1, 1), display)
	anchor.Transparency = 1
	anchor:SetAttribute("LabelWidth", math.max(boundsSize.X, MIN_PET_WIDTH) + PET_GAP - 0.5)
	addText(anchor, displayName, Color3.new(1, 1, 1), true)
end

-- Where the next pet of a row goes: past the last pet already in it (rows run towards -X).
local function getRowEnd(rarityFolder: Instance): number
	local rowEnd = ORIGIN.X
	for _, model in rarityFolder:GetChildren() do
		if model:IsA("Model") then
			local boundsCFrame, boundsSize = model:GetBoundingBox()
			rowEnd = math.min(rowEnd, boundsCFrame.Position.X - boundsSize.X / 2 - PET_GAP)
		end
	end
	return rowEnd
end

local function placeInRow(model: Model, x: number, rowZ: number): number
	local _, size = model:GetBoundingBox()
	local width = math.max(size.X, MIN_PET_WIDTH)
	model:PivotTo(CFrame.new(x - width / 2, ORIGIN.Y, rowZ))
	return x - width - PET_GAP
end

local function buildRowDisplay(display: Folder, rarity, rowZ: number, rowEnd: number)
	for _, child in display:GetChildren() do
		if child:GetAttribute("RarityId") == rarity.id then
			child:Destroy()
		end
	end
	local signEnd = ORIGIN.X + SIGN_SIZE.X + 2
	local floorStart = rowEnd + PET_GAP - ROW_MARGIN / 2
	local floorLength = signEnd + ROW_MARGIN / 2 - floorStart
	local floor = createDisplayPart(
		FLOOR_NAME,
		Vector3.new(floorLength, FLOOR_THICKNESS, FLOOR_DEPTH),
		CFrame.new(floorStart + floorLength / 2, ORIGIN.Y - FLOOR_THICKNESS / 2, rowZ),
		rarity.color:Lerp(Color3.new(1, 1, 1), 0.55),
		display
	)
	floor:SetAttribute("RarityId", rarity.id)

	local sign = createDisplayPart(
		SIGN_NAME,
		SIGN_SIZE,
		CFrame.new(signEnd - SIGN_SIZE.X / 2, ORIGIN.Y + SIGN_SIZE.Y / 2, rowZ),
		rarity.color,
		display
	)
	sign:SetAttribute("RarityId", rarity.id)
	addText(sign, rarity.displayName, Color3.new(1, 1, 1), false)
end

local function getOrCreateFolder(parent: Instance, name: string): Folder
	local folder = parent:FindFirstChild(name)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = name
		folder.Parent = parent
	end
	return folder :: Folder
end

--[[
	Builds the gallery (or only its missing species). Returns a summary for the command bar.
	Yields once per rarity row so Studio stays responsive.
]]
function PetGalleryExporter.generate(shouldReplace: boolean?): string
	assertEditMode()
	local existing = workspace:FindFirstChild(PetModelLibrary.GALLERY_NAME)
	if existing and shouldReplace then
		existing:Destroy()
		existing = nil
	end
	local gallery = existing or Instance.new("Folder")
	gallery.Name = PetModelLibrary.GALLERY_NAME
	gallery.Parent = workspace
	local display = getDisplayFolder(gallery)

	local added = 0
	for rowIndex, rarity in Rarities.List do
		local rarityFolder = getOrCreateFolder(gallery, rarity.id)
		local rowZ = getRowZ(rowIndex)
		local x = getRowEnd(rarityFolder)
		for _, species in Pets.ByRarity[rarity.id] do
			if not rarityFolder:FindFirstChild(species.id) then
				local model = buildGalleryModel(species.id)
				x = placeInRow(model, x, rowZ)
				model.Parent = rarityFolder
				addLabel(display, model, species.displayName)
				added += 1
			end
		end
		buildRowDisplay(display, rarity, rowZ, getRowEnd(rarityFolder))
		task.wait()
	end
	return `Pet Gallery ready ({added} species added). Save the place to keep it.`
end

-- Puts one species back to its code look, where its model stands now.
function PetGalleryExporter.resetPet(petId: string): string
	assertEditMode()
	local species = Pets.get(petId)
	local gallery = workspace:FindFirstChild(PetModelLibrary.GALLERY_NAME)
	assert(gallery, "There is no Pet Gallery yet: run generate() first.")
	local rarityFolder = getOrCreateFolder(gallery, species.rarityId)
	local old = rarityFolder:FindFirstChild(petId)
	local model = buildGalleryModel(petId)
	if old and old:IsA("Model") then
		local root = old:FindFirstChild("Root")
		model:PivotTo(if root and root:IsA("BasePart") then root.CFrame else old:GetPivot())
		old:Destroy()
	else
		local rowIndex = table.find(Rarities.List, Rarities.get(species.rarityId)) or 1
		placeInRow(model, getRowEnd(rarityFolder), getRowZ(rowIndex))
		addLabel(getDisplayFolder(gallery), model, species.displayName)
	end
	model.Parent = rarityFolder
	return `{species.displayName} is back to its code look. Save the place to keep it.`
end

--[[
	Upgrades every old voxel model in the gallery to a sculpt (see
	PetModelLibrary.upgradeVoxel). Parts added in Studio stay in Base: move them into a
	slot sub-model (Headgear, Wings, Tail, Back, Aura) if fusions should pass them on.
]]
function PetGalleryExporter.upgradeVoxels(): string
	assertEditMode()
	local gallery = workspace:FindFirstChild(PetModelLibrary.GALLERY_NAME)
	assert(gallery, "There is no Pet Gallery yet: run generate() first.")
	local lines = {}
	for _, species in Pets.List do
		local model = gallery:FindFirstChild(species.rarityId)
		model = model and model:FindFirstChild(species.id)
		if model and model:IsA("Model") and model:GetAttribute("PetModelKind") == "Voxel" then
			local codeModel, codeData = SculptBuilder.buildCodeSculpt(species.id)
			assert(codeModel and codeData, `No code look for pet {species.id}`)
			local grouped, unmatched = PetModelLibrary.upgradeVoxel(model, codeModel, codeData)
			codeModel:Destroy()
			local line = `{species.id}: {grouped} parts in slots`
			if #unmatched > 0 then
				line ..= `, kept in Base (no code part): {table.concat(unmatched, ", ")}`
			end
			table.insert(lines, line)
		end
	end
	if #lines == 0 then
		return "No old voxel models left in the Pet Gallery."
	end
	local summary = `Upgraded {#lines} voxel models to sculpts. Save the place and publish the Pet Gallery package.`
	return summary .. "\n" .. table.concat(lines, "\n")
end

return table.freeze(PetGalleryExporter)
