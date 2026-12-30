--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Types = require(Shared:WaitForChild("Types"))

export type WeatherChangedCallback = (state: Types.WeatherState) -> ()

export type WeatherServiceDeps = {
	remotes: Remotes.RemoteSet?,
	weatherChangedRemote: RemoteEvent?,
	npcLifeService: any?,
	atmosphereService: any?,
}

local WEATHER_CONFIG = Config.WEATHER_CONFIG
local CYCLE: { Types.WeatherId } = WEATHER_CONFIG.cycle
local STATES = WEATHER_CONFIG.states
local STATE_DURATIONS = WEATHER_CONFIG.stateDurations
local DEFAULT_DURATION_SECONDS = WEATHER_CONFIG.phaseDurationSec
local UPDATE_INTERVAL_SECONDS = 1.0

assert(#CYCLE > 0, "Config.WEATHER_CONFIG.cycle must contain at least one weather state")

local function getDurationForWeather(weatherId: Types.WeatherId): number
	local raw = (STATE_DURATIONS :: any)[weatherId]
	if type(raw) == "number" and raw > 0 and raw == raw and raw < math.huge then
		return raw
	end
	return DEFAULT_DURATION_SECONDS
end

local function findCycleIndex(weatherId: Types.WeatherId): number?
	for index, id in ipairs(CYCLE) do
		if id == weatherId then
			return index
		end
	end
	return nil
end

local WeatherService = {}

local heartbeatConn: RBXScriptConnection? = nil
local currentCycleIndex = 1
local stateStartedAt = os.time()
local stateEndsAt = stateStartedAt + getDurationForWeather(CYCLE[1])
local elapsedInState = 0
local updateAccumulator = 0

local nextListenerId = 0
local listeners: { [number]: WeatherChangedCallback } = {}

local cachedWeatherRemote: RemoteEvent? = nil
local cachedNpcLife: any = nil
local npcLifeLookupDone = false
local cachedAtmosphere: any = nil
local atmosphereLookupDone = false

local function resolveSibling(moduleName: string): any?
	local servicesFolder = script.Parent
	if servicesFolder == nil then
		return nil
	end
	local inst = servicesFolder:FindFirstChild(moduleName)
	if inst == nil or not inst:IsA("ModuleScript") then
		return nil
	end
	local ok, mod = pcall(require, inst)
	if ok and type(mod) == "table" then
		return mod
	end
	return nil
end

local function getWeatherRemote(): RemoteEvent?
	if cachedWeatherRemote ~= nil and cachedWeatherRemote.Parent ~= nil then
		return cachedWeatherRemote
	end

	local folder = ReplicatedStorage:FindFirstChild(Remotes.FOLDER_NAME)
	if folder ~= nil then
		local existing = folder:FindFirstChild(Remotes.NAMES.WeatherChanged)
		if existing ~= nil and existing:IsA("RemoteEvent") then
			cachedWeatherRemote = existing
			return existing
		end
	end

	return nil
end

local function notifyNpcLife(weatherId: Types.WeatherId, isRaining: boolean): ()
	if not npcLifeLookupDone then
		npcLifeLookupDone = true
		cachedNpcLife = resolveSibling("NpcLifeService")
	end

	if cachedNpcLife ~= nil and type(cachedNpcLife.setWeather) == "function" then
		local ok, err = pcall(cachedNpcLife.setWeather, weatherId, isRaining)
		if not ok then
			warn(`[WeatherService] NpcLifeService.setWeather failed: {tostring(err)}`)
		end
	end
end

local function notifyAtmosphere(brightnessDelta: number, fogEndFactor: number): ()
	if not atmosphereLookupDone then
		atmosphereLookupDone = true
		cachedAtmosphere = resolveSibling("AtmosphereService")
	end

	if
		cachedAtmosphere ~= nil
		and type(cachedAtmosphere.setWeatherModifier) == "function"
	then
		local ok, err = pcall(
			cachedAtmosphere.setWeatherModifier,
			brightnessDelta,
			fogEndFactor
		)
		if not ok then
			warn(
				`[WeatherService] AtmosphereService.setWeatherModifier failed: {tostring(err)}`
			)
		end
	end
end

local function notifyNewspaperWeather(weatherId: string): ()
	local svc = resolveSibling("NewspaperService")
	if svc ~= nil and type(svc.onWeatherChanged) == "function" then
		local ok, err = pcall(svc.onWeatherChanged, weatherId)
		if not ok then
			warn(`[WeatherService] NewspaperService.onWeatherChanged failed: {tostring(err)}`)
		end
	end
end

local function notifyVillageDramaWeather(weatherId: string): ()
	local svc = resolveSibling("VillageDramaService")
	if svc ~= nil and type(svc.onWeatherChanged) == "function" then
		local ok, err = pcall(svc.onWeatherChanged, weatherId)
		if not ok then
			warn(
				`[WeatherService] VillageDramaService.onWeatherChanged failed: {tostring(err)}`
			)
		end
	end
end

local function buildStateSnapshot(): Types.WeatherState
	local weatherId = CYCLE[currentCycleIndex]
	local cfg = STATES[weatherId]
	return {
		id = weatherId,
		label = cfg.label,
		isRaining = cfg.isRaining,
		startedAt = stateStartedAt,
		endsAt = stateEndsAt,
		fishingRareBonus = cfg.fishingRareBonus,
		cycleIndex = currentCycleIndex,
	}
end

local function notifyListeners(state: Types.WeatherState): ()
	local snapshot: { WeatherChangedCallback } = {}
	for _, callback in pairs(listeners) do
		table.insert(snapshot, callback)
	end
	for _, callback in ipairs(snapshot) do
		local ok, err = pcall(callback, state)
		if not ok then
			warn(`[WeatherService] onWeatherChanged listener error: {tostring(err)}`)
		end
	end
end

local function broadcastState(state: Types.WeatherState): ()
	local remote = getWeatherRemote()
	if remote ~= nil then
		local ok, err = pcall(remote.FireAllClients, remote, state)
		if not ok then
			warn(`[WeatherService] WeatherChanged:FireAllClients failed: {tostring(err)}`)
		end
	end
end

local function applyWeatherEffects(state: Types.WeatherState, fireListeners: boolean): ()
	local cfg = STATES[state.id]
	notifyNpcLife(state.id, state.isRaining)
	notifyAtmosphere(cfg.brightnessDelta, cfg.fogEndFactor)
	if fireListeners then
		notifyNewspaperWeather(state.id)
		notifyVillageDramaWeather(state.id)
		notifyListeners(state)
	end
	broadcastState(state)
end

local function resetStateTimer(weatherId: Types.WeatherId): ()
	elapsedInState = 0
	updateAccumulator = 0
	local now = os.time()
	stateStartedAt = now
	stateEndsAt = now + getDurationForWeather(weatherId)
end

function WeatherService.getCurrentWeather(): Types.WeatherId
	return CYCLE[currentCycleIndex]
end

function WeatherService.getState(): Types.WeatherState
	return buildStateSnapshot()
end

function WeatherService.isRaining(): boolean
	local cfg = STATES[CYCLE[currentCycleIndex]]
	return cfg ~= nil and cfg.isRaining == true
end

function WeatherService.getWarmFoodBonusMult(): number
	if WeatherService.isRaining() then
		return Config.KITCHEN_CONFIG.rainWarmBonusMult
	end
	return 1.0
end

function WeatherService.onWeatherChanged(cb: WeatherChangedCallback): () -> ()
	nextListenerId += 1
	local listenerId = nextListenerId
	listeners[listenerId] = cb

	local disconnected = false
	return function()
		if disconnected then
			return
		end
		disconnected = true
		listeners[listenerId] = nil
	end
end

function WeatherService.setWeather(weatherId: Types.WeatherId): boolean
	if type(weatherId) ~= "string" then
		return false
	end
	local idx = findCycleIndex(weatherId)
	if idx == nil or STATES[weatherId] == nil then
		return false
	end

	currentCycleIndex = idx
	resetStateTimer(weatherId)
	applyWeatherEffects(buildStateSnapshot(), true)
	return true
end

function WeatherService.start(deps: WeatherServiceDeps?): ()
	if type(deps) == "table" then
		if deps.weatherChangedRemote ~= nil then
			cachedWeatherRemote = deps.weatherChangedRemote
		elseif deps.remotes ~= nil and deps.remotes.WeatherChanged ~= nil then
			cachedWeatherRemote = deps.remotes.WeatherChanged
		end
		if type(deps.npcLifeService) == "table" then
			cachedNpcLife = deps.npcLifeService
			npcLifeLookupDone = true
		end
		if type(deps.atmosphereService) == "table" then
			cachedAtmosphere = deps.atmosphereService
			atmosphereLookupDone = true
		end
	end

	if heartbeatConn ~= nil then
		return
	end

	resetStateTimer(CYCLE[currentCycleIndex])
	applyWeatherEffects(buildStateSnapshot(), false)

	heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		updateAccumulator += dt
		if updateAccumulator < UPDATE_INTERVAL_SECONDS then
			return
		end

		local step = updateAccumulator
		updateAccumulator = 0
		elapsedInState += step

		local currentDuration = getDurationForWeather(CYCLE[currentCycleIndex])
		if elapsedInState >= currentDuration then
			currentCycleIndex = (currentCycleIndex % #CYCLE) + 1
			resetStateTimer(CYCLE[currentCycleIndex])
			applyWeatherEffects(buildStateSnapshot(), true)
		end
	end)
end

function WeatherService.stop(): ()
	if heartbeatConn ~= nil then
		heartbeatConn:Disconnect()
		heartbeatConn = nil
	end
	updateAccumulator = 0
	elapsedInState = 0
end

return WeatherService
