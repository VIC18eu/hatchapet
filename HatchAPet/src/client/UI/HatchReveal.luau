--[[
	Full-screen hatch reveal: spinning rays in the rarity colour, the pet turning
	in a viewport, then modifier chips popping in one by one.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Modifiers = require(Shared.Config.Modifiers)
local Rarities = require(Shared.Config.Rarities)
local NumberFormat = require(Shared.Util.NumberFormat)
local PetInfo = require(Shared.PetInfo)
local PetMath = require(Shared.PetMath)
local Remotes = require(Shared.Remotes)

local Components = require(script.Parent.Components)
local SoundController = require(script.Parent.Parent.Controllers.SoundController)
local Theme = require(script.Parent.Theme)

local RAY_COUNT = 10
-- Epic and above (or any modifier) get the big fanfare.
local RARE_FANFARE_MIN_ORDER = Rarities.getOrder("Epic")
local MODIFIER_POP_DELAY = 0.45

local HatchReveal = {}

local screenGui: ScreenGui
local queue = {}
local isShowing = false

local function buildRays(parent: GuiObject, color: Color3): Frame
	local rays = Components.create("Frame", {
		Name = "Rays",
		Size = UDim2.fromOffset(900, 900),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		Parent = parent,
	})
	for index = 1, RAY_COUNT do
		Components.create("Frame", {
			Size = UDim2.new(0, 46, 1, 0),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = Vector2.new(0.5, 0.5),
			Rotation = index / RAY_COUNT * 180,
			BackgroundColor3 = color,
			BackgroundTransparency = 0.55,
			BorderSizePixel = 0,
			Parent = rays,
		}, {
			Components.create("UIGradient", {
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.5, 0),
					NumberSequenceKeypoint.new(1, 1),
				}),
				Rotation = 90,
			}),
		})
	end
	return rays
end

local function addModifierChips(card: Frame, pet, newModifierIds: { string })
	local chipRow = Components.create("Frame", {
		Size = UDim2.new(1, -20, 0, 40),
		Position = UDim2.fromOffset(10, 330),
		BackgroundTransparency = 1,
		Parent = card,
	}, {
		Components.create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, Padding = UDim.new(0, 8) }),
	})
	local delay = 0.6
	for _, modifier in Modifiers.List do
		if pet.modifiers[modifier.id] then
			task.delay(delay, function()
				local chip = Components.create("Frame", {
					Size = UDim2.fromOffset(110, 38),
					BackgroundColor3 = modifier.color,
					Parent = chipRow,
				}, { Components.corner(12), Components.stroke(3) })
				if modifier.id == "Rainbow" then
					Components.create("UIGradient", { Color = Theme.RAINBOW_SEQUENCE, Parent = chip })
				end
				local chipText = if modifier.incomeMultiplier > 1 then `{modifier.displayName} x{modifier.incomeMultiplier}` else modifier.displayName
				Components.label({ Text = chipText, Size = UDim2.fromScale(0.9, 0.75), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Parent = chip })
				if table.find(newModifierIds, modifier.id) then
					-- Mutations from a fusion get a "NEW!" sticker.
					local sticker = Components.create("Frame", { Size = UDim2.fromOffset(46, 20), Position = UDim2.new(1, 6, 0, -10), AnchorPoint = Vector2.new(1, 0), BackgroundColor3 = Theme.RED, Rotation = 8, Parent = chip }, { Components.corner(6), Components.stroke(2) })
					Components.label({ Text = "NEW!", Size = UDim2.fromScale(0.9, 0.85), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Parent = sticker })
				end
				Components.popIn(chip)
			end)
			delay += MODIFIER_POP_DELAY
		end
	end
end

type RevealRequest = { pet: any, isInPen: boolean, isFusion: boolean, newModifierIds: { string } }

