--[[
	What each admin action does. AdminService has already checked the role, the
	arguments (typed by AdminParse) and, for player actions, that `target` is in the
	server and below the admin's rank.

	Each handler gets a context and returns (isSuccess, message for the admin).
]]

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local AdminConfig = require(Shared.Config.Admin)
local Economy = require(Shared.Config.Economy)
local Events = require(Shared.Config.Events)
local Modifiers = require(Shared.Config.Modifiers)
local NumberFormat = require(Shared.Util.NumberFormat)
local PetMath = require(Shared.PetMath)
local PetInfo = require(Shared.PetInfo)
local Pets = require(Shared.Config.Pets)
local Products = require(Shared.Config.Products)
local Rarities = require(Shared.Config.Rarities)

-- Longest a "permanent" event or boost runs (an admin can always stop it earlier).
local MAX_TIMED_SECONDS = 24 * 3600
local BRING_DISTANCE = 4
local DEFAULT_WALK_SPEED = 32
local DEFAULT_JUMP_POWER = 50
local TOP_PETS_SHOWN = 8

export type Context = {
	admin: Player,
	target: Player?,
	args: { [string]: any },
	services: any,
	adminService: any,
}

type Handler = (context: Context) -> (boolean, string)

local AdminActions = {}

-- Helpers --------------------------------------------------------------------

