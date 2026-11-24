--[[
	Client audio: one-shot sound effects and the looping background music.
	Every id lives in Shared.Config.Audio.

	Gameplay sounds that don't belong to a specific UI module (money collected,
	server announcements, DNA going into an incubator) are hooked up here.
]]

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage.Shared
local Audio = require(Shared.Config.Audio)
local Remotes = require(Shared.Remotes)
local Signal = require(Shared.Util.Signal)

local StateController = require(script.Parent.StateController)

local SFX_CLEANUP_SECONDS = 15

local SoundController = {
	musicToggled = Signal.new(), -- (isEnabled)
}

local sfxFolder: Folder? = nil
local templates: { [string]: Sound } = {}
local musicSound: Sound? = nil
local isMusicEnabled = true

local function toAssetId(id: number): string
	return "rbxassetid://" .. id
end

local function createSound(name: string, id: number, volume: number, parent: Instance): Sound
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = toAssetId(id)
	sound.Volume = volume
	sound.Parent = parent
	return sound
end

local function buildTemplates(folder: Folder)
	for name, definition in Audio.SFX do
		local sound = createSound(name, definition.id, definition.volume, folder)
		sound.PlaybackSpeed = definition.playbackSpeed or 1
		templates[name] = sound
	end
	for index, id in Audio.REVEAL_CHIMES do
		templates[`Reveal{index}`] = createSound(`Reveal{index}`, id, Audio.REVEAL_CHIME_VOLUME, folder)
	end
end

local function startMusic(folder: Folder)
	local music = createSound("Music", Audio.MUSIC_TRACK, Audio.MUSIC_VOLUME, folder)
	music.Looped = true
	music:Play()
	musicSound = music
end

local function countKeys(dictionary: { [any]: any }?): number
	local count = 0
	for _ in dictionary or {} do
		count += 1
	end
	return count
end

local function watchIncubators()
	local lastOccupiedCount: number? = nil
	StateController.changed:connect(function(state)
		local occupiedCount = countKeys(state.incubators)
		if lastOccupiedCount and occupiedCount > lastOccupiedCount then
			SoundController.play("Insert")
		end
		lastOccupiedCount = occupiedCount
	end)
end

function SoundController.start()
	local folder = Instance.new("Folder")
	folder.Name = "HatchAPetAudio"
	folder.Parent = SoundService
	sfxFolder = folder

	buildTemplates(folder)
	startMusic(folder)

	task.spawn(function()
		local toPreload = {}
		for _, template in templates do
			table.insert(toPreload, template)
		end
		ContentProvider:PreloadAsync(toPreload)
	end)

	Remotes.getEvent("MoneyCollected").OnClientEvent:Connect(function()
		SoundController.play("Coins")
	end)
	Remotes.getEvent("Announcement").OnClientEvent:Connect(function(payload)
		-- Purchase shout-outs are small toasts; the big bell is for hatches and events.
		if payload.kind ~= "purchase" then
			SoundController.play("Announcement")
		end
	end)
	watchIncubators()
end

-- Plays a one-shot effect by its name in Audio.SFX (silently ignored if unknown).
function SoundController.play(name: string, options: { playbackSpeed: number? }?)
	local template = templates[name]
	if not template or not sfxFolder then
		return
	end
	local sound = template:Clone()
	if options and options.playbackSpeed then
		sound.PlaybackSpeed = options.playbackSpeed
	end
	sound.Parent = sfxFolder
	sound:Play()
	sound.Ended:Once(function()
		sound:Destroy()
	end)
	task.delay(SFX_CLEANUP_SECONDS, function()
		if sound.Parent then
			sound:Destroy()
		end
	end)
end

-- Bell for a DNA machine reveal; rarer pets ring a bigger bell.
function SoundController.playRevealChime(rarityOrder: number)
	local index = math.clamp(rarityOrder, 1, #Audio.REVEAL_CHIMES)
	SoundController.play(`Reveal{index}`)
end

function SoundController.isMusicEnabled(): boolean
	return isMusicEnabled
end

function SoundController.setMusicEnabled(isEnabled: boolean)
	isMusicEnabled = isEnabled
	local music = musicSound
	if music then
		if isEnabled then
			music:Resume()
		else
			music:Pause()
		end
	end
	SoundController.musicToggled:fire(isEnabled)
end

return SoundController
