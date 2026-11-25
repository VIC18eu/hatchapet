--[[
	Meteor Shower event (zoo only, tuning in Config/Events METEORS).

	While the event runs, a meteor streaks down every SPAWN_INTERVAL_SECONDS (clients
	draw the fall from the "TraitEffect" event) and lands somewhere on the hub floor,
	up to MAX_ALIVE at once. Anyone can mine it with the "MeteorPrompt" prompt:
	every hit pays the miner seconds of their own income, and when the meteor breaks
	everyone who hit it gets a bonus (seconds of their own income + capped crystals).
	Meteors left when the event ends crumble away.
]]

local Workspace = game:GetService("Workspace")

local Shared = game:GetService("ReplicatedStorage").Shared
local Crystals = require(Shared.Config.Crystals)
local Events = require(Shared.Config.Events)
local NumberFormat = require(Shared.Util.NumberFormat)
local Remotes = require(Shared.Remotes)

local World = script.Parent.Parent.World
local TraitPropBuilder = require(World.TraitPropBuilder)
local WorldParts = require(World.WorldParts)

local METEORS = Events.METEORS
local TICK_SECONDS = 1
local FOLDER_NAME = "Meteors"
local PROMPT_NAME = "MeteorPrompt"
local RAY_HEIGHT = 120
local FALLBACK_FLOOR_HEIGHT = 0.5

type Meteor = {
	model: Model,
	center: Vector3,
	hitsLeft: number,
	expiresAt: number,
	lastHitAt: { [Player]: number },
	miners: { [Player]: boolean },
	label: TextLabel,
	isBroken: boolean,
}

local MeteorService = {}

local services
local random = Random.new()
local meteors: { Meteor } = {}
local folder: Folder? = nil
local nextSpawnAt = 0
local pendingLandings = 0

local function fireEffect(payload: { [string]: any })
	Remotes.getEvent("TraitEffect"):FireAllClients(payload)
end

local function pay(player: Player, amount: number): number
	local whole = math.floor(amount)
	if whole >= 1 then
		services.EconomyService.addMoney(player, whole)
	end
	return whole
end

local function getFolder(): Folder
	if not folder or not folder.Parent then
		folder = WorldParts.folder(FOLDER_NAME, Workspace)
	end
	return folder :: Folder
end

local function getHubCenter(): Vector3
	local world = Workspace:FindFirstChild("World")
	local hub = world and world:FindFirstChild("Hub")
	local floor = hub and hub:FindFirstChild("HubFloor")
	return if floor and floor:IsA("BasePart") then floor.Position else Vector3.zero
end

-- A random point of the hub ring, dropped onto whatever the map has there.
local function pickLandingPosition(): Vector3
	local center = getHubCenter()
	local angle = random:NextNumber(0, math.pi * 2)
	local distance = random:NextNumber(METEORS.LAND_MIN_RADIUS, METEORS.LAND_MAX_RADIUS)
	local flat = center + Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)

	local params = RaycastParams.new()
	local world = Workspace:FindFirstChild("World")
	if world then
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { world }
	end
	local hit = Workspace:Raycast(Vector3.new(flat.X, center.Y + RAY_HEIGHT, flat.Z), Vector3.new(0, -RAY_HEIGHT * 2, 0), params)
	return Vector3.new(flat.X, if hit then hit.Position.Y else FALLBACK_FLOOR_HEIGHT, flat.Z)
end

local function getRootPosition(player: Player): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root.Position else nil
end

local function removeMeteor(meteor: Meteor)
	local index = table.find(meteors, meteor)
	if index then
		table.remove(meteors, index)
	end
	meteor.isBroken = true
	meteor.model:Destroy()
end

local function updateLabel(meteor: Meteor)
	meteor.label.Text = `☄️ Meteor\n<font color="#FFB45A">{meteor.hitsLeft} hits left!</font>`
end

local function breakMeteor(meteor: Meteor)
	removeMeteor(meteor)
	local rewards = {}
	for miner in meteor.miners do
		if not miner.Parent or not services.DataService.get(miner) then
			continue
		end
		local income = services.EconomyService.getIncomePerSecond(miner)
		local money = pay(miner, math.max(METEORS.MINIMUM_PER_HIT * 10, income * METEORS.BREAK_INCOME_SECONDS))
		local crystals = services.CrystalService.grantCapped(miner, METEORS.BREAK_CRYSTALS, "meteor")
		rewards[tostring(miner.UserId)] = { money = money, crystals = crystals }
		local crystalText = if crystals > 0 then ` and {Crystals.format(crystals)}` else ""
		services.StateService.notify(miner, `☄️ Meteor smashed! +{NumberFormat.money(money)}{crystalText}`, "success")
	end
	fireEffect({ kind = "MeteorBreak", position = meteor.center, rewards = rewards })
