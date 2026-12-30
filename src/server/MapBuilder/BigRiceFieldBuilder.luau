--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local MapUtils = require(script.Parent.MapUtils)

local BigRiceFieldBuilder = {}

local STUDS_PER_METER = Config.STUDS_PER_METER
local FOLDER_NAME = "BigRiceField"
local MODEL_NAME = "BigRiceFieldModel"
local GUBUK_PROMPT_NAME = "BigRiceFieldPrompt"
local PLOT_PROMPT_NAME = "SawahPlotPrompt"
local TAG_INTERACTIVE = "CimponInteractive"

local DEFAULT_CENTER_M = Vector3.new(150.0, 0.15, 76.0)
local DEFAULT_W_M = 36.0
local DEFAULT_D_M = 32.0

local PERIM_BUND_W_M = 0.80
local CROSS_BUND_HALF_M = 1.10
local DITCH_Z_START_M = 14.30
local DITCH_Z_END_M = 15.65

local SIGN_TITLE = "Sawah Besar Dusun Cimpon"
local HIGHLIGHT_COLOR_HEX = "#4338CA"

local function getLandmarkSpec(): (Vector3, number, number)
	local landmarks = Config.V6_LANDMARKS
	if landmarks and landmarks.sawah_besar then
		local lm = landmarks.sawah_besar
		return Vector3.new(lm.x, lm.y, lm.z), lm.w, lm.d
	end
	return DEFAULT_CENTER_M, DEFAULT_W_M, DEFAULT_D_M
end

local function makeBoxLocal(
	parent: Instance,
	name: string,
	centerM: Vector3,
	x1: number,
	z1: number,
	x2: number,
	z2: number,
	baseY: number,
	heightM: number,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean,
	transparency: number?,
	castShadow: boolean?
): Part
	local sx = math.abs(x2 - x1) * STUDS_PER_METER
	local sz = math.abs(z2 - z1) * STUDS_PER_METER
	local sy = heightM * STUDS_PER_METER
	local cx = (centerM.X + (x1 + x2) / 2) * STUDS_PER_METER
	local cz = (centerM.Z + (z1 + z2) / 2) * STUDS_PER_METER
	local cy = (centerM.Y + baseY + heightM / 2) * STUDS_PER_METER
	return MapUtils.makePart(
		parent,
		name,
		Vector3.new(sx, sy, sz),
		CFrame.new(cx, cy, cz),
		color,
		material,
		canCollide,
		transparency,
		castShadow
	)
end

local function makeCylinderLocal(
	parent: Instance,
	name: string,
	centerM: Vector3,
	lx: number,
	lz: number,
	baseY: number,
	heightM: number,
	diameterM: number,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean,
	castShadow: boolean
): Part
	local diam = diameterM * STUDS_PER_METER
	local h = heightM * STUDS_PER_METER
	local cx = (centerM.X + lx) * STUDS_PER_METER
	local cz = (centerM.Z + lz) * STUDS_PER_METER
	local cy = (centerM.Y + baseY + heightM / 2) * STUDS_PER_METER
	local p = MapUtils.makePart(
		parent,
		name,
		Vector3.new(h, diam, diam),
		CFrame.new(cx, cy, cz) * CFrame.Angles(0, 0, math.pi / 2),
		color,
		material,
		canCollide,
		0,
		castShadow
	)
	p.Shape = Enum.PartType.Cylinder
	return p
end

local function buildSignGui(board: Part): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = "BigRiceFieldSignGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 70
	gui.LightInfluence = 0.25
	gui.AlwaysOnTop = false
	gui.Parent = board

	local frame = Instance.new("Frame")
	frame.Name = "Card"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = SchoolPalette.UIv4.CreamCard
	frame.BorderSizePixel = 0
	frame.Parent = gui

	local bar = Instance.new("Frame")
	bar.Name = "AccentBar"
	bar.Size = UDim2.fromScale(1, 0.18)
	bar.BackgroundColor3 = SchoolPalette.UIv6.KoperasiTeal
	bar.BorderSizePixel = 0
	bar.Parent = frame

	local label = Instance.new("TextLabel")
	label.Name = "TitleLabel"
	label.Size = UDim2.fromScale(0.92, 0.70)
	label.Position = UDim2.fromScale(0.04, 0.22)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.Text = SIGN_TITLE
	label.TextColor3 = SchoolPalette.UIv4.SlateText
	label.TextScaled = true
	label.TextWrapped = true
	label.Parent = frame

	return gui
end

