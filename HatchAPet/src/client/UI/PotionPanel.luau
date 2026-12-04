--[[
	Mutation potions window (Config/Potions, server PotionService). One row per mutation,
	one button per potion tier. Two modes:

	  - "Shop": opened from the Potion Stall's prompt in the hub. Buttons buy a potion;
	    the price follows the player's income. Mega potions ask for a second tap.
	  - "Use": opened from an incubating DNA (SpeedUpDialog). Buttons put an owned potion
	    on that DNA; a tier already on it (or a weaker one) shows as active.

	Each button shows the mutation's chance per hatch with that potion and the player's
	current luck, so the odds a potion gives are always disclosed.
]]

local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Events = require(Shared.Config.Events)
local Modifiers = require(Shared.Config.Modifiers)
local NumberFormat = require(Shared.Util.NumberFormat)
local Odds = require(Shared.Odds)
local PetMath = require(Shared.PetMath)
local Pets = require(Shared.Config.Pets)
local Potions = require(Shared.Config.Potions)
local Remotes = require(Shared.Remotes)

local Components = require(script.Parent.Components)
local Notifications = require(script.Parent.Notifications)
local PanelWidgets = require(script.Parent.PanelWidgets)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Theme)
local UIManager = require(script.Parent.UIManager)

local PANEL_NAME = "Potions"
local STALL_PROMPT_NAME = "PotionShopPrompt"
local POTION_COLOR = Color3.fromRGB(150, 70, 230)
local ROW_HEIGHT = 96
local INFO_HEIGHT = 40
local CONFIRM_WINDOW_SECONDS = 3
-- Tiers from this one up ask for a second tap before buying.
local CONFIRM_FROM_TIER = 3

type Mode = "Shop" | "Use"
type TierButton = { button: TextButton, modifierId: string, tier: number }

local PotionPanel = {}

local mode: Mode = "Shop"
local incubatorNumber: number? = nil
local infoLabel: TextLabel
local tierButtons: { TierButton } = {}
local ownedLabels: { [string]: TextLabel } = {}
local confirmKey: string? = nil
local confirmUntil = 0
local isBusy = false

local function getState()
	return StateController.get()
end

local function getOwned(modifierId: string, tier: number): number
	local state = getState()
	local owned = state and state.potions and state.potions.owned
	return (owned and owned[Potions.getKey(modifierId, tier)]) or 0
end

local function isRestricted(): boolean
	local state = getState()
	return state ~= nil and state.potions ~= nil and state.potions.isRestricted == true
end

local function getIncubatingSlot()
	local state = getState()
	local slot = if state and incubatorNumber then state.incubators[tostring(incubatorNumber)] else nil
	if slot and slot.readyAt > workspace:GetServerTimeNow() then
		return slot
	end
	return nil
end

local function getActiveEventId(): string?
	local eventId = workspace:GetAttribute("EventId")
	return if type(eventId) == "string" and eventId ~= "" then eventId else nil
end

-- Same multiplier the server uses on a hatch: luck x the running event's modifier boost.
local function getHatchChanceMultiplier(): number
	local state = getState()
	local luckFactor = if state and state.luckFactor then state.luckFactor else 1
	local serverEvent = Events.ById[getActiveEventId() or ""]
	return luckFactor * (if serverEvent then serverEvent.modifierChanceMultiplier else 1)
end

local function getChanceWithPotion(modifier, tier: number): number
	local multipliers = { [modifier.id] = Potions.TIERS[tier].chanceMultiplier }
	return PetMath.getHatchModifierChance(modifier, getHatchChanceMultiplier(), getActiveEventId(), multipliers)
end

local function describeModifier(modifier): string
	if modifier.eventId then
		local serverEvent = Events.ById[modifier.eventId]
		local eventName = if serverEvent then serverEvent.displayName else modifier.eventId
		return `Weather mutation ({eventName}). With a potion it can roll any time!`
	end
	return `x{modifier.incomeMultiplier} money`
