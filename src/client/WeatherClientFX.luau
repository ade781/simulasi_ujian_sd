--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local Types = require(Shared:WaitForChild("Types"))

local RemoteInvokeHelper = require(script.Parent:WaitForChild("RemoteInvokeHelper"))

export type WeatherChangedCallback = (state: Types.WeatherState) -> ()

export type WeatherFXOptions = {
	onWeatherChanged: WeatherChangedCallback?,
	invokeTimeoutSec: number?,
}

local UIv5 = SchoolPalette.UIv5

local RAIN_RATE_DRY = 0
local RAIN_RATE_GERIMIS = 18
local RAIN_RATE_HUJAN = 45
local RAIN_HEIGHT_OFFSET = 18
local RAIN_BOX_SIZE = Vector3.new(28, 0.5, 28)
local RAIN_PART_NAME = "WeatherRainAnchor"

local RAINBOW_FOLDER_NAME = "WeatherRainbowArc"
local RAINBOW_SPAN = 220
local RAINBOW_HEIGHT = 115
local RAINBOW_DISTANCE = 230
local RAINBOW_ARCH_CURVE = 88
local RAINBOW_BAND_WIDTH = 2.8
local RAINBOW_BAND_COLORS: { Color3 } = table.freeze({
	Color3.fromRGB(239, 68, 68),
	Color3.fromRGB(249, 115, 22),
	UIv5.WeatherCerah,
	Color3.fromRGB(34, 197, 94),
	UIv5.WeatherGerimis,
	UIv5.WeatherHujan,
	UIv5.WeatherPelangi,
})

local VALID_WEATHER_IDS: { [string]: boolean } = table.freeze({
	cerah = true,
	berawan = true,
	gerimis = true,
	hujan_ringan = true,
	pelangi = true,
})

local WeatherClientFX = {}

local initialized = false
local initToken = 0
local currentState: Types.WeatherState? = nil
local onWeatherChangedFn: WeatherChangedCallback? = nil

local weatherConn: RBXScriptConnection? = nil
local renderConn: RBXScriptConnection? = nil

local rainAnchor: Part? = nil
local rainEmitter: ParticleEmitter? = nil
local rainbowFolder: Folder? = nil
local rainbowBeams: { Beam } = {}
local rainbowLeftAnchor: Part? = nil
local rainbowRightAnchor: Part? = nil

local function makeHiddenAnchor(name: string, size: Vector3): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 1
	part.Parent = Workspace
	return part
end

local function ensureRainFX(): (Part, ParticleEmitter)
	if rainAnchor ~= nil and rainAnchor.Parent ~= nil and rainEmitter ~= nil then
		return rainAnchor, rainEmitter
	end

	local anchor = makeHiddenAnchor(RAIN_PART_NAME, RAIN_BOX_SIZE)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "RainDrops"
	emitter.Enabled = false
	emitter.Rate = RAIN_RATE_DRY
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.Orientation = Enum.ParticleOrientation.VelocityParallel
	emitter.Speed = NumberRange.new(30, 40)
	emitter.Lifetime = NumberRange.new(0.65, 0.95)
	emitter.Size = NumberSequence.new(0.08)
	emitter.Squash = NumberSequence.new(2.2)
	emitter.Color = ColorSequence.new(UIv5.WeatherGerimis, UIv5.WaterFoam)
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 0.8),
	})
	emitter.Acceleration = Vector3.new(1.5, -18, 0.8)
	emitter.SpreadAngle = Vector2.new(3, 3)
	emitter.LightInfluence = 0.4
	emitter.Parent = anchor

	rainAnchor = anchor
	rainEmitter = emitter
	return anchor, emitter
end

