--!strict

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local MIN_CLOCK_TIME = 7.0 -- 07:00 WIB
local MAX_CLOCK_TIME = 13.5 -- 13:30 WIB
local LOCKED_CLOCK_TIME = 7.5 -- 07:30 WIB warm bright morning
local CYCLE_DURATION_SECONDS = 900 -- 1 full morning cycle ~= 15 minutes real time
local UPDATE_INTERVAL_SECONDS = 1.0
local ATMOSPHERE_NAME = "NeighborhoodMorningAtmosphere"
local FLOODLIGHT_NAME = "FloodlightBeam"
local MOSQUE_MODEL_NAME = "MasjidDarussalam"
local WARM_LIGHT_EVENING_START = 16.5
local WARM_LIGHT_MORNING_END = 6.2
local WARM_LIGHT_COLOR = Color3.fromRGB(255, 224, 168)
local WARM_LIGHT_STEP_ALPHA = 0.25
local DEFAULT_FLOODLIGHT_BRIGHTNESS = 2.0
local DEFAULT_MOSQUE_LIGHT_BRIGHTNESS = 1.2

type LightingKeyframe = {
	clockTime: number,
	brightness: number,
	ambient: Color3,
	outdoorAmbient: Color3,
	density: number,
	offset: number,
	haze: number,
}

type CachedLight = {
	light: Light,
	targetBrightness: number,
}

-- Bantul progression: sunrise -> warm morning -> late morning -> crisp tropical noon
local KEYFRAMES: { LightingKeyframe } = {
	{
		clockTime = 7.0,
		brightness = 1.75,
		ambient = Color3.fromRGB(108, 118, 126),
		outdoorAmbient = Color3.fromRGB(134, 148, 162),
		density = 0.34,
		offset = 0.14,
		haze = 1.85,
	},
	{
		clockTime = 9.25,
		brightness = 1.95,
		ambient = Color3.fromRGB(116, 126, 134),
		outdoorAmbient = Color3.fromRGB(146, 160, 172),
		density = 0.31,
		offset = 0.12,
		haze = 1.65,
	},
	{
		clockTime = 11.5,
		brightness = 2.15,
		ambient = Color3.fromRGB(122, 132, 140),
		outdoorAmbient = Color3.fromRGB(156, 168, 180),
		density = 0.29,
		offset = 0.1,
		haze = 1.45,
	},
	{
		clockTime = 13.5,
		brightness = 2.2,
		ambient = Color3.fromRGB(128, 134, 136),
		outdoorAmbient = Color3.fromRGB(164, 172, 176),
		density = 0.27,
		offset = 0.08,
		haze = 1.25,
	},
}

local AtmosphereService = {}

local heartbeatConn: RBXScriptConnection? = nil
local isLockedMorning = false
local isExternalClockActive = false
local lastSyncedClockHour: number? = nil
local elapsedInCycle = 0
local accumulatedDt = 0
local currentClockTime = LOCKED_CLOCK_TIME
local weatherBrightnessDelta = 0
local weatherFogEndFactor = 1.0
local baseFogEnd = if Lighting.FogEnd > 0 then Lighting.FogEnd else 100000
local floodlights: { CachedLight } = {}
local mosqueLights: { CachedLight } = {}

local function lerpNumber(a: number, b: number, alpha: number): number
	return a + (b - a) * alpha
end

local function cacheLight(list: { CachedLight }, light: Light, defaultBrightness: number): ()
	local target = if light.Brightness > 0 then light.Brightness else defaultBrightness
	table.insert(list, {
		light = light,
		targetBrightness = target,
	})
end

local function refreshLightCache(mapRoot: Folder?): ()
	table.clear(floodlights)
	table.clear(mosqueLights)

	local root: Instance = mapRoot or workspace
	for _, descendant in ipairs(root:GetDescendants()) do
		if descendant:IsA("SpotLight") and descendant.Name == FLOODLIGHT_NAME then
			cacheLight(floodlights, descendant, DEFAULT_FLOODLIGHT_BRIGHTNESS)
		elseif
			descendant:IsA("PointLight")
			and descendant:FindFirstAncestor(MOSQUE_MODEL_NAME) ~= nil
		then
			cacheLight(mosqueLights, descendant, DEFAULT_MOSQUE_LIGHT_BRIGHTNESS)
		end
	end
end

