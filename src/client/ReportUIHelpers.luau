--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local Types = require(Shared:WaitForChild("Types"))

export type TextScaleOption = {
	value: number,
	shortLabel: string,
	fullLabel: string,
}

export type AchievementDef = {
	id: string,
	title: string,
	description: string,
}

local ReportUIHelpers = {}

ReportUIHelpers.TEXT_SCALE_OPTIONS = {
	{ value = 0.9, shortLabel = "Kecil", fullLabel = "Kecil 0.9×" },
	{ value = 1.0, shortLabel = "Normal", fullLabel = "Normal 1.0×" },
	{ value = 1.15, shortLabel = "Besar", fullLabel = "Besar 1.15×" },
	{ value = 1.3, shortLabel = "Ekstra", fullLabel = "Ekstra 1.3×" },
} :: { TextScaleOption }

ReportUIHelpers.EXPLORE_EMPTY_MESSAGE =
	"Belum ada data jelajah. Mulai berkeliling Dusun Cimpon untuk mencatat progres."

ReportUIHelpers.DEFAULT_EXPLORATION_BADGES = {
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
	{
		id = "pemburu_rahasia",
		title = "Pemburu Rahasia",
		description = "Menemukan petunjuk dan menuntaskan misi rahasia Dusun Cimpon.",
		unlocked = false,
		progress = 0,
		target = 12,
	},
	{
		id = "pemancing_cimpon",
		title = "Pemancing Cimpon",
		description = "Menangkap ikan di Kolam Pancing Nana sekitar Dusun Cimpon.",
		unlocked = false,
		progress = 0,
		target = 5,
	},
	{
		id = "kapten_klub",
		title = "Kapten Klub",
		description = "Memimpin perolehan poin dan menjadi kapten klub sekolah.",
		unlocked = false,
		progress = 0,
		target = 1,
	},
	{
		id = "master_minigame",
		title = "Master Mini-Game",
		description = "Mencapai skor terbaik pada mini-game edukasi SDN Cimpon.",
		unlocked = false,
		progress = 0,
		target = 1,
	},
	{
		id = "warga_teladan",
		title = "Warga Teladan",
		description = "Berpartisipasi aktif dalam kegiatan gotong royong Dusun Cimpon.",
		unlocked = false,
		progress = 0,
		target = 3,
	},
	{
		id = "petani_cimpon",
		title = "Petani Cimpon",
		description = "Memanen hasil tanaman di kebun atau sawah Dusun Cimpon.",
		unlocked = false,
		progress = 0,
		target = 5,
	},
	{
		id = "koki_bantul",
		title = "Koki Cilik Bantul",
		description = "Memasak jajanan khas DIY di Dusun Cimpon.",
		unlocked = false,
		progress = 0,
		target = 3,
	},
	{
		id = "kurir_teladan",
		title = "Kurir Teladan",
		description = "Mengantar paket warga di sekitar Dusun Cimpon.",
		unlocked = false,
		progress = 0,
		target = 3,
	},
	{
		id = "kolektor_koperasi",
		title = "Kolektor Koperasi",
		description = "Mengoleksi alat tulis dari koperasi sekolah.",
		unlocked = false,
		progress = 0,
		target = 5,
	},
	{
		id = "atlet_taman",
		title = "Atlet Taman",
		description = "Bermain aktif di taman bermain dan lapangan voli.",
		unlocked = false,
		progress = 0,
		target = 3,
	},
	{
		id = "sahabat_cimpon",
		title = "Sahabat Cimpon",
		description = "Menjadi akrab dengan 3 warga Dusun Cimpon.",
		unlocked = false,
		progress = 0,
		target = 3,
	},
	{
		id = "pembaca_koran",
		title = "Pembaca Koran",
		description = "Membaca edisi Koran Dusun Cimpon secara rutin.",
		unlocked = false,
		progress = 0,
		target = 3,
	},
	{
		id = "pahlawan_dusun",
		title = "Pahlawan Dusun",
		description = "Membantu menyelesaikan drama harian warga Dusun Cimpon.",
		unlocked = false,
		progress = 0,
		target = 2,
	},
	{
		id = "pengirim_surat",
		title = "Pengirim Surat",
		description = "Mengirim atau menerima surat melalui Balai Dusun Cimpon.",
		unlocked = false,
		progress = 0,
		target = 3,
	},
	{
		id = "master_rahasia_26",
		title = "Detektif Legenda",
		description = "Mengungkap seluruh 26 misi rahasia di Dusun Cimpon.",
		unlocked = false,
		progress = 0,
		target = 26,
	},
} :: { Types.BadgeProgress }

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
ReportUIHelpers.Colors = Colors

