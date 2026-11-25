--[[
	Compact pet card used by the trade window and the booth panels: the pet turning
	in a viewport, its name, rarity / fusion tier, modifiers and income. Optional
	ribbon tag ("PEN", "LISTED"...) and a dimmed state for pets that can't be picked.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Modifiers = require(Shared.Config.Modifiers)
local NumberFormat = require(Shared.Util.NumberFormat)
local PetInfo = require(Shared.PetInfo)
local PetMath = require(Shared.PetMath)

local Components = require(script.Parent.Components)
local PanelWidgets = require(script.Parent.PanelWidgets)
local Theme = require(script.Parent.Theme)

export type CardOptions = {
	layoutOrder: number?,
	tag: string?,
	tagColor: Color3?,
	onClick: (() -> ())?,
}

local PetCards = {
	CELL_SIZE = Vector2.new(104, 126),
}

local function modifierText(pet): string
	local parts = {}
	for _, modifier in Modifiers.List do
		if pet.modifiers[modifier.id] then
			table.insert(parts, `<font color="#{modifier.color:ToHex()}">{string.sub(modifier.displayName, 1, 1)}</font>`)
		end
	end
	return table.concat(parts, "")
end

function PetCards.create(parent: Instance, pet, options: CardOptions?): Frame
	local rarity = PetInfo.getRarity(pet)
	local card = PanelWidgets.card(parent, {
		color = if rarity.isRainbow then Theme.PURPLE else rarity.color,
		layoutOrder = if options then options.layoutOrder else nil,
	})
	local holder = Components.create("Frame", { Size = UDim2.new(1, -8, 0, 66), Position = UDim2.fromOffset(4, 4), BackgroundTransparency = 1, Parent = card })
	Components.petRecordViewport(holder, pet)
	Components.label({ Text = PetInfo.getDisplayName(pet), Size = UDim2.new(1, -6, 0, 18), Position = UDim2.fromOffset(3, 70), Parent = card })
	Components.label({ Text = `{PetInfo.getCategory(pet).icon} {rarity.displayName} {modifierText(pet)}`, Size = UDim2.new(1, -6, 0, 14), Position = UDim2.fromOffset(3, 89), Parent = card })
	Components.label({ Text = NumberFormat.moneyPerSecond(PetMath.getPetIncome(pet)), Size = UDim2.new(1, -6, 0, 16), Position = UDim2.fromOffset(3, 105), TextColor3 = Theme.MONEY, Parent = card })

	if options and options.tag then
		local tag = Components.create("Frame", { Name = "Tag", Size = UDim2.fromOffset(52, 18), Position = UDim2.fromOffset(4, 4), BackgroundColor3 = options.tagColor or Theme.GREEN, ZIndex = 3, Parent = card }, { Components.corner(6), Components.stroke(2) })
		Components.label({ Text = options.tag, Size = UDim2.fromScale(0.9, 0.85), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 4, Parent = tag })
	end

	local shade = Components.create("Frame", { Name = "Shade", Size = UDim2.fromScale(1, 1), BackgroundColor3 = Theme.OUTLINE, BackgroundTransparency = 0.45, Visible = false, ZIndex = 6, Parent = card }, { Components.corner(14) })
	Components.label({ Name = "ShadeText", Text = "", Size = UDim2.new(1, -8, 0, 26), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 7, Parent = shade })

	if options and options.onClick then
		local hitbox = Components.create("TextButton", { Name = "Hitbox", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Text = "", ZIndex = 8, Parent = card })
		hitbox.Activated:Connect(options.onClick)
	end
	return card
end

-- Dims a card with a short reason ("OFFERED", "LISTED"), or clears it with nil.
function PetCards.setShade(card: Frame, text: string?)
	local shade = card:FindFirstChild("Shade") :: Frame?
	if not shade then
		return
	end
	shade.Visible = text ~= nil
	local label = shade:FindFirstChild("ShadeText") :: TextLabel?
	if label then
		label.Text = text or ""
	end
end

return table.freeze(PetCards)
