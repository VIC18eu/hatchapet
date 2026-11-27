--[[
	SpinSettings: the settings overlay (gear button) and the auto spin unlock.

	  - "Ask before skipping Legendary+ DNA" (the skip protection), ON by default
	  - the rarities that stop auto spin
	  - auto spin unlocks for members of the game's group (Config.Spin.GROUP_ID, 0 = soon)

	Changes show at once and are saved by the server (the next snapshot confirms them).
]]

local GroupService = game:GetService("GroupService")
local Players = game:GetService("Players")

local Shared = game:GetService("ReplicatedStorage").Shared
local Rarities = require(Shared.Config.Rarities)
local Remotes = require(Shared.Remotes)
local Spin = require(Shared.Config.Spin)

local Components = require(script.Parent.Parent.Components)
local Notifications = require(script.Parent.Parent.Notifications)
local Theme = require(script.Parent.Parent.Theme)
local SpinOverlay = require(script.Parent.SpinOverlay)
local SpinSession = require(script.Parent.SpinSession)

local CHIP_SIZE = Vector2.new(104, 40)
local DARK = Theme.TEXT_DARK
local UNMARKED_CHIP_TRANSPARENCY = 0.3

local SpinSettings = {}

local overlay: Frame
local confirmToggle: TextButton
local stopChips: { [string]: TextButton } = {}
local groupLabel: TextLabel
local joinButton: TextButton
local isInGroup = false

local function getProtectedRarityName(): string
	return Rarities.List[Spin.CONFIRM_SKIP_MIN_RARITY_ORDER].displayName
end

-- Auto spin -----------------------------------------------------------------------------------

function SpinSettings.isAutoSpinUnlocked(): boolean
	return isInGroup
end

local function describeGroupStatus(): string
	if isInGroup then
		return "✔ Auto Spin unlocked - thanks for joining our group!"
	elseif Spin.GROUP_ID == 0 then
		return "Auto Spin unlocks for our group members (coming soon!)"
	end
	return "Join our group to unlock Auto Spin for free!"
end

function SpinSettings.checkGroupMembership()
	if Spin.GROUP_ID == 0 then
		isInGroup = false
		return
	end
	local isOk, isMember = pcall(Players.LocalPlayer.IsInGroupAsync, Players.LocalPlayer, Spin.GROUP_ID)
	isInGroup = isOk and isMember == true
	SpinSettings.refresh()
end

local function promptJoinGroup()
	if Spin.GROUP_ID == 0 then
		Notifications.toast("Our group is coming soon!", "info")
		return
	end
	local isOk, status = pcall(GroupService.PromptJoinAsync, GroupService, Spin.GROUP_ID)
	if not isOk then
		Notifications.toast("Could not open the group prompt.", "error")
		return
	end
	if status == Enum.GroupMembershipStatus.Joined or status == Enum.GroupMembershipStatus.AlreadyMember then
		isInGroup = true
		Notifications.toast("🤖 Auto Spin unlocked! Thanks for joining!", "success")
	elseif status == Enum.GroupMembershipStatus.JoinRequestPending then
		Notifications.toast("Join request sent! Auto Spin unlocks once you're in.", "info")
	end
	SpinSettings.refresh()
end

-- Settings ------------------------------------------------------------------------------------

-- Changes one setting ("confirmRareSkip", or "autoSpinStopAt" for `rarityId`).
function SpinSettings.update(settingName: string, value: boolean, rarityId: string?)
	-- Optimistic: the snapshot that follows confirms it.
	local settings = SpinSession.getSettings()
	if settingName == "confirmRareSkip" then
		settings.confirmRareSkip = value
	elseif rarityId then
		settings.autoSpinStopAt[rarityId] = value
	end
	SpinSettings.refresh()
	task.spawn(function()
		Remotes.getFunction("UpdateSpinSettings"):InvokeServer(settingName, value, rarityId)
	end)
end

-- Shows the current settings and group status on the overlay.
function SpinSettings.refresh()
	if not overlay then
		return
	end
	local settings = SpinSession.getSettings()
	Components.setButtonText(confirmToggle, if settings.confirmRareSkip then "ON" else "OFF")
	Components.setButtonColor(confirmToggle, if settings.confirmRareSkip then Theme.GREEN else Theme.GREY)
	for rarityId, chip in stopChips do
		local isMarked = settings.autoSpinStopAt[rarityId] == true
		Components.setButtonColor(chip, if isMarked then Rarities.ById[rarityId].color else Theme.GREY)
		chip.BackgroundTransparency = if isMarked then 0 else UNMARKED_CHIP_TRANSPARENCY
	end
	groupLabel.Text = describeGroupStatus()
	joinButton.Visible = not isInGroup and Spin.GROUP_ID ~= 0
