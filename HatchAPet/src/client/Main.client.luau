--[[
	Client entry point: starts controllers first (state, world), then the UI.
]]

local Controllers = script.Parent:WaitForChild("Controllers")
local UI = script.Parent:WaitForChild("UI")

local START_ORDER = {
	Controllers.StateController,
	Controllers.SoundController,
	Controllers.WorldController,
	Controllers.FusionController,
	Controllers.AdminController,
	UI.Notifications,
	UI.Hud,
	UI.SpinPanel,
	UI.HatchReveal,
	UI.InventoryPanel,
	UI.IndexPanel,
	UI.ShopPanel,
	UI.FusionPanel,
	UI.RewardsPanels,
	UI.Tutorial,
	UI.AdminPanel,
}

for _, moduleScript in START_ORDER do
	local module = require(moduleScript)
	local isOk, failure = pcall(module.start)
	if not isOk then
		warn(`[Client] {moduleScript.Name}.start failed: {failure}`)
	end
end