end

-- Button text and colour for one tier in the current mode.
local function getButtonLook(modifier, tier: number): (string, Color3)
	local tierConfig = Potions.TIERS[tier]
	local chanceText = Odds.formatPercent(getChanceWithPotion(modifier, tier))
	-- Three short lines (tier, chance, price/action) so every button scales its text alike.
	local title = `{string.upper(tierConfig.displayName)} x{tierConfig.chanceMultiplier}\n{chanceText} chance`

	if mode == "Use" then
		local slot = getIncubatingSlot()
		local usedTier = slot and slot.potions and slot.potions[modifier.id]
		if usedTier and usedTier >= tier then
			return `{title}\nACTIVE ✓`, Theme.GREEN
		end
		local owned = getOwned(modifier.id, tier)
		if owned > 0 then
			return `{title}\nUSE  (x{owned})`, POTION_COLOR
		end
		return `{title}\nnone owned`, Theme.GREY
	end

	if isRestricted() then
		return `{title}\nunavailable`, Theme.GREY
	end
	local price = Potions.getPrice(modifier.id, tier, StateController.getIncomePerSecond())
	local key = Potions.getKey(modifier.id, tier)
	if confirmKey == key and os.clock() < confirmUntil then
		return `{title}\nSURE? {NumberFormat.money(price)}`, Theme.ORANGE
	end
	local canAfford = StateController.getMoney() >= price
	return `{title}\n{NumberFormat.money(price)}`, if canAfford then POTION_COLOR else Theme.GREY
end

local function refresh()
	if not UIManager.isOpen(PANEL_NAME) then
		return
	end
	if mode == "Use" and not getIncubatingSlot() then
		-- The DNA hatched or was finished: nothing left to use potions on.
		UIManager.close(PANEL_NAME)
		return
	end
	for _, entry in tierButtons do
		local text, color = getButtonLook(Modifiers.get(entry.modifierId), entry.tier)
		Components.setButtonText(entry.button, text)
		Components.setButtonColor(entry.button, color)
	end
	for modifierId, label in ownedLabels do
		local counts = {}
		for _, tierConfig in Potions.TIERS do
			table.insert(counts, `{getOwned(modifierId, tierConfig.tier)}`)
		end
		label.Text = `Owned: {table.concat(counts, " / ")}`
	end
end

local function invoke(remoteName: string, ...: any)
	isBusy = true
	local arguments = table.pack(...)
	task.spawn(function()
		local isOk = pcall(function()
			return Remotes.getFunction(remoteName):InvokeServer(table.unpack(arguments, 1, arguments.n))
		end)
		isBusy = false
		if not isOk then
			Notifications.toast("Something went wrong, try again!", "error")
		end
		refresh()
	end)
end

local function onBuyClicked(modifierId: string, tier: number)
	if isRestricted() then
		Notifications.toast("Sorry, potions are unavailable in your region.", "error")
		return
	end
	local price = Potions.getPrice(modifierId, tier, StateController.getIncomePerSecond())
	if StateController.getMoney() < price then
		Notifications.toast(`You need {NumberFormat.money(price)}!`, "error")
		return
	end
	local key = Potions.getKey(modifierId, tier)
	if tier >= CONFIRM_FROM_TIER and (confirmKey ~= key or os.clock() >= confirmUntil) then
		confirmKey = key
		confirmUntil = os.clock() + CONFIRM_WINDOW_SECONDS
		refresh()
		return
	end
	confirmKey = nil
	invoke("BuyPotion", modifierId, tier)
end

local function onUseClicked(modifierId: string, tier: number)
	local slot = getIncubatingSlot()
	local usedTier = slot and slot.potions and slot.potions[modifierId]
	if not slot or (usedTier and usedTier >= tier) then
		return
	end
	if getOwned(modifierId, tier) < 1 then
		Notifications.toast("Buy potions at the Potion Stall in the middle of the map!", "info")
		return
	end
	invoke("UsePotion", incubatorNumber, modifierId, tier)
