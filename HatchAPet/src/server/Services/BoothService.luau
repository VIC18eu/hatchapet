--[[
	Trade Plaza booths: claim a free stall, list pets for money, and sell them even while
	you are busy elsewhere in the plaza (you must stay in the server).

	BoothAction(action, payload):
	  "list"     { uid, price }   put a pet on the first free pedestal
	  "setPrice" { slot, price }
	  "unlist"   { slot }
	  "setTitle" { text }         filtered by Roblox before anyone sees it
	  "release"  {}               give the booth up (listings are removed)
	BuyBoothListing(boothId, slot, expectedUid, expectedPrice): the buyer confirms the
	exact pet and price they saw, so a seller can never swap the listing at the last
	moment. The sale validates everything and moves pet and money without yielding.

	Listed pets cannot be offered in trades (and offered pets cannot be listed).
	The owner sees their booth in state.booth (StateService provider).
]]

local TextService = game:GetService("TextService")

local Shared = game:GetService("ReplicatedStorage").Shared
local FusionConfig = require(Shared.Config.Fusion)
local NumberFormat = require(Shared.Util.NumberFormat)
local PetFactory = require(Shared.PetFactory)
local PetInfo = require(Shared.PetInfo)
local PetMath = require(Shared.PetMath)
local Remotes = require(Shared.Remotes)
local TradeConfig = require(Shared.Config.Trade)

local PetTransfer = require(script.Parent.Parent.Trade.PetTransfer)
local BoothBuilder = require(script.Parent.Parent.World.BoothBuilder)

type Listing = { uid: string, price: number, model: Model? }

type Booth = {
	id: number,
	model: Model,
	owner: Player?,
	title: string,
	listings: { [number]: Listing },
}

local BoothService = {}

local services
local boothEvent: RemoteEvent
local booths: { [number]: Booth } = {}
local boothByPlayer: { [Player]: Booth } = {}

-- Helpers ------------------------------------------------------------------------------

local function notify(player: Player, message: string, kind: string)
	if player.Parent then
		services.StateService.notify(player, message, kind)
	end
end

local function escapeRichText(text: string): string
	return (string.gsub(string.gsub(string.gsub(text, "&", "&amp;"), "<", "&lt;"), ">", "&gt;"))
end

local function parsePrice(raw: any): number?
	local price = if type(raw) == "number" then raw elseif type(raw) == "string" then NumberFormat.parse(raw) else nil
	if not price or price ~= price or price == math.huge then
		return nil
	end
	price = math.floor(price)
	if price < TradeConfig.BOOTH_MIN_PRICE or price > FusionConfig.MAX_VALUE then
		return nil
	end
	return price
end

local function getSlot(booth: Booth, index: number): BasePart?
	local slot = booth.model:FindFirstChild(`Slot{index}`)
	return if slot and slot:IsA("BasePart") then slot else nil
end

local function getListedPet(booth: Booth, listing: Listing)
	local data = booth.owner and services.DataService.get(booth.owner)
	return data and data.pets[listing.uid]
end

-- Rendering ------------------------------------------------------------------------------

local function renderSign(booth: Booth)
	local board = booth.model:FindFirstChild("SignBoard")
	local label = board and board:FindFirstChild("Sign") and board.Sign:FindFirstChild("Label")
	if not label then
		return
	end
	if booth.owner then
		label.Text = `<font color="#FFD232">{escapeRichText(booth.owner.DisplayName)}'s Booth</font>\n{escapeRichText(booth.title)}`
	else
		label.Text = `<font color="#78FF5A">FREE BOOTH</font>\nClaim it to sell your pets!`
	end
end

local function renderPrompts(booth: Booth)
	local anchor = booth.model:FindFirstChild("PromptAnchor")
	if not anchor then
		return
	end
	local claimPrompt = anchor:FindFirstChild("ClaimPrompt") :: ProximityPrompt?
	local managePrompt = anchor:FindFirstChild("ManagePrompt") :: ProximityPrompt?
	if claimPrompt then
		claimPrompt.Enabled = booth.owner == nil
	end
	if managePrompt then
		managePrompt.Enabled = booth.owner ~= nil
		managePrompt.ObjectText = if booth.owner then `{booth.owner.DisplayName}'s booth` else ""
	end
	booth.model:SetAttribute("OwnerUserId", if booth.owner then booth.owner.UserId else 0)
end

local function fitModel(model: Model, maxSize: number)
	local _, size = model:GetBoundingBox()
	local largest = math.max(size.X, size.Y, size.Z)
	if largest > maxSize then
		model:ScaleTo(model:GetScale() * maxSize / largest)
	end
end

