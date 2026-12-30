--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local Types = require(Shared:WaitForChild("Types"))

local AudioController = require(script.Parent:WaitForChild("AudioController"))

export type ReportTab = "report" | "stats" | "stickers" | "explore" | "settings"

export type ReportCallbacks = {
	onOpenReport: () -> (),
	onSavePreferences: (prefs: Types.PlayerPreferences) -> (),
}

type TextScaleOption = {
	value: number,
	shortLabel: string,
	fullLabel: string,
}

local GUI_NAME = "ReportUI"
local MIN_TOUCH_SIZE = 44

local TEXT_SCALE_OPTIONS: { TextScaleOption } = {
	{ value = 0.9, shortLabel = "Kecil", fullLabel = "Kecil 0.9×" },
	{ value = 1.0, shortLabel = "Normal", fullLabel = "Normal 1.0×" },
	{ value = 1.15, shortLabel = "Besar", fullLabel = "Besar 1.15×" },
	{ value = 1.3, shortLabel = "Ekstra", fullLabel = "Ekstra 1.3×" },
}

local EXPLORE_EMPTY_MESSAGE =
	"Belum ada data jelajah. Mulai berkeliling Dusun Cimpon untuk mencatat progres."

local DEFAULT_EXPLORATION_BADGES: { Types.BadgeProgress } = {
	{
		id = "penjelajah_cimpon",
		title = "Penjelajah Cimpon",
		description = "Kunjungi landmark penting di sekitar Dusun Cimpon dan lingkungan sekolah.",
		unlocked = false,
		progress = 0,
		target = 4,
	},
	{
		id = "ziarah_masjid_darussalam",
		title = "Ziarah Masjid Darussalam",
		description = "Singgah dan jelajahi area Masjid Darussalam di Dusun Cimpon.",
		unlocked = false,
		progress = 0,
		target = 1,
	},
	{
		id = "pengawas_proyek",
		title = "Pengawas Proyek",
		description = "Tinjau area proyek pembangunan di sekitar SDN Cimpon.",
		unlocked = false,
		progress = 0,
		target = 1,
	},
	{
		id = "pejuang_harian",
		title = "Pejuang Harian",
		description = "Selesaikan tantangan harian secara beruntun untuk menjaga semangat belajar.",
		unlocked = false,
		progress = 0,
		target = 1,
	},
	{
		id = "rajin_ibadah",
		title = "Rajin Ibadah",
		description = "Melaksanakan wudhu & shalat di Mushola atau Masjid Darussalam.",
		unlocked = false,
		progress = 0,
		target = 1,
	},
	{
		id = "kutu_buku",
		title = "Sahabat Perpustakaan",
		description = "Meminjam dan membaca buku di Perpustakaan Tunas Ilmu.",
		unlocked = false,
		progress = 0,
		target = 1,
	},
	{
		id = "bugar_olahraga",
		title = "Juara Olahraga",
		description = "Mengikuti senam dan latihan olahraga di halaman sekolah.",
		unlocked = false,
		progress = 0,
		target = 1,
	},
	{
		id = "pramuka_siaga",
		title = "Pramuka Siaga",
		description = "Mengikuti latihan Pramuka dan sandi Morse/Semaphore di SDN Cimpon.",
		unlocked = false,
		progress = 0,
		target = 1,
	},
	{
		id = "penantang_ulung",
		title = "Penantang Ulung",
		description = "Menyelesaikan pertandingan Duel Kuis 1v1 pertama.",
		unlocked = false,
		progress = 0,
		target = 1,
	},
	{
		id = "juara_duel_5",
		title = "Juara Duel 5×",
		description = "Memenangkan 5 pertandingan Duel Kuis 1v1.",
		unlocked = false,
		progress = 0,
		target = 5,
	},
	{
		id = "penjaga_dusun_cimpon",
		title = "Penjaga Dusun Cimpon",
		description = "Menyelesaikan seluruh bab Main Story Arc Dusun Cimpon.",
		unlocked = false,
		progress = 0,
		target = 1,
	},
}

local Colors = {
	HeaderBg = Color3.fromRGB(34, 88, 60),
	HeaderSubtitle = Color3.fromRGB(208, 236, 216),
	CardBg = Color3.fromRGB(246, 249, 246),
	SurfaceWhite = SchoolPalette.Interior.WhiteboardSurface,
	SurfaceMuted = Color3.fromRGB(234, 240, 235),
	Border = Color3.fromRGB(194, 212, 198),
	BorderStrong = Color3.fromRGB(130, 174, 142),
	TextPrimary = Color3.fromRGB(30, 42, 36),
	TextSecondary = Color3.fromRGB(84, 102, 92),
	TextMuted = Color3.fromRGB(122, 136, 128),
	Primary = Color3.fromRGB(38, 118, 72),
	PrimaryHover = Color3.fromRGB(30, 96, 58),
	PrimarySoft = Color3.fromRGB(218, 242, 224),
	AccentMint = SchoolPalette.Exterior.MintWall,
	HudChipBg = Color3.fromRGB(26, 38, 32),
	HudChipBorder = Color3.fromRGB(116, 174, 136),
	HudGearBg = Color3.fromRGB(244, 248, 245),
	ScoreGreen = Color3.fromRGB(32, 136, 72),
	ScoreGreenSoft = Color3.fromRGB(220, 244, 228),
	ScoreAmber = Color3.fromRGB(194, 118, 14),
	ScoreAmberSoft = Color3.fromRGB(254, 240, 208),
	ScoreRed = Color3.fromRGB(192, 54, 54),
	ScoreRedSoft = Color3.fromRGB(252, 224, 224),
	Gold = Color3.fromRGB(214, 158, 24),
	GoldSoft = Color3.fromRGB(255, 248, 222),
	GoldBorder = Color3.fromRGB(226, 180, 62),
	LockedBg = Color3.fromRGB(234, 238, 235),
	LockedBorder = Color3.fromRGB(200, 208, 202),
	LockedIcon = Color3.fromRGB(160, 170, 164),
	CloseBg = Color3.fromRGB(255, 255, 255),
	CloseText = Color3.fromRGB(156, 46, 46),
	Backdrop = Color3.fromRGB(14, 20, 18),
	White = Color3.fromRGB(255, 255, 255),
}

local subjectLabelMap: { [string]: string } = {}
for _, subj in ipairs(Config.SUBJECTS) do
	subjectLabelMap[subj.code] = subj.label
end

local examTypeLabelMap: { [string]: string } = {}
for _, examTypeDef in ipairs(Config.EXAM_TYPES) do
	examTypeLabelMap[examTypeDef.code] = examTypeDef.label
end

local ReportUI = {}

local initialized = false
local modalOpen = false
local hudVisible = true
local activeTab: ReportTab = "report"
local pendingTab: ReportTab? = nil
local selectedGrade: number? = nil
local currentCallbacks: ReportCallbacks? = nil
local currentData: Types.PlayerSaveData? = nil
local savedPrefs: Types.PlayerPreferences = {
	audioVolume = Config.DEFAULT_PREFERENCES.audioVolume,
	textScale = Config.DEFAULT_PREFERENCES.textScale,
}
local draftPrefs: Types.PlayerPreferences = {
	audioVolume = Config.DEFAULT_PREFERENCES.audioVolume,
	textScale = Config.DEFAULT_PREFERENCES.textScale,
}
local isDraggingSlider = false
local saveNoticeToken = 0
local explorationBadges: { Types.BadgeProgress } = {}
local explorationStatusMessage: string? = nil
local isFetchingExploration = false

local hudContainer: Frame? = nil
local modalRoot: Frame? = nil
local tabButtons: { [ReportTab]: TextButton } = {}
local tabIndicators: { [ReportTab]: Frame } = {}
local tabPanels: { [ReportTab]: Frame } = {}

-- Tab Rapor references
local statTotalLabel: TextLabel? = nil
local statStickersLabel: TextLabel? = nil
local statAvgLabel: TextLabel? = nil
local gradeFilterButtons: { [number]: TextButton } = {}
local scoresScroll: ScrollingFrame? = nil

-- Tab Statistik references
local statsTotalLabel: TextLabel? = nil
local statsAvgLabel: TextLabel? = nil
local statsHighestLabel: TextLabel? = nil
local statsBarsScroll: ScrollingFrame? = nil

-- Tab Stiker references
local stickerProgressLabel: TextLabel? = nil
local stickerProgressFill: Frame? = nil
local stickerScroll: ScrollingFrame? = nil
local stickerGridLayout: UIGridLayout? = nil

-- Tab Jelajah references
local exploreProgressLabel: TextLabel? = nil
local exploreProgressFill: Frame? = nil
local exploreStatusLabel: TextLabel? = nil
local exploreScroll: ScrollingFrame? = nil

-- Tab Pengaturan references
local volumeValueLabel: TextLabel? = nil
local sliderTrackButton: TextButton? = nil
local sliderFillFrame: Frame? = nil
local sliderKnobFrame: Frame? = nil
local textScaleValueLabel: TextLabel? = nil
local textScaleButtons: { [number]: TextButton } = {}
local previewQuestionLabel: TextLabel? = nil
local saveStatusLabel: TextLabel? = nil

local connections: { RBXScriptConnection } = {}

local function addCorner(parent: GuiObject, radiusPx: number): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radiusPx)
	corner.Parent = parent
	return corner
end

local function addStroke(parent: GuiObject, color: Color3, thickness: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = color
	stroke.Thickness = thickness or 1
	stroke.Parent = parent
	return stroke
end

local function addPadding(
	parent: GuiObject,
	top: number,
	right: number,
	bottom: number,
	left: number
): UIPadding
	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, top)
	padding.PaddingRight = UDim.new(0, right)
	padding.PaddingBottom = UDim.new(0, bottom)
	padding.PaddingLeft = UDim.new(0, left)
	padding.Parent = parent
	return padding
end

local function makeLabel(
	parent: Instance,
	text: string,
	textSize: number,
	color: Color3,
	font: Enum.Font,
	xAlign: Enum.TextXAlignment?
): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextSize = textSize
	label.TextColor3 = color
	label.Font = font
	label.TextXAlignment = xAlign or Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.Parent = parent
	return label
end

local function makeButton(
	parent: Instance,
	text: string,
	bgColor: Color3,
	textColor: Color3,
	textSize: number,
	font: Enum.Font?
): TextButton
	local button = Instance.new("TextButton")
	button.AutoButtonColor = true
	button.BackgroundColor3 = bgColor
	button.BorderSizePixel = 0
	button.Text = text
	button.TextColor3 = textColor
	button.TextSize = textSize
	button.Font = font or Enum.Font.GothamBold
	button.Parent = parent
	return button
end

local function clampVolume(vol: number): number
	if vol ~= vol then
		return Config.DEFAULT_PREFERENCES.audioVolume
	end
	return math.clamp(math.floor(vol * 100 + 0.5) / 100, 0, 1)
end

