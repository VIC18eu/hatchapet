--[[
	Every admin action, described once:
	  - the server (AdminActions) runs it after checking role + arguments,
	  - the panel (AdminPanel) builds its buttons and forms from it,
	  - chat commands (AdminCommands) map their aliases to it.

	scope:
	  "player"  - acts on one online player (chat: first word is the target)
	  "server"  - acts on this server or every server
	  "offline" - acts on any account by username / UserId (online or not)

	Adding an action = one entry here + one handler in Server.Admin.AdminActions.
]]

local Shared = script.Parent.Parent
local Economy = require(Shared.Config.Economy)
local AdminParse = require(script.Parent.AdminParse)

type Param = AdminParse.Param

export type Scope = "player" | "server" | "offline"

export type Action = {
	id: string,
	label: string,
	description: string,
	scope: Scope,
	category: string,
	minRole: string,
	params: { Param },
	aliases: { string },
	-- Panel asks "Are you sure?" with this text before running.
	confirm: string?,
	-- Panel button colour hint.
	tone: ("danger" | "good" | "neutral")?,
}

local MONEY_LIMIT = 1e300

local function reasonParam(label: string?): Param
	return { key = "reason", label = label or "Reason", type = "text", maxLength = 200, isRest = true, default = "No reason given" }
end