local function ensureRainbowFX(): ()
	if rainbowFolder ~= nil and rainbowFolder.Parent ~= nil then
		return
	end

	local folder = Instance.new("Folder")
	folder.Name = RAINBOW_FOLDER_NAME
	folder.Parent = Workspace

	local left = makeHiddenAnchor("RainbowLeftAnchor", Vector3.new(1, 1, 1))
	left.Parent = folder
	local right = makeHiddenAnchor("RainbowRightAnchor", Vector3.new(1, 1, 1))
	right.Parent = folder

	local beams: { Beam } = {}
	local bandCount = #RAINBOW_BAND_COLORS
	local transparencySeq = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.18, 0.78),
		NumberSequenceKeypoint.new(0.5, 0.68),
		NumberSequenceKeypoint.new(0.82, 0.78),
		NumberSequenceKeypoint.new(1, 1),
	})

	for idx, color in ipairs(RAINBOW_BAND_COLORS) do
		local verticalOffset = (bandCount - idx) * (RAINBOW_BAND_WIDTH * 0.88)
		local att0 = Instance.new("Attachment")
		att0.Name = "BandStart_" .. tostring(idx)
		att0.CFrame = CFrame.fromMatrix(
			Vector3.new(0, verticalOffset, 0),
			Vector3.new(0, 1, 0),
			Vector3.new(0, 0, 1)
		)
		att0.Parent = left

		local att1 = Instance.new("Attachment")
		att1.Name = "BandEnd_" .. tostring(idx)
		att1.CFrame = CFrame.fromMatrix(
			Vector3.new(0, verticalOffset, 0),
			Vector3.new(0, -1, 0),
			Vector3.new(0, 0, 1)
		)
		att1.Parent = right

		local beam = Instance.new("Beam")
		beam.Name = "RainbowBand_" .. tostring(idx)
		beam.Attachment0 = att0
		beam.Attachment1 = att1
		beam.Color = ColorSequence.new(color)
		beam.Transparency = transparencySeq
		beam.Width0 = RAINBOW_BAND_WIDTH
		beam.Width1 = RAINBOW_BAND_WIDTH
		beam.CurveSize0 = RAINBOW_ARCH_CURVE + verticalOffset * 0.35
		beam.CurveSize1 = RAINBOW_ARCH_CURVE + verticalOffset * 0.35
		beam.Segments = 20
		beam.LightInfluence = 0
		beam.LightEmission = 0.25
		beam.FaceCamera = true
		beam.Enabled = false
		beam.Parent = folder

		table.insert(beams, beam)
	end

	rainbowFolder = folder
	rainbowLeftAnchor = left
	rainbowRightAnchor = right
	rainbowBeams = beams
end

local function positionRainbowInSky(): ()
	if rainbowLeftAnchor == nil or rainbowRightAnchor == nil then
		return
	end

	local cam = Workspace.CurrentCamera
	local origin = if cam ~= nil then cam.CFrame.Position else Vector3.zero
	local center = Vector3.new(
		origin.X + RAINBOW_DISTANCE * 0.72,
		RAINBOW_HEIGHT,
		origin.Z - RAINBOW_DISTANCE * 0.7
	)
	local halfSpan = RAINBOW_SPAN * 0.5
	local dir = Vector3.new(0.7, 0, 0.71).Unit

	rainbowLeftAnchor.CFrame = CFrame.new(center - dir * halfSpan)
	rainbowRightAnchor.CFrame = CFrame.new(center + dir * halfSpan)
end

local function setRainbowVisible(visible: boolean): ()
	if visible then
		ensureRainbowFX()
		positionRainbowInSky()
	end
	for _, beam in ipairs(rainbowBeams) do
		if beam.Parent ~= nil then
			beam.Enabled = visible
		end
	end
end

local function stopRainFollow(): ()
	if renderConn ~= nil then
		renderConn:Disconnect()
		renderConn = nil
	end
end

local function startRainFollow(): ()
	if renderConn ~= nil then
		return
	end
	renderConn = RunService.RenderStepped:Connect(function()
		local anchor = rainAnchor
		local cam = Workspace.CurrentCamera
		if anchor == nil or anchor.Parent == nil or cam == nil then
			return
		end
		anchor.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, RAIN_HEIGHT_OFFSET, 0))
	end)
