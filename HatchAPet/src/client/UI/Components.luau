--[[
	Reusable UI building blocks. Everything is created in code so the UI ships
	with the scripts and stays consistent.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local PetFactory = require(ReplicatedStorage.Shared.PetFactory)
local SoundController = require(script.Parent.Parent.Controllers.SoundController)
local Layout = require(script.Parent.Layout)
local Theme = require(script.Parent.Theme)

local PRESS_TWEEN = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local RELEASE_TWEEN = TweenInfo.new(0.25, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

local Components = {}

function Components.create(className: string, properties: { [string]: any }?, children: { Instance }?): any
	local instance = Instance.new(className)
	local parent = nil
	for key, value in properties or {} do
		if key == "Parent" then
			parent = value
		else
			(instance :: any)[key] = value
		end
	end
	for _, child in children or {} do
		child.Parent = instance
	end
	instance.Parent = parent
	return instance
end

function Components.corner(radius: number?): UICorner
	return Components.create("UICorner", { CornerRadius = UDim.new(0, radius or Theme.CORNER_RADIUS) })
end

function Components.stroke(thickness: number?, color: Color3?): UIStroke
	return Components.create("UIStroke", {
		Thickness = thickness or Theme.STROKE_THICKNESS,
		Color = color or Theme.OUTLINE,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function Components.textStroke(thickness: number?): UIStroke
	return Components.create("UIStroke", { Thickness = thickness or 2.5, Color = Theme.OUTLINE })
end

function Components.verticalGradient(topColor: Color3, bottomColor: Color3): UIGradient
	return Components.create("UIGradient", {
		Color = ColorSequence.new(topColor, bottomColor),
		Rotation = 90,
	})
end

function Components.padding(pixels: number): UIPadding
	local amount = UDim.new(0, pixels)
	return Components.create("UIPadding", { PaddingTop = amount, PaddingBottom = amount, PaddingLeft = amount, PaddingRight = amount })
end

export type AdaptiveScaleOptions = {
	-- Pixels kept free around the element when it has to shrink to fit (default 8).
	margin: number?,
	-- Also keep out of the reserved bands (windows: tutorial card, compact HUD menu).
	avoidReserves: boolean?,
}

--[[
	Adds a UIScale to a top-level element so its offset-sized design stays proportional to
	the reference resolution (Layout.getScale; phones get smaller UI) and never outgrows
	the safe area: it shrinks further when its offset size would not fit (Layout.fitScale).
	It scales around the element's AnchorPoint, so corner-anchored HUD pieces stay in their
	corners. popIn animates towards the "TargetScale" attribute so the two never fight.
]]
function Components.adaptiveScale(guiObject: GuiObject, options: AdaptiveScaleOptions?): UIScale
	local uiScale = Components.create("UIScale", { Name = "AdaptiveScale", Parent = guiObject })
	local margin = if options and options.margin then options.margin else 8
	local avoidReserves = options ~= nil and options.avoidReserves == true
	local function updateScale()
		local designSize = Vector2.new(guiObject.Size.X.Offset, guiObject.Size.Y.Offset)
		local targetScale = Layout.fitScale(designSize, margin, avoidReserves)
		uiScale:SetAttribute("TargetScale", targetScale)
		uiScale.Scale = targetScale
	end
	local layoutConnection = Layout.changed:connect(updateScale)
	guiObject:GetPropertyChangedSignal("Size"):Connect(updateScale)
	guiObject.Destroying:Connect(function()
		layoutConnection:disconnect()
	end)
	updateScale()
	return uiScale
end

function Components.screenGui(name: string, displayOrder: number?): ScreenGui
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	return Components.create("ScreenGui", {
		Name = name,
		ResetOnSpawn = false,
		IgnoreGuiInset = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = displayOrder or 0,
		Parent = playerGui,
	})
end

function Components.label(properties: { [string]: any }): TextLabel
	local label = Components.create("TextLabel", {
		BackgroundTransparency = 1,
		Font = Theme.FONT,
		TextColor3 = Theme.WHITE,
		TextScaled = true,
		RichText = true,
	})
	for key, value in properties do
		if key ~= "Parent" then
			(label :: any)[key] = value
		end
	end
	if properties.TextColor3 ~= Theme.TEXT_DARK then
		Components.textStroke().Parent = label
	end
	label.Parent = properties.Parent
	return label
end

function Components.icon(iconKey: string, properties: { [string]: any }): GuiObject
	local iconConfig = Theme.ICONS[iconKey]
	if iconConfig and iconConfig.image then
		local image = Components.create("ImageLabel", { BackgroundTransparency = 1, Image = iconConfig.image, ScaleType = Enum.ScaleType.Fit })
		for key, value in properties do
			(image :: any)[key] = value
		end
		return image
	end
	local label = Components.create("TextLabel", {
		BackgroundTransparency = 1,
		Font = Theme.FONT,
		TextScaled = true,
		Text = if iconConfig then iconConfig.emoji else iconKey,
	})
	for key, value in properties do
		(label :: any)[key] = value
	end
	return label
end

-- Squash-and-stretch press feedback for any GuiButton.
function Components.addPressEffect(button: GuiButton)
	local scale = button:FindFirstChildOfClass("UIScale") or Components.create("UIScale", { Parent = button })
	button.MouseEnter:Connect(function()
		TweenService:Create(scale, PRESS_TWEEN, { Scale = 1.05 }):Play()
	end)
	button.MouseLeave:Connect(function()
		TweenService:Create(scale, RELEASE_TWEEN, { Scale = 1 }):Play()
	end)
	button.MouseButton1Down:Connect(function()
		TweenService:Create(scale, PRESS_TWEEN, { Scale = 0.9 }):Play()
	end)
	button.MouseButton1Up:Connect(function()
		TweenService:Create(scale, RELEASE_TWEEN, { Scale = 1 }):Play()
	end)
end

export type ButtonOptions = {
	text: string,
	color: Color3,
	size: UDim2,
	position: UDim2?,
	anchorPoint: Vector2?,
	icon: string?,
	layoutOrder: number?,
	parent: Instance?,
	onClick: (() -> ())?,
	-- Square tile: big icon on top, short caption below (compact menus).
	isTile: boolean?,
}

--[[
	Chunky outlined button with a darker "base" below it for a 3D look.
	Returns the button; its text lives in the child TextLabel "Label".
]]
function Components.button(options: ButtonOptions): TextButton
	local button = Components.create("TextButton", {
		Name = options.text,
		Size = options.size,
		Position = options.position or UDim2.new(),
		AnchorPoint = options.anchorPoint or Vector2.zero,
		BackgroundColor3 = options.color,
		AutoButtonColor = false,
		Text = "",
		LayoutOrder = options.layoutOrder or 0,
	}, {
		Components.corner(),
		Components.stroke(),
		Components.verticalGradient(Theme.lighten(options.color, 0.35), Theme.darken(options.color, 0.12)),
	})

	local hasIcon = options.icon ~= nil
	if options.isTile and hasIcon then
		Components.icon(options.icon :: string, {
			Name = "Icon",
			Size = UDim2.fromScale(0.62, 0.62),
			SizeConstraint = Enum.SizeConstraint.RelativeXX,
			Position = UDim2.fromScale(0.5, 0.06),
			AnchorPoint = Vector2.new(0.5, 0),
			Parent = button,
		})
		Components.label({
			Name = "Label",
			Text = options.text,
			Size = UDim2.fromScale(0.94, 0.3),
			Position = UDim2.new(0.5, 0, 1, -4),
			AnchorPoint = Vector2.new(0.5, 1),
			Parent = button,
		})
	else
		if hasIcon then
			Components.icon(options.icon :: string, {
				Name = "Icon",
				Size = UDim2.fromScale(0.8, 0.8),
				SizeConstraint = Enum.SizeConstraint.RelativeYY,
				Position = UDim2.new(0, 6, 0.5, 0),
				AnchorPoint = Vector2.new(0, 0.5),
				Parent = button,
			})
		end
		Components.label({
			Name = "Label",
			Text = options.text,
			Size = if hasIcon then UDim2.fromScale(0.62, 0.7) else UDim2.fromScale(0.9, 0.7),
			Position = if hasIcon then UDim2.new(1, -8, 0.5, 0) else UDim2.fromScale(0.5, 0.5),
			AnchorPoint = if hasIcon then Vector2.new(1, 0.5) else Vector2.new(0.5, 0.5),
			TextXAlignment = if hasIcon then Enum.TextXAlignment.Right else Enum.TextXAlignment.Center,
			Parent = button,
		})
	end

	Components.addPressEffect(button)
	button.Activated:Connect(function()
		SoundController.play("Click")
	end)
	if options.onClick then
		button.Activated:Connect(options.onClick)
	end
	button.Parent = options.parent
	return button
end

function Components.setButtonText(button: TextButton, text: string)
	local label = button:FindFirstChild("Label") :: TextLabel?
	if label then
		label.Text = text
	end
end

function Components.setButtonColor(button: TextButton, color: Color3)
	button.BackgroundColor3 = color
	local gradient = button:FindFirstChildOfClass("UIGradient")
	if gradient then
		gradient.Color = ColorSequence.new(Theme.lighten(color, 0.35), Theme.darken(color, 0.12))
	end
end

-- Small red "!" badge for buttons with something to claim.
function Components.badge(parent: GuiObject): Frame
	local badge = Components.create("Frame", {
		Name = "Badge",
		Size = UDim2.fromOffset(26, 26),
		Position = UDim2.new(1, -8, 0, -8),
		BackgroundColor3 = Theme.RED,
		Visible = false,
		ZIndex = 5,
		Parent = parent,
	}, { Components.corner(13), Components.stroke(2) })
	Components.label({ Text = "!", Size = UDim2.fromScale(0.8, 0.8), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), ZIndex = 6, Parent = badge })
	return badge
end

local function createPetViewport(parent: GuiObject, model: Model, isSilhouette: boolean?): (ViewportFrame, Model)
	local viewport = Components.create("ViewportFrame", {
		Name = "PetViewport",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Ambient = Color3.fromRGB(200, 200, 210),
		LightColor = Color3.new(1, 1, 1),
		LightDirection = Vector3.new(-1, -2, 1),
		ImageColor3 = if isSilhouette then Color3.new(0, 0, 0) else Color3.new(1, 1, 1),
		Parent = parent,
	})
	model.Parent = viewport

	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	camera.Parent = viewport
	viewport.CurrentCamera = camera

	local boundingCFrame, size = model:GetBoundingBox()
	local radius = size.Magnitude / 2
	local distance = radius / math.tan(math.rad(camera.FieldOfView / 2)) * 1.05
	local focus = boundingCFrame.Position
	-- Pets face -Z, so look at them from the -Z side, slightly left and above.
	local cameraPosition = focus + Vector3.new(-0.45, 0.35, -1).Unit * distance
	camera.CFrame = CFrame.lookAt(cameraPosition, focus)
	return viewport, model
end

--[[
	Renders a species in a ViewportFrame, framed from the front-left.
	`isSilhouette` tints it black (undiscovered pets in the Index).
]]
function Components.petViewport(parent: GuiObject, petId: string, options: {
	modifiers: { [string]: boolean }?,
	isSilhouette: boolean?,
}?): (ViewportFrame, Model)
	local model = PetFactory.build(petId, {
		weight = 1,
		modifiers = if options then options.modifiers else nil,
	})
	return createPetViewport(parent, model, options and options.isSilhouette)
end

-- Renders an owned pet record (species or fusion) at a common size.
function Components.petRecordViewport(parent: GuiObject, pet, options: { isSilhouette: boolean? }?): (ViewportFrame, Model)
	local model = PetFactory.buildPet(pet, { weight = 1 })
	return createPetViewport(parent, model, options and options.isSilhouette)
end

-- Applies a rarity's colour (or its gradient, for the top tiers) to a text label.
function Components.applyRarityColor(label: TextLabel, rarity)
	local existing = label:FindFirstChild("RarityGradient")
	if existing then
		existing:Destroy()
	end
	if rarity.gradient then
		label.TextColor3 = Theme.WHITE
		Components.create("UIGradient", { Name = "RarityGradient", Color = rarity.gradient, Parent = label })
	else
		label.TextColor3 = rarity.color
	end
end

-- Paints a frame in a rarity's colour (or its gradient, for the top tiers).
function Components.applyRarityFill(frame: GuiObject, rarity)
	local existing = frame:FindFirstChild("RarityGradient")
	if existing then
		existing:Destroy()
	end
	if rarity.gradient then
		frame.BackgroundColor3 = Theme.WHITE
		Components.create("UIGradient", { Name = "RarityGradient", Color = rarity.gradient, Parent = frame })
	else
		frame.BackgroundColor3 = rarity.color
	end
end

function Components.popIn(guiObject: GuiObject)
	local scale = guiObject:FindFirstChildOfClass("UIScale") or Components.create("UIScale", { Parent = guiObject })
	local targetScale = scale:GetAttribute("TargetScale") or 1
	scale.Scale = targetScale * 0.3
	local tween = TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = targetScale })
	-- The layout may change mid-animation (e.g. a window moving below the tutorial card):
	-- end on the latest target, not the one the tween started with.
	tween.Completed:Connect(function()
		scale.Scale = scale:GetAttribute("TargetScale") or targetScale
	end)
	tween:Play()
end

function Components.clearChildren(parent: Instance, keepClassNames: { string }?)
	for _, child in parent:GetChildren() do
		if not keepClassNames or not table.find(keepClassNames, child.ClassName) then
			child:Destroy()
		end
	end
end

return table.freeze(Components)