end

local function onTierClicked(modifierId: string, tier: number)
	if isBusy then
		return
	end
	if mode == "Use" then
		onUseClicked(modifierId, tier)
	else
		onBuyClicked(modifierId, tier)
	end
end

local function buildRow(list: ScrollingFrame, modifier, order: number)
	local card = PanelWidgets.card(list, { color = Theme.PANEL, layoutOrder = order, size = UDim2.new(1, -8, 0, ROW_HEIGHT) })
	Components.label({
		Text = `<font color="#{modifier.color:ToHex()}">🧪 {modifier.displayName}</font>`,
		Size = UDim2.new(0.3, -12, 0, 30),
		Position = UDim2.fromOffset(12, 8),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = card,
	})
	Components.label({
		Text = describeModifier(modifier),
		Size = UDim2.new(0.3, -12, 0, 30),
		Position = UDim2.fromOffset(12, 38),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		TextColor3 = Theme.TEXT_DARK,
		Parent = card,
	})
	ownedLabels[modifier.id] = Components.label({
		Text = "",
		Size = UDim2.new(0.3, -12, 0, 18),
		Position = UDim2.fromOffset(12, 70),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextColor3 = Theme.TEXT_DARK,
		Parent = card,
	})

	local tierCount = #Potions.TIERS
	for index, tierConfig in Potions.TIERS do
		local button = Components.button({
			text = "",
			color = POTION_COLOR,
			size = UDim2.new(0.7 / tierCount, -10, 1, -16),
			position = UDim2.new(0.3 + 0.7 * (index - 1) / tierCount, 0, 0, 8),
			parent = card,
			onClick = function()
				onTierClicked(modifier.id, tierConfig.tier)
			end,
		})
		table.insert(tierButtons, { button = button, modifierId = modifier.id, tier = tierConfig.tier })
	end
end

local function updateInfo()
	if mode == "Use" then
		local slot = getIncubatingSlot()
		local species = slot and Pets.get(slot.petId)
		local name = if species then species.displayName else "DNA"
		infoLabel.Text = `Pick a potion for your <b>{name}</b> DNA (incubator {incubatorNumber}). It boosts that mutation when it hatches!`
	else
		infoLabel.Text = "Buy potions here, then use them on an incubating DNA (press its incubator) to boost its mutations!"
	end
end

local function open(newMode: Mode, number: number?)
	mode = newMode
	incubatorNumber = number
	confirmKey = nil
	UIManager.open(PANEL_NAME)
	updateInfo()
	refresh()
end

function PotionPanel.openShop()
	open("Shop", nil)
end

-- Opens the potions the player owns, to use on incubating DNA `number`.
function PotionPanel.openForIncubator(number: number)
	open("Use", number)
end

function PotionPanel.start()
	local window = UIManager.createWindow({ name = PANEL_NAME, title = "POTIONS", icon = "🧪", color = POTION_COLOR, size = Vector2.new(820, 560) })
	local content = window.content

	infoLabel = Components.label({
		Text = "",
		Size = UDim2.new(1, 0, 0, INFO_HEIGHT - 6),
		TextWrapped = true,
		TextColor3 = Theme.TEXT_DARK,
		Parent = content,
	})
	local list = PanelWidgets.scrollList(content, INFO_HEIGHT)
	for order, modifier in Modifiers.List do
		buildRow(list, modifier, order)
	end

	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.Name == STALL_PROMPT_NAME then
			PotionPanel.openShop()
		end
	end)
	StateController.changed:connect(function()
		if UIManager.isOpen(PANEL_NAME) then
			updateInfo()
		end
		refresh()
	end)
	StateController.moneyChanged:connect(refresh)
end

return PotionPanel