end

local function isValidWeatherState(raw: any): boolean
	return type(raw) == "table" and type(raw.id) == "string" and VALID_WEATHER_IDS[raw.id] == true
end

local function applyWeatherState(state: Types.WeatherState): ()
	currentState = state

	local anchor, emitter = ensureRainFX()
	if state.id == "gerimis" then
		emitter.Rate = RAIN_RATE_GERIMIS
		emitter.Speed = NumberRange.new(28, 36)
		emitter.Color = ColorSequence.new(UIv5.WeatherGerimis, UIv5.WaterFoam)
		emitter.Enabled = true
		local cam = Workspace.CurrentCamera
		if cam ~= nil then
			anchor.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, RAIN_HEIGHT_OFFSET, 0))
		end
		startRainFollow()
	elseif state.id == "hujan_ringan" then
		emitter.Rate = RAIN_RATE_HUJAN
		emitter.Speed = NumberRange.new(38, 48)
		emitter.Color = ColorSequence.new(UIv5.WeatherHujan, UIv5.WeatherGerimis)
		emitter.Enabled = true
		local cam = Workspace.CurrentCamera
		if cam ~= nil then
			anchor.CFrame = CFrame.new(cam.CFrame.Position + Vector3.new(0, RAIN_HEIGHT_OFFSET, 0))
		end
		startRainFollow()
	else
		emitter.Rate = RAIN_RATE_DRY
		emitter.Enabled = false
		stopRainFollow()
	end

	setRainbowVisible(state.id == "pelangi")

	local cb = onWeatherChangedFn
	if cb ~= nil then
		pcall(cb, state)
	end
end

function WeatherClientFX.getCurrentState(): Types.WeatherState?
	return currentState
end

function WeatherClientFX.stop(): ()
	initToken += 1
	initialized = false
	onWeatherChangedFn = nil

	if weatherConn ~= nil then
		weatherConn:Disconnect()
		weatherConn = nil
	end
	stopRainFollow()

	if rainEmitter ~= nil then
		rainEmitter.Rate = RAIN_RATE_DRY
		rainEmitter.Enabled = false
		rainEmitter = nil
	end
	if rainAnchor ~= nil then
		rainAnchor:Destroy()
		rainAnchor = nil
	end
	if rainbowFolder ~= nil then
		rainbowFolder:Destroy()
		rainbowFolder = nil
	end
	table.clear(rainbowBeams)
	rainbowLeftAnchor = nil
	rainbowRightAnchor = nil
	currentState = nil
end

function WeatherClientFX.init(remotes: any, opts: WeatherFXOptions?): ()
	if initialized then
		WeatherClientFX.stop()
	end
	initialized = true
	initToken += 1
	local myToken = initToken

	if type(opts) == "table" and type(opts.onWeatherChanged) == "function" then
		onWeatherChangedFn = opts.onWeatherChanged
	else
		onWeatherChangedFn = nil
	end

	local timeoutSec = if type(opts) == "table" and type(opts.invokeTimeoutSec) == "number"
		then opts.invokeTimeoutSec
		else 8

	ensureRainFX()

	if type(remotes) == "table" and remotes.WeatherChanged ~= nil then
		weatherConn = remotes.WeatherChanged.OnClientEvent:Connect(function(payload: any)
			if not initialized or myToken ~= initToken then
				return
			end
			if isValidWeatherState(payload) then
				applyWeatherState(payload :: Types.WeatherState)
			end
		end)
	end

	if type(remotes) == "table" and remotes.GetWeatherState ~= nil then
		task.spawn(function()
			local ok, result = RemoteInvokeHelper.invokeWithTimeout(
				remotes.GetWeatherState,
				timeoutSec
			)
			if not initialized or myToken ~= initToken then
				return
			end
			if ok and isValidWeatherState(result) then
				applyWeatherState(result :: Types.WeatherState)
			end
		end)
	end
end

return WeatherClientFX
