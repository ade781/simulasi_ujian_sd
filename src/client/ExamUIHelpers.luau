--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared:WaitForChild("AssetIds"))
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local Types = require(Shared:WaitForChild("Types"))

export type ScaledLabelEntry = {
	label: TextLabel,
	baseSize: number,
}

export type NavButtonEntry = {
	button: TextButton,
	stroke: UIStroke,
}

export type TimerStyle = {
	bg: Color3,
	stroke: Color3,
	text: Color3,
}

export type ReviewVisual = {
	bg: Color3,
	border: Color3,
	text: Color3,
	label: string,
}

local Colors = table.freeze({
	Backdrop = Color3.fromRGB(16, 24, 20),
	PanelBg = Color3.fromRGB(246, 244, 236),
	HeaderBg = SchoolPalette.Exterior.SignTextBlue,
	HeaderText = Color3.fromRGB(250, 252, 255),
	HeaderSubText = Color3.fromRGB(210, 224, 244),
	CardBg = Color3.fromRGB(255, 255, 255),
	CardBorder = Color3.fromRGB(210, 216, 222),
	SoftBg = Color3.fromRGB(238, 241, 245),
	Ink = Color3.fromRGB(28, 36, 44),
	InkMuted = Color3.fromRGB(84, 96, 108),
	InkSoft = Color3.fromRGB(116, 126, 138),

	PrimaryBlue = SchoolPalette.Exterior.SignTextBlue,
	PrimaryBlueHover = Color3.fromRGB(24, 56, 108),
	PrimaryBlueSoft = Color3.fromRGB(228, 238, 252),
	PrimaryBlueBorder = Color3.fromRGB(96, 140, 204),

	Green = Color3.fromRGB(36, 134, 76),
	GreenSoft = Color3.fromRGB(224, 245, 231),
	GreenBorder = Color3.fromRGB(72, 168, 106),
	GreenText = Color3.fromRGB(20, 96, 52),

	Amber = Color3.fromRGB(204, 122, 12),
	AmberSoft = Color3.fromRGB(254, 243, 212),
	AmberBorder = Color3.fromRGB(228, 164, 42),
	AmberText = Color3.fromRGB(132, 74, 6),

	Red = Color3.fromRGB(190, 44, 44),
	RedSoft = Color3.fromRGB(253, 228, 228),
	RedBorder = Color3.fromRGB(220, 82, 82),
	RedText = Color3.fromRGB(142, 24, 24),

	Gold = Color3.fromRGB(218, 158, 18),
	GoldSoft = Color3.fromRGB(255, 244, 204),

	DisabledBg = Color3.fromRGB(204, 210, 216),
	DisabledText = Color3.fromRGB(108, 118, 128),

	White = Color3.fromRGB(255, 255, 255),
	FooterBg = Color3.fromRGB(252, 252, 250),
	ExplanationBg = Color3.fromRGB(236, 244, 252),
	NavEmptyBg = Color3.fromRGB(224, 229, 234),
	NavEmptyText = Color3.fromRGB(58, 68, 78),
	NavAnsweredBg = Color3.fromRGB(46, 150, 88),
	NavFlaggedBg = Color3.fromRGB(224, 152, 24),
	ProctorBg = Color3.fromRGB(24, 52, 92),
	ToastBg = Color3.fromRGB(28, 36, 44),
})

local OPTION_LETTERS = {
	"A",
	"B",
	"C",
	"D",
	"E",
	"F",
}

local SUBJECT_LABELS: { [string]: string } = {}
for _, def in ipairs(Config.SUBJECTS) do
	SUBJECT_LABELS[def.code] = def.label
end

local EXAM_TYPE_LABELS: { [string]: string } = {}
for _, def in ipairs(Config.EXAM_TYPES) do
	EXAM_TYPE_LABELS[def.code] = def.label
end

local ACHIEVEMENT_TITLES: { [string]: string } = {}
for _, def in ipairs(Config.ACHIEVEMENTS) do
	ACHIEVEMENT_TITLES[def.id] = def.title
