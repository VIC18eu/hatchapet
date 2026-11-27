--[[
	Pinatas: the Piñata ability (Config/Traits PINATA).

	The pet hangs a piñata in its pen. Anyone may hit it (prompt "PinataPrompt", public
	on every client): each hit pays the owner a few seconds of that pet's income, and a
	visitor who hits it earns from their own income too. The last hit breaks it for a
	bonus. Piñatas that nobody breaks disappear after a while.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local NumberFormat = require(Shared.Util.NumberFormat)
local PetInfo = require(Shared.PetInfo)
local Traits = require(Shared.Config.Traits)

local World = script.Parent.Parent.Parent.World
local TraitPropBuilder = require(World.TraitPropBuilder)
local WorldParts = require(World.WorldParts)
local PlotDrops = require(script.Parent.PlotDrops)
local TraitContext = require(script.Parent.TraitContext)

type Drops = PlotDrops.Drops
type Pinata = PlotDrops.Pinata

local PINATA = Traits.PINATA
local PROMPT_NAME = "PinataPrompt"
local MAX_PINATAS_PER_PLOT = 2
-- Extra studs on top of the prompt distance, for lag between client and server.
local HIT_DISTANCE_TOLERANCE = 4

local Pinatas = {}

local function updateLabel(pinata: Pinata)
	pinata.label.Text = `🪅 {pinata.petName}'s Piñata\n<font color="#FFD246">{pinata.hitsLeft} hits left!</font>`
end

local function remove(drops: Drops, pinata: Pinata)
	local index = table.find(drops.pinatas, pinata)
	if index then
		table.remove(drops.pinatas, index)
	end
	pinata.isBroken = true
	pinata.model:Destroy()
end

local function breakOpen(owner: Player, drops: Drops, pinata: Pinata)
	remove(drops, pinata)
	local bonus = TraitContext.pay(owner, pinata.breakBonus)
	TraitContext.fireEffect({ kind = "PinataBreak", ownerUserId = owner.UserId, position = pinata.center, amount = bonus })
	TraitContext.notify(owner, `🪅 {pinata.petName}'s piñata broke! +{NumberFormat.money(bonus)} bonus`, "success")
end

local function canHit(pinata: Pinata, hitter: Player): boolean
	local now = os.clock()
	if (pinata.lastHitAt[hitter] or 0) + PINATA.HIT_COOLDOWN_SECONDS > now then
		return false
	end
	local hitterPosition = TraitContext.getCharacterPosition(hitter)
	if not hitterPosition then
		return false
	end
	return (hitterPosition - pinata.center).Magnitude <= PINATA.MAX_HIT_DISTANCE + HIT_DISTANCE_TOLERANCE
end

-- Visitors earn from their own income, so the piñata is worth hitting at any level.
local function payVisitor(hitter: Player): number
	local visitorIncome = TraitContext.services.EconomyService.getIncomePerSecond(hitter)
	local amount = math.max(PINATA.VISITOR_MINIMUM_PER_HIT, visitorIncome * PINATA.VISITOR_INCOME_SECONDS_PER_HIT)
	return TraitContext.pay(hitter, amount)
end

local function hit(owner: Player, pinata: Pinata, hitter: Player)
	local drops = PlotDrops.find(owner)
	if pinata.isBroken or not drops or not TraitContext.services.DataService.get(hitter) then
		return
	end
	if not canHit(pinata, hitter) then
		return
	end
	pinata.lastHitAt[hitter] = os.clock()
	pinata.hitsLeft -= 1

	local ownerAmount = TraitContext.pay(owner, pinata.ownerAmountPerHit)
	local hitterAmount = if hitter ~= owner then payVisitor(hitter) else 0
	TraitContext.fireEffect({
		kind = "PinataHit",
		ownerUserId = owner.UserId,
		hitterUserId = hitter.UserId,
		position = pinata.center,
		ownerAmount = ownerAmount,
		hitterAmount = hitterAmount,
	})

	if pinata.hitsLeft <= 0 then
		breakOpen(owner, drops, pinata)
	else
		updateLabel(pinata)
	end
end

local function hasPinataFrom(drops: Drops, petUid: string): boolean
	for _, pinata in drops.pinatas do
		if pinata.petUid == petUid then
			return true
		end
	end
	return false
end

-- The Piñata ability: hangs a piñata for `pet` (one per pet, a few per plot).
function Pinatas.spawn(player: Player, pet, level: number): boolean
	local drops = PlotDrops.get(player)
	local position = TraitContext.getRandomPenPosition(player)
	if not drops or not position or #drops.pinatas >= MAX_PINATAS_PER_PLOT or hasPinataFrom(drops, pet.uid) then
		return false
	end

	local model, body = TraitPropBuilder.buildPinata(position, drops.folder)
	local petName = PetInfo.getDisplayName(pet)
	local petIncome = TraitContext.getPetIncome(player, pet)
	local prompt = WorldParts.prompt(body:FindFirstChild("PromptAttachment") :: Attachment, {
		name = PROMPT_NAME,
		actionText = "Hit!",
		objectText = `{petName}'s Piñata`,
		holdDuration = 0,
		maxDistance = PINATA.MAX_HIT_DISTANCE,
	})
	local label = WorldParts.billboardLabel(body, {
		text = "",
		size = UDim2.fromScale(7, 2),
		offset = Vector3.new(0, 3.4, 0),
		maxDistance = 90,
	})

	local pinata: Pinata = {
		model = model,
		center = model:GetAttribute("BodyCenter") :: Vector3,
		petUid = pet.uid,
		petName = petName,
		ownerAmountPerHit = petIncome * PINATA.OWNER_INCOME_SECONDS_PER_HIT[level],
		breakBonus = petIncome * PINATA.OWNER_BREAK_BONUS_SECONDS[level],
		hitsLeft = PINATA.HITS,
		expiresAt = os.clock() + PINATA.LIFETIME_SECONDS,
		lastHitAt = {},
		label = label,
		isBroken = false,
	}
	updateLabel(pinata)
	table.insert(drops.pinatas, pinata)
	prompt.Triggered:Connect(function(hitter)
		hit(player, pinata, hitter)
	end)

	TraitContext.fireEffect({ kind = "Pinata", ownerUserId = player.UserId, uid = pet.uid, position = pinata.center })
	TraitContext.notify(player, `🪅 {petName} turned into a piñata! Hit it - visitors can too!`, "info")
	return true
end

function Pinatas.expire(drops: Drops)
	local now = os.clock()
	for index = #drops.pinatas, 1, -1 do
		local pinata = drops.pinatas[index]
		if now >= pinata.expiresAt then
			remove(drops, pinata)
		end
	end
end

return Pinatas
