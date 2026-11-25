--[[
	Admin panel (only for players with an "AdminRole"; the server re-checks every
	request). Buttons and forms are generated from Shared.Admin.AdminCatalog, so a new
	catalog action shows up here automatically, in the right tab and section.

	Tabs:
	  Players  - everyone in the server, details of the selected one, player actions
	  Server   - server info, announcements, events / boosts, everyone, shutdown
	  Bans     - active bans and mutes, ban any account
	  Logs     - audit log of every admin action (all servers)
	  Accounts - look up any account's saved data, edit it offline
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local AdminCatalog = require(Shared.Admin.AdminCatalog)
local AdminConfig = require(Shared.Config.Admin)
local AdminParse = require(Shared.Admin.AdminParse)
local NumberFormat = require(Shared.Util.NumberFormat)
local Events = require(Shared.Config.Events)
local Rarities = require(Shared.Config.Rarities)
local Remotes = require(Shared.Remotes)

local AdminController = require(script.Parent.Parent.Controllers.AdminController)
local Components = require(script.Parent.Components)
local Layout = require(script.Parent.Layout)
local Notifications = require(script.Parent.Notifications)
local PanelWidgets = require(script.Parent.PanelWidgets)
local Theme = require(script.Parent.Theme)
local UIManager = require(script.Parent.UIManager)

local PANEL_NAME = "Admin"
local WINDOW_SIZE = Vector2.new(980, 620)
local TAB_BAR_HEIGHT = 54
local PLAYER_LIST_WIDTH = 250
local AUTO_REFRESH_SECONDS = 3
local TEXT_SIZE = 18
local SMALL_TEXT_SIZE = 15
local DARK = Theme.TEXT_DARK
local DIALOG_WIDTH = 540

local TONE_COLORS = {
	danger = Theme.RED,
	good = Theme.GREEN,
	neutral = Theme.CYAN,
}

local TABS = {
	{ key = "Players", text = "👥 Players", color = Theme.CYAN },
	{ key = "Server", text = "🖥️ Server", color = Theme.PURPLE },
	{ key = "Bans", text = "🔨 Bans", color = Theme.RED },
	{ key = "Logs", text = "📜 Logs", color = Theme.ORANGE },
	{ key = "Accounts", text = "🔎 Accounts", color = Theme.GREEN },
}

local localPlayer = Players.LocalPlayer

local AdminPanel = {}

local window
local pages: { [string]: Frame } = {}
local currentTab = "Players"
local overview: { [string]: any }? = nil
local selectedUserId: number? = nil
local hudButton: TextButton
local stopSpectateButton: TextButton

-- Players tab widgets
local playerSearchBox: TextBox
local playerList: ScrollingFrame
local playerDetail: ScrollingFrame
local detailHeaderLabel: TextLabel?
local detailStatsLabel: TextLabel?
local detailPetsLabel: TextLabel?
local spectateButton: TextButton?

-- Server / Bans / Logs / Accounts widgets
local serverInfoLabel: TextLabel
local bansList: ScrollingFrame
local logsList: ScrollingFrame
local logsFilterBox: TextBox
local accountBox: TextBox
local accountResult: ScrollingFrame
local lookedUpUserId: number? = nil

-- Small builders -------------------------------------------------------------

local function getMyLevel(): number
	return AdminConfig.getLevel(localPlayer:GetAttribute("AdminRole"))
end

local function canUse(action): boolean
	return getMyLevel() >= AdminConfig.getLevel(action.minRole)
end

local function escapeRichText(text: string): string
	return (string.gsub(string.gsub(string.gsub(text, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"))
end

local function colorText(text: string, color: Color3): string
	return `<font color="#{color:ToHex()}">{text}</font>`
end

local function paragraph(parent: Instance, text: string, options: { [string]: any }?): TextLabel
	local label = Components.create("TextLabel", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		Font = Theme.FONT,
		TextSize = TEXT_SIZE,
		TextColor3 = DARK,
		TextWrapped = true,
		RichText = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Text = text,
	})
	for key, value in options or {} do
		(label :: any)[key] = value
	end
	label.Parent = parent
	return label
end

local function textBox(parent: Instance, placeholder: string, size: UDim2, position: UDim2?): TextBox
	return Components.create("TextBox", {
		Size = size,
		Position = position or UDim2.new(),
		BackgroundColor3 = Theme.WHITE,
		Font = Theme.FONT,
		TextSize = TEXT_SIZE,
		TextColor3 = DARK,
		PlaceholderText = placeholder,
		PlaceholderColor3 = Theme.GREY,
		Text = "",
		ClearTextOnFocus = false,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = parent,
	}, { Components.corner(10), Components.stroke(2), Components.create("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10) }) })
end

local function card(parent: Instance, order: number, color: Color3?): Frame
	return Components.create("Frame", {
		Size = UDim2.new(1, -6, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = color or Theme.WHITE,
		LayoutOrder = order,
		Parent = parent,
	}, {
		Components.corner(12),
		Components.stroke(2),
		Components.padding(10),
		Components.create("UIListLayout", { Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
end

local function sectionTitle(parent: Instance, text: string, order: number)
	paragraph(parent, text, { TextSize = 22, LayoutOrder = order, TextColor3 = DARK })
end

local function buttonGrid(parent: Instance, order: number, cellWidth: number?): Frame
	return Components.create("Frame", {
		Size = UDim2.new(1, -6, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = parent,
	}, {
		Components.create("UIGridLayout", {
			CellSize = UDim2.fromOffset(cellWidth or 150, 42),
			CellPadding = UDim2.fromOffset(8, 8),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
end

local function scrollPage(parent: Instance, size: UDim2, position: UDim2?): ScrollingFrame
	return Components.create("ScrollingFrame", {
		Size = size,
		Position = position or UDim2.new(),
		BackgroundColor3 = Theme.PANEL_INNER,
		BorderSizePixel = 0,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.OUTLINE,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = parent,
	}, {
		Components.corner(14),
		Components.padding(10),
		Components.create("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
end

local function formatAgo(seconds: number): string
	if seconds < 60 then
		return "just now"
	end
	return `{NumberFormat.duration(seconds)} ago`
end

local function formatExpiry(expiresAt: number, now: number): string
	return if expiresAt == 0 then "permanent" else `{NumberFormat.duration(math.max(0, expiresAt - now))} left`
end

local function roleChip(role: string?): string
	if not role then
		return ""
	end
	return colorText(`[{role}]`, (AdminConfig.ROLE_COLORS :: any)[role] or Theme.GREY)
end

-- Server calls ---------------------------------------------------------------

local function request(requestType: string, name: string, payload: { [string]: any }?): (boolean, any)
	local isOk, success, result = pcall(function()
		return Remotes.getFunction("AdminRequest"):InvokeServer(requestType, name, payload or {})
	end)
	if not isOk then
		return false, "Request failed"
	end
	return success == true, result
end

local refreshCurrentTab: () -> ()

local function runAction(action, targetUserId: number?, args: { [string]: any }): boolean
	local isSuccess, message = request("run", action.id, { targetUserId = targetUserId, args = args })
	Notifications.toast(tostring(message), if isSuccess then "success" else "error")
	task.delay(0.3, refreshCurrentTab)
	return isSuccess
end

-- Action form (modal) --------------------------------------------------------

type FieldGetter = () -> any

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

local function placeholderFor(param): string
	local hint = ({
		amount = "e.g. 250, 1.5M, 2B, 1e12",
		number = if param.min and param.max then `{param.min} - {param.max}` else "a number",
		duration = "30s, 10m, 2h, 7d or perm",
		user = "username or UserId",
		text = "type here",
	} :: any)[param.type] or ""
	return `{hint} ({describeDefault(param)})`
end

-- Scrollable option list over the dialog; calls onPick(value) and closes.
local function openPicker(overlay: Frame, title: string, options: { AdminParse.Option }, onPick: (string) -> ())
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
	paragraph(box, title, { Position = UDim2.fromOffset(14, 12), Size = UDim2.new(1, -80, 0, 30), AutomaticSize = Enum.AutomaticSize.None, TextSize = 22 })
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
	local filter = textBox(box, "Search...", UDim2.new(1, -28, 0, 38), UDim2.fromOffset(14, 54))
	local list = scrollPage(box, UDim2.new(1, -28, 1, -110), UDim2.fromOffset(14, 100))

	local function render()
		Components.clearChildren(list, { "UICorner", "UIPadding", "UIListLayout" })
		local needle = string.lower(filter.Text)
		for order, option in options do
			if needle == "" or string.find(string.lower(option.label), needle, 1, true) then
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
	filter:GetPropertyChangedSignal("Text"):Connect(render)
	render()
end

local function buildField(fieldsFrame: Frame, overlay: Frame, param, order: number, preset: any): FieldGetter
	local row = Components.create("Frame", {
		Size = UDim2.new(1, 0, 0, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundTransparency = 1,
		LayoutOrder = order,
		Parent = fieldsFrame,
	}, { Components.create("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }) })
	paragraph(row, param.label, { LayoutOrder = 1, TextSize = SMALL_TEXT_SIZE + 2 })

	local paramType = param.type
	if paramType == "boolean" then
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

	if AdminParse.isListType(paramType) then
		local options = AdminParse.getOptions(paramType)
		local value = if preset ~= nil then preset else param.default
		local picker = Components.button({ text = "", color = Theme.PURPLE, size = UDim2.new(1, 0, 0, 42), layoutOrder = 2, parent = row })
		local function render()
			local label = "Choose..."
			for _, option in options do
				if option.value == value then
					label = option.label
				end
			end
			Components.setButtonText(picker, `{label}  ▾`)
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

	if paramType == "modifiers" then
		local chosen: { [string]: boolean } = table.clone(preset or param.default or {})
		local chips = Components.create("Frame", {
			Size = UDim2.new(1, 0, 0, 42),
			BackgroundTransparency = 1,
			LayoutOrder = 2,
			Parent = row,
		}, { Components.create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }) })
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

	local box = textBox(row, placeholderFor(param), UDim2.new(1, 0, 0, 40))
	box.LayoutOrder = 2
	if preset ~= nil then
		box.Text = tostring(preset)
	end
	return function()
		return if box.Text == "" then nil else box.Text
	end
end

--[[
	Opens a form for `action`. `presets` pre-fills fields (e.g. the looked-up user).
	Actions with no parameters and no confirmation run immediately.
]]
local function openActionForm(action, targetUserId: number?, targetName: string?, presets: { [string]: any }?)
	if #action.params == 0 and not action.confirm then
		runAction(action, targetUserId, {})
		return
	end

	local overlay = Components.create("Frame", {
		Name = "ActionForm",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.35,
		ZIndex = 50,
		Active = true,
		Parent = window.frame,
	}, { Components.corner(20) })
	local dialog = Components.create("Frame", {
		Size = UDim2.fromOffset(DIALOG_WIDTH, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.PANEL,
		Parent = overlay,
	}, {
		Components.corner(18),
		Components.stroke(4, TONE_COLORS[action.tone or "neutral"]),
		Components.padding(16),
		Components.create("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }),
	})

	local titleText = if targetName then `{action.label} → {escapeRichText(targetName)}` else action.label
	paragraph(dialog, titleText, { TextSize = 26, LayoutOrder = 1 })
	paragraph(dialog, escapeRichText(action.description), { TextSize = SMALL_TEXT_SIZE, LayoutOrder = 2, TextColor3 = Theme.darken(Theme.GREY, 0.3) })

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

	local errorLabel = paragraph(dialog, "", { TextColor3 = Theme.RED, LayoutOrder = 4, TextSize = SMALL_TEXT_SIZE + 1 })
	local buttonsRow = Components.create("Frame", {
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

	local isConfirming = false
	local isBusy = false
	local runButton
	runButton = Components.button({
		text = "RUN",
		color = TONE_COLORS[action.tone or "neutral"],
		size = UDim2.fromOffset(200, 50),
		layoutOrder = 2,
		parent = buttonsRow,
		onClick = function()
			if isBusy then
				return
			end
			local rawArgs = {}
			for key, getter in getters do
				rawArgs[key] = getter()
			end
			local _, failure = AdminParse.parseArgs(action.params, rawArgs)
			if failure then
				errorLabel.Text = failure
				return
			end
			if action.confirm and not isConfirming then
				isConfirming = true
				errorLabel.Text = `⚠️ {action.confirm} Press CONFIRM to continue.`
				Components.setButtonText(runButton, "CONFIRM")
				Components.setButtonColor(runButton, Theme.RED)
				return
			end
			isBusy = true
			Components.setButtonText(runButton, "...")
			local isSuccess = runAction(action, targetUserId, rawArgs)
			if isSuccess then
				overlay:Destroy()
			else
				isBusy = false
				Components.setButtonText(runButton, "RUN")
			end
		end,
	})
	Components.popIn(dialog)
end

-- Builds one section of action buttons per category of `scope`.
local function buildActionSections(parent: Instance, scope: string, firstOrder: number, targetUserId: number?, targetName: string?, presets: { [string]: any }?): number
	local order = firstOrder
	for _, category in AdminCatalog.CATEGORY_ORDER[scope] do
		local actions = {}
		for _, action in AdminCatalog.getActions(scope :: any, category) do
			if canUse(action) then
				table.insert(actions, action)
			end
		end
		if #actions > 0 then
			order += 1
			sectionTitle(parent, category, order)
			order += 1
			local grid = buttonGrid(parent, order)
			for actionOrder, action in actions do
				Components.button({
					text = action.label,
					color = TONE_COLORS[action.tone or "neutral"],
					size = UDim2.fromOffset(150, 42),
					layoutOrder = actionOrder,
					parent = grid,
					onClick = function()
						openActionForm(action, targetUserId, targetName, presets)
					end,
				})
			end
		end
	end
	return order
end

-- Players tab ----------------------------------------------------------------

local function describePlayerHeader(detail): string
	local lines = {
		`{escapeRichText(detail.displayName)} {colorText("@" .. detail.name, Theme.GREY)} {roleChip(detail.role)}`,
		`UserId {detail.userId}  •  Account {detail.accountAge} days old  •  In server {NumberFormat.duration(detail.sessionSeconds)}`,
	}
	local flags = {}
	if detail.isMuted then
		table.insert(flags, colorText("MUTED", Theme.RED))
	end
	if detail.isFrozen then
		table.insert(flags, colorText("FROZEN", Theme.CYAN))
	end
	if detail.isFlying then
		table.insert(flags, colorText("FLYING", Theme.PURPLE))
	end
	if detail.isNoclip then
		table.insert(flags, colorText("NOCLIP", Theme.ORANGE))
	end
	table.insert(flags, `❤ {detail.health}`)
	table.insert(flags, `🏃 {detail.walkSpeed}`)
	table.insert(lines, table.concat(flags, "  •  "))
	return table.concat(lines, "\n")
end

local function describePlayerStats(detail): string
	local summary = detail.summary
	local stats = summary.stats or {}
	return table.concat({
		`💰 Money: <b>{NumberFormat.money(summary.money)}</b>   ⚡ Income: <b>{NumberFormat.moneyPerSecond(detail.income)}</b>   📈 Earned: {NumberFormat.money(summary.totalEarned)}   💎 {summary.crystals or 0}   🧪 Slots: {summary.fusionSlots or 1}`,
		`🐾 Pets: {summary.petCount} ({summary.inPenCount}/{summary.penCapacity} in pen)   🧬 DNA: {summary.dnaCount}   🥚 Incubators: {summary.incubatorsOwned} ({summary.incubating} busy)`,
		`🍀 Luck level {summary.luckLevel} (x{string.format("%.2f", detail.luckFactor)})   📖 Discovered: {summary.discoveredCount}   🔥 Daily streak: {summary.dailyStreak}`,
		`🎰 Spins {stats.Spins or 0}  •  Hatches {stats.Hatches or 0}  •  Rare+ {stats.RareHatches or 0}  •  DNA bought {stats.DnaBought or 0}`,
		`🎟️ Passes: {if #detail.passes > 0 then table.concat(detail.passes, ", ") else "none"}   📘 Tutorial: {if summary.tutorialCompleted then "done" else "not done"}`,
	}, "\n")
end

local function describeTopPets(summary): string
	if #summary.topPets == 0 then
		return "No pets yet."
	end
	local lines = { "<b>Best pets</b>" }
	for _, pet in summary.topPets do
		local rarity = Rarities.ById[pet.rarityId]
			or { displayName = pet.rarityName or pet.rarityId, color = Color3.fromHex(pet.rarityColor or "FFFFFF") }
		local prefix = table.concat({ pet.weightLabel or "", pet.modifiers }, " ")
		table.insert(lines, `• {colorText(rarity.displayName, rarity.color)} {escapeRichText(prefix)} {pet.name}  {NumberFormat.moneyPerSecond(pet.income)}{if pet.isInPen then "" else " (stored)"}`)
	end
	return table.concat(lines, "\n")
end

local function updateSpectateButton()
	if not spectateButton then
		return
	end
	local spectating = AdminController.getSpectating()
	local isThisOne = spectating ~= nil and spectating.UserId == selectedUserId
	Components.setButtonText(spectateButton, if isThisOne then "Stop spectating" else "👁 Spectate")
end

local function renderPlayerDetail(detail)
	Components.clearChildren(playerDetail, { "UICorner", "UIPadding", "UIListLayout" })
	detailHeaderLabel, detailStatsLabel, detailPetsLabel, spectateButton = nil, nil, nil, nil
	if not detail then
		paragraph(playerDetail, "Select a player on the left.", { LayoutOrder = 1 })
		return
	end

	local header = card(playerDetail, 1)
	local headerRow = Components.create("Frame", { Size = UDim2.new(1, 0, 0, 84), BackgroundTransparency = 1, LayoutOrder = 1, Parent = header })
	local thumbnail = Components.create("ImageLabel", {
		Size = UDim2.fromOffset(80, 80),
		BackgroundColor3 = Theme.PANEL_INNER,
		Parent = headerRow,
	}, { Components.corner(12) })
	task.spawn(function()
		local isOk, image = pcall(Players.GetUserThumbnailAsync, Players, detail.userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
		if isOk and thumbnail.Parent then
			thumbnail.Image = image
		end
	end)
	detailHeaderLabel = paragraph(headerRow, describePlayerHeader(detail), {
		Size = UDim2.new(1, -92, 1, 0),
		Position = UDim2.fromOffset(92, 0),
		AutomaticSize = Enum.AutomaticSize.None,
		TextSize = SMALL_TEXT_SIZE + 1,
	})

	local quickRow = buttonGrid(header, 2, 170)
	spectateButton = Components.button({
		text = "👁 Spectate",
		color = Theme.PURPLE,
		size = UDim2.fromOffset(170, 42),
		layoutOrder = 1,
		parent = quickRow,
		onClick = function()
			local spectating = AdminController.getSpectating()
			if spectating and spectating.UserId == detail.userId then
				AdminController.spectate(nil)
			else
				AdminController.spectate(Players:GetPlayerByUserId(detail.userId))
			end
		end,
	})
	updateSpectateButton()
	Components.button({
		text = "🔄 Refresh",
		color = Theme.CYAN,
		size = UDim2.fromOffset(170, 42),
		layoutOrder = 2,
		parent = quickRow,
		onClick = function()
			refreshCurrentTab()
		end,
	})

	local statsCard = card(playerDetail, 2)
	detailStatsLabel = paragraph(statsCard, describePlayerStats(detail), { TextSize = SMALL_TEXT_SIZE + 1, LayoutOrder = 1 })
	detailPetsLabel = paragraph(statsCard, describeTopPets(detail.summary), { TextSize = SMALL_TEXT_SIZE, LayoutOrder = 2 })

	if not detail.canTarget then
		paragraph(playerDetail, colorText("This player's role is equal to or above yours, so you can only view them.", Theme.RED), { LayoutOrder = 3 })
		return
	end
	buildActionSections(playerDetail, "player", 3, detail.userId, detail.name)
end

local function refreshPlayerDetail(shouldRebuild: boolean)
	if not selectedUserId then
		renderPlayerDetail(nil)
		return
	end
	local isOk, detail = request("query", "player", { userId = selectedUserId })
	if not isOk or not detail then
		selectedUserId = nil
		renderPlayerDetail(nil)
		return
	end
	if shouldRebuild or not detailStatsLabel then
		renderPlayerDetail(detail)
	else
		(detailHeaderLabel :: TextLabel).Text = describePlayerHeader(detail);
		(detailStatsLabel :: TextLabel).Text = describePlayerStats(detail);
		(detailPetsLabel :: TextLabel).Text = describeTopPets(detail.summary)
		updateSpectateButton()
	end
end

local function renderPlayerList()
	Components.clearChildren(playerList, { "UICorner", "UIPadding", "UIListLayout" })
	if not overview then
		return
	end
	local needle = string.lower(playerSearchBox.Text)
	for order, entry in overview.players do
		local matches = needle == ""
			or string.find(string.lower(entry.name), needle, 1, true)
			or string.find(string.lower(entry.displayName), needle, 1, true)
		if matches then
			local isSelected = entry.userId == selectedUserId
			local row = Components.create("TextButton", {
				Size = UDim2.new(1, -4, 0, 56),
				BackgroundColor3 = if isSelected then Theme.YELLOW else Theme.WHITE,
				AutoButtonColor = true,
				Text = "",
				LayoutOrder = order,
				Parent = playerList,
			}, { Components.corner(10), Components.stroke(2), Components.create("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }) })
			paragraph(row, `{escapeRichText(entry.displayName)} {roleChip(entry.role)}\n{colorText("@" .. entry.name, Theme.GREY)}  {colorText(NumberFormat.moneyPerSecond(entry.income), Theme.darken(Theme.GREEN, 0.2))}`, {
				Size = UDim2.fromScale(1, 1),
				AutomaticSize = Enum.AutomaticSize.None,
				TextSize = SMALL_TEXT_SIZE,
				TextYAlignment = Enum.TextYAlignment.Center,
			})
			row.Activated:Connect(function()
				selectedUserId = entry.userId
				renderPlayerList()
				refreshPlayerDetail(true)
			end)
		end
	end
end

local function buildPlayersPage(page: Frame)
	playerSearchBox = textBox(page, "🔎 Search players...", UDim2.fromOffset(PLAYER_LIST_WIDTH, 40))
	playerSearchBox:GetPropertyChangedSignal("Text"):Connect(renderPlayerList)
	playerList = scrollPage(page, UDim2.new(0, PLAYER_LIST_WIDTH, 1, -48), UDim2.fromOffset(0, 48))
	playerDetail = scrollPage(page, UDim2.new(1, -(PLAYER_LIST_WIDTH + 12), 1, 0), UDim2.fromOffset(PLAYER_LIST_WIDTH + 12, 0))
	renderPlayerDetail(nil)
end

-- Server tab -----------------------------------------------------------------

local function describeServer(info): string
	local event = info.event
	local eventText = "none"
	if event.eventId then
		local serverEvent = Events.ById[event.eventId]
		eventText = `{if serverEvent then serverEvent.displayName else event.eventId} ({NumberFormat.duration(math.max(0, event.eventEndsAt - info.now))} left)`
	end
	local boostText = "none"
	if event.boost then
		local boost = event.boost
		boostText = `+{math.floor(boost.luckBonus * 100)}% luck, {boost.incomeMultiplier}x money, {boost.modifierChanceMultiplier}x modifiers ({NumberFormat.duration(math.max(0, boost.endsAt - info.now))} left)`
	end
	return table.concat({
		`<b>Server</b> {escapeRichText(info.jobId)}{if info.isPrivate then " (private)" else ""}{if info.isStudio then " (Studio)" else ""}`,
		`👥 Players {info.playerCount}/{info.maxPlayers}   ⏱ Uptime {NumberFormat.duration(info.uptime)}   🧩 Place version {info.placeVersion}`,
		`💾 Memory {info.memoryMb} MB   ⚙️ Physics {info.physicsFps} FPS   🗄 DataStores {if info.hasDataStores then colorText("online", Theme.darken(Theme.GREEN, 0.2)) else colorText("offline (Studio?)", Theme.RED)}`,
		`🔒 Locked: {if info.isLocked then colorText("YES", Theme.RED) else "no"}   🤖 Auto events: {if event.isAutoEnabled then "on" else colorText("off", Theme.RED)}`,
		`🔥 Event: {eventText}   🚀 Boost: {boostText}`,
	}, "\n")
end

local function buildServerPage(page: Frame)
	local scroller = scrollPage(page, UDim2.fromScale(1, 1))
	local infoCard = card(scroller, 1)
	serverInfoLabel = paragraph(infoCard, "Loading...", { TextSize = SMALL_TEXT_SIZE + 1 })
	buildActionSections(scroller, "server", 1, nil, nil)
end

-- Bans tab -------------------------------------------------------------------

local function renderBans(data)
	Components.clearChildren(bansList, { "UICorner", "UIPadding", "UIListLayout" })
	local topRow = buttonGrid(bansList, 1, 180)
	local banAction = AdminCatalog.ById.banUser
	if canUse(banAction) then
		Components.button({ text = "🔨 Ban account", color = Theme.RED, size = UDim2.fromOffset(180, 42), layoutOrder = 1, parent = topRow, onClick = function()
			openActionForm(banAction, nil, nil)
		end })
	end
	local unbanAction = AdminCatalog.ById.unbanUser
	Components.button({ text = "✅ Unban account", color = Theme.GREEN, size = UDim2.fromOffset(180, 42), layoutOrder = 2, parent = topRow, onClick = function()
		openActionForm(unbanAction, nil, nil)
	end })
	Components.button({ text = "🔄 Refresh", color = Theme.CYAN, size = UDim2.fromOffset(180, 42), layoutOrder = 3, parent = topRow, onClick = function()
		refreshCurrentTab()
	end })
	if not data then
		paragraph(bansList, "Loading...", { LayoutOrder = 2 })
		return
	end

	sectionTitle(bansList, `Active bans ({#data.bans})`, 2)
	for index, ban in data.bans do
		local row = card(bansList, 2 + index)
		paragraph(row, table.concat({
			`<b>{escapeRichText(ban.name)}</b> {colorText(tostring(ban.userId), Theme.GREY)}  •  {formatExpiry(ban.expiresAt, data.now)}`,
			`Reason: {escapeRichText(ban.reason)}`,
			`By {escapeRichText(ban.byName)} {formatAgo(data.now - ban.at)}`,
		}, "\n"), { TextSize = SMALL_TEXT_SIZE, LayoutOrder = 1 })
		Components.button({ text = "Unban", color = Theme.GREEN, size = UDim2.fromOffset(140, 38), layoutOrder = 2, parent = row, onClick = function()
			runAction(unbanAction, nil, { user = ban.userId })
		end })
	end
	if #data.bans == 0 then
		paragraph(bansList, "Nobody is banned.", { LayoutOrder = 3, TextColor3 = Theme.GREY })
	end

	local mutesOrder = 1000
	sectionTitle(bansList, `Muted in this server ({#data.mutes})`, mutesOrder)
	local unmuteAction = AdminCatalog.ById.unmute
	for index, mute in data.mutes do
		local row = card(bansList, mutesOrder + index)
		paragraph(row, `<b>{escapeRichText(mute.name)}</b>  •  {formatExpiry(mute.expiresAt, data.now)}`, { TextSize = SMALL_TEXT_SIZE, LayoutOrder = 1 })
		Components.button({ text = "Unmute", color = Theme.GREEN, size = UDim2.fromOffset(140, 38), layoutOrder = 2, parent = row, onClick = function()
			runAction(unmuteAction, mute.userId, {})
		end })
	end
	if #data.mutes == 0 then
		paragraph(bansList, "Nobody is muted.", { LayoutOrder = mutesOrder + 1, TextColor3 = Theme.GREY })
	end
end

-- Logs tab -------------------------------------------------------------------

local lastLogs: { [string]: any }? = nil

local function renderLogs()
	Components.clearChildren(logsList, { "UICorner", "UIPadding", "UIListLayout" })
	if not lastLogs then
		paragraph(logsList, "Loading...", { LayoutOrder = 1 })
		return
	end
	local needle = string.lower(logsFilterBox.Text)
	local shown = 0
	for index, entry in lastLogs.entries do
		local action = AdminCatalog.ById[entry.actionId]
		local actionName = if action then action.label else entry.actionId
		local line = `{entry.adminName} {actionName} {entry.target} {entry.details}`
		if needle == "" or string.find(string.lower(line), needle, 1, true) then
			shown += 1
			local status = if entry.isSuccess then colorText("✔", Theme.darken(Theme.GREEN, 0.2)) else colorText("✖", Theme.RED)
			paragraph(logsList, table.concat({
				`{status} <b>{escapeRichText(actionName)}</b> by {escapeRichText(entry.adminName)} on {escapeRichText(entry.target)}  {colorText(formatAgo(lastLogs.now - entry.at) .. " • " .. os.date("%d/%m %H:%M", entry.at), Theme.GREY)}`,
				colorText(escapeRichText(entry.details), Theme.darken(Theme.GREY, 0.35)),
			}, "\n"), { TextSize = SMALL_TEXT_SIZE, LayoutOrder = index })
		end
	end
	if shown == 0 then
		paragraph(logsList, "No log entries.", { LayoutOrder = 1, TextColor3 = Theme.GREY })
	end
end

local function buildLogsPage(page: Frame)
	logsFilterBox = textBox(page, "🔎 Filter by admin, action, player...", UDim2.new(1, -190, 0, 42))
	logsFilterBox:GetPropertyChangedSignal("Text"):Connect(renderLogs)
	Components.button({ text = "🔄 Refresh", color = Theme.CYAN, size = UDim2.fromOffset(170, 42), position = UDim2.new(1, 0, 0, 0), anchorPoint = Vector2.new(1, 0), parent = page, onClick = function()
		refreshCurrentTab()
	end })
	logsList = scrollPage(page, UDim2.new(1, 0, 1, -52), UDim2.fromOffset(0, 52))
end

-- Accounts tab ---------------------------------------------------------------

local function renderAccount(result)
	Components.clearChildren(accountResult, { "UICorner", "UIPadding", "UIListLayout" })
	if not result then
		paragraph(accountResult, "Look up any account by username or UserId to see its saved progress, ban it or edit it while it is offline.", { LayoutOrder = 1 })
		return
	end
	if result.error and not result.userId then
		paragraph(accountResult, colorText(escapeRichText(result.error), Theme.RED), { LayoutOrder = 1 })
		return
	end
	lookedUpUserId = result.userId
	local infoCard = card(accountResult, 1)
	local lines = {
		`<b>{escapeRichText(result.name)}</b> {colorText(tostring(result.userId), Theme.GREY)}{if result.isOnlineHere then colorText("  • in this server", Theme.darken(Theme.GREEN, 0.2)) else ""}`,
	}
	if result.ban then
		table.insert(lines, colorText(`BANNED ({formatExpiry(result.ban.expiresAt, os.time())}): {escapeRichText(result.ban.reason)}`, Theme.RED))
	end
	if result.error then
		table.insert(lines, colorText(`Could not read data: {escapeRichText(result.error)}`, Theme.RED))
	elseif not result.hasData then
		table.insert(lines, "No saved data (never played).")
	else
		local summary = result.summary
		table.insert(lines, `💰 {NumberFormat.money(summary.money)}   📈 Earned {NumberFormat.money(summary.totalEarned)}   💎 {summary.crystals or 0}   🐾 {summary.petCount} pets   🧬 {summary.dnaCount} DNA`)
		table.insert(lines, `🥚 {summary.incubatorsOwned} incubators   🏠 Pen {summary.penCapacity}   🍀 Luck {summary.luckLevel}`)
		if summary.lastOnlineAt > 0 then
			table.insert(lines, `Last online {formatAgo(os.time() - summary.lastOnlineAt)}`)
		end
	end
	paragraph(infoCard, table.concat(lines, "\n"), { TextSize = SMALL_TEXT_SIZE + 1, LayoutOrder = 1 })
	if result.hasData and result.summary then
		paragraph(infoCard, describeTopPets(result.summary), { TextSize = SMALL_TEXT_SIZE, LayoutOrder = 2 })
	end
	buildActionSections(accountResult, "offline", 2, nil, result.name, { user = tostring(result.userId) })
end

local function lookUpAccount()
	local raw = accountBox.Text
	if raw == "" then
		return
	end
	Components.clearChildren(accountResult, { "UICorner", "UIPadding", "UIListLayout" })
	paragraph(accountResult, "Looking up...", { LayoutOrder = 1 })
	local isOk, result = request("query", "lookup", { user = raw })
	renderAccount(if isOk then result else { error = tostring(result) })
end

local function buildAccountsPage(page: Frame)
	accountBox = textBox(page, "Username or UserId", UDim2.new(1, -190, 0, 42))
	accountBox.FocusLost:Connect(function(enterPressed)
		if enterPressed then
			lookUpAccount()
		end
	end)
	Components.button({ text = "🔎 Look up", color = Theme.GREEN, size = UDim2.fromOffset(170, 42), position = UDim2.new(1, 0, 0, 0), anchorPoint = Vector2.new(1, 0), parent = page, onClick = lookUpAccount })
	accountResult = scrollPage(page, UDim2.new(1, 0, 1, -52), UDim2.fromOffset(0, 52))
	renderAccount(nil)
end

-- Refreshing -----------------------------------------------------------------

local isRefreshing = false

function refreshCurrentTab()
	if isRefreshing or not UIManager.isOpen(PANEL_NAME) then
		return
	end
	isRefreshing = true
	if currentTab == "Players" or currentTab == "Server" then
		local isOk, result = request("query", "overview")
		if isOk then
			overview = result
			if currentTab == "Players" then
				renderPlayerList()
				refreshPlayerDetail(false)
			else
				serverInfoLabel.Text = describeServer(result.server)
			end
		end
	elseif currentTab == "Bans" then
		local isOk, result = request("query", "bans")
		renderBans(if isOk then result else nil)
	elseif currentTab == "Logs" then
		local isOk, result = request("query", "logs")
		lastLogs = if isOk then result else nil
		renderLogs()
	elseif currentTab == "Accounts" and lookedUpUserId then
		local isOk, result = request("query", "lookup", { user = tostring(lookedUpUserId) })
		if isOk then
			renderAccount(result)
		end
	end
	isRefreshing = false
end

local function selectTab(key: string)
	currentTab = key
	for pageKey, page in pages do
		page.Visible = pageKey == key
	end
	task.spawn(refreshCurrentTab)
end

-- Window + HUD ---------------------------------------------------------------

local function buildWindow()
	window = UIManager.createWindow({ name = PANEL_NAME, title = "ADMIN PANEL", icon = "🛡️", color = Theme.RED, size = WINDOW_SIZE })
	local content = window.content
	local selectTabButton = PanelWidgets.tabs(content, TABS, selectTab)

	local builders = {
		Players = buildPlayersPage,
		Server = buildServerPage,
		Bans = function(page)
			bansList = scrollPage(page, UDim2.fromScale(1, 1))
			renderBans(nil)
		end,
		Logs = buildLogsPage,
		Accounts = buildAccountsPage,
	}
	for _, tab in TABS do
		local page = Components.create("Frame", {
			Name = tab.key,
			Size = UDim2.new(1, 0, 1, -TAB_BAR_HEIGHT),
			Position = UDim2.fromOffset(0, TAB_BAR_HEIGHT),
			BackgroundTransparency = 1,
			Visible = false,
			Parent = content,
		})
		pages[tab.key] = page
		builders[tab.key](page)
	end

	window.opened:connect(function()
		selectTabButton(currentTab)
	end)
	window.closed:connect(function()
		local form = window.frame:FindFirstChild("ActionForm")
		if form then
			form:Destroy()
		end
	end)
end

local function buildHud()
	local screenGui = Components.screenGui("AdminHud", 5)
	local wrapper = Components.create("Frame", {
		Name = "AdminButtons",
		Size = UDim2.fromOffset(220, 110),
		Position = UDim2.new(1, -16, 0, 12),
		AnchorPoint = Vector2.new(1, 0),
		BackgroundTransparency = 1,
		Parent = screenGui,
	}, {
		Components.create("UIListLayout", { Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Right, SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	Components.adaptiveScale(wrapper)
	hudButton = Components.button({
		text = "🛡️ ADMIN",
		color = Theme.RED,
		size = UDim2.fromOffset(150, 48),
		layoutOrder = 1,
		parent = wrapper,
		onClick = function()
			UIManager.toggle(PANEL_NAME)
		end,
	})
	stopSpectateButton = Components.button({
		text = "",
		color = Theme.PURPLE,
		size = UDim2.fromOffset(220, 44),
		layoutOrder = 2,
		parent = wrapper,
		onClick = function()
			AdminController.spectate(nil)
		end,
	})
	stopSpectateButton.Visible = false

	AdminController.spectateChanged:connect(function(target: Player?)
		stopSpectateButton.Visible = target ~= nil
		if target then
			Components.setButtonText(stopSpectateButton, `👁 Stop: {target.DisplayName}`)
		end
		updateSpectateButton()
	end)

	local function refreshVisibility()
		local isAdmin = getMyLevel() > 0
		hudButton.Visible = isAdmin
		if not isAdmin then
			UIManager.close(PANEL_NAME)
			AdminController.spectate(nil)
		end
	end
	-- Compact screens: an open window reaches the top-right corner, where these buttons sit.
	local function refreshPlacement()
		wrapper.Visible = not (Layout.isCompact() and UIManager.isAnyOpen())
	end
	Layout.changed:connect(refreshPlacement)
	UIManager.changed:connect(refreshPlacement)
	refreshPlacement()

	localPlayer:GetAttributeChangedSignal("AdminRole"):Connect(function()
		refreshVisibility()
		-- Sections depend on the role; rebuild what is cached.
		if window then
			pages.Server:ClearAllChildren()
			buildServerPage(pages.Server)
			detailStatsLabel = nil
		end
	end)
	refreshVisibility()
end

function AdminPanel.start()
	buildWindow()
	buildHud()

	local elapsed = 0
	RunService.Heartbeat:Connect(function(deltaTime)
		if not UIManager.isOpen(PANEL_NAME) then
			return
		end
		elapsed += deltaTime
		if elapsed >= AUTO_REFRESH_SECONDS then
			elapsed = 0
			-- Bans / Logs / Accounts refresh on demand only (they cost DataStore reads).
			if currentTab == "Players" or currentTab == "Server" then
				task.spawn(refreshCurrentTab)
			end
		end
	end)
end

return AdminPanel
