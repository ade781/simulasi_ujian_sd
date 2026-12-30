--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local MapUtils = require(script.Parent.MapUtils)

local VillageHallBuilder = {}

local STUDS_PER_METER = Config.STUDS_PER_METER
local FOLDER_NAME = "VillageHall"
local MODEL_NAME = "BalaiDusunCimpon"
local HALL_PROMPT_NAME = "VillageHallPrompt"
local MAILBOX_PROMPT_NAME = "MailboxPrompt"
local NEWSPAPER_GUI_NAME = "NewspaperBoardGui"
local HEADLINE_LABEL_NAME = "HeadlineLabel"
local TAG_INTERACTIVE = "CimponInteractive"

local DEFAULT_CENTER_M = Vector3.new(48.0, 0.37, 122.0)
local FLOOR_H_M = 0.45
local PILLAR_H_M = 3.50
local PILLAR_TOP_Y_M = FLOOR_H_M + PILLAR_H_M
local WALL_H_M = 0.70

local HIGHLIGHT_COLOR_HEX = "#4338CA"
local SIGN_TITLE = "Balai Dusun Cimpon"
local BOARD_HEADER_TEXT = "KORAN / MADING DUSUN CIMPON"
local DEFAULT_HEADLINE_TEXT =
	"Selamat datang di Balai Dusun Cimpon! Info warga & kegiatan terbaru akan tampil di sini."
local BOARD_FOOTER_TEXT = "Kabar Harian Dusun Cimpon • Jl. Samas Kretek"

local function getHallCenterM(): Vector3
	local landmarks = Config.V6_LANDMARKS
	if landmarks and landmarks.balai_dusun then
		local lm = landmarks.balai_dusun
		return Vector3.new(lm.x, lm.y, lm.z)
	end
	return DEFAULT_CENTER_M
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

local function makeRoofSlope(
	parent: Instance,
	name: string,
	centerM: Vector3,
	widthM: number,
	zCenterM: number,
	yCenterM: number,
	runM: number,
	riseM: number,
	thicknessM: number,
	extraLenM: number,
	isNorth: boolean
): Part
	local slopeLenM = math.sqrt(runM * runM + riseM * riseM) + extraLenM
	local angle = math.atan2(riseM, runM)
	local pitch = if isNorth then -angle else angle
	local cx = centerM.X * STUDS_PER_METER
	local cy = (centerM.Y + yCenterM) * STUDS_PER_METER
	local cz = (centerM.Z + zCenterM) * STUDS_PER_METER
	return MapUtils.makePart(
		parent,
		name,
		Vector3.new(
			widthM * STUDS_PER_METER,
			thicknessM * STUDS_PER_METER,
			slopeLenM * STUDS_PER_METER
		),
		CFrame.new(cx, cy, cz) * CFrame.Angles(pitch, 0, 0),
		SchoolPalette.UIv6.HallRoof,
		SchoolPalette.Materials.Roof,
		true,
		0,
		true
	)
end

local function buildMainSignGui(board: Part): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = "VillageHallSignGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 55
	gui.LightInfluence = 0.2
	gui.AlwaysOnTop = false
	gui.Parent = board

	local frame = Instance.new("Frame")
	frame.Name = "Card"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = SchoolPalette.UIv6.HallWood
	frame.BorderSizePixel = 0
	frame.Parent = gui

	local topBar = Instance.new("Frame")
	topBar.Name = "GoldTrimTop"
	topBar.Size = UDim2.fromScale(1, 0.12)
	topBar.BackgroundColor3 = SchoolPalette.UIv6.KoperasiGold
	topBar.BorderSizePixel = 0
	topBar.Parent = frame

	local bottomBar = Instance.new("Frame")
	bottomBar.Name = "GoldTrimBottom"
	bottomBar.Size = UDim2.fromScale(1, 0.12)
	bottomBar.Position = UDim2.fromScale(0, 0.88)
	bottomBar.BackgroundColor3 = SchoolPalette.UIv6.KoperasiGold
	bottomBar.BorderSizePixel = 0
	bottomBar.Parent = frame

	local label = Instance.new("TextLabel")
	label.Name = "TitleLabel"
	label.Size = UDim2.fromScale(0.92, 0.64)
	label.Position = UDim2.fromScale(0.04, 0.18)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.Text = SIGN_TITLE
	label.TextColor3 = SchoolPalette.UIv6.HallCream
	label.TextScaled = true
	label.TextWrapped = true
	label.Parent = frame

	return gui
