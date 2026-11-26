--[[
	Reusable decorations attached to archetype anchors (ears, wings, horns, ...).
	Each feature is `(context) -> ()` and only reads anchors/palette, so any
	feature can go on any archetype.
]]

local WHITE = Color3.fromRGB(250, 250, 250)
local BLACK = Color3.fromRGB(30, 30, 40)
local BONE = Color3.fromRGB(245, 235, 210)
local PINK = Color3.fromRGB(255, 150, 190)
local NEON = Enum.Material.Neon

local RAINBOW_COLORS = {
	Color3.fromRGB(255, 70, 70),
	Color3.fromRGB(255, 160, 40),
	Color3.fromRGB(255, 230, 50),
	Color3.fromRGB(80, 220, 80),
	Color3.fromRGB(60, 170, 255),
	Color3.fromRGB(160, 90, 255),
}

local SIDES = { -1, 1 }

local PetFeatures = {}

-- Ears -----------------------------------------------------------------------

function PetFeatures.earsLong(context)
	local anchors = context:getAnchors()
	for _, side in SIDES do
		local base = Vector3.new(side * anchors.headSize.X * 0.25, context:headTopY() + 0.9, anchors.headCenter.Z + 0.2)
		context:addBlock("Ear", Vector3.new(0.5, 1.8, 0.35), base, context:earColor())
		context:addBlock("EarInner", Vector3.new(0.26, 1.3, 0.06), base + Vector3.new(0, -0.1, -0.19), PINK)
	end
end

function PetFeatures.earsRound(context)
	local anchors = context:getAnchors()
	for _, side in SIDES do
		local position = Vector3.new(side * anchors.headSize.X * 0.38, context:headTopY() + 0.25, anchors.headCenter.Z + 0.1)
		context:addBlock("Ear", Vector3.new(0.75, 0.75, 0.35), position, context:earColor())
	end
end

function PetFeatures.earsPointy(context)
	local anchors = context:getAnchors()
	for _, side in SIDES do
		local base = Vector3.new(side * anchors.headSize.X * 0.32, context:headTopY() + 0.4, anchors.headCenter.Z + 0.1)
		context:addBlock("Ear", Vector3.new(0.65, 0.8, 0.4), base, context:earColor())
		context:addBlock("EarTip", Vector3.new(0.35, 0.4, 0.3), base + Vector3.new(0, 0.55, 0), context:earColor())
		context:addBlock("EarInner", Vector3.new(0.35, 0.5, 0.06), base + Vector3.new(0, -0.05, -0.22), PINK)
	end
end

function PetFeatures.tufts(context)
	local anchors = context:getAnchors()
	for _, side in SIDES do
		local position = Vector3.new(side * anchors.headSize.X * 0.38, context:headTopY() + 0.3, anchors.headCenter.Z)
		context:addBlock("Tuft", Vector3.new(0.45, 0.6, 0.3), position, context.palette.primary)
	end
end

-- Faces ------------------------------------------------------------------------

function PetFeatures.snoutPig(context)
	local anchors = context:getAnchors()
	local position = Vector3.new(0, anchors.headCenter.Y - anchors.headSize.Y * 0.15, context:headFrontZ() - 0.2)
	context:addBlock("Snout", Vector3.new(1.1, 0.75, 0.4), position, context.palette.secondary)
	for _, side in SIDES do
		context:addBlock("Nostril", Vector3.new(0.18, 0.28, 0.06), position + Vector3.new(side * 0.22, 0, -0.21), BLACK)
	end
end

function PetFeatures.muzzle(context)
	local anchors = context:getAnchors()
	local position = Vector3.new(0, anchors.headCenter.Y - anchors.headSize.Y * 0.22, context:headFrontZ() - 0.3)
	context:addBlock("Muzzle", Vector3.new(anchors.headSize.X * 0.5, anchors.headSize.Y * 0.35, 0.6), position, context.palette.secondary)
	context:addBlock("Nose", Vector3.new(0.4, 0.28, 0.12), position + Vector3.new(0, 0.18, -0.33), BLACK)
end

function PetFeatures.snoutLong(context)
	local anchors = context:getAnchors()
	local length = 1.8
	local position = Vector3.new(0, anchors.headCenter.Y - anchors.headSize.Y * 0.15, context:headFrontZ() - length / 2 + 0.1)
	context:addBlock("Snout", Vector3.new(anchors.headSize.X * 0.7, anchors.headSize.Y * 0.55, length), position, context:headColor())
end

function PetFeatures.beak(context)
	local anchors = context:getAnchors()
	local position = Vector3.new(0, anchors.headCenter.Y - anchors.headSize.Y * 0.12, context:headFrontZ() - 0.3)
	context:addBlock("Beak", Vector3.new(0.7, 0.5, 0.6), position, context.palette.accent)
	context:addBlock("BeakTip", Vector3.new(0.4, 0.3, 0.3), position + Vector3.new(0, -0.15, -0.35), context.palette.accent)
end

