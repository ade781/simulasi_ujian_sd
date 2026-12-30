--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local MapUtils = require(script.Parent.MapUtils)

local SchoolGardenBuilder = {}

local STUDS_PER_METER = Config.STUDS_PER_METER
local FOLDER_NAME = "SchoolGarden"
local MODEL_NAME = "SchoolGardenModel"
local PROMPT_NAME = "SchoolGardenPrompt"
local TAG_INTERACTIVE = "CimponInteractive"

local DEFAULT_CENTER_M = Vector3.new(12.5, 0.43, 30.2)
local DEFAULT_FOOTPRINT_W_M = 6.0
local DEFAULT_FOOTPRINT_D_M = 4.0

local BORDER_THICK_M = 0.22
local BORDER_H_M = 0.34
local SOIL_H_M = 0.26
local ROW_COUNT = 3
local ROW_W_M = 0.62
local ROW_H_M = 0.18
local ROW_GAP_M = 1.02

local SIGN_TITLE = "Kebun Sekolah Cimpon"
local HIGHLIGHT_COLOR_HEX = "#0D9488"

local function getGardenBounds(): (Vector3, number, number)
	local landmarks = Config.V6_LANDMARKS
	local cfg = if landmarks then landmarks.kebun_sekolah else nil
	if cfg then
		return Vector3.new(cfg.x, cfg.y, cfg.z), cfg.w, cfg.d
	end
	return DEFAULT_CENTER_M, DEFAULT_FOOTPRINT_W_M, DEFAULT_FOOTPRINT_D_M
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
	castShadow: boolean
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
		0,
		castShadow
	)
end

local function buildSignGui(board: Part): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = "SchoolGardenSignGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 70
	gui.LightInfluence = 0.25
	gui.AlwaysOnTop = false
	gui.Parent = board

	local frame = Instance.new("Frame")
	frame.Name = "Card"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = SchoolPalette.UIv6.HallCream
	frame.BorderSizePixel = 0
	frame.Parent = gui

	local bar = Instance.new("Frame")
	bar.Name = "AccentBar"
	bar.Size = UDim2.fromScale(1, 0.18)
	bar.BackgroundColor3 = SchoolPalette.UIv6.PlaygroundGreen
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

