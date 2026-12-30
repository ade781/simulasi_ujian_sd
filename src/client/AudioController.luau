--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared:WaitForChild("AssetIds"))
local Config = require(Shared:WaitForChild("Config"))

local SOUND_GROUP_NAME = "SchoolAudio"

local AMBIENT_VOLUMES: { [string]: number } = {
	bird_morning = 0.25,
	ceiling_fan = 0.30,
	distant_motor = 0.12,
	morning_birds = 0.25,
	village_ambience = 0.20,
	construction_ambience = 0.22,
}

local AMBIENT_KEYS: { string } = {
	"bird_morning",
	"ceiling_fan",
	"distant_motor",
}

local VILLAGE_AMBIENCE_KEYS: { string } = {
	"morning_birds",
	"village_ambience",
}

local SFX_VOLUMES: { [string]: number } = {
	bell_start = 0.80,
	bell_end = 0.80,
	ui_click = 0.45,
	paper_flip = 0.55,
	exam_submit = 0.70,
	submit_success = 0.70,
	landmark_ping = 0.55,
	bedug_soft = 0.45,
}

local SFX_KEYS: { string } = {
	"bell_start",
	"bell_end",
	"ui_click",
	"paper_flip",
	"exam_submit",
}

local AudioController = {}

local soundGroup: SoundGroup? = nil
local ambientSounds: { [string]: Sound } = {}
local sfxSounds: { [string]: Sound } = {}
local currentVolume: number = Config.DEFAULT_PREFERENCES.audioVolume
local fanActive: boolean = false
local initialized: boolean = false

local function clampVolume(volume: number): number
	if volume ~= volume then
		return Config.DEFAULT_PREFERENCES.audioVolume
	end
	return math.clamp(volume, 0, 1)
end

local function getValidAssetId(key: string): string?
	local raw = AssetIds.Audio[key]
	if type(raw) ~= "string" then
		return nil
	end
	local trimmed = string.match(raw, "^%s*(.-)%s*$")
	if trimmed == nil or trimmed == "" or string.match(trimmed, "^rbxassetid://%d+$") == nil then
		return nil
	end
	return trimmed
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
	local assetId = getValidAssetId(key)
	if assetId == nil then
		return nil
	end

	local group = ensureSoundGroup()
	local cached = cache[key]
	if cached ~= nil and cached.Parent ~= nil then
		if cached.SoundId ~= assetId then
			cached.SoundId = assetId
		end
		return cached
	end

	local existing = group:FindFirstChild(key)
	if existing ~= nil and existing:IsA("Sound") then
		existing.SoundId = assetId
		existing.Volume = volume
		existing.Looped = looped
		existing.SoundGroup = group
		cache[key] = existing
		return existing
	end

	local sound = Instance.new("Sound")
	sound.Name = key
	sound.SoundId = assetId
	sound.Volume = volume
	sound.Looped = looped
	sound.SoundGroup = group
	sound.Parent = group
	cache[key] = sound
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
			if key == "ceiling_fan" then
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
	local sound = getOrCreateSound(sfxSounds, key, SFX_VOLUMES[key] or 0.60, false)
	if sound == nil then
		return
	end
	sound.TimePosition = 0
	sound:Play()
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

	local sound =
		getOrCreateSound(ambientSounds, "ceiling_fan", AMBIENT_VOLUMES.ceiling_fan or 0.30, true)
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