local subjectLabelMap: { [string]: string } = {}
for _, subj in ipairs(Config.SUBJECTS) do
	subjectLabelMap[subj.code] = subj.label
end

local examTypeLabelMap: { [string]: string } = {}
for _, examTypeDef in ipairs(Config.EXAM_TYPES) do
	examTypeLabelMap[examTypeDef.code] = examTypeDef.label
end

function ReportUIHelpers.addCorner(parent: GuiObject, radiusPx: number): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radiusPx)
	corner.Parent = parent
	return corner
end

function ReportUIHelpers.addStroke(
	parent: GuiObject,
	color: Color3,
	thickness: number?
): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = color
	stroke.Thickness = thickness or 1
	stroke.Parent = parent
	return stroke
end

function ReportUIHelpers.addPadding(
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

function ReportUIHelpers.makeLabel(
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

function ReportUIHelpers.makeButton(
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

function ReportUIHelpers.clearDynamicChildren(container: GuiObject): ()
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

function ReportUIHelpers.clampVolume(vol: number): number
	if vol ~= vol then
		return Config.DEFAULT_PREFERENCES.audioVolume
	end
	return math.clamp(math.floor(vol * 100 + 0.5) / 100, 0, 1)
end

function ReportUIHelpers.normalizeTextScale(scale: number): number
	if scale ~= scale then
		return Config.DEFAULT_PREFERENCES.textScale
	end
	local closest = ReportUIHelpers.TEXT_SCALE_OPTIONS[2].value
	local bestDiff = math.huge
	for _, opt in ipairs(ReportUIHelpers.TEXT_SCALE_OPTIONS) do
		local diff = math.abs(scale - opt.value)
		if diff < bestDiff then
			bestDiff = diff
			closest = opt.value
		end
	end
	return closest
end

function ReportUIHelpers.getTextScaleOption(scale: number): TextScaleOption
	for _, opt in ipairs(ReportUIHelpers.TEXT_SCALE_OPTIONS) do
		if math.abs(opt.value - scale) < 0.01 then
			return opt
		end
	end
	return ReportUIHelpers.TEXT_SCALE_OPTIONS[2]
end

function ReportUIHelpers.getSubjectLabel(code: string): string
	return subjectLabelMap[code] or code
end

function ReportUIHelpers.getExamTypeLabel(code: string): string
	return examTypeLabelMap[code] or string.upper(code)
end

function ReportUIHelpers.getModeLabel(mode: Types.ExamMode): string
	if mode == "real" then
		return "Asli"
	end
	return "Cepat"
end

function ReportUIHelpers.getScoreColors(score: number): (Color3, Color3)
	if score >= 75 then
		return Colors.ScoreGreen, Colors.ScoreGreenSoft
	elseif score >= 50 then
		return Colors.ScoreAmber, Colors.ScoreAmberSoft
	else
		return Colors.ScoreRed, Colors.ScoreRedSoft
	end
end

function ReportUIHelpers.countUnlockedAchievements(data: Types.PlayerSaveData): number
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

function ReportUIHelpers.collectSortedScores(
	data: Types.PlayerSaveData
): { Types.BestScoreEntry }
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
		local labelA = ReportUIHelpers.getSubjectLabel(a.subject)
		local labelB = ReportUIHelpers.getSubjectLabel(b.subject)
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

function ReportUIHelpers.parseExplorationBadges(raw: any): { Types.BadgeProgress }
	local parsed: { Types.BadgeProgress } = {}
	if type(raw) ~= "table" then
		return parsed
	end
	for _, item in ipairs(raw) do
		if type(item) == "table" and type(item.title) == "string" then
			local target = if type(item.target) == "number" then math.max(item.target, 1) else 1
			local progress = if type(item.progress) == "number"
				then math.clamp(item.progress, 0, target)
				else 0
			local description = if type(item.description) == "string" then item.description else ""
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
	return parsed
end

function ReportUIHelpers.drawGearIcon(
	parent: GuiObject,
	iconColor: Color3,
	holeColor: Color3
): ()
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
		ReportUIHelpers.addCorner(tooth, 2)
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
	ReportUIHelpers.addCorner(body, 8)
	body.Parent = iconRoot

	local hole = Instance.new("Frame")
	hole.Name = "GearHole"
	hole.AnchorPoint = Vector2.new(0.5, 0.5)
	hole.Position = UDim2.fromScale(0.5, 0.5)
	hole.Size = UDim2.fromOffset(7, 7)
	hole.BackgroundColor3 = holeColor
	hole.BorderSizePixel = 0
	hole.ZIndex = parent.ZIndex + 3
	ReportUIHelpers.addCorner(hole, 4)
	hole.Parent = iconRoot
end

function ReportUIHelpers.drawStickerEmblem(parent: GuiObject, unlocked: boolean): ()
	local badge = Instance.new("Frame")
	badge.Name = "Emblem"
	badge.Size = UDim2.fromOffset(42, 42)
	badge.BackgroundColor3 = if unlocked then Colors.Gold else Colors.LockedIcon
	badge.BorderSizePixel = 0
	ReportUIHelpers.addCorner(badge, 21)
	ReportUIHelpers.addStroke(
		badge,
		if unlocked then Color3.fromRGB(244, 212, 110) else Colors.LockedBorder,
		2
	)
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
		ReportUIHelpers.addCorner(starPart, 2)
		starPart.Parent = badge
	end

	local centerDot = Instance.new("Frame")
	centerDot.Name = "CenterDot"
	centerDot.AnchorPoint = Vector2.new(0.5, 0.5)
	centerDot.Position = UDim2.fromScale(0.5, 0.5)
	centerDot.Size = UDim2.fromOffset(8, 8)
	centerDot.BackgroundColor3 = if unlocked then Colors.ScoreGreen else Colors.LockedIcon
	centerDot.BorderSizePixel = 0
	ReportUIHelpers.addCorner(centerDot, 4)
	centerDot.Parent = badge
end

function ReportUIHelpers.createStatCard(
	parent: GuiObject,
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
	ReportUIHelpers.addCorner(card, 12)
	ReportUIHelpers.addStroke(card, Colors.Border, 1)
	ReportUIHelpers.addPadding(card, 8, 8, 8, 8)
	card.Parent = parent

	local val = ReportUIHelpers.makeLabel(
		card,
		"0",
		22,
		valueColor,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	val.Size = UDim2.new(1, 0, 0, 30)
	val.Position = UDim2.fromOffset(0, 2)

	local cap = ReportUIHelpers.makeLabel(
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

function ReportUIHelpers.renderEmptyState(
	parent: ScrollingFrame,
	titleText: string,
	subtitleText: string
): ()
	local box = Instance.new("Frame")
	box.Name = "EmptyState"
	box.Size = UDim2.new(1, -6, 0, 140)
	box.BackgroundColor3 = Colors.SurfaceWhite
	box.BorderSizePixel = 0
	ReportUIHelpers.addCorner(box, 12)
	ReportUIHelpers.addStroke(box, Colors.Border, 1)
	ReportUIHelpers.addPadding(box, 20, 20, 20, 20)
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
	ReportUIHelpers.addCorner(iconChip, 18)
	iconChip.Parent = box

	local iconText = ReportUIHelpers.makeLabel(
		iconChip,
		"SD",
		13,
		Colors.Primary,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	iconText.Size = UDim2.fromScale(1, 1)

	local title = ReportUIHelpers.makeLabel(
		box,
		titleText,
		15,
		Colors.TextPrimary,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	title.Size = UDim2.new(1, 0, 0, 22)
	title.TextWrapped = true

	local subtitle = ReportUIHelpers.makeLabel(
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

function ReportUIHelpers.createScoreRow(
	parent: ScrollingFrame,
	index: number,
	entry: Types.BestScoreEntry
): ()
	local badgeColor, softBg = ReportUIHelpers.getScoreColors(entry.score)
	local row = Instance.new("Frame")
	row.Name = string.format("ScoreRow_%03d", index)
	row.LayoutOrder = index
	row.Size = UDim2.new(1, -6, 0, 74)
	row.AutomaticSize = Enum.AutomaticSize.Y
	row.BackgroundColor3 = Colors.SurfaceWhite
	row.BorderSizePixel = 0
	ReportUIHelpers.addCorner(row, 12)
	ReportUIHelpers.addStroke(row, Colors.Border, 1)
	ReportUIHelpers.addPadding(row, 10, 12, 10, 12)
	row.Parent = parent

	local rowLayout = Instance.new("UIListLayout")
	rowLayout.FillDirection = Enum.FillDirection.Horizontal
	rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rowLayout.Padding = UDim.new(0, 10)
	rowLayout.Parent = row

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

	local subjectTitle = ReportUIHelpers.makeLabel(
		infoCol,
		ReportUIHelpers.getSubjectLabel(entry.subject),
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
		ReportUIHelpers.getExamTypeLabel(entry.examType)
	)
	local metaLabel = ReportUIHelpers.makeLabel(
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
	ReportUIHelpers.addCorner(modeBadge, 6)
	ReportUIHelpers.addPadding(modeBadge, 0, 8, 0, 8)
	modeBadge.Parent = chipsRow

	local modeLabel = ReportUIHelpers.makeLabel(
		modeBadge,
		"Mode " .. ReportUIHelpers.getModeLabel(entry.mode),
		11,
		if entry.mode == "real" then Colors.Primary else Colors.TextSecondary,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	modeLabel.AutomaticSize = Enum.AutomaticSize.X
	modeLabel.Size = UDim2.fromScale(0, 1)

	local countLabel = ReportUIHelpers.makeLabel(
		chipsRow,
		string.format("Benar %d/%d", entry.correctCount, entry.totalCount),
		11,
		Colors.TextMuted,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	countLabel.AutomaticSize = Enum.AutomaticSize.X
	countLabel.Size = UDim2.fromScale(0, 1)

	local scoreBox = Instance.new("Frame")
	scoreBox.Name = "ScoreBadge"
	scoreBox.LayoutOrder = 2
	scoreBox.Size = UDim2.fromOffset(74, 54)
	scoreBox.BackgroundColor3 = softBg
	scoreBox.BorderSizePixel = 0
	ReportUIHelpers.addCorner(scoreBox, 10)
	ReportUIHelpers.addStroke(scoreBox, badgeColor, 1.5)
	scoreBox.Parent = row

	local scoreValue = ReportUIHelpers.makeLabel(
		scoreBox,
		tostring(math.floor(entry.score + 0.5)),
		21,
		badgeColor,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	scoreValue.Size = UDim2.new(1, 0, 0, 30)
	scoreValue.Position = UDim2.fromOffset(0, 4)

	local scoreCap = ReportUIHelpers.makeLabel(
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

function ReportUIHelpers.createStickerCard(
	parent: ScrollingFrame,
	index: number,
	def: AchievementDef,
	isUnlocked: boolean
): ()
	local card = Instance.new("Frame")
	card.Name = "Sticker_" .. def.id
	card.LayoutOrder = index
	card.BackgroundColor3 = if isUnlocked then Colors.GoldSoft else Colors.LockedBg
	card.BorderSizePixel = 0
	ReportUIHelpers.addCorner(card, 12)
	ReportUIHelpers.addStroke(
		card,
		if isUnlocked then Colors.GoldBorder else Colors.LockedBorder,
		1.5
	)
	ReportUIHelpers.addPadding(card, 12, 12, 12, 12)
	card.Parent = parent

	local cardLayout = Instance.new("UIListLayout")
	cardLayout.FillDirection = Enum.FillDirection.Horizontal
	cardLayout.VerticalAlignment = Enum.VerticalAlignment.Top
	cardLayout.Padding = UDim.new(0, 10)
	cardLayout.Parent = card

	ReportUIHelpers.drawStickerEmblem(card, isUnlocked)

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
	ReportUIHelpers.addCorner(statusBadge, 5)
	ReportUIHelpers.addPadding(statusBadge, 0, 7, 0, 7)
	statusBadge.Parent = textCol

	local statusText = ReportUIHelpers.makeLabel(
		statusBadge,
		if isUnlocked then "TERBUKA" else "TERKUNCI",
		10,
		Colors.White,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	statusText.AutomaticSize = Enum.AutomaticSize.X
	statusText.Size = UDim2.fromScale(0, 1)

	local titleLabel = ReportUIHelpers.makeLabel(
		textCol,
		def.title,
		14,
		if isUnlocked then Colors.TextPrimary else Colors.TextSecondary,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	titleLabel.Size = UDim2.new(1, 0, 0, 18)
	titleLabel.TextTruncate = Enum.TextTruncate.AtEnd

	local descLabel = ReportUIHelpers.makeLabel(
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

function ReportUIHelpers.createExploreBadgeCard(
	parent: ScrollingFrame,
	index: number,
	badge: Types.BadgeProgress
): ()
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
	ReportUIHelpers.addCorner(card, 12)
	ReportUIHelpers.addStroke(card, if isUnlocked then Colors.GoldBorder else Colors.Border, 1.5)
	ReportUIHelpers.addPadding(card, 10, 14, 10, 14)
	card.Parent = parent

	local headerRow = Instance.new("Frame")
	headerRow.Name = "HeaderRow"
	headerRow.BackgroundTransparency = 1
	headerRow.Size = UDim2.new(1, 0, 0, 22)
	headerRow.Parent = card

	local titleLabel = ReportUIHelpers.makeLabel(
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

	local countLabel = ReportUIHelpers.makeLabel(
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
	ReportUIHelpers.addCorner(statusBadge, 5)
	ReportUIHelpers.addPadding(statusBadge, 0, 7, 0, 7)
	statusBadge.Parent = rightGroup

	local statusText = ReportUIHelpers.makeLabel(
		statusBadge,
		if isUnlocked then "TERBUKA" else "PROGRES",
		10,
		Colors.White,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	statusText.AutomaticSize = Enum.AutomaticSize.X
	statusText.Size = UDim2.fromScale(0, 1)

	local descLabel = ReportUIHelpers.makeLabel(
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
	ReportUIHelpers.addCorner(track, 5)
	track.Parent = card

	local fill = Instance.new("Frame")
	fill.Name = "ProgressFill"
	fill.Size = UDim2.fromScale(pct, 1)
	fill.BackgroundColor3 = if isUnlocked then Colors.ScoreGreen else Colors.Primary
	fill.BorderSizePixel = 0
	ReportUIHelpers.addCorner(fill, 5)
	fill.Parent = track
end

return ReportUIHelpers