local function getHumanoid(player: Player): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function getRoot(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function describeDuration(seconds: number): string
	return if seconds == 0 then "permanently" else `for {NumberFormat.duration(seconds)}`
end

local function cappedDuration(seconds: number): number
	return if seconds == 0 then MAX_TIMED_SECONDS else math.min(seconds, MAX_TIMED_SECONDS)
end

local function notify(context: Context, player: Player, message: string, kind: string?)
	context.services.StateService.notify(player, message, kind or "info")
end

-- Hides or shows every visible piece of a character (and its name tag).
local function setCharacterVisible(player: Player, isVisible: boolean)
	local character = player.Character
	if not character then
		return
	end
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") or descendant:IsA("Decal") then
			if isVisible then
				local original = descendant:GetAttribute("AdminOriginalTransparency")
				if original ~= nil then
					descendant.Transparency = original
					descendant:SetAttribute("AdminOriginalTransparency", nil)
				end
			elseif descendant:GetAttribute("AdminOriginalTransparency") == nil then
				descendant:SetAttribute("AdminOriginalTransparency", descendant.Transparency)
				descendant.Transparency = 1
			end
		end
	end
	local humanoid = getHumanoid(player)
	if humanoid then
		humanoid.DisplayDistanceType = if isVisible then Enum.HumanoidDisplayDistanceType.Viewer else Enum.HumanoidDisplayDistanceType.None
	end
end

local function createPetRecord(petId: string, weight: number, modifiers: { [string]: boolean })
	return {
		uid = HttpService:GenerateGUID(false),
		petId = petId,
		weight = math.floor(weight * 100 + 0.5) / 100,
		modifiers = modifiers,
		isInPen = false,
		hatchedAt = os.time(),
	}
end

local function markDiscovered(data, pet)
	local discovered = data.discovered[pet.petId] or {}
	discovered.Base = true
	for modifierId in pet.modifiers do
		discovered[modifierId] = true
	end
	data.discovered[pet.petId] = discovered
end

local function countKeys(dictionary): number
	local count = 0
	for _ in dictionary do
		count += 1
	end
	return count
end

-- Handlers -------------------------------------------------------------------

local HANDLERS: { [string]: Handler } = {}

-- Moderation

HANDLERS.kick = function(context)
	local target = context.target :: Player
	target:Kick(`You were kicked by an admin.\nReason: {context.args.reason}`)
	return true, `Kicked {target.Name}`
end

HANDLERS.warn = function(context)
	local target = context.target :: Player
	context.adminService.sendToClient(target, { type = "warn", message = context.args.message, from = context.admin.DisplayName })
	return true, `Warned {target.Name}`
end

HANDLERS.mute = function(context)
	local target = context.target :: Player
	context.adminService.mute(target.UserId, context.args.duration)
	notify(context, target, `You were muted {describeDuration(context.args.duration)}.`, "error")
	return true, `Muted {target.Name} {describeDuration(context.args.duration)}`
end

HANDLERS.unmute = function(context)
	local target = context.target :: Player
	context.adminService.unmute(target.UserId)
	notify(context, target, "You can chat again.", "success")
	return true, `Unmuted {target.Name}`
end

local function checkBanDuration(context: Context, duration: number): string?
	local isModerator = context.adminService.getLevel(context.admin) < AdminConfig.getLevel("Admin")
	if isModerator and (duration == 0 or duration > AdminConfig.MODERATOR_MAX_BAN_SECONDS) then
		return `Moderators can ban for at most {NumberFormat.duration(AdminConfig.MODERATOR_MAX_BAN_SECONDS)}`
	end
	return nil
end

HANDLERS.ban = function(context)
	local target = context.target :: Player
	local limitError = checkBanDuration(context, context.args.duration)
	if limitError then
		return false, limitError
	end
	local isOk, failure = context.adminService.ban(context.admin, target.UserId, target.Name, context.args.duration, context.args.reason)
	if not isOk then
		return false, `Ban failed: {failure}`
	end
	return true, `Banned {target.Name} {describeDuration(context.args.duration)}`
end

-- Character

HANDLERS.teleportTo = function(context)
	local adminRoot, targetRoot = getRoot(context.admin), getRoot(context.target :: Player)
	if not adminRoot or not targetRoot then
		return false, "Both characters must be spawned"
	end
	(context.admin.Character :: Model):PivotTo(targetRoot.CFrame * CFrame.new(0, 0, BRING_DISTANCE))
	return true, `Teleported to {(context.target :: Player).Name}`
end

HANDLERS.bring = function(context)
	local target = context.target :: Player
	local adminRoot, targetRoot = getRoot(context.admin), getRoot(target)
	if not adminRoot or not targetRoot then
		return false, "Both characters must be spawned"
	end
	(target.Character :: Model):PivotTo(adminRoot.CFrame * CFrame.new(0, 0, -BRING_DISTANCE))
	return true, `Brought {target.Name}`
end

HANDLERS.sendHome = function(context)
	local target = context.target :: Player
	local plot = context.services.PlotService.getPlot(target)
	if not plot or not target.Character then
		return false, "Player has no plot or character"
	end
	target.Character:PivotTo(plot.spawnCFrame)
	return true, `Sent {target.Name} to their plot`
end

HANDLERS.freeze = function(context)
	local target = context.target :: Player
	local root = getRoot(target)
	if not root then
		return false, "Character not spawned"
	end
	root.Anchored = context.args.enabled
	return true, `{if context.args.enabled then "Froze" else "Unfroze"} {target.Name}`
end

HANDLERS.respawn = function(context)
	local target = context.target :: Player
	target:LoadCharacter()
	return true, `Respawned {target.Name}`
end

HANDLERS.heal = function(context)
	local humanoid = getHumanoid(context.target :: Player)
	if not humanoid then
		return false, "Character not spawned"
	end
	humanoid.Health = humanoid.MaxHealth
	return true, `Healed {(context.target :: Player).Name}`
end

HANDLERS.kill = function(context)
	local humanoid = getHumanoid(context.target :: Player)
	if not humanoid then
		return false, "Character not spawned"
	end
	local forceField = humanoid.Parent and humanoid.Parent:FindFirstChild("AdminGodField")
	if forceField then
		forceField:Destroy()
	end
	humanoid.Health = 0
	return true, `Killed {(context.target :: Player).Name}`
end

HANDLERS.god = function(context)
	local target = context.target :: Player
	local humanoid = getHumanoid(target)
	local character = target.Character
	if not humanoid or not character then
		return false, "Character not spawned"
	end
	local existing = character:FindFirstChild("AdminGodField")
	if context.args.enabled then
		if not existing then
			local forceField = Instance.new("ForceField")
			forceField.Name = "AdminGodField"
			forceField.Visible = false
			forceField.Parent = character
		end
		humanoid.Health = humanoid.MaxHealth
	elseif existing then
		existing:Destroy()
	end
	return true, `God mode {if context.args.enabled then "on" else "off"} for {target.Name}`
end

HANDLERS.speed = function(context)
	local humanoid = getHumanoid(context.target :: Player)
	if not humanoid then
		return false, "Character not spawned"
	end
	humanoid.WalkSpeed = context.args.value
	return true, `Walk speed {context.args.value} for {(context.target :: Player).Name} (normal: {DEFAULT_WALK_SPEED})`
end

HANDLERS.jump = function(context)
	local humanoid = getHumanoid(context.target :: Player)
	if not humanoid then
		return false, "Character not spawned"
	end
	humanoid.UseJumpPower = true
	humanoid.JumpPower = context.args.value
	return true, `Jump power {context.args.value} for {(context.target :: Player).Name} (normal: {DEFAULT_JUMP_POWER})`
end

-- Fly and noclip run on the target's client (it owns its character's physics);
-- AdminController watches these attributes.
HANDLERS.fly = function(context)
	local target = context.target :: Player
	target:SetAttribute("AdminFly", context.args.enabled)
	return true, `Fly {if context.args.enabled then "on" else "off"} for {target.Name}`
