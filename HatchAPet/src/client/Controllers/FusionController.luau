--[[
	Client-side life of the shared Fusion Machine in the hub (purely cosmetic).

	Everyone sees the same machine, but each player sees their own fusion in it:
	  - idle:    empty pods, calm cyan core
	  - fusing:  their two pets turning in the pods, a hologram of the result in the
	             glass chamber, magenta core pulsing, rings spinning fast
	  - ready:   the finished pet in the chamber, green core
	A status billboard above the machine shows the same, with a countdown.

	Models built here are local copies (never replicated) in workspace.FusionMachineLocal.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local NumberFormat = require(Shared.Util.NumberFormat)
local PetFactory = require(Shared.PetFactory)
local PetInfo = require(Shared.PetInfo)
local Signal = require(Shared.Util.Signal)

local StateController = require(script.Parent.StateController)

local MACHINE_NAME = "FusionMachine"
local PROMPT_NAME = "FusionPrompt"
local LOCAL_FOLDER_NAME = "FusionMachineLocal"
local MACHINE_WAIT_SECONDS = 60
-- Parts the controller keeps references to; waited for in case they arrive after the model.
local REQUIRED_PARTS = { "Core", "StatusAnchor", "ResultAnchor", "PodAAnchor", "PodBAnchor", "Ring1", "Ring2", "Ring3" }
local ANIMATION_RANGE = 220
local POD_MODEL_SIZE = 4.2
local RESULT_MODEL_SIZE = 6.2
local POD_SPIN_SPEED = 0.8
local RESULT_SPIN_SPEED = 0.5
local RING_SPEED_IDLE = 0.6
local RING_SPEED_FUSING = 2.6
local STATUS_REFRESH_SECONDS = 0.5

local IDLE_COLOR = Color3.fromRGB(70, 235, 255)
local FUSING_COLOR = Color3.fromRGB(255, 60, 220)
local READY_COLOR = Color3.fromRGB(90, 255, 110)

type MachineState = "Idle" | "Fusing" | "Ready"

type RingSpin = {
	center: CFrame,
	speed: number,
	beads: { { part: BasePart, offset: CFrame } },
}

type Showcase = { model: Model, base: CFrame, speed: number }

local FusionController = {
	promptTriggered = Signal.new(),
}

local machine: Model? = nil
local localFolder: Folder
local core: BasePart? = nil
local coreLight: PointLight? = nil
local coreBaseSize = Vector3.one
local rings: { RingSpin } = {}
local showcases: { Showcase } = {}
local statusLabel: TextLabel? = nil
local machineState: MachineState = "Idle"
local renderedSignature = ""
local ringAngle = 0

local function getActiveFusion()
	local state = StateController.get()
	local fusion = state and state.fusion
	return if fusion and fusion.active then fusion.active else nil
end

local function computeState(active): MachineState
	if not active then
		return "Idle"
	end
	return if workspace:GetServerTimeNow() >= active.readyAt then "Ready" else "Fusing"
end

local function getAnchor(name: string): BasePart?
	local anchor = machine and machine:FindFirstChild(name)
	return if anchor and anchor:IsA("BasePart") then anchor else nil
end

-- Showcase models ---------------------------------------------------------------------

local function fitModel(model: Model, maxSize: number)
	local _, size = model:GetBoundingBox()
	local largest = math.max(size.X, size.Y, size.Z)
	if largest > maxSize then
		model:ScaleTo(model:GetScale() * maxSize / largest)
	end
end

-- Turns a model into a glowing see-through hologram (the pet that is being made).
local function makeHologram(model: Model, color: Color3)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Transparency < 1 then
			descendant.Material = Enum.Material.ForceField
			descendant.Color = color
		elseif descendant:IsA("ParticleEmitter") or descendant:IsA("Light") or descendant:IsA("Highlight") then
			descendant.Enabled = false
		end
	end
end

local function showPet(pet, anchorName: string, maxSize: number, speed: number, hologramColor: Color3?)
	local anchor = getAnchor(anchorName)
	if not anchor then
		return
	end
	local isOk, model = pcall(PetFactory.buildPet, pet)
	if not isOk then
		warn(`[FusionController] Could not build pet: {model}`)
		return
	end
	fitModel(model, maxSize)
	if hologramColor then
		makeHologram(model, hologramColor)
	end
	-- Pet pivots sit on the ground under the pet, so put them on the anchor's floor.
	local base = CFrame.new(anchor.Position - Vector3.new(0, anchor.Size.Y / 2, 0))
	model:PivotTo(base)
	model.Parent = localFolder
	table.insert(showcases, { model = model, base = base, speed = speed })
end

local function clearShowcases()
	for _, showcase in showcases do
		showcase.model:Destroy()
	end
	table.clear(showcases)
end

local function asPetRecord(result)
	return {
		uid = "FusionPreview",
		petId = PetInfo.FUSION_PET_ID,
		weight = result.weight,
		modifiers = result.modifiers,
		isInPen = false,
		hatchedAt = 0,
		fusion = result.fusion,
	}
end

local function renderShowcases(active, state: MachineState)
	clearShowcases()
	if not active then
		return
	end
	local result = asPetRecord(active.result)
	if state == "Fusing" then
		showPet(active.parents[1], "PodAAnchor", POD_MODEL_SIZE, POD_SPIN_SPEED, nil)
		showPet(active.parents[2], "PodBAnchor", POD_MODEL_SIZE, -POD_SPIN_SPEED, nil)
		showPet(result, "ResultAnchor", RESULT_MODEL_SIZE, RESULT_SPIN_SPEED, PetInfo.getRarity(result).color)
	else
		showPet(result, "ResultAnchor", RESULT_MODEL_SIZE, RESULT_SPIN_SPEED, nil)
	end
end

-- Status ----------------------------------------------------------------------------------

local function getStatusText(active, state: MachineState): string
	if state == "Idle" then
		return `<font color="#{IDLE_COLOR:ToHex()}">Fuse two pets into a new one!</font>`
	end
	local name = if active.result and active.result.fusion then active.result.fusion.name else "Fusion"
	if state == "Ready" then
		return `<font color="#{READY_COLOR:ToHex()}">✅ {name} is READY!</font>`
	end
	local remaining = active.readyAt - workspace:GetServerTimeNow()
	return `🧬 Fusing {name}\n<font color="#{FUSING_COLOR:ToHex()}">{NumberFormat.duration(remaining)}</font>`
end

local function refreshStatus()
	if not machine then
		return
	end
	local active = getActiveFusion()
	local state = computeState(active)
	local signature = if active then `{active.startedAt}:{active.readyAt}:{state}` else "Idle"
	if signature ~= renderedSignature then
		renderedSignature = signature
		machineState = state
		renderShowcases(active, state)
	end
	if statusLabel then
		statusLabel.Text = getStatusText(active, state)
	end
end

local function createStatusBillboard()
	local anchor = getAnchor("StatusAnchor")
	if not anchor then
		return
	end
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "FusionStatus"
	billboard.Size = UDim2.fromScale(16, 4)
	billboard.LightInfluence = 0
	billboard.MaxDistance = 220
	billboard.Adornee = anchor
	-- Kept across respawns (PlayerGui clears resetting guis when the character spawns).
	billboard.ResetOnSpawn = false
	billboard.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.RichText = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Parent = billboard
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = Color3.fromRGB(27, 27, 58)
	stroke.Parent = label
	statusLabel = label
end

-- Animation ---------------------------------------------------------------------------------

local function collectRings()
	local coreCenter = if core then core.Position else Vector3.zero
	for _, ring in (machine :: Model):GetChildren() do
		if ring:IsA("Model") and string.match(ring.Name, "^Ring%d+$") then
			local beads = ring:GetChildren()
			local firstBead = beads[1]
			if firstBead and firstBead:IsA("BasePart") then
				local spin: RingSpin = {
					center = CFrame.new(coreCenter.X, firstBead.Position.Y, coreCenter.Z),
					speed = ring:GetAttribute("SpinSpeed") or 1,
					beads = {},
				}
				for _, bead in beads do
					if bead:IsA("BasePart") then
						table.insert(spin.beads, { part = bead, offset = spin.center:ToObjectSpace(bead.CFrame) })
					end
				end
				table.insert(rings, spin)
			end
		end
	end
end

local function animate(deltaTime: number)
	if not machine or not core then
		return
	end
	local camera = workspace.CurrentCamera
	if not camera or (camera.CFrame.Position - core.Position).Magnitude > ANIMATION_RANGE then
		return
	end
	local now = os.clock()
	local isFusing = machineState == "Fusing"

	ringAngle += deltaTime * (if isFusing then RING_SPEED_FUSING else RING_SPEED_IDLE)
	for _, ring in rings do
		local rotated = ring.center * CFrame.Angles(0, ringAngle * ring.speed, 0)
		for _, bead in ring.beads do
			bead.part.CFrame = rotated * bead.offset
		end
	end

	local color = if machineState == "Ready" then READY_COLOR elseif isFusing then FUSING_COLOR else IDLE_COLOR
	local pulse = if isFusing then 1 + math.sin(now * 5) * 0.18 else 1 + math.sin(now * 1.5) * 0.05
	core.Color = color
	-- The finished pet sits where the core is; hide the core so it never covers the pet.
	core.Transparency = if machineState == "Ready" then 1 elseif isFusing then 0.35 else 0
	core.Size = coreBaseSize * pulse
	if coreLight then
		coreLight.Color = color
	end

	for _, showcase in showcases do
		showcase.model:PivotTo(showcase.base * CFrame.Angles(0, now * showcase.speed, 0))
	end
end

local function setUpMachine(found: Model)
	for _, partName in REQUIRED_PARTS do
		found:WaitForChild(partName, MACHINE_WAIT_SECONDS)
	end
	machine = found
	local foundCore = found:FindFirstChild("Core")
	if foundCore and foundCore:IsA("BasePart") then
		core = foundCore
		coreBaseSize = foundCore.Size
		local light = foundCore:FindFirstChild("CoreLight")
		coreLight = if light and light:IsA("PointLight") then light else nil
	end
	collectRings()
	createStatusBillboard()
	refreshStatus()
end

local function findMachine(): Model?
	local world = workspace:WaitForChild("World", MACHINE_WAIT_SECONDS)
	local hub = world and world:WaitForChild("Hub", MACHINE_WAIT_SECONDS)
	local found = hub and hub:WaitForChild(MACHINE_NAME, MACHINE_WAIT_SECONDS)
	return if found and found:IsA("Model") then found else nil
end

function FusionController.start()
	localFolder = Instance.new("Folder")
	localFolder.Name = LOCAL_FOLDER_NAME
	localFolder.Parent = workspace

	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		if prompt.Name == PROMPT_NAME and machine and prompt:IsDescendantOf(machine) then
			FusionController.promptTriggered:fire()
		end
	end)

	task.spawn(function()
		local found = findMachine()
		if not found then
			warn("[FusionController] Fusion Machine not found in workspace.World.Hub")
			return
		end
		setUpMachine(found)
	end)

	StateController.changed:connect(refreshStatus)
	local elapsed = 0
	RunService.RenderStepped:Connect(function(deltaTime)
		animate(deltaTime)
		elapsed += deltaTime
		if elapsed >= STATUS_REFRESH_SECONDS then
			elapsed = 0
			refreshStatus()
		end
	end)
end

-- Position of the machine (for closing the Fusion panel when walking away).
function FusionController.getMachinePosition(): Vector3?
	return if core then core.Position else nil
end

return FusionController
