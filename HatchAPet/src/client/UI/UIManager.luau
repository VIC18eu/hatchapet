--[[
	Owns the panels ScreenGui and guarantees only one panel is open at a time.
	Panels are created with UIManager.createWindow and opened by name.

	Windows are designed at a fixed reference size and always fit the screen: they scale
	down on small screens (phones) and sit centred in the space left by the reserved
	bands (Layout.setReserve: the tutorial card on top, the compact HUD menu on the left).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Components = require(script.Parent.Components)
local Layout = require(script.Parent.Layout)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)
local Theme = require(script.Parent.Theme)

local GuiService = game:GetService("GuiService")
local UserInputService = game:GetService("UserInputService")

-- Space kept around a window (its close button pokes out of the corner).
local WINDOW_MARGIN = 14

export type Window = {
	name: string,
	frame: Frame,
	content: Frame,
	opened: any,
	closed: any,
}

local UIManager = {
	changed = Signal.new(), -- (openWindowName?) a window opened or closed
}

local panelsGui: ScreenGui? = nil
local windows: { [string]: Window } = {}
local openWindowName: string? = nil

--[[
	On touch screens the thumbstick and jump button would sit on top of (or under) an
	open window, so they are hidden while one is open: you don't walk inside a menu.
]]
local function onOpenWindowChanged()
	if UserInputService.TouchEnabled then
		GuiService.TouchControlsEnabled = openWindowName == nil
	end
	UIManager.changed:fire(openWindowName)
end

local function getPanelsGui(): ScreenGui
	if not panelsGui then
		panelsGui = Components.screenGui("Panels", 10)
	end
	return panelsGui :: ScreenGui
end

function UIManager.createWindow(options: {
	name: string,
	title: string,
	icon: string,
	color: Color3,
	size: Vector2,
	-- Called by the X button instead of closing (e.g. "cancel this trade?").
	onCloseRequested: (() -> ())?,
}): Window
	local frame = Components.create("Frame", {
		Name = options.name,
		Size = UDim2.fromOffset(options.size.X, options.size.Y),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.PANEL,
		-- Sinks taps so they never reach the world or touch controls behind the window.
		Active = true,
		Visible = false,
		Parent = getPanelsGui(),
	}, { Components.corner(20), Components.stroke(4) })
	Components.adaptiveScale(frame, { margin = WINDOW_MARGIN, avoidReserves = true })
	-- Centre the window in the space left by the reserved bands (tutorial card, HUD menu).
	local function placeWindow()
		local safeSize = Layout.getSafeSize()
		local left, top = Layout.getReserve("Left"), Layout.getReserve("Top")
		frame.Position = UDim2.fromOffset(left + (safeSize.X - left) / 2, top + (safeSize.Y - top) / 2)
	end
	Layout.changed:connect(placeWindow)
	placeWindow()

	local header = Components.create("Frame", {
		Name = "Header",
		Size = UDim2.new(1, 0, 0, 58),
		BackgroundColor3 = options.color,
		Parent = frame,
	}, {
		Components.corner(20),
		Components.stroke(4),
		Components.verticalGradient(Theme.lighten(options.color, 0.3), options.color),
	})
	Components.icon(options.icon, {
		Size = UDim2.fromOffset(44, 44),
		Position = UDim2.new(0, 14, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		Parent = header,
	})
	Components.label({
		Text = options.title,
		Size = UDim2.new(1, -140, 0, 40),
		Position = UDim2.new(0, 66, 0.5, 0),
		AnchorPoint = Vector2.new(0, 0.5),
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = header,
	})

	local window: Window = {
		name = options.name,
		frame = frame,
		content = Components.create("Frame", {
			Name = "Content",
			Size = UDim2.new(1, -28, 1, -78),
			Position = UDim2.new(0.5, 0, 0, 68),
			AnchorPoint = Vector2.new(0.5, 0),
			BackgroundTransparency = 1,
			Parent = frame,
		}),
		opened = Signal.new(),
		closed = Signal.new(),
	}

	Components.button({
		text = "X",
		color = Theme.RED,
		size = UDim2.fromOffset(48, 48),
		position = UDim2.new(1, 10, 0, -10),
		anchorPoint = Vector2.new(1, 0),
		parent = frame,
		onClick = function()
			if options.onCloseRequested then
				options.onCloseRequested()
			else
				UIManager.close(options.name)
			end
		end,
	})

	windows[options.name] = window
	return window
end

function UIManager.open(name: string)
	local window = windows[name]
	if not window then
		return
	end
	if openWindowName and openWindowName ~= name then
		UIManager.close(openWindowName)
	end
	openWindowName = name
	window.frame.Visible = true
	Components.popIn(window.frame)
	window.opened:fire()
	onOpenWindowChanged()
end

function UIManager.close(name: string)
	local window = windows[name]
	if not window or not window.frame.Visible then
		return
	end
	window.frame.Visible = false
	if openWindowName == name then
		openWindowName = nil
	end
	window.closed:fire()
	if openWindowName == nil then
		onOpenWindowChanged()
	end
end

function UIManager.toggle(name: string)
	if openWindowName == name then
		UIManager.close(name)
	else
		UIManager.open(name)
	end
end

function UIManager.isOpen(name: string): boolean
	return openWindowName == name
end

function UIManager.isAnyOpen(): boolean
	return openWindowName ~= nil
end

function UIManager.getPanelsGui(): ScreenGui
	return getPanelsGui()
end

return UIManager
