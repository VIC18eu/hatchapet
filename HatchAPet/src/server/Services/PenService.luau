--[[
	The pen: which pets earn money, their 3D models, and pen expansion.
	Pets not in the pen stay in the player's inventory (data.pets with isInPen = false).
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Economy = require(Shared.Config.Economy)
local Modifiers = require(Shared.Config.Modifiers)
local NumberFormat = require(Shared.Util.NumberFormat)
local PetFactory = require(Shared.PetFactory)
local PetInfo = require(Shared.PetInfo)
local PetMath = require(Shared.PetMath)

local RemoteGuard = require(script.Parent.Parent.Network.RemoteGuard)
local Validate = require(script.Parent.Parent.Network.Validate)

local PET_PROMPT_DISTANCE = 9
local LABEL_OUTLINE_COLOR = Color3.fromRGB(27, 27, 58)
local TRAIT_TEXT_COLOR = "#FFE27A"
local INCOME_TEXT_COLOR = "#78FF5A"
-- Billboard studs per text line.
local LABEL_LINE_HEIGHT = 0.85

local PenService = {}

local services
local petModels: { [Player]: { [string]: Model } } = {}
local random = Random.new()

local function toHex(color: Color3): string
	return "#" .. color:ToHex()
end

local function colored(text: string, hexColor: string): string
	return `<font color="{hexColor}">{text}</font>`
end

-- "Shiny Gold" in each modifier's colour, or nil when the pet has none.
local function describeModifiers(pet): string?
	local modifierNames = {}
	for _, modifier in Modifiers.List do
		if pet.modifiers[modifier.id] then
			table.insert(modifierNames, colored(modifier.displayName, toHex(modifier.color)))
		end
	end
	return if #modifierNames > 0 then table.concat(modifierNames, " ") else nil
end

-- Billboard text and its line count (the billboard grows with extra lines).
local function buildPetLabelText(pet): (string, number)
	local rarity = PetInfo.getRarity(pet)
	local category = PetInfo.getCategory(pet)
	local traitText = PetInfo.describeTraits(pet)
	local lines = {}

	local modifierLine = describeModifiers(pet)
	if modifierLine then
		table.insert(lines, modifierLine)
	end
	table.insert(lines, `{colored(rarity.displayName, toHex(rarity.color))} {category.icon}`)
	table.insert(lines, PetInfo.getFullName(pet))
	if traitText ~= "" then
		table.insert(lines, colored(traitText, TRAIT_TEXT_COLOR))
	end
	table.insert(lines, colored(NumberFormat.moneyPerSecond(PetMath.getPetIncome(pet)), INCOME_TEXT_COLOR))
	return table.concat(lines, "\n"), #lines
end

local function addPetBillboard(model: Model, pet)
	local _, size = model:GetBoundingBox()
	local text, lineCount = buildPetLabelText(pet)
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "PetBillboard"
	billboard.Size = UDim2.fromScale(7, math.max(3.3, lineCount * LABEL_LINE_HEIGHT))
	billboard.StudsOffset = Vector3.new(0, size.Y + 1.5, 0)
	billboard.AlwaysOnTop = true
	billboard.MaxDistance = 60
	billboard.LightInfluence = 0
	billboard.Adornee = model.PrimaryPart
	billboard.Parent = model

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.RichText = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = text
	label.Parent = billboard

	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Color = LABEL_OUTLINE_COLOR
	stroke.Parent = label
end

local function addPetPrompt(player: Player, model: Model, pet)
	local _, size = model:GetBoundingBox()
	local attachment = Instance.new("Attachment")
	attachment.Name = "PromptAttachment"
	attachment.Position = Vector3.new(0, size.Y * 0.5, 0)
	attachment.Parent = model.PrimaryPart

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PetPrompt"
	prompt.ActionText = "Store"
	prompt.ObjectText = PetInfo.getDisplayName(pet)
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = PET_PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = attachment
	prompt.Triggered:Connect(function(triggeringPlayer)
		if triggeringPlayer == player then
			PenService.removePet(player, pet.uid)
		end
	end)
end

local function getRandomPenCFrame(plot): CFrame
	local center = plot.petsFolder:GetAttribute("PenCenter") :: Vector3
	local halfSize = plot.petsFolder:GetAttribute("PenHalfSize") :: number
	local offset = Vector3.new(random:NextNumber(-halfSize, halfSize), 0.2, random:NextNumber(-halfSize, halfSize))
	return CFrame.new(center + offset) * CFrame.Angles(0, random:NextNumber(0, math.pi * 2), 0)
end

local function spawnPetModel(player: Player, pet)
	local plot = services.PlotService.getPlot(player)
	if not plot then
		return
	end
	local model = PetFactory.buildPet(pet)
	-- Clients move pen pets around (WorldController). A non-atomic model streams part by
	-- part, and a part that streams back in lands at its server position, away from the
	-- rest of the pet. Atomic streams the whole pet at once, so it always stays in one piece.
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model:SetAttribute("Uid", pet.uid)
	model:PivotTo(getRandomPenCFrame(plot))
	addPetBillboard(model, pet)
	addPetPrompt(player, model, pet)
	model.Parent = plot.petsFolder
	petModels[player][pet.uid] = model
end

local function despawnPetModel(player: Player, uid: string)
	local models = petModels[player]
	local model = models and models[uid]
	if model then
		model:Destroy()
		models[uid] = nil
	end
end

local function updateExpandSign(player: Player)
	local plot = services.PlotService.getPlot(player)
	local data = services.DataService.get(player)
	if not plot or not data then
		return
	end
	local cost = Economy.getPenExpansionCost(data.penCapacity)
	local capacityText = `{PenService.getPetCountInPen(data)}/{data.penCapacity}`
	if cost then
		plot.expandLabel.Text = `EXPAND PEN\n{colored(NumberFormat.money(cost), INCOME_TEXT_COLOR)}\n🐾 {capacityText}`
		plot.expandPrompt.ActionText = `Expand ({NumberFormat.money(cost)})`
	else
		plot.expandLabel.Text = `PEN MAXED!\n🐾 {capacityText}`
		plot.expandPrompt.ActionText = "Max size"
	end
end

local function refresh(player: Player)
	updateExpandSign(player)
	services.StateService.markDirty(player)
end

function PenService.init(registry)
	services = registry

	RemoteGuard.onInvoke("PlacePetInPen", function(player, uid)
		if not Validate.isUid(uid) then
			return false, "Pet not found"
		end
		return PenService.placePet(player, uid)
	end)
	RemoteGuard.onInvoke("RemovePetFromPen", function(player, uid)
		if not Validate.isUid(uid) then
			return false, "Pet not found"
		end
		return PenService.removePet(player, uid)
	end)
	RemoteGuard.onInvoke("BuyPenExpansion", PenService.expand)
end

function PenService.start()
	for _, plot in services.PlotService.getAllPlots() do
		plot.expandPrompt.Triggered:Connect(function(player)
			if services.PlotService.getOwner(plot) == player then
				PenService.expand(player)
			end
		end)
	end
end

function PenService.loadPlayer(player: Player)
	local data = services.DataService.get(player)
	petModels[player] = {}

	-- Guard against data where more pets are in the pen than it can hold.
	local placedCount = 0
	for _, pet in data.pets do
		if pet.isInPen then
			if placedCount < data.penCapacity and PetInfo.isKnown(pet) then
				placedCount += 1
				spawnPetModel(player, pet)
			else
				pet.isInPen = false
			end
		end
	end
	updateExpandSign(player)
end

function PenService.unloadPlayer(player: Player)
	for uid in petModels[player] or {} do
		despawnPetModel(player, uid)
	end
	petModels[player] = nil
end

function PenService.getPetCountInPen(data): number
	local count = 0
	for _, pet in data.pets do
		if pet.isInPen then
			count += 1
		end
	end
	return count
end

function PenService.hasFreeSlot(player: Player): boolean
	local data = services.DataService.get(player)
	return data ~= nil and PenService.getPetCountInPen(data) < data.penCapacity
end

function PenService.placePet(player: Player, uid: string): (boolean, string?)
	local data = services.DataService.get(player)
	local pet = data and data.pets[uid]
	if not pet then
		return false, "Pet not found"
	end
	if pet.isInPen then
		return true
	end
	if not PenService.hasFreeSlot(player) then
		services.StateService.notify(player, "Your pen is full! Expand it at the sign.", "error")
		return false, "Pen is full"
	end
	pet.isInPen = true
	spawnPetModel(player, pet)
	refresh(player)
	return true
end

function PenService.removePet(player: Player, uid: string): (boolean, string?)
	local data = services.DataService.get(player)
	local pet = data and data.pets[uid]
	if not pet then
		return false, "Pet not found"
	end
	pet.isInPen = false
	despawnPetModel(player, uid)
	refresh(player)
	services.StateService.notify(player, `{PetInfo.getDisplayName(pet)} moved to your inventory`, "info")
	return true
end

--[[
	Takes a pet away from the player (pen model and record) and returns its record,
	e.g. when it goes into the Fusion Machine. Never yields.
]]
function PenService.takePet(player: Player, uid: string): any?
	local data = services.DataService.get(player)
	local pet = data and data.pets[uid]
	if not pet then
		return nil
	end
	data.pets[uid] = nil
	pet.isInPen = false
	despawnPetModel(player, uid)
	-- A pet that is gone can't stay in an open trade offer.
	if services.TradeService then
		services.TradeService.withdrawPet(player, uid)
	end
	refresh(player)
	return pet
end

--[[
	Removes the pen models of pets that left the pen or the player (e.g. traded away,
	see TradeService) and refreshes the pen sign. Never yields.
]]
function PenService.syncModels(player: Player)
	local data = services.DataService.get(player)
	local models = petModels[player]
	if not data or not models then
		return
	end
	for uid in models do
		local pet = data.pets[uid]
		if not pet or not pet.isInPen then
			despawnPetModel(player, uid)
		end
	end
	refresh(player)
end

function PenService.expand(player: Player): (boolean, string?)
	local data = services.DataService.get(player)
	if not data then
		return false
	end
	local cost = Economy.getPenExpansionCost(data.penCapacity)
	if not cost then
		services.StateService.notify(player, "Your pen is already max size!", "info")
		return false, "Max size"
	end
	if not services.EconomyService.trySpend(player, cost) then
		services.StateService.notify(player, `You need {NumberFormat.money(cost)} to expand!`, "error")
		return false, "Not enough money"
	end
	data.penCapacity += 1
	services.PlotService.rebuildPen(player, data.penCapacity)
	refresh(player)
	services.StateService.notify(player, `Pen expanded! {data.penCapacity} slots`, "success")
	return true
end

-- Admin tool: resizes the pen; pets that no longer fit go back to the inventory.
function PenService.setCapacity(player: Player, capacity: number)
	local data = services.DataService.get(player)
	if not data then
		return
	end
	data.penCapacity = capacity
	local placedCount = 0
	for uid, pet in data.pets do
		if pet.isInPen then
			placedCount += 1
			if placedCount > capacity then
				pet.isInPen = false
				despawnPetModel(player, uid)
			end
		end
	end
	services.PlotService.rebuildPen(player, capacity)
	refresh(player)
end

-- Admin tool: removes every pet the player owns. Returns how many were removed.
function PenService.deleteAllPets(player: Player): number
	local data = services.DataService.get(player)
	if not data then
		return 0
	end
	local removedCount = 0
	for uid in data.pets do
		despawnPetModel(player, uid)
		removedCount += 1
	end
	table.clear(data.pets)
	refresh(player)
	return removedCount
end

-- Called when a pet hatches: goes straight into the pen if there is room.
function PenService.addNewPet(player: Player, pet): boolean
	local data = services.DataService.get(player)
	data.pets[pet.uid] = pet
	if PenService.hasFreeSlot(player) then
		pet.isInPen = true
		spawnPetModel(player, pet)
	end
	refresh(player)
	return pet.isInPen
end

return PenService
