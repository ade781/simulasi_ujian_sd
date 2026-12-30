--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local MapUtils = require(script.Parent.MapUtils)

local PlaygroundBuilder = {}

local STUDS_PER_METER = Config.STUDS_PER_METER
local FOLDER_NAME = "Playground"
local MODEL_NAME = "PlaygroundModel"
local PROMPT_NAME = "PlaygroundPrompt"
local TAG_INTERACTIVE = "CimponInteractive"

local DEFAULT_CENTER_M = Vector3.new(136.0, 0.37, 122.0)
local DEFAULT_WIDTH_M = 22.0
local DEFAULT_DEPTH_M = 16.0

local SIGN_TITLE = "Taman Bermain & Voli Cimpon"
local HIGHLIGHT_COLOR_HEX = "#4338CA"

local GRASS_H_M = 0.06
local SAND_H_M = 0.04
local COURT_H_M = 0.05
local SAND_TOP_Y = GRASS_H_M + SAND_H_M
local COURT_TOP_Y = GRASS_H_M + COURT_H_M

local function getLandmarkBounds(): (Vector3, number, number)
	local landmarks = Config.V6_LANDMARKS
	if landmarks and landmarks.taman_bermain then
		local lm = landmarks.taman_bermain
		return Vector3.new(lm.x, lm.y, lm.z), lm.w, lm.d
	end
	return DEFAULT_CENTER_M, DEFAULT_WIDTH_M, DEFAULT_DEPTH_M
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

local function buildSignGui(board: Part): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = "PlaygroundSignGui"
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
	bar.Size = UDim2.fromScale(1, 0.20)
	bar.BackgroundColor3 = SchoolPalette.UIv6.PlaygroundGreen
	bar.BorderSizePixel = 0
	bar.Parent = frame

	local label = Instance.new("TextLabel")
	label.Name = "TitleLabel"
	label.Size = UDim2.fromScale(0.92, 0.68)
	label.Position = UDim2.fromScale(0.04, 0.25)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.Text = SIGN_TITLE
	label.TextColor3 = SchoolPalette.UIv4.SlateText
	label.TextScaled = true
	label.TextWrapped = true
	label.Parent = frame

	return gui
end