function PetFeatures.cheeks(context)
	local anchors = context:getAnchors()
	for _, side in SIDES do
		local position = Vector3.new(side * anchors.headSize.X * 0.36, anchors.headCenter.Y - anchors.headSize.Y * 0.12, context:headFrontZ() - 0.04)
		context:addBlock("Cheek", Vector3.new(0.5, 0.3, 0.06), position, PINK)
	end
end

function PetFeatures.mask(context)
	local anchors = context:getAnchors()
	local position = Vector3.new(0, anchors.headCenter.Y + anchors.headSize.Y * 0.1, context:headFrontZ() - 0.02)
	context:addBlock("Mask", Vector3.new(anchors.headSize.X + 0.06, anchors.headSize.Y * 0.32, 0.06), position, context.palette.accent)
end

function PetFeatures.eyePatches(context)
	local anchors = context:getAnchors()
	for _, side in SIDES do
		local position = Vector3.new(side * anchors.headSize.X * 0.22, anchors.headCenter.Y + anchors.headSize.Y * 0.08, context:headFrontZ() - 0.02)
		context:addBlock("EyePatch", Vector3.new(0.75, 0.85, 0.05), position, context.palette.secondary)
	end
end

function PetFeatures.eyeRings(context)
	local anchors = context:getAnchors()
	for _, side in SIDES do
		local position = Vector3.new(side * anchors.headSize.X * 0.22, anchors.headCenter.Y + anchors.headSize.Y * 0.1, context:headFrontZ() - 0.02)
		context:addBlock("EyeRing", Vector3.new(0.85, 0.85, 0.05), position, WHITE)
	end
end

function PetFeatures.frogEyes(context)
	local anchors = context:getAnchors()
	context.isSkippingDefaultEyes = true
	for _, side in SIDES do
		local bump = Vector3.new(side * anchors.bodySize.X * 0.28, context:bodyTopY() + 0.35, anchors.bodyCenter.Z - anchors.bodySize.Z * 0.25)
		context:addBlock("EyeBump", Vector3.new(0.95, 0.8, 0.95), bump, context.palette.primary)
		context:addBlock("Eye", Vector3.new(0.45, 0.5, 0.08), bump + Vector3.new(0, 0.05, -0.5), BLACK, { tag = "Eye" })
	end
end

function PetFeatures.teeth(context)
	local anchors = context:getAnchors()
	local frontZ = context:headFrontZ()
	local y = anchors.headCenter.Y - anchors.headSize.Y * 0.32
	for index = -1, 1 do
		context:addBlock("Tooth", Vector3.new(0.22, 0.3, 0.1), Vector3.new(index * 0.45, y, frontZ - 0.06), WHITE)
	end
end

function PetFeatures.glowEyes(context)
	context.isEyeGlowing = true
end

-- Head decorations -------------------------------------------------------------

function PetFeatures.comb(context)
	local anchors = context:getAnchors()
	context:addBlock("Comb", Vector3.new(0.3, 0.5, 0.8), Vector3.new(0, context:headTopY() + 0.25, anchors.headCenter.Z - 0.2), Color3.fromRGB(255, 60, 60))
end

function PetFeatures.antennae(context)
	local anchors = context:getAnchors()
	for _, side in SIDES do
		local base = Vector3.new(side * 0.45, context:headTopY() + 0.5, anchors.headCenter.Z - 0.2)
		context:addBlock("Antenna", Vector3.new(0.18, 1, 0.18), base, context:headColor())
		context:addBlock("AntennaTip", Vector3.new(0.4, 0.4, 0.4), base + Vector3.new(0, 0.6, 0), context.palette.secondary)
	end
end

function PetFeatures.mane(context)
	local anchors = context:getAnchors()
	local size = Vector3.new(anchors.headSize.X + 1.3, anchors.headSize.Y + 1.2, 0.9)
	context:addBlock("Mane", size, anchors.headCenter + Vector3.new(0, 0.05, anchors.headSize.Z / 2 - 0.25), context.palette.accent)
end

function PetFeatures.toast(context)
	local anchors = context:getAnchors()
	local crustSize = Vector3.new(anchors.headSize.X + 1.1, anchors.headSize.Y + 1.3, 0.5)
	local crustPosition = anchors.headCenter + Vector3.new(0, 0.25, anchors.headSize.Z / 2 - 0.1)
	context:addBlock("ToastCrust", crustSize, crustPosition, Color3.fromRGB(190, 120, 50))
	context:addBlock("ToastBread", crustSize - Vector3.new(0.4, 0.4, -0.04), crustPosition, context.palette.accent)
end

function PetFeatures.hornSingle(context)
	local anchors = context:getAnchors()
	local base = Vector3.new(0, context:headTopY() + 0.6, anchors.headCenter.Z - anchors.headSize.Z * 0.25)
	context:addBlock("Horn", Vector3.new(0.4, 1.2, 0.4), base, context.palette.accent, { material = NEON })
	context:addBlock("HornTip", Vector3.new(0.22, 0.6, 0.22), base + Vector3.new(0, 0.85, 0), context.palette.accent, { material = NEON })
end

