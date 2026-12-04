--[[
	Builds the Potion Stall in the hub: a market stall with a striped awning, shelves of
	mutation potions, a bubbling cauldron and the alchemist NPC behind the counter.

	The client opens the potion shop from its prompt (PROMPT_NAME, see PotionPanel);
	purchases go through PotionService.

	Local space: origin = floor point under the counter's middle, -Z = the customer side
	(build it with CFrame.lookAt towards the hub centre), +Y up.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Modifiers = require(Shared.Config.Modifiers)
local Potions = require(Shared.Config.Potions)
local WorldParts = require(script.Parent.WorldParts)

local WOOD = Color3.fromRGB(150, 95, 55)
local WOOD_LIGHT = Color3.fromRGB(205, 145, 90)
local WOOD_DARK = Color3.fromRGB(110, 68, 40)
local PURPLE = Color3.fromRGB(150, 70, 230)
local AWNING_LIGHT = Color3.fromRGB(255, 245, 255)
local ROBE = Color3.fromRGB(110, 60, 200)
local ROBE_TRIM = Color3.fromRGB(255, 210, 60)
local SKIN = Color3.fromRGB(255, 205, 160)
local HAIR = Color3.fromRGB(255, 120, 200)
local NAVY = Color3.fromRGB(27, 27, 58)
local CAULDRON = Color3.fromRGB(45, 45, 60)
local BREW = Color3.fromRGB(120, 255, 90)

local FLOOR_HEIGHT = 0.4
local STALL_WIDTH = 14
local COUNTER_Z = -2
local COUNTER_TOP = FLOOR_HEIGHT + 3.4
local POST_FRONT_Z = -3.4
local POST_BACK_Z = 5
local SHELF_Z = 4.5
local AWNING_FRONT_Y = 10
local AWNING_BACK_Y = 11.2
local AWNING_STRIPES = 7
local AWNING_OVERLAP = 0.4
-- The stall sign floats this high above the awning, clear of the alchemist's name tag.
local SIGN_HEIGHT = 6.5

local PotionStallBuilder = {
	MODEL_NAME = "PotionStall",
	PROMPT_NAME = "PotionShopPrompt",
}

-- Shorthand for a part placed in the stall's local space.
local function piece(model: Model, origin: CFrame, name: string, size: Vector3, offset: CFrame, color: Color3, extra: { [string]: any }?): Part
	local options = {
		name = name,
		size = size,
		cframe = origin * offset,
		color = color,
		parent = model,
	}
	for key, value in extra or {} do
		options[key] = value
	end
	return WorldParts.part(options)
end

local function buildFrame(model: Model, origin: CFrame)
	piece(model, origin, "Floor", Vector3.new(STALL_WIDTH + 1, FLOOR_HEIGHT, 10.5), CFrame.new(0, FLOOR_HEIGHT / 2, 1.2), WOOD_DARK)
	piece(model, origin, "Counter", Vector3.new(STALL_WIDTH - 2, COUNTER_TOP - FLOOR_HEIGHT, 2.4), CFrame.new(0, FLOOR_HEIGHT + (COUNTER_TOP - FLOOR_HEIGHT) / 2, COUNTER_Z), WOOD)
	piece(model, origin, "CounterTop", Vector3.new(STALL_WIDTH - 1.2, 0.4, 3), CFrame.new(0, COUNTER_TOP + 0.2, COUNTER_Z), WOOD_LIGHT)
	local sign = piece(model, origin, "CounterSign", Vector3.new(8, 1.8, 0.2), CFrame.new(0, FLOOR_HEIGHT + 1.9, COUNTER_Z - 1.3), PURPLE)
	WorldParts.surfaceLabel(sign, Enum.NormalId.Front, `🧪 {Potions.STALL_TITLE}`)

	-- Posts and the back wall reach a bit into the awning so it rests on them.
	local frontHeight = AWNING_FRONT_Y + AWNING_OVERLAP - FLOOR_HEIGHT
	local backHeight = AWNING_BACK_Y + AWNING_OVERLAP - FLOOR_HEIGHT
	for _, x in { -STALL_WIDTH / 2, STALL_WIDTH / 2 } do
		piece(model, origin, "Post", Vector3.new(0.8, frontHeight, 0.8), CFrame.new(x, FLOOR_HEIGHT + frontHeight / 2, POST_FRONT_Z), WOOD_DARK)
		piece(model, origin, "Post", Vector3.new(0.8, backHeight, 0.8), CFrame.new(x, FLOOR_HEIGHT + backHeight / 2, POST_BACK_Z), WOOD_DARK)
	end
	piece(model, origin, "BackWall", Vector3.new(STALL_WIDTH, backHeight, 0.6), CFrame.new(0, FLOOR_HEIGHT + backHeight / 2, POST_BACK_Z + 0.7), PURPLE)
end

-- Striped awning sloping down to the front, with a scalloped edge.
local function buildAwning(model: Model, origin: CFrame)
	local depth = POST_BACK_Z - POST_FRONT_Z + 2
	local rise = AWNING_BACK_Y - AWNING_FRONT_Y
	local slope = math.atan2(rise, depth)
	local length = math.sqrt(depth * depth + rise * rise)
	local stripeWidth = (STALL_WIDTH + 1.4) / AWNING_STRIPES
	local centerZ = (POST_FRONT_Z - 1 + POST_BACK_Z + 1) / 2
	local centerY = (AWNING_FRONT_Y + AWNING_BACK_Y) / 2 + 0.3
	for index = 1, AWNING_STRIPES do
		local x = -(STALL_WIDTH + 1.4) / 2 + stripeWidth * (index - 0.5)
		local color = if index % 2 == 1 then PURPLE else AWNING_LIGHT
		piece(model, origin, "Awning", Vector3.new(stripeWidth, 0.4, length), CFrame.new(x, centerY, centerZ) * CFrame.Angles(-slope, 0, 0), color)
		piece(model, origin, "AwningScallop", Vector3.new(stripeWidth, 1, 0.3), CFrame.new(x, AWNING_FRONT_Y - 0.2, POST_FRONT_Z - 1), color)
	end
end

local function buildBottle(model: Model, origin: CFrame, position: Vector3, color: Color3, scale: number)
	piece(model, origin, "Bottle", Vector3.new(0.7, 1, 0.7) * scale, CFrame.new(position + Vector3.new(0, 0.5 * scale, 0)), color, {
		material = Enum.Material.Neon,
		canCollide = false,
	})
	piece(model, origin, "BottleNeck", Vector3.new(0.3, 0.4, 0.3) * scale, CFrame.new(position + Vector3.new(0, 1.2 * scale, 0)), Color3.fromRGB(220, 240, 255), {
		material = Enum.Material.Glass,
		canCollide = false,
	})
	piece(model, origin, "Cork", Vector3.new(0.35, 0.2, 0.35) * scale, CFrame.new(position + Vector3.new(0, 1.5 * scale, 0)), WOOD_LIGHT, { canCollide = false })
end

-- Two shelves on the back wall with one bottle per mutation, plus three on the counter.
local function buildShelves(model: Model, origin: CFrame)
	local shelfHeights = { FLOOR_HEIGHT + 4.4, FLOOR_HEIGHT + 6.8 }
	for _, height in shelfHeights do
		piece(model, origin, "Shelf", Vector3.new(STALL_WIDTH - 1, 0.3, 1.4), CFrame.new(0, height, SHELF_Z + 0.5), WOOD_LIGHT)
	end
	local count = #Modifiers.List
	local perShelf = math.ceil(count / #shelfHeights)
	for index, modifier in Modifiers.List do
		local shelfIndex = math.ceil(index / perShelf)
		local column = index - (shelfIndex - 1) * perShelf
		local x = (column - (perShelf + 1) / 2) * 2.4
		buildBottle(model, origin, Vector3.new(x, shelfHeights[shelfIndex] + 0.15, SHELF_Z + 0.5), modifier.color, 1)
	end
	for index, scale in { 0.8, 1.1, 1.4 } do
		local modifier = Modifiers.List[index]
		buildBottle(model, origin, Vector3.new(-4.5 + index * 1.6, COUNTER_TOP + 0.4, COUNTER_Z), modifier.color, scale)
	end
end

-- A bubbling cauldron beside the stall, on the customer side.
local function buildCauldron(model: Model, origin: CFrame)
	local position = CFrame.new(STALL_WIDTH / 2 + 3, 0, -2)
	WorldParts.disc({ name = "Cauldron", radius = 1.9, thickness = 2.4, cframe = origin * position * CFrame.new(0, 1.2, 0), color = CAULDRON, material = Enum.Material.Metal, parent = model })
	WorldParts.disc({ name = "CauldronRim", radius = 2.1, thickness = 0.4, cframe = origin * position * CFrame.new(0, 2.4, 0), color = CAULDRON, material = Enum.Material.Metal, parent = model })
	local brew = WorldParts.disc({ name = "Brew", radius = 1.7, thickness = 0.2, cframe = origin * position * CFrame.new(0, 2.55, 0), color = BREW, material = Enum.Material.Neon, canCollide = false, parent = model })
	for index, offset in { Vector3.new(-0.6, 0, 0.4), Vector3.new(0.5, 0, -0.3), Vector3.new(0.1, 0, 0.7) } do
		piece(model, origin, "Bubble", Vector3.one * (0.5 + index * 0.1), position * CFrame.new(offset + Vector3.new(0, 2.7, 0)), BREW, {
			shape = Enum.PartType.Ball,
			material = Enum.Material.Neon,
			canCollide = false,
		})
	end

	local bubbles = Instance.new("ParticleEmitter")
	bubbles.Name = "Bubbles"
	bubbles.Color = ColorSequence.new(BREW)
	bubbles.LightEmission = 0.6
	bubbles.Size = NumberSequence.new(0.4, 0)
	bubbles.Lifetime = NumberRange.new(1, 1.6)
	bubbles.Rate = 6
	bubbles.Speed = NumberRange.new(1.5, 2.5)
	bubbles.SpreadAngle = Vector2.new(15, 15)
	bubbles.EmissionDirection = Enum.NormalId.Right -- the disc's +X is world up
	bubbles.Parent = brew

	local light = Instance.new("PointLight")
	light.Color = BREW
	light.Range = 12
	light.Brightness = 1.5
	light.Parent = brew
end

-- The alchemist: a chunky blocky NPC behind the counter, facing the customers (-Z).
local function buildNpc(model: Model, origin: CFrame)
	local npc = WorldParts.model("Alchemist", model)
	local base = CFrame.new(0, FLOOR_HEIGHT, 1.4)
	local function npcPart(name: string, size: Vector3, offset: Vector3, color: Color3, extra: { [string]: any }?): Part
		local options = { canCollide = false }
		for key, value in extra or {} do
			options[key] = value
		end
		return piece(npc, origin, name, size, base * CFrame.new(offset), color, options)
	end

	npcPart("Robe", Vector3.new(2.8, 3.4, 1.6), Vector3.new(0, 1.7, 0), ROBE)
	npcPart("Torso", Vector3.new(2.4, 2, 1.4), Vector3.new(0, 4.4, 0), ROBE)
	npcPart("Belt", Vector3.new(2.5, 0.4, 1.5), Vector3.new(0, 3.5, 0), ROBE_TRIM)
	for _, side in { -1, 1 } do
		npcPart("Arm", Vector3.new(0.8, 2.2, 0.8), Vector3.new(side * 1.6, 4.3, -0.2), ROBE)
		npcPart("Hand", Vector3.new(0.7, 0.7, 0.7), Vector3.new(side * 1.6, 3.05, -0.2), SKIN)
	end
	local head = npcPart("Head", Vector3.new(2, 2, 2), Vector3.new(0, 6.4, 0), SKIN)
	npcPart("Hair", Vector3.new(2.2, 1.4, 1), Vector3.new(0, 6.6, 0.6), HAIR)
	for _, side in { -1, 1 } do
		npcPart("Eye", Vector3.new(0.35, 0.5, 0.1), Vector3.new(side * 0.45, 6.6, -1.02), NAVY)
		npcPart("Cheek", Vector3.new(0.4, 0.2, 0.1), Vector3.new(side * 0.75, 6.1, -1.02), Color3.fromRGB(255, 140, 160))
	end
	npcPart("Smile", Vector3.new(0.6, 0.15, 0.1), Vector3.new(0, 5.85, -1.02), NAVY)

	-- Witch hat: a brim and a stepped cone, each step resting on the one below.
	npcPart("HatBrim", Vector3.new(3.2, 0.3, 3.2), Vector3.new(0, 7.55, 0), ROBE)
	npcPart("HatBand", Vector3.new(2.1, 0.4, 2.1), Vector3.new(0, 7.9, 0), ROBE_TRIM)
	npcPart("HatCone", Vector3.new(1.9, 1, 1.9), Vector3.new(0, 8.6, 0), ROBE)
	npcPart("HatCone", Vector3.new(1.3, 0.9, 1.3), Vector3.new(0.15, 9.55, 0.1), ROBE)
	npcPart("HatTip", Vector3.new(0.7, 0.8, 0.7), Vector3.new(0.35, 10.4, 0.25), ROBE)
	npcPart("HatStar", Vector3.new(0.5, 0.5, 0.2), Vector3.new(0, 8.6, -0.98), ROBE_TRIM, { material = Enum.Material.Neon })

	WorldParts.billboardLabel(head, {
		name = "NameTag",
		text = Potions.NPC_NAME,
		size = UDim2.fromScale(8, 1.2),
		offset = Vector3.new(0, 5.4, 0),
		textColor = Color3.fromRGB(230, 200, 255),
		maxDistance = 60,
	})
end

local function buildSignAndPrompt(model: Model, origin: CFrame)
	local signAnchor = piece(model, origin, "SignAnchor", Vector3.new(0.4, 0.4, 0.4), CFrame.new(0, AWNING_BACK_Y + SIGN_HEIGHT, 0), PURPLE, {
		transparency = 1,
		canCollide = false,
		canQuery = false,
	})
	WorldParts.billboardLabel(signAnchor, {
		name = "Title",
		text = `🧪 {Potions.STALL_TITLE}`,
		size = UDim2.fromScale(14, 3),
		offset = Vector3.zero,
		textColor = Color3.fromRGB(200, 140, 255),
		maxDistance = 250,
	})
	WorldParts.billboardLabel(signAnchor, {
		name = "Subtitle",
		text = "Boost the mutations of your DNA!",
		size = UDim2.fromScale(16, 1.5),
		offset = Vector3.new(0, -2.4, 0),
		maxDistance = 120,
	})

	local promptAnchor = piece(model, origin, "PromptAnchor", Vector3.new(0.4, 0.4, 0.4), CFrame.new(0, 3, COUNTER_Z - 1.8), PURPLE, {
		transparency = 1,
		canCollide = false,
		canQuery = false,
	})
	WorldParts.prompt(promptAnchor, {
		name = PotionStallBuilder.PROMPT_NAME,
		actionText = "Shop",
		objectText = Potions.NPC_NAME,
		maxDistance = 12,
	})
end

function PotionStallBuilder.build(parent: Instance, origin: CFrame): Model
	local model = WorldParts.model(PotionStallBuilder.MODEL_NAME)
	buildFrame(model, origin)
	buildAwning(model, origin)
	buildShelves(model, origin)
	buildCauldron(model, origin)
	buildNpc(model, origin)
	buildSignAndPrompt(model, origin)
	model.PrimaryPart = model:FindFirstChild("Floor") :: BasePart
	model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
	model.Parent = parent
	return model
end

return table.freeze(PotionStallBuilder)
