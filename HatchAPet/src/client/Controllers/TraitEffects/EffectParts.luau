--[[
	EffectParts: the building blocks of every trait effect.

	  Seeing:   isVisible / isAudible (distance to the camera), getVisiblePoint
	  Finding:  findPlotOf, findPetModel, getTopOf (StreamingEnabled: anything far away may
	            not exist on this client, so every lookup can return nil)
	  Drawing:  part (anchored, non-colliding, in the effects folder), addLight,
	            fadeAndDestroy, popup (rising "+$1.2K" text), burst (cubes thrown up),
	            burstAt (a burst where a payload says)
	  Moving:   animate (runs a step every frame for a number of seconds)
]]

local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = game:GetService("ReplicatedStorage").Shared
local NumberFormat = require(Shared.Util.NumberFormat)

local EffectColors = require(script.Parent.EffectColors)

local VIEW_DISTANCE = 220
local SOUND_DISTANCE = 90
local POPUP_SECONDS = 1.6
local POPUP_RISE = Vector3.new(0, 5, 0)
local BURST_FADE_DELAY = 0.7
local BURST_FADE_SECONDS = 0.5

local EffectParts = {
	random = Random.new(),
}

local random = EffectParts.random
local effectsFolder: Folder

function EffectParts.createFolder()
	effectsFolder = Instance.new("Folder")
	effectsFolder.Name = "TraitEffects"
	effectsFolder.Parent = workspace
end

function EffectParts.getFolder(): Folder
	return effectsFolder
end

-- Seeing ----------------------------------------------------------------------------------------

local function getCameraPosition(): Vector3
	local camera = workspace.CurrentCamera
	return if camera then camera.CFrame.Position else Vector3.zero
end

function EffectParts.isVisible(position: Vector3): boolean
	return (position - getCameraPosition()).Magnitude <= VIEW_DISTANCE
end

function EffectParts.isAudible(position: Vector3): boolean
	return (position - getCameraPosition()).Magnitude <= SOUND_DISTANCE
end

-- The point if it is a Vector3 close enough to see, else nil.
function EffectParts.getVisiblePoint(value: unknown): Vector3?
	if typeof(value) ~= "Vector3" or not EffectParts.isVisible(value) then
		return nil
	end
	return value
end

-- Finding ---------------------------------------------------------------------------------------

function EffectParts.findPlotOf(ownerUserId: number): Instance?
	local plots = workspace:FindFirstChild("Plots")
	if not plots then
		return nil
	end
	for _, plot in plots:GetChildren() do
		if plot:GetAttribute("OwnerUserId") == ownerUserId then
			return plot
		end
	end
	return nil
end

-- The pen model of a pet (where this client currently shows it wandering), if streamed in.
function EffectParts.findPetModel(ownerUserId: number, uid: unknown): Model?
	if type(uid) ~= "string" then
		return nil
	end
	local plot = EffectParts.findPlotOf(ownerUserId)
	local petsFolder = plot and plot:FindFirstChild("PenPets")
	if not petsFolder then
		return nil
	end
	for _, model in petsFolder:GetChildren() do
		if model:IsA("Model") and model:GetAttribute("Uid") == uid then
			return model
		end
	end
	return nil
end

function EffectParts.getTopOf(model: Model): Vector3
	local boundsCFrame, boundsSize = model:GetBoundingBox()
	return boundsCFrame.Position + Vector3.new(0, boundsSize.Y / 2, 0)
end

-- Drawing ---------------------------------------------------------------------------------------

function EffectParts.part(properties: { [string]: any }): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	for key, value in properties do
		(part :: any)[key] = value
	end
	part.Parent = effectsFolder
	return part
end

function EffectParts.addLight(parent: BasePart, color: Color3, brightness: number, range: number): PointLight
	local light = Instance.new("PointLight")
	light.Color = color
	light.Brightness = brightness
	light.Range = range
	light.Parent = parent
	return light
end

function EffectParts.fadeAndDestroy(part: BasePart, seconds: number)
	TweenService:Create(part, TweenInfo.new(seconds), { Transparency = 1 }):Play()
	Debris:AddItem(part, seconds + 0.1)
end

local function createPopupLabel(anchor: BasePart, text: string, color: Color3): (TextLabel, UIStroke)
	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromScale(7, 1.6)
	billboard.AlwaysOnTop = true
	billboard.LightInfluence = 0
	billboard.MaxDistance = VIEW_DISTANCE
	billboard.Parent = anchor

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.FredokaOne
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = color
	label.Parent = billboard
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 3
	stroke.Color = EffectColors.POPUP_OUTLINE
	stroke.Parent = label
	return label, stroke
end

-- Floating "+$1.2K" text that rises and fades.
function EffectParts.popup(position: Vector3, text: string, color: Color3)
	local anchor = EffectParts.part({ Size = Vector3.one * 0.2, Transparency = 1, Position = position })
	local label, stroke = createPopupLabel(anchor, text, color)
	local info = TweenInfo.new(POPUP_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(anchor, info, { Position = position + POPUP_RISE }):Play()
	TweenService:Create(label, info, { TextTransparency = 1 }):Play()
	TweenService:Create(stroke, info, { Transparency = 1 }):Play()
	Debris:AddItem(anchor, POPUP_SECONDS + 0.1)
end

-- Small cubes thrown up from `position` that fall and fade (confetti, dirt, feathers).
function EffectParts.burst(position: Vector3, colors: { Color3 }, count: number, power: number, size: number)
	for _ = 1, count do
		local piece = EffectParts.part({
			Size = Vector3.one * size * random:NextNumber(0.6, 1.2),
			Color = colors[random:NextInteger(1, #colors)],
			Material = Enum.Material.SmoothPlastic,
			CFrame = CFrame.new(position) * CFrame.Angles(random:NextNumber(0, 6), random:NextNumber(0, 6), random:NextNumber(0, 6)),
		})
		piece.Anchored = false
		piece.Massless = true
		piece.AssemblyLinearVelocity = Vector3.new(random:NextNumber(-1, 1) * power, random:NextNumber(0.8, 1.6) * power, random:NextNumber(-1, 1) * power)
		piece.AssemblyAngularVelocity = Vector3.new(random:NextNumber(-8, 8), random:NextNumber(-8, 8), random:NextNumber(-8, 8))
		task.delay(BURST_FADE_DELAY, EffectParts.fadeAndDestroy, piece, BURST_FADE_SECONDS)
	end
end

-- A burst just above `payload.position` if it can be seen; returns that position.
function EffectParts.burstAt(payload, colors: { Color3 }, count: number, power: number, size: number): Vector3?
	local position = EffectParts.getVisiblePoint(payload.position)
	if not position then
		return nil
	end
	EffectParts.burst(position + Vector3.new(0, 0.5, 0), colors, count, power, size)
	return position
end

function EffectParts.getMoneyText(amount: unknown, icon: string): string
	return `+{NumberFormat.money(tonumber(amount) or 0)} {icon}`
end

-- Moving ----------------------------------------------------------------------------------------

-- Calls `onFrame(progress, now)` every frame while `progress` goes from 0 to 1 in `seconds`
-- (the last call gets exactly 1), then `onFinished()`.
function EffectParts.animate(seconds: number, onFrame: (progress: number, now: number) -> (), onFinished: (() -> ())?)
	local startedAt = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local now = os.clock()
		local progress = math.min(1, (now - startedAt) / seconds)
		onFrame(progress, now)
		if progress >= 1 then
			connection:Disconnect()
			if onFinished then
				onFinished()
			end
		end
	end)
end

return table.freeze(EffectParts)
