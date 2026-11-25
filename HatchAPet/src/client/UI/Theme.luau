--[[
	Visual language of the UI: chunky, saturated, thick navy outlines.
	Icons are emoji until ForgeGUI image assets are published; set `image`
	to an rbxassetid:// to switch an icon to an image everywhere.
]]

local Theme = {
	FONT = Enum.Font.FredokaOne,
	OUTLINE = Color3.fromRGB(27, 27, 58),
	WHITE = Color3.fromRGB(255, 255, 255),
	PANEL = Color3.fromRGB(255, 250, 240),
	PANEL_INNER = Color3.fromRGB(240, 235, 255),
	TEXT_DARK = Color3.fromRGB(27, 27, 58),
	MONEY = Color3.fromRGB(120, 255, 90),
	CRYSTAL = Color3.fromRGB(90, 220, 255),

	GREEN = Color3.fromRGB(82, 224, 46),
	CYAN = Color3.fromRGB(30, 200, 255),
	PINK = Color3.fromRGB(255, 63, 164),
	YELLOW = Color3.fromRGB(255, 210, 30),
	ORANGE = Color3.fromRGB(255, 138, 30),
	PURPLE = Color3.fromRGB(155, 77, 255),
	RED = Color3.fromRGB(255, 59, 59),
	GREY = Color3.fromRGB(150, 155, 170),
	FUSION = Color3.fromRGB(230, 60, 220),

	CORNER_RADIUS = 14,
	STROKE_THICKNESS = 3,

	-- Reference resolution the offsets are designed for; UIScale adapts other screens.
	REFERENCE_SIZE = Vector2.new(1280, 720),

	ICONS = {
		Shop = { emoji = "🛒", image = nil },
		Index = { emoji = "📖", image = nil },
		Pets = { emoji = "🐾", image = nil },
		Rewards = { emoji = "📅", image = nil },
		Quests = { emoji = "📜", image = nil },
		Codes = { emoji = "🎟️", image = nil },
		Gift = { emoji = "🎁", image = nil },
		Money = { emoji = "💵", image = nil },
		Crystal = { emoji = "💎", image = nil },
		Dna = { emoji = "🧬", image = nil },
		Luck = { emoji = "🍀", image = nil },
		Crate = { emoji = "📦", image = nil },
		Fusion = { emoji = "🧪", image = nil },
		Trade = { emoji = "🤝", image = nil },
		Booth = { emoji = "🏪", image = nil },
		Home = { emoji = "🏠", image = nil },
		Close = { emoji = "✖", image = nil },
	},

	RAINBOW_SEQUENCE = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 70, 70)),
		ColorSequenceKeypoint.new(0.2, Color3.fromRGB(255, 170, 40)),
		ColorSequenceKeypoint.new(0.4, Color3.fromRGB(255, 240, 60)),
		ColorSequenceKeypoint.new(0.6, Color3.fromRGB(80, 230, 90)),
		ColorSequenceKeypoint.new(0.8, Color3.fromRGB(60, 170, 255)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(190, 90, 255)),
	}),
}

function Theme.lighten(color: Color3, amount: number): Color3
	return color:Lerp(Color3.new(1, 1, 1), amount)
end

function Theme.darken(color: Color3, amount: number): Color3
	return color:Lerp(Color3.new(0, 0, 0), amount)
end

return table.freeze(Theme)