local function updateLightGroup(list: { CachedLight }, shouldEnable: boolean): ()
	for _, entry in ipairs(list) do
		local light = entry.light
		if light.Parent == nil then
			continue
		end

		if shouldEnable then
			if not light.Enabled then
				light.Color = WARM_LIGHT_COLOR
				light.Brightness = 0
				light.Enabled = true
			end
			local nextBrightness =
				lerpNumber(light.Brightness, entry.targetBrightness, WARM_LIGHT_STEP_ALPHA)
			if math.abs(nextBrightness - entry.targetBrightness) < 0.02 then
				light.Brightness = entry.targetBrightness
			else
				light.Brightness = nextBrightness
			end
		elseif light.Enabled then
			local nextBrightness = lerpNumber(light.Brightness, 0, WARM_LIGHT_STEP_ALPHA)
			if nextBrightness < 0.02 then
				light.Brightness = 0
				light.Enabled = false
			else
				light.Brightness = nextBrightness
			end
		end
	end
end

local function applyWarmLights(clockTime: number): ()
	local shouldEnable = clockTime >= WARM_LIGHT_EVENING_START
		or clockTime <= WARM_LIGHT_MORNING_END
	updateLightGroup(floodlights, shouldEnable)
	updateLightGroup(mosqueLights, shouldEnable)
end

local function computeCyclePhaseForClockTime(clockTime: number): number
	local span = MAX_CLOCK_TIME - MIN_CLOCK_TIME
	local normalized = math.clamp((clockTime - MIN_CLOCK_TIME) / span, 0, 1)
	local cosArg = math.clamp(1 - 2 * normalized, -1, 1)
	return (math.acos(cosArg) / (2 * math.pi)) * CYCLE_DURATION_SECONDS
end

local function getOrCreateAtmosphere(): Atmosphere
	local named = Lighting:FindFirstChild(ATMOSPHERE_NAME)
	if named and named:IsA("Atmosphere") then
		return named
	end
	local existing = Lighting:FindFirstChildOfClass("Atmosphere")
	if existing then
		return existing
	end
	local atm = Instance.new("Atmosphere")
	atm.Name = ATMOSPHERE_NAME
	atm.Color = Color3.fromRGB(202, 222, 240)
	atm.Decay = Color3.fromRGB(188, 206, 224)
	atm.Glare = 0.15
	atm.Parent = Lighting
	return atm
end

local function sampleKeyframeSegment(hour: number): (LightingKeyframe, LightingKeyframe, number)
	local count = #KEYFRAMES
	for i = 1, count - 1 do
		local fromKey = KEYFRAMES[i]
		local toKey = KEYFRAMES[i + 1]
		if hour <= toKey.clockTime or i == count - 1 then
			local span = toKey.clockTime - fromKey.clockTime
			local alpha = if span > 0
				then math.clamp((hour - fromKey.clockTime) / span, 0, 1)
				else 0
			return fromKey, toKey, alpha
		end
	end
	local last = KEYFRAMES[count]
	return last, last, 0
end

local function applyLightingForClockTime(clockTime: number): ()
	local clamped = math.clamp(clockTime, MIN_CLOCK_TIME, MAX_CLOCK_TIME)
	local fromKey, toKey, localAlpha = sampleKeyframeSegment(clamped)

	currentClockTime = clamped
	Lighting.ClockTime = clamped
	local baseBrightness = lerpNumber(fromKey.brightness, toKey.brightness, localAlpha)
	Lighting.Brightness = math.clamp(baseBrightness + weatherBrightnessDelta, 0.4, 3.0)
	Lighting.Ambient = fromKey.ambient:Lerp(toKey.ambient, localAlpha)
	Lighting.OutdoorAmbient = fromKey.outdoorAmbient:Lerp(toKey.outdoorAmbient, localAlpha)
	Lighting.FogEnd = math.max(baseFogEnd * weatherFogEndFactor, 50)

	local atm = getOrCreateAtmosphere()
	local densityDelta = math.clamp((1 - weatherFogEndFactor) * 0.25, -0.05, 0.2)
	atm.Density = math.clamp(
		lerpNumber(fromKey.density, toKey.density, localAlpha) + densityDelta,
		0.1,
		0.7
	)
	atm.Offset = lerpNumber(fromKey.offset, toKey.offset, localAlpha)
	atm.Haze = lerpNumber(fromKey.haze, toKey.haze, localAlpha)

	applyWarmLights(clamped)
end