end

HANDLERS.noclip = function(context)
	local target = context.target :: Player
	target:SetAttribute("AdminNoclip", context.args.enabled)
	return true, `Noclip {if context.args.enabled then "on" else "off"} for {target.Name}`
end

HANDLERS.invisible = function(context)
	local target = context.target :: Player
	setCharacterVisible(target, not context.args.enabled)
	return true, `{if context.args.enabled then "Hid" else "Showed"} {target.Name}`
end

-- Economy

HANDLERS.giveMoney = function(context)
	local target = context.target :: Player
	context.services.EconomyService.addMoney(target, context.args.amount)
	notify(context, target, `An admin gave you {NumberFormat.money(context.args.amount)}!`, "success")
	return true, `Gave {NumberFormat.money(context.args.amount)} to {target.Name}`
end

HANDLERS.setMoney = function(context)
	local target = context.target :: Player
	context.services.EconomyService.setMoney(target, context.args.amount)
	return true, `Set {target.Name}'s money to {NumberFormat.money(context.args.amount)}`
end

HANDLERS.giveCrystals = function(context)
	local target = context.target :: Player
	local amount = math.floor(context.args.amount)
	context.services.CrystalService.add(target, amount, "admin")
	notify(context, target, `An admin gave you 💎 {amount}!`, "success")
	return true, `Gave 💎 {amount} to {target.Name}`
end

HANDLERS.setCrystals = function(context)
	local target = context.target :: Player
	context.services.CrystalService.set(target, context.args.amount)
	return true, `Set {target.Name}'s crystals to 💎 {math.floor(context.args.amount)}`
end

HANDLERS.collectPen = function(context)
	local target = context.target :: Player
	context.services.EconomyService.collectPen(target)
	return true, `Collected {target.Name}'s pen`
end

-- Pets & DNA

HANDLERS.giveDna = function(context)
	local target = context.target :: Player
	if not context.services.DnaService.grantDna(target, context.args.petId) then
		return false, "Could not give that DNA"
	end
	local species = Pets.get(context.args.petId)
	notify(context, target, `An admin gave you {species.displayName} DNA!`, "rare")
	return true, `Gave {species.displayName} DNA to {target.Name}`
end

HANDLERS.giveRandomDna = function(context)
	local target = context.target :: Player
	local rarity = Rarities.get(context.args.rarityId)
	context.services.DnaService.grantRandomDna(target, rarity.order, "admin")
	return true, `Gave {target.Name} a random {rarity.displayName}+ DNA`
end

