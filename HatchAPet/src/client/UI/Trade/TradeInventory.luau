--[[
	TradeInventory: "YOUR PETS" in the trade window - every owned pet, best income first.
	Tapping a pet adds it to my offer or takes it out again; pets listed in my booth are
	shaded "LISTED" and can't be offered. The grid is only rebuilt when the pets change.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local PetMath = require(Shared.PetMath)

local Components = require(script.Parent.Parent.Components)
local Notifications = require(script.Parent.Parent.Notifications)
local PanelWidgets = require(script.Parent.Parent.PanelWidgets)
local PetCards = require(script.Parent.Parent.PetCards)
local StateController = require(script.Parent.Parent.Parent.Controllers.StateController)
local Theme = require(script.Parent.Parent.Theme)
local TradeSession = require(script.Parent.TradeSession)

local MAX_CARDS = 80

local TradeInventory = {}

local grid: ScrollingFrame
local cards: { [string]: Frame } = {}
-- The pets drawn now, to skip rebuilding the same grid.
local gridSignature = ""

function TradeInventory.build(content: Frame, position: UDim2, size: UDim2)
	local frame = Components.create("Frame", { Size = size, Position = position, BackgroundTransparency = 1, Parent = content })
	Components.label({ Text = "YOUR PETS - click to add or remove", Size = UDim2.new(1, 0, 0, 20), TextColor3 = Theme.TEXT_DARK, Parent = frame })
	grid = PanelWidgets.scrollGrid(frame, { cellSize = PetCards.CELL_SIZE, topOffset = 24, padding = 6 })
end

local function onPetClicked(uid: string)
	if TradeSession.getOfferedUids()[uid] then
		TradeSession.invoke("UpdateTrade", "removePet", uid)
	elseif TradeSession.getListedUids()[uid] then
		Notifications.toast("That pet is listed in your booth - unlist it first", "info")
	else
		TradeSession.invoke("UpdateTrade", "addPet", uid)
	end
end

-- Every owned pet, best income first (uid breaks ties so the order never jumps).
local function getPetsByIncome(): { any }
	local state = StateController.get()
	local pets = {}
	for _, pet in (state and state.pets or {}) do
		table.insert(pets, pet)
	end
	table.sort(pets, function(first, second)
		local firstIncome, secondIncome = PetMath.getPetIncome(first), PetMath.getPetIncome(second)
		if firstIncome ~= secondIncome then
			return firstIncome > secondIncome
		end
		return first.uid < second.uid
	end)
	return pets
end

local function getSignature(pets: { any }): string
	local uids = {}
	for _, pet in pets do
		table.insert(uids, pet.uid)
	end
	return table.concat(uids, ",")
end

local function rebuildCards(pets: { any })
	Components.clearChildren(grid, { "UICorner", "UIPadding", "UIGridLayout" })
	table.clear(cards)
	for order, pet in pets do
		if order > MAX_CARDS then
			break
		end
		cards[pet.uid] = PetCards.create(grid, pet, {
			layoutOrder = order,
			tag = if pet.isInPen then "PEN" else nil,
			onClick = function()
				onPetClicked(pet.uid)
			end,
		})
	end
end

local function showShades()
	local offered, listed = TradeSession.getOfferedUids(), TradeSession.getListedUids()
	for uid, card in cards do
		PetCards.setShade(card, if offered[uid] then "OFFERED" elseif listed[uid] then "LISTED" else nil)
	end
end

function TradeInventory.render()
	local pets = getPetsByIncome()
	local signature = getSignature(pets)
	if signature ~= gridSignature then
		gridSignature = signature
		rebuildCards(pets)
	end
	showShades()
end

return TradeInventory
