--[[
	The places of the experience and which one this server/client is running.

	The same code (one Rojo project) runs in both places:
	  Main  - the zoo: plots, pens, incubators, DNA, fusions (6 players per server)
	  Trade - the Trade Plaza: trading and booths only (more players per server)

	TRADE_PLACE_ID is 0 until the Trade Plaza place is created in the experience
	(Creator Dashboard -> the experience -> Places -> Create). While it is 0 the trade
	portal says "coming soon".

	Studio preview: set the workspace attribute "PreviewTradeWorld" to true in the main
	place before pressing Play to test the Trade Plaza without publishing anything.
]]

local Worlds = {
	MAIN_PLACE_ID = 73354862024136,
	TRADE_PLACE_ID = 110214362446007,

	PREVIEW_ATTRIBUTE = "PreviewTradeWorld",
}

export type WorldId = "Main" | "Trade"

function Worlds.isTradeWorld(): boolean
	if workspace:GetAttribute(Worlds.PREVIEW_ATTRIBUTE) == true then
		return true
	end
	return Worlds.TRADE_PLACE_ID ~= 0 and game.PlaceId == Worlds.TRADE_PLACE_ID
end

function Worlds.getCurrent(): WorldId
	return if Worlds.isTradeWorld() then "Trade" else "Main"
end

function Worlds.getPlaceId(worldId: WorldId): number
	return if worldId == "Trade" then Worlds.TRADE_PLACE_ID else Worlds.MAIN_PLACE_ID
end

return table.freeze(Worlds)
