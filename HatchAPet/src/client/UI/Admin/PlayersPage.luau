--[[
	PlayersPage: the admin panel's Players tab.

	Left: everyone in the server (searchable, with role and income). Right: the selected
	player's details (header, stats, best pets), Spectate / Refresh, and the player actions
	the admin may use - unless the player's role is equal to or above the admin's.
	Auto refresh only updates the texts; the detail is rebuilt when another player is picked.
]]

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local NumberFormat = require(Shared.Util.NumberFormat)

local AdminController = require(script.Parent.Parent.Parent.Controllers.AdminController)
local Components = require(script.Parent.Parent.Components)
local Theme = require(script.Parent.Parent.Theme)
local ActionForm = require(script.Parent.ActionForm)
local AdminSession = require(script.Parent.AdminSession)
local AdminText = require(script.Parent.AdminText)
local AdminWidgets = require(script.Parent.AdminWidgets)

local SMALL_TEXT_SIZE = AdminWidgets.SMALL_TEXT_SIZE
local PLAYER_LIST_WIDTH = 250
local QUICK_BUTTON_WIDTH = 170

-- Status words shown in the header while they are true for the player.
local STATUS_FLAGS = {
	{ key = "isMuted", text = "MUTED", color = Theme.RED },
	{ key = "isFrozen", text = "FROZEN", color = Theme.CYAN },
	{ key = "isFlying", text = "FLYING", color = Theme.PURPLE },
	{ key = "isNoclip", text = "NOCLIP", color = Theme.ORANGE },
}

local PlayersPage = {}

local searchBox: TextBox
local playerList: ScrollingFrame
local detailList: ScrollingFrame
local overview: { [string]: any }? = nil
local selectedUserId: number? = nil

-- The detail texts refreshed in place (nil while no detail is shown).
local headerLabel: TextLabel?
local statsLabel: TextLabel?
local petsLabel: TextLabel?
local spectateButton: TextButton?

-- Texts --------------------------------------------------------------------------------------

local function describeStatus(detail): string
	local flags = {}
	for _, flag in STATUS_FLAGS do
		if detail[flag.key] then
			table.insert(flags, AdminText.color(flag.text, flag.color))
		end
	end
	table.insert(flags, `❤ {detail.health}`)
	table.insert(flags, `🏃 {detail.walkSpeed}`)
	return table.concat(flags, "  •  ")
end

local function describeHeader(detail): string
	return table.concat({
		`{AdminText.escape(detail.displayName)} {AdminText.color("@" .. detail.name, Theme.GREY)} {AdminText.roleChip(detail.role)}`,
		`UserId {detail.userId}  •  Account {detail.accountAge} days old  •  In server {NumberFormat.duration(detail.sessionSeconds)}`,
		describeStatus(detail),
	}, "\n")
end

local function describeStats(detail): string
	local summary = detail.summary
	local stats = summary.stats or {}
	local passes = if #detail.passes > 0 then table.concat(detail.passes, ", ") else "none"
	return table.concat({
		`💰 Money: <b>{NumberFormat.money(summary.money)}</b>   ⚡ Income: <b>{NumberFormat.moneyPerSecond(detail.income)}</b>   📈 Earned: {NumberFormat.money(summary.totalEarned)}   💎 {summary.crystals or 0}   🧪 Slots: {summary.fusionSlots or 1}`,
		`🐾 Pets: {summary.petCount} ({summary.inPenCount}/{summary.penCapacity} in pen)   🧬 DNA: {summary.dnaCount}   🥚 Incubators: {summary.incubatorsOwned} ({summary.incubating} busy)`,
		`🍀 Luck level {summary.luckLevel} (x{string.format("%.2f", detail.luckFactor)})   📖 Discovered: {summary.discoveredCount}   🔥 Daily streak: {summary.dailyStreak}`,
		`🎰 Spins {stats.Spins or 0}  •  Hatches {stats.Hatches or 0}  •  Rare+ {stats.RareHatches or 0}  •  DNA bought {stats.DnaBought or 0}`,
		`🎟️ Passes: {passes}   📘 Tutorial: {if summary.tutorialCompleted then "done" else "not done"}`,
	}, "\n")
