--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local MapUtils = require(script.Parent.MapUtils)

local ClubCornerBuilder = {}

local STUDS_PER_METER = Config.STUDS_PER_METER
local FOLDER_NAME = "ClubCorner"
local MODEL_NAME = "ClubCornerBoard"
local GUI_NAME = "ClubBoardGui"
local PROMPT_NAME = "ClubBoardPrompt"
local TAG_INTERACTIVE = "CimponInteractive"

-- Aligned neatly along the east-north edge beside PlanterEastNorthFar (X >= -1.02),
-- facing West (-X) toward the courtyard. Local X (2.80 m) rotates onto world Z;
-- local Z (0.60 m) rotates onto world X. Footprint: X = -1.70..-1.10, Z = -16.90..-14.10.
-- Clear of StudentLockers (Z <= -19.67), TournamentBoard (Z >= -4.93), and open courtyard.
local CENTER_M = Vector3.new(-1.40, 0.0, -15.50)
local YAW_RAD = math.pi / 2

local PLINTH_W_M = 2.80
local PLINTH_D_M = 0.60
local PLINTH_H_M = 0.14

local POST_OFFSET_X_M = 1.18
local POST_SIZE_M = 0.12
local POST_H_M = 1.80

local BOARD_BOTTOM_Y_M = 0.68
local BOARD_H_M = 0.98
local BOARD_W_M = 2.24
local DISPLAY_W_M = 2.08
local DISPLAY_H_M = 0.86

local HEADER_Y_M = PLINTH_H_M + POST_H_M
local HEADER_H_M = 0.18
local HEADER_CAP_H_M = 0.06
local HEADER_Z_OFFSET_M = -0.04

local HIGHLIGHT_COLOR_HEX = "#4338CA"
local BOARD_HEADER_TEXT =
	"Sudut Klub & Ekskul — Pramuka · Sains/MIPA · Seni/Karawitan · Olahraga"
local FOOTER_TEXT = "Tekan E untuk melihat detail & bergabung klub"

type PennantSpec = {
	name: string,
	offsetXM: number,
	color: Color3,
}

local PENNANTS: { PennantSpec } = {
	{ name = "PennantPramuka", offsetXM = -0.78, color = SchoolPalette.UIv5.ClubPramuka },
	{ name = "PennantSains", offsetXM = -0.26, color = SchoolPalette.UIv5.ClubSains },
	{ name = "PennantSeni", offsetXM = 0.26, color = SchoolPalette.UIv5.ClubSeni },
	{ name = "PennantOlahraga", offsetXM = 0.78, color = SchoolPalette.UIv5.ClubOlahraga },
}

type ClubRowSpec = {
	name: string,
	text: string,
	accent: Color3,
}

local PLACEHOLDER_ROWS: { ClubRowSpec } = {
	{ name = "Row1", text = "1. Pramuka — 0 poin", accent = SchoolPalette.UIv5.ClubPramuka },
	{ name = "Row2", text = "2. Sains/MIPA — 0 poin", accent = SchoolPalette.UIv5.ClubSains },
	{ name = "Row3", text = "3. Seni/Karawitan — 0 poin", accent = SchoolPalette.UIv5.ClubSeni },
	{ name = "Row4", text = "4. Olahraga — 0 poin", accent = SchoolPalette.UIv5.ClubOlahraga },
}

local function makeLocalBox(
	parent: Instance,
	name: string,
	baseCf: CFrame,
	sizeM: Vector3,
	centerLocalM: Vector3,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean,
	castShadow: boolean
): Part
	return MapUtils.makePart(
		parent,
		name,
		sizeM * STUDS_PER_METER,
		baseCf * CFrame.new(centerLocalM * STUDS_PER_METER),
		color,
		material,
		canCollide,
		0,
		castShadow
	)
end