function PetFeatures.hornsBack(context)
	local anchors = context:getAnchors()
	for _, side in SIDES do
		local base = Vector3.new(side * anchors.headSize.X * 0.3, context:headTopY() + 0.35, anchors.headCenter.Z + anchors.headSize.Z * 0.3)
		local cframe = CFrame.new(base) * CFrame.Angles(math.rad(35), 0, 0)
		context:addBlock("Horn", Vector3.new(0.35, 1.1, 0.35), cframe, BONE)
	end
end

function PetFeatures.hornsTrike(context)
	local anchors = context:getAnchors()
	local frill = Vector3.new(anchors.headSize.X + 1.6, anchors.headSize.Y + 0.9, 0.4)
	context:addBlock("Frill", frill, anchors.headCenter + Vector3.new(0, 0.6, anchors.headSize.Z / 2), context.palette.accent)
	for _, side in SIDES do
		local base = Vector3.new(side * 0.6, anchors.headCenter.Y + 0.55, context:headFrontZ() - 0.55)
		context:addBlock("Horn", Vector3.new(0.35, 0.35, 1.3), base, BONE)
	end
	context:addBlock("NoseHorn", Vector3.new(0.3, 0.45, 0.5), Vector3.new(0, anchors.headCenter.Y - 0.1, context:headFrontZ() - 0.25), BONE)
end

function PetFeatures.trunk(context)
	local anchors = context:getAnchors()
	local start = Vector3.new(0, anchors.headCenter.Y - 0.2, context:headFrontZ() - 0.35)
	context:addBlock("Trunk1", Vector3.new(0.8, 0.8, 0.7), start, context:headColor())
	context:addBlock("Trunk2", Vector3.new(0.7, 0.9, 0.7), start + Vector3.new(0, -0.8, -0.15), context:headColor())
	context:addBlock("Trunk3", Vector3.new(0.6, 0.8, 0.6), start + Vector3.new(0, -1.6, -0.35), context:headColor())
end

function PetFeatures.tusks(context)
	local anchors = context:getAnchors()
	for _, side in SIDES do
		local base = Vector3.new(side * 0.75, anchors.headCenter.Y - anchors.headSize.Y * 0.4, context:headFrontZ() - 0.5)
		local cframe = CFrame.new(base) * CFrame.Angles(math.rad(-25), 0, 0)
		context:addBlock("Tusk", Vector3.new(0.3, 0.3, 1.5), cframe, BONE)
	end
end

function PetFeatures.gills(context)
	local anchors = context:getAnchors()
	for _, side in SIDES do
		for index = -1, 1 do
			local base = Vector3.new(side * (anchors.headSize.X / 2 + 0.35), anchors.headCenter.Y + index * 0.35, anchors.headCenter.Z + 0.2)
			local cframe = CFrame.new(base) * CFrame.Angles(0, 0, math.rad(side * index * 25))
			context:addBlock("Gill", Vector3.new(0.9, 0.22, 0.22), cframe, context.palette.accent)
		end
	end
end

function PetFeatures.crown(context)
	local anchors = context:getAnchors()
	local gold = Color3.fromRGB(255, 205, 40)
	local base = Vector3.new(0, context:headTopY() + 0.2, anchors.headCenter.Z)
	context:addBlock("CrownBand", Vector3.new(1.4, 0.35, 1.4), base, gold, { material = Enum.Material.Metal })
	for _, offset in { Vector3.new(-0.55, 0, -0.55), Vector3.new(0.55, 0, -0.55), Vector3.new(-0.55, 0, 0.55), Vector3.new(0.55, 0, 0.55) } do
		context:addBlock("CrownSpike", Vector3.new(0.28, 0.45, 0.28), base + offset + Vector3.new(0, 0.38, 0), gold, { material = Enum.Material.Metal })
	end
end

function PetFeatures.halo(context)
	local anchors = context:getAnchors()
	local position = Vector3.new(0, context:headTopY() + 1, anchors.headCenter.Z)
	local cframe = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(90))
	context:addBlock("Halo", Vector3.new(0.15, 2, 2), cframe, Color3.fromRGB(255, 240, 150), { material = NEON, shape = Enum.PartType.Cylinder, transparency = 0.15 })
end

function PetFeatures.hatOrange(context)
	local anchors = context:getAnchors()
	local position = Vector3.new(0, context:headTopY() + 0.4, anchors.headCenter.Z)
	context:addBlock("Orange", Vector3.new(0.8, 0.8, 0.8), position, Color3.fromRGB(255, 150, 30), { shape = Enum.PartType.Ball })
	context:addBlock("Leaf", Vector3.new(0.3, 0.1, 0.4), position + Vector3.new(0.1, 0.45, 0), Color3.fromRGB(70, 180, 60))
end

-- Pointy witch hat: a wide brim, a band and a cone that bends back at the tip.
function PetFeatures.witchHat(context)
	local anchors = context:getAnchors()
	local hat = Color3.fromRGB(70, 40, 110)
	local band = Color3.fromRGB(255, 190, 50)
	local top = context:headTopY()
	local z = anchors.headCenter.Z
	context:addBlock("HatBrim", Vector3.new(anchors.headSize.X + 0.6, 0.18, anchors.headSize.Z + 0.4), Vector3.new(0, top + 0.09, z), hat)
	context:addBlock("Hat", Vector3.new(1.3, 0.7, 1.3), Vector3.new(0, top + 0.5, z), hat)
	context:addBlock("HatBand", Vector3.new(1.36, 0.2, 1.36), Vector3.new(0, top + 0.3, z), band)
	context:addBlock("Hat", Vector3.new(0.85, 0.6, 0.85), Vector3.new(0, top + 1.1, z + 0.1), hat)
	context:addBlock("HatTip", Vector3.new(0.45, 0.5, 0.45), Vector3.new(0, top + 1.55, z + 0.3), hat)
