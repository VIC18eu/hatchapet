--[[
	"DETAILS" odds window, required before buying any paid random item (Roblox paid
	random items policy). It opens on top of the shop and shows the player's real,
	current odds, computed with Shared.Odds (the same module the server rolls with):

	  showDnaOdds     - every rarity and every pet a crate can give (pets from the
	                    lowest to the highest income), plus the modifier and size
	                    odds rolled when it hatches
	  showLuckBoost   - odds now vs. with a luck game pass
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Events = require(Shared.Config.Events)
local NumberFormat = require(Shared.Util.NumberFormat)
local Odds = require(Shared.Odds)
local PetMath = require(Shared.PetMath)

local Components = require(script.Parent.Components)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Theme)

local ROW_HEIGHT = 30
local INCOME_COLOR = Theme.darken(Theme.MONEY, 0.35):ToHex()
local ROUNDING_NOTE = "Probabilities are rounded; the total of displayed probabilities may not equal 100%."

local OddsPanel = {}

local screenGui: ScreenGui? = nil
local list: ScrollingFrame
local titleLabel: TextLabel
local rowOrder = 0

local function getLuckFactor(): number
	local state = StateController.get()
	return if state and state.luckFactor then state.luckFactor else 1
end

local function getActiveEventId(): string?
	local eventId = workspace:GetAttribute("EventId")
	return if type(eventId) == "string" and eventId ~= "" then eventId else nil
end

-- "Electrified (STORM only)" for weather mutations, "Gold (x4 money)" otherwise.
local function describeModifier(modifier): string
	if modifier.eventId then
		local serverEvent = Events.ById[modifier.eventId]
		return `{modifier.displayName} ({if serverEvent then serverEvent.displayName else modifier.eventId} only)`
	end
	return `{modifier.displayName} (x{modifier.incomeMultiplier} money)`
end

local function getEventModifierMultiplier(): number
	local serverEvent = Events.ById[workspace:GetAttribute("EventId") or ""]
	return if serverEvent then serverEvent.modifierChanceMultiplier else 1
end

local function close()
	if screenGui then
		screenGui.Enabled = false
	end
end

local function build()
	local gui = Components.screenGui("OddsPanel", 15)
	gui.Enabled = false
	local overlay = Components.create("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.45,
		AutoButtonColor = false,
		Text = "",
		Parent = gui,
	})
	overlay.Activated:Connect(close)

	local panel = Components.create("Frame", {
		Size = UDim2.fromOffset(620, 500),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.PANEL,
		Parent = gui,
	}, { Components.corner(20), Components.stroke(4) })
	Components.adaptiveScale(panel)

	titleLabel = Components.label({ Text = "", Size = UDim2.new(1, -90, 0, 44), Position = UDim2.fromOffset(18, 12), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Theme.TEXT_DARK, Parent = panel })
	Components.button({
		text = "X",
		color = Theme.RED,
		size = UDim2.fromOffset(46, 46),
		position = UDim2.new(1, -12, 0, 10),
		anchorPoint = Vector2.new(1, 0),
		parent = panel,
		onClick = close,
	})
	list = Components.create("ScrollingFrame", {
		Size = UDim2.new(1, -28, 1, -78),
		Position = UDim2.fromOffset(14, 66),
		BackgroundColor3 = Theme.PANEL_INNER,
		BorderSizePixel = 0,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.OUTLINE,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = panel,
	}, {
		Components.corner(12),
		Components.padding(10),
		Components.create("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	screenGui = gui
end

local function clearRows()
	rowOrder = 0
	Components.clearChildren(list, { "UICorner", "UIPadding", "UIListLayout" })
end

local function addRow(leftText: string, rightText: string, options: { color: Color3?, isHeader: boolean?, indent: number? }?)
	rowOrder += 1
	local isHeader = options and options.isHeader
	local indent = if options and options.indent then options.indent else 0
	local row = Components.create("Frame", {
		Size = UDim2.new(1, -8, 0, if isHeader then ROW_HEIGHT + 6 else ROW_HEIGHT),
		BackgroundColor3 = if options and options.color then options.color else Theme.WHITE,
		BackgroundTransparency = if isHeader then 0 else 0.35,
		LayoutOrder = rowOrder,
		Parent = list,
	}, { Components.corner(8) })
	local textColor = if isHeader then Theme.WHITE else Theme.TEXT_DARK
	Components.label({ Text = leftText, Size = UDim2.new(0.68, -indent, 0.75, 0), Position = UDim2.new(0, 10 + indent, 0.5, 0), AnchorPoint = Vector2.new(0, 0.5), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = textColor, Parent = row })
	Components.label({ Text = rightText, Size = UDim2.new(0.3, 0, 0.75, 0), Position = UDim2.new(1, -10, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), TextXAlignment = Enum.TextXAlignment.Right, TextColor3 = textColor, Parent = row })
end

local function addNote(text: string)
	rowOrder += 1
	Components.label({ Text = text, Size = UDim2.new(1, -8, 0, 22), TextColor3 = Theme.TEXT_DARK, LayoutOrder = rowOrder, TextWrapped = true, Parent = list })
end

local function addHatchRolls(modifierMultiplier: number)
	addRow("EVERY HATCH ALSO ROLLS", "", { isHeader = true, color = Theme.CYAN })
	addNote("Modifiers (each rolled separately, a pet can get several):")
	for _, entry in Odds.getModifierOdds(modifierMultiplier, getActiveEventId()) do
		addRow(describeModifier(entry.modifier), Odds.formatPercent(entry.chance), { indent = 10 })
	end
	addNote("Size:")
	for _, entry in Odds.getWeightOdds() do
		addRow(`{entry.label} (x{entry.min} - x{entry.max})`, Odds.formatPercent(entry.chance), { indent = 10 })
	end
end

local function open(title: string)
	if not screenGui then
		build()
	end
	titleLabel.Text = title
	clearRows()
	;(screenGui :: ScreenGui).Enabled = true
end

-- Every rarity and pet a DNA of at least `minimumRarityOrder` can be, with the player's current luck.
function OddsPanel.showDnaOdds(title: string, minimumRarityOrder: number)
	open(`📊 {title} - ODDS`)
	local luckFactor = getLuckFactor()
	addNote(`Your current luck: x{string.format("%.2f", luckFactor)}`)
	for _, entry in Odds.getDnaOdds(minimumRarityOrder, luckFactor) do
		local rarity = entry.rarity
		addRow(rarity.displayName, Odds.formatPercent(entry.chance), { isHeader = true, color = if rarity.isRainbow then Theme.PURPLE else rarity.color })
		addNote(`Odds for each pet below: {Odds.formatPercent(entry.speciesChance)}`)
		for _, species in entry.species do
			addRow(`{species.displayName}  <font color="#{INCOME_COLOR}">{NumberFormat.moneyPerSecond(species.baseIncome)}</font>`, Odds.formatPercent(entry.speciesChance), { indent = 10 })
		end
	end
	addHatchRolls(luckFactor * getEventModifierMultiplier())
	addNote(ROUNDING_NOTE)
end

-- Odds now vs. with a luck pass (`luckBonus` is added to the luck factor).
function OddsPanel.showLuckBoost(passName: string, luckBonus: number)
	open(`📊 {passName} - NEW ODDS`)
	local luckFactor = getLuckFactor()
	local boostedLuck = luckFactor + luckBonus
	local eventMultiplier = getEventModifierMultiplier()
	addNote(`Luck x{string.format("%.2f", luckFactor)} -> x{string.format("%.2f", boostedLuck)}. Spin odds by rarity:`)
	addRow("RARITY", "NOW -> WITH PASS", { isHeader = true, color = Theme.GREEN })
	local nowChances = PetMath.getRarityChances(luckFactor)
	local boostedChances = PetMath.getRarityChances(boostedLuck)
	for _, entry in Odds.getDnaOdds(1, boostedLuck) do
		local rarityId = entry.rarity.id
		addRow(entry.rarity.displayName, `{Odds.formatPercent(nowChances[rarityId])} -> {Odds.formatPercent(boostedChances[rarityId])}`, { indent = 4 })
	end
	addRow("HATCH MODIFIERS", "NOW -> WITH PASS", { isHeader = true, color = Theme.CYAN })
	local nowModifiers = Odds.getModifierOdds(luckFactor * eventMultiplier, getActiveEventId())
	for index, entry in Odds.getModifierOdds(boostedLuck * eventMultiplier, getActiveEventId()) do
		addRow(entry.modifier.displayName, `{Odds.formatPercent(nowModifiers[index].chance)} -> {Odds.formatPercent(entry.chance)}`, { indent = 4 })
	end
	addNote(ROUNDING_NOTE)
end

return OddsPanel
