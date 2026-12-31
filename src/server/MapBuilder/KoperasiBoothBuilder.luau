--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local MapUtils = require(script.Parent.MapUtils)

local KoperasiBoothBuilder = {}

local STUDS_PER_METER = Config.STUDS_PER_METER
local FOLDER_NAME = "KoperasiBooth"
local MODEL_NAME = "KoperasiBoothModel"
local PROMPT_NAME = "KoperasiPrompt"
local TAG_INTERACTIVE = "CimponInteractive"

-- Relocated out of CreatorMonument_Perpustakaan overlap (-9.5, 8.2) to the clean west
-- entry of lahan_kosong_selatan (NorthGrassLot top Y = 0.43 m), facing West (-X) toward
-- jalan_depan and Perpustakaan. World AABB: X = 6.84..8.30, Z = 19.40..21.80, Y = 0.43..2.85 m.
-- Clear of NorthBoundaryWall (Z<=18.18), GangTimur (Z>=23.25), EastPole_6 (5.62, 22.8),
-- PohonPisang_5 (11.4, 20.6), and Kebun Sekolah (X=9.5..15.5, Z=28.2..32.2).
local DEFAULT_CENTER_M = Vector3.new(7.6, 0.43, 20.6)
local DEFAULT_FOOTPRINT_W_M = 2.4
local DEFAULT_FOOTPRINT_D_M = 1.4
local DEFAULT_YAW_RAD = math.pi / 2
local LEGACY_OVERLAP_X_M = -9.5
local LEGACY_OVERLAP_Z_M = 8.2

local PLINTH_H_M = 0.10
local BODY_H_M = 0.84
local TOP_H_M = 0.08
local COUNTER_TOP_Y_M = PLINTH_H_M + BODY_H_M + TOP_H_M
local POST_W_M = 0.08
local CANOPY_FRONT_Y_M = 2.08
local CANOPY_BACK_Y_M = 2.36
local CANOPY_THICK_M = 0.07

local SIGN_TITLE = "Koperasi SDN Cimpon"
local HIGHLIGHT_COLOR_HEX = "#0F766E"

local function getBoothBounds(): (Vector3, number, number)
	local landmarks = Config.V6_LANDMARKS
	local cfg = if landmarks then landmarks.koperasi_booth else nil
	if
		cfg
		and (
			math.abs(cfg.x - LEGACY_OVERLAP_X_M) > 0.05
			or math.abs(cfg.z - LEGACY_OVERLAP_Z_M) > 0.05
		)
	then
		return Vector3.new(cfg.x, cfg.y, cfg.z), cfg.w, cfg.d
	end
	return DEFAULT_CENTER_M, DEFAULT_FOOTPRINT_W_M, DEFAULT_FOOTPRINT_D_M
end

