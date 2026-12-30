--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))

local MapUtils = require(script.MapUtils)
local SchoolBuilder = require(script.SchoolBuilder)
local ExteriorBuilder = require(script.ExteriorBuilder)
local NeighborhoodBuilder = require(script.NeighborhoodBuilder)
local InteriorBuilder = require(script.InteriorBuilder)
local PropBuilder = require(script.PropBuilder)
local VehicleBuilder = require(script.VehicleBuilder)
local ExpansionBuilder = require(script.ExpansionBuilder)
local HorizonBuilder = require(script.HorizonBuilder)

local MapBuilder = {}

local function runOptionalModule(
	parentFolder: Folder,
	moduleName: string,
	folderName: string,
	data: any
)
	if parentFolder:FindFirstChild(folderName) ~= nil then
		return
	end
	local mod = script:FindFirstChild(moduleName)
	if not mod or not mod:IsA("ModuleScript") then
		return
	end
	local ok, builder = pcall(require, mod)
	if not ok or type(builder) ~= "table" or type(builder.build) ~= "function" then
		warn("[MapBuilder] Failed to load " .. moduleName .. ": " .. tostring(builder))
		return
	end
	local folder = MapUtils.ensureFolder(parentFolder, folderName)
	local okBuild, err = pcall(builder.build, folder, data)
	if not okBuild then
		warn("[MapBuilder] Failed to build " .. moduleName .. ": " .. tostring(err))
	end
end

function MapBuilder.buildAll(forceRebuild: boolean?): Folder
	local existing = Workspace:FindFirstChild("SDNCimponMap")
	if existing and existing:IsA("Folder") then
		if not forceRebuild then
			return existing
		end
		existing:Destroy()
	end

	-- Remove default Baseplate if present so our 1:1 terrain/courtyard shines cleanly
	local baseplate = Workspace:FindFirstChild("Baseplate")
	if baseplate and baseplate:IsA("BasePart") then
		baseplate.Transparency = 1
		baseplate.CanCollide = false
	end

	local mapDataFolder = ReplicatedStorage:WaitForChild("MapData")
	local denahModule = mapDataFolder:WaitForChild("sdn_cimpon_denah")
	local denah = require(denahModule)

	local root = Instance.new("Folder")
	root.Name = "SDNCimponMap"
	root:SetAttribute("MapVersion", Config.MAP_VERSION or "v6")

	local schoolFolder = MapUtils.ensureFolder(root, "SchoolBuildings")
	local exteriorFolder = MapUtils.ensureFolder(root, "CourtyardAndGate")
	local neighborhoodFolder = MapUtils.ensureFolder(root, "Neighborhood")
	local interiorFolder = MapUtils.ensureFolder(root, "Interiors")
	local propsFolder = MapUtils.ensureFolder(root, "Props")
	local vehiclesFolder = MapUtils.ensureFolder(root, "Vehicles")

	-- Build chunks safely outside Workspace then parent root
	NeighborhoodBuilder.build(neighborhoodFolder, denah)
	ExteriorBuilder.build(exteriorFolder, denah)
	SchoolBuilder.build(schoolFolder, denah)
	InteriorBuilder.build(interiorFolder, denah)
	PropBuilder.build(propsFolder, denah)
	runOptionalModule(root, "CeremonyBuilder", "CeremonyProps", denah)
	runOptionalModule(root, "CanteenBuilder", "CanteenRichProps", denah)
	runOptionalModule(root, "ActivityPropsBuilder", "ActivitySlotProps", denah)
	runOptionalModule(root, "TournamentBoardBuilder", "TournamentBoardProps", denah)
	runOptionalModule(root, "LockerRoomBuilder", "StudentLockerProps", denah)
	runOptionalModule(root, "FishingSpotBuilder", "FishingSpotProps", denah)
	runOptionalModule(root, "ClubCornerBuilder", "ClubCornerProps", denah)
	runOptionalModule(root, "ExpansionRoadsV6", "ExpansionRoadsV6Props", denah)
	runOptionalModule(root, "VillageHallBuilder", "VillageHallProps", denah)
	runOptionalModule(root, "PlaygroundBuilder", "PlaygroundProps", denah)
	runOptionalModule(root, "BigRiceFieldBuilder", "BigRiceFieldProps", denah)
	runOptionalModule(root, "SchoolGardenBuilder", "SchoolGardenProps", denah)
	runOptionalModule(root, "KoperasiBoothBuilder", "KoperasiBoothProps", denah)
	VehicleBuilder.build(vehiclesFolder, denah)

	if Config.EXPANSION_ENABLED then
		local expandedModule = mapDataFolder:FindFirstChild("dusun_cimpon_expanded")
		if expandedModule and expandedModule:IsA("ModuleScript") then
			local expandedDenah = require(expandedModule)
			local expansionFolder = MapUtils.ensureFolder(root, "DusunCimponExpansion")
			ExpansionBuilder.build(expansionFolder, expandedDenah)
		end
	end

	local horizonFolder = MapUtils.ensureFolder(root, "Horizon")
	HorizonBuilder.build(horizonFolder, denah)

	root.Parent = Workspace
	return root
end

return MapBuilder
