--[[
	Progress actions: luck, pen size, incubators, fusions, pet abilities, passes, daily, quests, tutorial.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Products = require(Shared.Config.Products)

local ActionHelpers = require(script.Parent.ActionHelpers)

local Handlers: { [string]: ActionHelpers.Handler } = {}

Handlers.setLuck = function(context)
	local target = context.target :: Player
	local data = context.services.DataService.get(target)
	if not data then
		return false, "Player data not loaded"
	end
	data.luckLevel = context.args.level
	context.services.StateService.markDirty(target)
	return true, `Set {target.Name}'s luck to level {context.args.level}`
end

Handlers.setPenCapacity = function(context)
	local target = context.target :: Player
	context.services.PenService.setCapacity(target, context.args.capacity)
	return true, `Set {target.Name}'s pen to {context.args.capacity} slots`
end

Handlers.unlockIncubators = function(context)
	local target = context.target :: Player
	context.services.IncubatorService.unlockAll(target)
	return true, `Unlocked every incubator for {target.Name}`
end

Handlers.finishIncubators = function(context)
	local target = context.target :: Player
	local finishedCount = context.services.IncubatorService.finishAll(target)
	return true, `{finishedCount} incubator(s) ready for {target.Name}`
end

Handlers.finishFusion = function(context)
	local target = context.target :: Player
	if not context.services.FusionService.finishNow(target) then
		return false, `{target.Name} has no fusion running`
	end
	return true, `{target.Name}'s fusions are ready to collect`
end

Handlers.triggerTraits = function(context)
	local target = context.target :: Player
	local activatedCount = context.services.TraitService.triggerAll(target)
	if activatedCount == 0 then
		return false, `{target.Name} has no pen pet with an ability or a weather mutation`
	end
	return true, `Triggered {activatedCount} pet abilit{if activatedCount == 1 then "y" else "ies"} for {target.Name}`
end

Handlers.unlockFusionSlots = function(context)
	local target = context.target :: Player
	context.services.FusionService.unlockAllSlots(target)
	return true, `Unlocked every fusion slot for {target.Name}`
end

Handlers.grantPass = function(context)
	local target = context.target :: Player
	context.services.MonetizationService.setSessionPass(target, context.args.passKey, true)
	local gamePass = Products.GamePassesByKey[context.args.passKey]
	ActionHelpers.notify(context, target, `An admin gave you {gamePass.displayName} for this session!`, "success")
	return true, `Granted {gamePass.displayName} to {target.Name} (this session)`
end

Handlers.revokePass = function(context)
	local target = context.target :: Player
	context.services.MonetizationService.setSessionPass(target, context.args.passKey, false)
	return true, `Revoked {Products.GamePassesByKey[context.args.passKey].displayName} from {target.Name} (this session)`
end

Handlers.resetDaily = function(context)
	local target = context.target :: Player
	context.services.RewardService.resetDaily(target)
	return true, `{target.Name} can claim the daily reward again`
end

Handlers.resetQuests = function(context)
	local target = context.target :: Player
	context.services.QuestService.reroll(target)
	return true, `New quests for {target.Name}`
end

Handlers.setTutorial = function(context)
	local target = context.target :: Player
	local data = context.services.DataService.get(target)
	if not data then
		return false, "Player data not loaded"
	end
	data.tutorialCompleted = context.args.completed
	context.services.StateService.markDirty(target)
	return true, `Tutorial {if context.args.completed then "completed" else "reset (rejoin to replay)"} for {target.Name}`
end

return Handlers
