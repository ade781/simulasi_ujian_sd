--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared:WaitForChild("AssetIds"))
local Config = require(Shared:WaitForChild("Config"))

local SOUND_GROUP_NAME = "SchoolAudio"

local KEY_ALIASES: { [string]: string } = {
	bird_morning = "morning_birds",
	ceiling_fan = "classroom_fan",
	distant_motor = "motorcycle_pass",
	paper_flip = "pencil_tick",
	exam_submit = "submit_success",
	duel_tick = "pencil_tick",
	duel_win = "submit_success",
	duel_lose = "bell_end",
	quest_complete = "submit_success",
	level_up = "landmark_ping",
	dialog_blip = "ui_click",
	invite = "landmark_ping",
	countdown = "pencil_tick",
	win = "submit_success",
	lose = "bell_end",
	draw = "bell_start",
	correct = "submit_success",
	wrong = "bell_end",
	click = "ui_click",
	open = "ui_click",
	close = "ui_click",
	rain_soft = "classroom_fan",
	fish_bite = "pencil_tick",
	fish_catch = "submit_success",
	secret_found = "submit_success",
	club_join = "bell_start",
	minigame_combo = "pencil_tick",
	plant_seed = "ui_click",
	water_splash = "pencil_tick",
	harvest_pop = "submit_success",
	cook_sizzle = "pencil_tick",
	bell_bike = "bell_start",
	delivery_done = "submit_success",
	paper_rustle = "pencil_tick",
	gift_sparkle = "landmark_ping",
	drama_alert = "scout_whistle",
	mail_chime = "landmark_ping",
	birthday_tune = "submit_success",
}

local LEGACY_FALLBACK_KEYS: { [string]: string } = {
	morning_birds = "bird_morning",
	classroom_fan = "ceiling_fan",
	motorcycle_pass = "distant_motor",
	pencil_tick = "paper_flip",
	submit_success = "exam_submit",
}

local AMBIENT_VOLUMES: { [string]: number } = {
	morning_birds = 0.25,
	classroom_fan = 0.30,
	motorcycle_pass = 0.12,
	village_ambience = 0.20,
	construction_ambience = 0.22,
}

local AMBIENT_KEYS: { string } = {
	"morning_birds",
	"classroom_fan",
	"motorcycle_pass",
}

local VILLAGE_AMBIENCE_KEYS: { string } = {
	"morning_birds",
	"village_ambience",
}

local BELL_MAX_PLAY_SEC = 4.5

local CEREMONY_STOP_KEYS: { string } = {
	"flag_anthem",
	"ceremony_march",
	"ceremony_solemn",
	"ceremony_applause",
	"bell_start",
	"bell_end",
	"scout_whistle",
}

local SFX_VOLUMES: { [string]: number } = {
	bell_start = 0.45,
	bell_end = 0.45,
	ui_click = 0.45,
	pencil_tick = 0.55,
	submit_success = 0.70,
	landmark_ping = 0.55,
	bedug_soft = 0.45,
	flag_anthem = 0.50,
	scout_whistle = 0.65,
	ceremony_march = 0.48,
	ceremony_solemn = 0.45,
	ceremony_applause = 0.52,
	duel_tick = 0.55,
	duel_win = 0.70,
	duel_lose = 0.45,
	quest_complete = 0.70,
	level_up = 0.55,
	dialog_blip = 0.45,
	invite = 0.55,
	countdown = 0.50,
	win = 0.70,
	lose = 0.65,
	draw = 0.60,
	correct = 0.60,
	wrong = 0.55,
	click = 0.40,
	open = 0.40,
	close = 0.35,
	rain_soft = 0.25,
	fish_bite = 0.60,
	fish_catch = 0.70,
	secret_found = 0.75,
	club_join = 0.65,
	minigame_combo = 0.55,
	plant_seed = 0.50,
	water_splash = 0.50,
	harvest_pop = 0.65,
	cook_sizzle = 0.45,
	bell_bike = 0.60,
	delivery_done = 0.75,
	paper_rustle = 0.45,
	gift_sparkle = 0.65,
	drama_alert = 0.65,
	mail_chime = 0.55,
	birthday_tune = 0.75,
}

local SFX_KEYS: { string } = {
	"bell_start",
	"bell_end",
	"ui_click",
	"pencil_tick",
	"submit_success",
	"landmark_ping",
	"scout_whistle",
	"flag_anthem",
	"ceremony_march",
	"ceremony_solemn",
	"ceremony_applause",
}

