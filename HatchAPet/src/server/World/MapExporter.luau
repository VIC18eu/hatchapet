--[[
	Edit-mode tool: builds the map from code and leaves it in the place so it can be
	seen, moved and decorated in Studio. Once saved, the game uses that map instead of
	building its own (see WorldBuilder.build and PlotBuilder.adopt).

	Run from the Studio command bar (Edit mode):
		require(game.ServerScriptService.Server.World.MapExporter).generate()

	To start over from code, pass `true` to replace the current map:
		require(game.ServerScriptService.Server.World.MapExporter).generate(true)

	In the Trade Plaza place, save its map the same way:
		require(game.ServerScriptService.Server.World.MapExporter).generateTradeWorld()

	What stays code-driven at runtime: the pen fence and floor (they resize with the
	player's pen), the text on signs and billboards, and the lighting.
]]

local RunService = game:GetService("RunService")

local PlotBuilder = require(script.Parent.PlotBuilder)
local PlotLayout = require(script.Parent.PlotLayout)
local TradeWorldBuilder = require(script.Parent.TradeWorldBuilder)
local WorldBuilder = require(script.Parent.WorldBuilder)

local PLOTS_FOLDER_NAME = "Plots"

local MapExporter = {}

function MapExporter.generate(shouldReplace: boolean?): string
	assert(not RunService:IsRunning(), "MapExporter only runs in Edit mode (stop Play first).")

	local existingWorld = workspace:FindFirstChild(WorldBuilder.FOLDER_NAME)
	local existingPlots = workspace:FindFirstChild(PLOTS_FOLDER_NAME)
	if (existingWorld or existingPlots) and not shouldReplace then
		return "A map is already saved in this place. Call generate(true) to replace it."
	end
	if existingWorld then
		existingWorld:Destroy()
	end
	if existingPlots then
		existingPlots:Destroy()
	end

	WorldBuilder.buildMap()
	local plotsFolder = Instance.new("Folder")
	plotsFolder.Name = PLOTS_FOLDER_NAME
	plotsFolder.Parent = workspace
	for plotIndex = 1, PlotLayout.PLOT_COUNT do
		PlotBuilder.build(plotIndex, plotsFolder)
	end
	return `Map saved into Workspace ({PlotLayout.PLOT_COUNT} plots). Save the place to keep it.`
end

function MapExporter.generateTradeWorld(shouldReplace: boolean?): string
	assert(not RunService:IsRunning(), "MapExporter only runs in Edit mode (stop Play first).")
	local existing = workspace:FindFirstChild(TradeWorldBuilder.FOLDER_NAME)
	if existing and not shouldReplace then
		return "A Trade Plaza map is already saved here. Call generateTradeWorld(true) to replace it."
	end
	if existing then
		existing:Destroy()
	end
	TradeWorldBuilder.build()
	return "Trade Plaza saved into Workspace. Save the place to keep it."
end

return table.freeze(MapExporter)
