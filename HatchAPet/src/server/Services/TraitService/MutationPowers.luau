--[[
	MutationPowers: what weather mutations do in the pen (Config/Traits MUTATIONS).

	  Electrified - lightning pays a few seconds of the pet's income on the spot
	  Astral      - drops stardust (crystals; money once today's crystal cap is reached)
	  Molten      - drips lava that cools into a gold nugget (money)
	  Shadow      - a shadow copy of another pen pet earns that pet's income for a while

	Each power gets the pet and its MUTATIONS config entry, and returns true when it
	actually did something. Frozen works differently (it banks money), see FrozenBanks.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Crystals = require(Shared.Config.Crystals)
local NumberFormat = require(Shared.Util.NumberFormat)
local PetInfo = require(Shared.PetInfo)

local TraitPropBuilder = require(script.Parent.Parent.Parent.World.TraitPropBuilder)
local PlotDrops = require(script.Parent.PlotDrops)
local TraitContext = require(script.Parent.TraitContext)

local GOLD_TEXT_COLOR = Color3.fromRGB(255, 215, 70)
local STARDUST_TEXT_COLOR = Color3.fromRGB(190, 180, 255)

local MutationPowers = {}

-- Electrified -------------------------------------------------------------------------------

function MutationPowers.strikeLightning(player: Player, pet, config): boolean
	local amount = TraitContext.pay(player, TraitContext.getPetIncome(player, pet) * config.INCOME_SECONDS)
	TraitContext.fireEffect({ kind = "Lightning", ownerUserId = player.UserId, uid = pet.uid, amount = amount })
	return true
end

-- Astral --------------------------------------------------------------------------------------

function MutationPowers.dropStardust(player: Player, pet, config): boolean
	local drops = PlotDrops.get(player)
	local position = TraitContext.getRandomPenPosition(player)
	if not drops or not position or not PlotDrops.hasRoomForPickup(drops) then
		return false
	end
	local fallbackMoney = TraitContext.getPetIncome(player, pet) * config.FALLBACK_INCOME_SECONDS
	local model, touchBox = TraitPropBuilder.buildStardust(position, drops.folder)
	PlotDrops.addPickup(player, drops, model, touchBox, position, {
		labelText = "✨ Stardust",
		labelColor = STARDUST_TEXT_COLOR,
	}, function(owner)
		local granted = TraitContext.grantCrystals(owner, config.CRYSTALS)
		if granted > 0 then
			return { text = `+{Crystals.format(granted)} ✨`, tone = "crystal" }
		end
		return { text = `+{NumberFormat.money(TraitContext.pay(owner, fallbackMoney))} ✨`, tone = "money" }
	end)
	TraitContext.fireEffect({ kind = "Stardust", ownerUserId = player.UserId, uid = pet.uid, position = position })
	return true
end

-- Molten ----------------------------------------------------------------------------------------

function MutationPowers.dripLava(player: Player, pet, config): boolean
	local drops = PlotDrops.get(player)
	local position = TraitContext.getRandomPenPosition(player)
	if not drops or not position or not PlotDrops.hasRoomForPickup(drops) then
		return false
	end
	local amount = TraitContext.getPetIncome(player, pet) * config.INCOME_SECONDS
	local puddle = TraitPropBuilder.buildLavaPuddle(position, drops.folder)
	TraitContext.fireEffect({ kind = "Lava", ownerUserId = player.UserId, uid = pet.uid, position = position })

	task.delay(config.COOL_SECONDS, function()
		puddle:Destroy()
		if not PlotDrops.isStillCurrent(player, drops) or not PlotDrops.hasRoomForPickup(drops) then
			return
		end
		local model, touchBox = TraitPropBuilder.buildNugget(position, drops.folder)
		PlotDrops.addPickup(player, drops, model, touchBox, position, {
			labelText = `🌋 {NumberFormat.money(amount)}`,
			labelColor = GOLD_TEXT_COLOR,
		}, function(owner)
			return { text = `+{NumberFormat.money(TraitContext.pay(owner, amount))} 🌋`, tone = "gold" }
		end)
		TraitContext.fireEffect({ kind = "LavaCooled", ownerUserId = player.UserId, position = position })
	end)
	return true
end

-- Shadow ----------------------------------------------------------------------------------------

-- Another random pen pet to copy (the pet itself when it is alone in the pen).
local function pickShadowTarget(data, pet): string
	local candidates = {}
	for uid, other in data.pets do
		if other.isInPen and uid ~= pet.uid then
			table.insert(candidates, uid)
		end
	end
	if #candidates == 0 then
		return pet.uid
	end
	return candidates[TraitContext.random:NextInteger(1, #candidates)]
end

-- When the shadow fades it pays the income of the pet it copied.
local function payShadow(player: Player, pet, targetUid: string, seconds: number)
	local data = TraitContext.services.DataService.get(player)
	-- The copied pet may have been sold or traded meanwhile.
	local target = data and data.pets[targetUid]
	if not target then
		return
	end
	local amount = TraitContext.pay(player, TraitContext.getPetIncome(player, target) * seconds)
	TraitContext.fireEffect({ kind = "ShadowPaid", ownerUserId = player.UserId, uid = pet.uid, targetUid = targetUid, amount = amount })
end

function MutationPowers.summonShadow(player: Player, pet, config): boolean
	local data = TraitContext.services.DataService.get(player)
	local drops = PlotDrops.get(player)
	if not data or not drops or drops.activeShadows[pet.uid] then
		return false
	end
	local targetUid = pickShadowTarget(data, pet)
	local targetName = PetInfo.getDisplayName(data.pets[targetUid])

	drops.activeShadows[pet.uid] = true
	TraitContext.fireEffect({ kind = "Shadow", ownerUserId = player.UserId, uid = pet.uid, targetUid = targetUid, seconds = config.SECONDS })
	TraitContext.notify(player, `🌑 {PetInfo.getDisplayName(pet)} summoned a shadow {targetName}!`, "info")

	task.delay(config.SECONDS, function()
		if not PlotDrops.isStillCurrent(player, drops) then
			return
		end
		drops.activeShadows[pet.uid] = nil
		payShadow(player, pet, targetUid, config.SECONDS)
	end)
	return true
end

return MutationPowers