local AudioController = {}

local soundGroup: SoundGroup? = nil
local ambientSounds: { [string]: Sound } = {}
local sfxSounds: { [string]: Sound } = {}
local currentVolume: number = Config.DEFAULT_PREFERENCES.audioVolume
local fanActive: boolean = false
local initialized: boolean = false
local activeCeremonySound: Sound? = nil
local bellStopToken: number = 0

local function isBellKey(canonicalKey: string): boolean
	return canonicalKey == "bell_start" or canonicalKey == "bell_end"
end

local function scheduleBellAutoStop(sound: Sound): ()
	bellStopToken += 1
	local token = bellStopToken
	task.delay(BELL_MAX_PLAY_SEC, function()
		if token ~= bellStopToken then
			return
		end
		if sound.Parent ~= nil and sound.IsPlaying then
			sound:Stop()
		end
		if activeCeremonySound == sound then
			activeCeremonySound = nil
		end
	end)
end

local function clampVolume(volume: number): number
	if volume ~= volume then
		return Config.DEFAULT_PREFERENCES.audioVolume
	end
	return math.clamp(volume, 0, 1)
end

local function parseValidAssetId(raw: unknown): string?
	if type(raw) ~= "string" then
		return nil
	end
	local trimmed = string.match(raw, "^%s*(.-)%s*$")
	if trimmed == nil or trimmed == "" or string.match(trimmed, "^rbxassetid://%d+$") == nil then
		return nil
	end
	return trimmed
end

local function getValidAssetId(key: string): string?
	local canonicalKey = KEY_ALIASES[key] or key
	local primary = parseValidAssetId(AssetIds.Audio[canonicalKey])
	if primary ~= nil then
		return primary
	end

	local legacyKey = LEGACY_FALLBACK_KEYS[canonicalKey]
	if legacyKey ~= nil then
		return parseValidAssetId(AssetIds.Audio[legacyKey])
	end

	return nil
end

local function ensureSoundGroup(): SoundGroup
	if soundGroup ~= nil and soundGroup.Parent ~= nil then
		return soundGroup
	end

	local existing = SoundService:FindFirstChild(SOUND_GROUP_NAME)
	if existing ~= nil and existing:IsA("SoundGroup") then
		existing.Volume = currentVolume
		soundGroup = existing
		return existing
	end

	local group = Instance.new("SoundGroup")
	group.Name = SOUND_GROUP_NAME
	group.Volume = currentVolume
	group.Parent = SoundService
	soundGroup = group
	return group
end

local function getOrCreateSound(
	cache: { [string]: Sound },
	key: string,
	volume: number,
	looped: boolean
): Sound?
	local canonicalKey = KEY_ALIASES[key] or key
	local assetId = getValidAssetId(canonicalKey)
	if assetId == nil then
		return nil
	end

	local group = ensureSoundGroup()
	local cached = cache[canonicalKey]
	if cached ~= nil and cached.Parent ~= nil then
		if cached.SoundId ~= assetId then
			cached.SoundId = assetId
		end
		return cached
	end

	local existing = group:FindFirstChild(canonicalKey)
	if existing ~= nil and existing:IsA("Sound") then
		existing.SoundId = assetId
		existing.Volume = volume
		existing.Looped = looped
		existing.SoundGroup = group
		cache[canonicalKey] = existing
		return existing
	end

	local sound = Instance.new("Sound")
	sound.Name = canonicalKey
	sound.SoundId = assetId
	sound.Volume = volume
	sound.Looped = looped
	sound.SoundGroup = group
	sound.Parent = group
	cache[canonicalKey] = sound
	return sound
end

function AudioController.init(initialVolume: number?): ()
	if initialVolume ~= nil then
		currentVolume = clampVolume(initialVolume)
	else
		currentVolume = clampVolume(Config.DEFAULT_PREFERENCES.audioVolume)
	end

	local group = ensureSoundGroup()
	group.Volume = currentVolume

	for _, key in ipairs(AMBIENT_KEYS) do
		local sound = getOrCreateSound(ambientSounds, key, AMBIENT_VOLUMES[key] or 0.25, true)
		if sound ~= nil then
			if key == "classroom_fan" then
				if fanActive then
					if not sound.IsPlaying then
						sound:Play()
					end
				elseif sound.IsPlaying then
					sound:Stop()
				end
			elseif not sound.IsPlaying then
				sound:Play()
			end
		end
	end

	for _, key in ipairs(SFX_KEYS) do
		getOrCreateSound(sfxSounds, key, SFX_VOLUMES[key] or 0.60, false)
	end

	initialized = true
