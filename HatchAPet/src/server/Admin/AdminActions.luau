--[[
	AdminActions: what each admin action does, one module per panel category
	(Admin/Actions). AdminService has already checked the role, the arguments (typed by
	AdminParse) and, for player actions, that `target` is in the server and below the
	admin's rank.

	Each handler gets a Context and returns (isSuccess, message for the admin).
	Adding an action: add it to Shared.Admin.AdminCatalog and write its handler in the
	matching Actions module (validateCatalog fails at startup if one is missing).
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Modifiers = require(Shared.Config.Modifiers)
local PetInfo = require(Shared.PetInfo)
local PetMath = require(Shared.PetMath)
local Products = require(Shared.Config.Products)

local Actions = script.Parent.Actions
local ActionHelpers = require(Actions.ActionHelpers)

local TOP_PETS_SHOWN = 8

local CATEGORY_MODULES = {
	require(Actions.Moderation),
	require(Actions.Character),
	require(Actions.Economy),
	require(Actions.Pets),
	require(Actions.Progress),
	require(Actions.Account),
	require(Actions.Server),
}

export type Context = ActionHelpers.Context

local AdminActions = {}

-- Every handler of every category, by action id.
local handlersById: { [string]: ActionHelpers.Handler } = {}
for _, handlers in CATEGORY_MODULES do
	for actionId, handler in handlers do
		assert(not handlersById[actionId], `[AdminActions] Two handlers for action "{actionId}"`)
		handlersById[actionId] = handler
	end
end

function AdminActions.run(action, context: Context): (boolean, string)
	local handler = handlersById[action.id]
	if not handler then
		return false, `No handler for {action.id}`
	end
	return handler(context)
end

-- Every catalog action must have a handler; fail loudly at startup if one is missing.
function AdminActions.validateCatalog(catalog)
	for _, action in catalog.List do
		assert(handlersById[action.id], `[AdminActions] Missing handler for action "{action.id}"`)
	end
end

-- Player summaries ----------------------------------------------------------------------

local function describeModifiers(pet): string
	local modifierNames = {}
	for _, modifier in Modifiers.List do
		if pet.modifiers[modifier.id] then
			table.insert(modifierNames, modifier.displayName)
		end
	end
	return table.concat(modifierNames, " ")
end

local function summarizePet(pet): { [string]: any }
	local rarity = PetInfo.getRarity(pet)
	return {
		name = PetInfo.getDisplayName(pet),
		rarityId = rarity.id,
		-- Fusions have no Rarities entry, so the panel also gets the tier name and colour.
		rarityName = rarity.displayName,
		rarityColor = rarity.color:ToHex(),
		modifiers = describeModifiers(pet),
		weightLabel = PetMath.getWeightLabel(pet.weight),
		income = PetMath.getPetIncome(pet),
		isInPen = pet.isInPen == true,
	}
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
		table.insert(topList, summarizePet(topPets[index]))
	end
	return {
		money = data.money or 0,
		crystals = data.crystals or 0,
		fusionSlots = data.fusion and data.fusion.unlockedSlots or 1,
		totalEarned = data.totalEarned or 0,
		penPending = data.penPending or 0,
		penCapacity = data.penCapacity or 0,
		luckLevel = data.luckLevel or 0,
		incubatorsOwned = ActionHelpers.countKeys(data.unlockedIncubators or {}),
		incubating = ActionHelpers.countKeys(data.incubators or {}),
		petCount = petCount,
		inPenCount = inPenCount,
		dnaCount = #(data.dnaInventory or {}) + (if data.heldDna then 1 else 0),
		discoveredCount = ActionHelpers.countKeys(data.discovered or {}),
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
	local humanoid = ActionHelpers.getHumanoid(target)
	local root = ActionHelpers.getRootPart(target)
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

return AdminActions
