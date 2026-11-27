--[[
	AccountsPage: the admin panel's Accounts tab - look up any account by username or
	UserId to see its saved progress and ban, and run the offline actions on it (they edit
	the saved data while the player is not in a server).
	Refreshes on demand only (DataStore reads), and only once an account was looked up.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local NumberFormat = require(Shared.Util.NumberFormat)

local Components = require(script.Parent.Parent.Components)
local Theme = require(script.Parent.Parent.Theme)
local ActionForm = require(script.Parent.ActionForm)
local AdminSession = require(script.Parent.AdminSession)
local AdminText = require(script.Parent.AdminText)
local AdminWidgets = require(script.Parent.AdminWidgets)

local SMALL_TEXT_SIZE = AdminWidgets.SMALL_TEXT_SIZE
local HINT = "Look up any account by username or UserId to see its saved progress, ban it or edit it while it is offline."

local AccountsPage = {}

local accountBox: TextBox
local resultList: ScrollingFrame
local lookedUpUserId: number? = nil

local function describeSavedData(summary): { string }
	local lines = {
		`💰 {NumberFormat.money(summary.money)}   📈 Earned {NumberFormat.money(summary.totalEarned)}   💎 {summary.crystals or 0}   🐾 {summary.petCount} pets   🧬 {summary.dnaCount} DNA`,
		`🥚 {summary.incubatorsOwned} incubators   🏠 Pen {summary.penCapacity}   🍀 Luck {summary.luckLevel}`,
	}
	if summary.lastOnlineAt > 0 then
		table.insert(lines, `Last online {AdminText.ago(os.time() - summary.lastOnlineAt)}`)
	end
	return lines
end

-- Name and id, the ban if any, then the saved progress (or why there is none).
local function describeAccount(result): string
	local onlineNote = if result.isOnlineHere then AdminText.color("  • in this server", Theme.darken(Theme.GREEN, 0.2)) else ""
	local lines = { `<b>{AdminText.escape(result.name)}</b> {AdminText.color(tostring(result.userId), Theme.GREY)}{onlineNote}` }
	if result.ban then
		table.insert(lines, AdminText.color(`BANNED ({AdminText.expiry(result.ban.expiresAt, os.time())}): {AdminText.escape(result.ban.reason)}`, Theme.RED))
	end
	if result.error then
		table.insert(lines, AdminText.color(`Could not read data: {AdminText.escape(result.error)}`, Theme.RED))
	elseif not result.hasData then
		table.insert(lines, "No saved data (never played).")
	else
		for _, line in describeSavedData(result.summary) do
			table.insert(lines, line)
		end
	end
	return table.concat(lines, "\n")
end

-- `result` is nil before the first look-up; it has only `error` when the account was not found.
local function render(result)
	AdminWidgets.clearList(resultList)
	if not result then
		AdminWidgets.paragraph(resultList, HINT, { LayoutOrder = 1 })
		return
	end
	if result.error and not result.userId then
		AdminWidgets.paragraph(resultList, AdminText.color(AdminText.escape(result.error), Theme.RED), { LayoutOrder = 1 })
		return
	end
	lookedUpUserId = result.userId
	local infoCard = AdminWidgets.card(resultList, 1)
	AdminWidgets.paragraph(infoCard, describeAccount(result), { TextSize = SMALL_TEXT_SIZE + 1, LayoutOrder = 1 })
	if result.hasData and result.summary then
		AdminWidgets.paragraph(infoCard, AdminText.describeTopPets(result.summary), { TextSize = SMALL_TEXT_SIZE, LayoutOrder = 2 })
	end
	ActionForm.buildButtonSections(resultList, "offline", 2, nil, result.name, { user = tostring(result.userId) })
end

local function lookUp(user: string)
	local isOk, result = AdminSession.request("query", "lookup", { user = user })
	return if isOk then result else { error = tostring(result) }
end

local function lookUpTypedAccount()
	local typed = accountBox.Text
	if typed == "" then
		return
	end
	AdminWidgets.clearList(resultList)
	AdminWidgets.paragraph(resultList, "Looking up...", { LayoutOrder = 1 })
	render(lookUp(typed))
end

function AccountsPage.build(page: Frame)
	accountBox = AdminWidgets.textBox(page, "Username or UserId", UDim2.new(1, -190, 0, 42))
	accountBox.FocusLost:Connect(function(enterPressed)
		if enterPressed then
			lookUpTypedAccount()
		end
	end)
	Components.button({
		text = "🔎 Look up",
		color = Theme.GREEN,
		size = UDim2.fromOffset(170, 42),
		position = UDim2.new(1, 0, 0, 0),
		anchorPoint = Vector2.new(1, 0),
		parent = page,
		onClick = lookUpTypedAccount,
	})
	resultList = AdminWidgets.scrollList(page, UDim2.new(1, 0, 1, -52), UDim2.fromOffset(0, 52))
	render(nil)
end

-- Reloads the account looked up last (a failed reload keeps what is on screen).
function AccountsPage.refresh()
	if not lookedUpUserId then
		return
	end
	local isOk, result = AdminSession.request("query", "lookup", { user = tostring(lookedUpUserId) })
	if isOk then
		render(result)
	end
end

return AccountsPage
