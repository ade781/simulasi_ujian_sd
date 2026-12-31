--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local Types = require(Shared:WaitForChild("Types"))

local MapUtils = require(script.Parent.MapUtils)

local TournamentBoardBuilder = {}

local STUDS_PER_METER = Config.STUDS_PER_METER
local BOARD_MODEL_NAME = "TournamentBoard"

-- Tucked cleanly against the east fence north of the main gate, facing West (-X)
-- toward players entering the courtyard. Footprint: X = -0.85..-0.35, Z = -4.93..-2.83.
-- Clear of PlanterEastNorthNear (Z<=-5.20), GateLeafNorth (Z=-2.52), WingWallNorth (X>=0.14),
-- and open courtyard (X<=-1.80).
local BOARD_X_M = -0.60
local BOARD_Z_M = -3.88
local BOARD_YAW_RAD = math.pi / 2

-- Dimensions in meters; board bottom references Config.FLOOR_ELEVATION_M for clean eye-line.
local BOARD_W_M = 1.68
local BOARD_H_M = 1.06
local BOARD_BOTTOM_Y_M = Config.FLOOR_ELEVATION_M + 0.25
local BOARD_TOP_Y_M = BOARD_BOTTOM_Y_M + BOARD_H_M
local POST_OFFSET_X_M = BOARD_W_M / 2 + 0.08
local POST_HEIGHT_M = BOARD_TOP_Y_M + 0.16

local DEFAULT_HEADER_TEXT = "PAPAN JUARA & TURNAMEN SDN CIMPON"
local DEFAULT_CHAMPION_TEXT = "Belum ada juara turnamen — ayo ikut!"
local DEFAULT_TOP_TEXT = "Belum ada peringkat minggu ini — ayo ikut kuis & turnamen!"
local DEFAULT_STATUS_TEXT = "Turnamen Kelas aktif tiap jam Istirahat"

local MAX_DISPLAYED_ENTRIES = 5
local BRASS_COLOR = Color3.fromRGB(214, 174, 62)

local function buildSurfaceGui(displayPanel: Part): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = "TournamentBoardGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 80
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
	pad.PaddingLeft = UDim.new(0.04, 0)
	pad.PaddingRight = UDim.new(0.04, 0)
	pad.PaddingTop = UDim.new(0.04, 0)
	pad.PaddingBottom = UDim.new(0.04, 0)
	pad.Parent = root

	local header = Instance.new("TextLabel")
	header.Name = "HeaderLabel"
	header.Size = UDim2.fromScale(1, 0.18)
	header.Position = UDim2.fromScale(0, 0)
	header.BackgroundColor3 = SchoolPalette.UIv4.PrimaryTeal
	header.BorderSizePixel = 0
	header.Font = Enum.Font.GothamBold
	header.Text = DEFAULT_HEADER_TEXT
	header.TextColor3 = Color3.fromRGB(255, 255, 255)
	header.TextScaled = true
	header.TextWrapped = true
	header.Parent = root

	local champion = Instance.new("TextLabel")
	champion.Name = "ChampionLabel"
	champion.Size = UDim2.fromScale(1, 0.17)
	champion.Position = UDim2.fromScale(0, 0.20)
	champion.BackgroundColor3 = Color3.fromRGB(254, 243, 199)
	champion.BorderSizePixel = 0
	champion.Font = Enum.Font.GothamBold
	champion.Text = DEFAULT_CHAMPION_TEXT
	champion.TextColor3 = SchoolPalette.UIv4.SlateText
	champion.TextScaled = true
	champion.TextWrapped = true
	champion.Parent = root

	local topPlayers = Instance.new("TextLabel")
	topPlayers.Name = "TopPlayersLabel"
	topPlayers.Size = UDim2.fromScale(1, 0.45)
	topPlayers.Position = UDim2.fromScale(0, 0.39)
	topPlayers.BackgroundTransparency = 1
	topPlayers.Font = Enum.Font.GothamMedium
	topPlayers.Text = DEFAULT_TOP_TEXT
	topPlayers.TextColor3 = SchoolPalette.UIv4.SlateText
	topPlayers.TextXAlignment = Enum.TextXAlignment.Left
	topPlayers.TextYAlignment = Enum.TextYAlignment.Top
	topPlayers.TextScaled = true
	topPlayers.TextWrapped = true
	topPlayers.Parent = root

	local topConstraint = Instance.new("UITextSizeConstraint")
	topConstraint.MaxTextSize = 24
	topConstraint.MinTextSize = 10
	topConstraint.Parent = topPlayers

	local status = Instance.new("TextLabel")
	status.Name = "StatusLabel"
	status.Size = UDim2.fromScale(1, 0.12)
	status.Position = UDim2.fromScale(0, 0.87)
	status.BackgroundColor3 = SchoolPalette.UIv4.PrimaryIndigo
	status.BorderSizePixel = 0
	status.Font = Enum.Font.GothamBold
	status.Text = DEFAULT_STATUS_TEXT
	status.TextColor3 = Color3.fromRGB(255, 255, 255)
	status.TextScaled = true
	status.TextWrapped = true
	status.Parent = root

	return gui