local function normalizeTextScale(scale: number): number
	if scale ~= scale then
		return Config.DEFAULT_PREFERENCES.textScale
	end
	local closest = TEXT_SCALE_OPTIONS[2].value
	local bestDiff = math.huge
	for _, opt in ipairs(TEXT_SCALE_OPTIONS) do
		local diff = math.abs(scale - opt.value)
		if diff < bestDiff then
			bestDiff = diff
			closest = opt.value
		end
	end
	return closest
end

local function getTextScaleOption(scale: number): TextScaleOption
	for _, opt in ipairs(TEXT_SCALE_OPTIONS) do
		if math.abs(opt.value - scale) < 0.01 then
			return opt
		end
	end
	return TEXT_SCALE_OPTIONS[2]
end

local function getSubjectLabel(code: string): string
	return subjectLabelMap[code] or code
end

local function getExamTypeLabel(code: string): string
	return examTypeLabelMap[code] or string.upper(code)
end

local function getModeLabel(mode: Types.ExamMode): string
	if mode == "real" then
		return "Asli"
	end
	return "Cepat"
end

local function getScoreColors(score: number): (Color3, Color3)
	if score >= 75 then
		return Colors.ScoreGreen, Colors.ScoreGreenSoft
	elseif score >= 50 then
		return Colors.ScoreAmber, Colors.ScoreAmberSoft
	else
		return Colors.ScoreRed, Colors.ScoreRedSoft
	end
end

local function clearDynamicChildren(container: GuiObject): ()
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function playClick(): ()
	AudioController.playSfx("ui_click")
end

local function drawGearIcon(parent: GuiObject, iconColor: Color3, holeColor: Color3): ()
	local iconRoot = Instance.new("Frame")
	iconRoot.Name = "GearIcon"
	iconRoot.AnchorPoint = Vector2.new(0.5, 0.5)
	iconRoot.Position = UDim2.fromScale(0.5, 0.5)
	iconRoot.Size = UDim2.fromOffset(22, 22)
	iconRoot.BackgroundTransparency = 1
	iconRoot.Parent = parent

	for i = 0, 3 do
		local tooth = Instance.new("Frame")
		tooth.Name = "Tooth" .. tostring(i)
		tooth.AnchorPoint = Vector2.new(0.5, 0.5)
		tooth.Position = UDim2.fromScale(0.5, 0.5)
		tooth.Size = UDim2.fromOffset(6, 22)
		tooth.Rotation = i * 45
		tooth.BackgroundColor3 = iconColor
		tooth.BorderSizePixel = 0
		tooth.ZIndex = parent.ZIndex + 1
		addCorner(tooth, 2)
		tooth.Parent = iconRoot
	end

	local body = Instance.new("Frame")
	body.Name = "GearBody"
	body.AnchorPoint = Vector2.new(0.5, 0.5)
	body.Position = UDim2.fromScale(0.5, 0.5)
	body.Size = UDim2.fromOffset(16, 16)
	body.BackgroundColor3 = iconColor
	body.BorderSizePixel = 0
	body.ZIndex = parent.ZIndex + 2
	addCorner(body, 8)
	body.Parent = iconRoot

	local hole = Instance.new("Frame")
	hole.Name = "GearHole"
	hole.AnchorPoint = Vector2.new(0.5, 0.5)
	hole.Position = UDim2.fromScale(0.5, 0.5)
	hole.Size = UDim2.fromOffset(7, 7)
	hole.BackgroundColor3 = holeColor
	hole.BorderSizePixel = 0
	hole.ZIndex = parent.ZIndex + 3
	addCorner(hole, 4)
	hole.Parent = iconRoot
end

local function drawStickerEmblem(parent: GuiObject, unlocked: boolean): ()
	local badge = Instance.new("Frame")
	badge.Name = "Emblem"
	badge.Size = UDim2.fromOffset(42, 42)
	badge.BackgroundColor3 = if unlocked then Colors.Gold else Colors.LockedIcon
	badge.BorderSizePixel = 0
	addCorner(badge, 21)
	addStroke(badge, if unlocked then Color3.fromRGB(244, 212, 110) else Colors.LockedBorder, 2)
	badge.Parent = parent

	for rot = 0, 45, 45 do
		local starPart = Instance.new("Frame")
		starPart.Name = "Star" .. tostring(rot)
		starPart.AnchorPoint = Vector2.new(0.5, 0.5)
		starPart.Position = UDim2.fromScale(0.5, 0.5)
		starPart.Size = UDim2.fromOffset(16, 16)
		starPart.Rotation = rot
		starPart.BackgroundColor3 = if unlocked then Colors.White else Color3.fromRGB(218, 224, 220)
		starPart.BorderSizePixel = 0
		addCorner(starPart, 2)
		starPart.Parent = badge
	end

	local centerDot = Instance.new("Frame")
	centerDot.Name = "CenterDot"
	centerDot.AnchorPoint = Vector2.new(0.5, 0.5)
	centerDot.Position = UDim2.fromScale(0.5, 0.5)
	centerDot.Size = UDim2.fromOffset(8, 8)
	centerDot.BackgroundColor3 = if unlocked then Colors.ScoreGreen else Colors.LockedIcon
	centerDot.BorderSizePixel = 0
	addCorner(centerDot, 4)
	centerDot.Parent = badge
end

local function countUnlockedAchievements(data: Types.PlayerSaveData): number
	local unlocked = 0
	local achievements = data.achievements
	if type(achievements) == "table" then
		for _, def in ipairs(Config.ACHIEVEMENTS) do
			if achievements[def.id] == true then
				unlocked += 1
			end
		end
	end
	return unlocked
end

local function collectSortedScores(data: Types.PlayerSaveData): { Types.BestScoreEntry }
	local list: { Types.BestScoreEntry } = {}
	if type(data.bestScores) == "table" then
		for _, entry in pairs(data.bestScores) do
			table.insert(list, entry)
		end
	end

	table.sort(list, function(a: Types.BestScoreEntry, b: Types.BestScoreEntry): boolean
		if a.grade ~= b.grade then
			return a.grade < b.grade
		end
		if a.semester ~= b.semester then
			return a.semester < b.semester
		end
		local labelA = getSubjectLabel(a.subject)
		local labelB = getSubjectLabel(b.subject)
		if labelA ~= labelB then
			return labelA < labelB
		end
		if a.examType ~= b.examType then
			return a.examType < b.examType
		end
		return a.mode < b.mode
	end)

	return list
end

local function updateGradeFilterVisuals(): ()
	for gradeKey, btn in pairs(gradeFilterButtons) do
		local isSelected = (gradeKey == 0 and selectedGrade == nil) or (gradeKey == selectedGrade)
		if isSelected then
			btn.BackgroundColor3 = Colors.Primary
			btn.TextColor3 = Colors.White
		else
			btn.BackgroundColor3 = Colors.SurfaceWhite
			btn.TextColor3 = Colors.TextPrimary
		end
		local stroke = btn:FindFirstChildOfClass("UIStroke")
		if stroke ~= nil then
			stroke.Color = if isSelected then Colors.Primary else Colors.Border
		end
	end
end

