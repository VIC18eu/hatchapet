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

	This module builds the window, the tabs and the ADMIN / stop-spectating buttons; the
	rest lives in UI/Admin:
	  PlayersPage, ServerPage, BansPage, LogsPage, AccountsPage   one module per tab
	  ActionForm     the catalog action buttons and their forms
	  AdminSession   shared state, permissions and the calls to the server
	  AdminWidgets   paragraphs, text boxes, cards, grids and lists
	  AdminText      rich-text helpers (escaping, colours, times, best pets)
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local AdminController = require(script.Parent.Parent.Controllers.AdminController)
local Components = require(script.Parent.Components)
local Layout = require(script.Parent.Layout)
local PanelWidgets = require(script.Parent.PanelWidgets)
local Theme = require(script.Parent.Theme)
local UIManager = require(script.Parent.UIManager)
local AccountsPage = require(script.Parent.Admin.AccountsPage)
local AdminSession = require(script.Parent.Admin.AdminSession)
local BansPage = require(script.Parent.Admin.BansPage)
local LogsPage = require(script.Parent.Admin.LogsPage)
local PlayersPage = require(script.Parent.Admin.PlayersPage)
local ServerPage = require(script.Parent.Admin.ServerPage)

local PANEL_NAME = "Admin"
local WINDOW_SIZE = Vector2.new(980, 620)
local TAB_BAR_HEIGHT = 54
local AUTO_REFRESH_SECONDS = 3

local TABS = {
	{ key = "Players", text = "👥 Players", color = Theme.CYAN },
	{ key = "Server", text = "🖥️ Server", color = Theme.PURPLE },
	{ key = "Bans", text = "🔨 Bans", color = Theme.RED },
	{ key = "Logs", text = "📜 Logs", color = Theme.ORANGE },
	{ key = "Accounts", text = "🔎 Accounts", color = Theme.GREEN },
}

type Page = {
	build: (page: Frame) -> (),
	refresh: () -> (),
	onRoleChanged: (() -> ())?,
}

local PAGES: { [string]: Page } = {
	Players = PlayersPage,
	Server = ServerPage,
	Bans = BansPage,
	Logs = LogsPage,
	Accounts = AccountsPage,
}

-- Bans, Logs and Accounts cost DataStore reads, so only these tabs refresh by themselves.
local AUTO_REFRESHED_TABS = { Players = true, Server = true }

local localPlayer = Players.LocalPlayer

local AdminPanel = {}

local window
local pageFrames: { [string]: Frame } = {}
local currentTab = "Players"
local selectTabButton: (tabKey: string) -> ()
local isRefreshing = false

-- Tabs ---------------------------------------------------------------------------------------

-- Reloads the tab on screen (one refresh at a time, only while the panel is open).
local function refreshCurrentTab()
	if isRefreshing or not UIManager.isOpen(PANEL_NAME) then
		return
	end
	isRefreshing = true
	PAGES[currentTab].refresh()
	isRefreshing = false
end

local function selectTab(tabKey: string)
	currentTab = tabKey
	for pageKey, pageFrame in pageFrames do
		pageFrame.Visible = pageKey == tabKey
	end
	task.spawn(refreshCurrentTab)
end

local function createPageFrame(content: Frame, tabKey: string): Frame
	return Components.create("Frame", {
		Name = tabKey,
		Size = UDim2.new(1, 0, 1, -TAB_BAR_HEIGHT),
		Position = UDim2.fromOffset(0, TAB_BAR_HEIGHT),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = content,
	})
end

local function closeActionForm()
	local form = window.frame:FindFirstChild("ActionForm")
	if form then
		form:Destroy()
	end
end

local function buildWindow()
	window = UIManager.createWindow({ name = PANEL_NAME, title = "ADMIN PANEL", icon = "🛡️", color = Theme.RED, size = WINDOW_SIZE })
	AdminSession.window = window
	AdminSession.refreshCurrentTab = refreshCurrentTab
	selectTabButton = PanelWidgets.tabs(window.content, TABS, selectTab)

	for _, tab in TABS do
		local pageFrame = createPageFrame(window.content, tab.key)
		pageFrames[tab.key] = pageFrame
		PAGES[tab.key].build(pageFrame)
	end

	window.opened:connect(function()
		selectTabButton(currentTab)
	end)
	window.closed:connect(closeActionForm)
