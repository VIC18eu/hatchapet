--[[
	Top $/s leaderboards shown on the two boards in the hub:

	- Global: every player who ever played, from an OrderedDataStore. When the store is
	  unavailable (an unpublished place, or Studio without API access) the board ranks
	  this server instead and says so, so it is never blank.
	- Server: the players in this server, refreshed every few seconds.

	Global values are stored as log10(value) * 1e6 so they stay sortable integers even
	when late-game numbers exceed the int64 range OrderedDataStores accept.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local NumberFormat = require(Shared.Util.NumberFormat)

-- v2: fresh board after the rarity rework progress reset (DataService).
local GLOBAL_STORE_NAME = "Leaderboard_Income_v2"
local GLOBAL_BOARD_NAME = "LeaderboardGlobal"
local SERVER_BOARD_NAME = "LeaderboardServer"
local GLOBAL_UPDATE_INTERVAL_SECONDS = 120
local SERVER_UPDATE_INTERVAL_SECONDS = 5
local FIRST_UPDATE_DELAY_SECONDS = 3
local ROW_COUNT = 10
local LOG_SCALE = 1e6
local NAVY = Color3.fromRGB(27, 27, 58)
local GOLD = Color3.fromRGB(255, 220, 40)
local SUBTITLE_COLOR = Color3.fromRGB(150, 220, 255)

type Entry = { name: string, value: number }

type Board = {
	subtitle: TextLabel,
	rows: { TextLabel },
}

local LeaderboardService = {}

local userNameCache: { [number]: string } = {}
local globalStore: OrderedDataStore? = nil

local function getIncome(player: Player): number
	return player:GetAttribute("IncomePerSecond") or 0
end

local function encode(value: number): number
	return math.floor(math.log10(math.max(value, 0) + 1) * LOG_SCALE)
end

local function decode(stored: number): number
	return 10 ^ (stored / LOG_SCALE) - 1
end

local function getUserName(userId: number): string
	local cached = userNameCache[userId]
	if cached then
		return cached
	end
	local isOk, name = pcall(Players.GetNameFromUserIdAsync, Players, userId)
	local resolved = if isOk then name else "Player"
	userNameCache[userId] = resolved
	return resolved
end

local function buildBoardGui(part: BasePart, title: string): Board
	local surface = Instance.new("SurfaceGui")
	surface.Name = "LeaderboardGui"
	surface.Face = Enum.NormalId.Front
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.PixelsPerStud = 30
	surface.LightInfluence = 0
	surface.Parent = part

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 8)
	padding.Parent = surface

	local layout = Instance.new("UIListLayout")
	layout.Padding = UDim.new(0, 4)
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = surface

	local function addLabel(text: string, height: number, color: Color3, order: number): TextLabel
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(0.94, 0, 0, height)
		label.BackgroundTransparency = 1
		label.Font = Enum.Font.FredokaOne
		label.TextScaled = true
		label.TextColor3 = color
		label.Text = text
		label.LayoutOrder = order
		label.Parent = surface
		local stroke = Instance.new("UIStroke")
		stroke.Thickness = 3
		stroke.Color = NAVY
		stroke.Parent = label
		return label
	end

	addLabel(title, 56, GOLD, 0)
	local subtitle = addLabel("", 26, SUBTITLE_COLOR, 1)
	local rows = {}
	for rank = 1, ROW_COUNT do
		rows[rank] = addLabel(`{rank}. ---`, 32, Color3.new(1, 1, 1), rank + 1)
	end
	return { subtitle = subtitle, rows = rows }
end

local function render(board: Board, subtitle: string, entries: { Entry })
	board.subtitle.Text = subtitle
	for rank, row in board.rows do
		local entry = entries[rank]
		row.Text = if entry then `{rank}. {entry.name} - {NumberFormat.moneyPerSecond(entry.value)}` else `{rank}. ---`
	end
end

local function getServerEntries(): { Entry }
	local entries = {}
	for _, player in Players:GetPlayers() do
		table.insert(entries, { name = player.DisplayName, value = getIncome(player) })
	end
	table.sort(entries, function(first, second)
		return first.value > second.value
	end)
	return entries
end

local function saveGlobalValue(store: OrderedDataStore, player: Player)
	local income = getIncome(player)
	if income > 0 then
		pcall(store.SetAsync, store, tostring(player.UserId), encode(income))
	end
end

-- Saves current players' values, then reads the global top. Nil when the store fails.
local function getGlobalEntries(store: OrderedDataStore): { Entry }?
	for _, player in Players:GetPlayers() do
		saveGlobalValue(store, player)
	end

	local isOk, pages = pcall(store.GetSortedAsync, store, false, ROW_COUNT)
	if not isOk then
		return nil
	end
	local entries = {}
	for _, entry in pages:GetCurrentPage() do
		table.insert(entries, { name = getUserName(tonumber(entry.key) or 0), value = decode(entry.value) })
	end
	return entries
end

local function refreshServerBoard(board: Board)
	render(board, "🏠 THIS SERVER", getServerEntries())
end

local function refreshGlobalBoard(board: Board)
	local entries = globalStore and getGlobalEntries(globalStore)
	if entries then
		render(board, "🌍 ALL PLAYERS", entries)
	else
		-- The store stopped working (or never did): show this server for good.
		globalStore = nil
		render(board, "🏠 THIS SERVER (global offline)", getServerEntries())
	end
end

local function findBoardPart(hub: Instance, name: string): BasePart?
	local part = hub:FindFirstChild(name)
	return if part and part:IsA("BasePart") then part else nil
end

function LeaderboardService.start()
	local hub = workspace:WaitForChild("World"):WaitForChild("Hub")
	local globalPart = findBoardPart(hub, GLOBAL_BOARD_NAME)
	local serverPart = findBoardPart(hub, SERVER_BOARD_NAME)
	local globalBoard = globalPart and buildBoardGui(globalPart, "🌍 GLOBAL TOP $/s")
	local serverBoard = serverPart and buildBoardGui(serverPart, "⚡ SERVER TOP $/s")

	local isStoreOk, store = pcall(DataStoreService.GetOrderedDataStore, DataStoreService, GLOBAL_STORE_NAME)
	globalStore = if isStoreOk then store else nil

	-- Keep a leaving player's last $/s in the global ranking.
	Players.PlayerRemoving:Connect(function(player)
		if globalStore then
			saveGlobalValue(globalStore, player)
		end
	end)

	task.spawn(function()
		task.wait(FIRST_UPDATE_DELAY_SECONDS)
		local sinceGlobalUpdate = math.huge
		while true do
			if serverBoard then
				refreshServerBoard(serverBoard)
			end
			if globalBoard then
				-- Without a store the global board is just a server ranking, so keep it live too.
				if not globalStore or sinceGlobalUpdate >= GLOBAL_UPDATE_INTERVAL_SECONDS then
					sinceGlobalUpdate = 0
					task.spawn(refreshGlobalBoard, globalBoard)
				end
			end
			task.wait(SERVER_UPDATE_INTERVAL_SECONDS)
			sinceGlobalUpdate += SERVER_UPDATE_INTERVAL_SECONDS
		end
	end)
end

return LeaderboardService