local function buildSurfaceGui(displayPanel: Part): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = GUI_NAME
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 75
	gui.LightInfluence = 0.2
	gui.AlwaysOnTop = false
	gui.Parent = displayPanel

	local root = Instance.new("Frame")
	root.Name = "RootFrame"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = SchoolPalette.UIv4.CreamCard
	root.BorderSizePixel = 0
	root.Parent = gui

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.035, 0)
	pad.PaddingRight = UDim.new(0.035, 0)
	pad.PaddingTop = UDim.new(0.04, 0)
	pad.PaddingBottom = UDim.new(0.04, 0)
	pad.Parent = root

	local header = Instance.new("TextLabel")
	header.Name = "HeaderLabel"
	header.Size = UDim2.fromScale(1, 0.22)
	header.Position = UDim2.fromScale(0, 0)
	header.BackgroundColor3 = SchoolPalette.UIv4.PrimaryTeal
	header.BorderSizePixel = 0
	header.Font = Enum.Font.GothamBold
	header.Text = BOARD_HEADER_TEXT
	header.TextColor3 = Color3.fromRGB(255, 255, 255)
	header.TextScaled = true
	header.TextWrapped = true
	header.Parent = root

	local headerPad = Instance.new("UIPadding")
	headerPad.PaddingLeft = UDim.new(0.02, 0)
	headerPad.PaddingRight = UDim.new(0.02, 0)
	headerPad.PaddingTop = UDim.new(0.06, 0)
	headerPad.PaddingBottom = UDim.new(0.06, 0)
	headerPad.Parent = header

	local list = Instance.new("Frame")
	list.Name = "RankingList"
	list.Size = UDim2.fromScale(1, 0.58)
	list.Position = UDim2.fromScale(0, 0.25)
	list.BackgroundTransparency = 1
	list.Parent = root

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.Padding = UDim.new(0.04, 0)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = list

	for i, rowSpec in ipairs(PLACEHOLDER_ROWS) do
		local row = Instance.new("Frame")
		row.Name = rowSpec.name
		row.LayoutOrder = i
		row.Size = UDim2.fromScale(1, 0.215)
		row.BackgroundColor3 = SchoolPalette.UIv4.CreamCardBorder
		row.BackgroundTransparency = 0.55
		row.BorderSizePixel = 0
		row.Parent = list

		local stripe = Instance.new("Frame")
		stripe.Name = "ClubAccent"
		stripe.Size = UDim2.fromScale(0.025, 1)
		stripe.BackgroundColor3 = rowSpec.accent
		stripe.BorderSizePixel = 0
		stripe.Parent = row

		local lbl = Instance.new("TextLabel")
		lbl.Name = "RowLabel"
		lbl.Size = UDim2.fromScale(0.94, 1)
		lbl.Position = UDim2.fromScale(0.045, 0)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.GothamMedium
		lbl.Text = rowSpec.text
		lbl.TextColor3 = SchoolPalette.UIv4.SlateText
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.TextScaled = true
		lbl.TextWrapped = true
		lbl.Parent = row
	end

	local footer = Instance.new("TextLabel")
	footer.Name = "FooterLabel"
	footer.Size = UDim2.fromScale(1, 0.13)
	footer.Position = UDim2.fromScale(0, 0.87)
	footer.BackgroundColor3 = SchoolPalette.UIv4.PrimaryIndigo
	footer.BorderSizePixel = 0
	footer.Font = Enum.Font.GothamBold
	footer.Text = FOOTER_TEXT
	footer.TextColor3 = Color3.fromRGB(255, 255, 255)
	footer.TextScaled = true
	footer.TextWrapped = true
	footer.Parent = root

	return gui
end