HANDLERS.givePet = function(context)
	local target = context.target :: Player
	local data = context.services.DataService.get(target)
	if not data then
		return false, "Player data not loaded"
	end
	if countKeys(data.pets) >= Economy.PET_INVENTORY_CAP then
		return false, "Their pet inventory is full"
	end
	local pet = createPetRecord(context.args.petId, context.args.weight, context.args.modifiers)
	markDiscovered(data, pet)
	local isInPen = context.services.PenService.addNewPet(target, pet)
	local species = Pets.get(pet.petId)
	local modifierNames = {}
	for _, modifier in Modifiers.List do
		if pet.modifiers[modifier.id] then
			table.insert(modifierNames, modifier.displayName)
		end
	end
	local fullName = `{table.concat(modifierNames, " ")} {species.displayName}`
	notify(context, target, `An admin gave you a {fullName}!`, "rare")
	return true, `Gave {target.Name} a {fullName} ({NumberFormat.moneyPerSecond(PetMath.getPetIncome(pet))}){if isInPen then " in their pen" else ""}`
end

HANDLERS.clearDna = function(context)
	local target = context.target :: Player
	context.services.DnaService.clearDna(target)
	return true, `Cleared {target.Name}'s DNA`
end

HANDLERS.deleteAllPets = function(context)
	local target = context.target :: Player
	local removedCount = context.services.PenService.deleteAllPets(target)
	return true, `Deleted {removedCount} pets from {target.Name}`
end

-- Progress

HANDLERS.setLuck = function(context)
	local target = context.target :: Player
	local data = context.services.DataService.get(target)
	if not data then
		return false, "Player data not loaded"
	end
	data.luckLevel = context.args.level
	context.services.StateService.markDirty(target)
	return true, `Set {target.Name}'s luck to level {context.args.level}`
end

HANDLERS.setPenCapacity = function(context)
	local target = context.target :: Player
	context.services.PenService.setCapacity(target, context.args.capacity)
	return true, `Set {target.Name}'s pen to {context.args.capacity} slots`
end

HANDLERS.unlockIncubators = function(context)
	local target = context.target :: Player
	context.services.IncubatorService.unlockAll(target)
	return true, `Unlocked every incubator for {target.Name}`
end

HANDLERS.finishIncubators = function(context)
	local target = context.target :: Player
	local finishedCount = context.services.IncubatorService.finishAll(target)
	return true, `{finishedCount} incubator(s) ready for {target.Name}`
end

HANDLERS.finishFusion = function(context)
	local target = context.target :: Player
	if not context.services.FusionService.finishNow(target) then
		return false, `{target.Name} has no fusion running`
	end
	return true, `{target.Name}'s fusions are ready to collect`
end

HANDLERS.triggerTraits = function(context)
	local target = context.target :: Player
	local activatedCount = context.services.TraitService.triggerAll(target)
	if activatedCount == 0 then
		return false, `{target.Name} has no pen pet with an ability or a weather mutation`
	end
	return true, `Triggered {activatedCount} pet abilit{if activatedCount == 1 then "y" else "ies"} for {target.Name}`
end

HANDLERS.unlockFusionSlots = function(context)
	local target = context.target :: Player
	context.services.FusionService.unlockAllSlots(target)
	return true, `Unlocked every fusion slot for {target.Name}`
end

HANDLERS.grantPass = function(context)
	local target = context.target :: Player
	context.services.MonetizationService.setSessionPass(target, context.args.passKey, true)
	local gamePass = Products.GamePassesByKey[context.args.passKey]
	notify(context, target, `An admin gave you {gamePass.displayName} for this session!`, "success")
	return true, `Granted {gamePass.displayName} to {target.Name} (this session)`
end

HANDLERS.revokePass = function(context)
	local target = context.target :: Player
	context.services.MonetizationService.setSessionPass(target, context.args.passKey, false)
	return true, `Revoked {Products.GamePassesByKey[context.args.passKey].displayName} from {target.Name} (this session)`
end