end

-- Red collar with a golden bell (lucky cat).
function PetFeatures.bellCollar(context)
	local anchors = context:getAnchors()
	local neckY = anchors.headCenter.Y - anchors.headSize.Y / 2 + 0.2
	local neckZ = anchors.headCenter.Z + anchors.headSize.Z / 2 - 0.3
	local collarSize = Vector3.new(anchors.headSize.X * 0.8, 0.3, 0.8)
	context:addBlock("Collar", collarSize, Vector3.new(0, neckY, neckZ), Color3.fromRGB(230, 50, 60))
	context:addBlock("Bell", Vector3.new(0.45, 0.45, 0.4), Vector3.new(0, neckY - 0.25, neckZ - 0.45), Color3.fromRGB(255, 205, 40), { material = Enum.Material.Metal })
end

-- Body decorations ---------------------------------------------------------------

function PetFeatures.belly(context)
	local anchors = context:getAnchors()
	local isUpright = context.archetype == "biped" or context.archetype == "blob"
	if isUpright then
		local size = Vector3.new(anchors.bodySize.X * 0.7, anchors.bodySize.Y * 0.6, 0.08)
		local position = anchors.bodyCenter + Vector3.new(0, -anchors.bodySize.Y * 0.12, -anchors.bodySize.Z / 2 - 0.04)
		context:addBlock("Belly", size, position, context.palette.secondary)
	else
		local size = Vector3.new(anchors.bodySize.X * 0.75, 0.08, anchors.bodySize.Z * 0.8)
		local position = anchors.bodyCenter - Vector3.new(0, anchors.bodySize.Y / 2 + 0.04, 0)
		context:addBlock("Belly", size, position, context.palette.secondary)
	end
end

function PetFeatures.shell(context)
	local anchors = context:getAnchors()
	local base = anchors.bodyCenter + Vector3.new(0, anchors.bodySize.Y / 2 + 0.35, 0)
	context:addBlock("Shell", Vector3.new(anchors.bodySize.X + 0.5, 0.9, anchors.bodySize.Z + 0.3), base, context.palette.accent)
	context:addBlock("ShellTop", Vector3.new(anchors.bodySize.X - 0.5, 0.45, anchors.bodySize.Z - 0.9), base + Vector3.new(0, 0.6, 0), context.palette.secondary)
end

function PetFeatures.snailShell(context)
	local anchors = context:getAnchors()
	local base = anchors.bodyCenter + Vector3.new(0, anchors.bodySize.Y / 2 + 1.1, 0.5)
	context:addBlock("Shell", Vector3.new(1.8, 2.4, 2.4), base, context.palette.accent)
	for _, side in SIDES do
		context:addBlock("ShellSpiral", Vector3.new(0.06, 1.2, 1.2), base + Vector3.new(side * 0.92, 0, 0), context.palette.secondary)
		context:addBlock("ShellCore", Vector3.new(0.08, 0.5, 0.5), base + Vector3.new(side * 0.93, 0, 0), context.palette.accent)
	end
end

function PetFeatures.mushroomCap(context)
	local anchors = context:getAnchors()
	local base = anchors.bodyCenter + Vector3.new(0, anchors.bodySize.Y / 2 + 0.5, 0)
	context:addBlock("Cap", Vector3.new(anchors.bodySize.X + 1.4, 1.1, anchors.bodySize.Z + 1.4), base, context.palette.accent)
	context:addBlock("CapTop", Vector3.new(anchors.bodySize.X, 0.6, anchors.bodySize.Z), base + Vector3.new(0, 0.8, 0), context.palette.accent)
	for _, offset in { Vector3.new(-1, 0, -0.8), Vector3.new(1.1, 0, 0.3), Vector3.new(-0.3, 0, 1), Vector3.new(0.4, 0.3, -0.3) } do
		context:addBlock("CapDot", Vector3.new(0.55, 0.12, 0.55), base + offset + Vector3.new(0, 0.6 + offset.Y, 0), WHITE)
	end
end

function PetFeatures.jelly(context)
	for _, part in context.model:GetChildren() do
		if part:IsA("BasePart") and part:GetAttribute("PetPartTag") == "Body" then
			part.Transparency = 0.35
			part.Material = Enum.Material.Glass
		end
	end
	local anchors = context:getAnchors()
	context:addBlock("Core", anchors.bodySize * 0.4, anchors.bodyCenter, context.palette.secondary, { material = NEON })
end