-- Builds Kebun Sekolah SDN Cimpon (13 Parts total, footprint 6.0 x 4.0 m).
function SchoolGardenBuilder.build(mapRoot: Folder): Folder?
	local existing = mapRoot:FindFirstChild(FOLDER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME

	local model = Instance.new("Model")
	model.Name = MODEL_NAME
	model:SetAttribute("SchoolGarden", true)
	model:SetAttribute("InteractiveKind", "school_garden")
	model:SetAttribute("HighlightColorHex", HIGHLIGHT_COLOR_HEX)
	model:SetAttribute("LandmarkInfo", SIGN_TITLE)
	model.Parent = folder

	local centerM, widthM, depthM = getGardenBounds()
	local hw = widthM / 2
	local hd = depthM / 2
	local innerX = hw - BORDER_THICK_M
	local innerZ = hd - BORDER_THICK_M
	local woodColor = SchoolPalette.UIv6.HallWood

	-- Parts 1-4: Raised bed wooden border frame (6.0 x 4.0 m)
	makeBoxLocal(
		model,
		"BorderNorth",
		centerM,
		-hw,
		-hd,
		hw,
		-innerZ,
		0,
		BORDER_H_M,
		woodColor,
		SchoolPalette.Materials.Wood,
		true,
		true
	)
	makeBoxLocal(
		model,
		"BorderSouth",
		centerM,
		-hw,
		innerZ,
		hw,
		hd,
		0,
		BORDER_H_M,
		woodColor,
		SchoolPalette.Materials.Wood,
		true,
		true
	)
	makeBoxLocal(
		model,
		"BorderWest",
		centerM,
		-hw,
		-innerZ,
		-innerX,
		innerZ,
		0,
		BORDER_H_M,
		woodColor,
		SchoolPalette.Materials.Wood,
		true,
		true
	)
	makeBoxLocal(
		model,
		"BorderEast",
		centerM,
		innerX,
		-innerZ,
		hw,
		innerZ,
		0,
		BORDER_H_M,
		woodColor,
		SchoolPalette.Materials.Wood,
		true,
		true
	)

	-- Part 5: Raised soil slab
	local soilSlab = makeBoxLocal(
		model,
		"SoilSlab",
		centerM,
		-innerX,
		-innerZ,
		innerX,
		innerZ,
		0,
		SOIL_H_M,
		SchoolPalette.UIv6.SoilDry,
		SchoolPalette.Materials.Earth,
		true,
		false
	)

	-- Parts 6-8: 3 neat vegetable row mounds (non-collidable, CastShadow = false)
	local rowHalfLen = math.max(0.5, innerX - 0.43)
	for i = 1, ROW_COUNT do
		local rowZ = (i - 2) * ROW_GAP_M
		makeBoxLocal(
			model,
			"RowMound" .. tostring(i),
			centerM,
			-rowHalfLen,
			rowZ - ROW_W_M / 2,
			rowHalfLen,
			rowZ + ROW_W_M / 2,
			SOIL_H_M,
			ROW_H_M,
			SchoolPalette.UIv6.CropGrow,
			SchoolPalette.Materials.Grass,
			false,
			false
		)
	end

	-- Parts 9-10: Tiny water tap post + spout on east rim (CastShadow = false)
	local tapX = hw - BORDER_THICK_M / 2
	local tapZ = 1.05
	makeBoxLocal(
		model,
		"WaterTapPost",
		centerM,
		tapX - 0.06,
		tapZ - 0.06,
		tapX + 0.06,
		tapZ + 0.06,
		BORDER_H_M,
		0.68,
		SchoolPalette.Mushola.TowerSteel,
		SchoolPalette.Materials.Iron,
		true,
		false
	)
	makeBoxLocal(
		model,
		"WaterTapSpout",
		centerM,
		tapX - 0.30,
		tapZ - 0.04,
		tapX,
		tapZ + 0.04,
		BORDER_H_M + 0.56,
		0.07,
		SchoolPalette.Exterior.GalvalumSilver,
		SchoolPalette.Materials.Aluminum,
		false,
		false
	)

	-- Parts 11-13: Compact wooden signboard + post + top trim cap facing North (-Z)
	local signX = 1.40
	local signZ = -hd + BORDER_THICK_M / 2
	makeBoxLocal(
		model,
		"SignPost",
		centerM,
		signX - 0.05,
		signZ - 0.05,
		signX + 0.05,
		signZ + 0.05,
		BORDER_H_M,
		1.22,
		woodColor,
		SchoolPalette.Materials.Wood,
		true,
		false
	)
	local signBoard = makeBoxLocal(
		model,
		"SignBoard",
		centerM,
		signX - 0.68,
		signZ - 0.12,
		signX + 0.68,
		signZ - 0.05,
		1.08,
		0.48,
		SchoolPalette.UIv6.HallCream,
		SchoolPalette.Materials.Wood,
		false,
		false
	)
	makeBoxLocal(
		model,
		"SignCap",
		centerM,
		signX - 0.74,
		signZ - 0.15,
		signX + 0.74,
		signZ + 0.07,
		1.56,
		0.06,
		SchoolPalette.UIv6.PlaygroundGreen,
		SchoolPalette.Materials.Wood,
		false,
		false
	)
	buildSignGui(signBoard)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.ObjectText = SIGN_TITLE
	prompt.ActionText = "Kelola Kebun"
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = soilSlab

	model.PrimaryPart = soilSlab
	CollectionService:AddTag(model, TAG_INTERACTIVE)

	folder.Parent = mapRoot
	return folder
end

return SchoolGardenBuilder
