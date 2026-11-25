--[[
	Client-side life of the shared Fusion Machine in the hub (purely cosmetic).

	Everyone sees the same machine, but each player sees their own fusions in it. The
	machine has one ring of orbs per fusion slot (slot 1 = the middle ring, slot 2 the
	bottom one, slot 3 the top one, see SLOT_FOR_RING), each in its slot's colour (Config.Crystals.FUSION_SLOTS), so from the outside you can tell which
	fusions are running:
	  - locked slot:  its ring is hidden (unlocking a slot adds a ring of orbs)
	  - free slot:    dim grey orbs turning slowly
	  - fusing:       orbs in the slot colour, spinning fast
	  - ready:        orbs in the slot colour, blinking
	The pods and the glass chamber show one fusion at a time, cycling through the busy
	slots: its two pets in the pods and a hologram of the result in the slot's colour
	(or the finished pet once it is ready). A status billboard lists every fusion.

	Models built here are local copies (never replicated) in workspace.FusionMachineLocal;
	ring colours are changed locally too.
]]

local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Crystals = require(Shared.Config.Crystals)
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
local RING_SPEEDS = { Locked = 0, Idle = 0.4, Fusing = 2.6, Ready = 1.2 }
local STATUS_REFRESH_SECONDS = 0.5
-- How long the pods and chamber show one fusion before moving to the next busy slot.
local FOCUS_CYCLE_SECONDS = 6
local READY_BLINK_SPEED = 6
-- Orbs of a busy slot are drawn bigger so its colour reads from far away.
local BUSY_ORB_SCALE = 1.5
-- Ring model number (bottom to top) -> fusion slot. The free slot gets the middle ring,
-- around the core; unlocking slots adds the rings below and above it.
local SLOT_FOR_RING = { [1] = 2, [2] = 1, [3] = 3 }

local IDLE_COLOR = Color3.fromRGB(70, 235, 255)
local READY_COLOR = Color3.fromRGB(90, 255, 110)
local FREE_ORB_COLOR = Color3.fromRGB(120, 125, 160)

type SlotState = "Locked" | "Idle" | "Fusing" | "Ready"

