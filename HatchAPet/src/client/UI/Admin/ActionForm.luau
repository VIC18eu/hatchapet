--[[
	ActionForm: the buttons and forms of the admin catalog actions.

	buildButtonSections draws one section of buttons per catalog category the admin may
	use. A button opens a form with one field per action parameter (toggle, picker,
	modifier chips or text box); actions with a `confirm` text need a second press, and
	actions without parameters or confirmation run straight away.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local AdminCatalog = require(Shared.Admin.AdminCatalog)
local AdminParse = require(Shared.Admin.AdminParse)
local NumberFormat = require(Shared.Util.NumberFormat)

local Components = require(script.Parent.Parent.Components)
local Theme = require(script.Parent.Parent.Theme)
local AdminSession = require(script.Parent.AdminSession)
local AdminText = require(script.Parent.AdminText)
local AdminWidgets = require(script.Parent.AdminWidgets)

local SMALL_TEXT_SIZE = AdminWidgets.SMALL_TEXT_SIZE
local DIALOG_WIDTH = 540
local ACTION_BUTTON_WIDTH = 150

local PLACEHOLDER_HINTS = {
	amount = "e.g. 250, 1.5M, 2B, 1e12",
	duration = "30s, 10m, 2h, 7d or perm",
	user = "username or UserId",
	text = "type here",
}

type FieldGetter = () -> any
type Presets = { [string]: any }

local ActionForm = {}

-- Placeholders -------------------------------------------------------------------------------

local function describeDefault(param): string
	local default = param.default
	if default == nil then
		return if param.isOptional then "optional" else "required"
	end
	if param.type == "duration" then
		return if default == 0 then "default: permanent" else `default: {NumberFormat.duration(default)}`
	elseif param.type == "amount" then
		return `default: {NumberFormat.abbreviate(default)}`
	end
	return `default: {tostring(default)}`
end

-- "e.g. 250, 1.5M, 2B, 1e12 (default: 1K)"
local function getPlaceholder(param): string
	local hint = PLACEHOLDER_HINTS[param.type] or ""
	if param.type == "number" then
		hint = if param.min and param.max then `{param.min} - {param.max}` else "a number"
	end
	return `{hint} ({describeDefault(param)})`
end

-- Option picker ------------------------------------------------------------------------------

local function createPickerBox(overlay: Frame, title: string): (Frame, Frame)
	local layer = Components.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.4,
		ZIndex = 10,
		Active = true,
		Parent = overlay,
	})
	local box = Components.create("Frame", {
		Size = UDim2.fromOffset(440, 460),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.PANEL,
		Parent = layer,
	}, { Components.corner(16), Components.stroke(4) })
	AdminWidgets.paragraph(box, title, {
		Position = UDim2.fromOffset(14, 12),
		Size = UDim2.new(1, -80, 0, 30),
		AutomaticSize = Enum.AutomaticSize.None,
		TextSize = 22,
	})
	Components.button({
		text = "X",
		color = Theme.RED,
		size = UDim2.fromOffset(40, 40),
		position = UDim2.new(1, -10, 0, 8),
		anchorPoint = Vector2.new(1, 0),
		parent = box,
		onClick = function()
			layer:Destroy()
		end,
	})
	return layer, box
end

local function matchesSearch(option: AdminParse.Option, search: string): boolean
	return search == "" or string.find(string.lower(option.label), search, 1, true) ~= nil
end

-- A searchable list of options over the form; picking one calls onPick(value) and closes it.
local function openPicker(overlay: Frame, title: string, options: { AdminParse.Option }, onPick: (string) -> ())
	local layer, box = createPickerBox(overlay, title)
	local searchBox = AdminWidgets.textBox(box, "Search...", UDim2.new(1, -28, 0, 38), UDim2.fromOffset(14, 54))
	local list = AdminWidgets.scrollList(box, UDim2.new(1, -28, 1, -110), UDim2.fromOffset(14, 100))

	local function renderOptions()
		AdminWidgets.clearList(list)
		local search = string.lower(searchBox.Text)
		for order, option in options do
			if matchesSearch(option, search) then
				local button = Components.button({
					text = option.label,
					color = option.color or Theme.CYAN,
					size = UDim2.new(1, -8, 0, 40),
					layoutOrder = order,
					parent = list,
					onClick = function()
						layer:Destroy()
						onPick(option.value)
					end,
				})
				button.Name = option.value
			end
		end
	end
	searchBox:GetPropertyChangedSignal("Text"):Connect(renderOptions)
	renderOptions()
end

-- Fields -------------------------------------------------------------------------------------

