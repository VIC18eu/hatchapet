--[[
	Client entry point: starts controllers first (state, world), then the UI.
	The zoo and the Trade Plaza start different modules (see Config.Worlds).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Worlds = require(ReplicatedStorage:WaitForChild("Shared").Config.Worlds)

local Controllers = script.Parent:WaitForChild("Controllers")
local UI = script.Parent:WaitForChild("UI")

local MAIN_WORLD_MODULES = {
	Controllers.StateController,
	Controllers.SoundController,
	Controllers.WorldController,
	Controllers.FusionController,
	Controllers.TraitEffectsController,
	Controllers.WeatherController,
	Controllers.TradeWorldController,
	Controllers.AdminController,
	UI.Notifications,
	UI.Hud,
	UI.SpinPanel,
	UI.HatchReveal,
	UI.InventoryPanel,
	UI.IndexPanel,
	UI.ShopPanel,
	UI.FusionPanel,
	UI.PotionPanel,
	UI.SpeedUpDialog,
	UI.RewardsPanels,
	UI.Tutorial,
	UI.TravelDialog,
	UI.TradePanel,
	UI.AdminPanel,
}

-- No plots, incubators, DNA or shop purchases in the Trade Plaza.
local TRADE_WORLD_MODULES = {
	Controllers.StateController,
	Controllers.SoundController,
	Controllers.WeatherController,
	Controllers.TradeWorldController,
	Controllers.AdminController,
	UI.Notifications,
	UI.TravelDialog,
	UI.Hud,
	UI.HatchReveal,
	UI.InventoryPanel,
	UI.IndexPanel,
	UI.TradePanel,
	UI.BoothPanel,
	UI.AdminPanel,
}

local START_ORDER = if Worlds.isTradeWorld() then TRADE_WORLD_MODULES else MAIN_WORLD_MODULES

-- The UI is laid out for landscape screens (UI/Layout); phones don't rotate to portrait.
-- Roblox copies StarterGui's setting into PlayerGui after this runs, so keep enforcing it.
local playerGui = game:GetService("Players").LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
local function lockLandscape()
	if playerGui.ScreenOrientation ~= Enum.ScreenOrientation.LandscapeSensor then
		playerGui.ScreenOrientation = Enum.ScreenOrientation.LandscapeSensor
	end
end
playerGui:GetPropertyChangedSignal("ScreenOrientation"):Connect(lockLandscape)
lockLandscape()

for _, moduleScript in START_ORDER do
	local module = require(moduleScript)
	local isOk, failure = pcall(module.start)
	if not isOk then
		warn(`[Client] {moduleScript.Name}.start failed: {failure}`)
	end
end