HANDLERS.resetDaily = function(context)
	local target = context.target :: Player
	context.services.RewardService.resetDaily(target)
	return true, `{target.Name} can claim the daily reward again`
end

HANDLERS.resetQuests = function(context)
	local target = context.target :: Player
	context.services.QuestService.reroll(target)
	return true, `New quests for {target.Name}`
end

HANDLERS.setTutorial = function(context)
	local target = context.target :: Player
	local data = context.services.DataService.get(target)
	if not data then
		return false, "Player data not loaded"
	end
	data.tutorialCompleted = context.args.completed
	context.services.StateService.markDirty(target)
	return true, `Tutorial {if context.args.completed then "completed" else "reset (rejoin to replay)"} for {target.Name}`
end

-- Data & roles

HANDLERS.setRole = function(context)
	local target = context.target :: Player
	if target == context.admin then
		return false, "You can't change your own role"
	end
	context.adminService.setSessionRole(target, context.args.role)
	notify(context, target, if context.args.role == "None" then "Your admin role was removed." else `You are now {context.args.role} in this server.`, "info")
	return true, `{target.Name} is now {context.args.role} in this server`
end

HANDLERS.saveData = function(context)
	local target = context.target :: Player
	context.services.DataService.save(target)
	return true, `Saved {target.Name}'s data`
end

HANDLERS.wipeData = function(context)
	local target = context.target :: Player
	context.services.DataService.reset(target)
	target:Kick("Your progress was reset by an admin. Please rejoin.")
	return true, `Wiped {target.Name}'s data`
end

-- Server: announcements

HANDLERS.announce = function(context)
	context.adminService.announce(`📢 {context.admin.DisplayName}`, context.args.message)
	return true, "Announced to this server"
end

HANDLERS.announceGlobal = function(context)
	context.adminService.announceGlobal(context.admin, context.args.message)
	return true, "Announced to every server"
end

-- Server: events & boosts

HANDLERS.startEvent = function(context)
	local duration = cappedDuration(context.args.duration)
	context.services.EventService.startEvent(context.args.eventId, duration)
	return true, `Started {Events.ById[context.args.eventId].displayName} for {NumberFormat.duration(duration)}`
end

HANDLERS.startEventGlobal = function(context)
	local duration = cappedDuration(context.args.duration)
	context.adminService.startEventGlobal(context.args.eventId, duration)
	return true, `Started {Events.ById[context.args.eventId].displayName} in every server`
end

HANDLERS.stopEvent = function(context)
	if not context.services.EventService.stopEvent() then
		return false, "No event is running"
	end
	return true, "Event stopped"
end

HANDLERS.setAutoEvents = function(context)
	context.services.EventService.setAutoEvents(context.args.enabled)
	return true, `Automatic events {if context.args.enabled then "on" else "off"}`
end

HANDLERS.setBoost = function(context)
	local args = context.args
	local duration = cappedDuration(args.duration)
	context.services.EventService.setBoost(args.luck, args.income, args.modifiers, duration)
	local parts = {}
	if args.luck > 0 then
		table.insert(parts, `+{math.floor(args.luck * 100)}% luck`)
	end
	if args.income > 1 then
		table.insert(parts, `{args.income}x money`)
	end
	if args.modifiers > 1 then
		table.insert(parts, `{args.modifiers}x modifiers`)
	end
	local summary = if #parts > 0 then table.concat(parts, ", ") else "no bonus"
	context.adminService.announce("🚀 SERVER BOOST!", `{summary} for {NumberFormat.duration(duration)}`)
	return true, `Boost on: {summary}`
end

HANDLERS.clearBoost = function(context)
	context.services.EventService.clearBoost()
	return true, "Boost removed"
end

-- Server: everyone

HANDLERS.giveAllMoney = function(context)
	local count = 0
	for player in context.services.DataService.getAllLoaded() do
		context.services.EconomyService.addMoney(player, context.args.amount)
		notify(context, player, `An admin gave everyone {NumberFormat.money(context.args.amount)}!`, "success")
		count += 1
	end
	return true, `Gave {NumberFormat.money(context.args.amount)} to {count} players`
