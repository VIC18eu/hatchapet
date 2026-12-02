--[[
	Who can use the admin panel and chat commands, and with which powers.

	Roles, lowest to highest: Moderator < Admin < Owner. Every action in
	Shared.Admin.AdminCatalog says the minimum role it needs.

	A player's role is the highest of:
	  - USERS below (by UserId; find a UserId on the player's Roblox profile URL),
	  - GROUP rank (when GROUP.id is set),
	  - Owner for the experience creator (or the group owner for group games),
	  - a temporary role an Owner granted in the current server (panel: Set role).
]]

export type RoleName = "Moderator" | "Admin" | "Owner"

local Admin = {
	ROLE_LEVELS = {
		Moderator = 1,
		Admin = 2,
		Owner = 3,
	} :: { [RoleName]: number },

	ROLE_COLORS = {
		Moderator = Color3.fromRGB(30, 200, 255),
		Admin = Color3.fromRGB(255, 138, 30),
		Owner = Color3.fromRGB(255, 59, 59),
	} :: { [RoleName]: Color3 },

	USERS = {
		[2002874871] = "Owner", -- tugadasvinhas_pt
	} :: { [number]: RoleName },

	-- Roles by rank in the Hatch a Pet community: each entry is the minimum rank
	-- number for that role (set those rank numbers on the community's Roles page).
	GROUP = {
		id = 1011960836,
		ranks = {
			[255] = "Owner",
			[250] = "Admin",
			[200] = "Moderator",
		} :: { [number]: RoleName },
	},

	-- Prefix for chat commands, e.g. ";money me 1M". Admin messages that start with it
	-- are hidden from other players.
	COMMAND_PREFIX = ";",

	-- Highest temporary ban a Moderator may give (Admins and Owners have no limit).
	MODERATOR_MAX_BAN_SECONDS = 24 * 3600,

	-- Requests per second an admin can send before being throttled.
	MAX_REQUESTS_PER_SECOND = 15,

	-- Audit log entries kept (in memory and in the DataStore).
	LOG_SIZE = 300,
}

function Admin.getLevel(role: string?): number
	return if role then (Admin.ROLE_LEVELS :: any)[role] or 0 else 0
end

return table.freeze(Admin)
