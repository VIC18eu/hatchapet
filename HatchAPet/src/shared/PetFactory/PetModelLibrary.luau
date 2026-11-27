--[[
	PetModelLibrary: the species models saved in the place, editable in Studio.

	Every species lives in the Pet Gallery as a real Model, so it can be seen, moved,
	recoloured and reshaped in Studio:

	  Workspace.PetGallery
	    <RarityId>/<petId>   Model (one per species; Root = the ground point under the pet)
	      Root               invisible root part; particles/lights and slot sockets hang on it
	      Base               everything that always belongs to the pet (body, head, face, legs)
	      Headgear / Wings / Tail / Back / Aura
	                         parts a fusion can swap with another species (see SculptBuilder)
	    Display              floor, signs and labels of the gallery (never used by the game)

	When a server starts, `publishGallery` moves the species models into
	ReplicatedStorage.PetModels (same <RarityId>/<petId> layout) and removes the gallery
	from the world, so players never see it and every client gets the same models.

	Model attributes:
	  PetModelKind  "Sculpt": every species (fusions graft its slots). "Voxel" marks the old
	                voxel models saved before Super Rare and below became sculpts: still
	                shown, but not grafted until PetGalleryExporter.upgradeVoxels() turns
	                them into sculpts (upgradeVoxel, keeping their Studio edits)
	  Floats        hovering pets bob in the air instead of hopping
	  CoatColor     optional: coat colour fusions recolour; else the Body part's
	Sockets are Attachments on Root named "Socket<Slot>", with attributes SocketSize
	(reference length at scale 1) and SocketSurfaces ("Head,Crown").

	Models without PetModelKind are hand-made models: they replace the species' look
	(re-rooted on the ground under their centre) and are never grafted.

	Species without a model in the place fall back to their code sculpt (Sculpts /
	VoxelSculpt), which is also what the gallery exporter writes
	(server/World/PetGalleryExporter).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Pets = require(script.Parent.Parent.Config.Pets)
local Sculpt = require(script.Parent.Sculpt)

export type ModelKind = "Sculpt" | "Voxel" | "Custom"

export type SculptData = {
	sockets: { [string]: Sculpt.Socket },
	scale: number,
	isFloating: boolean,
	-- Explicit coat colour (Sculpt.setCoat); nil = colour of the Body part.
	coatColor: Color3?,
}

local GALLERY_NAME = "PetGallery"
local DISPLAY_FOLDER_NAME = "Display"
local RUNTIME_FOLDER_NAME = "PetModels"
local ROOT_NAME = "Root"
local BASE_GROUP_NAME = "Base"
local SOCKET_PREFIX = "Socket"

local KIND_ATTRIBUTE = "PetModelKind"
local FLOATS_ATTRIBUTE = "Floats"
local COAT_ATTRIBUTE = "CoatColor"
local SOCKET_SIZE_ATTRIBUTE = "SocketSize"
local SOCKET_SURFACES_ATTRIBUTE = "SocketSurfaces"
local GROUP_ATTRIBUTE = Sculpt.GROUP_ATTRIBUTE
-- Attributes an upgraded voxel part copies from the code part it matches.
local MATCHED_ATTRIBUTES = { "AnimKind", "AnimHinge", "AnimSide" }
-- Upgrading voxel models: a saved part matches the nearest code part of the same name within this (studs).
local UPGRADE_MATCH_DISTANCE = 1

-- Clients wait this long (once) for the server to publish the models before using code looks.
local CLIENT_WAIT_SECONDS = 10

local PetModelLibrary = {}

PetModelLibrary.GALLERY_NAME = GALLERY_NAME
PetModelLibrary.DISPLAY_FOLDER_NAME = DISPLAY_FOLDER_NAME
PetModelLibrary.BASE_GROUP_NAME = BASE_GROUP_NAME

local isSlot: { [string]: boolean } = {}
for _, slot in Sculpt.SLOTS do
	isSlot[slot] = true
end

-- Ready-to-clone copies (flattened, rooted at the origin), built once per species.
local preparedSculpts: { [string]: { model: Model, data: SculptData } } = {}
local preparedModels: { [string]: Model } = {}
local hasWaitedForModels = false

-- Lookup -----------------------------------------------------------------------------------

local function getRuntimeFolder(): Instance?
	local folder = ReplicatedStorage:FindFirstChild(RUNTIME_FOLDER_NAME)
	if not folder and not hasWaitedForModels and RunService:IsClient() and RunService:IsRunning() then
		hasWaitedForModels = true
		folder = ReplicatedStorage:WaitForChild(RUNTIME_FOLDER_NAME, CLIENT_WAIT_SECONDS)
	end
	return folder
end

local function findIn(container: Instance, petId: string, rarityId: string): Model?
	local rarityFolder = container:FindFirstChild(rarityId)
	local model = rarityFolder and rarityFolder:FindFirstChild(petId)
	if model and model:IsA("Model") then
		return model
	end
	-- Hand-made models dropped straight into the folder still count.
	local direct = container:FindFirstChild(petId)
	return if direct and direct:IsA("Model") then direct else nil
end

-- The saved model of a species (runtime folder first, then the gallery in Edit mode).
function PetModelLibrary.findTemplate(petId: string): Model?
	local species = Pets.ById[petId]
	if not species then
		return nil
	end
	local runtimeFolder = getRuntimeFolder()
	local model = runtimeFolder and findIn(runtimeFolder, petId, species.rarityId)
	if model then
		return model
	end
	local gallery = workspace:FindFirstChild(GALLERY_NAME)
	return if gallery then findIn(gallery, petId, species.rarityId) else nil
end

function PetModelLibrary.getKind(petId: string): ModelKind?
	local template = PetModelLibrary.findTemplate(petId)
	if not template then
		return nil
	end
	local kind = template:GetAttribute(KIND_ATTRIBUTE)
	if (kind == "Sculpt" or kind == "Voxel") and template:FindFirstChild(ROOT_NAME) then
		return kind
	end
	return "Custom"
end

-- Preparing saved models ---------------------------------------------------------------------

local function settleParts(model: Model)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanTouch = false
		end
	end
end

--[[
	Moves every part out of the Base / slot sub-models into the model itself (the game
	expects a flat model) and tags it with the slot of the sub-model it was in, so moving a
	part between sub-models in Studio moves it between slots.
]]
local function flatten(model: Model)
	for _, child in model:GetChildren() do
		if child:IsA("Model") or child:IsA("Folder") then
			local slot = if isSlot[child.Name] then child.Name else nil
			for _, descendant in child:GetDescendants() do
				if descendant:IsA("BasePart") then
					descendant:SetAttribute(GROUP_ATTRIBUTE, slot)
					descendant.Parent = model
				end
			end
			child:Destroy()
		end
	end
end

-- Puts Root back at the origin (the model may have been moved or turned in the gallery).
local function rootAtOrigin(model: Model): BasePart
	local root = model:FindFirstChild(ROOT_NAME) :: BasePart
	model.PrimaryPart = root
	local toLocal = root.CFrame:Inverse()
	if root.CFrame ~= CFrame.identity then
		for _, descendant in model:GetDescendants() do
			if descendant:IsA("BasePart") then
				descendant.CFrame = toLocal * descendant.CFrame
			end
		end
	end
	return root
end

local function readSockets(root: BasePart): { [string]: Sculpt.Socket }
	local sockets = {}
	for _, child in root:GetChildren() do
		local slot = if child:IsA("Attachment") then string.match(child.Name, `^{SOCKET_PREFIX}(%a+)$`) else nil
		if slot and isSlot[slot] then
			local size = child:GetAttribute(SOCKET_SIZE_ATTRIBUTE)
			local surfacesText = child:GetAttribute(SOCKET_SURFACES_ATTRIBUTE)
			local surfaces = nil
			if type(surfacesText) == "string" and surfacesText ~= "" then
				surfaces = string.split(string.gsub(surfacesText, "%s", ""), ",")
			end
			sockets[slot] = table.freeze({
				position = child.Position,
				size = if type(size) == "number" and size > 0 then size else 1,
				surfaces = if surfaces then table.freeze(surfaces) else nil,
			})
			child:Destroy()
		end
	end
	return sockets
end

local function prepareSculpt(template: Model): { model: Model, data: SculptData }
	local model = template:Clone()
	flatten(model)
	settleParts(model)
	local root = rootAtOrigin(model)
	local scale = model:GetScale()
	if math.abs(scale - 1) > 1e-4 then
		model:ScaleTo(1)
	end
	local coat = model:GetAttribute(COAT_ATTRIBUTE)
	local data = table.freeze({
		sockets = table.freeze(readSockets(root)),
		scale = scale,
		isFloating = model:GetAttribute(FLOATS_ATTRIBUTE) == true,
		coatColor = if typeof(coat) == "Color3" then coat else nil,
	})
	return { model = model, data = data }
end

local function prepareVoxel(template: Model): Model
	local model = template:Clone()
	flatten(model)
	settleParts(model)
	rootAtOrigin(model)
	return model
end

local function createRoot(model: Model)
	local root = Instance.new("Part")
	root.Name = ROOT_NAME
	root.Size = Vector3.new(0.2, 0.2, 0.2)
	root.CFrame = CFrame.identity
	root.Transparency = 1
	root.Anchored = true
	root.CanCollide = false
	root.CanTouch = false
	root.CanQuery = false
	root.Parent = model
	model.PrimaryPart = root
end

-- Hand-made models: re-rooted so their pivot sits on the ground under their centre.
local function prepareCustom(template: Model): Model
	local model = template:Clone()
	settleParts(model)
	local boundingCFrame, boundingSize = model:GetBoundingBox()
	local groundPivot = CFrame.new(boundingCFrame.Position - Vector3.new(0, boundingSize.Y / 2, 0))
	model:PivotTo(groundPivot:Inverse() * model:GetPivot())
	createRoot(model)
	return model
end

--[[
	A sculpted species at scale 1 (fusion maths work there), flattened and rooted at the
	origin, plus its sockets, scale and coat. Nil when the species has no saved sculpt.
]]
function PetModelLibrary.loadSculpt(petId: string): (Model?, SculptData?)
	local prepared = preparedSculpts[petId]
	if not prepared then
		local template = PetModelLibrary.findTemplate(petId)
		if not template or PetModelLibrary.getKind(petId) ~= "Sculpt" then
			return nil, nil
		end
		prepared = prepareSculpt(template)
		preparedSculpts[petId] = prepared
	end
	return prepared.model:Clone(), prepared.data
end

-- A voxel or hand-made species model, ready to finish (sized and decorated by PetFactory).
function PetModelLibrary.loadModel(petId: string): Model?
	local prepared = preparedModels[petId]
	if not prepared then
		local kind = PetModelLibrary.getKind(petId)
		local template = PetModelLibrary.findTemplate(petId)
		if not template or (kind ~= "Voxel" and kind ~= "Custom") then
			return nil
		end
		prepared = if kind == "Voxel" then prepareVoxel(template) else prepareCustom(template)
		preparedModels[petId] = prepared
	end
	return prepared:Clone()
end

-- Saving models (gallery exporter) -----------------------------------------------------------

local function groupParts(model: Model)
	local groups: { [string]: Model } = {}
	local function getGroup(name: string): Model
		local group = groups[name]
		if not group then
			group = Instance.new("Model")
			group.Name = name
			group.Parent = model
			groups[name] = group
		end
		return group
	end
	getGroup(BASE_GROUP_NAME)
	for _, child in model:GetChildren() do
		if child:IsA("BasePart") and child ~= model.PrimaryPart then
			local slot = child:GetAttribute(GROUP_ATTRIBUTE)
			-- The sub-model is the slot from now on (see flatten).
			child:SetAttribute(GROUP_ATTRIBUTE, nil)
			child.Parent = getGroup(if type(slot) == "string" and isSlot[slot] then slot else BASE_GROUP_NAME)
		end
	end
end

local function addSocketAttachments(root: BasePart, sockets: { [string]: Sculpt.Socket })
	for slot, socket in sockets do
		local attachment = Instance.new("Attachment")
		attachment.Name = SOCKET_PREFIX .. slot
		attachment.Position = socket.position
		attachment:SetAttribute(SOCKET_SIZE_ATTRIBUTE, socket.size)
		if socket.surfaces then
			attachment:SetAttribute(SOCKET_SURFACES_ATTRIBUTE, table.concat(socket.surfaces, ","))
		end
		attachment.Parent = root
	end
end

--[[
	Turns a freshly built code sculpt (scale 1, root at the origin) into its gallery model:
	slot sub-models, socket attachments and attributes, scaled to its real size.
]]
function PetModelLibrary.packSculpt(model: Model, petId: string, data: SculptData): Model
	addSocketAttachments(model.PrimaryPart :: BasePart, data.sockets)
	groupParts(model)
	model.Name = petId
	model:SetAttribute(KIND_ATTRIBUTE, "Sculpt")
	model:SetAttribute(FLOATS_ATTRIBUTE, data.isFloating)
	if data.coatColor then
		model:SetAttribute(COAT_ATTRIBUTE, data.coatColor)
	end
	if math.abs(data.scale - 1) > 1e-4 then
		model:ScaleTo(data.scale)
	end
	return model
end

--[[
	Turns an old voxel gallery model (PetModelKind "Voxel") into a sculpt in place, keeping
	every edit made to it in Studio. `codeModel` / `data` are the species' code sculpt
	(scale 1, root at the origin): each saved part takes the slot and animation hinge of the
	nearest code part with the same name, each attachment those of the code attachment with
	its name, and the sockets come from the code sculpt. Parts with no match (added or moved
	far in Studio) stay in Base. Returns how many parts joined a slot and the unmatched ones.
]]
function PetModelLibrary.upgradeVoxel(model: Model, codeModel: Model, data: SculptData): (number, { string })
	local root = model:FindFirstChild(ROOT_NAME)
	assert(root and root:IsA("BasePart"), `{model.Name} has no Root part`)
	model.PrimaryPart = root
	local scale = model:GetScale()
	if math.abs(scale - 1) > 1e-4 then
		model:ScaleTo(1)
	end
	flatten(model)

	local candidates: { [string]: { BasePart } } = {}
	for _, part in codeModel:GetChildren() do
		if part:IsA("BasePart") and part ~= codeModel.PrimaryPart then
			candidates[part.Name] = candidates[part.Name] or {}
			table.insert(candidates[part.Name], part)
		end
	end
	local codeAttachments: { [string]: Attachment } = {}
	local codeRoot = codeModel.PrimaryPart
	for _, child in (if codeRoot then codeRoot:GetChildren() else {}) do
		if child:IsA("Attachment") then
			codeAttachments[child.Name] = child
		end
	end

	local toLocal = root.CFrame:Inverse()
	local grouped, unmatched = 0, {}
	for _, part in model:GetChildren() do
		if not part:IsA("BasePart") or part == root then
			continue
		end
		local position = (toLocal * part.CFrame).Position
		local options = candidates[part.Name] or {}
		local bestIndex, bestDistance = nil, UPGRADE_MATCH_DISTANCE
		for index, candidate in options do
			local distance = (candidate.Position - position).Magnitude
			if distance <= bestDistance then
				bestIndex, bestDistance = index, distance
			end
		end
		if bestIndex then
			local match = table.remove(options, bestIndex)
			local slot = match:GetAttribute(GROUP_ATTRIBUTE)
			part:SetAttribute(GROUP_ATTRIBUTE, slot)
			for _, name in MATCHED_ATTRIBUTES do
				part:SetAttribute(name, match:GetAttribute(name))
			end
			if slot then
				grouped += 1
			end
		else
			table.insert(unmatched, part.Name)
		end
	end
	for _, child in root:GetChildren() do
		if child:IsA("Attachment") then
			local match = codeAttachments[child.Name]
			child:SetAttribute(GROUP_ATTRIBUTE, if match then match:GetAttribute(GROUP_ATTRIBUTE) else nil)
		end
	end

	addSocketAttachments(root, data.sockets)
	groupParts(model)
	model:SetAttribute(KIND_ATTRIBUTE, "Sculpt")
	model:SetAttribute(FLOATS_ATTRIBUTE, data.isFloating)
	if math.abs(scale - 1) > 1e-4 then
		model:ScaleTo(scale)
	end
	return grouped, unmatched
end

-- Runtime ------------------------------------------------------------------------------------

--[[
	Server start: moves the gallery's species models into ReplicatedStorage.PetModels and
	removes the gallery (and its display) from the world.
]]
function PetModelLibrary.publishGallery()
	local runtimeFolder = ReplicatedStorage:FindFirstChild(RUNTIME_FOLDER_NAME)
	if not runtimeFolder then
		runtimeFolder = Instance.new("Folder")
		runtimeFolder.Name = RUNTIME_FOLDER_NAME
	end
	local gallery = workspace:FindFirstChild(GALLERY_NAME)
	if not gallery then
		-- Still published (empty), so clients never wait for it.
		runtimeFolder.Parent = ReplicatedStorage
		return
	end
	for _, child in gallery:GetChildren() do
		if child:IsA("Model") then
			child.Parent = runtimeFolder
		elseif child:IsA("Folder") and child.Name ~= DISPLAY_FOLDER_NAME then
			local rarityFolder = runtimeFolder:FindFirstChild(child.Name)
			if not rarityFolder then
				rarityFolder = Instance.new("Folder")
				rarityFolder.Name = child.Name
				rarityFolder.Parent = runtimeFolder
			end
			for _, model in child:GetChildren() do
				if model:IsA("Model") then
					model.Parent = rarityFolder
				end
			end
		end
	end
	runtimeFolder.Parent = ReplicatedStorage
	gallery:Destroy()
end

return table.freeze(PetModelLibrary)