local function addSpikes(context, material: Enum.Material?)
	local anchors = context:getAnchors()
	local topY = context:bodyTopY()
	local startZ = anchors.bodyCenter.Z - anchors.bodySize.Z / 2 + 0.5
	local endZ = anchors.bodyCenter.Z + anchors.bodySize.Z / 2
	for z = startZ, endZ, 0.9 do
		context:addBlock("Spike", Vector3.new(0.4, 0.6, 0.4), Vector3.new(0, topY + 0.3, z), context.palette.accent, { material = material })
	end
end

local function addSail(context, material: Enum.Material?)
	local anchors = context:getAnchors()
	local topY = context:bodyTopY()
	local startZ = anchors.bodyCenter.Z - anchors.bodySize.Z / 2 + 0.4
	local count = 6
	for index = 0, count - 1 do
		local progress = index / (count - 1)
		local height = 0.8 + math.sin(progress * math.pi) * 1.8
		local z = startZ + progress * (anchors.bodySize.Z - 0.6)
		context:addBlock("Sail", Vector3.new(0.3, height, 0.65), Vector3.new(0, topY + height / 2, z), context.palette.accent, { material = material })
	end
end

function PetFeatures.spikes(context)
	addSpikes(context, nil)
end

function PetFeatures.glowSpikes(context)
	addSpikes(context, NEON)
end

function PetFeatures.sail(context)
	addSail(context, nil)
end

function PetFeatures.glowSail(context)
	addSail(context, NEON)
end

-- Glowing bioluminescent spots on both sides of the body.
function PetFeatures.glowSpots(context)
	local anchors = context:getAnchors()
	local random = Random.new(11)
	for index = 1, 10 do
		local side = if index % 2 == 0 then -1 else 1
		local y = anchors.bodyCenter.Y + (random:NextNumber() - 0.5) * anchors.bodySize.Y * 0.7
		local z = anchors.bodyCenter.Z + (random:NextNumber() - 0.5) * anchors.bodySize.Z * 0.75
		local size = random:NextNumber(0.3, 0.55)
		local position = Vector3.new(side * (anchors.bodySize.X / 2 + 0.03), y, z)
		context:addBlock("GlowSpot", Vector3.new(0.08, size, size), position, context.palette.accent, { material = NEON })
	end
end

-- Tapered tail stock behind the body; moves the tail anchor so tail features attach at its end.
function PetFeatures.whaleTail(context)
	local anchors = context:getAnchors()
	local backZ = anchors.bodyCenter.Z + anchors.bodySize.Z / 2
	local y = anchors.bodyCenter.Y
	context:addBlock("TailStock", Vector3.new(anchors.bodySize.X * 0.62, anchors.bodySize.Y * 0.6, 1.8), Vector3.new(0, y + 0.1, backZ + 0.9), context.palette.primary)
	context:addBlock("TailStock2", Vector3.new(anchors.bodySize.X * 0.34, anchors.bodySize.Y * 0.34, 1.6), Vector3.new(0, y + 0.3, backZ + 2.5), context.palette.primary)
	anchors.tailBase = Vector3.new(0, y + 0.3, backZ + 3.2)
end

function PetFeatures.sideFins(context)
	local anchors = context:getAnchors()
	for _, side in SIDES do
		local position = anchors.bodyCenter + Vector3.new(side * (anchors.bodySize.X / 2 + 0.7), -anchors.bodySize.Y * 0.25, -anchors.bodySize.Z * 0.15)
		local cframe = CFrame.new(position) * CFrame.Angles(0, 0, math.rad(side * -25))
		context:addBlock("Fin", Vector3.new(1.6, 0.25, 1.2), cframe, context.palette.secondary)
	end
end

-- Flames streaming from the mouth (Mythic dragons).
function PetFeatures.fireBreath(context)
	local anchors = context:getAnchors()
	local attachment = Instance.new("Attachment")
	attachment.Name = "BreathAttachment"
	attachment.Position = Vector3.new(0, anchors.headCenter.Y - anchors.headSize.Y * 0.2, context:headFrontZ() - 0.3)
	attachment.Parent = context.model:FindFirstChild("Root")

	local fire = Instance.new("ParticleEmitter")
	fire.Name = "FireBreath"
	fire.Texture = "rbxasset://textures/particles/fire_main.dds"
	fire.Color = ColorSequence.new(Color3.fromRGB(255, 230, 90), Color3.fromRGB(255, 70, 30))
	fire.LightEmission = 1
	fire.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(0.5, 1.2),
		NumberSequenceKeypoint.new(1, 0),
	})
	fire.Transparency = NumberSequence.new(0.1, 1)
	fire.Lifetime = NumberRange.new(0.35, 0.6)
	fire.Rate = 16
	fire.Speed = NumberRange.new(4, 6)
	fire.SpreadAngle = Vector2.new(12, 12)
	-- An attachment's Front is -Z, which is where pets face.
	fire.EmissionDirection = Enum.NormalId.Front
	fire.Parent = attachment
end

function PetFeatures.dorsalFin(context)
	local anchors = context:getAnchors()
	local base = Vector3.new(0, context:bodyTopY() + 0.55, anchors.bodyCenter.Z + 0.2)
	context:addBlock("DorsalFin", Vector3.new(0.3, 1.1, 1.1), base, context.palette.primary)
	context:addBlock("DorsalFinTip", Vector3.new(0.25, 0.6, 0.5), base + Vector3.new(0, 0.8, 0.3), context.palette.primary)
