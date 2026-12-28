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
