--[[
	First-time tutorial that walks the player through the whole game loop.

	The current step is derived from the player's state every few frames instead of being
	stored, so it survives rejoining and never gets out of sync:

	  1 Go to the DNA machine        -> trail + arrow to the machine
	  2 Spin and buy a DNA           -> pointing hand on SPIN / BUY
	  3 Put the DNA in an incubator  -> trail + arrow to a free incubator
	  4 Wait for it to hatch         -> countdown (the first hatch is fast)
	  5 Hatch the pet                -> trail + arrow to the incubator
	  6 Collect money at the pad     -> trail + arrow to the collect pad
	  then the tutorial ends (with a small reward) and a recap of the loop shows briefly.

	This module runs the flow; the pieces live in UI/TutorialParts:
	  TutorialSteps   which step the player is on
	  TutorialCard    the step card on top and the pointing hand
	  TutorialRecap   the end-of-tutorial recap
	  WorldGuide      trail, arrow and highlight in the world
]]

local RunService = game:GetService("RunService")

local Shared = game:GetService("ReplicatedStorage").Shared
local Remotes = require(Shared.Remotes)

local Components = require(script.Parent.Components)
local SoundController = require(script.Parent.Parent.Controllers.SoundController)
local StateController = require(script.Parent.Parent.Controllers.StateController)
local TutorialCard = require(script.Parent.TutorialParts.TutorialCard)
local TutorialRecap = require(script.Parent.TutorialParts.TutorialRecap)
local TutorialSteps = require(script.Parent.TutorialParts.TutorialSteps)
local WorldGuide = require(script.Parent.TutorialParts.WorldGuide)

local STEP_REFRESH_SECONDS = 0.2

local Tutorial = {}

local hasEnded = false
local currentStep: TutorialSteps.Step? = nil
local lastStepId: string? = nil

-- Ending ---------------------------------------------------------------------------------------

local function completeTutorial(wasSkipped: boolean)
	if hasEnded then
		return
	end
	hasEnded = true
	Remotes.getEvent("CompleteTutorial"):FireServer(wasSkipped)
	TutorialCard.hide()
	WorldGuide.hide()
end

-- Collecting the first money closes the loop, so the tutorial ends right there (reward
-- included); the recap only shows briefly.
local function finishWithRecap()
	completeTutorial(false)
	TutorialRecap.show()
end

-- Steps ----------------------------------------------------------------------------------------

local function getStep(): TutorialSteps.Step?
	local state = StateController.get()
	if hasEnded or not state then
		return nil
	end
	return TutorialSteps.get(state)
end

-- A new step pops in with a sound.
local function announceIfNew(step: TutorialSteps.Step?)
	local stepId = step and step.id
	if stepId == lastStepId then
		return
	end
	lastStepId = stepId
	if step then
		SoundController.play("TutorialStep")
		TutorialCard.popIn()
	end
end

local function showStep(nextStep: TutorialSteps.Step?)
	local step = nextStep
	if step and step.id == "Recap" then
		finishWithRecap()
		step = nil
	end
	currentStep = step
	TutorialCard.show(step)
	announceIfNew(step)
end

-- The guides move every frame; the step is only worked out again a few times a second.
local function followEveryFrame()
	local sinceRefresh = STEP_REFRESH_SECONDS
	RunService.Heartbeat:Connect(function(deltaTime)
		sinceRefresh += deltaTime
		if sinceRefresh >= STEP_REFRESH_SECONDS then
			sinceRefresh = 0
			showStep(getStep())
		end

		local now = os.clock()
		local step = currentStep
		if step then
			WorldGuide.update(step.target, now)
			TutorialCard.updatePointer(step.pointAt, now)
		else
			WorldGuide.hide()
			TutorialCard.updatePointer(nil, now)
		end
	end)
end

function Tutorial.start()
	local screenGui = Components.screenGui("Tutorial", 40)
	TutorialCard.build(screenGui, function()
		completeTutorial(true)
	end)
	TutorialRecap.build(screenGui)
	WorldGuide.build()
	followEveryFrame()
end

return Tutorial