end

function PetFeatures.stars(context)
	local anchors = context:getAnchors()
	local random = Random.new(42)
	for _ = 1, 10 do
		local offset = Vector3.new(
			(random:NextNumber() - 0.5) * anchors.bodySize.X,
			(random:NextNumber() - 0.5) * anchors.bodySize.Y,
			(random:NextNumber() - 0.5) * anchors.bodySize.Z
		)
		-- Push each speck out to the nearest side face so it sits on the surface.
		local position = anchors.bodyCenter + offset
		local side = if random:NextNumber() < 0.5 then -1 else 1
		position = Vector3.new(anchors.bodyCenter.X + side * (anchors.bodySize.X / 2 + 0.03), position.Y, position.Z)
		context:addBlock("Star", Vector3.new(0.08, 0.25, 0.25), position, context.palette.accent, { material = NEON })
	end
end

function PetFeatures.neonStripes(context)
	local anchors = context:getAnchors()
	for _, side in SIDES do
		for index = -1, 1 do
			local position = anchors.bodyCenter + Vector3.new(side * (anchors.bodySize.X / 2 + 0.03), 0, index * anchors.bodySize.Z * 0.28)
			context:addBlock("Stripe", Vector3.new(0.06, anchors.bodySize.Y * 0.7, 0.25), position, context.palette.accent, { material = NEON })
		end
	end
end

-- Limbs, wings & accessories ---------------------------------------------------------

function PetFeatures.wingsSmall(context)
	local anchors = context:getAnchors()
	for _, side in SIDES do
		local position = anchors.bodyCenter + Vector3.new(side * (anchors.bodySize.X / 2 + 0.15), 0.1, 0)
		context:addBlock("Wing", Vector3.new(0.3, anchors.bodySize.Y * 0.7, anchors.bodySize.Z * 0.6), position, context.palette.primary)
	end
end

function PetFeatures.wingsBig(context)
	local anchors = context:getAnchors()
	for _, side in SIDES do
		local root = Vector3.new(side * (anchors.bodySize.X / 2 + 1.1), context:bodyTopY() + 0.5, anchors.bodyCenter.Z)
		local cframe = CFrame.new(root) * CFrame.Angles(0, 0, math.rad(side * -30))
		context:addBlock("Wing", Vector3.new(2.6, 0.3, 2.8), cframe, context.palette.accent)
		context:addBlock("WingTip", Vector3.new(1.4, 0.25, 1.8), cframe * CFrame.new(side * 1.8, 0, 0.3), context.palette.secondary)
	end
end

function PetFeatures.arms(context)
	local anchors = context:getAnchors()
	for _, side in SIDES do
		local position = anchors.bodyCenter + Vector3.new(side * (anchors.bodySize.X / 2 + 0.45), -0.3, -0.2)
		context:addBlock("Arm", Vector3.new(0.85, anchors.bodySize.Y * 0.85, 0.85), position, context.palette.primary)
	end
end

function PetFeatures.banana(context)
	local anchors = context:getAnchors()
	local yellow = Color3.fromRGB(255, 225, 50)
	local hand = anchors.bodyCenter + Vector3.new(anchors.bodySize.X / 2 + 0.45, -anchors.bodySize.Y * 0.35, -0.9)
	context:addBlock("Banana1", Vector3.new(0.4, 0.4, 0.9), CFrame.new(hand) * CFrame.Angles(math.rad(30), 0, 0), yellow)
	context:addBlock("Banana2", Vector3.new(0.4, 0.4, 0.9), CFrame.new(hand + Vector3.new(0, 0.55, -0.5)) * CFrame.Angles(math.rad(70), 0, 0), yellow)
	context:addBlock("BananaTip", Vector3.new(0.2, 0.3, 0.2), hand + Vector3.new(0, 1, -0.75), Color3.fromRGB(90, 60, 30))
end

-- Darker paw at the bottom of every leg (added to all legged pets by PetFactory).
function PetFeatures.paws(context)
	local anchors = context:getAnchors()
	local pawColor = context:legColor():Lerp(BLACK, 0.3)
	for _, foot in anchors.feet do
		local size = Vector3.new(anchors.footSize.X + 0.12, 0.32, anchors.footSize.Z + 0.22)
		context:addBlock("Paw", size, foot + Vector3.new(0, 0.16, -0.06), pawColor, { tag = "Leg" })
	end
end

function PetFeatures.hooves(context)
	local anchors = context:getAnchors()
	for _, foot in anchors.feet do
		local size = Vector3.new(anchors.footSize.X + 0.15, 0.4, anchors.footSize.Z + 0.15)
		context:addBlock("Hoof", size, foot + Vector3.new(0, 0.2, 0), context.palette.accent, { material = Enum.Material.Metal })
	end
end