end

HANDLERS.giveAllDna = function(context)
	local rarity = Rarities.get(context.args.rarityId)
	local count = 0
	for player in context.services.DataService.getAllLoaded() do
		context.services.DnaService.grantRandomDna(player, rarity.order, "admin")
		count += 1
	end
	return true, `Gave {count} players a {rarity.displayName}+ DNA`
end

HANDLERS.respawnAll = function(_context)
	for _, player in Players:GetPlayers() do
		task.spawn(player.LoadCharacter, player)
	end
	return true, "Respawned everyone"
end

-- Server: control

HANDLERS.lockServer = function(context)
	context.adminService.setServerLocked(context.args.enabled)
	return true, if context.args.enabled then "Server locked: only admins can join" else "Server unlocked"
end

HANDLERS.shutdownServer = function(context)
	-- Defer so the admin's request returns before they are kicked.
	task.delay(1, context.adminService.shutdownServer, context.args.reason)
	return true, "Shutting down this server..."
end

HANDLERS.shutdownAll = function(context)
	task.delay(1, context.adminService.shutdownAllServers, context.args.reason)
	return true, "Shutting down every server..."
end

-- Offline accounts

local function resolveOffline(context: Context): (number?, string?, string?)
	local userId, name = context.adminService.resolveUser(context.args.user)
	if not userId then
		return nil, nil, "No Roblox account with that name"
	end
	return userId, name, nil
end

HANDLERS.banUser = function(context)
	local limitError = checkBanDuration(context, context.args.duration)
	if limitError then
		return false, limitError
	end
	local userId, name, failure = resolveOffline(context)
	if not userId then
		return false, failure :: string
	end
	local online = Players:GetPlayerByUserId(userId)
	if online and not context.adminService.canTarget(context.admin, online) then
		return false, "You can't ban someone with a role equal to or above yours"
	end
	if AdminConfig.getLevel(AdminConfig.USERS[userId]) >= context.adminService.getLevel(context.admin) then
		return false, "You can't ban someone with a role equal to or above yours"
	end
	local isOk, banError = context.adminService.ban(context.admin, userId, name :: string, context.args.duration, context.args.reason)
	if not isOk then
		return false, `Ban failed: {banError}`
	end
	return true, `Banned {name} ({userId}) {describeDuration(context.args.duration)}`
end

HANDLERS.unbanUser = function(context)
	local userId, name, failure = resolveOffline(context)
	if not userId then
		return false, failure :: string
	end
	local isOk, unbanError = context.adminService.unban(userId)
	if not isOk then
		return false, `Unban failed: {unbanError}`
	end
	return true, `Unbanned {name} ({userId})`
end

local function editOffline(context: Context, transform: (any) -> (), doneText: string): (boolean, string)
	local userId, name, failure = resolveOffline(context)
	if not userId then
		return false, failure :: string
	end
	if Players:GetPlayerByUserId(userId) then
		return false, `{name} is in this server: use the Players tab instead`
	end
	local isOk, editError = context.services.DataService.updateOffline(userId, transform)
	if not isOk then
		return false, `Edit failed: {editError}`
	end
	return true, `{doneText} for {name} ({userId})`
end

HANDLERS.offlineSetMoney = function(context)
	return editOffline(context, function(data)
		data.money = context.args.amount
	end, `Money set to {NumberFormat.money(context.args.amount)}`)
end

HANDLERS.offlineWipe = function(context)
	local fresh = context.services.DataService.createDefaultData()
	return editOffline(context, function(data)
		table.clear(data)
		for key, value in fresh do
			data[key] = value
		end
	end, "Data wiped")
end

-- Public ---------------------------------------------------------------------

function AdminActions.run(action, context: Context): (boolean, string)
	local handler = HANDLERS[action.id]
	if not handler then
		return false, `No handler for {action.id}`
	end
	return handler(context)
end