local function renderSlot(booth: Booth, index: number)
	local slot = getSlot(booth, index)
	if not slot then
		return
	end
	local listing = booth.listings[index]
	if listing and listing.model then
		listing.model:Destroy()
		listing.model = nil
	end
	local prompt = slot:FindFirstChild("BuyPrompt") :: ProximityPrompt?
	local billboard = slot:FindFirstChild("PriceBillboard") :: BillboardGui?
	local pet = listing and getListedPet(booth, listing)
	if not listing or not pet then
		booth.listings[index] = nil
		if prompt then
			prompt.Enabled = false
		end
		if billboard then
			billboard.Enabled = false
		end
		return
	end

	local isOk, model = pcall(PetFactory.buildPet, pet)
	if isOk then
		fitModel(model, BoothBuilder.DISPLAY_SIZE)
		-- Pets face -Z like the booth, so they look at the customers.
		model:PivotTo(CFrame.new(slot.Position + Vector3.new(0, slot.Size.Y / 2, 0)) * slot.CFrame.Rotation)
		model.Parent = booth.model:FindFirstChild("Displays")
		listing.model = model
	else
		warn(`[BoothService] Could not build listed pet: {model}`)
	end

	local rarity = PetInfo.getRarity(pet)
	if billboard then
		billboard.Enabled = true
		local label = billboard:FindFirstChild("Label") :: TextLabel?
		if label then
			label.Text = `<font color="#{rarity.color:ToHex()}">{escapeRichText(PetInfo.getDisplayName(pet))}</font>\n<font color="#78FF5A">{NumberFormat.money(listing.price)}</font>`
		end
	end
	if prompt then
		prompt.Enabled = true
		prompt.ActionText = `Buy {NumberFormat.money(listing.price)}`
		prompt.ObjectText = PetInfo.getFullName(pet)
	end
end

local function renderBooth(booth: Booth)
	renderSign(booth)
	renderPrompts(booth)
	for index = 1, TradeConfig.BOOTH_MAX_LISTINGS do
		renderSlot(booth, index)
	end
end

-- Owner view sent through state.booth.
local function buildOwnerView(player: Player)
	local booth = boothByPlayer[player]
	if not booth then
		return false
	end
	local listings = {}
	for index = 1, TradeConfig.BOOTH_MAX_LISTINGS do
		local listing = booth.listings[index]
		local pet = listing and getListedPet(booth, listing)
		if listing and pet then
			table.insert(listings, { slot = index, uid = listing.uid, price = listing.price, pet = pet })
		end
	end
	return { id = booth.id, title = booth.title, listings = listings, maxListings = TradeConfig.BOOTH_MAX_LISTINGS }
end

local function onBoothChanged(booth: Booth)
	renderBooth(booth)
	if booth.owner then
		services.StateService.markDirty(booth.owner)
	end
end

-- Claiming ------------------------------------------------------------------------------

local function release(player: Player)
	local booth = boothByPlayer[player]
	if not booth then
		return
	end
	boothByPlayer[player] = nil
	for _, listing in booth.listings do
		if listing.model then
			listing.model:Destroy()
		end
	end
	table.clear(booth.listings)
	booth.owner = nil
	booth.title = TradeConfig.BOOTH_DEFAULT_TITLE
	renderBooth(booth)
	if player.Parent then
		services.StateService.markDirty(player)
	end
end

local function claim(player: Player, booth: Booth)
	if not services.DataService.get(player) then
		return
	end
	if booth.owner then
		if booth.owner ~= player then
			notify(player, `This booth belongs to {booth.owner.DisplayName}`, "info")
		end
		return
	end
	if boothByPlayer[player] then
		notify(player, "You already have a booth!", "error")
		return
	end
	booth.owner = player
	booth.title = TradeConfig.BOOTH_DEFAULT_TITLE
	boothByPlayer[player] = booth
	onBoothChanged(booth)
	notify(player, "Booth claimed! List pets to start selling.", "success")
	boothEvent:FireClient(player, "openManage")
end

-- Owner actions ---------------------------------------------------------------------------

local function listPet(player: Player, booth: Booth, payload): (boolean, string?)
	local uid = payload.uid
	local price = parsePrice(payload.price)
	if type(uid) ~= "string" then
		return false, "Pick a pet"
	end
	if not price then
		return false, "Enter a valid price"
	end
	local data = services.DataService.get(player)
	if not data.pets[uid] then
		return false, "Pet not found"
	end
	for _, listing in booth.listings do
		if listing.uid == uid then
			return false, "That pet is already listed"
		end
	end
	if services.TradeService and services.TradeService.isOffered(player, uid) then
		return false, "That pet is in your open trade"
	end
	for index = 1, TradeConfig.BOOTH_MAX_LISTINGS do
		if not booth.listings[index] then
			booth.listings[index] = { uid = uid, price = price }
			onBoothChanged(booth)
			return true
		end
	end
	return false, "Your booth is full"
