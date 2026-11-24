--[[
	One market stall of the Trade Plaza: wooden floor, counter with display pedestals,
	striped awning, owner sign and hanging lanterns.

	Names BoothService relies on:
	  SignBoard (SurfaceGui "Sign" > TextLabel "Label")
	  PromptAnchor > ClaimPrompt, ManagePrompt
	  Slot1..SlotN (pedestals) > BuyPrompt, PriceBillboard > Label
	  Displays (folder for the listed pet models)
	Attributes: BoothId, OwnerUserId (0 when free).

	Local space: origin = floor point at the stall centre, customers stand on the -Z side.
]]

local WorldParts = require(script.Parent.WorldParts)

local WOOD = Color3.fromRGB(176, 120, 72)
local WOOD_DARK = Color3.fromRGB(120, 78, 45)
local CREAM = Color3.fromRGB(255, 246, 228)
local NAVY = Color3.fromRGB(27, 27, 58)
local LANTERN = Color3.fromRGB(255, 214, 120)

local WIDTH = 16
local DEPTH = 9
local COUNTER_HEIGHT = 3.2
local COUNTER_Z = -2.8
local AWNING_BACK_Y = 10.4
local AWNING_FRONT_Y = 8.2
local AWNING_FRONT_Z = -5
local AWNING_BACK_Z = 4
local STRIPE_COUNT = 8
local SLOT_SPACING = 2.5

local BoothBuilder = {
	SLOT_SIZE = Vector3.new(1.9, 0.5, 1.9),
	-- Largest size (studs) a pet on display may have.
	DISPLAY_SIZE = 2.4,
}

-- Stall walls are a softer shade of the stall colour.
local function soften(color: Color3, amount: number): Color3
	return color:Lerp(Color3.new(1, 1, 1), amount)
end

local function buildStructure(model: Model, origin: CFrame, color: Color3)
	WorldParts.part({ name = "Floor", size = Vector3.new(WIDTH, 0.6, DEPTH), cframe = origin * CFrame.new(0, 0.3, 0), color = WOOD, material = Enum.Material.WoodPlanks, parent = model })

	WorldParts.part({ name = "BackWall", size = Vector3.new(WIDTH, AWNING_BACK_Y - 0.6, 0.6), cframe = origin * CFrame.new(0, 0.6 + (AWNING_BACK_Y - 0.6) / 2, DEPTH / 2 - 0.3), color = soften(color, 0.55), parent = model })
	WorldParts.part({ name = "Shelf", size = Vector3.new(WIDTH - 2, 0.4, 1.4), cframe = origin * CFrame.new(0, 5.2, DEPTH / 2 - 1.2), color = WOOD_DARK, material = Enum.Material.Wood, parent = model })
	for index = -2, 2 do
		WorldParts.part({ name = "ShelfCrate", size = Vector3.new(1.4, 1.1, 1.1), cframe = origin * CFrame.new(index * 2.8, 5.95, DEPTH / 2 - 1.2), color = if index % 2 == 0 then color else CREAM, parent = model })
	end

	for _, x in { -WIDTH / 2 + 0.5, WIDTH / 2 - 0.5 } do
		for _, z in { AWNING_FRONT_Z + 0.8, DEPTH / 2 - 0.5 } do
			local height = if z < 0 then AWNING_FRONT_Y else AWNING_BACK_Y
			WorldParts.part({ name = "Post", size = Vector3.new(0.8, height, 0.8), cframe = origin * CFrame.new(x, height / 2, z), color = WOOD_DARK, material = Enum.Material.Wood, parent = model })
		end
	end

	-- Counter with a light top and a coloured front panel.
	WorldParts.part({ name = "Counter", size = Vector3.new(WIDTH - 1, COUNTER_HEIGHT - 0.6, 2.2), cframe = origin * CFrame.new(0, 0.6 + (COUNTER_HEIGHT - 0.6) / 2, COUNTER_Z), color = WOOD, material = Enum.Material.WoodPlanks, parent = model })
	WorldParts.part({ name = "CounterPanel", size = Vector3.new(WIDTH - 2, COUNTER_HEIGHT - 1.4, 0.2), cframe = origin * CFrame.new(0, 0.6 + (COUNTER_HEIGHT - 0.6) / 2, COUNTER_Z - 1.15), color = color, parent = model })
	WorldParts.part({ name = "CounterTop", size = Vector3.new(WIDTH - 0.4, 0.4, 2.8), cframe = origin * CFrame.new(0, COUNTER_HEIGHT + 0.2, COUNTER_Z), color = CREAM, parent = model })
end

local function buildAwning(model: Model, origin: CFrame, color: Color3)
	local rise = AWNING_BACK_Y - AWNING_FRONT_Y
	local run = AWNING_BACK_Z - AWNING_FRONT_Z
	local length = math.sqrt(rise * rise + run * run)
	local tilt = -math.atan2(rise, run)
	local centerY = (AWNING_BACK_Y + AWNING_FRONT_Y) / 2 + 0.2
	local centerZ = (AWNING_BACK_Z + AWNING_FRONT_Z) / 2
	local stripeWidth = (WIDTH + 1) / STRIPE_COUNT
	for index = 1, STRIPE_COUNT do
		local x = -(WIDTH + 1) / 2 + stripeWidth * (index - 0.5)
		WorldParts.part({
			name = "Awning",
			size = Vector3.new(stripeWidth, 0.3, length + 0.6),
			cframe = origin * CFrame.new(x, centerY, centerZ) * CFrame.Angles(tilt, 0, 0),
			color = if index % 2 == 0 then CREAM else color,
			parent = model,
		})
		-- Scalloped valance along the front edge.
		WorldParts.part({
			name = "Valance",
			size = Vector3.new(stripeWidth - 0.15, 0.9, 0.2),
			cframe = origin * CFrame.new(x, AWNING_FRONT_Y - 0.2, AWNING_FRONT_Z - 0.15),
			color = if index % 2 == 0 then color else CREAM,
			parent = model,
		})
	end