end

local ExamUIHelpers = {}

ExamUIHelpers.Colors = Colors

function ExamUIHelpers.clampTextScale(scale: number): number
	if scale ~= scale then
		return Config.DEFAULT_PREFERENCES.textScale
	end
	return math.clamp(scale, 0.85, 1.4)
end

function ExamUIHelpers.scaledFontSize(baseSize: number, textScale: number): number
	return math.max(11, math.round(baseSize * textScale))
end

function ExamUIHelpers.getOptionLetter(index: number): string
	return OPTION_LETTERS[index] or tostring(index)
end

function ExamUIHelpers.formatTimeMMSS(totalSeconds: number): string
	local clamped = math.max(0, math.floor(totalSeconds + 0.5))
	local minutes = math.floor(clamped / 60)
	local seconds = clamped % 60
	return string.format("%02d:%02d", minutes, seconds)
end

function ExamUIHelpers.getSubjectLabel(code: string): string
	return SUBJECT_LABELS[code] or code
end

function ExamUIHelpers.getExamTypeLabel(code: string): string
	return EXAM_TYPE_LABELS[code] or code
end

function ExamUIHelpers.getAchievementTitle(achId: string): string
	return ACHIEVEMENT_TITLES[achId] or achId
end

function ExamUIHelpers.getQuickDurationDefault(grade: number): number
	return Config.QUICK_MODE.durationMinutesByGrade[grade] or 10
end

function ExamUIHelpers.getModeDisplayLabel(mode: Types.ExamMode): string
	if mode == "quick_5" then
		return "Kuis Kilat (5 Soal)"
	elseif mode == "quick" then
		return "Mode Cepat"
	end
	return "Mode Asli"
end

function ExamUIHelpers.findCatalogEntry(
	catalogEntries: { Types.ExamCatalogEntry },
	grade: number,
	semester: number,
	subject: string,
	examType: Types.ExamType
): Types.ExamCatalogEntry?
	for _, entry in ipairs(catalogEntries) do
		if
			entry.grade == grade
			and entry.semester == semester
			and entry.subject == subject
			and entry.examType == examType
		then
			return entry
		end
	end
	return nil
end

function ExamUIHelpers.resolveQuestionImageId(q: Types.ClientQuestion): string?
	if q.imageRef ~= nil and string.match(q.imageRef, "%S") ~= nil then
		local assetId = AssetIds.Images[q.imageRef]
		if
			assetId ~= nil
			and string.sub(assetId, 1, 13) == "rbxassetid://"
			and #assetId > 13
		then
			return assetId
		end
		return nil
	elseif
		q.imageUrl ~= nil
		and string.sub(q.imageUrl, 1, 13) == "rbxassetid://"
		and #q.imageUrl > 13
	then
		return q.imageUrl
	end
	return nil
end

function ExamUIHelpers.getTimerStyle(remainingSeconds: number): TimerStyle
	if remainingSeconds <= 30 then
		return {
			bg = Colors.RedSoft,
			stroke = Colors.RedBorder,
			text = Colors.RedText,
		}
	elseif remainingSeconds < 120 then
		return {
			bg = Colors.AmberSoft,
			stroke = Colors.AmberBorder,
			text = Colors.AmberText,
		}
	end
	return {
		bg = Colors.PrimaryBlueSoft,
		stroke = Colors.PrimaryBlueBorder,
		text = Colors.PrimaryBlue,
	}
end

function ExamUIHelpers.getReviewVisual(isCorrect: boolean, isBlank: boolean): ReviewVisual
	if isCorrect then
		return {
			bg = Colors.GreenSoft,
			border = Colors.GreenBorder,
			text = Colors.GreenText,
			label = "Benar",
		}
	elseif isBlank then
		return {
			bg = Colors.SoftBg,
			border = Colors.CardBorder,
			text = Colors.InkMuted,
			label = "Kosong",
		}
	end
	return {
		bg = Colors.RedSoft,
		border = Colors.RedBorder,
		text = Colors.RedText,
		label = "Salah",
	}
