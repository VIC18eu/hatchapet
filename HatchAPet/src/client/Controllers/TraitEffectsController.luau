--[[
	Client visuals for pet abilities, weather mutations, piñatas and meteors
	(server: TraitService and MeteorService).

	Every client gets the "TraitEffect" event and draws it locally if it is close enough
	to see (StreamingEnabled: far pets and props may not exist here, so every lookup is
	optional). Money popups are only shown to the players who got the money.

	This module only routes each effect `kind` to its handler; the effects live in
	Controllers/TraitEffects:
	  AbilityEffects    Lightning, Stork, Fossil, Bottle, StarFall, PickupCollected, Stampede
	  MutationEffects   Stardust, Lava, LavaCooled, Freeze, Shadow, ShadowPaid
	  HubEventEffects   MeteorFall/Hit/Break/Crumble, Pinata/PinataHit/PinataBreak
	  EffectParts       parts, popups, bursts, lookups and the effects folder
	  EffectColors      every effect colour
]]

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Remotes = require(Shared.Remotes)

local EffectsFolder = script.Parent.TraitEffects
local AbilityEffects = require(EffectsFolder.AbilityEffects)
local EffectParts = require(EffectsFolder.EffectParts)
local HubEventEffects = require(EffectsFolder.HubEventEffects)
local MutationEffects = require(EffectsFolder.MutationEffects)

type EffectHandler = (payload: any, isOwner: boolean) -> ()

local localPlayer = Players.LocalPlayer

local TraitEffectsController = {}

-- Every effect kind and the handler that draws it (a kind may appear in one group only).
local function collectHandlers(): { [string]: EffectHandler }
	local handlers = {}
	for _, group in { AbilityEffects, MutationEffects, HubEventEffects } do
		for kind, handler in group do
			assert(handlers[kind] == nil, `TraitEffect kind {kind} has two handlers`)
			handlers[kind] = handler
		end
	end
	return handlers
end

local HANDLERS = collectHandlers()

local function onTraitEffect(payload)
	if type(payload) ~= "table" then
		return
	end
	local handler = HANDLERS[payload.kind]
	if handler then
		handler(payload, payload.ownerUserId == localPlayer.UserId)
	end
end

function TraitEffectsController.start()
	EffectParts.createFolder()
	Remotes.getEvent("TraitEffect").OnClientEvent:Connect(onTraitEffect)
end

return TraitEffectsController
