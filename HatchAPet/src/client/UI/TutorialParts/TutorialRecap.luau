--[[
	TutorialRecap: the "YOU GOT IT! 🎉" card shown when the tutorial ends - the game loop
	(SPIN ➜ INCUBATE ➜ HATCH ➜ COLLECT ➜ UPGRADE), the reward and a LET'S GO! button.
	It hides itself after a few seconds and never blocks play.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Economy = require(Shared.Config.Economy)
local NumberFormat = require(Shared.Util.NumberFormat)

local Components = require(script.Parent.Parent.Components)
local SoundController = require(script.Parent.Parent.Parent.Controllers.SoundController)
local Theme = require(script.Parent.Parent.Theme)
local WorldGuide = require(script.Parent.WorldGuide)

local RECAP_SECONDS = 10
local BUBBLE_SIZE = 104

local LOOP_STEPS = {
	{ icon = "🧬", text = "SPIN", color = Theme.PINK },
	{ icon = "🥚", text = "INCUBATE", color = Theme.CYAN },
	{ icon = "🐣", text = "HATCH", color = Theme.ORANGE },
	{ icon = "💰", text = "COLLECT", color = Theme.GREEN },
	{ icon = "⬆️", text = "UPGRADE", color = Theme.PURPLE },
}

local TutorialRecap = {}

local recap: Frame

local function hide()
	recap.Visible = false
end

-- One bubble per step of the loop, with arrows between them.
local function buildLoopRow()
	local loopRow = Components.create("Frame", {
		Size = UDim2.new(1, -30, 0, 110),
		Position = UDim2.fromOffset(15, 110),
		BackgroundTransparency = 1,
		Parent = recap,
	}, {
		Components.create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, HorizontalAlignment = Enum.HorizontalAlignment.Center, VerticalAlignment = Enum.VerticalAlignment.Center, Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }),
	})
	for index, loopStep in LOOP_STEPS do
		local bubble = Components.create("Frame", {
			Size = UDim2.fromOffset(BUBBLE_SIZE, BUBBLE_SIZE),
			BackgroundColor3 = loopStep.color,
			LayoutOrder = index * 2,
			Parent = loopRow,
		}, { Components.corner(20), Components.stroke(3), Components.verticalGradient(Theme.lighten(loopStep.color, 0.3), loopStep.color) })
		Components.create("TextLabel", { Text = loopStep.icon, BackgroundTransparency = 1, TextScaled = true, Size = UDim2.new(1, 0, 0, 58), Position = UDim2.fromOffset(0, 8), Parent = bubble })
		Components.label({ Text = loopStep.text, Size = UDim2.new(1, -8, 0, 26), Position = UDim2.fromOffset(4, 70), Parent = bubble })
		if index < #LOOP_STEPS then
			Components.label({ Text = "➜", Size = UDim2.fromOffset(26, 40), LayoutOrder = index * 2 + 1, TextColor3 = Theme.TEXT_DARK, Parent = loopRow })
		end
	end
end

function TutorialRecap.build(screenGui: ScreenGui)
	recap = Components.create("Frame", {
		Name = "Recap",
		Size = UDim2.fromOffset(720, 360),
		Position = UDim2.fromScale(0.5, 0.5),
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = Theme.PANEL,
		Visible = false,
		Parent = screenGui,
	}, { Components.corner(24), Components.stroke(5, WorldGuide.COLOR) })
	Components.adaptiveScale(recap)

	Components.label({ Text = "YOU GOT IT! 🎉", Size = UDim2.new(1, -40, 0, 56), Position = UDim2.fromOffset(20, 14), TextColor3 = Theme.YELLOW, Parent = recap })
	Components.label({ Text = "This is the game loop - repeat it to grow your zoo:", Size = UDim2.new(1, -40, 0, 28), Position = UDim2.fromOffset(20, 72), TextColor3 = Theme.TEXT_DARK, Parent = recap })
	buildLoopRow()
	Components.label({
		Text = `<font color="#3CB31E">+{NumberFormat.money(Economy.TUTORIAL_REWARD_MONEY)} bonus!</font> Unlock more incubators and expand your pen to earn faster!`,
		Size = UDim2.new(1, -40, 0, 26),
		Position = UDim2.fromOffset(20, 228),
		TextColor3 = Theme.TEXT_DARK,
		Parent = recap,
	})
	Components.button({
		text = "LET'S GO!",
		color = Theme.GREEN,
		size = UDim2.fromOffset(320, 64),
		position = UDim2.new(0.5, 0, 1, -16),
		anchorPoint = Vector2.new(0.5, 1),
		parent = recap,
		onClick = hide,
	})
end

function TutorialRecap.show()
	recap.Visible = true
	SoundController.play("TutorialStep")
	Components.popIn(recap)
	task.delay(RECAP_SECONDS, hide)
end

return table.freeze(TutorialRecap)