type RingSpin = {
	slotIndex: number,
	center: CFrame,
	direction: number,
	angle: number,
	beads: { { part: BasePart, offset: CFrame, size: Vector3 } },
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
local slotStates: { SlotState } = {}
local focusedSlot: number? = nil
local renderedSignature = ""

local function getSlotColor(slotIndex: number): Color3
	local slot = Crystals.FUSION_SLOTS[slotIndex]
	return if slot then slot.color else IDLE_COLOR
end

local function getFusionState()
	local state = StateController.get()
	return state and state.fusion
end

local function getSlotFusion(slotIndex: number)
	local fusion = getFusionState()
	local active = fusion and fusion.slots and fusion.slots[slotIndex]
	return if active then active else nil
end

local function computeSlotState(fusion, slotIndex: number): SlotState
	if not fusion or slotIndex > (fusion.unlockedSlots or 1) then
		return "Locked"
	end
	local active = fusion.slots and fusion.slots[slotIndex]
	if not active then
		return "Idle"
	end
	return if workspace:GetServerTimeNow() >= active.readyAt then "Ready" else "Fusing"
end

-- The busy slot the pods and chamber show right now (cycles through them).
local function pickFocusedSlot(): number?
	local busy = {}
	for index, slotState in slotStates do
		if slotState == "Fusing" or slotState == "Ready" then
			table.insert(busy, index)
		end
	end
	if #busy == 0 then
		return nil
	end
	return busy[math.floor(os.clock() / FOCUS_CYCLE_SECONDS) % #busy + 1]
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

local function renderShowcases()
	clearShowcases()
	local active = focusedSlot and getSlotFusion(focusedSlot)
	if not focusedSlot or not active then
		return
	end
	local result = asPetRecord(active.result)
	if slotStates[focusedSlot] == "Fusing" then
		showPet(active.parents[1], "PodAAnchor", POD_MODEL_SIZE, POD_SPIN_SPEED, nil)
		showPet(active.parents[2], "PodBAnchor", POD_MODEL_SIZE, -POD_SPIN_SPEED, nil)
		showPet(result, "ResultAnchor", RESULT_MODEL_SIZE, RESULT_SPIN_SPEED, getSlotColor(focusedSlot))
	else
		showPet(result, "ResultAnchor", RESULT_MODEL_SIZE, RESULT_SPIN_SPEED, nil)
	end
end

-- Rings ------------------------------------------------------------------------------------

local function isBusy(slotState: SlotState): boolean
	return slotState == "Fusing" or slotState == "Ready"
end

local function paintRing(ring: RingSpin)
	local slotState = slotStates[ring.slotIndex] or "Locked"
	local color = if slotState == "Idle" then FREE_ORB_COLOR else getSlotColor(ring.slotIndex)
	for _, bead in ring.beads do
		bead.part.Transparency = if slotState == "Locked" then 1 else 0
		bead.part.Color = color
		bead.part.Size = bead.size * (if isBusy(slotState) then BUSY_ORB_SCALE else 1)
	end
end

-- Status ----------------------------------------------------------------------------------

local function getStatusText(): string
	local lines = {}
	local now = workspace:GetServerTimeNow()
	for index, slotState in slotStates do
		local active = getSlotFusion(index)
		if active and (slotState == "Fusing" or slotState == "Ready") then
			local name = if active.result and active.result.fusion then active.result.fusion.name else "Fusion"
			local dot = `<font color="#{getSlotColor(index):ToHex()}">●</font>`
			if slotState == "Ready" then
				table.insert(lines, `{dot} {name} <font color="#{READY_COLOR:ToHex()}">READY!</font>`)
			else
				table.insert(lines, `{dot} {name} {NumberFormat.duration(active.readyAt - now)}`)
			end
		end
	end
	if #lines == 0 then
		return `<font color="#{IDLE_COLOR:ToHex()}">Fuse two pets into a new one!</font>`
	end
	return table.concat(lines, "\n")
end

local function refreshStatus()
	if not machine then
		return
	end
	local fusion = getFusionState()
	local signatureParts = {}
	for index = 1, #Crystals.FUSION_SLOTS do
		local slotState = computeSlotState(fusion, index)
		slotStates[index] = slotState
		local active = getSlotFusion(index)
		table.insert(signatureParts, `{slotState}:{if active then active.startedAt else 0}`)
	end
	focusedSlot = pickFocusedSlot()
	table.insert(signatureParts, `focus{focusedSlot or 0}`)

	local signature = table.concat(signatureParts, "|")
	if signature ~= renderedSignature then
		renderedSignature = signature
		renderShowcases()
		for _, ring in rings do
			paintRing(ring)
		end
	end
	if statusLabel then
		statusLabel.Text = getStatusText()
	end
end

local function createStatusBillboard()
	local anchor = getAnchor("StatusAnchor")
	if not anchor then
		return
	end
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "FusionStatus"
	billboard.Size = UDim2.fromScale(16, 4.2)
	-- Grows downwards so up to three lines never cover the machine's title.
	billboard.StudsOffset = Vector3.new(0, -1.2, 0)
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
	for _, ringModel in (machine :: Model):GetChildren() do
		local ringNumber = ringModel:IsA("Model") and tonumber(string.match(ringModel.Name, "^Ring(%d+)$"))
		local slotIndex = ringNumber and SLOT_FOR_RING[ringNumber]
		local beads = if slotIndex then ringModel:GetChildren() else {}
		local firstBead = beads[1]
		if slotIndex and firstBead and firstBead:IsA("BasePart") then
			local spin: RingSpin = {
				slotIndex = slotIndex,
				center = CFrame.new(coreCenter.X, firstBead.Position.Y, coreCenter.Z),
				direction = math.sign(ringModel:GetAttribute("SpinSpeed") or 1),
				angle = 0,
				beads = {},
			}
			for _, bead in beads do
				if bead:IsA("BasePart") then
					-- Older saved maps have cube beads; the machine's orbs are round.
					if bead:IsA("Part") then
						bead.Shape = Enum.PartType.Ball
					end
					table.insert(spin.beads, { part = bead, offset = spin.center:ToObjectSpace(bead.CFrame), size = bead.Size })
				end
			end
			table.insert(rings, spin)
		end
	end
end

local function animateRings(deltaTime: number, now: number)
	for _, ring in rings do
		local slotState = slotStates[ring.slotIndex] or "Locked"
		if slotState ~= "Locked" then
			ring.angle += deltaTime * RING_SPEEDS[slotState] * ring.direction
			local rotated = ring.center * CFrame.Angles(0, ring.angle, 0)
			local blink = if slotState == "Ready" then (math.sin(now * READY_BLINK_SPEED) + 1) / 2 else 0
			for _, bead in ring.beads do
				bead.part.CFrame = rotated * bead.offset
				if slotState == "Ready" then
					bead.part.Transparency = blink * 0.7
					bead.part.Size = bead.size * BUSY_ORB_SCALE * (1 + (1 - blink) * 0.35)
				end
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
	animateRings(deltaTime, now)

	local focusState = if focusedSlot then slotStates[focusedSlot] else "Idle"
	local isFusing = focusState == "Fusing"
	local color = if focusedSlot then getSlotColor(focusedSlot) else IDLE_COLOR
	local pulse = if isFusing then 1 + math.sin(now * 5) * 0.18 else 1 + math.sin(now * 1.5) * 0.05
	core.Color = color
	-- The finished pet sits where the core is; hide the core so it never covers the pet.
	core.Transparency = if focusState == "Ready" then 1 elseif isFusing then 0.35 else 0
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

-- Colour of a fusion slot (its ring on the machine), shared by the panel and the HUD.
function FusionController.getSlotColor(slotIndex: number): Color3
	return getSlotColor(slotIndex)
end

return FusionController