local function makeBoxLocal(
	parent: Instance,
	name: string,
	baseCf: CFrame,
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
	local localPos = Vector3.new((x1 + x2) / 2, baseY + heightM / 2, (z1 + z2) / 2)
	return MapUtils.makePart(
		parent,
		name,
		Vector3.new(sx, sy, sz),
		baseCf * CFrame.new(localPos * STUDS_PER_METER),
		color,
		material,
		canCollide,
		0,
		castShadow
	)
end

local function buildSignGui(board: Part): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = "KoperasiSignGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 70
	gui.LightInfluence = 0.25
	gui.AlwaysOnTop = false
	gui.Parent = board

	local frame = Instance.new("Frame")
	frame.Name = "Card"
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = SchoolPalette.UIv6.KoperasiBg
	frame.BorderSizePixel = 0
	frame.Parent = gui

	local bar = Instance.new("Frame")
	bar.Name = "AccentBar"
	bar.Size = UDim2.fromScale(1, 0.20)
	bar.BackgroundColor3 = SchoolPalette.UIv6.KoperasiTeal
	bar.BorderSizePixel = 0
	bar.Parent = frame

	local label = Instance.new("TextLabel")
	label.Name = "TitleLabel"
	label.Size = UDim2.fromScale(0.92, 0.68)
	label.Position = UDim2.fromScale(0.04, 0.24)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.Text = SIGN_TITLE
	label.TextColor3 = SchoolPalette.UIv4.SlateText
	label.TextScaled = true
	label.TextWrapped = true
	label.Parent = frame

	return gui
end

-- Builds Koperasi SDN Cimpon booth (11 Parts total, 2.4 x 1.4 m, facing West -X toward road).
function KoperasiBoothBuilder.build(mapRoot: Folder): Folder?
	local existing = mapRoot:FindFirstChild(FOLDER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME

	local model = Instance.new("Model")
	model.Name = MODEL_NAME
	model:SetAttribute("KoperasiBooth", true)
	model:SetAttribute("InteractiveKind", "koperasi")
	model:SetAttribute("HighlightColorHex", HIGHLIGHT_COLOR_HEX)
	model:SetAttribute("LandmarkInfo", SIGN_TITLE)
	model.Parent = folder

	local centerM, widthM, depthM = getBoothBounds()
	local baseCf = CFrame.new(centerM * STUDS_PER_METER) * CFrame.Angles(0, DEFAULT_YAW_RAD, 0)
	local hw = widthM / 2
	local hd = depthM / 2

	-- Parts 1-4: Grounded counter base, body, front trim panel, and wooden slab
	makeBoxLocal(
		model,
		"CounterPlinth",
		baseCf,
		-(hw - 0.04),
		-0.38,
		hw - 0.04,
		0.56,
		0,
		PLINTH_H_M,
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		true,
		false
	)
	local counterBody = makeBoxLocal(
		model,
		"CounterBody",
		baseCf,
		-(hw - 0.06),
		-0.36,
		hw - 0.06,
		0.54,
		PLINTH_H_M,
		BODY_H_M,
		SchoolPalette.UIv6.KoperasiTeal,
		SchoolPalette.Materials.Wall,
		true,
		true
	)
	makeBoxLocal(
		model,
		"FrontAccentPanel",
		baseCf,
		-(hw - 0.26),
		-0.40,
		hw - 0.26,
		-0.36,
		PLINTH_H_M + 0.14,
		0.56,
		SchoolPalette.UIv6.KoperasiBg,
		SchoolPalette.Materials.Wall,
		false,
		false
	)
	makeBoxLocal(
		model,
		"CounterTop",
		baseCf,
		-hw,
		-0.46,
		hw,
		0.60,
		PLINTH_H_M + BODY_H_M,
		TOP_H_M,
		SchoolPalette.UIv6.HallWood,
		SchoolPalette.Materials.Wood,
		true,
		true
	)

	-- Parts 5-6: 2 slim awning posts supporting the canopy roof
	local postZ = -0.26
	local postX = hw - 0.08
	local roofRise = CANOPY_BACK_Y_M - CANOPY_FRONT_Y_M
	local roofAngle = math.atan2(roofRise, depthM)
	local canopyCenterY = (CANOPY_FRONT_Y_M + CANOPY_BACK_Y_M) / 2
	local canopyBottomAtPost = canopyCenterY + (postZ * roofRise / depthM) - CANOPY_THICK_M / 2
	local postH = canopyBottomAtPost - COUNTER_TOP_Y_M + 0.05

	makeBoxLocal(
		model,
		"AwningPostWest",
		baseCf,
		-postX - POST_W_M / 2,
		postZ - POST_W_M / 2,
		-postX + POST_W_M / 2,
		postZ + POST_W_M / 2,
		COUNTER_TOP_Y_M,
		postH,
		SchoolPalette.Mushola.TowerSteel,
		SchoolPalette.Materials.Iron,
		true,
		true
	)
	makeBoxLocal(
		model,
		"AwningPostEast",
		baseCf,
		postX - POST_W_M / 2,
		postZ - POST_W_M / 2,
		postX + POST_W_M / 2,
		postZ + POST_W_M / 2,
		COUNTER_TOP_Y_M,
		postH,
		SchoolPalette.Mushola.TowerSteel,
		SchoolPalette.Materials.Iron,
		true,
		true
	)

	-- Parts 7-8: Slanted canopy roof (lower toward front / West -X) and gold front fascia trim
	local slopeLen = math.sqrt(depthM * depthM + roofRise * roofRise)
	MapUtils.makePart(
		model,
		"CanopyRoof",
		Vector3.new(
			widthM * STUDS_PER_METER,
			CANOPY_THICK_M * STUDS_PER_METER,
			slopeLen * STUDS_PER_METER
		),
		baseCf * CFrame.new(0, canopyCenterY * STUDS_PER_METER, 0) * CFrame.Angles(-roofAngle, 0, 0),
		SchoolPalette.UIv6.KoperasiTeal,
		SchoolPalette.Materials.Roof,
		true,
		0,
		true
	)
	makeBoxLocal(
		model,
		"CanopyFasciaTrim",
		baseCf,
		-hw,
		-hd,
		hw,
		-hd + 0.05,
		CANOPY_FRONT_Y_M - 0.06,
		0.08,
		SchoolPalette.UIv6.KoperasiGold,
		SchoolPalette.Materials.Wall,
		false,
		false
	)

	-- Parts 9-10: Tiny stationery display box and notebook stack (CastShadow = false)
	makeBoxLocal(
		model,
		"StationeryDisplayBox",
		baseCf,
		-0.88,
		-0.30,
		-0.22,
		0.16,
		COUNTER_TOP_Y_M,
		0.14,
		SchoolPalette.Exterior.WoodFrame,
		SchoolPalette.Materials.Wood,
		false,
		false
	)
	makeBoxLocal(
		model,
		"NotebookStack",
		baseCf,
		0.34,
		-0.26,
		0.72,
		0.10,
		COUNTER_TOP_Y_M,
		0.12,
		SchoolPalette.UIv6.KoperasiGold,
		SchoolPalette.Materials.Wall,
		false,
		false
	)

	-- Part 11: Signboard facing front (West -X toward jalan_depan & school)
	local signBoard = makeBoxLocal(
		model,
		"SignBoard",
		baseCf,
		-0.88,
		-hd - 0.06,
		0.88,
		-hd,
		CANOPY_FRONT_Y_M - 0.02,
		0.36,
		SchoolPalette.UIv6.KoperasiBg,
		SchoolPalette.Materials.Wall,
		false,
		false
	)
	buildSignGui(signBoard)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.ObjectText = SIGN_TITLE
	prompt.ActionText = "Buka Koperasi"
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = counterBody

	model.PrimaryPart = counterBody
	CollectionService:AddTag(model, TAG_INTERACTIVE)

	folder.Parent = mapRoot
	return folder
end

return KoperasiBoothBuilder