end

local function buildNewspaperGui(board: Part): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = NEWSPAPER_GUI_NAME
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 65
	gui.LightInfluence = 0.2
	gui.AlwaysOnTop = false
	gui.Parent = board

	local root = Instance.new("Frame")
	root.Name = "RootFrame"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = SchoolPalette.UIv6.HallCream
	root.BorderSizePixel = 0
	root.Parent = gui

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.04, 0)
	pad.PaddingRight = UDim.new(0.04, 0)
	pad.PaddingTop = UDim.new(0.04, 0)
	pad.PaddingBottom = UDim.new(0.04, 0)
	pad.Parent = root

	local header = Instance.new("TextLabel")
	header.Name = "HeaderLabel"
	header.Size = UDim2.fromScale(1, 0.22)
	header.BackgroundColor3 = SchoolPalette.UIv6.HallRoof
	header.BorderSizePixel = 0
	header.Font = Enum.Font.GothamBold
	header.Text = BOARD_HEADER_TEXT
	header.TextColor3 = SchoolPalette.UIv6.HallCream
	header.TextScaled = true
	header.TextWrapped = true
	header.Parent = root

	-- Named HeadlineLabel synced live by NewspaperService in v7.
	local headline = Instance.new("TextLabel")
	headline.Name = HEADLINE_LABEL_NAME
	headline.Size = UDim2.fromScale(1, 0.56)
	headline.Position = UDim2.fromScale(0, 0.26)
	headline.BackgroundTransparency = 1
	headline.Font = Enum.Font.GothamMedium
	headline.Text = DEFAULT_HEADLINE_TEXT
	headline.TextColor3 = SchoolPalette.UIv4.SlateText
	headline.TextScaled = true
	headline.TextWrapped = true
	headline.Parent = root

	local footer = Instance.new("TextLabel")
	footer.Name = "FooterLabel"
	footer.Size = UDim2.fromScale(1, 0.14)
	footer.Position = UDim2.fromScale(0, 0.86)
	footer.BackgroundColor3 = SchoolPalette.UIv6.HallWood
	footer.BorderSizePixel = 0
	footer.Font = Enum.Font.GothamBold
	footer.Text = BOARD_FOOTER_TEXT
	footer.TextColor3 = SchoolPalette.UIv6.HallCream
	footer.TextScaled = true
	footer.TextWrapped = true
	footer.Parent = root

	return gui
end

