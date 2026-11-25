--[[
	The Trade Plaza world: builds the map (or uses the one saved in the place) and sets
	up characters. Runs only in the Trade Plaza (see Main.server).

	In the Studio preview (workspace attribute PreviewTradeWorld on the main place) the
	zoo map is removed for that play session only, so the plaza can be tested on its own.
]]

local World = script.Parent.Parent.World
local TradeWorldBuilder = require(World.TradeWorldBuilder)
local WorldBuilder = require(World.WorldBuilder)

local ZOO_MAP_NAMES = { "World", "Plots" }

local TradeWorldService = {}

local services
local world: Folder
local characterConnections: { [Player]: RBXScriptConnection } = {}

local function removeZooMap()
	for _, name in ZOO_MAP_NAMES do
		local zooMap = workspace:FindFirstChild(name)
		if zooMap then
			zooMap:Destroy()
		end
	end
end

-- Same speed as the zoo (Economy.CHARACTER_WALK_SPEED, faster with Fast Feet).
local function onCharacterAdded(player: Player, character: Model)
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if humanoid then
		humanoid.WalkSpeed = services.MonetizationService.getWalkSpeed(player)
	end
end

function TradeWorldService.init(registry)
	services = registry
	removeZooMap()
	WorldBuilder.applyLighting()
	local saved = workspace:FindFirstChild(TradeWorldBuilder.FOLDER_NAME)
	world = if saved and saved:IsA("Folder") then saved else TradeWorldBuilder.build()
end

function TradeWorldService.loadPlayer(player: Player)
	characterConnections[player] = player.CharacterAdded:Connect(function(character)
		onCharacterAdded(player, character)
	end)
	if player.Character then
		task.spawn(onCharacterAdded, player, player.Character)
	end
end

function TradeWorldService.unloadPlayer(player: Player)
	local connection = characterConnections[player]
	if connection then
		connection:Disconnect()
		characterConnections[player] = nil
	end
end

-- Every booth model of the plaza, ordered by BoothId.
function TradeWorldService.getBoothModels(): { Model }
	local folder = world:FindFirstChild(TradeWorldBuilder.BOOTHS_FOLDER_NAME)
	local booths = {}
	for _, booth in (if folder then folder:GetChildren() else {}) do
		if booth:IsA("Model") and booth:GetAttribute("BoothId") then
			table.insert(booths, booth)
		end
	end
	table.sort(booths, function(first, second)
		return first:GetAttribute("BoothId") < second:GetAttribute("BoothId")
	end)
	return booths
end

return TradeWorldService