end

function ExamUIHelpers.countReviewBreakdown(review: { Types.ExamReviewItem }): (number, number)
	local wrongCount = 0
	local blankCount = 0
	for _, item in ipairs(review) do
		if item.selectedIndex == nil then
			blankCount += 1
		elseif not item.isCorrect then
			wrongCount += 1
		end
	end
	return wrongCount, blankCount
end

function ExamUIHelpers.formatUserAnswerText(item: Types.ExamReviewItem): string
	if item.selectedIndex ~= nil then
		local opt = item.options[item.selectedIndex] or ""
		return string.format("%s. %s", ExamUIHelpers.getOptionLetter(item.selectedIndex), opt)
	end
	return "Tidak dijawab"
end

function ExamUIHelpers.formatCorrectAnswerText(item: Types.ExamReviewItem): string
	local opt = item.options[item.correctIndex] or ""
	return string.format("%s. %s", ExamUIHelpers.getOptionLetter(item.correctIndex), opt)
end

function ExamUIHelpers.addCorner(parent: Instance, radiusPx: number): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radiusPx)
	corner.Parent = parent
	return corner
end

function ExamUIHelpers.addStroke(parent: Instance, color: Color3, thickness: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness or 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

function ExamUIHelpers.addPadding(
	parent: Instance,
	top: number,
	right: number,
	bottom: number,
	left: number
): UIPadding
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, top)
	pad.PaddingRight = UDim.new(0, right)
	pad.PaddingBottom = UDim.new(0, bottom)
	pad.PaddingLeft = UDim.new(0, left)
	pad.Parent = parent
	return pad
end

function ExamUIHelpers.addHeaderPatch(header: Instance, color: Color3): Frame
	local patch = Instance.new("Frame")
	patch.Size = UDim2.new(1, 0, 0, 14)
	patch.Position = UDim2.new(0, 0, 1, -14)
	patch.BackgroundColor3 = color
	patch.BorderSizePixel = 0
	patch.Parent = header
	return patch
end

function ExamUIHelpers.addFooterChrome(footer: Instance, color: Color3): ()
	local patch = Instance.new("Frame")
	patch.Size = UDim2.new(1, 0, 0, 14)
	patch.BackgroundColor3 = color
	patch.BorderSizePixel = 0
	patch.Parent = footer

	local line = Instance.new("Frame")
	line.Size = UDim2.new(1, 0, 0, 1)
	line.BackgroundColor3 = Colors.CardBorder
	line.BorderSizePixel = 0
	line.Parent = footer
end

function ExamUIHelpers.buildSectionLabel(parent: Instance, order: number, text: string): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Name = "Section_" .. tostring(order)
	lbl.LayoutOrder = order
	lbl.Size = UDim2.new(1, 0, 0, 20)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 13
	lbl.TextColor3 = Colors.InkMuted
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Text = text
	lbl.Parent = parent
	return lbl
end

function ExamUIHelpers.buildStatChip(
	parent: Instance,
	layoutOrder: number,
	title: string,
	value: string,
	bgColor: Color3,
	textColor: Color3
): Frame
	local chip = Instance.new("Frame")
	chip.Name = "Stat_" .. title
	chip.LayoutOrder = layoutOrder
	chip.Size = UDim2.fromOffset(92, 54)
	chip.BackgroundColor3 = bgColor
	chip.BorderSizePixel = 0
	chip.Parent = parent
	ExamUIHelpers.addCorner(chip, 10)
	ExamUIHelpers.addPadding(chip, 6, 8, 6, 8)

	local valLabel = Instance.new("TextLabel")
	valLabel.Size = UDim2.new(1, 0, 0, 24)
	valLabel.BackgroundTransparency = 1
	valLabel.Font = Enum.Font.GothamBold
	valLabel.TextSize = 19
	valLabel.TextColor3 = textColor
	valLabel.Text = value
	valLabel.Parent = chip

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Position = UDim2.fromOffset(0, 24)
	titleLabel.Size = UDim2.new(1, 0, 0, 18)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.GothamMedium
	titleLabel.TextSize = 12
	titleLabel.TextColor3 = Colors.InkMuted
	titleLabel.Text = title
	titleLabel.Parent = chip

	return chip
