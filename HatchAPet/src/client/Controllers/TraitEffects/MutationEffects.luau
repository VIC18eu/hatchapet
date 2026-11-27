--[[
	MutationEffects: what the weather mutation powers look like
	(server: TraitService/MutationPowers and FrozenBanks).

	  Stardust / Lava / LavaCooled / Freeze - bursts where mutation pickups appear
	  Shadow       - a dark copy of a pen pet follows it for a while
	  ShadowPaid   - the owner sees what the shadow paid

	(The Electrified lightning lives in AbilityEffects with the other bolts and birds.)
]]

local Debris = game:GetService("Debris")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local SoundController = require(script.Parent.Parent.SoundController)
local EffectColors = require(script.Parent.EffectColors)
local EffectParts = require(script.Parent.EffectParts)

local SHADOW_OFFSET = Vector3.new(3.5, 0, 2)
local SHADOW_FADE_SECONDS = 0.6
local SHADOW_MIN_TRANSPARENCY = 0.3
local DEFAULT_SHADOW_SECONDS = 60

local burstAt = EffectParts.burstAt

-- Pickup bursts ---------------------------------------------------------------------------------

local function onStardust(payload, _isOwner: boolean)
	burstAt(payload, { EffectColors.ASTRAL, EffectColors.WHITE }, 16, 12, 0.3)
end

local function onLava(payload, isOwner: boolean)
	local position = burstAt(payload, { EffectColors.LAVA, EffectColors.LAVA_GLOW }, 14, 12, 0.35)
	if position and isOwner and EffectParts.isAudible(position) then
		SoundController.play("Zap", { playbackSpeed = 0.6 })
	end
end

local function onLavaCooled(payload, _isOwner: boolean)
	burstAt(payload, { EffectColors.STEAM, EffectColors.WHITE }, 10, 6, 0.6)
end

local function onFreeze(payload, _isOwner: boolean)
	burstAt(payload, { EffectColors.ICE, EffectColors.WHITE }, 14, 10, 0.35)
end

-- Shadow ----------------------------------------------------------------------------------------

-- Scripts, labels, prompts and glows don't belong on a shadow.
local function isShadowClutter(instance: Instance): boolean
	return instance:IsA("LuaSourceContainer")
		or instance:IsA("BillboardGui")
		or instance:IsA("ProximityPrompt")
		or instance:IsA("Light")
		or instance:IsA("Highlight")
		or instance:IsA("ParticleEmitter")
end

local function paintAsShadow(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	if part.Transparency < 1 then
		part.Color = EffectColors.SHADOW
		part.Material = Enum.Material.SmoothPlastic
		part.Reflectance = 0
		part.Transparency = math.max(part.Transparency, SHADOW_MIN_TRANSPARENCY)
	end
end

-- Copies a pen pet model with only its visible parts, painted as a shadow.
local function buildShadowCopy(source: Model): Model
	local copy = source:Clone()
	for _, descendant in copy:GetDescendants() do
		if descendant:IsA("BasePart") then
			paintAsShadow(descendant)
		elseif isShadowClutter(descendant) then
			descendant:Destroy()
		end
	end
	copy.Name = "ShadowCopy"
	copy:SetAttribute("Uid", nil)
	copy.Parent = EffectParts.getFolder()
	return copy
end

local function fadeShadowCopy(copy: Model)
	for _, descendant in copy:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Transparency < 1 then
			TweenService:Create(descendant, TweenInfo.new(SHADOW_FADE_SECONDS), { Transparency = 1 }):Play()
		end
	end
	Debris:AddItem(copy, SHADOW_FADE_SECONDS + 0.1)
end

-- Mirrors every move of the original pet, a little to its side, until `endsAt`.
local function followTarget(copy: Model, target: Model, endsAt: number)
	local connection
	connection = RunService.RenderStepped:Connect(function()
		if not target.Parent or not copy.Parent or os.clock() >= endsAt then
			connection:Disconnect()
			if copy.Parent then
				fadeShadowCopy(copy)
			end
			return
		end
		copy:PivotTo(target:GetPivot() * CFrame.new(SHADOW_OFFSET))
	end)
end

local function onShadow(payload, _isOwner: boolean)
	local target = EffectParts.findPetModel(payload.ownerUserId, payload.targetUid)
	if not target or not EffectParts.isVisible(target:GetPivot().Position) then
		return
	end
	local copy = buildShadowCopy(target)
	local endsAt = os.clock() + (tonumber(payload.seconds) or DEFAULT_SHADOW_SECONDS)
	EffectParts.burst(target:GetPivot().Position, { EffectColors.SHADOW, EffectColors.SHADOW_SPARK }, 14, 8, 0.5)
	followTarget(copy, target, endsAt)
end

local function onShadowPaid(payload, isOwner: boolean)
	if not isOwner then
		return
	end
	local model = EffectParts.findPetModel(payload.ownerUserId, payload.targetUid)
	if model then
		local top = EffectParts.getTopOf(model)
		EffectParts.popup(top + Vector3.new(0, 2, 0), EffectParts.getMoneyText(payload.amount, "🌑"), EffectColors.SHADOW_MONEY)
		SoundController.play("Coins")
	end
end

return table.freeze({
	Stardust = onStardust,
	Lava = onLava,
	LavaCooled = onLavaCooled,
	Freeze = onFreeze,
	Shadow = onShadow,
	ShadowPaid = onShadowPaid,
})