-- Builds Taman Bermain Anak & Lapangan Voli/Badminton (26 Parts total, 22 x 16 m, facing North -Z).
function PlaygroundBuilder.build(mapRoot: Folder): Folder?
	local existing = mapRoot:FindFirstChild(FOLDER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME

	local model = Instance.new("Model")
	model.Name = MODEL_NAME
	model:SetAttribute("Playground", true)
	model:SetAttribute("InteractiveKind", "playground")
	model:SetAttribute("HighlightColorHex", HIGHLIGHT_COLOR_HEX)
	model:SetAttribute("LandmarkInfo", SIGN_TITLE)
	model.Parent = folder

	local centerM, widthM, depthM = getLandmarkBounds()
	local hw = widthM / 2
	local hd = depthM / 2

	-- Parts 1-2: Grass turf base + sand playground zone (west side)
	makeBoxLocal(
		model,
		"GrassTurf",
		centerM,
		-hw,
		-hd,
		hw,
		hd,
		0,
		GRASS_H_M,
		SchoolPalette.UIv6.PlaygroundGreen,
		SchoolPalette.Materials.Grass,
		true,
		0,
		false
	)
	makeBoxLocal(
		model,
		"SandPit",
		centerM,
		-10.2,
		-5.2,
		-0.8,
		6.2,
		GRASS_H_M,
		SAND_H_M,
		SchoolPalette.Exterior.CoralSand,
		SchoolPalette.Materials.Earth,
		true,
		0,
		false
	)

	-- Parts 3-7: Compact volleyball/badminton court (east side) + center line + 2 net posts + net plane
	makeBoxLocal(
		model,
		"CourtSlab",
		centerM,
		0.5,
		-5.5,
		9.7,
		5.5,
		GRASS_H_M,
		COURT_H_M,
		SchoolPalette.Courtyard.SportsCourtGreen,
		SchoolPalette.Materials.Court,
		true,
		0,
		false
	)
	makeBoxLocal(
		model,
		"CourtCenterLine",
		centerM,
		0.6,
		-0.08,
		9.6,
		0.08,
		COURT_TOP_Y,
		0.015,
		SchoolPalette.Courtyard.CourtLineWhite,
		SchoolPalette.Materials.Ceramic,
		false,
		0,
		false
	)
	makeBoxLocal(
		model,
		"NetPostW",
		centerM,
		0.69,
		-0.06,
		0.81,
		0.06,
		COURT_TOP_Y,
		2.25,
		SchoolPalette.SportEquipment.VolleyPoleBlue,
		SchoolPalette.Materials.Iron,
		true,
		0,
		true
	)
	makeBoxLocal(
		model,
		"NetPostE",
		centerM,
		9.39,
		-0.06,
		9.51,
		0.06,
		COURT_TOP_Y,
		2.25,
		SchoolPalette.SportEquipment.VolleyPoleBlue,
		SchoolPalette.Materials.Iron,
		true,
		0,
		true
	)
	makeBoxLocal(
		model,
		"NetPlane",
		centerM,
		0.81,
		-0.025,
		9.39,
		0.025,
		COURT_TOP_Y + 1.29,
		0.88,
		SchoolPalette.SportEquipment.VolleyNetBlack,
		SchoolPalette.Materials.Carpet,
		false,
		0.38,
		false
	)

	-- Parts 8-14: Simple blocky slide (posts + east support + platform + 2 ladder rungs + wedge ramp)
	makeBoxLocal(
		model,
		"SlidePostN",
		centerM,
		-7.32,
		-1.95,
		-7.18,
		-1.81,
		SAND_TOP_Y,
		1.95,
		SchoolPalette.UIv6.HallWood,
		SchoolPalette.Materials.Wood,
		true,
		0,
		true
	)
	makeBoxLocal(
		model,
		"SlidePostS",
		centerM,
		-7.32,
		-0.69,
		-7.18,
		-0.55,
		SAND_TOP_Y,
		1.95,
		SchoolPalette.UIv6.HallWood,
		SchoolPalette.Materials.Wood,
		true,
		0,
		true
	)
	makeBoxLocal(
		model,
		"SlideSupportE",
		centerM,
		-6.24,
		-1.92,
		-6.10,
		-0.58,
		SAND_TOP_Y,
		1.23,
		SchoolPalette.UIv6.HallWood,
		SchoolPalette.Materials.Wood,
		true,
		0,
		true
	)
	makeBoxLocal(
		model,
		"SlidePlatform",
		centerM,
		-7.35,
		-1.98,
		-6.10,
		-0.52,
		SAND_TOP_Y + 1.23,
		0.12,
		SchoolPalette.UIv6.KitchenWarm,
		SchoolPalette.Materials.WoodPlanks,
		true,
		0,
		true
	)
	makeBoxLocal(
		model,
		"SlideRung1",
		centerM,
		-7.30,
		-1.81,
		-7.20,
		-0.69,
		SAND_TOP_Y + 0.40,
		0.08,
		SchoolPalette.UIv6.HallCream,
		SchoolPalette.Materials.Iron,
		true,
		0,
		false
	)
	makeBoxLocal(
		model,
		"SlideRung2",
		centerM,
		-7.30,
		-1.81,
		-7.20,
		-0.69,
		SAND_TOP_Y + 0.84,
		0.08,
		SchoolPalette.UIv6.HallCream,
		SchoolPalette.Materials.Iron,
		true,
		0,
		false
	)
	local slideRamp = MapUtils.makeRamp(
		model,
		"SlideRamp",
		Vector3.new(centerM.X - 3.30, centerM.Y + SAND_TOP_Y, centerM.Z - 1.25),
		1.20,
		2.80,
		1.35,
		Vector3.new(-1, 0, 0),
		SchoolPalette.UIv6.CropReady,
		SchoolPalette.Materials.Ceramic
	)
	slideRamp.Anchored = true
	slideRamp.CanCollide = true
	slideRamp.CastShadow = true

	-- Parts 15-20: Simple swing frame + 2 chains + seat
	makeBoxLocal(
		model,
		"SwingPostW",
		centerM,
		-7.70,
		3.42,
		-7.54,
		3.58,
		SAND_TOP_Y,
		2.45,
		SchoolPalette.UIv6.DeliveryBlue,
		SchoolPalette.Materials.Iron,
		true,
		0,
		true
	)
	makeBoxLocal(
		model,
		"SwingPostE",
		centerM,
		-3.56,
		3.42,
		-3.40,
		3.58,
		SAND_TOP_Y,
		2.45,
		SchoolPalette.UIv6.DeliveryBlue,
		SchoolPalette.Materials.Iron,
		true,
		0,
		true
	)
	makeBoxLocal(
		model,
		"SwingTopBar",
		centerM,
		-7.78,
		3.42,
		-3.32,
		3.58,
		SAND_TOP_Y + 2.45,
		0.14,
		SchoolPalette.UIv6.DeliveryBlue,
		SchoolPalette.Materials.Iron,
		true,
		0,
		true
	)
	makeBoxLocal(
		model,
		"SwingChainL",
		centerM,
		-6.02,
		3.48,
		-5.98,
		3.52,
		SAND_TOP_Y + 0.58,
		1.87,
		SchoolPalette.Exterior.GalvalumSilver,
		SchoolPalette.Materials.Iron,
		false,
		0,
		false
	)
	makeBoxLocal(
		model,
		"SwingChainR",
		centerM,
		-5.12,
		3.48,
		-5.08,
		3.52,
		SAND_TOP_Y + 0.58,
		1.87,
		SchoolPalette.Exterior.GalvalumSilver,
		SchoolPalette.Materials.Iron,
		false,
		0,
		false
	)
	makeBoxLocal(
		model,
		"SwingSeat",
		centerM,
		-6.12,
		3.26,
		-4.98,
		3.74,
		SAND_TOP_Y + 0.52,
		0.06,
		SchoolPalette.UIv6.HallWood,
		SchoolPalette.Materials.Wood,
		true,
		0,
		true
	)

	-- Parts 21-24: 2 park benches (concrete base + wooden backrest each)
	makeBoxLocal(
		model,
		"Bench1Base",
		centerM,
		-6.80,
		-6.75,
		-4.80,
		-6.25,
		GRASS_H_M,
		0.45,
		SchoolPalette.UIv6.HallCream,
		SchoolPalette.Materials.Plinth,
		true,
		0,
		true
	)
	makeBoxLocal(
		model,
		"Bench1Back",
		centerM,
		-6.80,
		-6.75,
		-4.80,
		-6.67,
		GRASS_H_M + 0.45,
		0.40,
		SchoolPalette.UIv6.HallWood,
		SchoolPalette.Materials.Wood,
		true,
		0,
		true
	)
	makeBoxLocal(
		model,
		"Bench2Base",
		centerM,
		4.10,
		6.25,
		6.10,
		6.75,
		GRASS_H_M,
		0.45,
		SchoolPalette.UIv6.HallCream,
		SchoolPalette.Materials.Plinth,
		true,
		0,
		true
	)
	makeBoxLocal(
		model,
		"Bench2Back",
		centerM,
		4.10,
		6.67,
		6.10,
		6.75,
		GRASS_H_M + 0.45,
		0.40,
		SchoolPalette.UIv6.HallWood,
		SchoolPalette.Materials.Wood,
		true,
		0,
		true
	)

	-- Parts 25-26: Entrance signpost facing North (-Z)
	makeBoxLocal(
		model,
		"SignPost",
		centerM,
		-0.21,
		-7.36,
		-0.09,
		-7.24,
		GRASS_H_M,
		2.05,
		SchoolPalette.UIv6.HallWood,
		SchoolPalette.Materials.Wood,
		true,
		0,
		true
	)
	local signBoard = makeBoxLocal(
		model,
		"SignBoard",
		centerM,
		-1.45,
		-7.44,
		1.15,
		-7.34,
		GRASS_H_M + 1.44,
		0.72,
		SchoolPalette.UIv6.HallCream,
		SchoolPalette.Materials.Ceramic,
		false,
		0,
		false
	)
	buildSignGui(signBoard)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.ObjectText = SIGN_TITLE
	prompt.ActionText = "Bermain"
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = signBoard

	model.PrimaryPart = signBoard
	CollectionService:AddTag(model, TAG_INTERACTIVE)

	folder.Parent = mapRoot
	return folder
end

return PlaygroundBuilder
