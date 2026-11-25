--[[
	Server-wide timed events (Config/Events) plus the admin server boost. Weather events also unlock their mutation
	(Config/Modifiers eventId) and change the sky on clients (WeatherController).

	State is published as workspace attributes so every client can show the timer:
	  EventId, EventEndsAt, NextEventAt  (server-synced unix time, see GetServerTimeNow)
	  AutoEvents (boolean), BoostEndsAt (0 = no boost)

	Automatic events start every INTERVAL_SECONDS while AutoEvents is on. Admins can
	also start / stop an event at any time and add a temporary boost on top of it.
]]

local Shared = game:GetService("ReplicatedStorage").Shared
local Events = require(Shared.Config.Events)
local Modifiers = require(Shared.Config.Modifiers)
local Remotes = require(Shared.Remotes)
local WeightedRandom = require(Shared.Util.WeightedRandom)

local SCHEDULER_TICK_SECONDS = 1

export type Boost = {
	luckBonus: number,
	incomeMultiplier: number,
	modifierChanceMultiplier: number,
	endsAt: number,
}

local EventService = {}

local services
local activeEvent: Events.ServerEvent? = nil
local activeEndsAt = 0
local nextEventAt = 0
local isAutoEnabled = true
local boost: Boost? = nil
local random = Random.new()

local function now(): number
	return workspace:GetServerTimeNow()
end

-- Events change everyone's luck, so resend state for the odds shown in the UI.
local function refreshAllPlayers()
	for player in services.DataService.getAllLoaded() do
		services.StateService.markDirty(player)
	end
end

local function publish()
	workspace:SetAttribute("EventId", if activeEvent then activeEvent.id else "")
	workspace:SetAttribute("EventEndsAt", if activeEvent then activeEndsAt else 0)
	workspace:SetAttribute("NextEventAt", nextEventAt)
	workspace:SetAttribute("AutoEvents", isAutoEnabled)
	workspace:SetAttribute("BoostEndsAt", if boost then boost.endsAt else 0)
end

local function beginEvent(serverEvent: Events.ServerEvent, durationSeconds: number)
	activeEvent = serverEvent
	activeEndsAt = now() + durationSeconds
	publish()
	refreshAllPlayers()
	-- DNA already incubating and fusions already running catch this event's mutations.
	if Modifiers.isMutationEvent(serverEvent.id) then
		services.IncubatorService.noteWeatherEvent(serverEvent.id)
		services.FusionService.noteWeatherEvent(serverEvent.id)
	end
	Remotes.getEvent("Announcement"):FireAllClients({
		kind = "event",
		title = serverEvent.displayName,
		message = serverEvent.description,
		color = serverEvent.color,
	})
end

local function finishEvent()
	activeEvent = nil
	activeEndsAt = 0
	nextEventAt = now() + Events.INTERVAL_SECONDS
	publish()
	refreshAllPlayers()
end

local function tick()
	local currentTime = now()
	if activeEvent and currentTime >= activeEndsAt then
		finishEvent()
	elseif not activeEvent and isAutoEnabled and currentTime >= nextEventAt then
		local serverEvent = WeightedRandom.pick(Events.List, function(candidate)
			return candidate.weight
		end, random) :: Events.ServerEvent
		beginEvent(serverEvent, serverEvent.durationSeconds)
	end
	if boost and currentTime >= boost.endsAt then
		EventService.clearBoost()
	end
end

function EventService.init(registry)
	services = registry
end

function EventService.start()
	nextEventAt = now() + Events.INTERVAL_SECONDS
	publish()
	task.spawn(function()
		while true do
			task.wait(SCHEDULER_TICK_SECONDS)
			tick()
		end
	end)
end

function EventService.getLuckBonus(): number
	local eventBonus = if activeEvent then activeEvent.luckBonus else 0
	return eventBonus + (if boost then boost.luckBonus else 0)
end

function EventService.getIncomeMultiplier(): number
	local eventMultiplier = if activeEvent then activeEvent.incomeMultiplier else 1
	return eventMultiplier * (if boost then boost.incomeMultiplier else 1)
end

function EventService.getModifierChanceMultiplier(): number
	local eventMultiplier = if activeEvent then activeEvent.modifierChanceMultiplier else 1
	return eventMultiplier * (if boost then boost.modifierChanceMultiplier else 1)
end

-- Id of the running event, or nil (weather mutations need their event).
function EventService.getActiveEventId(): string?
	return if activeEvent then activeEvent.id else nil
end

--[[
	Event whose mutations a DNA / fusion collected now can get. A weather event that ran
	while it was incubating / fusing (`rememberedEventId`, saved on the slot) still counts
	after it ended, so players don't have to be at the machine in the exact minutes of the
	event. A weather event running right now wins over a remembered one.
]]
function EventService.getRollEventId(rememberedEventId: string?): string?
	local activeId = EventService.getActiveEventId()
	if Modifiers.isMutationEvent(activeId) then
		return activeId
	end
	if rememberedEventId and Modifiers.isMutationEvent(rememberedEventId) then
		return rememberedEventId
	end
	return activeId
end

-- Weather event running now (to save on a new slot), or nil.
function EventService.getActiveWeatherEventId(): string?
	local activeId = EventService.getActiveEventId()
	return if Modifiers.isMutationEvent(activeId) then activeId else nil
end

-- Incubators of every player in this server count down this many times faster.
function EventService.getHatchSpeedMultiplier(): number
	return if activeEvent then activeEvent.hatchSpeedMultiplier else 1
end

-- Admin: starts `eventId` now for `durationSeconds`, replacing any running event.
function EventService.startEvent(eventId: string, durationSeconds: number): boolean
	local serverEvent = Events.ById[eventId]
	if not serverEvent then
		return false
	end
	beginEvent(serverEvent, durationSeconds)
	return true
end

-- Admin: ends the running event; the next automatic one is a full interval away.
function EventService.stopEvent(): boolean
	if not activeEvent then
		return false
	end
	finishEvent()
	return true
end

function EventService.setAutoEvents(isEnabled: boolean)
	isAutoEnabled = isEnabled
	if isEnabled and nextEventAt < now() then
		nextEventAt = now() + Events.INTERVAL_SECONDS
	end
	publish()
end

function EventService.setBoost(luckBonus: number, incomeMultiplier: number, modifierChanceMultiplier: number, durationSeconds: number)
	boost = {
		luckBonus = luckBonus,
		incomeMultiplier = incomeMultiplier,
		modifierChanceMultiplier = modifierChanceMultiplier,
		endsAt = now() + durationSeconds,
	}
	publish()
	refreshAllPlayers()
end

function EventService.clearBoost()
	if not boost then
		return
	end
	boost = nil
	publish()
	refreshAllPlayers()
end

-- Snapshot for the admin panel.
function EventService.getStatus(): { [string]: any }
	return {
		eventId = if activeEvent then activeEvent.id else nil,
		eventEndsAt = activeEndsAt,
		nextEventAt = nextEventAt,
		isAutoEnabled = isAutoEnabled,
		boost = boost,
	}
end

return EventService
