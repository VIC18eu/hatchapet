--[[
	PlotDrops: everything pet abilities leave lying in a player's pen.

	Each player gets a "TraitDrops" folder in their plot holding:
	  - pickups (fossils, bottles, stars, stardust, nuggets, ice blocks): they sit in the
	    pen until the owner walks into them or they expire;
	  - piñatas (see Pinatas);
	  - Frozen ice blocks (see FrozenBanks), which are pickups that never expire.

	The folder and everything in it is removed when the owner leaves.
]]

local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Traits = require(Shared.Config.Traits)

local WorldParts = require(script.Parent.Parent.Parent.World.WorldParts)
local TraitContext = require(script.Parent.TraitContext)

local FOLDER_NAME = "TraitDrops"
local PICKUP = Traits.PICKUP

-- What a pickup gave, for the popup on the owner's screen.
export type PickupResult = { text: string, tone: string }

export type Pickup = {
	model: Model,
	position: Vector3,
	expiresAt: number,
	isCollected: boolean,
	-- Ice blocks don't take room from the other pickups.
	countsTowardCap: boolean,
	collect: (owner: Player) -> PickupResult,
}

export type PickupOptions = {
	labelText: string?,
	labelColor: Color3?,
	lifetime: number?,
	countsTowardCap: boolean?,
}

export type Pinata = {
	model: Model,
	center: Vector3,
	petUid: string,
	petName: string,
	ownerAmountPerHit: number,
	breakBonus: number,
	hitsLeft: number,
	expiresAt: number,
	lastHitAt: { [Player]: number },
	label: TextLabel,
	isBroken: boolean,
}

-- One per Frozen pen pet: its current ice block (or the time the next one freezes).
export type FrozenBank = {
	pickup: Pickup?,
	label: TextLabel?,
	startedAt: number,
	refreezeAt: number,
}

export type Drops = {
	folder: Folder,
	pickups: { Pickup },
	pinatas: { Pinata },
	frozenBanks: { [string]: FrozenBank },
	-- Shadow pets whose clone is still out (one clone per pet at a time).
	activeShadows: { [string]: boolean },
}

local PlotDrops = {}

local dropsByPlayer: { [Player]: Drops } = {}

-- The player's drops, created on first use. Nil when the player has no plot.
function PlotDrops.get(player: Player): Drops?
	local existing = dropsByPlayer[player]
	if existing and existing.folder.Parent then
		return existing
	end
	local plot = TraitContext.services.PlotService.getPlot(player)
	if not plot then
		return nil
	end
	local folder = plot.model:FindFirstChild(FOLDER_NAME) :: Folder?
	if folder then
		folder:ClearAllChildren()
	else
		folder = WorldParts.folder(FOLDER_NAME, plot.model)
	end
	local drops: Drops = {
		folder = folder :: Folder,
		pickups = {},
		pinatas = {},
		frozenBanks = {},
		activeShadows = {},
	}
	dropsByPlayer[player] = drops
	return drops
end

-- The player's drops if they already exist (never creates them).
function PlotDrops.find(player: Player): Drops?
	return dropsByPlayer[player]
end

-- False once the player left (or their drops were rebuilt) after `drops` was taken.
function PlotDrops.isStillCurrent(player: Player, drops: Drops): boolean
	return dropsByPlayer[player] == drops
end

function PlotDrops.release(player: Player)
	local drops = dropsByPlayer[player]
	dropsByPlayer[player] = nil
	if drops then
		drops.folder:Destroy()
	end
end

-- Pickups ---------------------------------------------------------------------------------

function PlotDrops.hasRoomForPickup(drops: Drops?): boolean
	if not drops then
		return false
	end
	local count = 0
	for _, pickup in drops.pickups do
		if pickup.countsTowardCap then
			count += 1
		end
	end
	return count < PICKUP.MAX_PER_PLOT
end

function PlotDrops.removePickup(drops: Drops, pickup: Pickup)
	local index = table.find(drops.pickups, pickup)
	if index then
		table.remove(drops.pickups, index)
	end
	pickup.model:Destroy()
end

local function collectPickup(owner: Player, pickup: Pickup)
	local drops = dropsByPlayer[owner]
	if pickup.isCollected or not drops then
		return
	end
	pickup.isCollected = true
	PlotDrops.removePickup(drops, pickup)
	local result = pickup.collect(owner)
	TraitContext.fireEffect({
		kind = "PickupCollected",
		ownerUserId = owner.UserId,
		position = pickup.position,
		text = result.text,
		tone = result.tone,
	})
end

local function addLabel(model: Model, options: PickupOptions): TextLabel?
	if not options.labelText then
		return nil
	end
	return WorldParts.billboardLabel(model.PrimaryPart :: BasePart, {
		text = options.labelText,
		size = UDim2.fromScale(5, 1.3),
		offset = Vector3.new(0, 2.2, 0),
		textColor = options.labelColor or Color3.new(1, 1, 1),
		maxDistance = 70,
	})
end

--[[
	Registers a built pickup prop: it gets an optional billboard, and `collect` runs
	(once) when the owner touches `touchBox`. Returns the pickup and its label.
]]
function PlotDrops.addPickup(
	owner: Player,
	drops: Drops,
	model: Model,
	touchBox: BasePart,
	position: Vector3,
	options: PickupOptions,
	collect: (Player) -> PickupResult
): (Pickup, TextLabel?)
	local pickup: Pickup = {
		model = model,
		position = position,
		expiresAt = os.clock() + (options.lifetime or PICKUP.LIFETIME_SECONDS),
		isCollected = false,
		countsTowardCap = options.countsTowardCap ~= false,
		collect = collect,
	}
	table.insert(drops.pickups, pickup)
	touchBox.Touched:Connect(function(hit)
		local character = hit:FindFirstAncestorOfClass("Model")
		if character and Players:GetPlayerFromCharacter(character) == owner then
			collectPickup(owner, pickup)
		end
	end)
	return pickup, addLabel(model, options)
end

function PlotDrops.expirePickups(drops: Drops)
	local now = os.clock()
	for index = #drops.pickups, 1, -1 do
		local pickup = drops.pickups[index]
		if now >= pickup.expiresAt then
			PlotDrops.removePickup(drops, pickup)
		end
	end
end

return PlotDrops
