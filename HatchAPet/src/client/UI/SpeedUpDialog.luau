--[[
	"Finish now?" dialog for an incubating DNA, opened by the incubator's prompt
	(server event "OpenSpeedUp").

	Two ways to finish, side by side: crystals (the price follows the time left and
	drops live while the dialog is open) or the Robux Instant Hatch. Without enough
	crystals the crystal button leads to the packs that cover the difference. The note
	also reminds the player of the free options (wait, or a visitor's help).

	Below them, the potion button opens the player's mutation potions for this DNA
	(PotionPanel) and lists the potions already on it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Crystals = require(Shared.Config.Crystals)
local Economy = require(Shared.Config.Economy)
local Modifiers = require(Shared.Config.Modifiers)
local NumberFormat = require(Shared.Util.NumberFormat)
local PetMath = require(Shared.PetMath)
local Pets = require(Shared.Config.Pets)
local Potions = require(Shared.Config.Potions)
local Remotes = require(Shared.Remotes)

local Components = require(script.Parent.Components)
local Notifications = require(script.Parent.Notifications)
local PanelWidgets = require(script.Parent.PanelWidgets)
local PotionPanel = require(script.Parent.PotionPanel)
local ShopPanel = require(script.Parent.ShopPanel)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Theme)
local UIManager = require(script.Parent.UIManager)

local PANEL_NAME = "SpeedUp"
local REFRESH_SECONDS = 0.25
local CONFIRM_WINDOW_SECONDS = 3
-- Bigger crystal spends ask for a second tap.
local CONFIRM_FROM_PRICE = 50
local SKIP_PRODUCT_KEY = "SkipIncubator"

local SpeedUpDialog = {}

local incubatorNumber: number? = nil
local viewportHolder: Frame
local renderedPetId = ""
local titleLabel: TextLabel
local timerLabel: TextLabel
local progressFill: Frame
local crystalButton: TextButton
local balanceLabel: TextLabel
local robuxButton: TextButton
local potionButton: TextButton
local confirmUntil = 0
local isBusy = false

local function getSlot()
	local state = StateController.get()
	return if state and incubatorNumber then state.incubators[tostring(incubatorNumber)] else nil
end

local function getRemaining(slot): number
	return slot.readyAt - workspace:GetServerTimeNow()
end

local function renderPet(slot)
	if slot.petId == renderedPetId then
		return
	end
	renderedPetId = slot.petId
	Components.clearChildren(viewportHolder, { "UICorner" })
	Components.petViewport(viewportHolder, slot.petId)
	local rarity = PetMath.getRarityOf(slot.petId)
	titleLabel.Text = `<font color="#{rarity.color:ToHex()}">{Pets.get(slot.petId).displayName}</font> DNA`
end

-- "🧪 Gold (Big), Shiny (Small)" for the potions already on the DNA, in Modifiers order.
local function describeUsedPotions(slot): string?
	local parts = {}
	for _, modifier in Modifiers.List do
		local tier = slot.potions and slot.potions[modifier.id]
		local tierConfig = tier and Potions.getTier(tier)
		if tierConfig then
			table.insert(parts, `{modifier.displayName} ({tierConfig.displayName})`)
		end
	end
	return if #parts > 0 then table.concat(parts, ", ") else nil
end

local function refresh()
	if not UIManager.isOpen(PANEL_NAME) then
		return
	end
	local slot = getSlot()
	local remaining = if slot then getRemaining(slot) else 0
	if not slot or remaining <= 0 then
		-- Hatched, finished or moved on: nothing left to speed up.
		UIManager.close(PANEL_NAME)
		return
	end
	renderPet(slot)

	local total = math.max(1, slot.readyAt - slot.startedAt)
	progressFill.Size = UDim2.fromScale(math.clamp(1 - remaining / total, 0, 1), 1)
	timerLabel.Text = `⏳ {NumberFormat.duration(remaining)} left`

	local price = Crystals.getIncubatorSpeedUpCost(remaining)
	local balance = StateController.getCrystals()
	local isConfirming = os.clock() < confirmUntil
	if balance >= price then
		Components.setButtonText(crystalButton, if isConfirming then `SURE? {Crystals.format(price)}` else `⚡ FINISH  {Crystals.format(price)}`)
		Components.setButtonColor(crystalButton, if isConfirming then Theme.ORANGE else Theme.darken(Theme.CRYSTAL, 0.2))
	else
		Components.setButtonText(crystalButton, `GET 💎  (need {price})`)
		Components.setButtonColor(crystalButton, Theme.PURPLE)
	end
	balanceLabel.Text = `You have {Crystals.format(balance)}`
	Components.setButtonText(robuxButton, `⚡ FINISH  {ShopPanel.getRobuxPriceText(SKIP_PRODUCT_KEY)}`)
	local usedPotions = describeUsedPotions(slot)
	Components.setButtonText(potionButton, if usedPotions then `🧪 POTIONS: {usedPotions}` else "🧪 USE A MUTATION POTION")
end

local function onCrystalClicked()
	local slot = getSlot()
	if not slot or isBusy or not incubatorNumber then
		return
	end
	local price = Crystals.getIncubatorSpeedUpCost(getRemaining(slot))
	local balance = StateController.getCrystals()
	if balance < price then
		ShopPanel.openCrystals(price - balance)
		return
	end
	if price >= CONFIRM_FROM_PRICE and os.clock() >= confirmUntil then
		confirmUntil = os.clock() + CONFIRM_WINDOW_SECONDS
		refresh()
		return
	end
	confirmUntil = 0
	isBusy = true
	local number = incubatorNumber
	task.spawn(function()
		local isOk = pcall(function()
			return Remotes.getFunction("SpeedUpIncubator"):InvokeServer(number)
		end)
		isBusy = false
		if not isOk then
			Notifications.toast("Something went wrong, try again!", "error")
		end
		refresh()
	end)
end

local function onRobuxClicked()
	if incubatorNumber then
		Remotes.getEvent("PromptProduct"):FireServer(SKIP_PRODUCT_KEY, { incubatorNumber = incubatorNumber })
	end
end

function SpeedUpDialog.openIncubator(number: number)
	incubatorNumber = number
	renderedPetId = ""
	confirmUntil = 0
	UIManager.open(PANEL_NAME)
	refresh()
end

function SpeedUpDialog.start()
	local window = UIManager.createWindow({ name = PANEL_NAME, title = "SPEED UP", icon = "⚡", color = Theme.ORANGE, size = Vector2.new(620, 440) })
	local content = window.content

	viewportHolder = Components.create("Frame", {
		Size = UDim2.fromOffset(160, 160),
		BackgroundColor3 = Theme.OUTLINE,
		BackgroundTransparency = 0.6,
		Parent = content,
	}, { Components.corner(16) })
	titleLabel = Components.label({ Text = "", Size = UDim2.new(1, -180, 0, 40), Position = UDim2.fromOffset(180, 6), TextXAlignment = Enum.TextXAlignment.Left, Parent = content })
	timerLabel = Components.label({ Text = "", Size = UDim2.new(1, -180, 0, 32), Position = UDim2.fromOffset(180, 52), TextXAlignment = Enum.TextXAlignment.Left, TextColor3 = Theme.TEXT_DARK, Parent = content })
	progressFill = PanelWidgets.progressBar(content, { size = UDim2.new(1, -180, 0, 24), position = UDim2.fromOffset(180, 92), color = Theme.ORANGE, progress = 0 })
	Components.label({
		Text = `Free: wait (the price drops as it runs) or get a visitor's help (-{math.floor(Economy.INCUBATOR_HELP_TIME_REDUCTION * 100)}%)!`,
		Size = UDim2.new(1, -180, 0, 36),
		Position = UDim2.fromOffset(180, 124),
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		TextColor3 = Theme.TEXT_DARK,
		Parent = content,
	})

	crystalButton = Components.button({
		text = "",
		color = Theme.CRYSTAL,
		size = UDim2.new(0.5, -8, 0, 64),
		position = UDim2.fromOffset(0, 176),
		parent = content,
		onClick = onCrystalClicked,
	})
	balanceLabel = Components.label({ Text = "", Size = UDim2.new(0.5, -8, 0, 24), Position = UDim2.fromOffset(0, 246), TextColor3 = Theme.TEXT_DARK, Parent = content })
	robuxButton = Components.button({
		text = "",
		color = Theme.GREEN,
		size = UDim2.new(0.5, -8, 0, 64),
		position = UDim2.new(0.5, 8, 0, 176),
		parent = content,
		onClick = onRobuxClicked,
	})
	Components.label({ Text = "Instant Hatch", Size = UDim2.new(0.5, -8, 0, 24), Position = UDim2.new(0.5, 8, 0, 246), TextColor3 = Theme.TEXT_DARK, Parent = content })
	potionButton = Components.button({
		text = "",
		color = Color3.fromRGB(150, 70, 230),
		size = UDim2.new(1, 0, 0, 56),
		position = UDim2.fromOffset(0, 284),
		parent = content,
		onClick = function()
			if incubatorNumber then
				PotionPanel.openForIncubator(incubatorNumber)
			end
		end,
	})

	Remotes.getEvent("OpenSpeedUp").OnClientEvent:Connect(function(kind, target)
		if kind == "Incubator" and type(target) == "number" then
			SpeedUpDialog.openIncubator(target)
		end
	end)
	StateController.changed:connect(refresh)
	StateController.moneyChanged:connect(refresh)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(deltaTime)
		elapsed += deltaTime
		if elapsed >= REFRESH_SECONDS then
			elapsed = 0
			refresh()
		end
	end)
end

return SpeedUpDialog