-- Builds Balai Dusun Cimpon (29 Parts total, footprint 18 x 12 m, facing North -Z).
function VillageHallBuilder.build(mapRoot: Folder): Folder?
	local existing = mapRoot:FindFirstChild(FOLDER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME

	local model = Instance.new("Model")
	model.Name = MODEL_NAME
	model:SetAttribute("VillageHall", true)
	model:SetAttribute("InteractiveKind", "village_hall")
	model:SetAttribute("HighlightColorHex", HIGHLIGHT_COLOR_HEX)
	model:SetAttribute("LandmarkInfo", SIGN_TITLE)
	model.Parent = folder

	local centerM = getHallCenterM()
	local hallWood = SchoolPalette.UIv6.HallWood
	local hallCream = SchoolPalette.UIv6.HallCream

	-- Parts 1-2: Raised pendopo floor and North entrance step (within 18 x 12 m)
	makeBoxLocal(
		model,
		"PendopoFloor",
		centerM,
		-8.6,
		-5.2,
		8.6,
		5.6,
		0.0,
		FLOOR_H_M,
		hallCream,
		SchoolPalette.Materials.Ceramic,
		true,
		true
	)
	makeBoxLocal(
		model,
		"FrontStep",
		centerM,
		-3.2,
		-6.0,
		3.2,
		-5.2,
		0.0,
		0.22,
		SchoolPalette.Exterior.StairConcreteTread,
		SchoolPalette.Materials.Stair,
		true,
		true
	)

	-- Parts 3-8: 6 symmetrical timber pillars (2 side rows x 3, wide open front entrance)
	local pillarXs = {
		{ x = -7.4, side = "W" },
		{ x = 7.4, side = "E" },
	}
	local pillarZs = {
		{ z = -4.2, row = "N" },
		{ z = 0.0, row = "M" },
		{ z = 4.2, row = "S" },
	}
	for _, px in ipairs(pillarXs) do
		for _, pz in ipairs(pillarZs) do
			makeBoxLocal(
				model,
				"Pillar" .. pz.row .. px.side,
				centerM,
				px.x - 0.21,
				pz.z - 0.21,
				px.x + 0.21,
				pz.z + 0.21,
				FLOOR_H_M,
				PILLAR_H_M,
				hallWood,
				SchoolPalette.Materials.Wood,
				true,
				true
			)
		end
	end

	-- Parts 9-13: Low perimeter half-wall trims leaving a clear 5.6 m North doorway
	makeBoxLocal(
		model,
		"HalfWallNorthW",
		centerM,
		-8.6,
		-5.1,
		-2.8,
		-4.7,
		FLOOR_H_M,
		WALL_H_M,
		hallCream,
		SchoolPalette.Materials.Wall,
		true,
		true
	)
	makeBoxLocal(
		model,
		"HalfWallNorthE",
		centerM,
		2.8,
		-5.1,
		8.6,
		-4.7,
		FLOOR_H_M,
		WALL_H_M,
		hallCream,
		SchoolPalette.Materials.Wall,
		true,
		true
	)
	makeBoxLocal(
		model,
		"HalfWallWest",
		centerM,
		-8.6,
		-4.7,
		-8.2,
		5.6,
		FLOOR_H_M,
		WALL_H_M,
		hallCream,
		SchoolPalette.Materials.Wall,
		true,
		true
	)
	makeBoxLocal(
		model,
		"HalfWallEast",
		centerM,
		8.2,
		-4.7,
		8.6,
		5.6,
		FLOOR_H_M,
		WALL_H_M,
		hallCream,
		SchoolPalette.Materials.Wall,
		true,
		true
	)
	makeBoxLocal(
		model,
		"HalfWallSouth",
		centerM,
		-8.6,
		5.2,
		8.6,
		5.6,
		FLOOR_H_M,
		WALL_H_M,
		hallCream,
		SchoolPalette.Materials.Wall,
		true,
		true
	)

	-- Parts 14-15: Longitudinal timber tie beams seated on pillar tops
	makeBoxLocal(
		model,
		"RoofBeamW",
		centerM,
		-7.59,
		-4.4,
		-7.21,
		4.4,
		PILLAR_TOP_Y_M,
		0.22,
		hallWood,
		SchoolPalette.Materials.Wood,
		true,
		true
	)
	makeBoxLocal(
		model,
		"RoofBeamE",
		centerM,
		7.21,
		-4.4,
		7.59,
		4.4,
		PILLAR_TOP_Y_M,
		0.22,
		hallWood,
		SchoolPalette.Materials.Wood,
		true,
		true
	)

	-- Parts 16-20: Open-air low break-pitch limasan roof (4 sloped slabs + ridge cap)
	makeRoofSlope(model, "RoofUpperNorth", centerM, 18.0, -1.70, 5.00, 3.40, 1.30, 0.22, 0.16, true)
	makeRoofSlope(model, "RoofUpperSouth", centerM, 18.0, 1.70, 5.00, 3.40, 1.30, 0.22, 0.16, false)
	makeRoofSlope(model, "RoofLowerNorth", centerM, 18.0, -4.65, 4.09, 2.70, 0.58, 0.20, 0.10, true)
	makeRoofSlope(model, "RoofLowerSouth", centerM, 18.0, 4.65, 4.09, 2.70, 0.58, 0.20, 0.10, false)
	makeBoxLocal(
		model,
		"RoofRidgeCap",
		centerM,
		-9.0,
		-0.22,
		9.0,
		0.22,
		5.62,
		0.24,
		SchoolPalette.Exterior.RoofTerracottaRidge,
		SchoolPalette.Materials.Roof,
		false,
		false
	)

	-- Parts 21-22: Center meeting table (top + recessed pedestal base)
	local tableTop = makeBoxLocal(
		model,
		"TableTop",
		centerM,
		-2.4,
		0.25,
		2.4,
		1.75,
		FLOOR_H_M + 0.68,
		0.10,
		hallWood,
		SchoolPalette.Materials.WoodPlanks,
		true,
		true
	)
	makeBoxLocal(
		model,
		"TableBase",
		centerM,
		-1.8,
		0.65,
		1.8,
		1.35,
		FLOOR_H_M,
		0.68,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true,
		true
	)

	-- Parts 23-24: 2 flanking wooden meeting benches (small props, CastShadow = false)
	makeBoxLocal(
		model,
		"BenchNorth",
		centerM,
		-2.1,
		-0.65,
		2.1,
		-0.15,
		FLOOR_H_M,
		0.44,
		hallWood,
		SchoolPalette.Materials.Wood,
		true,
		false
	)
	makeBoxLocal(
		model,
		"BenchSouth",
		centerM,
		-2.1,
		2.15,
		2.1,
		2.65,
		FLOOR_H_M,
		0.44,
		hallWood,
		SchoolPalette.Materials.Wood,
		true,
		false
	)

	-- Parts 25-26: Koran/Mading Dusun Cimpon board mounted on front-west half-wall
	makeBoxLocal(
		model,
		"NewspaperFrame",
		centerM,
		-6.1,
		-4.96,
		-3.5,
		-4.74,
		FLOOR_H_M + WALL_H_M,
		1.65,
		hallWood,
		SchoolPalette.Materials.Wood,
		true,
		false
	)
	local newspaperBoard = makeBoxLocal(
		model,
		"NewspaperBoard",
		centerM,
		-5.95,
		-5.02,
		-3.65,
		-4.96,
		FLOOR_H_M + WALL_H_M + 0.12,
		1.41,
		hallCream,
		SchoolPalette.Materials.Ceramic,
		false,
		false
	)
	buildNewspaperGui(newspaperBoard)

	-- Parts 27-28: Mailbox post + blue box near North-East entrance edge
	makeBoxLocal(
		model,
		"MailboxPost",
		centerM,
		5.32,
		-5.63,
		5.48,
		-5.47,
		0.0,
		1.18,
		hallWood,
		SchoolPalette.Materials.Wood,
		true,
		false
	)
	local mailboxBox = makeBoxLocal(
		model,
		"MailboxBox",
		centerM,
		5.16,
		-5.75,
		5.64,
		-5.35,
		1.18,
		0.34,
		SchoolPalette.UIv6.DeliveryBlue,
		SchoolPalette.Materials.Iron,
		false,
		false
	)

	-- Part 29: Main entrance signboard tucked cleanly under North roof eave
	local mainSign = makeBoxLocal(
		model,
		"MainSignBoard",
		centerM,
		-2.9,
		-5.85,
		2.9,
		-5.71,
		2.94,
		0.78,
		hallWood,
		SchoolPalette.Materials.Wood,
		false,
		false
	)
	buildMainSignGui(mainSign)

	local hallPrompt = Instance.new("ProximityPrompt")
	hallPrompt.Name = HALL_PROMPT_NAME
	hallPrompt.ObjectText = SIGN_TITLE
	hallPrompt.ActionText = "Info Balai"
	hallPrompt.MaxActivationDistance = 14
	hallPrompt.RequiresLineOfSight = false
	hallPrompt.Parent = tableTop

	local mailboxPrompt = Instance.new("ProximityPrompt")
	mailboxPrompt.Name = MAILBOX_PROMPT_NAME
	mailboxPrompt.ObjectText = "Kotak Pos Dusun"
	mailboxPrompt.ActionText = "Kirim Pesan"
	mailboxPrompt.MaxActivationDistance = 12
	mailboxPrompt.RequiresLineOfSight = false
	mailboxPrompt.Parent = mailboxBox

	model.PrimaryPart = tableTop
	CollectionService:AddTag(model, TAG_INTERACTIVE)

	folder.Parent = mapRoot
	return folder
end

return VillageHallBuilder