local function readInitialWeatherModifier(): ()
	local servicesFolder = script.Parent
	local weatherInst = if servicesFolder ~= nil
		then servicesFolder:FindFirstChild("WeatherService")
		else nil
	if weatherInst == nil or not weatherInst:IsA("ModuleScript") then
		return
	end

	local okWeather, weatherMod = pcall(require, weatherInst)
	if not okWeather or type(weatherMod) ~= "table" then
		return
	end
	if type(weatherMod.getCurrentWeather) ~= "function" then
		return
	end

	local okId, weatherId = pcall(weatherMod.getCurrentWeather)
	if not okId or type(weatherId) ~= "string" then
		return
	end

	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local configInst = if shared ~= nil then shared:FindFirstChild("Config") else nil
	if configInst == nil or not configInst:IsA("ModuleScript") then
		return
	end

	local okConfig, configMod = pcall(require, configInst)
	if not okConfig or type(configMod) ~= "table" then
		return
	end
	local weatherCfg = configMod.WEATHER_CONFIG
	local stateCfg = if type(weatherCfg) == "table" and type(weatherCfg.states) == "table"
		then weatherCfg.states[weatherId]
		else nil
	if type(stateCfg) ~= "table" then
		return
	end
	if type(stateCfg.brightnessDelta) == "number" and type(stateCfg.fogEndFactor) == "number" then
		weatherBrightnessDelta = math.clamp(stateCfg.brightnessDelta, -1.5, 1.0)
		weatherFogEndFactor = math.clamp(stateCfg.fogEndFactor, 0.25, 2.0)
	end
end

local function clockTimeFromCycleElapsed(elapsed: number): number
	-- Cosine wave gently sweeps 7.0 -> 13.5 -> 7.0 with no jarring jump at the wrap point.
	local angle = (elapsed / CYCLE_DURATION_SECONDS) * 2 * math.pi
	local wave = (1 - math.cos(angle)) * 0.5
	return MIN_CLOCK_TIME + (MAX_CLOCK_TIME - MIN_CLOCK_TIME) * wave
end

function AtmosphereService.getClockTime(): number
	return currentClockTime
end

function AtmosphereService.setLockedMorning(locked: boolean): ()
	isLockedMorning = locked
	if locked then
		applyLightingForClockTime(LOCKED_CLOCK_TIME)
	elseif isExternalClockActive and lastSyncedClockHour ~= nil then
		applyLightingForClockTime(lastSyncedClockHour)
	else
		elapsedInCycle = computeCyclePhaseForClockTime(currentClockTime)
		accumulatedDt = 0
	end
end

function AtmosphereService.syncSchoolClock(clockHour: number): ()
	if clockHour ~= clockHour then
		return
	end
	isExternalClockActive = true
	lastSyncedClockHour = clockHour
	if isLockedMorning then
		applyLightingForClockTime(LOCKED_CLOCK_TIME)
		return
	end
	applyLightingForClockTime(clockHour)
	elapsedInCycle = computeCyclePhaseForClockTime(currentClockTime)
	accumulatedDt = 0
end

function AtmosphereService.setWeatherModifier(
	brightnessDelta: number,
	fogEndFactor: number
): ()
	if brightnessDelta ~= brightnessDelta or fogEndFactor ~= fogEndFactor then
		return
	end
	weatherBrightnessDelta = math.clamp(brightnessDelta, -1.5, 1.0)
	weatherFogEndFactor = math.clamp(fogEndFactor, 0.25, 2.0)
	applyLightingForClockTime(currentClockTime)
end

function AtmosphereService.start(mapRoot: Folder?): ()
	refreshLightCache(mapRoot)

	if heartbeatConn ~= nil then
		applyWarmLights(currentClockTime)
		return
	end

	readInitialWeatherModifier()
	accumulatedDt = 0
	if isLockedMorning then
		applyLightingForClockTime(LOCKED_CLOCK_TIME)
	elseif isExternalClockActive and lastSyncedClockHour ~= nil then
		applyLightingForClockTime(lastSyncedClockHour)
	else
		elapsedInCycle = computeCyclePhaseForClockTime(currentClockTime)
		applyLightingForClockTime(currentClockTime)
	end

	heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		if isLockedMorning or isExternalClockActive then
			return
		end
		accumulatedDt += dt
		if accumulatedDt < UPDATE_INTERVAL_SECONDS then
			return
		end
		elapsedInCycle = (elapsedInCycle + accumulatedDt) % CYCLE_DURATION_SECONDS
		accumulatedDt = 0
		applyLightingForClockTime(clockTimeFromCycleElapsed(elapsedInCycle))
	end)
end

function AtmosphereService.stop(): ()
	if heartbeatConn then
		heartbeatConn:Disconnect()
		heartbeatConn = nil
	end
	accumulatedDt = 0
	isExternalClockActive = false
	lastSyncedClockHour = nil
end

return AtmosphereService