-- ON / OFF button (default ON).
local function buildToggleField(row: Frame, param, preset: any): FieldGetter
	local value = if preset ~= nil then preset elseif param.default ~= nil then param.default else true
	local toggle = Components.button({ text = "", color = Theme.GREEN, size = UDim2.fromOffset(160, 40), layoutOrder = 2, parent = row })
	local function render()
		Components.setButtonText(toggle, if value then "ON" else "OFF")
		Components.setButtonColor(toggle, if value then Theme.GREEN else Theme.GREY)
	end
	toggle.Activated:Connect(function()
		value = not value
		render()
	end)
	render()
	return function()
		return value
	end
end

local function getOptionLabel(options: { AdminParse.Option }, value: any): string
	local label = "Choose..."
	for _, option in options do
		if option.value == value then
			label = option.label
		end
	end
	return label
end

-- A button showing the chosen option; pressing it opens the picker.
local function buildChoiceField(row: Frame, overlay: Frame, param, preset: any): FieldGetter
	local options = AdminParse.getOptions(param.type)
	local value = if preset ~= nil then preset else param.default
	local picker = Components.button({ text = "", color = Theme.PURPLE, size = UDim2.new(1, 0, 0, 42), layoutOrder = 2, parent = row })
	local function render()
		Components.setButtonText(picker, `{getOptionLabel(options, value)}  ▾`)
	end
	picker.Activated:Connect(function()
		openPicker(overlay, param.label, options, function(picked)
			value = picked
			render()
		end)
	end)
	render()
	return function()
		return value
	end
end

