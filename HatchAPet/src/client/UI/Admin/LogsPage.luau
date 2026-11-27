--[[
	LogsPage: the admin panel's Logs tab - the audit log of every admin action (all
	servers), newest first, filtered by admin, action, target or details.
	Refreshes on demand only: reading the log costs DataStore requests.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local AdminCatalog = require(Shared.Admin.AdminCatalog)

local Components = require(script.Parent.Parent.Components)
local Theme = require(script.Parent.Parent.Theme)
local AdminSession = require(script.Parent.AdminSession)
local AdminText = require(script.Parent.AdminText)
local AdminWidgets = require(script.Parent.AdminWidgets)

local DATE_FORMAT = "%d/%m %H:%M"

local LogsPage = {}

local filterBox: TextBox
local logsList: ScrollingFrame
local lastLogs: { [string]: any }? = nil

local function getActionName(entry): string
	local action = AdminCatalog.ById[entry.actionId]
	return if action then action.label else entry.actionId
end

local function matchesFilter(entry, filter: string): boolean
	if filter == "" then
		return true
	end
	local searchable = `{entry.adminName} {getActionName(entry)} {entry.target} {entry.details}`
	return string.find(string.lower(searchable), filter, 1, true) ~= nil
end

-- "✔ Give money by Admin on Player  3m ago • 27/11 14:02" and the details below it.
local function describeEntry(entry, now: number): string
	local status = if entry.isSuccess then AdminText.color("✔", Theme.darken(Theme.GREEN, 0.2)) else AdminText.color("✖", Theme.RED)
	local when = AdminText.color(AdminText.ago(now - entry.at) .. " • " .. os.date(DATE_FORMAT, entry.at), Theme.GREY)
	return table.concat({
		`{status} <b>{AdminText.escape(getActionName(entry))}</b> by {AdminText.escape(entry.adminName)} on {AdminText.escape(entry.target)}  {when}`,
		AdminText.color(AdminText.escape(entry.details), Theme.darken(Theme.GREY, 0.35)),
	}, "\n")
end

local function render()
	AdminWidgets.clearList(logsList)
	local logs = lastLogs
	if not logs then
		AdminWidgets.paragraph(logsList, "Loading...", { LayoutOrder = 1 })
		return
	end
	local filter = string.lower(filterBox.Text)
	local shownCount = 0
	for index, entry in logs.entries do
		if matchesFilter(entry, filter) then
			shownCount += 1
			AdminWidgets.paragraph(logsList, describeEntry(entry, logs.now), { TextSize = AdminWidgets.SMALL_TEXT_SIZE, LayoutOrder = index })
		end
	end
	if shownCount == 0 then
		AdminWidgets.paragraph(logsList, "No log entries.", { LayoutOrder = 1, TextColor3 = Theme.GREY })
	end
end

function LogsPage.build(page: Frame)
	filterBox = AdminWidgets.textBox(page, "🔎 Filter by admin, action, player...", UDim2.new(1, -190, 0, 42))
	filterBox:GetPropertyChangedSignal("Text"):Connect(render)
	Components.button({
		text = "🔄 Refresh",
		color = Theme.CYAN,
		size = UDim2.fromOffset(170, 42),
		position = UDim2.new(1, 0, 0, 0),
		anchorPoint = Vector2.new(1, 0),
		parent = page,
		onClick = function()
			AdminSession.refreshCurrentTab()
		end,
	})
	logsList = AdminWidgets.scrollList(page, UDim2.new(1, 0, 1, -52), UDim2.fromOffset(0, 52))
end

function LogsPage.refresh()
	local isOk, result = AdminSession.request("query", "logs")
	lastLogs = if isOk then result else nil
	render()
end

return LogsPage