-- Three claws poking out in front of each foot.
function PetFeatures.talons(context)
	local anchors = context:getAnchors()
	local clawColor = Color3.fromRGB(240, 235, 220)
	for _, foot in anchors.feet do
		context:addBlock("Paw", Vector3.new(anchors.footSize.X + 0.1, 0.3, anchors.footSize.Z + 0.1), foot + Vector3.new(0, 0.15, 0), context:legColor():Lerp(BLACK, 0.3))
		for index = -1, 1 do
			local position = foot + Vector3.new(index * anchors.footSize.X * 0.32, 0.12, -anchors.footSize.Z / 2 - 0.18)
			context:addBlock("Claw", Vector3.new(0.16, 0.2, 0.36), position, clawColor)
		end
	end
end

-- Cosy scarf around the neck with a hanging end.
function PetFeatures.scarf(context)
	local anchors = context:getAnchors()
	local scarfColor = Color3.fromRGB(230, 60, 70)
	local stripeColor = Color3.fromRGB(255, 235, 235)
	local neckY = anchors.headCenter.Y - anchors.headSize.Y / 2 + 0.25
	local neckZ = anchors.headCenter.Z + anchors.headSize.Z / 2 - 0.25
	local wrapSize = Vector3.new(anchors.headSize.X + 0.3, 0.55, 0.7)
	context:addBlock("Scarf", wrapSize, Vector3.new(0, neckY, neckZ), scarfColor)
	context:addBlock("ScarfStripe", wrapSize + Vector3.new(0.04, -0.35, 0.04), Vector3.new(0, neckY, neckZ), stripeColor)
	local endPosition = Vector3.new(anchors.headSize.X * 0.3, neckY - 0.6, neckZ - 0.35)
	context:addBlock("ScarfEnd", Vector3.new(0.45, 1, 0.16), endPosition, scarfColor)
end

-- Lower jaw hanging open, with a red mouth inside (big predators).
function PetFeatures.jaw(context)
	local anchors = context:getAnchors()
	local jawSize = Vector3.new(anchors.headSize.X * 0.82, anchors.headSize.Y * 0.28, anchors.headSize.Z * 0.75)
	local headBottomY = anchors.headCenter.Y - anchors.headSize.Y / 2
	local jawCenter = Vector3.new(0, headBottomY - jawSize.Y / 2 + 0.05, context:headFrontZ() + jawSize.Z / 2 - 0.05)
	context:addBlock("Jaw", jawSize, jawCenter, context.palette.secondary)
	local mouthSize = Vector3.new(jawSize.X * 0.8, 0.14, jawSize.Z * 0.85)
	context:addBlock("Mouth", mouthSize, jawCenter + Vector3.new(0, jawSize.Y / 2, -0.02), Color3.fromRGB(200, 40, 60))
	for index = -1, 1, 2 do
		local position = Vector3.new(index * jawSize.X * 0.32, jawCenter.Y + jawSize.Y / 2 + 0.15, context:headFrontZ() + 0.1)
		context:addBlock("Fang", Vector3.new(0.18, 0.32, 0.18), position, WHITE)
	end
end

function PetFeatures.sneakers(context)
	local anchors = context:getAnchors()
	for _, foot in anchors.feet do
		local position = foot + Vector3.new(0, 0.22, -0.15)
		context:addBlock("Sneaker", Vector3.new(anchors.footSize.X + 0.25, 0.45, anchors.footSize.Z + 0.6), position, WHITE)
		context:addBlock("SneakerStripe", Vector3.new(anchors.footSize.X + 0.28, 0.15, 0.5), position + Vector3.new(0, 0.05, 0), Color3.fromRGB(255, 50, 60))
	end
end

function PetFeatures.tentacles(context)
	local anchors = context:getAnchors()
	local bottomY = anchors.bodyCenter.Y - anchors.bodySize.Y / 2
	local radius = math.min(anchors.bodySize.X, anchors.bodySize.Z) * 0.38
	for index = 0, 7 do
		local angle = index / 8 * math.pi * 2
		local offset = Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
		context:addBlock("Tentacle", Vector3.new(0.5, 1.4, 0.5), Vector3.new(0, bottomY - 0.7, anchors.bodyCenter.Z) + offset, context.palette.primary)
		context:addBlock("TentacleTip", Vector3.new(0.4, 0.4, 0.4), Vector3.new(0, bottomY - 1.3, anchors.bodyCenter.Z) + offset * 1.2, context.palette.secondary)
	end
end

function PetFeatures.rockets(context)
	local anchors = context:getAnchors()
	local grey = Color3.fromRGB(170, 175, 190)
	for _, side in SIDES do
		local base = Vector3.new(side * 0.7, context:bodyTopY() + 0.45, anchors.bodyCenter.Z + 0.6)
		context:addBlock("Rocket", Vector3.new(0.8, 0.8, 1.8), base, grey, { material = Enum.Material.Metal })
		context:addBlock("RocketNose", Vector3.new(0.5, 0.5, 0.4), base + Vector3.new(0, 0, -1.05), Color3.fromRGB(255, 60, 60))
		context:addBlock("RocketFlame", Vector3.new(0.55, 0.55, 0.8), base + Vector3.new(0, 0, 1.3), Color3.fromRGB(255, 140, 30), { material = NEON, transparency = 0.1 })
	end
end

