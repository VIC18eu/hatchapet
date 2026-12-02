--[[
	Client-side world presentation (purely cosmetic, never replicated):
	  - pets wander and hop inside their pen, flap wings, wag tails, floaters bob
	    (and run while a Stampede sets their "RushUntil" attribute)
	  - rainbow / aura modifier animation
	  - DNA machine helix and incubator capsules spin
	  - prompts on other players' plots are hidden, except incubator help prompts
	    (shown to visitors while an incubator can still be helped) and piñatas, which
	    everyone can hit
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")

local Signal = require(game:GetService("ReplicatedStorage").Shared.Util.Signal)

local localPlayer = Players.LocalPlayer

local ANIMATION_RANGE = 160
local WALK_SPEED = 3.5
local TURN_SPEED = 6
local HOP_HEIGHT = 0.35
local HOP_FREQUENCY = 9
local IDLE_TIME_RANGE = { 1.5, 5 }
-- Stampede ability: while a pet's "RushUntil" attribute (server time) is ahead, it runs
-- this many times faster, hops higher and never stops to idle.
local RUSH_SPEED_MULTIPLIER = 4
local RUSH_HOP_MULTIPLIER = 1.8
local CAPSULE_SPIN_SPEED = 1.2
-- Incubator labels: readable across your own plot, only up close on other plots.
local OWN_LABEL_DISTANCE = 150
local VISITED_LABEL_DISTANCE = 45
local HELP_PROMPT_NAME = "HelpPrompt"
-- Prompts every player sees on any plot.
local PUBLIC_PROMPT_NAMES = { PinataPrompt = true }

-- Pet idle animation: wings flap, fins paddle, tails wag, floaters bob.
local WING_SPEED = 7
local WING_AMPLITUDE = math.rad(28)
local FIN_SPEED = 3
local FIN_AMPLITUDE = math.rad(15)
local TAIL_SPEED = 3.5
local TAIL_AMPLITUDE = math.rad(18)
local FLOAT_SPEED = 1.6
local FLOAT_BOB = 0.45

type AnimationKind = "Wing" | "Fin" | "Tail"

-- A part that swings around a hinge on the body; offsets are relative to the pet pivot.
type AnimatedPart = {
	part: BasePart,
	kind: AnimationKind,
	offset: CFrame,
	hinge: Vector3,
	side: number,
}

type WanderState = {
	model: Model,
	position: Vector3,
	yaw: number,
	target: Vector3?,
	idleUntil: number,
	hopPhase: number,
	animationPhase: number,
	animatedParts: { AnimatedPart },
	isFloating: boolean,
	rainbowHighlight: Highlight?,
	auraRing: BasePart?,
}

-- Each bead keeps its offset from the tube centre, so the spin never depends on the
-- helix model's pivot (a wrong pivot made the helixes orbit the whole map).
type HelixSpin = {
	center: CFrame,
	speed: number,
	beads: { { part: BasePart, offset: CFrame } },
}

local WorldController = {
	spinPromptTriggered = Signal.new(),
}

local plotsFolder: Folder
local wanderStates: { [Model]: WanderState } = {}
local helixSpins: { HelixSpin } = {}
local capsules: { [BasePart]: CFrame } = {}
local random = Random.new()

local function isOwnPlot(plot: Instance): boolean
	return plot:GetAttribute("OwnerUserId") == localPlayer.UserId
end

local function getPlotOf(instance: Instance): Instance?
	local current = instance
	while current and current.Parent ~= plotsFolder do
		current = current.Parent
	end
	return current
end

-- Prompts -------------------------------------------------------------------------

-- The incubator model a help prompt belongs to (it carries State / Helped attributes).
local function getIncubatorOf(prompt: ProximityPrompt): Instance?
	local current = prompt.Parent
	while current and current ~= plotsFolder do
		if current:GetAttribute("IncubatorNumber") then
			return current
		end
		current = current.Parent
	end
	return nil
end

--[[
	Help prompts are the visitors' prompts: shown on other players' plots while the
	incubator is incubating and nobody helped it yet. Every other plot prompt is the
	owner's only.
]]
local function refreshPrompt(plot: Instance, prompt: ProximityPrompt)
	if PUBLIC_PROMPT_NAMES[prompt.Name] then
		prompt.Enabled = true
		return
	end
	if prompt.Name ~= HELP_PROMPT_NAME then
		prompt.Enabled = isOwnPlot(plot)
		return
	end
	local incubator = getIncubatorOf(prompt)
	local hasOwner = (plot:GetAttribute("OwnerUserId") or 0) ~= 0
	prompt.Enabled = incubator ~= nil
		and hasOwner
		and not isOwnPlot(plot)
		and incubator:GetAttribute("State") == "Incubating"
		and incubator:GetAttribute("Helped") ~= true
end

local function watchHelpPrompt(plot: Instance, prompt: ProximityPrompt)
	local incubator = getIncubatorOf(prompt)
	if incubator then
		for _, attributeName in { "State", "Helped" } do
			incubator:GetAttributeChangedSignal(attributeName):Connect(function()
				refreshPrompt(plot, prompt)
			end)
		end
	end
	refreshPrompt(plot, prompt)
end

local function refreshPlotPrompts(plot: Instance)
	local isOwn = isOwnPlot(plot)
	for _, descendant in plot:GetDescendants() do
		if descendant:IsA("ProximityPrompt") then
			refreshPrompt(plot, descendant)
		elseif descendant:IsA("BillboardGui") and descendant.Name == "StatusBillboard" then
			descendant.MaxDistance = if isOwn then OWN_LABEL_DISTANCE else VISITED_LABEL_DISTANCE
		end
	end
end

local function watchPlotPrompts(plot: Instance)
	for _, descendant in plot:GetDescendants() do
		if descendant:IsA("ProximityPrompt") and descendant.Name == HELP_PROMPT_NAME then
			watchHelpPrompt(plot, descendant)
		end
	end
	refreshPlotPrompts(plot)
	plot:GetAttributeChangedSignal("OwnerUserId"):Connect(function()
		refreshPlotPrompts(plot)
	end)
	-- Streaming brings parts (and their prompts) in as the player walks around.
	plot.DescendantAdded:Connect(function(descendant)
		if not descendant:IsA("ProximityPrompt") then
			return
		end
		if descendant.Name == HELP_PROMPT_NAME then
			watchHelpPrompt(plot, descendant)
		else
			refreshPrompt(plot, descendant)
		end
	end)
end

-- Pet wandering ---------------------------------------------------------------------

local function getPenBounds(petsFolder: Instance): (Vector3?, number)
	return petsFolder:GetAttribute("PenCenter"), petsFolder:GetAttribute("PenHalfSize") or 5
end

local function pickTarget(state: WanderState): Vector3?
	local center, halfSize = getPenBounds(state.model.Parent :: Instance)
	if not center then
		return nil
	end
	return Vector3.new(
		center.X + random:NextNumber(-halfSize, halfSize),
		state.position.Y,
		center.Z + random:NextNumber(-halfSize, halfSize)
	)
end

local function getAnimationKind(partName: string): AnimationKind?
	if partName == "Wing" or partName == "WingTip" then
		return "Wing"
	elseif partName == "Fin" then
		return "Fin"
	elseif string.sub(partName, 1, 4) == "Tail" or partName == "Feather" then
		return "Tail"
	end
	return nil
end

-- Sculpted parts carry their own hinge (model space, before the pet's size scaling).
local function getSculptedAnimation(model: Model, part: BasePart, pivot: CFrame): AnimatedPart?
	local kind = part:GetAttribute("AnimKind")
	local hinge = part:GetAttribute("AnimHinge")
	if type(kind) ~= "string" or typeof(hinge) ~= "Vector3" then
		return nil
	end
	local side = part:GetAttribute("AnimSide")
	return {
		part = part,
		kind = kind :: AnimationKind,
		offset = pivot:ToObjectSpace(part.CFrame),
		hinge = hinge * model:GetScale(),
		side = if type(side) == "number" then side else 1,
	}
end

-- Finds the swinging parts of a voxel pet and the hinge each one turns around.
local function collectAnimatedParts(model: Model, pivot: CFrame): { AnimatedPart }
	if model:GetAttribute("Sculpted") == true then
		local animatedParts = {}
		for _, part in model:GetChildren() do
			local animated = if part:IsA("BasePart") then getSculptedAnimation(model, part, pivot) else nil
			if animated then
				table.insert(animatedParts, animated)
			end
		end
		return animatedParts
	end
	local body = model:FindFirstChild("Body")
	if not body or not body:IsA("BasePart") then
		return {} -- custom (non-voxel) models are not animated
	end
	local bodyOffset = pivot:ToObjectSpace(body.CFrame)
	local animatedParts = {}
	for _, part in model:GetChildren() do
		local kind = if part:IsA("BasePart") then getAnimationKind(part.Name) else nil
		if kind then
			local offset = pivot:ToObjectSpace(part.CFrame)
			local side = if offset.X >= 0 then 1 else -1
			-- Wings and fins hinge on the body's side; tails hinge on the body's back.
			local hinge = if kind == "Tail"
				then Vector3.new(0, offset.Y, bodyOffset.Z + body.Size.Z / 2)
				else Vector3.new(side * body.Size.X / 2, offset.Y, offset.Z)
			table.insert(animatedParts, { part = part, kind = kind, offset = offset, hinge = hinge, side = side })
		end
	end
	return animatedParts
end

local function findChildOfClass(model: Model, name: string, className: string): any
	local child = model:FindFirstChild(name)
	return if child and child:IsA(className) then child else nil
end

local function registerPet(model: Instance)
	if not model:IsA("Model") then
		return
	end
	local pivot = model:GetPivot()
	local _, yaw = pivot:ToOrientation()
	wanderStates[model] = {
		model = model,
		position = pivot.Position,
		yaw = yaw,
		target = nil,
		idleUntil = os.clock() + random:NextNumber(0, 2),
		hopPhase = random:NextNumber(0, math.pi * 2),
		animationPhase = random:NextNumber(0, 10),
		animatedParts = collectAnimatedParts(model, pivot),
		isFloating = model:GetAttribute("Floats") == true,
		rainbowHighlight = findChildOfClass(model, "RainbowHighlight", "Highlight"),
		auraRing = findChildOfClass(model, "AuraRing", "BasePart"),
	}
	model.Destroying:Connect(function()
		wanderStates[model] = nil
	end)
end

local function animateParts(state: WanderState, pivot: CFrame, now: number)
	local time = now + state.animationPhase
	for _, animated in state.animatedParts do
		local rotation
		if animated.kind == "Wing" then
			rotation = CFrame.Angles(0, 0, animated.side * math.sin(time * WING_SPEED) * WING_AMPLITUDE)
		elseif animated.kind == "Fin" then
			rotation = CFrame.Angles(0, 0, animated.side * math.sin(time * FIN_SPEED) * FIN_AMPLITUDE)
		else
			rotation = CFrame.Angles(0, math.sin(time * TAIL_SPEED) * TAIL_AMPLITUDE, 0)
		end
		animated.part.CFrame = pivot * CFrame.new(animated.hinge) * rotation * CFrame.new(-animated.hinge) * animated.offset
	end
end

local function isRushing(state: WanderState): boolean
	local rushUntil = state.model:GetAttribute("RushUntil")
	return type(rushUntil) == "number" and rushUntil > workspace:GetServerTimeNow()
end

local function updatePet(state: WanderState, deltaTime: number, now: number)
	local hopOffset = 0
	local rushing = isRushing(state)
	if rushing and not state.target then
		state.target = pickTarget(state)
	end
	if state.target then
		local toTarget = (state.target - state.position) * Vector3.new(1, 0, 1)
		local distance = toTarget.Magnitude
		if distance < 0.3 then
			state.target = nil
			state.idleUntil = now + random:NextNumber(IDLE_TIME_RANGE[1], IDLE_TIME_RANGE[2])
		else
			local speed = if rushing then WALK_SPEED * RUSH_SPEED_MULTIPLIER else WALK_SPEED
			local step = math.min(distance, speed * deltaTime)
			state.position += toTarget.Unit * step
			-- Pets face -Z, so the yaw that looks along `toTarget` is atan2(-x, -z).
			local targetYaw = math.atan2(-toTarget.X, -toTarget.Z)
			local yawDelta = (targetYaw - state.yaw + math.pi) % (math.pi * 2) - math.pi
			state.yaw += yawDelta * math.min(1, TURN_SPEED * deltaTime)
			state.hopPhase += deltaTime * HOP_FREQUENCY * (if rushing then 2 else 1)
			hopOffset = math.abs(math.sin(state.hopPhase)) * HOP_HEIGHT * (if rushing then RUSH_HOP_MULTIPLIER else 1)
		end
	elseif now >= state.idleUntil then
		state.target = pickTarget(state)
	end
	-- Floating pets bob gently instead of hopping.
	local lift = if state.isFloating
		then math.sin((now + state.animationPhase) * FLOAT_SPEED) * FLOAT_BOB
		else hopOffset
	local pivot = CFrame.new(state.position + Vector3.new(0, lift, 0)) * CFrame.Angles(0, state.yaw, 0)
	state.model:PivotTo(pivot)
	animateParts(state, pivot, now)
end

-- Modifier effects -------------------------------------------------------------------------

local function updateModifierEffects(state: WanderState, now: number)
	local rainbow = state.rainbowHighlight
	if rainbow then
		local hue = (now * 0.35) % 1
		rainbow.FillColor = Color3.fromHSV(hue, 0.9, 1)
		rainbow.OutlineColor = Color3.fromHSV((hue + 0.5) % 1, 0.9, 1)
	end
	local auraRing = state.auraRing
	if auraRing then
		auraRing.Transparency = 0.45 + math.sin(now * 3) * 0.2
	end
end

-- Machines ---------------------------------------------------------------------------

local function registerHelix(machine: Instance)
	local helix = machine:WaitForChild("Helix", 10)
	local tube = machine:WaitForChild("Tube", 10)
	if not helix or not tube or not tube:IsA("BasePart") then
		return
	end
	local spin: HelixSpin = {
		center = CFrame.new(tube.Position),
		speed = helix:GetAttribute("SpinSpeed") or 1,
		beads = {},
	}
	local function addBead(bead: Instance)
		if bead:IsA("BasePart") then
			table.insert(spin.beads, { part = bead, offset = spin.center:ToObjectSpace(bead.CFrame) })
		end
	end
	for _, bead in helix:GetChildren() do
		addBead(bead)
	end
	helix.ChildAdded:Connect(addBead)
	table.insert(helixSpins, spin)
end

local function registerPlotMachines(plot: Instance)
	local machine = plot:WaitForChild("DnaMachine", 10)
	if machine then
		registerHelix(machine)
	end
	local incubators = plot:WaitForChild("Incubators", 10)
	if incubators then
		for _, incubator in incubators:GetChildren() do
			local capsule = incubator:WaitForChild("Capsule", 10)
			if capsule and capsule:IsA("BasePart") then
				capsules[capsule] = capsule.CFrame
			end
		end
	end
end

local function onRenderStep(deltaTime: number)
	local now = os.clock()
	local camera = workspace.CurrentCamera
	local cameraPosition = camera and camera.CFrame.Position or Vector3.zero

	for model, state in wanderStates do
		if not model.Parent then
			wanderStates[model] = nil
		elseif (state.position - cameraPosition).Magnitude < ANIMATION_RANGE then
			updatePet(state, deltaTime, now)
			updateModifierEffects(state, now)
		end
	end
	for _, spin in helixSpins do
		if (spin.center.Position - cameraPosition).Magnitude < ANIMATION_RANGE then
			local rotated = spin.center * CFrame.Angles(0, now * spin.speed, 0)
			for _, bead in spin.beads do
				bead.part.CFrame = rotated * bead.offset
			end
		end
	end
	for capsule, baseCFrame in capsules do
		if capsule.Transparency < 1 then
			capsule.CFrame = baseCFrame * CFrame.new(0, math.sin(now * 2) * 0.25, 0) * CFrame.Angles(0, now * CAPSULE_SPIN_SPEED, 0)
		end
	end
end

local function registerPlot(plot: Instance)
	watchPlotPrompts(plot)
	local petsFolder = plot:WaitForChild("PenPets", 10)
	if petsFolder then
		for _, pet in petsFolder:GetChildren() do
			registerPet(pet)
		end
		petsFolder.ChildAdded:Connect(registerPet)
		-- Pets that stream out are removed without being destroyed; they register again
		-- (complete, at their server position) when they stream back in.
		petsFolder.ChildRemoved:Connect(function(pet)
			wanderStates[pet] = nil
		end)
	end
	task.spawn(registerPlotMachines, plot)
end

function WorldController.start()
	plotsFolder = workspace:WaitForChild("Plots") :: Folder
	for _, plot in plotsFolder:GetChildren() do
		task.spawn(registerPlot, plot)
	end
	plotsFolder.ChildAdded:Connect(registerPlot)

	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		local plot = getPlotOf(prompt)
		if prompt.Name == "SpinPrompt" and plot and isOwnPlot(plot) then
			WorldController.spinPromptTriggered:fire()
		end
	end)

	RunService.RenderStepped:Connect(onRenderStep)
end

function WorldController.getOwnPlot(): Instance?
	if not plotsFolder then
		return nil
	end
	for _, plot in plotsFolder:GetChildren() do
		if isOwnPlot(plot) then
			return plot
		end
	end
	return nil
end

--[[
	Position of the local player's DNA machine (for auto-closing the spin UI).
	Uses the Body part: the machine model's pivot is not a reliable position
	(its helix child is re-pivoted every frame).
]]
function WorldController.getOwnMachinePosition(): Vector3?
	local plot = WorldController.getOwnPlot()
	local machine = plot and plot:FindFirstChild("DnaMachine")
	local body = machine and machine:FindFirstChild("Body")
	return if body and body:IsA("BasePart") then body.Position else nil
end

return WorldController