end

function ExamUIHelpers.buildNavButton(
	parent: Instance,
	idx: number,
	onActivated: () -> ()
): NavButtonEntry
	local btn = Instance.new("TextButton")
	btn.Name = "Nav_" .. tostring(idx)
	btn.LayoutOrder = idx
	btn.Size = UDim2.fromOffset(44, 42)
	btn.BackgroundColor3 = Colors.NavEmptyBg
	btn.BorderSizePixel = 0
	btn.Font = Enum.Font.GothamBold
	btn.TextSize = 14
	btn.TextColor3 = Colors.NavEmptyText
	btn.Text = tostring(idx)
	btn.AutoButtonColor = true
	btn.Parent = parent
	ExamUIHelpers.addCorner(btn, 8)
	local stroke = ExamUIHelpers.addStroke(btn, Colors.CardBorder, 1)
	btn.Activated:Connect(onActivated)
	return {
		button = btn,
		stroke = stroke,
	}
end

function ExamUIHelpers.buildOptionButton(
	parent: Instance,
	optIdx: number,
	optText: string,
	isSelected: boolean,
	textScale: number,
	onActivated: () -> ()
): (TextButton, TextLabel)
	local letter = ExamUIHelpers.getOptionLetter(optIdx)
	local btn = Instance.new("TextButton")
	btn.Name = "Option_" .. letter
	btn.LayoutOrder = optIdx
	btn.Size = UDim2.fromScale(1, 0)
	btn.AutomaticSize = Enum.AutomaticSize.Y
	btn.BackgroundColor3 = if isSelected then Colors.PrimaryBlueSoft else Colors.CardBg
	btn.BorderSizePixel = 0
	btn.Text = ""
	btn.AutoButtonColor = true
	btn.Parent = parent

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(0, 50)
	sizeConstraint.Parent = btn

	ExamUIHelpers.addCorner(btn, 10)
	ExamUIHelpers.addStroke(
		btn,
		if isSelected then Colors.PrimaryBlue else Colors.CardBorder,
		if isSelected then 2 else 1
	)
	ExamUIHelpers.addPadding(btn, 10, 12, 10, 12)

	local row = Instance.new("Frame")
	row.Name = "Row"
	row.BackgroundTransparency = 1
	row.Size = UDim2.fromScale(1, 0)
	row.AutomaticSize = Enum.AutomaticSize.Y
	row.Parent = btn

	local letterChip = Instance.new("Frame")
	letterChip.Name = "Letter"
	letterChip.Size = UDim2.fromOffset(32, 32)
	letterChip.Position = UDim2.fromOffset(0, 0)
	letterChip.BackgroundColor3 = if isSelected then Colors.PrimaryBlue else Colors.SoftBg
	letterChip.BorderSizePixel = 0
	letterChip.Parent = row
	ExamUIHelpers.addCorner(letterChip, 16)

	local letterLabel = Instance.new("TextLabel")
	letterLabel.Size = UDim2.fromScale(1, 1)
	letterLabel.BackgroundTransparency = 1
	letterLabel.Font = Enum.Font.GothamBold
	letterLabel.TextSize = 15
	letterLabel.Text = letter
	letterLabel.TextColor3 = if isSelected then Colors.White else Colors.Ink
	letterLabel.Parent = letterChip

	local optLabel = Instance.new("TextLabel")
	optLabel.Name = "OptionText"
	optLabel.Position = UDim2.fromOffset(44, 0)
	optLabel.Size = UDim2.new(1, -44, 0, 0)
	optLabel.AutomaticSize = Enum.AutomaticSize.Y
	optLabel.BackgroundTransparency = 1
	optLabel.Font = if isSelected then Enum.Font.GothamMedium else Enum.Font.Gotham
	optLabel.TextSize = ExamUIHelpers.scaledFontSize(15, textScale)
	optLabel.TextColor3 = if isSelected then Colors.PrimaryBlue else Colors.Ink
	optLabel.TextXAlignment = Enum.TextXAlignment.Left
	optLabel.TextYAlignment = Enum.TextYAlignment.Center
	optLabel.TextWrapped = true
	optLabel.Text = optText
	optLabel.Parent = row

	local optConstraint = Instance.new("UISizeConstraint")
	optConstraint.MinSize = Vector2.new(0, 32)
	optConstraint.Parent = optLabel

	btn.Activated:Connect(onActivated)
	return btn, optLabel
