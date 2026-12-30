--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local FarmVisualService = {}

export type PlotStatus = "empty" | "growing" | "ready"

export type ServiceDeps = {
	mapRoot: Instance?,
	markerParent: Instance?,
}

local STUDS_PER_METER = Config.STUDS_PER_METER
local FOLDER_NAME = "FarmPlotVisuals"
local MAX_PLOTS = 6
local ROW_COUNT = 3
local COLS_PER_ROW = 2

local DEFAULT_CENTER_M = Vector3.new(12.5, 0.43, 30.2)
local DEFAULT_WIDTH_M = 6.0
local DEFAULT_DEPTH_M = 4.0

-- Matches SchoolGardenBuilder raised bed dimensions so markers rest flush on row mounds.
local BORDER_THICK_M = 0.22
local SOIL_H_M = 0.26
local ROW_H_M = 0.18
local ROW_GAP_M = 1.02
local MARKER_SIZE_M = 0.35

local STATUS_HEIGHT_M: { [PlotStatus]: number } = table.freeze({
	empty = 0.14,
	growing = 0.26,
	ready = MARKER_SIZE_M,
})

local markerFolder: Folder? = nil
local markers: { [number]: Part } = {}
local basePositions: { [number]: Vector3 } = {}

local function getGardenBounds(): (Vector3, number, number)
	local landmarks = Config.V6_LANDMARKS
	local cfg = if landmarks then landmarks.kebun_sekolah else nil
	if cfg then
		return Vector3.new(cfg.x, cfg.y, cfg.z), cfg.w, cfg.d
	end
	return DEFAULT_CENTER_M, DEFAULT_WIDTH_M, DEFAULT_DEPTH_M
end

local function resolvePlotCount(): number
	local farmCfg = Config.FARM_CONFIG
	local raw = if farmCfg then farmCfg.plotCount else MAX_PLOTS
	if type(raw) ~= "number" or raw < 1 then
		return MAX_PLOTS
	end
	return math.min(MAX_PLOTS, math.floor(raw))
end

local function resolveParent(deps: ServiceDeps?): Instance
	if deps ~= nil then
		if deps.markerParent ~= nil then
			return deps.markerParent
		end
		if deps.mapRoot ~= nil then
			return deps.mapRoot
		end
	end
	local mapRoot = Workspace:FindFirstChild("SDNCimponMap")
	if mapRoot ~= nil then
		return mapRoot
	end
	return Workspace
end

local function getStatusStyle(status: PlotStatus): (Color3, Enum.Material, number)
	if status == "ready" then
		return SchoolPalette.UIv6.CropReady, SchoolPalette.Materials.Grass, STATUS_HEIGHT_M.ready
	elseif status == "growing" then
		return SchoolPalette.UIv6.CropGrow, SchoolPalette.Materials.Grass, STATUS_HEIGHT_M.growing
	end
	return SchoolPalette.UIv6.SoilDry, SchoolPalette.Materials.Earth, STATUS_HEIGHT_M.empty
end

local function applyStatus(part: Part, basePos: Vector3, status: PlotStatus): ()
	local color, material, heightM = getStatusStyle(status)
	local sizeXY = MARKER_SIZE_M * STUDS_PER_METER
	local sizeY = heightM * STUDS_PER_METER

	part.Color = color
	part.Material = material
	part.Size = Vector3.new(sizeXY, sizeY, sizeXY)
	part.CFrame = CFrame.new(basePos.X, basePos.Y + sizeY * 0.5, basePos.Z)
	part:SetAttribute("PlotStatus", status)
end

local function computePlotBasePosition(
	plotIndex: number,
	centerM: Vector3,
	widthM: number,
	depthM: number
): Vector3
	local row = math.floor((plotIndex - 1) / COLS_PER_ROW) + 1
	local col = ((plotIndex - 1) % COLS_PER_ROW) + 1
	local innerX = widthM / 2 - BORDER_THICK_M
	local rowHalfLen = math.max(0.5, innerX - 0.43)
	local colOffsetM = rowHalfLen * 0.5
	local localX = if col == 1 then -colOffsetM else colOffsetM

	local rowCenter = (ROW_COUNT + 1) / 2
	local maxRowZ = math.max(0, depthM / 2 - BORDER_THICK_M - MARKER_SIZE_M)
	local localZ = math.clamp((row - rowCenter) * ROW_GAP_M, -maxRowZ, maxRowZ)
	local topYM = centerM.Y + SOIL_H_M + ROW_H_M

	return Vector3.new(
		(centerM.X + localX) * STUDS_PER_METER,
		topYM * STUDS_PER_METER,
		(centerM.Z + localZ) * STUDS_PER_METER
	)
end

function FarmVisualService.stop(): ()
	if markerFolder ~= nil then
		markerFolder:Destroy()
		markerFolder = nil
	end
	table.clear(markers)
	table.clear(basePositions)
end

function FarmVisualService.start(deps: ServiceDeps?): ()
	FarmVisualService.stop()

	local parent = resolveParent(deps)
	local existing = parent:FindFirstChild(FOLDER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = parent
	markerFolder = folder

	local centerM, widthM, depthM = getGardenBounds()
	local plotCount = resolvePlotCount()

	for i = 1, plotCount do
		local basePos = computePlotBasePosition(i, centerM, widthM, depthM)
		local part = Instance.new("Part")
		part.Name = "FarmPlotMarker" .. tostring(i)
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part:SetAttribute("PlotIndex", i)

		applyStatus(part, basePos, "empty")
		part.Parent = folder

		markers[i] = part
		basePositions[i] = basePos
	end
end

function FarmVisualService.updatePlotVisual(plotIndex: number, status: PlotStatus): boolean
	if
		type(plotIndex) ~= "number"
		or plotIndex < 1
		or plotIndex > MAX_PLOTS
		or math.floor(plotIndex) ~= plotIndex
	then
		return false
	end
	if status ~= "empty" and status ~= "growing" and status ~= "ready" then
		return false
	end

	local part = markers[plotIndex]
	local basePos = basePositions[plotIndex]
	if part == nil or basePos == nil or part.Parent == nil then
		return false
	end

	applyStatus(part, basePos, status)
	return true
end

return FarmVisualService
