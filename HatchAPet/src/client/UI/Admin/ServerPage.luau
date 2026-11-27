--[[
	ServerPage: the admin panel's Server tab - this server's info (players, uptime, memory,
	lock, running event and boost) above the server actions (announcements, events,
	everyone, shutdown...).
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Events = require(Shared.Config.Events)
local NumberFormat = require(Shared.Util.NumberFormat)

local Theme = require(script.Parent.Parent.Theme)
local ActionForm = require(script.Parent.ActionForm)
local AdminSession = require(script.Parent.AdminSession)
local AdminText = require(script.Parent.AdminText)
local AdminWidgets = require(script.Parent.AdminWidgets)

local ServerPage = {}

local serverPage: Frame
local infoLabel: TextLabel

local function describeTimeLeft(endsAt: number, now: number): string
	return `{NumberFormat.duration(math.max(0, endsAt - now))} left`
end

-- "Meteor Shower (4m left)" or "none".
local function describeEvent(event, now: number): string
	if not event.eventId then
		return "none"
	end
	local serverEvent = Events.ById[event.eventId]
	local name = if serverEvent then serverEvent.displayName else event.eventId
	return `{name} ({describeTimeLeft(event.eventEndsAt, now)})`
end

-- "+50% luck, 2x money, 3x modifiers (10m left)" or "none".
local function describeBoost(boost, now: number): string
	if not boost then
		return "none"
	end
	return `+{math.floor(boost.luckBonus * 100)}% luck, {boost.incomeMultiplier}x money, {boost.modifierChanceMultiplier}x modifiers ({describeTimeLeft(boost.endsAt, now)})`
end

local function describeDataStores(hasDataStores: boolean): string
	if hasDataStores then
		return AdminText.color("online", Theme.darken(Theme.GREEN, 0.2))
	end
	return AdminText.color("offline (Studio?)", Theme.RED)
end

local function describeServer(info): string
	local event = info.event
	local tags = `{if info.isPrivate then " (private)" else ""}{if info.isStudio then " (Studio)" else ""}`
	return table.concat({
		`<b>Server</b> {AdminText.escape(info.jobId)}{tags}`,
		`👥 Players {info.playerCount}/{info.maxPlayers}   ⏱ Uptime {NumberFormat.duration(info.uptime)}   🧩 Place version {info.placeVersion}`,
		`💾 Memory {info.memoryMb} MB   ⚙️ Physics {info.physicsFps} FPS   🗄 DataStores {describeDataStores(info.hasDataStores)}`,
		`🔒 Locked: {if info.isLocked then AdminText.color("YES", Theme.RED) else "no"}   🤖 Auto events: {if event.isAutoEnabled then "on" else AdminText.color("off", Theme.RED)}`,
		`🔥 Event: {describeEvent(event, info.now)}   🚀 Boost: {describeBoost(event.boost, info.now)}`,
	}, "\n")
end

function ServerPage.build(page: Frame)
	serverPage = page
	local scroller = AdminWidgets.scrollList(page, UDim2.fromScale(1, 1))
	local infoCard = AdminWidgets.card(scroller, 1)
	infoLabel = AdminWidgets.paragraph(infoCard, "Loading...", { TextSize = AdminWidgets.SMALL_TEXT_SIZE + 1 })
	ActionForm.buildButtonSections(scroller, "server", 1, nil, nil)
end

function ServerPage.refresh()
	local isOk, result = AdminSession.request("query", "overview")
	if isOk then
		infoLabel.Text = describeServer(result.server)
	end
end

-- The action sections depend on the admin's role.
function ServerPage.onRoleChanged()
	serverPage:ClearAllChildren()
	ServerPage.build(serverPage)
end

return ServerPage
