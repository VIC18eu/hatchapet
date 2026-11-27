--[[
	SpinOdds: the always-visible odds row (one chip per rarity with its live chance).
	Chips flash with the helix while spinning and light up the rarities on offer.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local NumberFormat = require(Shared.Util.NumberFormat)
local PetMath = require(Shared.PetMath)
local Rarities = require(Shared.Config.Rarities)

local Components = require(script.Parent.Parent.Components)
local StateController = require(script.Parent.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Parent.Theme)

-- Ten rarities: two rows of five chips, one line of text each.
local CHIP_SIZE = Vector2.new(108, 28)
local COLUMNS = 5
local GAP = 6
local LIT_SCALE = 1.1

type OddsChip = { frame: Frame, label: TextLabel, stroke: UIStroke, scale: UIScale }

local SpinOdds = {}

local chips: { [string]: OddsChip } = {}

-- "12.5%", "0.25%", or "1/2.5K" for tiny chances (Mythic and up), which read better than "0.00%".
local function formatChance(chance: number): string
	local percent = chance * 100
	if percent >= 1 then
		return string.format("%.1f%%", percent)
	elseif percent >= 0.1 then
		return string.format("%.2f%%", percent)
	end
	return `1/{NumberFormat.abbreviate(math.floor(1 / chance + 0.5))}`
end

local function createRow(content: Frame, top: number): Frame
	local rowCount = math.ceil(#Rarities.List / COLUMNS)
	return Components.create("Frame", {
		Name = "Odds",
		Size = UDim2.new(1, 0, 0, rowCount * CHIP_SIZE.Y + (rowCount - 1) * GAP),
		Position = UDim2.fromOffset(0, top),
		BackgroundTransparency = 1,
		Parent = content,
	}, {
		Components.create("UIGridLayout", {
			CellSize = UDim2.fromOffset(CHIP_SIZE.X, CHIP_SIZE.Y),
			CellPadding = UDim2.fromOffset(GAP, GAP),
			FillDirectionMaxCells = COLUMNS,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
end

local function createChip(row: Frame, rarity: Rarities.Rarity): OddsChip
	local stroke = Components.stroke(2)
	local scale = Components.create("UIScale", {})
	local frame = Components.create("Frame", {
		Name = rarity.id,
		LayoutOrder = rarity.order,
		Parent = row,
	}, { Components.corner(8), stroke, scale })
	Components.applyRarityFill(frame, rarity)
	local label = Components.label({
		Text = rarity.displayName,
		Size = UDim2.fromScale(0.92, 0.8),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Parent = frame,
	})
	return { frame = frame, label = label, stroke = stroke, scale = scale }
end

function SpinOdds.build(content: Frame, top: number)
	local row = createRow(content, top)
	for _, rarity in Rarities.List do
		chips[rarity.id] = createChip(row, rarity)
	end
end

-- Chances follow the player's live luck (upgrades, passes, boosts, events).
function SpinOdds.update()
	local state = StateController.get()
	local chances = PetMath.getRarityChances(state and state.luckFactor or 1)
	for rarityId, chip in chips do
		chip.label.Text = `{Rarities.ById[rarityId].displayName} {formatChance(chances[rarityId])}`
	end
end

-- Lights up the chips of `rarityIds` and dims the rest; nil resets every chip.
function SpinOdds.highlight(rarityIds: { [string]: boolean }?)
	for rarityId, chip in chips do
		local isLit = rarityIds ~= nil and rarityIds[rarityId] == true
		local isDim = rarityIds ~= nil and not isLit
		chip.stroke.Color = if isLit then Theme.WHITE else Theme.OUTLINE
		chip.stroke.Thickness = if isLit then 4 else 2
		chip.frame.BackgroundTransparency = if isDim then 0.35 else 0
		chip.label.TextTransparency = if isDim then 0.2 else 0
		chip.scale.Scale = if isLit then LIT_SCALE else 1
	end
end

return SpinOdds