end

local function getListingArgument(booth: Booth, payload): (number?, Listing?)
	local index = if type(payload.slot) == "number" then math.floor(payload.slot) else nil
	local listing = index and booth.listings[index]
	return index, listing
end

local function setPrice(booth: Booth, payload): (boolean, string?)
	local _, listing = getListingArgument(booth, payload)
	local price = parsePrice(payload.price)
	if not listing then
		return false, "Listing not found"
	end
	if not price then
		return false, "Enter a valid price"
	end
	listing.price = price
	onBoothChanged(booth)
	return true
end

local function unlist(booth: Booth, payload): (boolean, string?)
	local index, listing = getListingArgument(booth, payload)
	if not index or not listing then
		return false, "Listing not found"
	end
	if listing.model then
		listing.model:Destroy()
	end
	booth.listings[index] = nil
	onBoothChanged(booth)
	return true
end

local function setTitle(player: Player, booth: Booth, payload): (boolean, string?)
	local text = if type(payload.text) == "string" then payload.text else ""
	text = string.sub(string.gsub(text, "[%c]", " "), 1, TradeConfig.BOOTH_TITLE_MAX_LENGTH)
	if string.match(text, "^%s*$") then
		booth.title = TradeConfig.BOOTH_DEFAULT_TITLE
		onBoothChanged(booth)
		return true
	end
	local isOk, filtered = pcall(function()
		local result = TextService:FilterStringAsync(text, player.UserId, Enum.TextFilterContext.PublicChat)
		return result:GetNonChatStringForBroadcastAsync()
	end)
	if not isOk then
		return false, "Couldn't check that text right now, try again"
	end
	-- The owner may have left or released the booth while the filter was running.
	if boothByPlayer[player] ~= booth then
		return false, "You no longer own this booth"
	end
	booth.title = filtered
	onBoothChanged(booth)
	return true
end

function BoothService.act(player: Player, action: any, payload: any): (boolean, string?)
	local booth = boothByPlayer[player]
	if not booth then
		return false, "Claim a booth first"
	end
	local arguments = if type(payload) == "table" then payload else {}
	if action == "list" then
		return listPet(player, booth, arguments)
	elseif action == "setPrice" then
		return setPrice(booth, arguments)
	elseif action == "unlist" then
		return unlist(booth, arguments)
	elseif action == "setTitle" then
		return setTitle(player, booth, arguments)
	elseif action == "release" then
		release(player)
		notify(player, "You gave up your booth.", "info")
		return true
	end
	return false, "Unknown action"
end

-- Buying --------------------------------------------------------------------------------

function BoothService.buy(buyer: Player, boothId: any, slotIndex: any, expectedUid: any, expectedPrice: any): (boolean, string?)
	local booth = if type(boothId) == "number" then booths[boothId] else nil
	local listing = booth and type(slotIndex) == "number" and booth.listings[slotIndex]
	if not booth or not listing then
		return false, "That pet is no longer for sale"
	end
	local seller = booth.owner
	if not seller then
		return false, "That booth is closed"
	end
	if seller == buyer then
		return false, "That's your own booth"
	end
	if listing.uid ~= expectedUid or listing.price ~= expectedPrice then
		notify(buyer, "That listing changed - check it again before buying!", "error")
		return false, "Listing changed"
	end
	local buyerData = services.DataService.get(buyer)
	local sellerData = services.DataService.get(seller)
	local pet = sellerData and sellerData.pets[listing.uid]
	if not buyerData or not pet then
		return false, "That pet is no longer for sale"
	end
	if buyerData.money < listing.price then
		notify(buyer, `You need {NumberFormat.money(listing.price - buyerData.money)} more!`, "error")
		return false, "Not enough money"
	end
	if not PetTransfer.hasRoom(buyerData, 1, 0) then
		notify(buyer, "Your pet inventory is full!", "error")
		return false, "Inventory full"
	end

	-- Validated: move money and pet without yielding.
	local price = listing.price
	local earnings = math.floor(price * (1 - TradeConfig.BOOTH_SALE_TAX))
	buyerData.money -= price
	sellerData.money = math.min(sellerData.money + earnings, FusionConfig.MAX_VALUE)
	PetTransfer.move(sellerData, buyerData, listing.uid)
	sellerData.stats.BoothSales += 1
	if listing.model then
		listing.model:Destroy()
	end
	booth.listings[slotIndex] = nil

	local petName = PetInfo.getFullName(pet)
	for _, entry in { { data = buyerData, partner = seller, got = { petName }, gave = {}, moneyGiven = price, moneyGot = 0 }, { data = sellerData, partner = buyer, got = {}, gave = { petName }, moneyGiven = 0, moneyGot = earnings } } do
		table.insert(entry.data.tradeHistory, 1, {
			at = os.time(),
			kind = "booth",
			partnerUserId = entry.partner.UserId,
			partnerName = entry.partner.DisplayName,
			gave = entry.gave,
			got = entry.got,
			moneyGiven = entry.moneyGiven,
			moneyGot = entry.moneyGot,
		})
		while #entry.data.tradeHistory > TradeConfig.HISTORY_SIZE do
			table.remove(entry.data.tradeHistory)
		end
	end

	onBoothChanged(booth)
	for _, player in { buyer, seller } do
		services.EconomyService.refresh(player)
		services.StateService.markDirty(player)
		task.spawn(services.DataService.save, player)
	end
	notify(buyer, `You bought {petName} for {NumberFormat.money(price)}!`, "success")
	notify(seller, `{buyer.DisplayName} bought your {petName} for {NumberFormat.money(earnings)}!`, "rare")
	boothEvent:FireClient(buyer, "purchased", { pet = pet, price = price, sellerName = seller.DisplayName })
	return true