-- Builds the SDN Cimpon club & extracurricular corner board (14 Parts total, 0.60 x 2.80 m).
function ClubCornerBuilder.build(mapRoot: Folder): Folder?
	local existing = mapRoot:FindFirstChild(FOLDER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME

	local model = Instance.new("Model")
	model.Name = MODEL_NAME
	model:SetAttribute("ClubCorner", true)
	model:SetAttribute("InteractiveKind", "club_board")
	model:SetAttribute("HighlightColorHex", HIGHLIGHT_COLOR_HEX)
	model:SetAttribute("LandmarkInfo", "Sudut Klub & Ekskul SDN Cimpon")
	model.Parent = folder

	local baseCf = CFrame.new(CENTER_M * STUDS_PER_METER) * CFrame.Angles(0, YAW_RAD, 0)
	local woodColor = SchoolPalette.Exterior.WoodFrame
	local woodTrimColor = SchoolPalette.Exterior.WoodDoor

	-- Part 1: Concrete base plinth defining the verified 0.60 x 2.80 m footprint
	makeLocalBox(
		model,
		"BasePlinth",
		baseCf,
		Vector3.new(PLINTH_W_M, PLINTH_H_M, PLINTH_D_M),
		Vector3.new(0, PLINTH_H_M / 2, 0),
		SchoolPalette.Exterior.DarkCharcoalPlinth,
		SchoolPalette.Materials.Plinth,
		true,
		true
	)

	-- Parts 2-3: 2 wooden standing posts supporting the header bar
	for _, side in ipairs({ -1, 1 }) do
		local suffix = if side < 0 then "L" else "R"
		makeLocalBox(
			model,
			"Post" .. suffix,
			baseCf,
			Vector3.new(POST_SIZE_M, POST_H_M, POST_SIZE_M),
			Vector3.new(side * POST_OFFSET_X_M, PLINTH_H_M + POST_H_M / 2, 0),
			woodColor,
			SchoolPalette.Materials.Wood,
			true,
			true
		)
	end

	-- Parts 4-5: 2 compact wooden trim caps on top of the header bar above each post
	local capY = HEADER_Y_M + HEADER_H_M + HEADER_CAP_H_M + 0.035
	for _, side in ipairs({ -1, 1 }) do
		local suffix = if side < 0 then "L" else "R"
		makeLocalBox(
			model,
			"TrimCap" .. suffix,
			baseCf,
			Vector3.new(0.18, 0.07, 0.18),
			Vector3.new(side * POST_OFFSET_X_M, capY, HEADER_Z_OFFSET_M),
			woodTrimColor,
			SchoolPalette.Materials.Wood,
			false,
			false
		)
	end

	-- Part 6: Wooden backboard frame spanning between the two posts
	makeLocalBox(
		model,
		"BoardFrame",
		baseCf,
		Vector3.new(BOARD_W_M, BOARD_H_M, 0.10),
		Vector3.new(0, BOARD_BOTTOM_Y_M + BOARD_H_M / 2, 0),
		woodColor,
		SchoolPalette.Materials.Wood,
		true,
		true
	)

	-- Part 7: Front display panel hosting ClubBoardGui (facing -X west) and ClubBoardPrompt
	local displayPanel = makeLocalBox(
		model,
		"DisplayPanel",
		baseCf,
		Vector3.new(DISPLAY_W_M, DISPLAY_H_M, 0.04),
		Vector3.new(0, BOARD_BOTTOM_Y_M + BOARD_H_M / 2, -0.065),
		SchoolPalette.UIv4.CreamCard,
		SchoolPalette.Materials.Ceramic,
		false,
		false
	)
	buildSurfaceGui(displayPanel)

	-- Part 8: Compact wooden bottom trim lip beneath the info board
	makeLocalBox(
		model,
		"BottomTrim",
		baseCf,
		Vector3.new(BOARD_W_M + 0.10, 0.06, 0.16),
		Vector3.new(0, BOARD_BOTTOM_Y_M - 0.03, -0.02),
		woodTrimColor,
		SchoolPalette.Materials.Wood,
		false,
		false
	)

	-- Part 9: Teal header bar crowning the two posts
	makeLocalBox(
		model,
		"HeaderBar",
		baseCf,
		Vector3.new(2.64, HEADER_H_M, 0.34),
		Vector3.new(0, HEADER_Y_M + HEADER_H_M / 2, HEADER_Z_OFFSET_M),
		SchoolPalette.UIv4.PrimaryTeal,
		SchoolPalette.Materials.Ceramic,
		true,
		true
	)

	-- Part 10: Wooden roof trim cap over header bar
	makeLocalBox(
		model,
		"HeaderCap",
		baseCf,
		Vector3.new(2.76, HEADER_CAP_H_M, 0.44),
		Vector3.new(0, HEADER_Y_M + HEADER_H_M + HEADER_CAP_H_M / 2, HEADER_Z_OFFSET_M),
		woodTrimColor,
		SchoolPalette.Materials.Wood,
		false,
		false
	)

	-- Parts 11-14: 4 colored mini club pennants hanging clear above the display panel
	for _, pennant in ipairs(PENNANTS) do
		makeLocalBox(
			model,
			pennant.name,
			baseCf,
			Vector3.new(0.36, 0.22, 0.03),
			Vector3.new(pennant.offsetXM, HEADER_Y_M - 0.11, -0.14),
			pennant.color,
			SchoolPalette.Materials.Carpet,
			false,
			false
		)
	end

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = PROMPT_NAME
	prompt.ObjectText = "Sudut Klub SDN Cimpon"
	prompt.ActionText = "Lihat Klub"
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = displayPanel

	model.PrimaryPart = displayPanel
	CollectionService:AddTag(model, TAG_INTERACTIVE)

	folder.Parent = mapRoot
	return folder
end

return ClubCornerBuilder