end

-- HUD buttons --------------------------------------------------------------------------------

local function createHudColumn(): Frame
	local screenGui = Components.screenGui("AdminHud", 5)
	local column = Components.create("Frame", {
		Name = "AdminButtons",
		Size = UDim2.fromOffset(220, 110),
		Position = UDim2.new(1, -16, 0, 12),
		AnchorPoint = Vector2.new(1, 0),
		BackgroundTransparency = 1,
		Parent = screenGui,
	}, {
		Components.create("UIListLayout", { Padding = UDim.new(0, 8), HorizontalAlignment = Enum.HorizontalAlignment.Right, SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	Components.adaptiveScale(column)
	return column
end

-- "👁 Stop: Name", shown while spectating someone.
local function createStopSpectateButton(column: Frame)
	local stopButton = Components.button({
		text = "",
		color = Theme.PURPLE,
		size = UDim2.fromOffset(220, 44),
		layoutOrder = 2,
		parent = column,
		onClick = function()
			AdminController.spectate(nil)
		end,
	})
	stopButton.Visible = false

	AdminController.spectateChanged:connect(function(target: Player?)
		stopButton.Visible = target ~= nil
		if target then
			Components.setButtonText(stopButton, `👁 Stop: {target.DisplayName}`)
		end
		PlayersPage.updateSpectateButton()
	end)
end

-- The ADMIN button only shows for admins; losing the role closes the panel and stops spectating.
local function watchAdminRole(adminButton: TextButton)
	local function refreshVisibility()
		local isAdmin = AdminSession.getMyLevel() > 0
		adminButton.Visible = isAdmin
		if not isAdmin then
			UIManager.close(PANEL_NAME)
			AdminController.spectate(nil)
		end
	end
	localPlayer:GetAttributeChangedSignal("AdminRole"):Connect(function()
		refreshVisibility()
		-- The action sections depend on the role: rebuild the pages that cache them.
		for _, page in PAGES do
			if page.onRoleChanged then
				page.onRoleChanged()
			end
		end
	end)
	refreshVisibility()
end

-- Compact screens: an open window reaches the top-right corner, where these buttons sit.
local function hideColumnBehindCompactWindows(column: Frame)
	local function refreshPlacement()
		column.Visible = not (Layout.isCompact() and UIManager.isAnyOpen())
	end
	Layout.changed:connect(refreshPlacement)
	UIManager.changed:connect(refreshPlacement)
	refreshPlacement()
end

local function buildHud()
	local column = createHudColumn()
	local adminButton = Components.button({
		text = "🛡️ ADMIN",
		color = Theme.RED,
		size = UDim2.fromOffset(150, 48),
		layoutOrder = 1,
		parent = column,
		onClick = function()
			UIManager.toggle(PANEL_NAME)
		end,
	})
	createStopSpectateButton(column)
	hideColumnBehindCompactWindows(column)
	watchAdminRole(adminButton)
end

-- Lifecycle ----------------------------------------------------------------------------------

local function startAutoRefresh()
	local elapsed = 0
	RunService.Heartbeat:Connect(function(deltaTime)
		if not UIManager.isOpen(PANEL_NAME) then
			return
		end
		elapsed += deltaTime
		if elapsed >= AUTO_REFRESH_SECONDS then
			elapsed = 0
			if AUTO_REFRESHED_TABS[currentTab] then
				task.spawn(refreshCurrentTab)
			end
		end
	end)
end

-- Opens the panel on a tab ("Players", "Server", "Bans", "Logs" or "Accounts").
function AdminPanel.openTab(tabKey: string)
	currentTab = tabKey
	if UIManager.isOpen(PANEL_NAME) then
		selectTabButton(tabKey)
	else
		UIManager.open(PANEL_NAME)
	end
end

function AdminPanel.start()
	buildWindow()
	buildHud()
	startAutoRefresh()
end

return AdminPanel
