--[[
	Game passes and developer products (Robux).

	- Purchases are granted in ProcessReceipt and recorded in player data, so a
	  receipt Roblox retries is never granted twice.
	- One-time products (Starter Pack) are tracked in data.purchasedOnce.
	- Crystal packs / the Crystal Mine are granted by CrystalService, fusion slots by
	  FusionService (the Robux alternative to paying crystals).
	- Paid random items (crates, bundles with DNA) and luck boosts are not offered
	  to players where PolicyService reports ArePaidRandomItemsRestricted.
	- Pass and bundle purchases are announced to the server (social proof; real
	  purchases only).
	- Pass perks: income / luck multipliers, auto collect (VIP, Auto Collect), DNA
	  offers per spin (2x / 3x Spin) and walking speed (Fast Feet, applied here to
	  the character whenever it spawns or the pass changes).
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local PolicyService = game:GetService("PolicyService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Economy = require(Shared.Config.Economy)
local Products = require(Shared.Config.Products)
local Remotes = require(Shared.Remotes)

local RemoteGuard = require(script.Parent.Parent.Network.RemoteGuard)
local Validate = require(script.Parent.Parent.Network.Validate)

local MAX_REMEMBERED_RECEIPTS = 50
local MAX_PRODUCT_KEY_LENGTH = 64
-- Purchase prompts are user-driven: a couple per second is plenty.
local PROMPT_LIMIT = { maxPerSecond = 2, burst = 4 }
local ANNOUNCED_PRODUCT_CATEGORIES = { "Bundle", "FusionSlot", "CrystalMine" }

local MonetizationService = {}

local services
local ownedPasses: { [Player]: { [string]: boolean } } = {}
local restrictedPlayers: { [Player]: boolean } = {}
-- Extra context for the next product purchase, e.g. which incubator to skip.
local pendingPurchaseContext: { [Player]: { [string]: any } } = {}

type GrantHandler = (player: Player, product: Products.DeveloperProduct) -> boolean

local function isProbabilityItem(item: { isPaidRandom: boolean?, luckBonus: number? }): boolean
	return item.isPaidRandom == true or (item.luckBonus or 0) > 0
end

local function announcePurchase(player: Player, itemName: string, icon: string)
	Remotes.getEvent("Announcement"):FireAllClients({
		kind = "purchase",
		userId = player.UserId,
		playerName = player.DisplayName,
		itemName = itemName,
		icon = icon,
	})
end

local function grantCrate(player: Player, product): boolean
	return services.DnaService.grantRandomDna(player, product.minimumRarityOrder or 1, "crate")
end

local function grantMoney(player: Player, product): boolean
	services.EconomyService.grantIncomeMinutes(player, product.incomeMinutes or 0, product.minimumMoney or 0)
	return true
end

local function grantBundle(player: Player, product): boolean
	if product.minimumRarityOrder then
		services.DnaService.grantRandomDna(player, product.minimumRarityOrder, "bundle")
	end
	if product.incomeMinutes then
		services.EconomyService.grantIncomeMinutes(player, product.incomeMinutes, product.minimumMoney or 0)
	end
	if product.crystals then
		services.CrystalService.add(player, product.crystals, "bundle")
	end
	return true
end

local function grantCrystals(player: Player, product): boolean
	return services.CrystalService.grantPack(player, product)
end

local function grantCrystalMine(player: Player): boolean
	return services.CrystalService.activateMine(player)
end

local function grantFusionSlot(player: Player, product): boolean
	return services.FusionService.grantSlotFromPurchase(player, product.fusionSlot or 0)
end

local function grantSkipIncubator(player: Player): boolean
	local context = pendingPurchaseContext[player]
	local incubatorNumber = context and context.incubatorNumber
	return services.IncubatorService.finishInstantly(player, incubatorNumber)
end

local GRANT_HANDLERS: { [string]: GrantHandler } = {
	Bundle = grantBundle,
	Crate = grantCrate,
	Crystals = grantCrystals,
	CrystalMine = grantCrystalMine,
	FusionSlot = grantFusionSlot,
	Money = grantMoney,
	SkipIncubator = grantSkipIncubator,
}

local function getGrantHandler(product): GrantHandler?
	return GRANT_HANDLERS[product.key] or GRANT_HANDLERS[product.category]
end

local function processReceipt(receiptInfo): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	local data = player and services.DataService.get(player)
	if not player or not data then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	if table.find(data.processedReceipts, receiptInfo.PurchaseId) then
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end

	local product = Products.DeveloperProductsById[receiptInfo.ProductId]
	local handler = product and getGrantHandler(product)
	if not product or not handler then
		warn(`[Monetization] No handler for product id {receiptInfo.ProductId}`)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	-- The Robux were already spent, so grant even if the product became unavailable.
	local isOk, isGranted = pcall(handler, player, product)
	if not isOk or not isGranted then
		warn(`[Monetization] Failed to grant {product.key} to {player.Name}: {isGranted}`)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end

	table.insert(data.processedReceipts, receiptInfo.PurchaseId)
	while #data.processedReceipts > MAX_REMEMBERED_RECEIPTS do
		table.remove(data.processedReceipts, 1)
	end
	if product.isOneTime then
		data.purchasedOnce[product.key] = true
	end
	pendingPurchaseContext[player] = nil
	services.DataService.save(player)
	services.StateService.markDirty(player)
	services.StateService.notify(player, `Thanks for buying {product.displayName}!`, "success")
	if table.find(ANNOUNCED_PRODUCT_CATEGORIES, product.category) then
		announcePurchase(player, product.displayName, product.icon)
	end
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

-- Returns why the player cannot buy this item right now, or nil if they can.
local function getBlockReason(player: Player, item, isOwnedOnce: boolean): string?
	if item.id == 0 then
		return "Coming soon!"
	end
	if isProbabilityItem(item) and MonetizationService.isPaidRandomRestricted(player) then
		return "Sorry, this item is unavailable in your region."
	end
	if isOwnedOnce then
		return "You already own this!"
	end
	return nil
end

-- Purchase context sent with a prompt; only known, well-formed fields are kept.
local function readPurchaseContext(context: unknown): { [string]: any }
	local incubatorNumber = if type(context) == "table" then (context :: any).incubatorNumber else nil
	return {
		incubatorNumber = if Validate.isWholeNumber(incubatorNumber, 1, Economy.INCUBATOR_MAX_COUNT)
			then incubatorNumber
			else nil,
	}
end

local function onPromptProduct(player: Player, productKey: unknown, context: unknown)
	if not Validate.isText(productKey, MAX_PRODUCT_KEY_LENGTH) then
		return
	end
	local data = services.DataService.get(player)
	if not data then
		return
	end

	local gamePass = Products.GamePassesByKey[productKey]
	if gamePass then
		local blockReason = getBlockReason(player, gamePass, MonetizationService.hasPass(player, productKey))
		if blockReason then
			services.StateService.notify(player, blockReason, "info")
		else
			MarketplaceService:PromptGamePassPurchase(player, gamePass.id)
		end
		return
	end

	local product = Products.DeveloperProductsByKey[productKey]
	if not product then
		return
	end
	local blockReason = getBlockReason(player, product, product.isOneTime == true and data.purchasedOnce[product.key] == true)
	if not blockReason and product.category == "FusionSlot" then
		blockReason = services.FusionService.getSlotUnlockBlockReason(player, product.fusionSlot or 0)
	end
	if blockReason then
		services.StateService.notify(player, blockReason, "info")
		return
	end

	pendingPurchaseContext[player] = readPurchaseContext(context)
	MarketplaceService:PromptProductPurchase(player, product.id)
end

local function ownsGamePass(player: Player, gamePassId: number): boolean
	local isOk, ownsPass = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, gamePassId)
	return isOk and ownsPass == true
end

local function findGamePassById(gamePassId: number)
	for _, gamePass in Products.GamePasses do
		if gamePass.id == gamePassId then
			return gamePass
		end
	end
	return nil
end

local function onGamePassPurchased(player: Player, gamePassId: number, wasPurchased: boolean)
	local gamePass = if wasPurchased then findGamePassById(gamePassId) else nil
	-- Ownership is confirmed with Roblox before any perk is given.
	if not gamePass or not ownsGamePass(player, gamePassId) or not player.Parent then
		return
	end
	ownedPasses[player] = ownedPasses[player] or {}
	ownedPasses[player][gamePass.key] = true
	player:SetAttribute("IsVIP", MonetizationService.hasPass(player, "VIP"))
	MonetizationService.applyWalkSpeed(player)
	services.StateService.markDirty(player)
	services.StateService.notify(player, `{gamePass.displayName} unlocked!`, "success")
	announcePurchase(player, gamePass.displayName, gamePass.icon)
end

--[[
	Paid random items must be hidden where the law restricts them. If the policy
	lookup fails we treat the player as restricted: hiding items is always allowed,
	showing them where they are banned is not.
]]
local function loadPolicy(player: Player)
	local isOk, policy = pcall(PolicyService.GetPolicyInfoForPlayerAsync, PolicyService, player)
	restrictedPlayers[player] = not isOk or policy.ArePaidRandomItemsRestricted == true
end

function MonetizationService.init(registry)
	services = registry
	MarketplaceService.ProcessReceipt = processReceipt
	MarketplaceService.PromptGamePassPurchaseFinished:Connect(onGamePassPurchased)
	RemoteGuard.onEvent("PromptProduct", onPromptProduct, PROMPT_LIMIT)

	services.StateService.registerProvider("ownedPasses", function(player)
		return ownedPasses[player] or {}
	end)
	services.StateService.registerProvider("shop", function(player)
		local data = services.DataService.get(player)
		return {
			isPaidRandomRestricted = MonetizationService.isPaidRandomRestricted(player),
			purchasedOnce = if data then data.purchasedOnce else {},
		}
	end)
end

function MonetizationService.loadPlayer(player: Player)
	loadPolicy(player)
	local owned = {}
	for _, gamePass in Products.GamePasses do
		if gamePass.id ~= 0 then
			owned[gamePass.key] = ownsGamePass(player, gamePass.id)
		end
	end
	ownedPasses[player] = owned
	-- Replicated so every client can show the [VIP] chat tag (see Notifications).
	player:SetAttribute("IsVIP", owned.VIP == true)
end

function MonetizationService.unloadPlayer(player: Player)
	ownedPasses[player] = nil
	restrictedPlayers[player] = nil
	pendingPurchaseContext[player] = nil
end

function MonetizationService.hasPass(player: Player, passKey: string): boolean
	local owned = ownedPasses[player]
	return owned ~= nil and owned[passKey] == true
end

function MonetizationService.isPaidRandomRestricted(player: Player): boolean
	return restrictedPlayers[player] ~= false
end

-- Product of the income multipliers of every pass the player owns.
function MonetizationService.getIncomeMultiplier(player: Player): number
	local multiplier = 1
	for _, gamePass in Products.GamePasses do
		if gamePass.incomeMultiplier and MonetizationService.hasPass(player, gamePass.key) then
			multiplier *= gamePass.incomeMultiplier
		end
	end
	return multiplier
end

-- Sum of the luck bonuses of every pass the player owns.
function MonetizationService.getLuckBonus(player: Player): number
	local bonus = 0
	for _, gamePass in Products.GamePasses do
		if gamePass.luckBonus and MonetizationService.hasPass(player, gamePass.key) then
			bonus += gamePass.luckBonus
		end
	end
	return bonus
end

-- True if any owned pass sends pen money straight into the wallet.
function MonetizationService.hasAutoCollect(player: Player): boolean
	for _, gamePass in Products.GamePasses do
		if gamePass.autoCollect and MonetizationService.hasPass(player, gamePass.key) then
			return true
		end
	end
	return false
end

-- DNA offers per spin: the best owned spin pass (passes don't stack).
function MonetizationService.getSpinOfferCount(player: Player): number
	local count = 1
	for _, gamePass in Products.GamePasses do
		if gamePass.spinOffers and MonetizationService.hasPass(player, gamePass.key) then
			count = math.max(count, gamePass.spinOffers)
		end
	end
	return count
end

function MonetizationService.getWalkSpeed(player: Player): number
	local multiplier = 1
	for _, gamePass in Products.GamePasses do
		if gamePass.walkSpeedMultiplier and MonetizationService.hasPass(player, gamePass.key) then
			multiplier *= gamePass.walkSpeedMultiplier
		end
	end
	return Economy.CHARACTER_WALK_SPEED * multiplier
end

-- Sets the walking speed of the player's current character (call on spawn too).
function MonetizationService.applyWalkSpeed(player: Player)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.WalkSpeed = MonetizationService.getWalkSpeed(player)
	end
end

-- Admin tool: turns a pass's perks on or off for this session only (nothing is bought).
function MonetizationService.setSessionPass(player: Player, passKey: string, isOwned: boolean): boolean
	if not Products.GamePassesByKey[passKey] then
		return false
	end
	ownedPasses[player] = ownedPasses[player] or {}
	ownedPasses[player][passKey] = isOwned
	player:SetAttribute("IsVIP", MonetizationService.hasPass(player, "VIP"))
	MonetizationService.applyWalkSpeed(player)
	services.StateService.markDirty(player)
	return true
end

-- Lets server code (e.g. incubator prompts) open a purchase with context.
function MonetizationService.promptProduct(player: Player, productKey: string, context: { [string]: any }?)
	onPromptProduct(player, productKey, context)
end

return MonetizationService