end

function AudioController.setVolume(volume: number): ()
	currentVolume = clampVolume(volume)
	local group = ensureSoundGroup()
	group.Volume = currentVolume
end

function AudioController.getVolume(): number
	return currentVolume
end

function AudioController.playSfx(key: string): ()
	local canonicalKey = KEY_ALIASES[key] or key
	local volume = SFX_VOLUMES[key] or SFX_VOLUMES[canonicalKey] or 0.60
	local sound = getOrCreateSound(sfxSounds, canonicalKey, volume, false)
	if sound == nil then
		return
	end
	sound.Volume = volume
	sound.TimePosition = 0
	sound:Play()
	if isBellKey(canonicalKey) then
		scheduleBellAutoStop(sound)
	end
end

function AudioController.stopCeremonyAudio(): ()
	bellStopToken += 1
	if activeCeremonySound ~= nil then
		local current = activeCeremonySound
		activeCeremonySound = nil
		if current.Parent ~= nil and current.IsPlaying then
			current:Stop()
		end
	end
	for _, key in ipairs(CEREMONY_STOP_KEYS) do
		local sound = sfxSounds[key]
		if sound ~= nil and sound.Parent ~= nil and sound.IsPlaying then
			sound:Stop()
		end
	end
end

function AudioController.playCeremonyCue(key: string): ()
	if type(key) ~= "string" or key == "" then
		return
	end
	AudioController.stopCeremonyAudio()

	local canonicalKey = KEY_ALIASES[key] or key
	local volume = SFX_VOLUMES[key] or SFX_VOLUMES[canonicalKey] or 0.50
	local sound = getOrCreateSound(sfxSounds, canonicalKey, volume, false)
	if sound == nil then
		return
	end
	sound.Volume = volume
	sound.TimePosition = 0
	sound:Play()
	activeCeremonySound = sound

	if isBellKey(canonicalKey) then
		scheduleBellAutoStop(sound)
	end
end

function AudioController.playBell(kind: "start" | "end"): ()
	if kind == "start" then
		AudioController.playSfx("bell_start")
	else
		AudioController.playSfx("bell_end")
	end
end

function AudioController.playBellStart(): ()
	AudioController.playBell("start")
end

function AudioController.playBellEnd(): ()
	AudioController.playBell("end")
end

function AudioController.playSubmitSuccess(): ()
	AudioController.playSfx("submit_success")
end

function AudioController.playLandmarkPing(): ()
	AudioController.playSfx("landmark_ping")
end

function AudioController.playConstructionAmbience(): ()
	local sound = getOrCreateSound(
		ambientSounds,
		"construction_ambience",
		AMBIENT_VOLUMES.construction_ambience or 0.22,
		true
	)
	if sound == nil or sound.IsPlaying then
		return
	end
	sound:Play()
end

function AudioController.playBedugSoft(): ()
	AudioController.playSfx("bedug_soft")
end

function AudioController.playFlagAnthem(): ()
	AudioController.playSfx("flag_anthem")
end

function AudioController.playWhistle(): ()
	AudioController.playSfx("scout_whistle")
end

function AudioController.startVillageAmbience(): ()
	local group = ensureSoundGroup()
	group.Volume = currentVolume

	for _, key in ipairs(VILLAGE_AMBIENCE_KEYS) do
		local sound = getOrCreateSound(ambientSounds, key, AMBIENT_VOLUMES[key] or 0.22, true)
		if sound ~= nil and not sound.IsPlaying then
			sound:Play()
		end
	end
end

function AudioController.setFanActive(active: boolean): ()
	fanActive = active
	if not initialized then
		return
	end

	local sound = getOrCreateSound(
		ambientSounds,
		"classroom_fan",
		AMBIENT_VOLUMES.classroom_fan or 0.30,
		true
	)
	if sound == nil then
		return
	end

	if active then
		if not sound.IsPlaying then
			sound:Play()
		end
	elseif sound.IsPlaying then
		sound:Stop()
	end
end

return AudioController