local function showReveal(request: RevealRequest)
	isShowing = true
	local pet, isInPen = request.pet, request.isInPen
	local rarity = PetInfo.getRarity(pet)
	local isSpecial = request.isFusion or rarity.order >= RARE_FANFARE_MIN_ORDER or next(pet.modifiers) ~= nil
	SoundController.play(if isSpecial then "HatchRare" else "Hatch")

	local overlay = Components.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.35,
		Parent = screenGui,
	})
	local rays = buildRays(overlay, if rarity.isRainbow then Theme.YELLOW else rarity.color)

	local card = Components.create("Frame", {
		Size = UDim2.fromOffset(440, 520),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.PANEL,
		Parent = overlay,
	}, { Components.corner(24), Components.stroke(5) })

	Components.label({ Text = if request.isFusion then "FUSION COMPLETE!" else "YOU HATCHED!", Size = UDim2.new(1, -20, 0, 46), Position = UDim2.fromOffset(10, 10), TextColor3 = Theme.YELLOW, Parent = card })
	local viewportHolder = Components.create("Frame", {
		Size = UDim2.fromOffset(220, 200),
		Position = UDim2.new(0.5, 0, 0, 58),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundColor3 = Theme.darken(rarity.color, 0.5),
		Parent = card,
	}, { Components.corner(20), Components.stroke(4) })
	local _, model = Components.petRecordViewport(viewportHolder, pet)

	Components.label({ Text = PetInfo.getFullName(pet), Size = UDim2.new(1, -20, 0, 36), Position = UDim2.fromOffset(10, 264), Parent = card })
	-- Category icon, plus the abilities a fusion came out with.
	local traitText = PetInfo.describeTraits(pet)
	local rarityText = if traitText ~= "" then `{rarity.displayName}  •  {traitText}` else `{PetInfo.getCategory(pet).icon} {rarity.displayName}`
	local rarityLabel = Components.label({ Text = rarityText, Size = UDim2.new(1, -20, 0, 28), Position = UDim2.fromOffset(10, 300), Parent = card })
	Components.applyRarityColor(rarityLabel, rarity)
	addModifierChips(card, pet, request.newModifierIds)

	local weightKg = NumberFormat.weightKg(PetMath.getPetWeightKg(pet))
	Components.label({
		Text = `💰 {NumberFormat.moneyPerSecond(PetMath.getPetIncome(pet))}   ⚖️ {weightKg}`,
		Size = UDim2.new(1, -20, 0, 30),
		Position = UDim2.fromOffset(10, 378),
		TextColor3 = Theme.TEXT_DARK,
		Parent = card,
	})
	Components.label({
		Text = if isInPen then "Placed in your pen!" else "Pen full - sent to your Pets inventory",
		Size = UDim2.new(1, -20, 0, 22),
		Position = UDim2.fromOffset(10, 410),
		TextColor3 = Theme.TEXT_DARK,
		Parent = card,
	})

	local spinConnection = RunService.RenderStepped:Connect(function(deltaTime)
		rays.Rotation += deltaTime * 25
		model:PivotTo(CFrame.Angles(0, os.clock() * 1.3, 0))
	end)

	local function close()
		spinConnection:Disconnect()
		overlay:Destroy()
		isShowing = false
		local nextReveal = table.remove(queue, 1)
		if nextReveal then
			showReveal(nextReveal)
		end
	end
	Components.button({
		text = "AWESOME!",
		color = Theme.GREEN,
		size = UDim2.fromOffset(260, 62),
		position = UDim2.new(0.5, 0, 1, -14),
		anchorPoint = Vector2.new(0.5, 1),
		parent = card,
		onClick = close,
	})

	Components.adaptiveScale(card)
	Components.popIn(card)
end

local function enqueue(request: RevealRequest)
	if isShowing then
		table.insert(queue, request)
	else
		showReveal(request)
	end
end

function HatchReveal.start()
	screenGui = Components.screenGui("HatchReveal", 20)
	Remotes.getEvent("PetHatched").OnClientEvent:Connect(function(pet, isInPen)
		enqueue({ pet = pet, isInPen = isInPen, isFusion = false, newModifierIds = {} })
	end)
	Remotes.getEvent("FusionCompleted").OnClientEvent:Connect(function(pet, isInPen, mutations)
		enqueue({ pet = pet, isInPen = isInPen, isFusion = true, newModifierIds = if type(mutations) == "table" then mutations else {} })
	end)
end

return HatchReveal