end

function ExamUIHelpers.buildAutoPill(
	parent: Instance,
	layoutOrder: number,
	height: number,
	radius: number,
	padX: number,
	bgColor: Color3,
	textColor: Color3,
	text: string,
	textSize: number,
	borderColor: Color3?,
	borderThickness: number?
): Frame
	local pill = Instance.new("Frame")
	pill.LayoutOrder = layoutOrder
	pill.Size = UDim2.fromOffset(0, height)
	pill.AutomaticSize = Enum.AutomaticSize.X
	pill.BackgroundColor3 = bgColor
	pill.BorderSizePixel = 0
	pill.Parent = parent
	ExamUIHelpers.addCorner(pill, radius)
	if borderColor ~= nil then
		ExamUIHelpers.addStroke(pill, borderColor, borderThickness or 1)
	end
	ExamUIHelpers.addPadding(pill, 0, padX, 0, padX)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(0, 1)
	lbl.AutomaticSize = Enum.AutomaticSize.X
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = textSize
	lbl.TextColor3 = textColor
	lbl.Text = text
	lbl.Parent = pill

	return pill
end

function ExamUIHelpers.buildResultSummaryCard(
	parent: Instance,
	result: Types.ExamResultPayload
): Frame
	local wrongCount, blankCount = ExamUIHelpers.countReviewBreakdown(result.review)

	local hero = Instance.new("Frame")
	hero.Name = "SummaryCard"
	hero.LayoutOrder = 1
	hero.Size = UDim2.fromScale(1, 0)
	hero.AutomaticSize = Enum.AutomaticSize.Y
	hero.BackgroundColor3 = Colors.CardBg
	hero.BorderSizePixel = 0
	hero.Parent = parent
	ExamUIHelpers.addCorner(hero, 12)
	ExamUIHelpers.addStroke(
		hero,
		if result.passed then Colors.GreenBorder else Colors.AmberBorder,
		1.5
	)
	ExamUIHelpers.addPadding(hero, 16, 16, 16, 16)

	local heroLayout = Instance.new("UIListLayout")
	heroLayout.SortOrder = Enum.SortOrder.LayoutOrder
	heroLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	heroLayout.Padding = UDim.new(0, 10)
	heroLayout.Parent = hero

	local scoreCircle = Instance.new("Frame")
	scoreCircle.Name = "ScoreBadge"
	scoreCircle.LayoutOrder = 1
	scoreCircle.Size = UDim2.fromOffset(108, 108)
	scoreCircle.BackgroundColor3 = if result.passed then Colors.GreenSoft else Colors.AmberSoft
	scoreCircle.BorderSizePixel = 0
	scoreCircle.Parent = hero
	ExamUIHelpers.addCorner(scoreCircle, 54)
	ExamUIHelpers.addStroke(
		scoreCircle,
		if result.passed then Colors.Green else Colors.Amber,
		4
	)

	local scoreLbl = Instance.new("TextLabel")
	scoreLbl.Position = UDim2.fromOffset(0, 22)
	scoreLbl.Size = UDim2.new(1, 0, 0, 44)
	scoreLbl.BackgroundTransparency = 1
	scoreLbl.Font = Enum.Font.GothamBold
	scoreLbl.TextSize = 36
	scoreLbl.TextColor3 = if result.passed then Colors.GreenText else Colors.AmberText
	scoreLbl.Text = tostring(math.round(result.score))
	scoreLbl.Parent = scoreCircle

	local scoreCap = Instance.new("TextLabel")
	scoreCap.Position = UDim2.fromOffset(0, 68)
	scoreCap.Size = UDim2.new(1, 0, 0, 18)
	scoreCap.BackgroundTransparency = 1
	scoreCap.Font = Enum.Font.GothamBold
	scoreCap.TextSize = 11
	scoreCap.TextColor3 = Colors.InkMuted
	scoreCap.Text = "NILAI / 100"
	scoreCap.Parent = scoreCircle

	local badgeRow = Instance.new("Frame")
	badgeRow.Name = "Badges"
	badgeRow.LayoutOrder = 2
	badgeRow.Size = UDim2.fromScale(1, 0)
	badgeRow.AutomaticSize = Enum.AutomaticSize.Y
	badgeRow.BackgroundTransparency = 1
	badgeRow.Parent = hero

	local badgeLayout = Instance.new("UIListLayout")
	badgeLayout.FillDirection = Enum.FillDirection.Horizontal
	badgeLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	badgeLayout.Wraps = true
	badgeLayout.Padding = UDim.new(0, 8)
	badgeLayout.Parent = badgeRow

	ExamUIHelpers.buildAutoPill(
		badgeRow,
		1,
		30,
		8,
		14,
		if result.passed then Colors.Green else Colors.Amber,
		Colors.White,
		if result.passed then "LULUS KKM ≥ 75" else "Perlu Latihan Lagi",
		13
	)

	if result.isNewBest then
		ExamUIHelpers.buildAutoPill(
			badgeRow,
			2,
			30,
			8,
			14,
			Colors.GoldSoft,
			Colors.AmberText,
			"REKOR BARU!",
			13,
			Colors.Gold,
			1.5
		)
	end

	local metaLbl = Instance.new("TextLabel")
	metaLbl.LayoutOrder = 3
	metaLbl.Size = UDim2.fromScale(1, 0)
	metaLbl.AutomaticSize = Enum.AutomaticSize.Y
	metaLbl.BackgroundTransparency = 1
	metaLbl.Font = Enum.Font.Gotham
	metaLbl.TextSize = 12
	metaLbl.TextColor3 = Colors.InkMuted
	metaLbl.TextWrapped = true
	metaLbl.Text = string.format(
		"Kelas %d • Semester %d • %s • %s",
		result.grade,
		result.semester,
		ExamUIHelpers.getSubjectLabel(result.subject),
		ExamUIHelpers.getExamTypeLabel(result.examType)
	)
	metaLbl.Parent = hero

	local statsRow = Instance.new("Frame")
	statsRow.Name = "StatsRow"
	statsRow.LayoutOrder = 4
	statsRow.Size = UDim2.fromScale(1, 0)
	statsRow.AutomaticSize = Enum.AutomaticSize.Y
	statsRow.BackgroundTransparency = 1
	statsRow.Parent = hero

	local statsLayout = Instance.new("UIListLayout")
	statsLayout.FillDirection = Enum.FillDirection.Horizontal
	statsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	statsLayout.Wraps = true
	statsLayout.Padding = UDim.new(0, 8)
	statsLayout.Parent = statsRow

	ExamUIHelpers.buildStatChip(
		statsRow,
		1,
		"Benar",
		tostring(result.correctCount),
		Colors.GreenSoft,
		Colors.GreenText
	)
	ExamUIHelpers.buildStatChip(
		statsRow,
		2,
		"Salah",
		tostring(wrongCount),
		Colors.RedSoft,
		Colors.RedText
	)
	ExamUIHelpers.buildStatChip(
		statsRow,
		3,
		"Kosong",
		tostring(blankCount),
		Colors.SoftBg,
		Colors.InkMuted
	)
	ExamUIHelpers.buildStatChip(
		statsRow,
		4,
		"Durasi",
		ExamUIHelpers.formatTimeMMSS(result.elapsedSeconds),
		Colors.PrimaryBlueSoft,
		Colors.PrimaryBlue
	)

	if #result.unlockedAchievements > 0 then
		local achBox = Instance.new("Frame")
		achBox.Name = "Achievements"
		achBox.LayoutOrder = 5
		achBox.Size = UDim2.fromScale(1, 0)
		achBox.AutomaticSize = Enum.AutomaticSize.Y
		achBox.BackgroundColor3 = Colors.GoldSoft
		achBox.BorderSizePixel = 0
		achBox.Parent = hero
		ExamUIHelpers.addCorner(achBox, 10)
		ExamUIHelpers.addStroke(achBox, Colors.Gold, 1)
		ExamUIHelpers.addPadding(achBox, 10, 12, 10, 12)

		local achLayout = Instance.new("UIListLayout")
		achLayout.SortOrder = Enum.SortOrder.LayoutOrder
		achLayout.Padding = UDim.new(0, 6)
		achLayout.Parent = achBox

		local achHeader = Instance.new("TextLabel")
		achHeader.LayoutOrder = 1
		achHeader.Size = UDim2.new(1, 0, 0, 18)
		achHeader.BackgroundTransparency = 1
		achHeader.Font = Enum.Font.GothamBold
		achHeader.TextSize = 12
		achHeader.TextColor3 = Colors.AmberText
		achHeader.TextXAlignment = Enum.TextXAlignment.Left
		achHeader.Text = "LENCANA BARU TERBUKA"
		achHeader.Parent = achBox

		local achList = Instance.new("Frame")
		achList.LayoutOrder = 2
		achList.Size = UDim2.fromScale(1, 0)
		achList.AutomaticSize = Enum.AutomaticSize.Y
		achList.BackgroundTransparency = 1
		achList.Parent = achBox

		local achListLayout = Instance.new("UIListLayout")
		achListLayout.FillDirection = Enum.FillDirection.Horizontal
		achListLayout.Wraps = true
		achListLayout.Padding = UDim.new(0, 6)
		achListLayout.Parent = achList

		for idx, achId in ipairs(result.unlockedAchievements) do
			ExamUIHelpers.buildAutoPill(
				achList,
				idx,
				26,
				6,
				10,
				Colors.CardBg,
				Colors.AmberText,
				ExamUIHelpers.getAchievementTitle(achId),
				12,
				Colors.Gold,
				1
			)
		end
	end

	return hero