-- Short, serializable view of saved data (offline lookup and player details).
function AdminActions.summarizeData(data): { [string]: any }
	local petCount, inPenCount = 0, 0
	local topPets = {}
	for _, pet in data.pets or {} do
		petCount += 1
		if pet.isInPen then
			inPenCount += 1
		end
		if PetInfo.isKnown(pet) then
			table.insert(topPets, pet)
		end
	end
	table.sort(topPets, function(first, second)
		return PetMath.getPetIncome(first) > PetMath.getPetIncome(second)
	end)
	local topList = {}
	for index = 1, math.min(TOP_PETS_SHOWN, #topPets) do
		local pet = topPets[index]
		local modifierNames = {}
		for _, modifier in Modifiers.List do
			if pet.modifiers[modifier.id] then
				table.insert(modifierNames, modifier.displayName)
			end
		end
		table.insert(topList, {
			name = PetInfo.getDisplayName(pet),
			rarityId = PetInfo.getRarity(pet).id,
			-- Fusions have no Rarities entry, so the panel also gets the tier name and colour.
			rarityName = PetInfo.getRarity(pet).displayName,
			rarityColor = PetInfo.getRarity(pet).color:ToHex(),
			modifiers = table.concat(modifierNames, " "),
			weightLabel = PetMath.getWeightLabel(pet.weight),
			income = PetMath.getPetIncome(pet),
			isInPen = pet.isInPen == true,
		})
	end
	local incubating = 0
	for _ in data.incubators or {} do
		incubating += 1
	end
	return {
		money = data.money or 0,
		crystals = data.crystals or 0,
		fusionSlots = data.fusion and data.fusion.unlockedSlots or 1,
		totalEarned = data.totalEarned or 0,
		penPending = data.penPending or 0,
		penCapacity = data.penCapacity or 0,
		luckLevel = data.luckLevel or 0,
		incubatorsOwned = countKeys(data.unlockedIncubators or {}),
		incubating = incubating,
		petCount = petCount,
		inPenCount = inPenCount,
		dnaCount = #(data.dnaInventory or {}) + (if data.heldDna then 1 else 0),
		discoveredCount = countKeys(data.discovered or {}),
		tutorialCompleted = data.tutorialCompleted == true,
		dailyStreak = data.daily and data.daily.streak or 0,
		lastOnlineAt = data.lastOnlineAt or 0,
		stats = data.stats or {},
		topPets = topList,
	}
end

function AdminActions.describePlayer(target: Player, services, adminService, admin: Player): { [string]: any }?
	local data = services.DataService.get(target)
	if not data then
		return nil
	end
	local humanoid = getHumanoid(target)
	local root = getRoot(target)
	local ownedPasses = {}
	for _, gamePass in Products.GamePasses do
		if services.MonetizationService.hasPass(target, gamePass.key) then
			table.insert(ownedPasses, gamePass.displayName)
		end
	end
	return {
		userId = target.UserId,
		name = target.Name,
		displayName = target.DisplayName,
		accountAge = target.AccountAge,
		role = adminService.getRole(target),
		canTarget = adminService.canTarget(admin, target),
		income = services.EconomyService.getIncomePerSecond(target),
		luckFactor = services.DnaService.getLuckFactor(target),
		passes = ownedPasses,
		sessionSeconds = os.time() - adminService.getJoinedAt(target),
		isMuted = adminService.isMuted(target.UserId),
		isFrozen = root ~= nil and root.Anchored,
		isFlying = target:GetAttribute("AdminFly") == true,
		isNoclip = target:GetAttribute("AdminNoclip") == true,
		walkSpeed = if humanoid then humanoid.WalkSpeed else 0,
		health = if humanoid then math.floor(humanoid.Health) else 0,
		summary = AdminActions.summarizeData(data),
	}
end

-- Every catalog action must have a handler; fail loudly at startup if one is missing.
function AdminActions.validateCatalog(catalog)
	for _, action in catalog.List do
		assert(HANDLERS[action.id], `[AdminActions] Missing handler for action "{action.id}"`)
	end
end

return AdminActions