local function renderEmptyState(parent: ScrollingFrame, titleText: string, subtitleText: string): ()
	local box = Instance.new("Frame")
	box.Name = "EmptyState"
	box.Size = UDim2.new(1, -6, 0, 140)
	box.BackgroundColor3 = Colors.SurfaceWhite
	box.BorderSizePixel = 0
	addCorner(box, 12)
	addStroke(box, Colors.Border, 1)
	addPadding(box, 20, 20, 20, 20)
	box.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 6)
	layout.Parent = box

	local iconChip = Instance.new("Frame")
	iconChip.Name = "IconChip"
	iconChip.Size = UDim2.fromOffset(36, 36)
	iconChip.BackgroundColor3 = Colors.PrimarySoft
	iconChip.BorderSizePixel = 0
	addCorner(iconChip, 18)
	iconChip.Parent = box

	local iconText = makeLabel(
		iconChip,
		"SD",
		13,
		Colors.Primary,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	iconText.Size = UDim2.fromScale(1, 1)

	local title = makeLabel(
		box,
		titleText,
		15,
		Colors.TextPrimary,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	title.Size = UDim2.new(1, 0, 0, 22)
	title.TextWrapped = true

	local subtitle = makeLabel(
		box,
		subtitleText,
		13,
		Colors.TextSecondary,
		Enum.Font.Gotham,
		Enum.TextXAlignment.Center
	)
	subtitle.Size = UDim2.new(1, 0, 0, 36)
	subtitle.TextWrapped = true
end

local function renderReportTab(): ()
	local data = currentData
	local scroll = scoresScroll
	if data == nil or scroll == nil then
		return
	end

	local allScores = collectSortedScores(data)
	local totalUnlocked = countUnlockedAchievements(data)

	local avgText = "—"
	if #allScores > 0 then
		local sum = 0
		for _, entry in ipairs(allScores) do
			sum += entry.score
		end
		avgText = tostring(math.floor(sum / #allScores + 0.5))
	end

	if statTotalLabel ~= nil then
		statTotalLabel.Text = tostring(data.totalExams or 0)
	end
	if statStickersLabel ~= nil then
		statStickersLabel.Text = string.format("%d / %d", totalUnlocked, #Config.ACHIEVEMENTS)
	end
	if statAvgLabel ~= nil then
		statAvgLabel.Text = avgText
	end

	updateGradeFilterVisuals()
	clearDynamicChildren(scroll)

	local filtered: { Types.BestScoreEntry } = {}
	for _, entry in ipairs(allScores) do
		if selectedGrade == nil or entry.grade == selectedGrade then
			table.insert(filtered, entry)
		end
	end

	if #allScores == 0 then
		renderEmptyState(
			scroll,
			"Belum ada nilai ujian",
			"Masuk ke ruang kelas dan selesaikan simulasi ujian pertamamu untuk mengisi rapor."
		)
		return
	end

	if #filtered == 0 and selectedGrade ~= nil then
		renderEmptyState(
			scroll,
			string.format("Belum ada nilai Kelas %d", selectedGrade),
			'Pilih filter "Semua" atau selesaikan paket ujian di ruang kelas ini.'
		)
		return
	end

	for index, entry in ipairs(filtered) do
		local badgeColor, softBg = getScoreColors(entry.score)
		local row = Instance.new("Frame")
		row.Name = string.format("ScoreRow_%03d", index)
		row.LayoutOrder = index
		row.Size = UDim2.new(1, -6, 0, 74)
		row.AutomaticSize = Enum.AutomaticSize.Y
		row.BackgroundColor3 = Colors.SurfaceWhite
		row.BorderSizePixel = 0
		addCorner(row, 12)
		addStroke(row, Colors.Border, 1)
		addPadding(row, 10, 12, 10, 12)
		row.Parent = scroll

		local rowLayout = Instance.new("UIListLayout")
		rowLayout.FillDirection = Enum.FillDirection.Horizontal
		rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		rowLayout.Padding = UDim.new(0, 10)
		rowLayout.Parent = row

		-- Left details column
		local infoCol = Instance.new("Frame")
		infoCol.Name = "Info"
		infoCol.BackgroundTransparency = 1
		infoCol.Size = UDim2.new(1, -86, 0, 0)
		infoCol.AutomaticSize = Enum.AutomaticSize.Y
		infoCol.LayoutOrder = 1
		infoCol.Parent = row

		local infoLayout = Instance.new("UIListLayout")
		infoLayout.FillDirection = Enum.FillDirection.Vertical
		infoLayout.Padding = UDim.new(0, 4)
		infoLayout.Parent = infoCol

		local subjectTitle = makeLabel(
			infoCol,
			getSubjectLabel(entry.subject),
			15,
			Colors.TextPrimary,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		subjectTitle.Size = UDim2.new(1, 0, 0, 20)
		subjectTitle.TextTruncate = Enum.TextTruncate.AtEnd

		local metaText = string.format(
			"Kelas %d  •  Semester %d  •  %s",
			entry.grade,
			entry.semester,
			getExamTypeLabel(entry.examType)
		)
		local metaLabel = makeLabel(
			infoCol,
			metaText,
			12,
			Colors.TextSecondary,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Left
		)
		metaLabel.Size = UDim2.fromScale(1, 0)
		metaLabel.AutomaticSize = Enum.AutomaticSize.Y
		metaLabel.TextWrapped = true

		local chipsRow = Instance.new("Frame")
		chipsRow.Name = "Chips"
		chipsRow.BackgroundTransparency = 1
		chipsRow.Size = UDim2.new(1, 0, 0, 20)
		chipsRow.Parent = infoCol

		local chipsLayout = Instance.new("UIListLayout")
		chipsLayout.FillDirection = Enum.FillDirection.Horizontal
		chipsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		chipsLayout.Padding = UDim.new(0, 6)
		chipsLayout.Parent = chipsRow

		local modeBadge = Instance.new("Frame")
		modeBadge.Name = "ModeBadge"
		modeBadge.AutomaticSize = Enum.AutomaticSize.X
		modeBadge.Size = UDim2.fromOffset(0, 20)
		modeBadge.BackgroundColor3 = if entry.mode == "real"
			then Colors.PrimarySoft
			else Colors.SurfaceMuted
		modeBadge.BorderSizePixel = 0
		addCorner(modeBadge, 6)
		addPadding(modeBadge, 0, 8, 0, 8)
		modeBadge.Parent = chipsRow

		local modeLabel = makeLabel(
			modeBadge,
			"Mode " .. getModeLabel(entry.mode),
			11,
			if entry.mode == "real" then Colors.Primary else Colors.TextSecondary,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		modeLabel.AutomaticSize = Enum.AutomaticSize.X
		modeLabel.Size = UDim2.fromScale(0, 1)

		local countLabel = makeLabel(
			chipsRow,
			string.format("Benar %d/%d", entry.correctCount, entry.totalCount),
			11,
			Colors.TextMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Left
		)
		countLabel.AutomaticSize = Enum.AutomaticSize.X
		countLabel.Size = UDim2.fromScale(0, 1)

		-- Right score badge column
		local scoreBox = Instance.new("Frame")
		scoreBox.Name = "ScoreBadge"
		scoreBox.LayoutOrder = 2
		scoreBox.Size = UDim2.fromOffset(74, 54)
		scoreBox.BackgroundColor3 = softBg
		scoreBox.BorderSizePixel = 0
		addCorner(scoreBox, 10)
		addStroke(scoreBox, badgeColor, 1.5)
		scoreBox.Parent = row

		local scoreValue = makeLabel(
			scoreBox,
			tostring(math.floor(entry.score + 0.5)),
			21,
			badgeColor,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		scoreValue.Size = UDim2.new(1, 0, 0, 30)
		scoreValue.Position = UDim2.fromOffset(0, 4)

		local scoreCap = makeLabel(
			scoreBox,
			"SKOR",
			10,
			badgeColor,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		scoreCap.Size = UDim2.new(1, 0, 0, 14)
		scoreCap.Position = UDim2.fromOffset(0, 34)
	end
end

local function updateStickerGridCellSize(): ()
	local scroll = stickerScroll
	local grid = stickerGridLayout
	if scroll == nil or grid == nil then
		return
	end

	local availableWidth = scroll.AbsoluteSize.X - 10
	if availableWidth <= 0 then
		return
	end

	local gap = 10
	local cols = 1
	if availableWidth >= 660 then
		cols = 3
	elseif availableWidth >= 420 then
		cols = 2
	end

	local cellWidth = math.floor((availableWidth - gap * (cols - 1)) / cols)
	grid.CellSize = UDim2.fromOffset(math.max(cellWidth, 200), 108)
	grid.CellPadding = UDim2.fromOffset(gap, gap)
end

local function renderStickersTab(): ()
	local data = currentData
	local scroll = stickerScroll
	if data == nil or scroll == nil then
		return
	end

	local total = #Config.ACHIEVEMENTS
	local unlocked = countUnlockedAchievements(data)
	local ratio = if total > 0 then math.clamp(unlocked / total, 0, 1) else 0

	if stickerProgressLabel ~= nil then
		stickerProgressLabel.Text = string.format("Stiker Terbuka: %d dari %d", unlocked, total)
	end
	if stickerProgressFill ~= nil then
		stickerProgressFill.Size = UDim2.fromScale(ratio, 1)
	end

	clearDynamicChildren(scroll)

	local achievements = data.achievements
	for index, def in ipairs(Config.ACHIEVEMENTS) do
		local isUnlocked = type(achievements) == "table" and achievements[def.id] == true
		local card = Instance.new("Frame")
		card.Name = "Sticker_" .. def.id
		card.LayoutOrder = index
		card.BackgroundColor3 = if isUnlocked then Colors.GoldSoft else Colors.LockedBg
		card.BorderSizePixel = 0
		addCorner(card, 12)
		addStroke(card, if isUnlocked then Colors.GoldBorder else Colors.LockedBorder, 1.5)
		addPadding(card, 12, 12, 12, 12)
		card.Parent = scroll

		local cardLayout = Instance.new("UIListLayout")
		cardLayout.FillDirection = Enum.FillDirection.Horizontal
		cardLayout.VerticalAlignment = Enum.VerticalAlignment.Top
		cardLayout.Padding = UDim.new(0, 10)
		cardLayout.Parent = card

		drawStickerEmblem(card, isUnlocked)

		local textCol = Instance.new("Frame")
		textCol.Name = "TextCol"
		textCol.BackgroundTransparency = 1
		textCol.Size = UDim2.new(1, -52, 1, 0)
		textCol.Parent = card

		local textLayout = Instance.new("UIListLayout")
		textLayout.FillDirection = Enum.FillDirection.Vertical
		textLayout.Padding = UDim.new(0, 4)
		textLayout.Parent = textCol

		local statusBadge = Instance.new("Frame")
		statusBadge.Name = "Status"
		statusBadge.AutomaticSize = Enum.AutomaticSize.X
		statusBadge.Size = UDim2.fromOffset(0, 18)
		statusBadge.BackgroundColor3 = if isUnlocked
			then Colors.ScoreGreen
			else Color3.fromRGB(168, 178, 172)
		statusBadge.BorderSizePixel = 0
		addCorner(statusBadge, 5)
		addPadding(statusBadge, 0, 7, 0, 7)
		statusBadge.Parent = textCol

		local statusText = makeLabel(
			statusBadge,
			if isUnlocked then "TERBUKA" else "TERKUNCI",
			10,
			Colors.White,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		statusText.AutomaticSize = Enum.AutomaticSize.X
		statusText.Size = UDim2.fromScale(0, 1)

		local titleLabel = makeLabel(
			textCol,
			def.title,
			14,
			if isUnlocked then Colors.TextPrimary else Colors.TextSecondary,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		titleLabel.Size = UDim2.new(1, 0, 0, 18)
		titleLabel.TextTruncate = Enum.TextTruncate.AtEnd

		local descLabel = makeLabel(
			textCol,
			def.description,
			11,
			if isUnlocked then Colors.TextSecondary else Colors.TextMuted,
			Enum.Font.Gotham,
			Enum.TextXAlignment.Left
		)
		descLabel.Size = UDim2.new(1, 0, 0, 38)
		descLabel.TextYAlignment = Enum.TextYAlignment.Top
		descLabel.TextWrapped = true
	end

	updateStickerGridCellSize()
end

local function renderStatsTab(): ()
	local data = currentData
	local scroll = statsBarsScroll
	if data == nil or scroll == nil then
		return
	end

	local allScores = collectSortedScores(data)
	local totalExams = data.totalExams or 0

	if statsTotalLabel ~= nil then
		statsTotalLabel.Text = tostring(totalExams)
	end

	clearDynamicChildren(scroll)

	if #allScores == 0 then
		if statsAvgLabel ~= nil then
			statsAvgLabel.Text = "—"
		end
		if statsHighestLabel ~= nil then
			statsHighestLabel.Text = "—"
		end
		renderEmptyState(
			scroll,
			"Statistik Belum Tersedia",
			"Belum ada riwayat ujian. Duduk di bangku kelas untuk mulai!"
		)
		return
	end

	local totalSum = 0
	local highest = 0
	local bySubject: { [string]: { sum: number, count: number, best: number } } = {}

	for _, entry in ipairs(allScores) do
		local score = math.clamp(entry.score, 0, 100)
		totalSum += score
		if score > highest then
			highest = score
		end
		local bucket = bySubject[entry.subject]
		if bucket == nil then
			bucket = { sum = 0, count = 0, best = 0 }
			bySubject[entry.subject] = bucket
		end
		bucket.sum += score
		bucket.count += 1
		if score > bucket.best then
			bucket.best = score
		end
	end

	if statsAvgLabel ~= nil then
		statsAvgLabel.Text = tostring(math.floor(totalSum / #allScores + 0.5))
	end
	if statsHighestLabel ~= nil then
		statsHighestLabel.Text = tostring(math.floor(highest + 0.5))
	end

	local subjectCodes: { string } = {}
	for code in pairs(bySubject) do
		table.insert(subjectCodes, code)
	end
	table.sort(subjectCodes, function(a: string, b: string): boolean
		return getSubjectLabel(a) < getSubjectLabel(b)
	end)

	local legendCard = Instance.new("Frame")
	legendCard.Name = "ChartLegend"
	legendCard.LayoutOrder = 0
	legendCard.Size = UDim2.new(1, -6, 0, 32)
	legendCard.BackgroundColor3 = Colors.SurfaceWhite
	legendCard.BorderSizePixel = 0
	addCorner(legendCard, 10)
	addStroke(legendCard, Colors.Border, 1)
	addPadding(legendCard, 0, 12, 0, 12)
	legendCard.Parent = scroll

	local legendLayout = Instance.new("UIListLayout")
	legendLayout.FillDirection = Enum.FillDirection.Horizontal
	legendLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	legendLayout.Padding = UDim.new(0, 14)
	legendLayout.Parent = legendCard

	local legendTitle = makeLabel(
		legendCard,
		"Skor per Mata Pelajaran (0–100)",
		12,
		Colors.TextPrimary,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	legendTitle.AutomaticSize = Enum.AutomaticSize.X
	legendTitle.Size = UDim2.fromScale(0, 1)

	local legendAvg = makeLabel(
		legendCard,
		"■ Rata-rata",
		11,
		Colors.Primary,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	legendAvg.AutomaticSize = Enum.AutomaticSize.X
	legendAvg.Size = UDim2.fromScale(0, 1)

	local legendBest = makeLabel(
		legendCard,
		"▢ Terbaik",
		11,
		Colors.TextSecondary,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	legendBest.AutomaticSize = Enum.AutomaticSize.X
	legendBest.Size = UDim2.fromScale(0, 1)

	for index, code in ipairs(subjectCodes) do
		local bucket = bySubject[code]
		local avgScore = math.floor(bucket.sum / bucket.count + 0.5)
		local bestScore = math.floor(bucket.best + 0.5)
		local barColor, softBg = getScoreColors(avgScore)

		local row = Instance.new("Frame")
		row.Name = "SubjectBar_" .. code
		row.LayoutOrder = index
		row.Size = UDim2.new(1, -6, 0, 62)
		row.BackgroundColor3 = Colors.SurfaceWhite
		row.BorderSizePixel = 0
		addCorner(row, 12)
		addStroke(row, Colors.Border, 1)
		addPadding(row, 10, 14, 10, 14)
		row.Parent = scroll

		local headerRow = Instance.new("Frame")
		headerRow.Name = "RowHeader"
		headerRow.BackgroundTransparency = 1
		headerRow.Size = UDim2.new(1, 0, 0, 20)
		headerRow.Parent = row

		local subjLbl = makeLabel(
			headerRow,
			getSubjectLabel(code),
			14,
			Colors.TextPrimary,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		subjLbl.Size = UDim2.fromScale(0.55, 1)
		subjLbl.TextTruncate = Enum.TextTruncate.AtEnd

		local valueLbl = makeLabel(
			headerRow,
			string.format("Rata %d  •  Terbaik %d", avgScore, bestScore),
			12,
			barColor,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Right
		)
		valueLbl.Position = UDim2.fromScale(0.55, 0)
		valueLbl.Size = UDim2.fromScale(0.45, 1)

		local track = Instance.new("Frame")
		track.Name = "BarTrack"
		track.Position = UDim2.fromOffset(0, 26)
		track.Size = UDim2.new(1, 0, 0, 14)
		track.BackgroundColor3 = Colors.SurfaceMuted
		track.BorderSizePixel = 0
		track.ClipsDescendants = true
		addCorner(track, 7)
		track.Parent = row

		-- Layered bar: best score backdrop behind average score fill
		local bestBar = Instance.new("Frame")
		bestBar.Name = "BestBar"
		bestBar.Size = UDim2.fromScale(math.clamp(bestScore / 100, 0, 1), 1)
		bestBar.BackgroundColor3 = softBg
		bestBar.BorderSizePixel = 0
		bestBar.ZIndex = track.ZIndex + 1
		addCorner(bestBar, 7)
		addStroke(bestBar, barColor, 1)
		bestBar.Parent = track

		local avgBar = Instance.new("Frame")
		avgBar.Name = "AvgBar"
		avgBar.Size = UDim2.fromScale(math.clamp(avgScore / 100, 0, 1), 1)
		avgBar.BackgroundColor3 = barColor
		avgBar.BorderSizePixel = 0
		avgBar.ZIndex = track.ZIndex + 2
		addCorner(avgBar, 7)
		avgBar.Parent = track
	end
end

local function clearSaveStatus(): ()
	saveNoticeToken += 1
	if saveStatusLabel ~= nil then
		saveStatusLabel.Text = ""
	end
end

local function showSaveStatus(text: string, color: Color3): ()
	saveNoticeToken += 1
	local token = saveNoticeToken
	if saveStatusLabel ~= nil then
		saveStatusLabel.Text = text
		saveStatusLabel.TextColor3 = color
	end
	task.delay(2.5, function()
		if token == saveNoticeToken and saveStatusLabel ~= nil then
			saveStatusLabel.Text = ""
		end
	end)
end

local function updateSettingsVisuals(): ()
	local pct = math.floor(draftPrefs.audioVolume * 100 + 0.5)
	if volumeValueLabel ~= nil then
		volumeValueLabel.Text = string.format("%d%%", pct)
	end
	if sliderFillFrame ~= nil then
		sliderFillFrame.Size = UDim2.fromScale(draftPrefs.audioVolume, 1)
	end
	if sliderKnobFrame ~= nil then
		sliderKnobFrame.Position = UDim2.fromScale(draftPrefs.audioVolume, 0.5)
	end

	local opt = getTextScaleOption(draftPrefs.textScale)
	if textScaleValueLabel ~= nil then
		textScaleValueLabel.Text = opt.fullLabel
	end

	for index, btn in ipairs(textScaleButtons) do
		local option = TEXT_SCALE_OPTIONS[index]
		local isSelected = math.abs(option.value - draftPrefs.textScale) < 0.01
		btn.BackgroundColor3 = if isSelected then Colors.Primary else Colors.SurfaceWhite
		btn.TextColor3 = if isSelected then Colors.White else Colors.TextPrimary
		local stroke = btn:FindFirstChildOfClass("UIStroke")
		if stroke ~= nil then
			stroke.Color = if isSelected then Colors.Primary else Colors.Border
		end
	end

	if previewQuestionLabel ~= nil then
		previewQuestionLabel.TextSize = math.floor(15 * draftPrefs.textScale + 0.5)
	end
end

local function setDraftVolume(vol: number): ()
	draftPrefs.audioVolume = clampVolume(vol)
	AudioController.setVolume(draftPrefs.audioVolume)
	clearSaveStatus()
	updateSettingsVisuals()
end

local function updateSliderFromInputPosition(xPos: number): ()
	local track = sliderTrackButton
	if track == nil then
		return
	end
	local absX = track.AbsolutePosition.X
	local absW = track.AbsoluteSize.X
	if absW <= 0 then
		return
	end
	local alpha = math.clamp((xPos - absX) / absW, 0, 1)
	local snapped = math.floor(alpha * 20 + 0.5) / 20
	setDraftVolume(snapped)
end

local function renderExploreTab(): ()
	local scroll = exploreScroll
	if scroll == nil then
		return
	end

	local list = if #explorationBadges > 0 then explorationBadges else DEFAULT_EXPLORATION_BADGES
	local unlocked = 0
	for _, badge in ipairs(list) do
		if badge.unlocked then
			unlocked += 1
		end
	end
	local total = #list
	local ratio = if total > 0 then math.clamp(unlocked / total, 0, 1) else 0

	if exploreProgressLabel ~= nil then
		exploreProgressLabel.Text =
			string.format("Lencana Jelajah Terbuka: %d dari %d", unlocked, total)
	end
	if exploreProgressFill ~= nil then
		exploreProgressFill.Size = UDim2.fromScale(ratio, 1)
	end
	if exploreStatusLabel ~= nil then
		if explorationStatusMessage ~= nil and explorationStatusMessage ~= "" then
			exploreStatusLabel.Text = explorationStatusMessage
			exploreStatusLabel.Visible = true
		else
			exploreStatusLabel.Visible = false
		end
	end

	clearDynamicChildren(scroll)

	for index, badge in ipairs(list) do
		local target = math.max(badge.target, 1)
		local progress = math.clamp(badge.progress, 0, target)
		local pct = math.clamp(progress / target, 0, 1)
		local isUnlocked = badge.unlocked or progress >= target

		local card = Instance.new("Frame")
		card.Name = "ExploreBadge_" .. badge.id
		card.LayoutOrder = index
		card.Size = UDim2.new(1, -6, 0, 92)
		card.BackgroundColor3 = if isUnlocked then Colors.GoldSoft else Colors.SurfaceWhite
		card.BorderSizePixel = 0
		addCorner(card, 12)
		addStroke(card, if isUnlocked then Colors.GoldBorder else Colors.Border, 1.5)
		addPadding(card, 10, 14, 10, 14)
		card.Parent = scroll

		local headerRow = Instance.new("Frame")
		headerRow.Name = "HeaderRow"
		headerRow.BackgroundTransparency = 1
		headerRow.Size = UDim2.new(1, 0, 0, 22)
		headerRow.Parent = card

		local titleLabel = makeLabel(
			headerRow,
			badge.title,
			14,
			Colors.TextPrimary,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		titleLabel.Size = UDim2.new(1, -130, 1, 0)
		titleLabel.TextTruncate = Enum.TextTruncate.AtEnd

		local rightGroup = Instance.new("Frame")
		rightGroup.Name = "RightGroup"
		rightGroup.AnchorPoint = Vector2.new(1, 0.5)
		rightGroup.Position = UDim2.fromScale(1, 0.5)
		rightGroup.BackgroundTransparency = 1
		rightGroup.Size = UDim2.fromOffset(124, 20)
		rightGroup.Parent = headerRow

		local rightLayout = Instance.new("UIListLayout")
		rightLayout.FillDirection = Enum.FillDirection.Horizontal
		rightLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
		rightLayout.VerticalAlignment = Enum.VerticalAlignment.Center
		rightLayout.Padding = UDim.new(0, 6)
		rightLayout.Parent = rightGroup

		local countLabel = makeLabel(
			rightGroup,
			string.format("%d / %d", math.floor(progress + 0.5), math.floor(target + 0.5)),
			12,
			if isUnlocked then Colors.ScoreGreen else Colors.TextSecondary,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Right
		)
		countLabel.AutomaticSize = Enum.AutomaticSize.X
		countLabel.Size = UDim2.fromScale(0, 1)

		local statusBadge = Instance.new("Frame")
		statusBadge.Name = "Status"
		statusBadge.AutomaticSize = Enum.AutomaticSize.X
		statusBadge.Size = UDim2.fromOffset(0, 18)
		statusBadge.BackgroundColor3 = if isUnlocked
			then Colors.ScoreGreen
			else Color3.fromRGB(168, 178, 172)
		statusBadge.BorderSizePixel = 0
		addCorner(statusBadge, 5)
		addPadding(statusBadge, 0, 7, 0, 7)
		statusBadge.Parent = rightGroup

		local statusText = makeLabel(
			statusBadge,
			if isUnlocked then "TERBUKA" else "PROGRES",
			10,
			Colors.White,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		statusText.AutomaticSize = Enum.AutomaticSize.X
		statusText.Size = UDim2.fromScale(0, 1)

		local descLabel = makeLabel(
			card,
			badge.description,
			12,
			Colors.TextSecondary,
			Enum.Font.Gotham,
			Enum.TextXAlignment.Left
		)
		descLabel.Position = UDim2.fromOffset(0, 26)
		descLabel.Size = UDim2.new(1, 0, 0, 28)
		descLabel.TextYAlignment = Enum.TextYAlignment.Top
		descLabel.TextWrapped = true

		local track = Instance.new("Frame")
		track.Name = "ProgressTrack"
		track.AnchorPoint = Vector2.new(0, 1)
		track.Position = UDim2.fromScale(0, 1)
		track.Size = UDim2.new(1, 0, 0, 10)
		track.BackgroundColor3 = Colors.SurfaceMuted
		track.BorderSizePixel = 0
		track.ClipsDescendants = true
		addCorner(track, 5)
		track.Parent = card

		local fill = Instance.new("Frame")
		fill.Name = "ProgressFill"
		fill.Size = UDim2.fromScale(pct, 1)
		fill.BackgroundColor3 = if isUnlocked then Colors.ScoreGreen else Colors.Primary
		fill.BorderSizePixel = 0
		addCorner(fill, 5)
		fill.Parent = track
	end
end

local function fetchExplorationBadges(): ()
	if isFetchingExploration then
		return
	end

	local remotesFolder = ReplicatedStorage:FindFirstChild("Remotes")
	if remotesFolder == nil then
		explorationStatusMessage = EXPLORE_EMPTY_MESSAGE
		renderExploreTab()
		return
	end

	local remote = remotesFolder:FindFirstChild("GetExplorationBadges")
	if remote == nil or not remote:IsA("RemoteFunction") then
		explorationStatusMessage = EXPLORE_EMPTY_MESSAGE
		renderExploreTab()
		return
	end

	isFetchingExploration = true
	task.spawn(function()
		local ok, result = pcall(function()
			return remote:InvokeServer()
		end)
		isFetchingExploration = false

		if ok and type(result) == "table" and #result > 0 then
			local parsed: { Types.BadgeProgress } = {}
			for _, item in ipairs(result) do
				if type(item) == "table" and type(item.title) == "string" then
					local target = if type(item.target) == "number"
						then math.max(item.target, 1)
						else 1
					local progress = if type(item.progress) == "number"
						then math.clamp(item.progress, 0, target)
						else 0
					local description = if type(item.description) == "string"
						then item.description
						else ""
					table.insert(parsed, {
						id = if type(item.id) == "string" then item.id else item.title,
						title = item.title,
						description = description,
						unlocked = item.unlocked == true or progress >= target,
						progress = progress,
						target = target,
					})
				end
			end

			if #parsed > 0 then
				explorationBadges = parsed
				explorationStatusMessage = nil
			else
				explorationStatusMessage = EXPLORE_EMPTY_MESSAGE
			end
		else
			explorationStatusMessage = EXPLORE_EMPTY_MESSAGE
		end

		if modalOpen and activeTab == "explore" then
			renderExploreTab()
		end
	end)
end

local function setActiveTab(tab: ReportTab): ()
	activeTab = tab
	for key, btn in pairs(tabButtons) do
		local isSelected = key == tab
		btn.TextColor3 = if isSelected then Colors.Primary else Colors.TextSecondary
		btn.BackgroundColor3 = if isSelected then Colors.SurfaceWhite else Colors.SurfaceMuted
		local indicator = tabIndicators[key]
		if indicator ~= nil then
			indicator.Visible = isSelected
		end
	end

	for key, panel in pairs(tabPanels) do
		panel.Visible = (key == tab)
	end

	if tab == "report" then
		renderReportTab()
	elseif tab == "stats" then
		renderStatsTab()
	elseif tab == "stickers" then
		renderStickersTab()
		task.defer(updateStickerGridCellSize)
	elseif tab == "explore" then
		renderExploreTab()
		fetchExplorationBadges()
	else
		updateSettingsVisuals()
	end
end

local function buildHud(gui: ScreenGui): ()
	local root = Instance.new("Frame")
	root.Name = "HudOverlay"
	root.BackgroundTransparency = 1
	root.Size = UDim2.fromScale(1, 1)
	root.Visible = hudVisible
	root.Parent = gui
	hudContainer = root

	-- Top-left school pill
	local schoolPill = Instance.new("Frame")
	schoolPill.Name = "SchoolPill"
	schoolPill.Position = UDim2.fromOffset(12, 12)
	schoolPill.Size = UDim2.fromOffset(0, 34)
	schoolPill.AutomaticSize = Enum.AutomaticSize.X
	schoolPill.BackgroundColor3 = Colors.HudChipBg
	schoolPill.BackgroundTransparency = 0.22
	schoolPill.BorderSizePixel = 0
	addCorner(schoolPill, 17)
	addStroke(schoolPill, Colors.HudChipBorder, 1.2)
	addPadding(schoolPill, 0, 14, 0, 12)
	schoolPill.Parent = root

	local pillLayout = Instance.new("UIListLayout")
	pillLayout.FillDirection = Enum.FillDirection.Horizontal
	pillLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	pillLayout.Padding = UDim.new(0, 8)
	pillLayout.Parent = schoolPill

	local dot = Instance.new("Frame")
	dot.Name = "MintDot"
	dot.Size = UDim2.fromOffset(8, 8)
	dot.BackgroundColor3 = Colors.AccentMint
	dot.BorderSizePixel = 0
	addCorner(dot, 4)
	dot.Parent = schoolPill

	local pillLabel = makeLabel(
		schoolPill,
		"SDN Cimpon — Kelas 1–6",
		13,
		Colors.White,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	pillLabel.AutomaticSize = Enum.AutomaticSize.X
	pillLabel.Size = UDim2.fromScale(0, 1)

	-- Top-right action bar
	local topRight = Instance.new("Frame")
	topRight.Name = "TopRightBar"
	topRight.AnchorPoint = Vector2.new(1, 0)
	topRight.Position = UDim2.new(1, -12, 0, 10)
	topRight.Size = UDim2.fromOffset(0, MIN_TOUCH_SIZE)
	topRight.AutomaticSize = Enum.AutomaticSize.X
	topRight.BackgroundTransparency = 1
	topRight.Parent = root

	local barLayout = Instance.new("UIListLayout")
	barLayout.FillDirection = Enum.FillDirection.Horizontal
	barLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	barLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	barLayout.Padding = UDim.new(0, 8)
	barLayout.Parent = topRight

	local raporBtn = makeButton(topRight, "Rapor", Colors.Primary, Colors.White, 15)
	raporBtn.Name = "RaporButton"
	raporBtn.LayoutOrder = 1
	raporBtn.Size = UDim2.fromOffset(98, MIN_TOUCH_SIZE)
	addCorner(raporBtn, 12)
	addStroke(raporBtn, Colors.AccentMint, 1.5)

	raporBtn.Activated:Connect(function()
		playClick()
		pendingTab = "report"
		if currentCallbacks ~= nil then
			currentCallbacks.onOpenReport()
		end
	end)

	local settingsBtn = makeButton(topRight, "", Colors.HudGearBg, Colors.TextPrimary, 14)
	settingsBtn.Name = "SettingsButton"
	settingsBtn.LayoutOrder = 2
	settingsBtn.Size = UDim2.fromOffset(MIN_TOUCH_SIZE, MIN_TOUCH_SIZE)
	addCorner(settingsBtn, 12)
	addStroke(settingsBtn, Colors.BorderStrong, 1.5)
	drawGearIcon(settingsBtn, Colors.HeaderBg, Colors.HudGearBg)

	settingsBtn.Activated:Connect(function()
		playClick()
		pendingTab = "settings"
		if currentData ~= nil then
			ReportUI.open(currentData, "settings")
		end
		if currentCallbacks ~= nil then
			currentCallbacks.onOpenReport()
		end
	end)

	-- Persistent subtle creator watermark pill in bottom-left corner
	local creditPill = Instance.new("Frame")
	creditPill.Name = "CreatorCreditPill"
	creditPill.AnchorPoint = Vector2.new(0, 1)
	creditPill.Position = UDim2.new(0, 10, 1, -10)
	creditPill.Size = UDim2.fromOffset(0, 24)
	creditPill.AutomaticSize = Enum.AutomaticSize.X
	creditPill.BackgroundColor3 = Colors.HudChipBg
	creditPill.BackgroundTransparency = 0.34
	creditPill.BorderSizePixel = 0
	creditPill.Active = false
	creditPill.Selectable = false
	creditPill.ZIndex = 5
	addCorner(creditPill, 12)
	local creditStroke = addStroke(creditPill, Colors.HudChipBorder, 1)
	creditStroke.Transparency = 0.35
	addPadding(creditPill, 0, 10, 0, 10)
	creditPill.Parent = root

	local creditLabel = makeLabel(
		creditPill,
		Config.CREATOR_CREDIT,
		10,
		Colors.HeaderSubtitle,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	creditLabel.Name = "CreditLabel"
	creditLabel.AutomaticSize = Enum.AutomaticSize.X
	creditLabel.Size = UDim2.fromScale(0, 1)
	creditLabel.Active = false
	creditLabel.ZIndex = 6
end

local function buildReportPanel(parent: Frame): Frame
	local panel = Instance.new("Frame")
	panel.Name = "PanelReport"
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundTransparency = 1
	panel.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.Padding = UDim.new(0, 10)
	layout.Parent = panel

	-- Summary stats row
	local statsRow = Instance.new("Frame")
	statsRow.Name = "StatsRow"
	statsRow.LayoutOrder = 1
	statsRow.Size = UDim2.new(1, 0, 0, 68)
	statsRow.BackgroundTransparency = 1
	statsRow.Parent = panel

	local statsLayout = Instance.new("UIListLayout")
	statsLayout.FillDirection = Enum.FillDirection.Horizontal
	statsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	statsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	statsLayout.Padding = UDim.new(0, 8)
	statsLayout.Parent = statsRow

	local function createStatCard(
		name: string,
		order: number,
		caption: string,
		valueColor: Color3
	): TextLabel
		local card = Instance.new("Frame")
		card.Name = name
		card.LayoutOrder = order
		card.Size = UDim2.new(1 / 3, -6, 1, 0)
		card.BackgroundColor3 = Colors.SurfaceWhite
		card.BorderSizePixel = 0
		addCorner(card, 12)
		addStroke(card, Colors.Border, 1)
		addPadding(card, 8, 8, 8, 8)
		card.Parent = statsRow

		local val =
			makeLabel(card, "0", 22, valueColor, Enum.Font.GothamBold, Enum.TextXAlignment.Center)
		val.Size = UDim2.new(1, 0, 0, 30)
		val.Position = UDim2.fromOffset(0, 2)

		local cap = makeLabel(
			card,
			caption,
			11,
			Colors.TextSecondary,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Center
		)
		cap.Size = UDim2.new(1, 0, 0, 18)
		cap.Position = UDim2.fromOffset(0, 34)
		cap.TextTruncate = Enum.TextTruncate.AtEnd

		return val
	end

	statTotalLabel = createStatCard("TotalExams", 1, "Total Ujian", Colors.Primary)
	statStickersLabel = createStatCard("Stickers", 2, "Stiker Terbuka", Colors.Gold)
	statAvgLabel =
		createStatCard("AvgBest", 3, "Rata-rata Terbaik", SchoolPalette.Exterior.SignTextBlue)

	-- Grade filter pills (horizontally scrollable for mobile)
	local filterScroll = Instance.new("ScrollingFrame")
	filterScroll.Name = "GradeFilterScroll"
	filterScroll.LayoutOrder = 2
	filterScroll.Size = UDim2.new(1, 0, 0, MIN_TOUCH_SIZE)
	filterScroll.BackgroundTransparency = 1
	filterScroll.BorderSizePixel = 0
	filterScroll.ScrollingDirection = Enum.ScrollingDirection.X
	filterScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	filterScroll.CanvasSize = UDim2.fromOffset(0, 0)
	filterScroll.ScrollBarThickness = 0
	filterScroll.Parent = panel

	local filterLayout = Instance.new("UIListLayout")
	filterLayout.FillDirection = Enum.FillDirection.Horizontal
	filterLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	filterLayout.Padding = UDim.new(0, 6)
	filterLayout.Parent = filterScroll

	local function addFilterPill(gradeKey: number, label: string, order: number): ()
		local pill = makeButton(filterScroll, label, Colors.SurfaceWhite, Colors.TextPrimary, 13)
		pill.Name = "Grade_" .. tostring(gradeKey)
		pill.LayoutOrder = order
		pill.Size = UDim2.fromOffset(if gradeKey == 0 then 76 else 68, MIN_TOUCH_SIZE)
		addCorner(pill, 10)
		addStroke(pill, Colors.Border, 1)

		gradeFilterButtons[gradeKey] = pill
		pill.Activated:Connect(function()
			playClick()
			selectedGrade = if gradeKey == 0 then nil else gradeKey
			renderReportTab()
		end)
	end

	addFilterPill(0, "Semua", 0)
	for grade = Config.MIN_GRADE, Config.MAX_GRADE do
		addFilterPill(grade, string.format("Kls %d", grade), grade)
	end

	-- Scrollable scores list
	local listScroll = Instance.new("ScrollingFrame")
	listScroll.Name = "ScoresScroll"
	listScroll.LayoutOrder = 3
	listScroll.Size = UDim2.new(1, 0, 1, -132)
	listScroll.BackgroundTransparency = 1
	listScroll.BorderSizePixel = 0
	listScroll.ScrollingDirection = Enum.ScrollingDirection.Y
	listScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	listScroll.CanvasSize = UDim2.fromOffset(0, 0)
	listScroll.ScrollBarThickness = 5
	listScroll.ScrollBarImageColor3 = Colors.BorderStrong
	listScroll.Parent = panel

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.Padding = UDim.new(0, 8)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = listScroll

	addPadding(listScroll, 2, 2, 10, 2)
	scoresScroll = listScroll

	return panel
end

local function buildStatsPanel(parent: Frame): Frame
	local panel = Instance.new("Frame")
	panel.Name = "PanelStats"
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundTransparency = 1
	panel.Visible = false
	panel.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.Padding = UDim.new(0, 10)
	layout.Parent = panel

	-- Summary metrics row
	local statsRow = Instance.new("Frame")
	statsRow.Name = "StatsSummaryRow"
	statsRow.LayoutOrder = 1
	statsRow.Size = UDim2.new(1, 0, 0, 68)
	statsRow.BackgroundTransparency = 1
	statsRow.Parent = panel

	local statsLayout = Instance.new("UIListLayout")
	statsLayout.FillDirection = Enum.FillDirection.Horizontal
	statsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	statsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	statsLayout.Padding = UDim.new(0, 8)
	statsLayout.Parent = statsRow

	local function createMetricCard(
		name: string,
		order: number,
		caption: string,
		valueColor: Color3
	): TextLabel
		local card = Instance.new("Frame")
		card.Name = name
		card.LayoutOrder = order
		card.Size = UDim2.new(1 / 3, -6, 1, 0)
		card.BackgroundColor3 = Colors.SurfaceWhite
		card.BorderSizePixel = 0
		addCorner(card, 12)
		addStroke(card, Colors.Border, 1)
		addPadding(card, 8, 8, 8, 8)
		card.Parent = statsRow

		local val =
			makeLabel(card, "0", 22, valueColor, Enum.Font.GothamBold, Enum.TextXAlignment.Center)
		val.Size = UDim2.new(1, 0, 0, 30)
		val.Position = UDim2.fromOffset(0, 2)

		local cap = makeLabel(
			card,
			caption,
			11,
			Colors.TextSecondary,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Center
		)
		cap.Size = UDim2.new(1, 0, 0, 18)
		cap.Position = UDim2.fromOffset(0, 34)
		cap.TextTruncate = Enum.TextTruncate.AtEnd

		return val
	end

	statsTotalLabel = createMetricCard("TotalExams", 1, "Total Ujian", Colors.Primary)
	statsAvgLabel =
		createMetricCard("AvgScore", 2, "Rata-rata", SchoolPalette.Exterior.SignTextBlue)
	statsHighestLabel = createMetricCard("HighestScore", 3, "Skor Tertinggi", Colors.Gold)

	-- Scrollable subject horizontal bar chart
	local barsScroll = Instance.new("ScrollingFrame")
	barsScroll.Name = "StatsBarsScroll"
	barsScroll.LayoutOrder = 2
	barsScroll.Size = UDim2.new(1, 0, 1, -78)
	barsScroll.BackgroundTransparency = 1
	barsScroll.BorderSizePixel = 0
	barsScroll.ScrollingDirection = Enum.ScrollingDirection.Y
	barsScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	barsScroll.CanvasSize = UDim2.fromOffset(0, 0)
	barsScroll.ScrollBarThickness = 5
	barsScroll.ScrollBarImageColor3 = Colors.BorderStrong
	barsScroll.Parent = panel

	local barsLayout = Instance.new("UIListLayout")
	barsLayout.FillDirection = Enum.FillDirection.Vertical
	barsLayout.Padding = UDim.new(0, 8)
	barsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	barsLayout.Parent = barsScroll

	addPadding(barsScroll, 2, 2, 10, 2)
	statsBarsScroll = barsScroll

	return panel
end

local function buildStickersPanel(parent: Frame): Frame
	local panel = Instance.new("Frame")
	panel.Name = "PanelStickers"
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundTransparency = 1
	panel.Visible = false
	panel.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.Padding = UDim.new(0, 10)
	layout.Parent = panel

	-- Progress card
	local progressCard = Instance.new("Frame")
	progressCard.Name = "StickerProgress"
	progressCard.LayoutOrder = 1
	progressCard.Size = UDim2.new(1, 0, 0, 56)
	progressCard.BackgroundColor3 = Colors.SurfaceWhite
	progressCard.BorderSizePixel = 0
	addCorner(progressCard, 12)
	addStroke(progressCard, Colors.Border, 1)
	addPadding(progressCard, 8, 14, 8, 14)
	progressCard.Parent = panel

	local progressText = makeLabel(
		progressCard,
		"Stiker Terbuka: 0 dari 0",
		13,
		Colors.TextPrimary,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	progressText.Size = UDim2.new(1, 0, 0, 20)
	stickerProgressLabel = progressText

	local barTrack = Instance.new("Frame")
	barTrack.Name = "ProgressTrack"
	barTrack.Position = UDim2.fromOffset(0, 26)
	barTrack.Size = UDim2.new(1, 0, 0, 10)
	barTrack.BackgroundColor3 = Colors.SurfaceMuted
	barTrack.BorderSizePixel = 0
	addCorner(barTrack, 5)
	barTrack.Parent = progressCard

	local barFill = Instance.new("Frame")
	barFill.Name = "ProgressFill"
	barFill.Size = UDim2.fromScale(0, 1)
	barFill.BackgroundColor3 = Colors.Gold
	barFill.BorderSizePixel = 0
	addCorner(barFill, 5)
	barFill.Parent = barTrack
	stickerProgressFill = barFill

	-- Grid scroll
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "StickersScroll"
	scroll.LayoutOrder = 2
	scroll.Size = UDim2.new(1, 0, 1, -66)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.ScrollBarThickness = 5
	scroll.ScrollBarImageColor3 = Colors.BorderStrong
	scroll.Parent = panel

	local grid = Instance.new("UIGridLayout")
	grid.FillDirection = Enum.FillDirection.Horizontal
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.CellSize = UDim2.fromOffset(240, 108)
	grid.CellPadding = UDim2.fromOffset(10, 10)
	grid.Parent = scroll

	addPadding(scroll, 2, 2, 10, 2)
	stickerScroll = scroll
	stickerGridLayout = grid

	table.insert(
		connections,
		scroll:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateStickerGridCellSize)
	)

	return panel
end

local function buildExplorePanel(parent: Frame): Frame
	local panel = Instance.new("Frame")
	panel.Name = "PanelExplore"
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundTransparency = 1
	panel.Visible = false
	panel.Parent = parent

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.Padding = UDim.new(0, 10)
	layout.Parent = panel

	local progressCard = Instance.new("Frame")
	progressCard.Name = "ExploreProgress"
	progressCard.LayoutOrder = 1
	progressCard.Size = UDim2.new(1, 0, 0, 56)
	progressCard.BackgroundColor3 = Colors.SurfaceWhite
	progressCard.BorderSizePixel = 0
	addCorner(progressCard, 12)
	addStroke(progressCard, Colors.Border, 1)
	addPadding(progressCard, 8, 14, 8, 14)
	progressCard.Parent = panel

	local progressText = makeLabel(
		progressCard,
		"Lencana Jelajah Terbuka: 0 dari 4",
		13,
		Colors.TextPrimary,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	progressText.Size = UDim2.new(1, 0, 0, 20)
	exploreProgressLabel = progressText

	local barTrack = Instance.new("Frame")
	barTrack.Name = "ProgressTrack"
	barTrack.Position = UDim2.fromOffset(0, 26)
	barTrack.Size = UDim2.new(1, 0, 0, 10)
	barTrack.BackgroundColor3 = Colors.SurfaceMuted
	barTrack.BorderSizePixel = 0
	barTrack.ClipsDescendants = true
	addCorner(barTrack, 5)
	barTrack.Parent = progressCard

	local barFill = Instance.new("Frame")
	barFill.Name = "ProgressFill"
	barFill.Size = UDim2.fromScale(0, 1)
	barFill.BackgroundColor3 = Colors.Primary
	barFill.BorderSizePixel = 0
	addCorner(barFill, 5)
	barFill.Parent = barTrack
	exploreProgressFill = barFill

	local statusLabel = makeLabel(
		panel,
		"Belum ada data jelajah. Mulai berkeliling Dusun Cimpon untuk mencatat progres.",
		12,
		Colors.TextSecondary,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	statusLabel.Name = "ExploreStatus"
	statusLabel.LayoutOrder = 2
	statusLabel.Size = UDim2.new(1, 0, 0, 18)
	statusLabel.TextWrapped = true
	statusLabel.Visible = false
	exploreStatusLabel = statusLabel

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ExploreScroll"
	scroll.LayoutOrder = 3
	scroll.Size = UDim2.new(1, 0, 1, -94)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.ScrollBarThickness = 5
	scroll.ScrollBarImageColor3 = Colors.BorderStrong
	scroll.Parent = panel

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.Padding = UDim.new(0, 8)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = scroll

	addPadding(scroll, 2, 2, 10, 2)
	exploreScroll = scroll

	return panel
end

local function buildSettingsPanel(parent: Frame): Frame
	local panel = Instance.new("Frame")
	panel.Name = "PanelSettings"
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundTransparency = 1
	panel.Visible = false
	panel.Parent = parent

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "SettingsScroll"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollingDirection = Enum.ScrollingDirection.Y
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.ScrollBarThickness = 5
	scroll.ScrollBarImageColor3 = Colors.BorderStrong
	scroll.Parent = panel

	local scrollLayout = Instance.new("UIListLayout")
	scrollLayout.FillDirection = Enum.FillDirection.Vertical
	scrollLayout.Padding = UDim.new(0, 12)
	scrollLayout.SortOrder = Enum.SortOrder.LayoutOrder
	scrollLayout.Parent = scroll

	addPadding(scroll, 2, 4, 14, 2)

	-- Audio Volume section
	local audioCard = Instance.new("Frame")
	audioCard.Name = "AudioSection"
	audioCard.LayoutOrder = 1
	audioCard.Size = UDim2.new(1, 0, 0, 134)
	audioCard.BackgroundColor3 = Colors.SurfaceWhite
	audioCard.BorderSizePixel = 0
	addCorner(audioCard, 12)
	addStroke(audioCard, Colors.Border, 1)
	addPadding(audioCard, 14, 16, 14, 16)
	audioCard.Parent = scroll

	local audioHeader = Instance.new("Frame")
	audioHeader.BackgroundTransparency = 1
	audioHeader.Size = UDim2.new(1, 0, 0, 22)
	audioHeader.Parent = audioCard

	local audioTitle = makeLabel(
		audioHeader,
		"Volume Audio",
		15,
		Colors.TextPrimary,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	audioTitle.Size = UDim2.fromScale(0.7, 1)

	local audioPct = makeLabel(
		audioHeader,
		"70%",
		15,
		Colors.Primary,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Right
	)
	audioPct.Size = UDim2.fromScale(0.3, 1)
	audioPct.Position = UDim2.fromScale(0.7, 0)
	volumeValueLabel = audioPct

	local audioDesc = makeLabel(
		audioCard,
		"Mengatur volume bel sekolah, klik tombol, dan suara suasana sekitar.",
		12,
		Colors.TextSecondary,
		Enum.Font.Gotham,
		Enum.TextXAlignment.Left
	)
	audioDesc.Position = UDim2.fromOffset(0, 24)
	audioDesc.Size = UDim2.new(1, 0, 0, 26)
	audioDesc.TextWrapped = true

	local sliderRow = Instance.new("Frame")
	sliderRow.Name = "SliderRow"
	sliderRow.Position = UDim2.fromOffset(0, 58)
	sliderRow.Size = UDim2.new(1, 0, 0, MIN_TOUCH_SIZE)
	sliderRow.BackgroundTransparency = 1
	sliderRow.Parent = audioCard

	local minusBtn = makeButton(sliderRow, "−", Colors.SurfaceMuted, Colors.TextPrimary, 22)
	minusBtn.Name = "VolumeMinus"
	minusBtn.Size = UDim2.fromOffset(MIN_TOUCH_SIZE, MIN_TOUCH_SIZE)
	addCorner(minusBtn, 10)
	addStroke(minusBtn, Colors.Border, 1)

	minusBtn.Activated:Connect(function()
		setDraftVolume(draftPrefs.audioVolume - 0.1)
		playClick()
	end)

	local plusBtn = makeButton(sliderRow, "+", Colors.SurfaceMuted, Colors.TextPrimary, 22)
	plusBtn.Name = "VolumePlus"
	plusBtn.AnchorPoint = Vector2.new(1, 0)
	plusBtn.Position = UDim2.fromScale(1, 0)
	plusBtn.Size = UDim2.fromOffset(MIN_TOUCH_SIZE, MIN_TOUCH_SIZE)
	addCorner(plusBtn, 10)
	addStroke(plusBtn, Colors.Border, 1)

	plusBtn.Activated:Connect(function()
		setDraftVolume(draftPrefs.audioVolume + 0.1)
		playClick()
	end)

	local trackHit = Instance.new("TextButton")
	trackHit.Name = "VolumeTrack"
	trackHit.AutoButtonColor = false
	trackHit.Text = ""
	trackHit.BackgroundTransparency = 1
	trackHit.Position = UDim2.fromOffset(MIN_TOUCH_SIZE + 12, 0)
	trackHit.Size = UDim2.new(1, -(MIN_TOUCH_SIZE * 2 + 24), 1, 0)
	trackHit.Parent = sliderRow
	sliderTrackButton = trackHit

	local trackBar = Instance.new("Frame")
	trackBar.Name = "TrackBar"
	trackBar.AnchorPoint = Vector2.new(0, 0.5)
	trackBar.Position = UDim2.fromScale(0, 0.5)
	trackBar.Size = UDim2.new(1, 0, 0, 10)
	trackBar.BackgroundColor3 = Colors.SurfaceMuted
	trackBar.BorderSizePixel = 0
	addCorner(trackBar, 5)
	trackBar.Parent = trackHit

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(draftPrefs.audioVolume, 1)
	fill.BackgroundColor3 = Colors.Primary
	fill.BorderSizePixel = 0
	addCorner(fill, 5)
	fill.Parent = trackBar
	sliderFillFrame = fill

	local knob = Instance.new("Frame")
	knob.Name = "Knob"
	knob.AnchorPoint = Vector2.new(0.5, 0.5)
	knob.Position = UDim2.fromScale(draftPrefs.audioVolume, 0.5)
	knob.Size = UDim2.fromOffset(24, 24)
	knob.BackgroundColor3 = Colors.White
	knob.BorderSizePixel = 0
	addCorner(knob, 12)
	addStroke(knob, Colors.Primary, 3)
	knob.Parent = trackHit
	sliderKnobFrame = knob

	trackHit.InputBegan:Connect(function(input: InputObject)
		if
			input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		then
			isDraggingSlider = true
			updateSliderFromInputPosition(input.Position.X)
		end
	end)

	table.insert(
		connections,
		UserInputService.InputChanged:Connect(function(input: InputObject)
			if not isDraggingSlider then
				return
			end
			if
				input.UserInputType == Enum.UserInputType.MouseMovement
				or input.UserInputType == Enum.UserInputType.Touch
			then
				updateSliderFromInputPosition(input.Position.X)
			end
		end)
	)

	table.insert(
		connections,
		UserInputService.InputEnded:Connect(function(input: InputObject)
			if not isDraggingSlider then
				return
			end
			if
				input.UserInputType == Enum.UserInputType.MouseButton1
				or input.UserInputType == Enum.UserInputType.Touch
			then
				isDraggingSlider = false
				playClick()
			end
		end)
	)

	-- Text Scale section
	local scaleCard = Instance.new("Frame")
	scaleCard.Name = "TextScaleSection"
	scaleCard.LayoutOrder = 2
	scaleCard.Size = UDim2.fromScale(1, 0)
	scaleCard.AutomaticSize = Enum.AutomaticSize.Y
	scaleCard.BackgroundColor3 = Colors.SurfaceWhite
	scaleCard.BorderSizePixel = 0
	addCorner(scaleCard, 12)
	addStroke(scaleCard, Colors.Border, 1)
	addPadding(scaleCard, 14, 16, 14, 16)
	scaleCard.Parent = scroll

	local scaleCardLayout = Instance.new("UIListLayout")
	scaleCardLayout.FillDirection = Enum.FillDirection.Vertical
	scaleCardLayout.Padding = UDim.new(0, 10)
	scaleCardLayout.Parent = scaleCard

	local scaleHeader = Instance.new("Frame")
	scaleHeader.BackgroundTransparency = 1
	scaleHeader.Size = UDim2.new(1, 0, 0, 22)
	scaleHeader.Parent = scaleCard

	local scaleTitle = makeLabel(
		scaleHeader,
		"Ukuran Teks Soal",
		15,
		Colors.TextPrimary,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	scaleTitle.Size = UDim2.fromScale(0.6, 1)

	local scaleValue = makeLabel(
		scaleHeader,
		"Normal 1.0×",
		14,
		Colors.Primary,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Right
	)
	scaleValue.Size = UDim2.fromScale(0.4, 1)
	scaleValue.Position = UDim2.fromScale(0.6, 0)
	textScaleValueLabel = scaleValue

	local optionsGrid = Instance.new("Frame")
	optionsGrid.Name = "ScaleOptions"
	optionsGrid.BackgroundTransparency = 1
	optionsGrid.Size = UDim2.fromScale(1, 0)
	optionsGrid.AutomaticSize = Enum.AutomaticSize.Y
	optionsGrid.Parent = scaleCard

	local optionsLayout = Instance.new("UIGridLayout")
	optionsLayout.FillDirection = Enum.FillDirection.Horizontal
	optionsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	optionsLayout.CellPadding = UDim2.fromOffset(8, 8)
	optionsLayout.CellSize = UDim2.new(0.5, -4, 0, MIN_TOUCH_SIZE + 2)
	optionsLayout.Parent = optionsGrid

	local function updateScaleGridColumns(): ()
		local w = optionsGrid.AbsoluteSize.X
		if w >= 520 then
			optionsLayout.CellSize = UDim2.new(0.25, -6, 0, MIN_TOUCH_SIZE + 2)
		else
			optionsLayout.CellSize = UDim2.new(0.5, -4, 0, MIN_TOUCH_SIZE + 2)
		end
	end

	table.insert(
		connections,
		optionsGrid:GetPropertyChangedSignal("AbsoluteSize"):Connect(updateScaleGridColumns)
	)

	for index, opt in ipairs(TEXT_SCALE_OPTIONS) do
		local btn =
			makeButton(optionsGrid, opt.fullLabel, Colors.SurfaceWhite, Colors.TextPrimary, 13)
		btn.Name = "Scale_" .. tostring(index)
		btn.LayoutOrder = index
		btn.TextWrapped = true
		addCorner(btn, 10)
		addStroke(btn, Colors.Border, 1.5)
		textScaleButtons[index] = btn

		btn.Activated:Connect(function()
			playClick()
			draftPrefs.textScale = opt.value
			clearSaveStatus()
			updateSettingsVisuals()
		end)
	end

	-- Live preview box
	local previewBox = Instance.new("Frame")
	previewBox.Name = "TextPreview"
	previewBox.Size = UDim2.fromScale(1, 0)
	previewBox.AutomaticSize = Enum.AutomaticSize.Y
	previewBox.BackgroundColor3 = Colors.CardBg
	previewBox.BorderSizePixel = 0
	addCorner(previewBox, 10)
	addStroke(previewBox, Colors.Border, 1)
	addPadding(previewBox, 10, 12, 10, 12)
	previewBox.Parent = scaleCard

	local previewLayout = Instance.new("UIListLayout")
	previewLayout.FillDirection = Enum.FillDirection.Vertical
	previewLayout.Padding = UDim.new(0, 4)
	previewLayout.Parent = previewBox

	local previewCap = makeLabel(
		previewBox,
		"CONTOH TAMPILAN SOAL",
		10,
		Colors.TextMuted,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	previewCap.Size = UDim2.new(1, 0, 0, 14)

	local previewQ = makeLabel(
		previewBox,
		"Hasil dari 24 + 16 adalah ...",
		15,
		Colors.TextPrimary,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	previewQ.Size = UDim2.fromScale(1, 0)
	previewQ.AutomaticSize = Enum.AutomaticSize.Y
	previewQ.TextWrapped = true
	previewQuestionLabel = previewQ

	-- Save button & status
	local saveRow = Instance.new("Frame")
	saveRow.Name = "SaveSection"
	saveRow.LayoutOrder = 3
	saveRow.Size = UDim2.new(1, 0, 0, 76)
	saveRow.BackgroundTransparency = 1
	saveRow.Parent = scroll

	local saveBtn = makeButton(saveRow, "Simpan Pengaturan", Colors.Primary, Colors.White, 15)
	saveBtn.Name = "SaveSettingsButton"
	saveBtn.Size = UDim2.new(1, 0, 0, 48)
	addCorner(saveBtn, 12)

	local statusLbl = makeLabel(
		saveRow,
		"",
		13,
		Colors.ScoreGreen,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	statusLbl.Position = UDim2.fromOffset(0, 52)
	statusLbl.Size = UDim2.new(1, 0, 0, 22)
	saveStatusLabel = statusLbl

	saveBtn.Activated:Connect(function()
		playClick()
		local toSave: Types.PlayerPreferences = {
			audioVolume = clampVolume(draftPrefs.audioVolume),
			textScale = normalizeTextScale(draftPrefs.textScale),
		}
		savedPrefs.audioVolume = toSave.audioVolume
		savedPrefs.textScale = toSave.textScale
		if currentData ~= nil then
			currentData.preferences = {
				audioVolume = toSave.audioVolume,
				textScale = toSave.textScale,
			}
		end
		AudioController.setVolume(toSave.audioVolume)
		if currentCallbacks ~= nil then
			currentCallbacks.onSavePreferences(toSave)
		end
		showSaveStatus("Pengaturan berhasil disimpan!", Colors.ScoreGreen)
	end)

	return panel
end

local function buildModal(gui: ScreenGui): ()
	local root = Instance.new("Frame")
	root.Name = "ModalRoot"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.Visible = false
	root.ZIndex = 10
	root.Parent = gui
	modalRoot = root

	local backdrop = Instance.new("TextButton")
	backdrop.Name = "ModalBackdrop"
	backdrop.AutoButtonColor = false
	backdrop.Text = ""
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Colors.Backdrop
	backdrop.BackgroundTransparency = 0.26
	backdrop.BorderSizePixel = 0
	backdrop.ZIndex = 10
	backdrop.Parent = root

	backdrop.Activated:Connect(function()
		playClick()
		ReportUI.close()
	end)

	local card = Instance.new("Frame")
	card.Name = "ReportModalCard"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.fromScale(0.94, 0.92)
	card.BackgroundColor3 = Colors.CardBg
	card.BorderSizePixel = 0
	card.ClipsDescendants = true
	card.Active = true
	card.ZIndex = 11
	addCorner(card, 16)
	addStroke(card, Colors.BorderStrong, 2)
	card.Parent = root

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(280, 240)
	sizeConstraint.MaxSize = Vector2.new(820, 620)
	sizeConstraint.Parent = card

	-- Header strip
	local headerHeight = 54
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, headerHeight)
	header.BackgroundColor3 = Colors.HeaderBg
	header.BorderSizePixel = 0
	header.Parent = card

	local title = makeLabel(
		header,
		"Rapor Digital — SD Negeri Cimpon",
		17,
		Colors.White,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	title.Position = UDim2.fromOffset(16, 6)
	title.Size = UDim2.new(1, -92, 0, 23)
	title.TextTruncate = Enum.TextTruncate.AtEnd

	local subtitle = makeLabel(
		header,
		"Hasil belajar, koleksi stiker, dan preferensi siswa",
		12,
		Colors.HeaderSubtitle,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	subtitle.Position = UDim2.fromOffset(16, 29)
	subtitle.Size = UDim2.new(1, -92, 0, 17)
	subtitle.TextTruncate = Enum.TextTruncate.AtEnd

	local closeBtn = makeButton(header, "Tutup", Colors.CloseBg, Colors.CloseText, 13)
	closeBtn.Name = "CloseButton"
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.new(1, -12, 0.5, 0)
	closeBtn.Size = UDim2.fromOffset(64, MIN_TOUCH_SIZE)
	addCorner(closeBtn, 10)

	closeBtn.Activated:Connect(function()
		playClick()
		ReportUI.close()
	end)

	-- Tab bar
	local tabBar = Instance.new("Frame")
	tabBar.Name = "TabBar"
	tabBar.Position = UDim2.fromOffset(0, headerHeight)
	tabBar.Size = UDim2.new(1, 0, 0, MIN_TOUCH_SIZE + 2)
	tabBar.BackgroundColor3 = Colors.SurfaceMuted
	tabBar.BorderSizePixel = 0
	tabBar.Parent = card

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.SortOrder = Enum.SortOrder.LayoutOrder
	tabLayout.Parent = tabBar

	local tabDivider = Instance.new("Frame")
	tabDivider.Name = "TabDivider"
	tabDivider.Position = UDim2.fromOffset(0, headerHeight + MIN_TOUCH_SIZE + 2)
	tabDivider.Size = UDim2.new(1, 0, 0, 1)
	tabDivider.BackgroundColor3 = Colors.Border
	tabDivider.BorderSizePixel = 0
	tabDivider.Parent = card

	local tabDefs: { { key: ReportTab, label: string } } = {
		{ key = "report", label = "Rapor" },
		{ key = "stats", label = "Statistik" },
		{ key = "stickers", label = "Stiker" },
		{ key = "explore", label = "Jelajah" },
		{ key = "settings", label = "Pengaturan" },
	}

	for index, def in ipairs(tabDefs) do
		local btn = makeButton(
			tabBar,
			def.label,
			Colors.SurfaceMuted,
			Colors.TextSecondary,
			13,
			Enum.Font.GothamBold
		)
		btn.Name = "Tab_" .. def.key
		btn.LayoutOrder = index
		btn.AutoButtonColor = false
		btn.Size = UDim2.fromScale(1 / #tabDefs, 1)
		btn.TextTruncate = Enum.TextTruncate.AtEnd
		tabButtons[def.key] = btn

		local indicator = Instance.new("Frame")
		indicator.Name = "Indicator"
		indicator.AnchorPoint = Vector2.new(0, 1)
		indicator.Position = UDim2.fromScale(0, 1)
		indicator.Size = UDim2.new(1, 0, 0, 3)
		indicator.BackgroundColor3 = Colors.Primary
		indicator.BorderSizePixel = 0
		indicator.Visible = false
		indicator.Parent = btn
		tabIndicators[def.key] = indicator

		btn.Activated:Connect(function()
			playClick()
			setActiveTab(def.key)
		end)
	end

	-- Content area
	local contentTop = headerHeight + MIN_TOUCH_SIZE + 3
	local contentArea = Instance.new("Frame")
	contentArea.Name = "ContentArea"
	contentArea.Position = UDim2.fromOffset(0, contentTop)
	contentArea.Size = UDim2.new(1, 0, 1, -contentTop)
	contentArea.BackgroundTransparency = 1
	contentArea.Parent = card
	addPadding(contentArea, 12, 14, 12, 14)

	tabPanels.report = buildReportPanel(contentArea)
	tabPanels.stats = buildStatsPanel(contentArea)
	tabPanels.stickers = buildStickersPanel(contentArea)
	tabPanels.explore = buildExplorePanel(contentArea)
	tabPanels.settings = buildSettingsPanel(contentArea)
end

local function cleanupConnections(): ()
	for _, conn in ipairs(connections) do
		conn:Disconnect()
	end
	table.clear(connections)
end

function ReportUI.init(callbacks: ReportCallbacks): ()
	currentCallbacks = callbacks

	local localPlayer = Players.LocalPlayer
	if localPlayer == nil then
		return
	end
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	cleanupConnections()
	local existing = playerGui:FindFirstChild(GUI_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	table.clear(tabButtons)
	table.clear(tabIndicators)
	table.clear(tabPanels)
	table.clear(gradeFilterButtons)
	table.clear(textScaleButtons)

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = 35
	gui.Parent = playerGui

	buildHud(gui)
	buildModal(gui)

	initialized = true
	if modalOpen and modalRoot ~= nil then
		modalRoot.Visible = true
	end
end

function ReportUI.open(reportData: Types.PlayerSaveData, initialTab: ReportTab?): ()
	if not initialized or modalRoot == nil then
		return
	end

	currentData = reportData

	local prefs = reportData.preferences or Config.DEFAULT_PREFERENCES
	local vol = clampVolume(prefs.audioVolume)
	local scale = normalizeTextScale(prefs.textScale)
	savedPrefs.audioVolume = vol
	savedPrefs.textScale = scale
	draftPrefs.audioVolume = vol
	draftPrefs.textScale = scale

	clearSaveStatus()

	local targetTab: ReportTab
	if initialTab ~= nil then
		targetTab = initialTab
		pendingTab = nil
	elseif pendingTab ~= nil then
		targetTab = pendingTab
		pendingTab = nil
	elseif modalOpen then
		targetTab = activeTab
	else
		targetTab = "report"
	end

	modalOpen = true
	modalRoot.Visible = true
	if hudContainer ~= nil then
		hudContainer.Visible = false
	end

	renderReportTab()
	renderStatsTab()
	renderStickersTab()
	renderExploreTab()
	updateSettingsVisuals()
	setActiveTab(targetTab)
end

function ReportUI.close(): ()
	isDraggingSlider = false
	pendingTab = nil
	clearSaveStatus()

	if modalOpen then
		AudioController.setVolume(savedPrefs.audioVolume)
	end

	modalOpen = false
	if modalRoot ~= nil then
		modalRoot.Visible = false
	end
	if hudContainer ~= nil then
		hudContainer.Visible = hudVisible
	end
end

function ReportUI.setHudVisible(visible: boolean): ()
	hudVisible = visible
	if hudContainer ~= nil then
		hudContainer.Visible = visible and not modalOpen
	end
end

function ReportUI.isOpen(): boolean
	return modalOpen
end

return ReportUI