end

local function buildReviewTextRow(
	parent: Instance,
	layoutOrder: number,
	bgColor: Color3,
	textColor: Color3,
	font: Enum.Font,
	text: string,
	textScale: number,
	scaledLabels: { ScaledLabelEntry }
): Frame
	local row = Instance.new("Frame")
	row.LayoutOrder = layoutOrder
	row.Size = UDim2.fromScale(1, 0)
	row.AutomaticSize = Enum.AutomaticSize.Y
	row.BackgroundColor3 = bgColor
	row.BorderSizePixel = 0
	row.Parent = parent
	ExamUIHelpers.addCorner(row, 8)
	ExamUIHelpers.addPadding(row, 8, 10, 8, 10)

	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 0)
	lbl.AutomaticSize = Enum.AutomaticSize.Y
	lbl.BackgroundTransparency = 1
	lbl.Font = font
	lbl.TextSize = ExamUIHelpers.scaledFontSize(13, textScale)
	lbl.TextColor3 = textColor
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextWrapped = true
	lbl.Text = text
	lbl.Parent = row
	table.insert(scaledLabels, { label = lbl, baseSize = 13 })

	return row
end

function ExamUIHelpers.buildReviewCard(
	parent: Instance,
	idx: number,
	item: Types.ExamReviewItem,
	textScale: number,
	scaledLabels: { ScaledLabelEntry }
): Frame
	local isBlank = (item.selectedIndex == nil)
	local visual = ExamUIHelpers.getReviewVisual(item.isCorrect, isBlank)

	local rCard = Instance.new("Frame")
	rCard.Name = "Review_" .. tostring(idx)
	rCard.LayoutOrder = 2 + idx
	rCard.Size = UDim2.fromScale(1, 0)
	rCard.AutomaticSize = Enum.AutomaticSize.Y
	rCard.BackgroundColor3 = Colors.CardBg
	rCard.BorderSizePixel = 0
	rCard.Parent = parent
	ExamUIHelpers.addCorner(rCard, 12)
	ExamUIHelpers.addStroke(rCard, visual.border, 1.5)
	ExamUIHelpers.addPadding(rCard, 12, 14, 14, 14)

	local rLayout = Instance.new("UIListLayout")
	rLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rLayout.Padding = UDim.new(0, 8)
	rLayout.Parent = rCard

	local rMeta = Instance.new("Frame")
	rMeta.LayoutOrder = 1
	rMeta.Size = UDim2.new(1, 0, 0, 24)
	rMeta.BackgroundTransparency = 1
	rMeta.Parent = rCard

	local numLbl = Instance.new("TextLabel")
	numLbl.Size = UDim2.new(1, -96, 1, 0)
	numLbl.BackgroundTransparency = 1
	numLbl.Font = Enum.Font.GothamBold
	numLbl.TextSize = 13
	numLbl.TextColor3 = Colors.InkMuted
	numLbl.TextXAlignment = Enum.TextXAlignment.Left
	numLbl.Text = string.format("Soal %d", idx)
	numLbl.Parent = rMeta

	local resBadge = Instance.new("Frame")
	resBadge.AnchorPoint = Vector2.new(1, 0.5)
	resBadge.Position = UDim2.fromScale(1, 0.5)
	resBadge.Size = UDim2.fromOffset(82, 24)
	resBadge.BackgroundColor3 = visual.bg
	resBadge.BorderSizePixel = 0
	resBadge.Parent = rMeta
	ExamUIHelpers.addCorner(resBadge, 6)

	local resBadgeLbl = Instance.new("TextLabel")
	resBadgeLbl.Size = UDim2.fromScale(1, 1)
	resBadgeLbl.BackgroundTransparency = 1
	resBadgeLbl.Font = Enum.Font.GothamBold
	resBadgeLbl.TextSize = 12
	resBadgeLbl.TextColor3 = visual.text
	resBadgeLbl.Text = visual.label
	resBadgeLbl.Parent = resBadge

	local qLbl = Instance.new("TextLabel")
	qLbl.LayoutOrder = 2
	qLbl.Size = UDim2.fromScale(1, 0)
	qLbl.AutomaticSize = Enum.AutomaticSize.Y
	qLbl.BackgroundTransparency = 1
	qLbl.Font = Enum.Font.GothamMedium
	qLbl.TextSize = ExamUIHelpers.scaledFontSize(15, textScale)
	qLbl.TextColor3 = Colors.Ink
	qLbl.TextXAlignment = Enum.TextXAlignment.Left
	qLbl.TextWrapped = true
	qLbl.Text = item.question
	qLbl.Parent = rCard
	table.insert(scaledLabels, { label = qLbl, baseSize = 15 })

	local userAnswerText = ExamUIHelpers.formatUserAnswerText(item)
	buildReviewTextRow(
		rCard,
		3,
		visual.bg,
		visual.text,
		Enum.Font.GothamMedium,
		"Jawabanmu: " .. userAnswerText,
		textScale,
		scaledLabels
	)

	if not item.isCorrect then
		local correctAnswerText = ExamUIHelpers.formatCorrectAnswerText(item)
		buildReviewTextRow(
			rCard,
			4,
			Colors.GreenSoft,
			Colors.GreenText,
			Enum.Font.GothamBold,
			"Kunci Jawaban: " .. correctAnswerText,
			textScale,
			scaledLabels
		)
	end

	if string.match(item.explanation, "%S") ~= nil then
		buildReviewTextRow(
			rCard,
			5,
			Colors.ExplanationBg,
			Colors.Ink,
			Enum.Font.Gotham,
			"Pembahasan: " .. item.explanation,
			textScale,
			scaledLabels
		)
	end

	return rCard
end

return ExamUIHelpers
