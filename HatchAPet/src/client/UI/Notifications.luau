--[[
	Toasts, server-wide announcements (rare hatches, events), the welcome-back
	offline earnings popup and the "+$X" collect burst.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextChatService = game:GetService("TextChatService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Modifiers = require(Shared.Config.Modifiers)
local NumberFormat = require(Shared.Util.NumberFormat)
local PetInfo = require(Shared.PetInfo)
local PetMath = require(Shared.PetMath)
local Pets = require(Shared.Config.Pets)
local Remotes = require(Shared.Remotes)

local Components = require(script.Parent.Components)
local AdminController = require(script.Parent.Parent.Controllers.AdminController)
local SoundController = require(script.Parent.Parent.Controllers.SoundController)
local Theme = require(script.Parent.Theme)

local KIND_SOUNDS = {
	success = "Success",
	error = "Error",
	rare = "Success",
}

local TOAST_SECONDS = 2.6
local MAX_TOASTS = 4
local BANNER_SECONDS = 5
local ADMIN_BANNER_COLOR = Color3.fromRGB(255, 138, 30)

local KIND_COLORS = {
	success = Theme.GREEN,
	error = Theme.RED,
	info = Theme.CYAN,
	rare = Theme.PURPLE,
}

local Notifications = {}

local screenGui: ScreenGui
local toastList: Frame
local toastCount = 0
local bannerQueue: { () -> () } = {}
local isBannerShowing = false

local function fadeOutAndDestroy(frame: GuiObject, delaySeconds: number)
	task.delay(delaySeconds, function()
		if not frame.Parent then
			return
		end
		local tween = TweenService:Create(frame, TweenInfo.new(0.3), { BackgroundTransparency = 1 })
		for _, descendant in frame:GetDescendants() do
			if descendant:IsA("TextLabel") then
				TweenService:Create(descendant, TweenInfo.new(0.3), { TextTransparency = 1 }):Play()
			elseif descendant:IsA("UIStroke") then
				TweenService:Create(descendant, TweenInfo.new(0.3), { Transparency = 1 }):Play()
			end
		end
		tween:Play()
		tween.Completed:Wait()
		frame:Destroy()
	end)
end

-- `isSilent` lets callers that already played a more specific sound skip the toast sound.
function Notifications.toast(message: string, kind: string?, isSilent: boolean?)
	if not toastList then
		return
	end
	local soundName = KIND_SOUNDS[kind or "info"]
	if soundName and not isSilent then
		SoundController.play(soundName)
	end
	local toasts = {}
	for _, child in toastList:GetChildren() do
		if child:IsA("Frame") then
			table.insert(toasts, child)
		end
	end
	if #toasts >= MAX_TOASTS then
		toasts[1]:Destroy()
	end

	local color = KIND_COLORS[kind or "info"] or Theme.CYAN
	toastCount += 1
	local toast = Components.create("Frame", {
		Size = UDim2.fromOffset(520, 46),
		BackgroundColor3 = color,
		LayoutOrder = toastCount,
		Parent = toastList,
	}, { Components.corner(14), Components.stroke(3), Components.verticalGradient(Theme.lighten(color, 0.3), color) })
	Components.label({ Text = message, Size = UDim2.new(1, -20, 0.72, 0), Position = UDim2.fromScale(0.5, 0.5), AnchorPoint = Vector2.new(0.5, 0.5), Parent = toast })
	Components.popIn(toast)
	fadeOutAndDestroy(toast, TOAST_SECONDS)
end

local function showNextBanner()
	if isBannerShowing then
		return
	end
	local nextBanner = table.remove(bannerQueue, 1)
	if nextBanner then
		isBannerShowing = true
		nextBanner()
	end
end

-- `rarity` paints the banner in its colour or gradient; plain banners pass a colour.
local function showBanner(title: string, subtitle: string, color: Color3, rarity: any?)
	table.insert(bannerQueue, function()
		local banner = Components.create("Frame", {
			Size = UDim2.fromOffset(720, 96),
			Position = UDim2.new(0.5, 0, 0, 90),
			AnchorPoint = Vector2.new(0.5, 0),
			BackgroundColor3 = color,
			Parent = screenGui,
		}, { Components.corner(20), Components.stroke(4) })
		if rarity then
			Components.applyRarityFill(banner, rarity)
		end
		Components.adaptiveScale(banner)
		Components.label({ Text = title, Size = UDim2.new(1, -24, 0, 52), Position = UDim2.fromOffset(12, 6), Parent = banner })
		Components.label({ Text = subtitle, Size = UDim2.new(1, -24, 0, 30), Position = UDim2.fromOffset(12, 58), Parent = banner })
		Components.popIn(banner)
		fadeOutAndDestroy(banner, BANNER_SECONDS)
		task.delay(BANNER_SECONDS + 0.4, function()
			isBannerShowing = false
			showNextBanner()
		end)
	end)
	showNextBanner()
end

local function postSystemChat(message: string)
	local channels = TextChatService:FindFirstChild("TextChannels")
	local general = channels and channels:FindFirstChild("RBXGeneral")
	if general then
		(general :: TextChannel):DisplaySystemMessage(message)
	end
end

local function describeModifiers(modifiers): string
	local names = {}
	for _, modifier in Modifiers.List do
		if modifiers[modifier.id] then
			table.insert(names, modifier.displayName)
		end
	end
	return table.concat(names, " ")
end

local function onAnnouncement(payload)
	if payload.kind == "purchase" then
		-- Real purchases by other players (the buyer already got a thank-you toast).
		if payload.userId ~= Players.LocalPlayer.UserId then
			Notifications.toast(`✨ {payload.playerName} just got {payload.icon} {payload.itemName}!`, "rare", true)
		end
		return
	end
	if payload.kind == "trait" then
		-- Rare pet ability moments (Golden Fossil...) shared with the whole server.
		local message = tostring(payload.message)
		Notifications.toast(message, "rare", true)
		local escaped = string.gsub(string.gsub(message, "<", "&lt;"), ">", "&gt;")
		postSystemChat(`[ZOO] {escaped}`)
		return
	end
	if payload.kind == "event" then
		showBanner(`🔥 {payload.title} 🔥`, payload.message, payload.color)
		return
	end
	if payload.kind == "admin" then
		local message = tostring(payload.message)
		showBanner(tostring(payload.title), message, ADMIN_BANNER_COLOR)
		local escaped = string.gsub(string.gsub(message, "<", "&lt;"), ">", "&gt;")
		postSystemChat(`<font color="#FF8A1E">[ANNOUNCEMENT]</font> {escaped}`)
		return
	end
	if payload.kind == "fusion" then
		local tier = tonumber(payload.tier) or 1
		local rarity = PetInfo.getFusionRarity(tier)
		local modifierText = describeModifiers(payload.modifiers or {})
		local petText = `{if modifierText ~= "" then modifierText .. " " else ""}{tostring(payload.name)}`
		showBanner(`{payload.playerName} fused a {rarity.displayName}!`, petText, rarity.color)
		postSystemChat(`[FUSION] {payload.playerName} created {petText} ({rarity.displayName})!`)
		return
	end
	local species = Pets.ById[payload.petId]
	if not species then
		return
	end
	local rarity = PetMath.getRarityOf(payload.petId)
	local modifierText = describeModifiers(payload.modifiers)
	local petText = `{if modifierText ~= "" then modifierText .. " " else ""}{species.displayName}`
	showBanner(`{payload.playerName} hatched a {rarity.displayName}!`, petText, rarity.color, rarity)
	postSystemChat(`[HATCH] {payload.playerName} hatched {petText} ({rarity.displayName})!`)
end

local function showOfflineEarnings(amount: number, secondsAway: number)
	local popup = Components.create("Frame", {
		Size = UDim2.fromOffset(460, 230),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.PANEL,
		ZIndex = 20,
		Parent = screenGui,
	}, { Components.corner(22), Components.stroke(4) })
	Components.adaptiveScale(popup)
	Components.label({ Text = "WELCOME BACK!", Size = UDim2.new(1, -20, 0, 48), Position = UDim2.fromOffset(10, 14), TextColor3 = Theme.YELLOW, ZIndex = 21, Parent = popup })
	Components.label({ Text = `Your pets earned while you were away ({NumberFormat.duration(secondsAway)}):`, Size = UDim2.new(1, -30, 0, 26), Position = UDim2.fromOffset(15, 66), TextColor3 = Theme.TEXT_DARK, ZIndex = 21, Parent = popup })
	Components.label({ Text = NumberFormat.money(amount), Size = UDim2.new(1, -20, 0, 54), Position = UDim2.fromOffset(10, 96), TextColor3 = Theme.MONEY, ZIndex = 21, Parent = popup })
	local button = Components.button({
		text = "COLLECT AT YOUR PEN!",
		color = Theme.GREEN,
		size = UDim2.fromOffset(300, 54),
		position = UDim2.new(0.5, 0, 1, -14),
		anchorPoint = Vector2.new(0.5, 1),
		parent = popup,
		onClick = function()
			popup:Destroy()
		end,
	})
	button.ZIndex = 21
	Components.popIn(popup)
end

-- Admin warning: stays until the player presses OK.
local function showWarning(message: string, fromName: string)
	local popup = Components.create("Frame", {
		Name = "AdminWarning",
		Size = UDim2.fromOffset(520, 260),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.PANEL,
		ZIndex = 40,
		Parent = screenGui,
	}, { Components.corner(22), Components.stroke(5, Theme.RED) })
	Components.adaptiveScale(popup)
	Components.label({ Text = "⚠️ WARNING", Size = UDim2.new(1, -20, 0, 50), Position = UDim2.fromOffset(10, 12), TextColor3 = Theme.RED, ZIndex = 41, Parent = popup })
	Components.label({
		Text = message,
		Size = UDim2.new(1, -40, 0, 100),
		Position = UDim2.fromOffset(20, 66),
		TextColor3 = Theme.TEXT_DARK,
		TextWrapped = true,
		ZIndex = 41,
		Parent = popup,
	})
	Components.label({ Text = `From: {fromName}`, Size = UDim2.new(1, -40, 0, 22), Position = UDim2.fromOffset(20, 168), TextColor3 = Theme.TEXT_DARK, ZIndex = 41, Parent = popup })
	local button = Components.button({
		text = "I UNDERSTAND",
		color = Theme.RED,
		size = UDim2.fromOffset(240, 50),
		position = UDim2.new(0.5, 0, 1, -14),
		anchorPoint = Vector2.new(0.5, 1),
		parent = popup,
		onClick = function()
			popup:Destroy()
		end,
	})
	button.ZIndex = 41
	SoundController.play("Error")
	Components.popIn(popup)
end

local function showMoneyBurst(amount: number)
	local label = Components.label({
		Text = `+{NumberFormat.money(amount)}`,
		Size = UDim2.fromOffset(300, 60),
		Position = UDim2.new(0, 80, 1, -150),
		TextColor3 = Theme.MONEY,
		Parent = screenGui,
	})
	Components.popIn(label)
	TweenService:Create(label, TweenInfo.new(1.2, Enum.EasingStyle.Quad), { Position = UDim2.new(0, 80, 1, -230), TextTransparency = 1 }):Play()
	task.delay(1.3, function()
		label:Destroy()
	end)
end

-- Gold [VIP] tag in front of the name of players who own the VIP game pass.
local function addVipChatTag(message: TextChatMessage): TextChatMessageProperties?
	local source = message.TextSource
	local sender = source and Players:GetPlayerByUserId(source.UserId)
	if not sender or sender:GetAttribute("IsVIP") ~= true then
		return nil
	end
	local properties = Instance.new("TextChatMessageProperties")
	properties.PrefixText = `<font color="#FFD21E">[VIP]</font> {message.PrefixText}`
	return properties
end

function Notifications.start()
	TextChatService.OnIncomingMessage = addVipChatTag
	screenGui = Components.screenGui("Notifications", 30)
	toastList = Components.create("Frame", {
		Name = "Toasts",
		Size = UDim2.fromOffset(520, 220),
		-- Scale-based so toasts sit in the same band on phones and PC.
		Position = UDim2.fromScale(0.5, 0.3),
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 1,
		Parent = screenGui,
	}, {
		Components.create("UIListLayout", { Padding = UDim.new(0, 6), HorizontalAlignment = Enum.HorizontalAlignment.Center, SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	Components.adaptiveScale(toastList)

	Remotes.getEvent("Notify").OnClientEvent:Connect(Notifications.toast)
	Remotes.getEvent("Announcement").OnClientEvent:Connect(onAnnouncement)
	Remotes.getEvent("OfflineEarnings").OnClientEvent:Connect(showOfflineEarnings)
	Remotes.getEvent("MoneyCollected").OnClientEvent:Connect(showMoneyBurst)
	AdminController.warned:connect(showWarning)
end

return Notifications