end

local function buildSign(model: Model, origin: CFrame, color: Color3)
	local board = WorldParts.part({
		name = "SignBoard",
		size = Vector3.new(WIDTH - 2, 2.8, 0.4),
		cframe = origin * CFrame.new(0, AWNING_FRONT_Y + 2.2, AWNING_FRONT_Z + 0.6),
		color = NAVY,
		parent = model,
	})
	WorldParts.part({ name = "SignTrim", size = Vector3.new(WIDTH - 1.6, 3.2, 0.3), cframe = origin * CFrame.new(0, AWNING_FRONT_Y + 2.2, AWNING_FRONT_Z + 0.75), color = color, material = Enum.Material.Neon, parent = model })

	local surface = Instance.new("SurfaceGui")
	surface.Name = "Sign"
	surface.Face = Enum.NormalId.Front
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.PixelsPerStud = 40
	surface.LightInfluence = 0
	surface.Parent = board
	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.fromScale(0.94, 0.9)
	label.Position = UDim2.fromScale(0.03, 0.05)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.RichText = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Text = ""
	label.Parent = surface
end

local function buildLanterns(model: Model, origin: CFrame)
	for _, x in { -WIDTH / 2 + 0.5, WIDTH / 2 - 0.5 } do
		WorldParts.part({ name = "LanternCord", size = Vector3.new(0.12, 1.2, 0.12), cframe = origin * CFrame.new(x, AWNING_FRONT_Y - 0.9, AWNING_FRONT_Z + 0.8), color = NAVY, canCollide = false, parent = model })
		local lantern = WorldParts.part({ name = "Lantern", size = Vector3.new(0.9, 1.1, 0.9), cframe = origin * CFrame.new(x, AWNING_FRONT_Y - 2, AWNING_FRONT_Z + 0.8), color = LANTERN, material = Enum.Material.Neon, canCollide = false, parent = model })
		local light = Instance.new("PointLight")
		light.Color = LANTERN
		light.Range = 14
		light.Brightness = 1.2
		light.Parent = lantern
	end
end

local function buildSlots(model: Model, origin: CFrame, slotCount: number, color: Color3)
	local firstX = -SLOT_SPACING * (slotCount - 1) / 2
	for index = 1, slotCount do
		local slot = WorldParts.part({
			name = `Slot{index}`,
			size = BoothBuilder.SLOT_SIZE,
			cframe = origin * CFrame.new(firstX + (index - 1) * SLOT_SPACING, COUNTER_HEIGHT + 0.4 + BoothBuilder.SLOT_SIZE.Y / 2, COUNTER_Z),
			color = color,
			material = Enum.Material.SmoothPlastic,
			parent = model,
		})
		slot:SetAttribute("SlotIndex", index)
		local prompt = WorldParts.prompt(slot, { name = "BuyPrompt", actionText = "Buy", objectText = "", maxDistance = 9 })
		prompt.Enabled = false
		prompt.KeyboardKeyCode = Enum.KeyCode.F

		local label = WorldParts.billboardLabel(slot, {
			name = "PriceBillboard",
			text = "",
			size = UDim2.fromScale(4.5, 1.6),
			offset = Vector3.new(0, BoothBuilder.DISPLAY_SIZE + 1.4, 0),
			maxDistance = 45,
			alwaysOnTop = true,
		})
		label.Parent.Enabled = false
	end
end

local function buildPrompts(model: Model, origin: CFrame)
	local anchor = WorldParts.part({
		name = "PromptAnchor",
		size = Vector3.new(0.4, 0.4, 0.4),
		cframe = origin * CFrame.new(0, 2.6, COUNTER_Z - 1.6),
		transparency = 1,
		canCollide = false,
		canQuery = false,
		parent = model,
	})
	WorldParts.prompt(anchor, { name = "ClaimPrompt", actionText = "Claim Booth", objectText = "Free booth", holdDuration = 0.4, maxDistance = 10 })
	local manage = WorldParts.prompt(anchor, { name = "ManagePrompt", actionText = "Manage", objectText = "My booth", maxDistance = 10 })
	manage.Enabled = false
end

function BoothBuilder.build(parent: Instance, origin: CFrame, boothId: number, color: Color3, slotCount: number): Model
	local model = WorldParts.model(`Booth{boothId}`)
	buildStructure(model, origin, color)
	buildAwning(model, origin, color)
	buildSign(model, origin, color)
	buildLanterns(model, origin)
	buildSlots(model, origin, slotCount, color)
	buildPrompts(model, origin)
	WorldParts.folder("Displays", model)
	model:SetAttribute("BoothId", boothId)
	model:SetAttribute("OwnerUserId", 0)
	model.PrimaryPart = model:FindFirstChild("Floor") :: BasePart
	-- Streams in and out as a whole, so the client always sees complete stalls.
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model.Parent = parent
	return model
end

return table.freeze(BoothBuilder)