end

-- Overlay -------------------------------------------------------------------------------------

local function addLabel(text: string, size: UDim2, position: UDim2, isLeftAligned: boolean?): TextLabel
	return Components.label({
		Text = text,
		Size = size,
		Position = position,
		TextXAlignment = if isLeftAligned then Enum.TextXAlignment.Left else nil,
		TextColor3 = DARK,
		Parent = overlay,
	})
end

local function addSkipProtectionRow()
	addLabel(`Ask before skipping {getProtectedRarityName()}+ DNA`, UDim2.new(1, -170, 0, 30), UDim2.fromOffset(16, 66), true)
	confirmToggle = Components.button({
		text = "ON",
		color = Theme.GREEN,
		size = UDim2.fromOffset(120, 44),
		position = UDim2.new(1, -16, 0, 59),
		anchorPoint = Vector2.new(1, 0),
		parent = overlay,
		onClick = function()
			SpinSettings.update("confirmRareSkip", not SpinSession.getSettings().confirmRareSkip)
		end,
	})
end

-- Two rows of five chips so every rarity name stays readable.
local function addAutoSpinStopChips()
	addLabel("🤖 AUTO SPIN stops on:", UDim2.new(1, -32, 0, 30), UDim2.fromOffset(16, 124), true)
	local chipsGrid = Components.create("Frame", {
		Size = UDim2.new(1, -20, 0, 86),
		Position = UDim2.fromOffset(10, 160),
		BackgroundTransparency = 1,
		Parent = overlay,
	}, {
		Components.create("UIGridLayout", {
			CellSize = UDim2.fromOffset(CHIP_SIZE.X, CHIP_SIZE.Y),
			CellPadding = UDim2.fromOffset(6, 6),
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
	})
	for _, rarity in Rarities.List do
		stopChips[rarity.id] = Components.button({
			text = rarity.displayName,
			color = rarity.color,
			size = UDim2.fromOffset(CHIP_SIZE.X, CHIP_SIZE.Y),
			layoutOrder = rarity.order,
			parent = chipsGrid,
			onClick = function()
				SpinSettings.update("autoSpinStopAt", not SpinSession.getSettings().autoSpinStopAt[rarity.id], rarity.id)
			end,
		})
	end
	addLabel(`{getProtectedRarityName()}+ always stops auto spin while "Ask before skipping" is ON.`, UDim2.new(1, -32, 0, 22), UDim2.fromOffset(16, 254))
end

local function addGroupRow()
	groupLabel = addLabel("", UDim2.new(1, -32, 0, 30), UDim2.fromOffset(16, 290))
	joinButton = Components.button({
		text = "👥 JOIN GROUP",
		color = Theme.PURPLE,
		size = UDim2.fromOffset(240, 54),
		position = UDim2.new(0.5, 0, 0, 326),
		anchorPoint = Vector2.new(0.5, 0),
		parent = overlay,
		onClick = function()
			task.spawn(promptJoinGroup)
		end,
	})
end

function SpinSettings.build(content: Frame)
	overlay = SpinOverlay.create(content, "SpinSettings", UDim2.new(1, 0, 1, 0))
	Components.label({ Text = "⚙️ SPIN SETTINGS", Size = UDim2.new(1, -20, 0, 40), Position = UDim2.fromOffset(10, 8), TextColor3 = DARK, Parent = overlay })
	addSkipProtectionRow()
	addAutoSpinStopChips()
	addGroupRow()
	Components.button({
		text = "DONE",
		color = Theme.GREEN,
		size = UDim2.fromOffset(200, 60),
		position = UDim2.new(0.5, 0, 1, -10),
		anchorPoint = Vector2.new(0.5, 1),
		parent = overlay,
		onClick = SpinSettings.close,
	})
	SpinSettings.refresh()
end

function SpinSettings.isOpen(): boolean
	return overlay.Visible
end

-- Gear button: shows or hides the overlay.
function SpinSettings.toggle()
	SpinSettings.refresh()
	overlay.Visible = not overlay.Visible
end

function SpinSettings.open()
	SpinSettings.refresh()
	overlay.Visible = true
	Components.popIn(overlay)
end

function SpinSettings.close()
	overlay.Visible = false
end

return SpinSettings
