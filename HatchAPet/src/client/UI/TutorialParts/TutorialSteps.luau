--[[
	TutorialSteps: which tutorial step the player is on, worked out from their state (never
	stored, so it survives rejoining and never gets out of sync). Later steps are checked
	first, so the player always sees the furthest step they reached:

	  5 Hatch     an incubator is ready           -> arrow to that incubator
	  4 Wait      a DNA is incubating             -> countdown, arrow to the incubator
	  3 Insert    holding a DNA                   -> arrow to a free incubator
	  6 Collect   has a pet, never collected yet  -> arrow to the collect pad
	    Recap     has a pet and collected money   -> the tutorial is done
	  3 HoldDna   owns a DNA but doesn't hold it  -> hand on the Pets button
	  2 Spin      the DNA machine panel is open   -> hand on BUY (or SPIN!)
	  1 GoToMachine                               -> arrow to the DNA machine
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Economy = require(Shared.Config.Economy)
local NumberFormat = require(Shared.Util.NumberFormat)

local UIManager = require(script.Parent.Parent.UIManager)
local WorldController = require(script.Parent.Parent.Parent.Controllers.WorldController)

local localPlayer = Players.LocalPlayer

export type Step = {
	id: string,
	number: number?,
	title: string?,
	text: string?,
	target: BasePart?, -- world guide: trail + arrow to this part
	pointAt: GuiObject?, -- screen guide: pointing hand on this button
}

local TutorialSteps = {
	TOTAL = 6,
}

-- Finding things ---------------------------------------------------------------------------------

local function isTouchOnly(): boolean
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

-- How to use a prompt on this device.
local function pressText(): string
	return if isTouchOnly() then "TAP the button" else "press <b>[E]</b>"
end

local function findPlotPart(path: { string }): BasePart?
	local current: Instance? = WorldController.getOwnPlot()
	for _, name in path do
		current = current and current:FindFirstChild(name)
	end
	return if current and current:IsA("BasePart") then current else nil
end

local function getIncubatorBase(number: number?): BasePart?
	return if number then findPlotPart({ "Incubators", `Incubator{number}`, "Base" }) else nil
end

local function getFirstEmptyIncubator(state): number?
	for number = 1, Economy.INCUBATOR_MAX_COUNT do
		local key = tostring(number)
		if state.unlockedIncubators and state.unlockedIncubators[key] and not state.incubators[key] then
			return number
		end
	end
	return nil
end

-- Returns (readyNumber, incubatingNumber, incubatingReadyAt).
local function getIncubatorProgress(state): (number?, number?, number)
	local now = workspace:GetServerTimeNow()
	local incubatingNumber, incubatingReadyAt = nil, 0
	for key, slot in state.incubators do
		local number = tonumber(key)
		if now >= slot.readyAt then
			return number, nil, 0
		end
		incubatingNumber, incubatingReadyAt = number, slot.readyAt
	end
	return nil, incubatingNumber, incubatingReadyAt
end

-- A visible GUI object at this path under PlayerGui.
local function findButton(path: { string }): GuiObject?
	local current: Instance? = localPlayer:FindFirstChild("PlayerGui")
	for _, name in path do
		current = current and current:FindFirstChild(name)
	end
	return if current and current:IsA("GuiObject") and current.Visible then current else nil
end

-- Steps ------------------------------------------------------------------------------------------

local function hatchStep(incubatorNumber: number): Step
	return {
		id = "Hatch",
		number = 5,
		title = "HATCH YOUR PET! 🐣",
		text = `It's ready! Go to the incubator and {pressText()} to hatch it!`,
		target = getIncubatorBase(incubatorNumber),
	}
end

local function waitStep(incubatorNumber: number, readyAt: number): Step
	local remaining = math.max(0, readyAt - workspace:GetServerTimeNow())
	return {
		id = "Wait",
		number = 4,
		title = "YOUR PET IS GROWING... ⏳",
		text = `It hatches in <font color="#78FF5A">{NumberFormat.duration(remaining)}</font>. Stay close to the incubator!`,
		target = getIncubatorBase(incubatorNumber),
	}
end

local function insertStep(state): Step
	return {
		id = "Insert",
		number = 3,
		title = "INCUBATE YOUR DNA 🥚",
		text = `Follow the arrow to the INCUBATOR and {pressText()} to put your DNA in.`,
		target = getIncubatorBase(getFirstEmptyIncubator(state)),
	}
end

local function collectStep(): Step
	return {
		id = "Collect",
		number = 6,
		title = "COLLECT YOUR MONEY 💰",
		text = "Pets in your pen make money every second. Step on the <font color=\"#78FF5A\">GREEN PAD</font> to collect it!",
		target = findPlotPart({ "CollectPad" }),
	}
end

local function holdDnaStep(): Step
	return {
		id = "HoldDna",
		number = 3,
		title = "HOLD YOUR DNA 🧬",
		text = "Open <b>Pets</b>, go to the <b>DNA</b> tab and press <b>HOLD</b>.",
		pointAt = findButton({ "Hud", "Menu", "Pets" }),
	}
end

local function spinStep(): Step
	local buyButton = findButton({ "Panels", "Spin", "Content", "BUY" })
	return {
		id = "Spin",
		number = 2,
		title = "SPIN, then BUY a pet you like! 🧬",
		text = "Press <b>SPIN!</b> Like the pet? Press <b>BUY</b>. If not, <b>SKIP & SPIN</b> again!",
		pointAt = buyButton or findButton({ "Panels", "Spin", "Content", "SPIN!" }),
	}
end

local function goToMachineStep(): Step
	return {
		id = "GoToMachine",
		number = 1,
		title = "GET YOUR FIRST PET!",
		text = `Follow the arrow to the <font color="#FF3FA4">DNA MACHINE</font> and {pressText()}.`,
		target = findPlotPart({ "DnaMachine", "Body" }),
	}
end

local function hasCollectedMoney(state): boolean
	return (state.stats and state.stats.MoneyCollected or 0) > 0
end

-- The step for this state, or nil once the tutorial is completed.
function TutorialSteps.get(state): Step?
	if state.tutorialCompleted then
		return nil
	end
	local readyNumber, incubatingNumber, readyAt = getIncubatorProgress(state)
	if readyNumber then
		return hatchStep(readyNumber)
	elseif incubatingNumber then
		return waitStep(incubatingNumber, readyAt)
	elseif state.heldDna then
		return insertStep(state)
	elseif next(state.pets) ~= nil then
		return if hasCollectedMoney(state) then { id = "Recap" } else collectStep()
	elseif #state.dnaInventory > 0 then
		return holdDnaStep()
	elseif UIManager.isOpen("Spin") then
		return spinStep()
	end
	return goToMachineStep()
end

return table.freeze(TutorialSteps)
