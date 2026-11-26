--[[
	Every sound in the game. All ids are free Creator Store audio; swap any id here
	to change a sound everywhere (SoundController reads only this table).

	Music: one track, looped forever. Other free tracks that fit the same mood
	(relaxed but catchy) if you want to try a different one:
	  97882826041741  No Added Sweeteners
	  120688486047480 Chocolate Sprinkles
	  114255200852378 Donut Shop
	  109725730380996 Vanilla Ice Cream
	  1845745387      Fun City (APM, more energetic)
	  1835450413      Little Toys (APM, more playful)
]]

export type SoundDefinition = {
	id: number,
	volume: number,
	playbackSpeed: number?,
}

local function sound(id: number, volume: number, playbackSpeed: number?): SoundDefinition
	return { id = id, volume = volume, playbackSpeed = playbackSpeed }
end

return table.freeze({
	MUSIC_VOLUME = 0.22,

	MUSIC_TRACK = 103736508188397, -- Pineapple

	SFX = {
		Click = sound(88442833509532, 0.5),
		Error = sound(80099403859001, 0.5),
		Success = sound(73774648241042, 0.45),
		Coins = sound(5314631765, 0.6),
		Purchase = sound(90531793028786, 0.55),
		SpinStart = sound(9120713942, 0.45),
		SpinTick = sound(88442833509532, 0.18, 1.6),
		Insert = sound(90618709727045, 0.6),
		Hatch = sound(1840076509, 0.6),
		HatchRare = sound(9041792228, 0.7),
		Announcement = sound(81975878080511, 0.5),
		TutorialStep = sound(124959903033615, 0.55),
		Thunder = sound(139319051979882, 0.55),
		Zap = sound(9114277757, 0.4),
		PinataHit = sound(88442833509532, 0.5, 0.8),
	},

	-- Looping ambience while a weather event runs (WeatherController).
	RAIN_LOOP = sound(1516791621, 0.3),

	-- Bell played when the DNA machine reveals a pet, by rarity order (1 = Common).
	-- Rarities above the last entry reuse it.
	REVEAL_CHIMES = {
		81200237742121, -- Common
		124959903033615, -- Uncommon
		92611261051170, -- Rare
		92611261051170, -- Super Rare
		85343009717356, -- Epic
		81975878080511, -- Legendary+
	},
	REVEAL_CHIME_VOLUME = 0.6,
})