end

-- Spectating ---------------------------------------------------------------------------------

local function isSpectating(userId: number?): boolean
	local spectating = AdminController.getSpectating()
	return spectating ~= nil and spectating.UserId == userId
end

-- Keeps the Spectate button's text in step with who the camera follows.
function PlayersPage.updateSpectateButton()
	if not spectateButton then
		return
	end
	Components.setButtonText(spectateButton, if isSpectating(selectedUserId) then "Stop spectating" else "👁 Spectate")
end

local function toggleSpectate(userId: number)
	if isSpectating(userId) then
		AdminController.spectate(nil)
	else
		AdminController.spectate(Players:GetPlayerByUserId(userId))
	end
end

-- Detail -------------------------------------------------------------------------------------

local function loadHeadshot(thumbnail: ImageLabel, userId: number)
	task.spawn(function()
		local isOk, image = pcall(Players.GetUserThumbnailAsync, Players, userId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
		if isOk and thumbnail.Parent then
			thumbnail.Image = image
		end
	end)
end

-- Headshot, header text and the Spectate / Refresh buttons.
local function buildHeaderCard(detail)
	local header = AdminWidgets.card(detailList, 1)
	local headerRow = Components.create("Frame", { Size = UDim2.new(1, 0, 0, 84), BackgroundTransparency = 1, LayoutOrder = 1, Parent = header })
	local thumbnail = Components.create("ImageLabel", {
		Size = UDim2.fromOffset(80, 80),
		BackgroundColor3 = Theme.PANEL_INNER,
		Parent = headerRow,
	}, { Components.corner(12) })
	loadHeadshot(thumbnail, detail.userId)
	headerLabel = AdminWidgets.paragraph(headerRow, describeHeader(detail), {
		Size = UDim2.new(1, -92, 1, 0),
		Position = UDim2.fromOffset(92, 0),
		AutomaticSize = Enum.AutomaticSize.None,
		TextSize = SMALL_TEXT_SIZE + 1,
	})

	local quickRow = AdminWidgets.buttonGrid(header, 2, QUICK_BUTTON_WIDTH)
	spectateButton = Components.button({
		text = "👁 Spectate",
		color = Theme.PURPLE,
		size = UDim2.fromOffset(QUICK_BUTTON_WIDTH, 42),
		layoutOrder = 1,
		parent = quickRow,
		onClick = function()
			toggleSpectate(detail.userId)
		end,
	})
	PlayersPage.updateSpectateButton()
	Components.button({
		text = "🔄 Refresh",
		color = Theme.CYAN,
		size = UDim2.fromOffset(QUICK_BUTTON_WIDTH, 42),
		layoutOrder = 2,
		parent = quickRow,
		onClick = function()
			AdminSession.refreshCurrentTab()
		end,
	})
end

local function buildStatsCard(detail)
	local statsCard = AdminWidgets.card(detailList, 2)
	statsLabel = AdminWidgets.paragraph(statsCard, describeStats(detail), { TextSize = SMALL_TEXT_SIZE + 1, LayoutOrder = 1 })
	petsLabel = AdminWidgets.paragraph(statsCard, AdminText.describeTopPets(detail.summary), { TextSize = SMALL_TEXT_SIZE, LayoutOrder = 2 })
end

local function renderDetail(detail)
	AdminWidgets.clearList(detailList)
	headerLabel, statsLabel, petsLabel, spectateButton = nil, nil, nil, nil
	if not detail then
		AdminWidgets.paragraph(detailList, "Select a player on the left.", { LayoutOrder = 1 })
		return
	end

	buildHeaderCard(detail)
	buildStatsCard(detail)
	if not detail.canTarget then
		AdminWidgets.paragraph(detailList, AdminText.color("This player's role is equal to or above yours, so you can only view them.", Theme.RED), { LayoutOrder = 3 })
		return
	end
	ActionForm.buildButtonSections(detailList, "player", 3, detail.userId, detail.name)
end

local function updateDetailTexts(detail)
	(headerLabel :: TextLabel).Text = describeHeader(detail);
	(statsLabel :: TextLabel).Text = describeStats(detail);
	(petsLabel :: TextLabel).Text = AdminText.describeTopPets(detail.summary)
	PlayersPage.updateSpectateButton()
end

-- Reloads the selected player's detail; rebuilds it when asked (or when none is shown).
local function refreshDetail(shouldRebuild: boolean)
	if not selectedUserId then
		renderDetail(nil)
		return
	end
	local isOk, detail = AdminSession.request("query", "player", { userId = selectedUserId })
	if not isOk or not detail then
		-- The player left the server.
		selectedUserId = nil
		renderDetail(nil)
		return
	end
	if shouldRebuild or not statsLabel then
		renderDetail(detail)
	else
		updateDetailTexts(detail)
	end
end

-- Player list --------------------------------------------------------------------------------

local function matchesSearch(entry, search: string): boolean
	return search == ""
		or string.find(string.lower(entry.name), search, 1, true) ~= nil
		or string.find(string.lower(entry.displayName), search, 1, true) ~= nil
end

local function describeEntry(entry): string
	local nameLine = `{AdminText.escape(entry.displayName)} {AdminText.roleChip(entry.role)}`
	local income = AdminText.color(NumberFormat.moneyPerSecond(entry.income), Theme.darken(Theme.GREEN, 0.2))
	return `{nameLine}\n{AdminText.color("@" .. entry.name, Theme.GREY)}  {income}`
end

local function buildPlayerRow(entry, order: number)
	local row = Components.create("TextButton", {
		Size = UDim2.new(1, -4, 0, 56),
		BackgroundColor3 = if entry.userId == selectedUserId then Theme.YELLOW else Theme.WHITE,
		AutoButtonColor = true,
		Text = "",
		LayoutOrder = order,
		Parent = playerList,
	}, {
		Components.corner(10),
		Components.stroke(2),
		Components.create("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8) }),
	})
	AdminWidgets.paragraph(row, describeEntry(entry), {
		Size = UDim2.fromScale(1, 1),
		AutomaticSize = Enum.AutomaticSize.None,
		TextSize = SMALL_TEXT_SIZE,
		TextYAlignment = Enum.TextYAlignment.Center,
	})
	row.Activated:Connect(function()
		PlayersPage.selectPlayer(entry.userId)
	end)
end

local function renderPlayerList()
	AdminWidgets.clearList(playerList)
	if not overview then
		return
	end
	local search = string.lower(searchBox.Text)
	for order, entry in overview.players do
		if matchesSearch(entry, search) then
			buildPlayerRow(entry, order)
		end
	end
end

-- Public -------------------------------------------------------------------------------------

-- Highlights the player in the list and shows their details.
function PlayersPage.selectPlayer(userId: number)
	selectedUserId = userId
	renderPlayerList()
	refreshDetail(true)
end

function PlayersPage.build(page: Frame)
	searchBox = AdminWidgets.textBox(page, "🔎 Search players...", UDim2.fromOffset(PLAYER_LIST_WIDTH, 40))
	searchBox:GetPropertyChangedSignal("Text"):Connect(renderPlayerList)
	playerList = AdminWidgets.scrollList(page, UDim2.new(0, PLAYER_LIST_WIDTH, 1, -48), UDim2.fromOffset(0, 48))
	detailList = AdminWidgets.scrollList(page, UDim2.new(1, -(PLAYER_LIST_WIDTH + 12), 1, 0), UDim2.fromOffset(PLAYER_LIST_WIDTH + 12, 0))
	renderDetail(nil)
end

function PlayersPage.refresh()
	local isOk, result = AdminSession.request("query", "overview")
	if not isOk then
		return
	end
	overview = result
	renderPlayerList()
	refreshDetail(false)
end

-- The action sections depend on the admin's role: rebuild the detail on the next refresh.
function PlayersPage.onRoleChanged()
	statsLabel = nil
end

return PlayersPage
