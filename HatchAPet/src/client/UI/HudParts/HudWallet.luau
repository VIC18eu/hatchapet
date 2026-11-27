--[[
	HudWallet: the money (amount + income per second, with the friend bonus) and, right
	above it, the crystal balance (tap it to buy more, in the zoo where the shop is).

	It sits in the bottom-right corner, right-aligned. On compact touch screens it moves
	left of Roblox's touch jump button so the button never covers it.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Crystals = require(Shared.Config.Crystals)
local Economy = require(Shared.Config.Economy)
local NumberFormat = require(Shared.Util.NumberFormat)
local Worlds = require(Shared.Config.Worlds)

local Components = require(script.Parent.Parent.Components)
local Layout = require(script.Parent.Parent.Layout)
local ShopPanel = require(script.Parent.Parent.ShopPanel)
local StateController = require(script.Parent.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Parent.Theme)
local HudSession = require(script.Parent.HudSession)

local MONEY_SIZE = Vector2.new(340, 100)
local CRYSTAL_SIZE = Vector2.new(210, 50)
local CRYSTAL_GAP = 4
local WIDE_MARGIN = 16
local FIT_MARGIN = 8
-- Roblox's touch jump button (TouchGui): its width from the right edge, small and normal.
local SMALL_TOUCH_SCREEN = 500
local JUMP_BUTTON_RESERVE_SMALL = 100
local JUMP_BUTTON_RESERVE = 180

local HudWallet = {}

local moneyContainer: Frame
local moneyLabel: TextLabel
local incomeLabel: TextLabel
local crystalContainer: Frame
local crystalButton: TextButton

-- Building --------------------------------------------------------------------------------------

local function buildMoney()
	moneyContainer = Components.create("Frame", {
		Name = "Money",
		Size = UDim2.fromOffset(MONEY_SIZE.X, MONEY_SIZE.Y),
		BackgroundTransparency = 1,
		Parent = HudSession.screenGui,
	})
	Components.adaptiveScale(moneyContainer)
	-- Right-aligned (it lives in the bottom-right corner): amount, then the icon.
	Components.icon("Money", { Size = UDim2.fromOffset(64, 64), Position = UDim2.new(1, -64, 0, 0), Parent = moneyContainer })
	moneyLabel = Components.label({
		Name = "Amount",
		Text = "$0",
		Size = UDim2.fromOffset(270, 60),
		Position = UDim2.new(1, -340, 0, 2),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Theme.MONEY,
		Parent = moneyContainer,
	})
	incomeLabel = Components.label({
		Name = "Income",
		Text = "+$0/s",
		Size = UDim2.fromOffset(270, 30),
		Position = UDim2.new(1, -344, 0, 64),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = Theme.YELLOW,
		Parent = moneyContainer,
	})
end

local function onCrystalsClicked()
	if not Worlds.isTradeWorld() then
		ShopPanel.openTab("Crystals")
	end
end

local function buildCrystals()
	crystalContainer = Components.create("Frame", {
		Name = "Crystals",
		Size = UDim2.fromOffset(CRYSTAL_SIZE.X, CRYSTAL_SIZE.Y),
		BackgroundTransparency = 1,
		Parent = HudSession.screenGui,
	})
	Components.adaptiveScale(crystalContainer)
	crystalButton = Components.button({
		text = "0",
		icon = "Crystal",
		color = Theme.darken(Theme.CRYSTAL, 0.25),
		size = UDim2.fromScale(1, 1),
		parent = crystalContainer,
		onClick = onCrystalsClicked,
	})
end

function HudWallet.build()
	buildMoney()
	buildCrystals()
end

-- Showing ---------------------------------------------------------------------------------------

-- "+$1.2K/s", plus "👥+10%" while a friend is in the server.
local function getIncomeText(): string
	local incomeText = `+{NumberFormat.moneyPerSecond(StateController.getIncomePerSecond())}`
	if StateController.getFriendsInServer() > 0 then
		local percent = math.round(Economy.FRIEND_INCOME_BONUS * 100)
		incomeText ..= ` <font color="#{Theme.CYAN:ToHex()}">👥+{percent}%</font>`
	end
	return incomeText
end

function HudWallet.refresh()
	moneyLabel.Text = NumberFormat.money(StateController.getMoney())
	local crystalsText = Crystals.formatAmount(StateController.getCrystals())
	-- The "➕" says "tap to buy more", which only works where the shop is.
	Components.setButtonText(crystalButton, if Worlds.isTradeWorld() then crystalsText else `{crystalsText}  ➕`)
	incomeLabel.Text = getIncomeText()
end

-- Screen pixels between the wallet and the right edge.
local function getRightMargin(isCompact: boolean): number
	if not isCompact then
		return WIDE_MARGIN
	end
	if not Layout.isTouchPrimary() then
		return HudSession.EDGE
	end
	local screenSize = Layout.getSafeSize()
	local isSmallScreen = math.min(screenSize.X, screenSize.Y) <= SMALL_TOUCH_SCREEN
	return if isSmallScreen then JUMP_BUTTON_RESERVE_SMALL else JUMP_BUTTON_RESERVE
end

-- Places the wallet in the bottom-right corner; returns how high it reaches from the
-- bottom of the screen (screen pixels), so other pieces can stay above it.
function HudWallet.place(isCompact: boolean): number
	local moneyHeight = MONEY_SIZE.Y * Layout.fitScale(MONEY_SIZE, FIT_MARGIN)
	local crystalHeight = CRYSTAL_SIZE.Y * Layout.fitScale(CRYSTAL_SIZE, FIT_MARGIN)
	local right = getRightMargin(isCompact)
	local bottom = if isCompact then HudSession.EDGE else WIDE_MARGIN
	moneyContainer.AnchorPoint = Vector2.new(1, 1)
	moneyContainer.Position = UDim2.new(1, -right, 1, -bottom)
	crystalContainer.AnchorPoint = Vector2.new(1, 1)
	crystalContainer.Position = UDim2.new(1, -right, 1, -(bottom + moneyHeight + CRYSTAL_GAP))
	return bottom + moneyHeight + CRYSTAL_GAP + crystalHeight
end

function HudWallet.setVisible(isVisible: boolean)
	moneyContainer.Visible = isVisible
	crystalContainer.Visible = isVisible
end

return HudWallet