end

local function hitMeteor(meteor: Meteor, miner: Player)
	if meteor.isBroken or not services.DataService.get(miner) then
		return
	end
	local now = os.clock()
	if (meteor.lastHitAt[miner] or 0) + METEORS.HIT_COOLDOWN_SECONDS > now then
		return
	end
	local position = getRootPosition(miner)
	if not position or (position - meteor.center).Magnitude > METEORS.MAX_HIT_DISTANCE + 4 then
		return
	end
	meteor.lastHitAt[miner] = now
	meteor.miners[miner] = true
	meteor.hitsLeft -= 1

	local income = services.EconomyService.getIncomePerSecond(miner)
	local amount = pay(miner, math.max(METEORS.MINIMUM_PER_HIT, income * METEORS.INCOME_SECONDS_PER_HIT))
	fireEffect({ kind = "MeteorHit", position = meteor.center, hitterUserId = miner.UserId, amount = amount })
	if meteor.hitsLeft <= 0 then
		breakMeteor(meteor)
	else
		updateLabel(meteor)
	end
end

local function landMeteor(position: Vector3)
	local model, rock = TraitPropBuilder.buildMeteor(position, getFolder())
	local prompt = WorldParts.prompt(rock:FindFirstChild("PromptAttachment") :: Attachment, {
		name = PROMPT_NAME,
		actionText = "Mine!",
		objectText = "Meteor",
		holdDuration = 0,
		maxDistance = METEORS.MAX_HIT_DISTANCE,
	})
	local label = WorldParts.billboardLabel(rock, {
		text = "",
		size = UDim2.fromScale(7, 2),
		offset = Vector3.new(0, 4.5, 0),
		maxDistance = 120,
	})
	local meteor: Meteor = {
		model = model,
		center = model:GetAttribute("Center") :: Vector3,
		hitsLeft = METEORS.HITS,
		expiresAt = os.clock() + METEORS.LIFETIME_SECONDS,
		lastHitAt = {},
		miners = {},
		label = label,
		isBroken = false,
	}
	updateLabel(meteor)
	table.insert(meteors, meteor)
	prompt.Triggered:Connect(function(miner)
		hitMeteor(meteor, miner)
	end)
end

-- Starts a meteor's fall; it lands (and can be mined) FALL_SECONDS later.
local function spawnMeteor(): boolean
	if #meteors + pendingLandings >= METEORS.MAX_ALIVE then
		return false
	end
	local position = pickLandingPosition()
	pendingLandings += 1
	fireEffect({ kind = "MeteorFall", position = position, seconds = METEORS.FALL_SECONDS })
	task.delay(METEORS.FALL_SECONDS, function()
		pendingLandings -= 1
		if MeteorService.isShowerActive() then
			landMeteor(position)
		end
	end)
	return true
end

local function clearMeteors()
	for index = #meteors, 1, -1 do
		local meteor = meteors[index]
		fireEffect({ kind = "MeteorCrumble", position = meteor.center })
		removeMeteor(meteor)
	end
end

local function tick()
	if not MeteorService.isShowerActive() then
		if #meteors > 0 then
			clearMeteors()
		end
		return
	end
	local now = os.clock()
	for index = #meteors, 1, -1 do
		if now >= meteors[index].expiresAt then
			local meteor = meteors[index]
			fireEffect({ kind = "MeteorCrumble", position = meteor.center })
			removeMeteor(meteor)
		end
	end
	if now >= nextSpawnAt then
		nextSpawnAt = now + METEORS.SPAWN_INTERVAL_SECONDS
		spawnMeteor()
	end
end

function MeteorService.isShowerActive(): boolean
	return services.EventService.getActiveEventId() == METEORS.EVENT_ID
end

function MeteorService.init(registry)
	services = registry
end

function MeteorService.start()
	task.spawn(function()
		while true do
			task.wait(TICK_SECONDS)
			local isOk, failure = pcall(tick)
			if not isOk then
				warn(`[MeteorService] {failure}`)
			end
		end
	end)
end

return MeteorService
