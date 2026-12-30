--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local MapUtils = require(script.Parent.MapUtils)

local FishingSpotBuilder = {}

local STUDS_PER_METER = Config.STUDS_PER_METER
local FOLDER_NAME = "FishingSpot"
local MODEL_NAME = "FishingSpotModel"
local PROMPT_NAME = "FishingPrompt"
local TAG_INTERACTIVE = "CimponInteractive"

local DEFAULT_CENTER_M = Vector3.new(98.0, 0.37, 106.5)
local FOOTPRINT_W_M = 6.0
local FOOTPRINT_D_M = 4.0
local RIM_THICK_M = 0.35
local RIM_H_M = 0.24
local BED_H_M = 0.06
local WATER_H_M = 0.10
local DECK_H_M = 0.08
local DECK_W_M = 1.80
local DECK_D_M = 1.55

local SILT_COLOR = Color3.fromRGB(72, 62, 48)
local STONE_RIM_COLOR = Color3.fromRGB(132, 128, 118)
local SIGN_TITLE = "Kolam Pancing Nana — Spot Mancing"
local HIGHLIGHT_COLOR_HEX = "#4338CA"

local function getSpotCenterM(): Vector3
	local fishingCfg = Config.FISHING_CONFIG
	if fishingCfg and fishingCfg.spotCenterM then
		local c = fishingCfg.spotCenterM
		return Vector3.new(c.x, c.y, c.z)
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
	-- Rotate Z->Y so Size.X is cylinder height and Size.Y/Z are diameter.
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
	gui.Name = "FishingSignGui"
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
	bar.Size = UDim2.fromScale(1, 0.16)
	bar.BackgroundColor3 = SchoolPalette.UIv4.PrimaryTeal
	bar.BorderSizePixel = 0
	bar.Parent = frame

	local label = Instance.new("TextLabel")
	label.Name = "TitleLabel"
	label.Size = UDim2.fromScale(0.92, 0.72)
	label.Position = UDim2.fromScale(0.04, 0.21)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.Text = SIGN_TITLE
	label.TextColor3 = SchoolPalette.UIv4.SlateText
	label.TextScaled = true
	label.TextWrapped = true
	label.Parent = frame

	return gui
end