-- Builds Hamparan Sawah Besar & Gubuk Sawah (23 Parts, 36 x 32 m footprint, facing South road).
function BigRiceFieldBuilder.build(mapRoot: Folder): Folder?
	local existing = mapRoot:FindFirstChild(FOLDER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME

	local model = Instance.new("Model")
	model.Name = MODEL_NAME
	model:SetAttribute("BigRiceField", true)
	model:SetAttribute("InteractiveKind", "sawah_besar")
	model:SetAttribute("HighlightColorHex", HIGHLIGHT_COLOR_HEX)
	model:SetAttribute("LandmarkInfo", SIGN_TITLE)
	model.Parent = folder

	local centerM, widthM, depthM = getLandmarkSpec()
	local hw = widthM / 2
	local hd = depthM / 2
	local innerX = hw - PERIM_BUND_W_M
	local northInnerZ = -hd + PERIM_BUND_W_M

	-- Parts 1-4: 4 tiered rice paddy plots (green & mud slabs grounded at local Y=0)
	makeBoxLocal(
		model,
		"PlotNW",
		centerM,
		-innerX,
		northInnerZ,
		-CROSS_BUND_HALF_M,
		-CROSS_BUND_HALF_M,
		0,
		0.28,
		SchoolPalette.Surroundings.SawahGreenDeep,
		SchoolPalette.Materials.Grass,
		true,
		0,
		false
	)
	makeBoxLocal(
		model,
		"PlotNE",
		centerM,
		CROSS_BUND_HALF_M,
		northInnerZ,
		innerX,
		-CROSS_BUND_HALF_M,
		0,
		0.24,
		SchoolPalette.UIv6.CropReady,
		SchoolPalette.Materials.Grass,
		true,
		0,
		false
	)
	local mainPlot = makeBoxLocal(
		model,
		"PlotSW",
		centerM,
		-innerX,
		CROSS_BUND_HALF_M,
		-CROSS_BUND_HALF_M,
		DITCH_Z_START_M,
		0,
		0.18,
		SchoolPalette.UIv6.SoilWet,
		SchoolPalette.Materials.Earth,
		true,
		0,
		false
	)
	makeBoxLocal(
		model,
		"PlotSE",
		centerM,
		CROSS_BUND_HALF_M,
		CROSS_BUND_HALF_M,
		innerX,
		DITCH_Z_START_M,
		0,
		0.21,
		SchoolPalette.UIv6.CropGrow,
		SchoolPalette.Materials.Grass,
		true,
		0,
		false
	)

	-- Parts 5-6: Cross bund / pematang walkways (2 cm offset avoids intersection z-fighting)
	makeBoxLocal(
		model,
		"BundNS",
		centerM,
		-CROSS_BUND_HALF_M,
		northInnerZ,
		CROSS_BUND_HALF_M,
		hd,
		0,
		0.37,
		SchoolPalette.UIv6.SoilDry,
		SchoolPalette.Materials.Earth,
		true,
		0,
		false
	)
	makeBoxLocal(
		model,
		"BundEW",
		centerM,
		-innerX,
		-CROSS_BUND_HALF_M,
		innerX,
		CROSS_BUND_HALF_M,
		0,
		0.35,
		SchoolPalette.UIv6.SoilDry,
		SchoolPalette.Materials.Earth,
		true,
		0,
		false
	)

	-- Parts 7-9: Outer earthen perimeter dikes framing north, west, and east sides
	makeBoxLocal(
		model,
		"BundNorth",
		centerM,
		-hw,
		-hd,
		hw,
		northInnerZ,
		0,
		0.32,
		SchoolPalette.UIv6.SoilDry,
		SchoolPalette.Materials.Earth,
		true,
		0,
		false
	)
	makeBoxLocal(
		model,
		"BundWest",
		centerM,
		-hw,
		northInnerZ,
		-innerX,
		DITCH_Z_START_M,
		0,
		0.32,
		SchoolPalette.UIv6.SoilDry,
		SchoolPalette.Materials.Earth,
		true,
		0,
		false
	)
	makeBoxLocal(
		model,
		"BundEast",
		centerM,
		innerX,
		northInnerZ,
		hw,
		DITCH_Z_START_M,
		0,
		0.32,
		SchoolPalette.UIv6.SoilDry,
		SchoolPalette.Materials.Earth,
		true,
		0,
		false
	)

	-- Part 10: Thin south irrigation ditch (non-collidable, no shadow)
	makeBoxLocal(
		model,
		"IrrigationDitch",
		centerM,
		-hw,
		DITCH_Z_START_M,
		hw,
		DITCH_Z_END_M,
		0,
		0.12,
		SchoolPalette.UIv5.WaterDeep,
		SchoolPalette.Materials.Glass,
		false,
		0.30,
		false
	)

	-- Parts 11-17: Compact open bamboo gubuk / gazebo at cross-bund hub
	local gubukBaseY = 0.37
	local floorH = 0.22
	local deckTopY = gubukBaseY + floorH
	local bambooColor = SchoolPalette.Surroundings.BambooFence

	local gubukFloor = makeBoxLocal(
		model,
		"GubukFloor",
		centerM,
		-1.80,
		-1.60,
		1.80,
		1.60,
		gubukBaseY,
		floorH,
		bambooColor,
		SchoolPalette.Materials.WoodPlanks,
		true,
		0,
		true
	)
	makeBoxLocal(
		model,
		"GubukBench",
		centerM,
		-1.50,
		-1.45,
		1.50,
		-0.95,
		deckTopY,
		0.34,
		SchoolPalette.UIv6.HallWood,
		SchoolPalette.Materials.WoodPlanks,
		true,
		0,
		false
	)

	local postBackH = 2.48
	local postFrontH = 2.02
	local postSpanZ = 2.66
	local postHalf = 0.09
	local postOffsets = {
		{ name = "GubukPostNW", x = -1.53, z = -1.33, h = postBackH },
		{ name = "GubukPostNE", x = 1.53, z = -1.33, h = postBackH },
		{ name = "GubukPostSW", x = -1.53, z = 1.33, h = postFrontH },
		{ name = "GubukPostSE", x = 1.53, z = 1.33, h = postFrontH },
	}
	for _, post in ipairs(postOffsets) do
		makeBoxLocal(
			model,
			post.name,
			centerM,
			post.x - postHalf,
			post.z - postHalf,
			post.x + postHalf,
			post.z + postHalf,
			deckTopY,
			post.h,
			bambooColor,
			SchoolPalette.Materials.Wood,
			true,
			0,
			true
		)
	end

	local roofThick = 0.16
	local roofCenterY = deckTopY + (postBackH + postFrontH) / 2 + roofThick / 2
	local roofSlopeRad = math.atan2(postBackH - postFrontH, postSpanZ)
	MapUtils.makePart(
		model,
		"GubukRoof",
		Vector3.new(4.60, roofThick, 4.20) * STUDS_PER_METER,
		CFrame.new(
			centerM.X * STUDS_PER_METER,
			(centerM.Y + roofCenterY) * STUDS_PER_METER,
			centerM.Z * STUDS_PER_METER
		) * CFrame.Angles(roofSlopeRad, 0, 0),
		SchoolPalette.UIv6.HallRoof,
		SchoolPalette.Materials.Roof,
		true,
		0,
		true
	)

	-- Parts 18-20: Blocky scarecrow in PlotSE (post + crossbar + straw hat, no shadow)
	local scX = 8.2
	local scZ = 6.8
	local scBaseY = 0.21
	makeBoxLocal(
		model,
		"ScarecrowPost",
		centerM,
		scX - 0.09,
		scZ - 0.09,
		scX + 0.09,
		scZ + 0.09,
		scBaseY,
		2.05,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false,
		0,
		false
	)
	makeBoxLocal(
		model,
		"ScarecrowCrossbar",
		centerM,
		scX - 0.75,
		scZ - 0.07,
		scX + 0.75,
		scZ + 0.07,
		scBaseY + 1.27,
		0.14,
		bambooColor,
		SchoolPalette.Materials.Wood,
		false,
		0,
		false
	)
	makeCylinderLocal(
		model,
		"ScarecrowHat",
		centerM,
		scX,
		scZ,
		scBaseY + 2.01,
		0.18,
		0.92,
		SchoolPalette.Surroundings.DryStraw,
		SchoolPalette.Materials.Carpet,
		false,
		false
	)

	-- Parts 21-23: South-facing signpost along Jl. Samas Kretek edge
	local signX = 2.60
	local signZ = 15.80
	makeBoxLocal(
		model,
		"SignPost",
		centerM,
		signX - 0.06,
		signZ - 0.06,
		signX + 0.06,
		signZ + 0.06,
		0,
		1.87,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true,
		0,
		false
	)
	-- Rotate 180 deg so SurfaceGui NormalId.Front faces South (+Z) toward the road.
	local signBoard = MapUtils.makePart(
		model,
		"SignBoard",
		Vector3.new(2.20, 0.72, 0.10) * STUDS_PER_METER,
		CFrame.new(
			(centerM.X + signX) * STUDS_PER_METER,
			(centerM.Y + 1.51) * STUDS_PER_METER,
			(centerM.Z + signZ + 0.10) * STUDS_PER_METER
		) * CFrame.Angles(0, math.pi, 0),
		SchoolPalette.UIv4.CreamCard,
		SchoolPalette.Materials.Ceramic,
		false,
		0,
		false
	)
	makeBoxLocal(
		model,
		"SignCap",
		centerM,
		signX - 1.17,
		signZ + 0.02,
		signX + 1.17,
		signZ + 0.18,
		1.87,
		0.08,
		SchoolPalette.UIv6.KoperasiTeal,
		SchoolPalette.Materials.Ceramic,
		false,
		0,
		false
	)
	buildSignGui(signBoard)

	local gubukPrompt = Instance.new("ProximityPrompt")
	gubukPrompt.Name = GUBUK_PROMPT_NAME
	gubukPrompt.ObjectText = "Gubuk Sawah Besar"
	gubukPrompt.ActionText = "Lihat Info Sawah"
	gubukPrompt.MaxActivationDistance = 14
	gubukPrompt.RequiresLineOfSight = false
	gubukPrompt.Parent = gubukFloor

	local plotPrompt = Instance.new("ProximityPrompt")
	plotPrompt.Name = PLOT_PROMPT_NAME
	plotPrompt.ObjectText = "Petak Sawah Besar"
	plotPrompt.ActionText = "Kelola Petak"
	plotPrompt.MaxActivationDistance = 18
	plotPrompt.RequiresLineOfSight = false
	plotPrompt.Parent = mainPlot

	model.PrimaryPart = gubukFloor
	CollectionService:AddTag(model, TAG_INTERACTIVE)

	folder.Parent = mapRoot
	return folder
end

return BigRiceFieldBuilder