local ACTION_LIST: { Action } = {
	-- PLAYER: Moderation ------------------------------------------------------
	{
		id = "kick",
		label = "Kick",
		description = "Removes the player from this server.",
		scope = "player",
		category = "Moderation",
		minRole = "Moderator",
		params = { reasonParam() },
		aliases = { "kick" },
		tone = "danger",
	},
	{
		id = "warn",
		label = "Warn",
		description = "Shows the player a warning popup they must dismiss.",
		scope = "player",
		category = "Moderation",
		minRole = "Moderator",
		params = { { key = "message", label = "Message", type = "text", maxLength = 200, isRest = true } },
		aliases = { "warn" },
	},
	{
		id = "mute",
		label = "Mute",
		description = "Stops the player from chatting.",
		scope = "player",
		category = "Moderation",
		minRole = "Moderator",
		params = { { key = "duration", label = "Duration", type = "duration", default = 600 } },
		aliases = { "mute" },
	},
	{
		id = "unmute",
		label = "Unmute",
		description = "Lets the player chat again.",
		scope = "player",
		category = "Moderation",
		minRole = "Moderator",
		params = {},
		aliases = { "unmute" },
		tone = "good",
	},
	{
		id = "ban",
		label = "Ban",
		description = "Bans the account from every server. Moderators can ban for up to 1 day.",
		scope = "player",
		category = "Moderation",
		minRole = "Moderator",
		params = { { key = "duration", label = "Duration", type = "duration", default = 86400 }, reasonParam() },
		aliases = { "ban" },
		confirm = "Ban this player?",
		tone = "danger",
	},

	-- PLAYER: Character -------------------------------------------------------
	{
		id = "teleportTo",
		label = "Go to",
		description = "Teleports you to the player.",
		scope = "player",
		category = "Character",
		minRole = "Moderator",
		params = {},
		aliases = { "to", "goto", "tp" },
	},
	{
		id = "bring",
		label = "Bring",
		description = "Teleports the player to you.",
		scope = "player",
		category = "Character",
		minRole = "Moderator",
		params = {},
		aliases = { "bring" },
	},
	{
		id = "sendHome",
		label = "Send to plot",
		description = "Teleports the player back to their own plot.",
		scope = "player",
		category = "Character",
		minRole = "Moderator",
		params = {},
		aliases = { "home", "plot" },
	},
	{
		id = "freeze",
		label = "Freeze",
		description = "Freezes (or unfreezes) the player in place.",
		scope = "player",
		category = "Character",
		minRole = "Moderator",
		params = { { key = "enabled", label = "Frozen", type = "boolean", default = true } },
		aliases = { "freeze" },
	},
	{
		id = "respawn",
		label = "Respawn",
		description = "Respawns the player's character.",
		scope = "player",
		category = "Character",
		minRole = "Moderator",
		params = {},
		aliases = { "respawn", "re" },
	},
	{
		id = "heal",
		label = "Heal",
		description = "Restores full health.",
		scope = "player",
		category = "Character",
		minRole = "Moderator",
		params = {},
		aliases = { "heal" },
		tone = "good",
	},
	{
		id = "kill",
		label = "Kill",
		description = "Sets health to zero.",
		scope = "player",
		category = "Character",
		minRole = "Admin",
		params = {},
		aliases = { "kill" },
		tone = "danger",
	},
	{
		id = "god",
		label = "God mode",
		description = "Makes the player unable to die.",
		scope = "player",
		category = "Character",
		minRole = "Admin",
		params = { { key = "enabled", label = "God mode", type = "boolean", default = true } },
		aliases = { "god" },
	},
	{
		id = "speed",
		label = "Walk speed",
		description = "Sets walk speed (game default is 32).",
		scope = "player",
		category = "Character",
		minRole = "Admin",
		params = { { key = "value", label = "Speed", type = "number", min = 0, max = 500, default = 32 } },
		aliases = { "speed", "ws" },
	},
	{
		id = "jump",
		label = "Jump power",
		description = "Sets jump power (Roblox default is 50).",
		scope = "player",
		category = "Character",
		minRole = "Admin",
		params = { { key = "value", label = "Jump power", type = "number", min = 0, max = 500, default = 50 } },
		aliases = { "jump", "jp" },
	},
	{
		id = "fly",
		label = "Fly",
		description = "WASD to move, Space / Shift to go up and down.",
		scope = "player",
		category = "Character",
		minRole = "Admin",
		params = { { key = "enabled", label = "Flying", type = "boolean", default = true } },
		aliases = { "fly" },
	},
	{
		id = "noclip",
		label = "Noclip",
		description = "Walk through walls.",
		scope = "player",
		category = "Character",
		minRole = "Admin",
		params = { { key = "enabled", label = "Noclip", type = "boolean", default = true } },
		aliases = { "noclip" },
	},
	{
		id = "invisible",
		label = "Invisible",
		description = "Hides the character from everyone.",
		scope = "player",
		category = "Character",
		minRole = "Admin",
		params = { { key = "enabled", label = "Invisible", type = "boolean", default = true } },
		aliases = { "invisible", "invis" },
	},

	-- PLAYER: Economy ---------------------------------------------------------
	{
		id = "giveMoney",
		label = "Give money",
		description = "Adds money (counts towards total earned).",
		scope = "player",
		category = "Economy",
		minRole = "Admin",
		params = { { key = "amount", label = "Amount", type = "amount", min = 1, max = MONEY_LIMIT, default = 1e6 } },
		aliases = { "money", "givemoney", "cash" },
		tone = "good",
	},
	{
		id = "setMoney",
		label = "Set money",
		description = "Sets the wallet to an exact amount.",
		scope = "player",
		category = "Economy",
		minRole = "Admin",
		params = { { key = "amount", label = "Amount", type = "amount", min = 0, max = MONEY_LIMIT } },
		aliases = { "setmoney" },
	},
	{
		id = "giveCrystals",
		label = "Give crystals",
		description = "Adds crystals (premium currency).",
		scope = "player",
		category = "Economy",
		minRole = "Admin",
		params = { { key = "amount", label = "Crystals", type = "number", min = 1, max = 1e9, default = 500 } },
		aliases = { "crystals", "givecrystals", "gems" },
		tone = "good",
	},
	{
		id = "setCrystals",
		label = "Set crystals",
		description = "Sets the crystal balance to an exact amount.",
		scope = "player",
		category = "Economy",
		minRole = "Admin",
		params = { { key = "amount", label = "Crystals", type = "number", min = 0, max = 1e9 } },
		aliases = { "setcrystals", "setgems" },
	},
	{
		id = "collectPen",
		label = "Collect pen",
		description = "Moves the pen's pending money into the wallet.",
		scope = "player",
		category = "Economy",
		minRole = "Admin",
		params = {},
		aliases = { "collect" },
	},

	-- PLAYER: Pets & DNA ------------------------------------------------------
	{
		id = "giveDna",
		label = "Give DNA",
		description = "Gives the DNA of a chosen pet.",
		scope = "player",
		category = "Pets & DNA",
		minRole = "Admin",
		params = { { key = "petId", label = "Pet", type = "pet" } },
		aliases = { "dna", "givedna" },
		tone = "good",
	},
	{
		id = "giveRandomDna",
		label = "Random DNA",
		description = "Rolls a DNA of at least the chosen rarity (uses the player's luck).",
		scope = "player",
		category = "Pets & DNA",
		minRole = "Admin",
		params = { { key = "rarityId", label = "Minimum rarity", type = "rarity", default = "Rare" } },
		aliases = { "rdna", "randomdna" },
		tone = "good",
	},
	{
		id = "givePet",
		label = "Give pet",
		description = "Creates a hatched pet with a chosen size and modifiers.",
		scope = "player",
		category = "Pets & DNA",
		minRole = "Admin",
		params = {
			{ key = "petId", label = "Pet", type = "pet" },
			{ key = "weight", label = "Size (0.5 - 3, HUGE >= 2.5)", type = "number", min = 0.5, max = 3, default = 1 },
			{ key = "modifiers", label = "Modifiers", type = "modifiers", default = {} },
		},
		aliases = { "pet", "givepet" },
		tone = "good",
	},
	{
		id = "clearDna",
		label = "Clear DNA",
		description = "Deletes every DNA the player holds or stores.",
		scope = "player",
		category = "Pets & DNA",
		minRole = "Admin",
		params = {},
		aliases = { "cleardna" },
		confirm = "Delete all of this player's DNA?",
		tone = "danger",
	},
	{
		id = "deleteAllPets",
		label = "Delete all pets",
		description = "Removes every pet the player owns.",
		scope = "player",
		category = "Pets & DNA",
		minRole = "Owner",
		params = {},
		aliases = { "deletepets" },
		confirm = "Delete ALL of this player's pets? This cannot be undone.",
		tone = "danger",
	},

	-- PLAYER: Progress --------------------------------------------------------
	{
		id = "setLuck",
		label = "Set luck level",
		description = `Luck upgrade level (0 - {Economy.LUCK_MAX_LEVEL}).`,
		scope = "player",
		category = "Progress",
		minRole = "Admin",
		params = { { key = "level", label = "Level", type = "number", min = 0, max = Economy.LUCK_MAX_LEVEL, isInteger = true } },
		aliases = { "luck" },
	},
	{
		id = "setPenCapacity",
		label = "Set pen size",
		description = `Pen slots ({Economy.PEN_START_CAPACITY} - {Economy.PEN_MAX_CAPACITY}).`,
		scope = "player",
		category = "Progress",
		minRole = "Admin",
		params = {
			{ key = "capacity", label = "Slots", type = "number", min = Economy.PEN_START_CAPACITY, max = Economy.PEN_MAX_CAPACITY, isInteger = true },
		},
		aliases = { "pen" },
	},
	{
		id = "unlockIncubators",
		label = "Unlock incubators",
		description = "Unlocks every incubator for free.",
		scope = "player",
		category = "Progress",
		minRole = "Admin",
		params = {},
		aliases = { "unlockinc" },
		tone = "good",
	},
	{
		id = "finishIncubators",
		label = "Finish incubators",
		description = "Makes every incubating DNA ready to hatch now.",
		scope = "player",
		category = "Progress",
		minRole = "Admin",
		params = {},
		aliases = { "finishinc", "skipinc" },
		tone = "good",
	},
	{
		id = "finishFusion",
		label = "Finish fusions",
		description = "Makes every running fusion of the player ready to collect now.",
		scope = "player",
		category = "Progress",
		minRole = "Admin",
		params = {},
		aliases = { "finishfusion", "skipfusion" },
		tone = "good",
	},
	{
		id = "unlockFusionSlots",
		label = "Unlock fusion slots",
		description = "Unlocks every Fusion Machine slot for free.",
		scope = "player",
		category = "Progress",
		minRole = "Admin",
		params = {},
		aliases = { "fusionslots", "unlockslots" },
		tone = "good",
	},
	{
		id = "grantPass",
		label = "Grant pass",
		description = "Gives a game pass's perks for this session (the real pass is not bought).",
		scope = "player",
		category = "Progress",
		minRole = "Admin",
		params = { { key = "passKey", label = "Pass", type = "pass" } },
		aliases = { "pass" },
		tone = "good",
	},
	{
		id = "revokePass",
		label = "Revoke pass",
		description = "Removes a game pass's perks for this session.",
		scope = "player",
		category = "Progress",
		minRole = "Admin",
		params = { { key = "passKey", label = "Pass", type = "pass" } },
		aliases = { "unpass" },
	},
	{
		id = "resetDaily",
		label = "Reset daily",
		description = "Makes the daily reward claimable again.",
		scope = "player",
		category = "Progress",
		minRole = "Admin",
		params = {},
		aliases = { "resetdaily" },
	},
	{
		id = "resetQuests",
		label = "New quests",
		description = "Rerolls today's quests.",
		scope = "player",
		category = "Progress",
		minRole = "Admin",
		params = {},
		aliases = { "resetquests" },
	},
	{
		id = "setTutorial",
		label = "Tutorial done",
		description = "Marks the tutorial as finished (or not, to replay it).",
		scope = "player",
		category = "Progress",
		minRole = "Admin",
		params = { { key = "completed", label = "Completed", type = "boolean", default = true } },
		aliases = { "tutorial" },
	},

	-- PLAYER: Data & roles ----------------------------------------------------
	{
		id = "setRole",
		label = "Set role (server)",
		description = "Gives a temporary role in this server only. For permanent roles edit Config.Admin.",
		scope = "player",
		category = "Data",
		minRole = "Owner",
		params = { { key = "role", label = "Role", type = "role" } },
		aliases = { "role" },
	},
	{
		id = "saveData",
		label = "Force save",
		description = "Saves the player's data right now.",
		scope = "player",
		category = "Data",
		minRole = "Admin",
		params = {},
		aliases = { "save" },
	},
	{
		id = "wipeData",
		label = "Wipe data",
		description = "Resets ALL progress to a new player and kicks them.",
		scope = "player",
		category = "Data",
		minRole = "Owner",
		params = {},
		aliases = { "wipe" },
		confirm = "Wipe ALL of this player's progress? This cannot be undone.",
		tone = "danger",
	},

	-- SERVER: Announcements ---------------------------------------------------
	{
		id = "announce",
		label = "Announce",
		description = "Big banner + chat message for everyone in this server.",
		scope = "server",
		category = "Announcements",
		minRole = "Moderator",
		params = { { key = "message", label = "Message", type = "text", maxLength = 200, isRest = true } },
		aliases = { "announce", "m" },
	},
	{
		id = "announceGlobal",
		label = "Global announce",
		description = "Banner + chat message in EVERY server.",
		scope = "server",
		category = "Announcements",
		minRole = "Admin",
		params = { { key = "message", label = "Message", type = "text", maxLength = 200, isRest = true } },
		aliases = { "gannounce", "gm" },
	},

	-- SERVER: Events & boosts -------------------------------------------------
	{
		id = "startEvent",
		label = "Start event",
		description = "Starts a server event now (replaces the current one).",
		scope = "server",
		category = "Events & boosts",
		minRole = "Admin",
		params = {
			{ key = "eventId", label = "Event", type = "event" },
			{ key = "duration", label = "Duration", type = "duration", default = 300 },
		},
		aliases = { "event" },
		tone = "good",
	},
	{
		id = "startEventGlobal",
		label = "Start event (all servers)",
		description = "Starts the event in every server.",
		scope = "server",
		category = "Events & boosts",
		minRole = "Owner",
		params = {
			{ key = "eventId", label = "Event", type = "event" },
			{ key = "duration", label = "Duration", type = "duration", default = 300 },
		},
		aliases = { "gevent" },
		tone = "good",
	},
	{
		id = "stopEvent",
		label = "Stop event",
		description = "Ends the current event.",
		scope = "server",
		category = "Events & boosts",
		minRole = "Admin",
		params = {},
		aliases = { "stopevent" },
	},
	{
		id = "setAutoEvents",
		label = "Auto events",
		description = "Turns the automatic events every 20 minutes on or off.",
		scope = "server",
		category = "Events & boosts",
		minRole = "Admin",
		params = { { key = "enabled", label = "Enabled", type = "boolean", default = true } },
		aliases = { "autoevents" },
	},
	{
		id = "setBoost",
		label = "Server boost",
		description = "Extra luck / money / modifier chance for everyone here, on top of events.",
		scope = "server",
		category = "Events & boosts",
		minRole = "Admin",
		params = {
			{ key = "luck", label = "Extra luck (+0.5 = +50%)", type = "number", min = 0, max = 20, default = 0.5 },
			{ key = "income", label = "Money multiplier", type = "number", min = 1, max = 100, default = 2 },
			{ key = "modifiers", label = "Modifier chance multiplier", type = "number", min = 1, max = 100, default = 1 },
			{ key = "duration", label = "Duration", type = "duration", default = 1800 },
		},
		aliases = { "boost" },
		tone = "good",
	},
	{
		id = "clearBoost",
		label = "Clear boost",
		description = "Removes the server boost.",
		scope = "server",
		category = "Events & boosts",
		minRole = "Admin",
		params = {},
		aliases = { "clearboost" },
	},

	-- SERVER: Everyone --------------------------------------------------------
	{
		id = "giveAllMoney",
		label = "Money to all",
		description = "Gives money to every player in this server.",
		scope = "server",
		category = "Everyone",
		minRole = "Admin",
		params = { { key = "amount", label = "Amount", type = "amount", min = 1, max = MONEY_LIMIT, default = 1e6 } },
		aliases = { "moneyall" },
		tone = "good",
	},
	{
		id = "giveAllDna",
		label = "DNA to all",
		description = "Gives everyone here a random DNA of at least this rarity.",
		scope = "server",
		category = "Everyone",
		minRole = "Admin",
		params = { { key = "rarityId", label = "Minimum rarity", type = "rarity", default = "Epic" } },
		aliases = { "dnaall" },
		tone = "good",
	},
	{
		id = "respawnAll",
		label = "Respawn all",
		description = "Respawns every player in this server.",
		scope = "server",
		category = "Everyone",
		minRole = "Moderator",
		params = {},
		aliases = { "respawnall" },
	},

	-- SERVER: Server control --------------------------------------------------
	{
		id = "lockServer",
		label = "Lock server",
		description = "While locked, only admins can join this server.",
		scope = "server",
		category = "Server control",
		minRole = "Admin",
		params = { { key = "enabled", label = "Locked", type = "boolean", default = true } },
		aliases = { "lock" },
	},
	{
		id = "shutdownServer",
		label = "Shut down server",
		description = "Kicks everyone (after saving their data) and closes this server.",
		scope = "server",
		category = "Server control",
		minRole = "Owner",
		params = { reasonParam("Message") },
		aliases = { "shutdown" },
		confirm = "Shut down THIS server for everyone?",
		tone = "danger",
	},
	{
		id = "shutdownAll",
		label = "Shut down ALL servers",
		description = "Closes every server of the game (e.g. after an update).",
		scope = "server",
		category = "Server control",
		minRole = "Owner",
		params = { reasonParam("Message") },
		aliases = { "shutdownall" },
		confirm = "Shut down EVERY server of the game?",
		tone = "danger",
	},

	-- OFFLINE: any account ----------------------------------------------------
	{
		id = "banUser",
		label = "Ban account",
		description = "Bans by username or UserId, even if they are offline.",
		scope = "offline",
		category = "Accounts",
		minRole = "Moderator",
		params = {
			{ key = "user", label = "Username or UserId", type = "user" },
			{ key = "duration", label = "Duration", type = "duration", default = 86400 },
			reasonParam(),
		},
		aliases = { "banid" },
		confirm = "Ban this account?",
		tone = "danger",
	},
	{
		id = "unbanUser",
		label = "Unban account",
		description = "Lifts a ban by username or UserId.",
		scope = "offline",
		category = "Accounts",
		minRole = "Moderator",
		params = { { key = "user", label = "Username or UserId", type = "user" } },
		aliases = { "unban" },
		tone = "good",
	},
	{
		id = "offlineSetMoney",
		label = "Set money (offline)",
		description = "Edits the saved wallet of a player who is not in this server.",
		scope = "offline",
		category = "Accounts",
		minRole = "Owner",
		params = {
			{ key = "user", label = "Username or UserId", type = "user" },
			{ key = "amount", label = "Amount", type = "amount", min = 0, max = MONEY_LIMIT },
		},
		aliases = { "osetmoney" },
	},
	{
		id = "offlineWipe",
		label = "Wipe data (offline)",
		description = "Resets the saved progress of a player who is not in this server.",
		scope = "offline",
		category = "Accounts",
		minRole = "Owner",
		params = { { key = "user", label = "Username or UserId", type = "user" } },
		aliases = { "owipe" },
		confirm = "Wipe ALL saved progress of this account? This cannot be undone.",
		tone = "danger",
	},
}

-- Panel section order per scope.
local CATEGORY_ORDER = {
	player = { "Moderation", "Character", "Economy", "Pets & DNA", "Progress", "Data" },
	server = { "Announcements", "Events & boosts", "Everyone", "Server control" },
	offline = { "Accounts" },
}

local actionsById: { [string]: Action } = {}
local actionsByAlias: { [string]: Action } = {}
for _, action in ACTION_LIST do
	assert(not actionsById[action.id], `Duplicate admin action {action.id}`)
	actionsById[action.id] = action
	for _, alias in action.aliases do
		assert(not actionsByAlias[alias], `Duplicate admin alias {alias}`)
		actionsByAlias[alias] = action
	end
end

local AdminCatalog = {
	List = ACTION_LIST,
	ById = actionsById,
	ByAlias = actionsByAlias,
	CATEGORY_ORDER = CATEGORY_ORDER,
}

-- Actions of one scope and category, in catalog order.
function AdminCatalog.getActions(scope: Scope, category: string): { Action }
	local actions = {}
	for _, action in ACTION_LIST do
		if action.scope == scope and action.category == category then
			table.insert(actions, action)
		end
	end
	return actions
end

return table.freeze(AdminCatalog)
