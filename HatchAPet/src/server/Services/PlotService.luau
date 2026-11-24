--[[
	Builds the world and the six plots (or uses the ones saved in the place, see
	MapExporter), assigns a plot to each joining player and keeps their character
	spawning on it.
]]

local Economy = require(game:GetService("ReplicatedStorage").Shared.Config.Economy)
local World = script.Parent.Parent.World
local PlotBuilder = require(World.PlotBuilder)
local PlotLayout = require(World.PlotLayout)
local WorldBuilder = require(World.WorldBuilder)

local PLOTS_FOLDER_NAME = "Plots"
local CHARACTER_SPAWN_DELAY = 0.1
-- Twice Roblox's default (16): plots are big, so walking at normal speed feels slow.
local CHARACTER_WALK_SPEED = 32

local PlotService = {}

local services
local plots: { PlotBuilder.Plot } = {}
local plotOwners: { [number]: Player } = {}
local playerPlots: { [Player]: PlotBuilder.Plot } = {}
local characterConnections: { [Player]: RBXScriptConnection } = {}

local function teleportToPlot(player: Player, character: Model)
	local plot = playerPlots[player]
	if not plot then
		return
	end
	local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
	if humanoid then
		humanoid.WalkSpeed = CHARACTER_WALK_SPEED
	end
	local rootPart = character:WaitForChild("HumanoidRootPart", 10)
	if rootPart and player.Parent then
		task.wait(CHARACTER_SPAWN_DELAY)
		character:PivotTo(plot.spawnCFrame)
	end
end

-- Uses the plot saved in the place when it is complete, otherwise builds it from code.
local function getOrBuildPlot(plotIndex: number, plotsFolder: Folder): PlotBuilder.Plot
	local savedModel = plotsFolder:FindFirstChild(`Plot{plotIndex}`)
	if savedModel and savedModel:IsA("Model") then
		local plot, missingPiece = PlotBuilder.adopt(savedModel, plotIndex)
		if plot then
			return plot
		end
		warn(`[PlotService] Saved Plot{plotIndex} is missing "{missingPiece}"; rebuilding it from code.`)
		savedModel:Destroy()
	end
	return PlotBuilder.build(plotIndex, plotsFolder)
end

function PlotService.init(registry)
	services = registry
	WorldBuilder.build()
	local plotsFolder = workspace:FindFirstChild(PLOTS_FOLDER_NAME)
	if not plotsFolder or not plotsFolder:IsA("Folder") then
		plotsFolder = Instance.new("Folder")
		plotsFolder.Name = PLOTS_FOLDER_NAME
		plotsFolder.Parent = workspace
	end
	for plotIndex = 1, PlotLayout.PLOT_COUNT do
		plots[plotIndex] = getOrBuildPlot(plotIndex, plotsFolder :: Folder)
	end
end

function PlotService.loadPlayer(player: Player)
	local freePlot
	for _, plot in plots do
		if not plotOwners[plot.index] then
			freePlot = plot
			break
		end
	end
	if not freePlot then
		player:Kick("This server is full, please join another one!")
		return
	end

	plotOwners[freePlot.index] = player
	playerPlots[player] = freePlot
	freePlot.model:SetAttribute("OwnerUserId", player.UserId)
	freePlot.ownerLabel.Text = `{player.DisplayName}'s Zoo`

	local data = services.DataService.get(player)
	PlotBuilder.rebuildPen(freePlot, data.penCapacity)

	characterConnections[player] = player.CharacterAdded:Connect(function(character)
		teleportToPlot(player, character)
	end)
	if player.Character then
		task.spawn(teleportToPlot, player, player.Character)
	end
end

function PlotService.unloadPlayer(player: Player)
	local plot = playerPlots[player]
	if characterConnections[player] then
		characterConnections[player]:Disconnect()
		characterConnections[player] = nil
	end
	if not plot then
		return
	end
	plot.petsFolder:ClearAllChildren()
	plot.model:SetAttribute("OwnerUserId", 0)
	plot.ownerLabel.Text = "Empty Plot"
	plot.collectLabel.Text = "$0"
	PlotBuilder.rebuildPen(plot, Economy.PEN_START_CAPACITY)
	plotOwners[plot.index] = nil
	playerPlots[player] = nil
end

function PlotService.getPlot(player: Player): PlotBuilder.Plot?
	return playerPlots[player]
end

function PlotService.getOwner(plot: PlotBuilder.Plot): Player?
	return plotOwners[plot.index]
end

function PlotService.getAllPlots(): { PlotBuilder.Plot }
	return plots
end

function PlotService.rebuildPen(player: Player, capacity: number)
	local plot = playerPlots[player]
	if plot then
		PlotBuilder.rebuildPen(plot, capacity)
	end
end

return PlotService
