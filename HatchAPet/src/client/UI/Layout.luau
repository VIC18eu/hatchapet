--[[
	Responsive layout: the one place that knows the screen the UI is drawn on.

	  - Safe area: the space our ScreenGuis get (below Roblox's top bar, inside the
	    device's safe insets), measured by an invisible probe ScreenGui.
	  - Scale: the UI is designed at Theme.REFERENCE_SIZE (1280x720) and scaled with a
	    UIScale; phones are clamped to MIN_SCALE so text stays readable.
	  - Compact mode: touch devices and small windows. The HUD then uses a layout that
	    keeps the touch controls free (thumbstick bottom-left, jump bottom-right).
	  - Fitting: `fitScale` gives the largest scale (never above the normal scale) at which
	    a design of a given size fits the safe area, so nothing is ever cut off.
	  - Reserves: bands along the top / left edge that windows must avoid (the tutorial
	    card while a window is open, the compact HUD menu).

	`Layout.changed` fires whenever any of these may have changed.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local Signal = require(game:GetService("ReplicatedStorage").Shared.Util.Signal)
local Theme = require(script.Parent.Theme)

local MIN_SCALE = 0.55
local MAX_SCALE = 1.3
-- Below this safe-area height even a mouse-and-keyboard screen uses the compact HUD.
local COMPACT_MAX_HEIGHT = 520
-- Smallest scale a fitted element may get (a fallback for absurdly small windows).
local MIN_FIT_SCALE = 0.3

local Layout = {
	changed = Signal.new(),
}

export type Edge = "Top" | "Left"

local probe: ScreenGui? = nil
local reserves: { [Edge]: { [string]: number } } = { Top = {}, Left = {} }

-- UserInputService.PreferredInput (newer engine API); nil where it doesn't exist.
local function getPreferredInput(): EnumItem?
	local isOk, preferredInput = pcall(function()
		return (UserInputService :: any).PreferredInput
	end)
	return if isOk then preferredInput else nil
end

-- Invisible ScreenGui whose size is the safe area (created on first use).
local function getProbe(): ScreenGui
	if not probe then
		local newProbe = Instance.new("ScreenGui")
		newProbe.Name = "LayoutProbe"
		newProbe.ResetOnSpawn = false
		newProbe.IgnoreGuiInset = false
		newProbe.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
		newProbe.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
		newProbe:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			Layout.changed:fire()
		end)
		-- A touch laptop switching between touch and keyboard changes the HUD layout.
		if getPreferredInput() then
			UserInputService:GetPropertyChangedSignal("PreferredInput" :: any):Connect(function()
				Layout.changed:fire()
			end)
		end
		probe = newProbe
	end
	return probe :: ScreenGui
end

-- Size in pixels of the area every HUD ScreenGui gets.
function Layout.getSafeSize(): Vector2
	local size = getProbe().AbsoluteSize
	if size.X < 1 or size.Y < 1 then
		-- Not measured yet (first frame): fall back to the camera.
		return workspace.CurrentCamera.ViewportSize
	end
	return size
end

-- Touch is the main input (phones, tablets) rather than an extra on a laptop.
function Layout.isTouchPrimary(): boolean
	local preferredInput = getPreferredInput()
	if preferredInput then
		return preferredInput == (Enum :: any).PreferredInput.Touch
	end
	return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
end

function Layout.isCompact(): boolean
	return Layout.isTouchPrimary() or Layout.getSafeSize().Y < COMPACT_MAX_HEIGHT
end

-- Scale of the reference design on this screen.
function Layout.getScale(): number
	local size = Layout.getSafeSize()
	local ratio = math.min(size.X / Theme.REFERENCE_SIZE.X, size.Y / Theme.REFERENCE_SIZE.Y)
	return math.clamp(ratio, MIN_SCALE, MAX_SCALE)
end

-- Width of the band along `edge` that windows must avoid (the largest active reserve).
function Layout.getReserve(edge: Edge): number
	local reserve = 0
	for _, pixels in reserves[edge] do
		reserve = math.max(reserve, pixels)
	end
	return reserve
end

-- Reserves (or, with 0, releases) a band along an edge of the screen under a key.
function Layout.setReserve(edge: Edge, key: string, pixels: number)
	local value = if pixels > 0 then pixels else nil
	if reserves[edge][key] == value then
		return
	end
	reserves[edge][key] = value
	Layout.changed:fire()
end

--[[
	Largest scale (<= getScale) at which a design of `designSize` reference pixels fits
	the safe area with `margin` pixels around it. With `avoidReserves`, the reserved top
	and left bands are taken out of the available space.
]]
function Layout.fitScale(designSize: Vector2, margin: number?, avoidReserves: boolean?): number
	local size = Layout.getSafeSize()
	local border = margin or 0
	local leftReserve = if avoidReserves then Layout.getReserve("Left") else 0
	local topReserve = if avoidReserves then Layout.getReserve("Top") else 0
	local availableWidth = size.X - border * 2 - leftReserve
	local availableHeight = size.Y - border * 2 - topReserve
	local scale = Layout.getScale()
	if designSize.X > 0 then
		scale = math.min(scale, availableWidth / designSize.X)
	end
	if designSize.Y > 0 then
		scale = math.min(scale, availableHeight / designSize.Y)
	end
	return math.max(scale, MIN_FIT_SCALE)
end

return Layout