-- One chip per modifier, coloured while chosen.
local function buildModifiersField(row: Frame, param, preset: any): FieldGetter
	local chosen: { [string]: boolean } = table.clone(preset or param.default or {})
	local chips = Components.create("Frame", {
		Size = UDim2.new(1, 0, 0, 42),
		BackgroundTransparency = 1,
		LayoutOrder = 2,
		Parent = row,
	}, {
		Components.create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	for chipOrder, option in AdminParse.getOptions("modifiers") do
		local chip = Components.button({ text = option.label, color = Theme.GREY, size = UDim2.fromOffset(110, 40), layoutOrder = chipOrder, parent = chips })
		local function render()
			Components.setButtonColor(chip, if chosen[option.value] then option.color or Theme.CYAN else Theme.GREY)
		end
		chip.Activated:Connect(function()
			chosen[option.value] = if chosen[option.value] then nil else true
			render()
		end)
		render()
	end
	return function()
		return chosen
	end
end

-- Free text (amounts, durations, users...); the server parses it. Empty means "use the default".
local function buildTextField(row: Frame, param, preset: any): FieldGetter
	local box = AdminWidgets.textBox(row, getPlaceholder(param), UDim2.new(1, 0, 0, 40))
	box.LayoutOrder = 2
	if preset ~= nil then
		box.Text = tostring(preset)
	end
	return function()
		return if box.Text == "" then nil else box.Text
	end
end

-- A labelled field for one parameter. Returns a function that reads its current value.
local function buildField(fieldsFrame: Frame, overlay: Frame, param, order: number, preset: any): FieldGetter
	local row = Components.create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = fieldsFrame,
	}, { Components.create("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }) })
	AdminWidgets.paragraph(row, param.label, { LayoutOrder = 1, TextSize = SMALL_TEXT_SIZE + 2 })

	if param.type == "boolean" then
		return buildToggleField(row, param, preset)
	elseif AdminParse.isListType(param.type) then
		return buildChoiceField(row, overlay, param, preset)
	elseif param.type == "modifiers" then
		return buildModifiersField(row, param, preset)
	end
	return buildTextField(row, param, preset)
end

-- Form window --------------------------------------------------------------------------------

-- Darkens the admin window and holds the dialog (removed when the window closes).
local function createOverlay(): Frame
	return Components.create("Frame", {
		Name = "ActionForm",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.35,
		ZIndex = 50,
		Active = true,
		Parent = AdminSession.window.frame,
	}, { Components.corner(20) })
end

local function createDialog(overlay: Frame, action): Frame
	return Components.create("Frame", {
		Size = UDim2.fromOffset(DIALOG_WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.PANEL,
		Parent = overlay,
	}, {
		Components.corner(18),
		Components.stroke(4, AdminSession.getToneColor(action)),
		Components.padding(16),
		Components.create("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
end

-- "Ban → Player" and the action's description.
local function addHeading(dialog: Frame, action, targetName: string?)
	local title = if targetName then `{action.label} → {AdminText.escape(targetName)}` else action.label
	AdminWidgets.paragraph(dialog, title, { TextSize = 26, LayoutOrder = 1 })
	AdminWidgets.paragraph(dialog, AdminText.escape(action.description), {
		TextSize = SMALL_TEXT_SIZE,
		LayoutOrder = 2,
		TextColor3 = Theme.darken(Theme.GREY, 0.3),
	})
end

local function buildFields(dialog: Frame, overlay: Frame, action, presets: Presets?): { [string]: FieldGetter }
	local fieldsFrame = Components.create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = 3,
		Parent = dialog,
	}, { Components.create("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }) })

	local getters: { [string]: FieldGetter } = {}
	for order, param in action.params do
		getters[param.key] = buildField(fieldsFrame, overlay, param, order, presets and presets[param.key])
	end
	return getters
end

local function createButtonsRow(dialog: Frame): Frame
	return Components.create("Frame", {
		Size = UDim2.new(1, 0, 0, 52),
		BackgroundTransparency = 1,
		LayoutOrder = 5,
		Parent = dialog,
	}, {
		Components.create("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Right,
			Padding = UDim.new(0, 10),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
end

local function readFields(getters: { [string]: FieldGetter }): { [string]: any }
	local rawArgs = {}
	for key, getter in getters do
		rawArgs[key] = getter()
	end
	return rawArgs
end

-- The RUN button: checks the fields, asks to confirm when the action wants it, then runs it.
-- The form closes on success and stays open (with RUN back) when the server refuses.
local function addRunButton(buttonsRow: Frame, overlay: Frame, errorLabel: TextLabel, action, targetUserId: number?, getters)
	local isConfirming = false
	local isBusy = false
	local runButton

	local function askToConfirm()
		isConfirming = true
		errorLabel.Text = `⚠️ {action.confirm} Press CONFIRM to continue.`
		Components.setButtonText(runButton, "CONFIRM")
		Components.setButtonColor(runButton, Theme.RED)
	end

	local function onRunPressed()
		if isBusy then
			return
		end
		local rawArgs = readFields(getters)
		local _, failure = AdminParse.parseArgs(action.params, rawArgs)
		if failure then
			errorLabel.Text = failure
			return
		end
		if action.confirm and not isConfirming then
			askToConfirm()
			return
		end
		isBusy = true
		Components.setButtonText(runButton, "...")
		if AdminSession.runAction(action, targetUserId, rawArgs) then
			overlay:Destroy()
		else
			isBusy = false
			Components.setButtonText(runButton, "RUN")
		end
	end

	runButton = Components.button({
		text = "RUN",
		color = AdminSession.getToneColor(action),
		size = UDim2.fromOffset(200, 50),
		layoutOrder = 2,
		parent = buttonsRow,
		onClick = onRunPressed,
	})
end

--[[
	Opens the form of `action`. `presets` pre-fills fields (e.g. the looked-up account).
	Actions without parameters or confirmation run immediately.
]]
function ActionForm.open(action, targetUserId: number?, targetName: string?, presets: Presets?)
	if #action.params == 0 and not action.confirm then
		AdminSession.runAction(action, targetUserId, {})
		return
	end

	local overlay = createOverlay()
	local dialog = createDialog(overlay, action)
	addHeading(dialog, action, targetName)
	local getters = buildFields(dialog, overlay, action, presets)
	local errorLabel = AdminWidgets.paragraph(dialog, "", { TextColor3 = Theme.RED, LayoutOrder = 4, TextSize = SMALL_TEXT_SIZE + 1 })

	local buttonsRow = createButtonsRow(dialog)
	Components.button({
		text = "Cancel",
		color = Theme.GREY,
		size = UDim2.fromOffset(150, 50),
		layoutOrder = 1,
		parent = buttonsRow,
		onClick = function()
			overlay:Destroy()
		end,
	})
	addRunButton(buttonsRow, overlay, errorLabel, action, targetUserId, getters)
	Components.popIn(dialog)
end

-- Action buttons -----------------------------------------------------------------------------

local function getUsableActions(scope: string, category: string): { any }
	local actions = {}
	for _, action in AdminCatalog.getActions(scope :: any, category) do
		if AdminSession.canUse(action) then
			table.insert(actions, action)
		end
	end
	return actions
end

--[[
	One titled grid of action buttons per category of `scope` ("player", "server",
	"offline"), skipping categories with nothing the admin may use. Layout orders start
	after `firstOrder`; returns the last one used.
]]
function ActionForm.buildButtonSections(parent: Instance, scope: string, firstOrder: number, targetUserId: number?, targetName: string?, presets: Presets?): number
	local order = firstOrder
	for _, category in AdminCatalog.CATEGORY_ORDER[scope] do
		local actions = getUsableActions(scope, category)
		if #actions > 0 then
			order += 1
			AdminWidgets.sectionTitle(parent, category, order)
			order += 1
			local grid = AdminWidgets.buttonGrid(parent, order)
			for actionOrder, action in actions do
				Components.button({
					text = action.label,
					color = AdminSession.getToneColor(action),
					size = UDim2.fromOffset(ACTION_BUTTON_WIDTH, 42),
					layoutOrder = actionOrder,
					parent = grid,
					onClick = function()
						ActionForm.open(action, targetUserId, targetName, presets)
					end,
				})
			end
		end
	end
	return order
end

return ActionForm