-- Builds the south roadside fishing pond (16 Parts total, footprint 6.0 x 4.0 m, yaw 0 facing North).
function FishingSpotBuilder.build(mapRoot: Folder): Folder?
	local existing = mapRoot:FindFirstChild(FOLDER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME

	local model = Instance.new("Model")
	model.Name = MODEL_NAME
	model:SetAttribute("FishingSpot", true)
	model:SetAttribute("InteractiveKind", "fishing")
	model:SetAttribute("HighlightColorHex", HIGHLIGHT_COLOR_HEX)
	model:SetAttribute("LandmarkInfo", SIGN_TITLE)
	model.Parent = folder

	local centerM = getSpotCenterM()
	local hw = FOOTPRINT_W_M / 2
	local hd = FOOTPRINT_D_M / 2
	local innerX = hw - RIM_THICK_M
	local innerZ = hd - RIM_THICK_M
	local deckTopY = RIM_H_M + DECK_H_M

	-- Part 1: Recessed pond floor bed
	makeBoxLocal(
		model,
		"PondBed",
		centerM,
		-innerX,
		-innerZ,
		innerX,
		innerZ,
		0,
		BED_H_M,
		SILT_COLOR,
		SchoolPalette.Materials.Earth,
		true,
		0,
		false
	)

	-- Part 2: Recessed water surface slab (non-collidable)
	makeBoxLocal(
		model,
		"WaterSurface",
		centerM,
		-innerX,
		-innerZ,
		innerX,
		innerZ,
		BED_H_M,
		WATER_H_M,
		SchoolPalette.UIv5.WaterDeep,
		SchoolPalette.Materials.Glass,
		false,
		0.32,
		false
	)

	-- Parts 3-6: 4 stone rim edges bounding 6.0 x 4.0 m footprint
	makeBoxLocal(
		model,
		"RimNorth",
		centerM,
		-hw,
		-hd,
		hw,
		-innerZ,
		0,
		RIM_H_M,
		STONE_RIM_COLOR,
		SchoolPalette.Materials.Paving,
		true,
		0,
		true
	)
	makeBoxLocal(
		model,
		"RimSouth",
		centerM,
		-hw,
		innerZ,
		hw,
		hd,
		0,
		RIM_H_M,
		STONE_RIM_COLOR,
		SchoolPalette.Materials.Paving,
		true,
		0,
		true
	)
	makeBoxLocal(
		model,
		"RimWest",
		centerM,
		-hw,
		-innerZ,
		-innerX,
		innerZ,
		0,
		RIM_H_M,
		STONE_RIM_COLOR,
		SchoolPalette.Materials.Paving,
		true,
		0,
		true
	)
	makeBoxLocal(
		model,
		"RimEast",
		centerM,
		innerX,
		-innerZ,
		hw,
		innerZ,
		0,
		RIM_H_M,
		STONE_RIM_COLOR,
		SchoolPalette.Materials.Paving,
		true,
		0,
		true
	)

	-- Part 7: Wooden deck pier protruding south from north rim, facing Nana Pancing
	local pierDeck = makeBoxLocal(
		model,
		"PierDeck",
		centerM,
		-DECK_W_M / 2,
		-hd,
		DECK_W_M / 2,
		-hd + DECK_D_M,
		RIM_H_M,
		DECK_H_M,
		SchoolPalette.Exterior.WoodDoor,
		SchoolPalette.Materials.WoodPlanks,
		true,
		0,
		true
	)

	-- Parts 8-9: 2 pier mooring posts
	local postZ = -hd + DECK_D_M - 0.13
	makeBoxLocal(
		model,
		"PierPostW",
		centerM,
		-0.85,
		postZ - 0.07,
		-0.71,
		postZ + 0.07,
		0,
		deckTopY + 0.20,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true,
		0,
		false
	)
	makeBoxLocal(
		model,
		"PierPostE",
		centerM,
		0.71,
		postZ - 0.07,
		0.85,
		postZ + 0.07,
		0,
		deckTopY + 0.20,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true,
		0,
		false
	)

	-- Parts 10-11: Wooden fish bucket + inner water prop
	makeCylinderLocal(
		model,
		"FishBucket",
		centerM,
		-0.58,
		-1.25,
		deckTopY,
		0.32,
		0.30,
		SchoolPalette.Activities.ScoutBrown,
		SchoolPalette.Materials.Wood,
		false,
		false
	)
	makeCylinderLocal(
		model,
		"BucketWater",
		centerM,
		-0.58,
		-1.25,
		deckTopY + 0.27,
		0.03,
		0.24,
		SchoolPalette.UIv5.WaterDeep,
		SchoolPalette.Materials.Ceramic,
		false,
		false
	)

	-- Part 12: Compact angler wooden crate seat
	makeBoxLocal(
		model,
		"AnglerCrate",
		centerM,
		0.37,
		-1.44,
		0.75,
		-1.06,
		deckTopY,
		0.34,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true,
		0,
		false
	)

	-- Parts 13-15: Compact signboard + post + top trim cap facing North (-Z)
	local signX = 2.00
	local signZ = -hd + RIM_THICK_M / 2
	makeBoxLocal(
		model,
		"SignPost",
		centerM,
		signX - 0.05,
		signZ - 0.05,
		signX + 0.05,
		signZ + 0.05,
		RIM_H_M,
		1.47,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		true,
		0,
		false
	)
	local signBoard = makeBoxLocal(
		model,
		"SignBoard",
		centerM,
		signX - 0.76,
		signZ - 0.13,
		signX + 0.76,
		signZ - 0.05,
		1.11,
		0.60,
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
		signX - 0.82,
		signZ - 0.16,
		signX + 0.82,
		signZ + 0.08,
		1.71,
		0.07,
		SchoolPalette.UIv4.PrimaryTeal,
		SchoolPalette.Materials.Ceramic,
		false,
		0,
		false
	)
	buildSignGui(signBoard)

	-- Part 16: Floating decorative lily pad
	makeCylinderLocal(
		model,
		"LilyPad",
		centerM,
		-1.55,
		0.55,
		BED_H_M + WATER_H_M + 0.005,
		0.025,
		0.50,
		SchoolPalette.Surroundings.BananaLeafGreen,
		SchoolPalette.Materials.Grass,
		false,
		false
	)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.ObjectText = "Kolam Pancing Nana"
	prompt.ActionText = "Memancing"
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt.Parent = pierDeck

	model.PrimaryPart = pierDeck
	CollectionService:AddTag(model, TAG_INTERACTIVE)

	folder.Parent = mapRoot
	return folder
end

return FishingSpotBuilder