end

-- Service hooks ------------------------------------------------------------------------------

local function openPurchase(player: Player, booth: Booth, slotIndex: number)
	if booth.owner == player then
		boothEvent:FireClient(player, "openManage")
		return
	end
	local listing = booth.listings[slotIndex]
	local pet = listing and getListedPet(booth, listing)
	if not listing or not pet or not booth.owner then
		return
	end
	boothEvent:FireClient(player, "openPurchase", {
		boothId = booth.id,
		slot = slotIndex,
		uid = listing.uid,
		price = listing.price,
		pet = pet,
		income = PetMath.getPetIncome(pet),
		sellerName = booth.owner.DisplayName,
	})
end

local function wireBooth(booth: Booth)
	local anchor = booth.model:FindFirstChild("PromptAnchor")
	local claimPrompt = anchor and anchor:FindFirstChild("ClaimPrompt")
	local managePrompt = anchor and anchor:FindFirstChild("ManagePrompt")
	if claimPrompt then
		claimPrompt.Triggered:Connect(function(player)
			BoothService.claimBooth(player, booth.id)
		end)
	end
	if managePrompt then
		managePrompt.Triggered:Connect(function(player)
			if booth.owner == player then
				boothEvent:FireClient(player, "openManage")
			end
		end)
	end
	for index = 1, TradeConfig.BOOTH_MAX_LISTINGS do
		local slot = getSlot(booth, index)
		local prompt = slot and slot:FindFirstChild("BuyPrompt")
		if prompt then
			prompt.Triggered:Connect(function(player)
				openPurchase(player, booth, index)
			end)
		end
	end
end

function BoothService.init(registry)
	services = registry
	boothEvent = Remotes.getEvent("BoothEvent")
	Remotes.getFunction("BoothAction").OnServerInvoke = function(player, action, payload)
		return BoothService.act(player, action, payload)
	end
	Remotes.getFunction("BuyBoothListing").OnServerInvoke = function(player, boothId, slot, expectedUid, expectedPrice)
		return BoothService.buy(player, boothId, slot, expectedUid, expectedPrice)
	end
	services.StateService.registerProvider("booth", buildOwnerView)
end

function BoothService.start()
	for _, model in services.TradeWorldService.getBoothModels() do
		local booth: Booth = {
			id = model:GetAttribute("BoothId"),
			model = model,
			owner = nil,
			title = TradeConfig.BOOTH_DEFAULT_TITLE,
			listings = {},
		}
		booths[booth.id] = booth
		wireBooth(booth)
		renderBooth(booth)
	end
end

-- Claims booth `boothId` for the player (the booth's Claim prompt calls this).
function BoothService.claimBooth(player: Player, boothId: number)
	local booth = booths[boothId]
	if booth then
		claim(player, booth)
	end
end

function BoothService.unloadPlayer(player: Player)
	release(player)
end

function BoothService.onPlayerTravelling(player: Player)
	release(player)
end

function BoothService.isListed(player: Player, uid: string): boolean
	local booth = boothByPlayer[player]
	if not booth then
		return false
	end
	for _, listing in booth.listings do
		if listing.uid == uid then
			return true
		end
	end
	return false
end

-- Id of the booth the player owns, if any.
function BoothService.getBoothOf(player: Player): number?
	local booth = boothByPlayer[player]
	return if booth then booth.id else nil
end

return BoothService
