--[[
	BansPage: the admin panel's Bans tab - Ban / Unban any account, the active bans (with
	an Unban button each) and the players muted in this server (Unmute).
	Refreshes on demand only: reading bans costs DataStore requests.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local AdminCatalog = require(Shared.Admin.AdminCatalog)

local Components = require(script.Parent.Parent.Components)
local Theme = require(script.Parent.Parent.Theme)
local ActionForm = require(script.Parent.ActionForm)
local AdminSession = require(script.Parent.AdminSession)
local AdminText = require(script.Parent.AdminText)
local AdminWidgets = require(script.Parent.AdminWidgets)

local SMALL_TEXT_SIZE = AdminWidgets.SMALL_TEXT_SIZE
local TOP_BUTTON_WIDTH = 180
local ROW_BUTTON_SIZE = UDim2.fromOffset(140, 38)
-- The mutes section comes after every ban row, however many there are.
local MUTES_FIRST_ORDER = 1000

local BansPage = {}

local bansList: ScrollingFrame

local function addTopButton(parent: Instance, order: number, text: string, color: Color3, onClick: () -> ())
	Components.button({
		text = text,
		color = color,
		size = UDim2.fromOffset(TOP_BUTTON_WIDTH, 42),
		layoutOrder = order,
		parent = parent,
		onClick = onClick,
	})
end

-- Ban account (if the admin may), Unban account and Refresh.
local function buildTopButtons()
	local topRow = AdminWidgets.buttonGrid(bansList, 1, TOP_BUTTON_WIDTH)
	local banAction = AdminCatalog.ById.banUser
	if AdminSession.canUse(banAction) then
		addTopButton(topRow, 1, "🔨 Ban account", Theme.RED, function()
			ActionForm.open(banAction, nil, nil)
		end)
	end
	addTopButton(topRow, 2, "✅ Unban account", Theme.GREEN, function()
		ActionForm.open(AdminCatalog.ById.unbanUser, nil, nil)
	end)
	addTopButton(topRow, 3, "🔄 Refresh", Theme.CYAN, function()
		AdminSession.refreshCurrentTab()
	end)
end

local function addRowButton(row: Frame, text: string, onClick: () -> ())
	Components.button({ text = text, color = Theme.GREEN, size = ROW_BUTTON_SIZE, layoutOrder = 2, parent = row, onClick = onClick })
end

local function describeBan(ban, now: number): string
	return table.concat({
		`<b>{AdminText.escape(ban.name)}</b> {AdminText.color(tostring(ban.userId), Theme.GREY)}  •  {AdminText.expiry(ban.expiresAt, now)}`,
		`Reason: {AdminText.escape(ban.reason)}`,
		`By {AdminText.escape(ban.byName)} {AdminText.ago(now - ban.at)}`,
	}, "\n")
end

local function renderBans(data)
	AdminWidgets.sectionTitle(bansList, `Active bans ({#data.bans})`, 2)
	local unbanAction = AdminCatalog.ById.unbanUser
	for index, ban in data.bans do
		local row = AdminWidgets.card(bansList, 2 + index)
		AdminWidgets.paragraph(row, describeBan(ban, data.now), { TextSize = SMALL_TEXT_SIZE, LayoutOrder = 1 })
		addRowButton(row, "Unban", function()
			AdminSession.runAction(unbanAction, nil, { user = ban.userId })
		end)
	end
	if #data.bans == 0 then
		AdminWidgets.paragraph(bansList, "Nobody is banned.", { LayoutOrder = 3, TextColor3 = Theme.GREY })
	end
end

local function renderMutes(data)
	AdminWidgets.sectionTitle(bansList, `Muted in this server ({#data.mutes})`, MUTES_FIRST_ORDER)
	local unmuteAction = AdminCatalog.ById.unmute
	for index, mute in data.mutes do
		local row = AdminWidgets.card(bansList, MUTES_FIRST_ORDER + index)
		AdminWidgets.paragraph(row, `<b>{AdminText.escape(mute.name)}</b>  •  {AdminText.expiry(mute.expiresAt, data.now)}`, { TextSize = SMALL_TEXT_SIZE, LayoutOrder = 1 })
		addRowButton(row, "Unmute", function()
			AdminSession.runAction(unmuteAction, mute.userId, {})
		end)
	end
	if #data.mutes == 0 then
		AdminWidgets.paragraph(bansList, "Nobody is muted.", { LayoutOrder = MUTES_FIRST_ORDER + 1, TextColor3 = Theme.GREY })
	end
end

-- `data` is nil while loading (or when the request failed).
local function render(data)
	AdminWidgets.clearList(bansList)
	buildTopButtons()
	if not data then
		AdminWidgets.paragraph(bansList, "Loading...", { LayoutOrder = 2 })
		return
	end
	renderBans(data)
	renderMutes(data)
end

function BansPage.build(page: Frame)
	bansList = AdminWidgets.scrollList(page, UDim2.fromScale(1, 1))
	render(nil)
end

function BansPage.refresh()
	local isOk, result = AdminSession.request("query", "bans")
	render(if isOk then result else nil)
end

return BansPage