end

local function formatChampionText(championName: string?, championScore: number?): string
	if championName == nil or championName == "" then
		return DEFAULT_CHAMPION_TEXT
	end
	if championScore ~= nil then
		return string.format("Juara: %s (%d poin)", championName, math.floor(championScore))
	end
	return "Juara: " .. championName
end

local function formatTopPlayersText(topEntries: { Types.WeeklyRankEntry }): string
	local count = math.min(MAX_DISPLAYED_ENTRIES, #topEntries)
	if count == 0 then
		return DEFAULT_TOP_TEXT
	end
	local lines = table.create(count)
	for i = 1, count do
		local entry = topEntries[i]
		local rankNum = if entry.rank > 0 then entry.rank else i
		lines[i] = string.format(
			"%d. %s — %d poin",
			rankNum,
			entry.displayName,
			math.floor(entry.points)
		)
	end
	return table.concat(lines, "\n")
end

-- Builds the standing tournament & weekly leaderboard bulletin board (10 Parts total).
function TournamentBoardBuilder.build(parent: Instance): Model
	local existing = parent:FindFirstChild(BOARD_MODEL_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local model = Instance.new("Model")
	model.Name = BOARD_MODEL_NAME
	model:SetAttribute("TournamentBoard", true)
	model:SetAttribute("LandmarkInfo", "Papan Juara & Turnamen Kelas SDN Cimpon (Ranking Mingguan)")

	local woodColor = SchoolPalette.Exterior.WoodFrame
	local plinthColor = SchoolPalette.Exterior.DarkCharcoalPlinth
	local tealColor = SchoolPalette.UIv4.PrimaryTeal
	local creamColor = SchoolPalette.UIv4.CreamCard

	-- Parts 1-4: 2 concrete foot bases + 2 wooden standing posts
	for _, side in ipairs({ -1, 1 }) do
		local suffix = if side < 0 then "L" else "R"
		local px = side * POST_OFFSET_X_M
		MapUtils.makeBoxM(
			model,
			"Foot" .. suffix,
			px - 0.13,
			-0.13,
			px + 0.13,
			0.13,
			0,
			0.10,
			plinthColor,
			SchoolPalette.Materials.Plinth,
			true
		)
		MapUtils.makeBoxM(
			model,
			"Post" .. suffix,
			px - 0.055,
			-0.055,
			px + 0.055,
			0.055,
			0.10,
			POST_HEIGHT_M - 0.10,
			woodColor,
			SchoolPalette.Materials.Wood,
			true
		)
	end

	-- Part 5: Wooden backboard panel
	MapUtils.makeBoxM(
		model,
		"Backboard",
		-BOARD_W_M / 2 - 0.06,
		-0.045,
		BOARD_W_M / 2 + 0.06,
		0.055,
		BOARD_BOTTOM_Y_M - 0.06,
		BOARD_H_M + 0.12,
		woodColor,
		SchoolPalette.Materials.Wood,
		true
	)

	-- Part 6: Front display panel hosting SurfaceGui and ProximityPrompt
	local displayPanel = MapUtils.makeBoxM(
		model,
		"DisplayPanel",
		-BOARD_W_M / 2,
		-0.065,
		BOARD_W_M / 2,
		-0.035,
		BOARD_BOTTOM_Y_M,
		BOARD_H_M,
		creamColor,
		Enum.Material.SmoothPlastic,
		false
	)
	displayPanel.CastShadow = false

	-- Parts 7-8: Teal-accented pitched header canopy strips
	local canopyFront = MapUtils.makeBoxM(
		model,
		"CanopyFront",
		-BOARD_W_M / 2 - 0.18,
		-0.25,
		BOARD_W_M / 2 + 0.18,
		0.02,
		BOARD_TOP_Y_M + 0.12,
		0.06,
		tealColor,
		Enum.Material.SmoothPlastic,
		false
	)
	canopyFront.CFrame *= CFrame.Angles(math.rad(-16), 0, 0)
	canopyFront.CastShadow = false

	local canopyBack = MapUtils.makeBoxM(
		model,
		"CanopyBack",
		-BOARD_W_M / 2 - 0.18,
		-0.02,
		BOARD_W_M / 2 + 0.18,
		0.25,
		BOARD_TOP_Y_M + 0.12,
		0.06,
		tealColor,
		Enum.Material.SmoothPlastic,
		false
	)
	canopyBack.CFrame *= CFrame.Angles(math.rad(16), 0, 0)
	canopyBack.CastShadow = false

	-- Part 9: Teal top trim strip above display frame
	local headerStrip = MapUtils.makeBoxM(
		model,
		"HeaderAccentStrip",
		-BOARD_W_M / 2,
		-0.075,
		BOARD_W_M / 2,
		-0.045,
		BOARD_TOP_Y_M,
		0.06,
		tealColor,
		Enum.Material.SmoothPlastic,
		false
	)
	headerStrip.CastShadow = false

	-- Part 10: Brass plaque strip along bottom frame
	local plaqueStrip = MapUtils.makeBoxM(
		model,
		"BrassPlaqueStrip",
		-BOARD_W_M / 2 + 0.12,
		-0.08,
		BOARD_W_M / 2 - 0.12,
		-0.045,
		BOARD_BOTTOM_Y_M - 0.055,
		0.05,
		BRASS_COLOR,
		SchoolPalette.Materials.Iron,
		false
	)
	plaqueStrip.CastShadow = false

	buildSurfaceGui(displayPanel)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "TournamentBoardPrompt"
	prompt.ActionText = "Lihat Turnamen"
	prompt.ObjectText = "Papan Juara Sekolah"
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = displayPanel

	-- Pivot from local ground origin (0,0,0) into courtyard before assigning PrimaryPart.
	model.WorldPivot = CFrame.identity
	model:PivotTo(
		CFrame.new(BOARD_X_M * STUDS_PER_METER, 0, BOARD_Z_M * STUDS_PER_METER)
			* CFrame.Angles(0, BOARD_YAW_RAD, 0)
	)
	model.PrimaryPart = displayPanel
	model.Parent = parent

	return model
end

-- Safely updates ChampionLabel and TopPlayersLabel without creating any new Instances.
function TournamentBoardBuilder.updateDisplay(
	board: Instance,
	topEntries: { Types.WeeklyRankEntry },
	championName: string?,
	championScore: number?
): ()
	local gui = board:FindFirstChild("TournamentBoardGui", true)
	if not gui or not gui:IsA("SurfaceGui") then
		return
	end

	local championLabel = gui:FindFirstChild("ChampionLabel", true)
	if championLabel and championLabel:IsA("TextLabel") then
		championLabel.Text = formatChampionText(championName, championScore)
	end

	local topPlayersLabel = gui:FindFirstChild("TopPlayersLabel", true)
	if topPlayersLabel and topPlayersLabel:IsA("TextLabel") then
		topPlayersLabel.Text = formatTopPlayersText(topEntries)
	end
end

return TournamentBoardBuilder