function PetFeatures.fireTrail(context)
	local anchors = context:getAnchors()
	local attachment = Instance.new("Attachment")
	attachment.Name = "FireAttachment"
	attachment.Position = anchors.bodyCenter
	attachment.Parent = context.model:FindFirstChild("Root") or context.model:FindFirstChild("Body")

	local fire = Instance.new("ParticleEmitter")
	fire.Texture = "rbxasset://textures/particles/fire_main.dds"
	fire.Color = ColorSequence.new(Color3.fromRGB(255, 220, 60), Color3.fromRGB(255, 60, 20))
	fire.LightEmission = 1
	fire.Size = NumberSequence.new(1.2, 0)
	fire.Lifetime = NumberRange.new(0.5, 0.9)
	fire.Rate = 18
	fire.Speed = NumberRange.new(1, 2)
	fire.SpreadAngle = Vector2.new(25, 25)
	fire.Parent = attachment
end

-- Tails ------------------------------------------------------------------------------

function PetFeatures.tailPuff(context)
	local anchors = context:getAnchors()
	context:addBlock("Tail", Vector3.new(0.8, 0.8, 0.6), anchors.tailBase + Vector3.new(0, 0, 0.3), context.palette.secondary)
end

function PetFeatures.tailLong(context)
	local anchors = context:getAnchors()
	context:addBlock("Tail", Vector3.new(0.45, 0.45, 1.6), anchors.tailBase + Vector3.new(0, 0.3, 0.8), context.palette.primary)
	context:addBlock("TailTip", Vector3.new(0.6, 0.6, 0.5), anchors.tailBase + Vector3.new(0, 0.3, 1.8), context.palette.accent)
end

function PetFeatures.tailBushy(context)
	local anchors = context:getAnchors()
	local cframe = CFrame.new(anchors.tailBase + Vector3.new(0, 0.5, 0.9)) * CFrame.Angles(math.rad(-25), 0, 0)
	context:addBlock("Tail", Vector3.new(1, 1, 2), cframe, context.palette.primary)
	context:addBlock("TailTip", Vector3.new(1.05, 1.05, 0.7), cframe * CFrame.new(0, 0, 1.3), context.palette.secondary)
end

function PetFeatures.tailCurly(context)
	local anchors = context:getAnchors()
	local base = anchors.tailBase + Vector3.new(0, 0.2, 0.2)
	context:addBlock("Tail1", Vector3.new(0.25, 0.25, 0.4), base, context.palette.primary)
	context:addBlock("Tail2", Vector3.new(0.25, 0.4, 0.25), base + Vector3.new(0, 0.25, 0.2), context.palette.primary)
	context:addBlock("Tail3", Vector3.new(0.25, 0.25, 0.3), base + Vector3.new(0, 0.4, 0.05), context.palette.primary)
end

function PetFeatures.tailFin(context)
	local anchors = context:getAnchors()
	context:addBlock("TailFin", Vector3.new(2.8, 0.3, 1.2), anchors.tailBase + Vector3.new(0, 0.2, 0.55), context.palette.primary)
end

function PetFeatures.tailFeathers(context)
	local anchors = context:getAnchors()
	for index = -1, 1 do
		local cframe = CFrame.new(anchors.tailBase + Vector3.new(index * 0.45, 0.4, 1.1))
			* CFrame.Angles(math.rad(-20), math.rad(index * 15), 0)
		context:addBlock("Feather", Vector3.new(0.35, 0.15, 2.2), cframe, context.palette.secondary, { material = NEON })
	end
end

function PetFeatures.tailRainbow(context)
	local anchors = context:getAnchors()
	local strandSize = Vector3.new(0.7, 0.3, 0.4)
	for index, color in RAINBOW_COLORS do
		-- The cascade starts against the body and levels out at the floor on short pets.
		local y = math.max(anchors.tailBase.Y + 0.4 - index * 0.25, strandSize.Y / 2)
		local position = Vector3.new(anchors.tailBase.X, y, anchors.tailBase.Z + index * 0.18)
		context:addBlock("TailStrand", strandSize, position, color, { material = NEON })
	end
end

function PetFeatures.maneRainbow(context)
	local anchors = context:getAnchors()
	for index, color in RAINBOW_COLORS do
		local position = Vector3.new(0, context:headTopY() + 0.15 - index * 0.25, anchors.headCenter.Z + 0.6 + index * 0.25)
		context:addBlock("ManeStrand", Vector3.new(0.5, 0.35, 0.5), position, color, { material = NEON })
	end
end

function PetFeatures.nineTails(context)
	local anchors = context:getAnchors()
	for index = -2, 2 do
		local cframe = CFrame.new(anchors.tailBase + Vector3.new(0, 0.6, 0.3))
			* CFrame.Angles(math.rad(-40), math.rad(index * 22), 0)
			* CFrame.new(0, 0, 1.2)
		context:addBlock("Tail", Vector3.new(0.6, 0.6, 2.4), cframe, context.palette.primary)
		context:addBlock("TailTip", Vector3.new(0.65, 0.65, 0.6), cframe * CFrame.new(0, 0, 1.3), context.palette.secondary, { material = NEON })
	end
end

return table.freeze(PetFeatures)
