--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared:WaitForChild("AssetIds"))
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local Types = require(Shared:WaitForChild("Types"))

local AudioController = require(script.Parent:WaitForChild("AudioController"))

export type ExamUICallbacks = {
	onStartExam: (req: Types.ExamRequest) -> (),
	onSubmitExam: (sessionId: string, answers: { [string]: number }) -> (),
	onClose: () -> (),
	onOpenReport: () -> (),
}

type ActiveView = "none" | "picker" | "session" | "result"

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

local ExamUI = {}

local initialized = false
local callbacks: ExamUICallbacks? = nil
local catalogEntries: { Types.ExamCatalogEntry } = {}
local textScale = Config.DEFAULT_PREFERENCES.textScale
local currentView: ActiveView = "none"

-- Picker state
local selectedGrade = 1
local selectedSemester = 1
local selectedSubject = Config.SUBJECTS[1].code
local selectedExamType: Types.ExamType = "sts"
local selectedMode: Types.ExamMode = "quick"

-- Active session state
local currentSession: Types.ExamSessionPayload? = nil
local sessionClockStart = 0
local sessionSubmitted = false
local currentQuestionIndex = 1
local answers: { [string]: number } = {}
local flagged: { [string]: boolean } = {}
local timerGeneration = 0

-- Result state
local lastResult: Types.ExamResultPayload? = nil
local lastRequest: Types.ExamRequest? = nil

-- Notification timers
local toastGeneration = 0
local proctorGeneration = 0

-- UI instance references
local screenGui: ScreenGui? = nil
local backdrop: Frame? = nil
local modalHost: Frame? = nil
local modalScale: UIScale? = nil

local pickerPanel: Frame? = nil
local pickerHeaderTitle: TextLabel? = nil
local pickerScroll: ScrollingFrame? = nil
local pickerSemesterButtons: { [number]: TextButton } = {}
local pickerExamTypeGrid: UIGridLayout? = nil
local pickerExamTypeButtons: { [string]: { button: TextButton, label: TextLabel } } = {}
local pickerSubjectGrid: UIGridLayout? = nil
local pickerSubjectChips: {
	[string]: {
		button: TextButton,
		stroke: UIStroke,
		title: TextLabel,
		badge: TextLabel,
		badgeFrame: Frame,
	},
} =
	{}
local pickerModeGrid: UIGridLayout? = nil
local pickerModeButtons: {
	[string]: {
		button: TextButton,
		stroke: UIStroke,
		title: TextLabel,
		subtitle: TextLabel,
	},
} =
	{}
local pickerHintLabel: TextLabel? = nil
local pickerStartButton: TextButton? = nil
local pickerStartLabel: TextLabel? = nil

local sessionPanel: Frame? = nil
local sessionTitleLabel: TextLabel? = nil
local sessionSubtitleLabel: TextLabel? = nil
local sessionProgressLabel: TextLabel? = nil
local sessionProgressBarFill: Frame? = nil
local sessionTimerFrame: Frame? = nil
local sessionTimerStroke: UIStroke? = nil
local sessionTimerLabel: TextLabel? = nil
local sessionScroll: ScrollingFrame? = nil
local sessionQuestionBadgeLabel: TextLabel? = nil
local sessionTopicBadgeFrame: Frame? = nil
local sessionTopicBadgeLabel: TextLabel? = nil
local sessionPromptLabel: TextLabel? = nil
local sessionImageFrame: Frame? = nil
local sessionImageLabel: ImageLabel? = nil
local sessionImageCaptionLabel: TextLabel? = nil
local sessionOptionsContainer: Frame? = nil
local sessionNavScroll: ScrollingFrame? = nil
local sessionNavButtons: { { button: TextButton, stroke: UIStroke } } = {}
local sessionActionRow: Frame? = nil
local sessionPrevButton: TextButton? = nil
local sessionFlagButton: TextButton? = nil
local sessionFlagLabel: TextLabel? = nil
local sessionNextButton: TextButton? = nil
local sessionConfirmRow: Frame? = nil
local sessionConfirmLabel: TextLabel? = nil

local resultPanel: Frame? = nil
local resultHeaderTitle: TextLabel? = nil
local resultScroll: ScrollingFrame? = nil
local resultFooterRetryButton: TextButton? = nil

local toastFrame: Frame? = nil
local toastStroke: UIStroke? = nil
local toastLabel: TextLabel? = nil

local proctorFrame: Frame? = nil
local proctorLabel: TextLabel? = nil

local cameraViewportConn: RBXScriptConnection? = nil
local currentCameraConn: RBXScriptConnection? = nil
local inputBeganConn: RBXScriptConnection? = nil
local guiDestroyingConn: RBXScriptConnection? = nil

-- Dynamic text labels updated when textScale changes
local sessionOptionTextLabels: { TextLabel } = {}
local resultScaledLabels: { { label: TextLabel, baseSize: number } } = {}

local function playClick(): ()
	AudioController.playSfx("ui_click")
end

local function playFlip(): ()
	AudioController.playSfx("paper_flip")
end

local function playSubmit(): ()
	AudioController.playSfx("exam_submit")
end

local function clampTextScale(scale: number): number
	if scale ~= scale then
		return Config.DEFAULT_PREFERENCES.textScale
	end
	return math.clamp(scale, 0.85, 1.4)
end

local function scaledFontSize(baseSize: number): number
	return math.max(11, math.round(baseSize * textScale))
end

local function getOptionLetter(index: number): string
	return OPTION_LETTERS[index] or tostring(index)
end

local function formatTimeMMSS(totalSeconds: number): string
	local clamped = math.max(0, math.floor(totalSeconds + 0.5))
	local minutes = math.floor(clamped / 60)
	local seconds = clamped % 60
	return string.format("%02d:%02d", minutes, seconds)
end

local function addCorner(parent: Instance, radiusPx: number): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radiusPx)
	corner.Parent = parent
	return corner
end

local function addStroke(parent: Instance, color: Color3, thickness: number?): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness or 1
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

local function addPadding(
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

local function getViewportSize(): Vector2
	local cam = workspace.CurrentCamera
	if cam ~= nil then
		return cam.ViewportSize
	end
	return Vector2.new(1280, 720)
end

local function findCatalogEntry(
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

local function getSubjectLabel(code: string): string
	return SUBJECT_LABELS[code] or code
end

local function getExamTypeLabel(code: string): string
	return EXAM_TYPE_LABELS[code] or code
end

local function getQuickDurationDefault(grade: number): number
	return Config.QUICK_MODE.durationMinutesByGrade[grade] or 10
end

local function getPanelWidthEstimate(): number
	local vp = getViewportSize()
	local scale = if modalScale ~= nil then modalScale.Scale else 1
	local rawW = math.min(vp.X * 0.95, 940)
	if scale > 0 then
		return rawW / scale
	end
	return rawW
end

local function updateResponsiveLayout(): ()
	local vp = getViewportSize()
	if modalScale ~= nil then
		if vp.Y < 420 then
			modalScale.Scale = math.clamp(vp.Y / 430, 0.80, 1.0)
		elseif vp.X < 360 then
			modalScale.Scale = math.clamp(vp.X / 370, 0.85, 1.0)
		else
			modalScale.Scale = 1.0
		end
	end

	local panelW = getPanelWidthEstimate()
	local innerW = math.max(240, panelW - 32)

	-- Picker subject grid: 3 cols on wide, 2 on medium, 1 on narrow phone
	if pickerSubjectGrid ~= nil then
		local cols = if innerW >= 660 then 3 elseif innerW >= 420 then 2 else 1
		local gap = 8
		local cellW = math.floor((innerW - gap * (cols - 1)) / cols)
		pickerSubjectGrid.CellSize = UDim2.fromOffset(math.max(120, cellW), 60)
		pickerSubjectGrid.CellPadding = UDim2.fromOffset(gap, gap)
	end

	-- Picker exam type grid: 2 cols for G1-5; 3 cols on wide or 2 cols on narrow for G6
	if pickerExamTypeGrid ~= nil then
		local isGrade6 = selectedGrade == 6
		local cols = if isGrade6 and innerW >= 620 then 3 else 2
		local gap = 8
		local cellW = math.floor((innerW - gap * (cols - 1)) / cols)
		local cellH = if isGrade6 and cols == 2 then 54 else 48
		pickerExamTypeGrid.CellSize = UDim2.fromOffset(math.max(110, cellW), cellH)
		pickerExamTypeGrid.CellPadding = UDim2.fromOffset(gap, gap)
	end

	-- Picker mode grid: 3 side-by-side on wide, 2 on medium, stacked on narrow
	if pickerModeGrid ~= nil then
		local cols = if innerW >= 620 then 3 elseif innerW >= 420 then 2 else 1
		local gap = 10
		local cellW = math.floor((innerW - gap * (cols - 1)) / cols)
		pickerModeGrid.CellSize = UDim2.fromOffset(math.max(160, cellW), 66)
		pickerModeGrid.CellPadding = UDim2.fromOffset(gap, gap)
	end
end

local function bindCameraViewport(): ()
	if cameraViewportConn ~= nil then
		cameraViewportConn:Disconnect()
		cameraViewportConn = nil
	end
	local cam = workspace.CurrentCamera
	if cam ~= nil then
		cameraViewportConn = cam:GetPropertyChangedSignal("ViewportSize"):Connect(function()
			updateResponsiveLayout()
		end)
	end
	updateResponsiveLayout()
end

local function setPanelVisibility(view: ActiveView): ()
	currentView = view
	local anyOpen = view ~= "none"
	if backdrop ~= nil then
		backdrop.Visible = anyOpen
	end
	if modalHost ~= nil then
		modalHost.Visible = anyOpen
	end
	if pickerPanel ~= nil then
		pickerPanel.Visible = (view == "picker")
	end
	if sessionPanel ~= nil then
		sessionPanel.Visible = (view == "session")
	end
	if resultPanel ~= nil then
		resultPanel.Visible = (view == "result")
	end
end

local function stopTimer(): ()
	timerGeneration += 1
end

local function closeInternal(): ()
	stopTimer()
	if sessionActionRow ~= nil then
		sessionActionRow.Visible = true
	end
	if sessionConfirmRow ~= nil then
		sessionConfirmRow.Visible = false
	end
	setPanelVisibility("none")
end

local function closeByUser(): ()
	playClick()
	closeInternal()
	if callbacks ~= nil then
		callbacks.onClose()
	end
end

local function countAnswered(): number
	local session = currentSession
	if session == nil then
		return 0
	end
	local count = 0
	for _, q in ipairs(session.questions) do
		if answers[q.id] ~= nil then
			count += 1
		end
	end
	return count
end

local function updatePickerState(): ()
	if pickerHeaderTitle ~= nil then
		pickerHeaderTitle.Text =
			string.format("Ujian Kelas %d — %s", selectedGrade, Config.SCHOOL_NAME)
	end

	-- Ensure aspd_tka is never active outside grade 6
	if selectedGrade ~= 6 and selectedExamType == "aspd_tka" then
		selectedExamType = "sts"
	end

	-- Semester buttons
	for sem, btn in pairs(pickerSemesterButtons) do
		local active = (sem == selectedSemester)
		btn.BackgroundColor3 = if active then Colors.PrimaryBlue else Colors.CardBg
		btn.TextColor3 = if active then Colors.White else Colors.Ink
		local stroke = btn:FindFirstChildOfClass("UIStroke")
		if stroke ~= nil then
			stroke.Color = if active then Colors.PrimaryBlue else Colors.CardBorder
			stroke.Thickness = if active then 2 else 1
		end
	end

	-- Exam type buttons (hide aspd_tka unless grade 6)
	for _, def in ipairs(Config.EXAM_TYPES) do
		local item = pickerExamTypeButtons[def.code]
		if item ~= nil then
			local allowed = (def.onlyGrade == nil or def.onlyGrade == selectedGrade)
			item.button.Visible = allowed
			local active = (def.code == selectedExamType)
			item.button.BackgroundColor3 = if active then Colors.PrimaryBlue else Colors.CardBg
			item.label.TextColor3 = if active then Colors.White else Colors.Ink
			local stroke = item.button:FindFirstChildOfClass("UIStroke")
			if stroke ~= nil then
				stroke.Color = if active then Colors.PrimaryBlue else Colors.CardBorder
				stroke.Thickness = if active then 2 else 1
			end
		end
	end

	-- Subject chips with availability badge
	for _, subj in ipairs(Config.SUBJECTS) do
		local chip = pickerSubjectChips[subj.code]
		if chip ~= nil then
			local entry =
				findCatalogEntry(selectedGrade, selectedSemester, subj.code, selectedExamType)
			local isSelected = (subj.code == selectedSubject)
			if isSelected then
				chip.button.BackgroundColor3 = Colors.PrimaryBlueSoft
				chip.stroke.Color = Colors.PrimaryBlue
				chip.stroke.Thickness = 2
				chip.title.TextColor3 = Colors.PrimaryBlue
			else
				chip.button.BackgroundColor3 = Colors.CardBg
				chip.stroke.Color = Colors.CardBorder
				chip.stroke.Thickness = 1
				chip.title.TextColor3 = if entry ~= nil then Colors.Ink else Colors.InkMuted
			end

			if entry ~= nil then
				chip.badgeFrame.BackgroundColor3 = Colors.GreenSoft
				chip.badge.TextColor3 = Colors.GreenText
				chip.badge.Text = string.format("%d soal", entry.questionCount)
			else
				chip.badgeFrame.BackgroundColor3 = Colors.SoftBg
				chip.badge.TextColor3 = Colors.InkSoft
				chip.badge.Text = "Segera hadir"
			end
		end
	end

	-- Matching pack for selected combo
	local matchedEntry =
		findCatalogEntry(selectedGrade, selectedSemester, selectedSubject, selectedExamType)

	-- Mode cards
	local quick5Count = if matchedEntry ~= nil then math.min(5, matchedEntry.questionCount) else 5
	local quick5Card = pickerModeButtons.quick_5
	if quick5Card ~= nil then
		local active = (selectedMode == "quick_5")
		quick5Card.button.BackgroundColor3 = if active then Colors.AmberSoft else Colors.CardBg
		quick5Card.stroke.Color = if active then Colors.Amber else Colors.CardBorder
		quick5Card.stroke.Thickness = if active then 2 else 1
		quick5Card.title.Text = "Kuis Kilat (5 Soal)"
		quick5Card.title.TextColor3 = if active then Colors.AmberText else Colors.Ink
		quick5Card.subtitle.Text = string.format("%d soal • 5 menit", quick5Count)
	end

	local quickCount = if matchedEntry ~= nil
		then matchedEntry.quickQuestionCount
		else Config.QUICK_MODE.questionCount
	local quickMins = if matchedEntry ~= nil
		then matchedEntry.quickDurationMinutes
		else getQuickDurationDefault(selectedGrade)

	local quickCard = pickerModeButtons.quick
	if quickCard ~= nil then
		local active = (selectedMode == "quick")
		quickCard.button.BackgroundColor3 = if active then Colors.GreenSoft else Colors.CardBg
		quickCard.stroke.Color = if active then Colors.Green else Colors.CardBorder
		quickCard.stroke.Thickness = if active then 2 else 1
		quickCard.title.Text = string.format("Mode Cepat — %d Soal", quickCount)
		quickCard.title.TextColor3 = if active then Colors.GreenText else Colors.Ink
		quickCard.subtitle.Text = string.format("Latihan singkat • %d menit", quickMins)
	end

	local realCard = pickerModeButtons.real
	if realCard ~= nil then
		local active = (selectedMode == "real")
		realCard.button.BackgroundColor3 = if active then Colors.GreenSoft else Colors.CardBg
		realCard.stroke.Color = if active then Colors.Green else Colors.CardBorder
		realCard.stroke.Thickness = if active then 2 else 1
		realCard.title.Text = "Mode Asli — Penuh"
		realCard.title.TextColor3 = if active then Colors.GreenText else Colors.Ink
		if matchedEntry ~= nil then
			realCard.subtitle.Text = string.format(
				"%d soal • %d menit",
				matchedEntry.questionCount,
				matchedEntry.durationMinutes
			)
		else
			realCard.subtitle.Text = "Semua soal & durasi penuh paket"
		end
	end

	-- Footer hint & Start button
	if matchedEntry ~= nil then
		local count = if selectedMode == "quick_5"
			then quick5Count
			elseif selectedMode == "quick" then matchedEntry.quickQuestionCount
			else matchedEntry.questionCount
		local mins = if selectedMode == "quick_5"
			then 5
			elseif selectedMode == "quick" then matchedEntry.quickDurationMinutes
			else matchedEntry.durationMinutes
		if pickerHintLabel ~= nil then
			pickerHintLabel.TextColor3 = Colors.GreenText
			pickerHintLabel.Text =
				string.format("Siap: %s (%d soal, %d menit)", matchedEntry.title, count, mins)
		end
		if pickerStartButton ~= nil then
			pickerStartButton.BackgroundColor3 = Colors.Green
			pickerStartButton.Active = true
			pickerStartButton.AutoButtonColor = true
		end
		if pickerStartLabel ~= nil then
			pickerStartLabel.TextColor3 = Colors.White
		end
	else
		if pickerHintLabel ~= nil then
			pickerHintLabel.TextColor3 = Colors.InkMuted
			pickerHintLabel.Text =
				"Paket soal belum tersedia untuk kombinasi ini. Pilih mapel yang bertanda jumlah soal."
		end
		if pickerStartButton ~= nil then
			pickerStartButton.BackgroundColor3 = Colors.DisabledBg
			pickerStartButton.Active = false
			pickerStartButton.AutoButtonColor = false
		end
		if pickerStartLabel ~= nil then
			pickerStartLabel.TextColor3 = Colors.DisabledText
		end
	end

	updateResponsiveLayout()
end

local function updateSessionNavStrip(): ()
	local session = currentSession
	if session == nil then
		return
	end
	for idx, item in ipairs(sessionNavButtons) do
		local q = session.questions[idx]
		if q ~= nil then
			local isCurrent = (idx == currentQuestionIndex)
			local isFlagged = (flagged[q.id] == true)
			local isAnswered = (answers[q.id] ~= nil)

			if isFlagged then
				item.button.BackgroundColor3 = Colors.NavFlaggedBg
				item.button.TextColor3 = Colors.White
			elseif isAnswered then
				item.button.BackgroundColor3 = Colors.NavAnsweredBg
				item.button.TextColor3 = Colors.White
			else
				item.button.BackgroundColor3 = Colors.NavEmptyBg
				item.button.TextColor3 = Colors.NavEmptyText
			end

			if isCurrent then
				item.stroke.Color = Colors.PrimaryBlue
				item.stroke.Thickness = 3
			else
				item.stroke.Color = Colors.CardBorder
				item.stroke.Thickness = 1
			end
		end
	end
end

local function updateSessionProgress(): ()
	local session = currentSession
	if session == nil then
		return
	end
	local total = #session.questions
	local answered = countAnswered()
	if sessionProgressLabel ~= nil then
		sessionProgressLabel.Text = string.format("Terjawab %d/%d", answered, total)
	end
	if sessionProgressBarFill ~= nil then
		local ratio = if total > 0 then math.clamp(answered / total, 0, 1) else 0
		TweenService:Create(
			sessionProgressBarFill,
			TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.fromScale(ratio, 1) }
		):Play()
	end
end

local function setConfirmingSubmit(confirming: boolean): ()
	if sessionActionRow ~= nil then
		sessionActionRow.Visible = not confirming
	end
	if sessionConfirmRow ~= nil then
		sessionConfirmRow.Visible = confirming
	end
	if confirming and sessionConfirmLabel ~= nil then
		local session = currentSession
		if session ~= nil then
			local unanswered = #session.questions - countAnswered()
			if unanswered > 0 then
				sessionConfirmLabel.Text =
					string.format("Yakin kumpulkan? (%d belum dijawab)", unanswered)
			else
				sessionConfirmLabel.Text = "Yakin kumpulkan jawaban sekarang?"
			end
		else
			sessionConfirmLabel.Text = "Yakin kumpulkan?"
		end
	end
end

local function renderSessionTimer(remainingSeconds: number): ()
	if sessionTimerLabel == nil or sessionTimerFrame == nil or sessionTimerStroke == nil then
		return
	end
	sessionTimerLabel.Text = formatTimeMMSS(remainingSeconds)
	if remainingSeconds <= 30 then
		sessionTimerFrame.BackgroundColor3 = Colors.RedSoft
		sessionTimerStroke.Color = Colors.RedBorder
		sessionTimerLabel.TextColor3 = Colors.RedText
	elseif remainingSeconds < 120 then
		sessionTimerFrame.BackgroundColor3 = Colors.AmberSoft
		sessionTimerStroke.Color = Colors.AmberBorder
		sessionTimerLabel.TextColor3 = Colors.AmberText
	else
		sessionTimerFrame.BackgroundColor3 = Colors.PrimaryBlueSoft
		sessionTimerStroke.Color = Colors.PrimaryBlueBorder
		sessionTimerLabel.TextColor3 = Colors.PrimaryBlue
	end
end

local function submitCurrentSession(autoSubmitted: boolean): ()
	local session = currentSession
	if session == nil or sessionSubmitted then
		return
	end
	sessionSubmitted = true
	stopTimer()
	setConfirmingSubmit(false)
	playSubmit()

	if autoSubmitted then
		ExamUI.showToast("Waktu habis! Jawaban dikumpulkan otomatis.", false)
	end

	local answersCopy = table.clone(answers)
	if callbacks ~= nil then
		callbacks.onSubmitExam(session.sessionId, answersCopy)
	end
end

local function renderCurrentQuestion(): ()
	local session = currentSession
	if session == nil then
		return
	end
	local total = #session.questions
	if total == 0 then
		return
	end

	currentQuestionIndex = math.clamp(currentQuestionIndex, 1, total)
	local q = session.questions[currentQuestionIndex]

	if sessionQuestionBadgeLabel ~= nil then
		sessionQuestionBadgeLabel.Text = string.format("Soal %d / %d", currentQuestionIndex, total)
	end

	if sessionTopicBadgeFrame ~= nil and sessionTopicBadgeLabel ~= nil then
		if q.topic ~= nil and string.match(q.topic, "%S") ~= nil then
			sessionTopicBadgeFrame.Visible = true
			sessionTopicBadgeLabel.Text = q.topic
		else
			sessionTopicBadgeFrame.Visible = false
		end
	end

	if sessionPromptLabel ~= nil then
		sessionPromptLabel.Text = q.question
		sessionPromptLabel.TextSize = scaledFontSize(18)
	end

	if sessionImageFrame ~= nil and sessionImageLabel ~= nil then
		local resolvedImageId: string? = nil
		if q.imageRef ~= nil and string.match(q.imageRef, "%S") ~= nil then
			local assetId = AssetIds.Images[q.imageRef]
			if
				assetId ~= nil
				and string.sub(assetId, 1, 13) == "rbxassetid://"
				and #assetId > 13
			then
				resolvedImageId = assetId
			end
		elseif
			q.imageUrl ~= nil
			and string.sub(q.imageUrl, 1, 13) == "rbxassetid://"
			and #q.imageUrl > 13
		then
			resolvedImageId = q.imageUrl
		end

		if resolvedImageId ~= nil then
			sessionImageFrame.Visible = true
			sessionImageLabel.Image = resolvedImageId
			if sessionImageCaptionLabel ~= nil then
				sessionImageCaptionLabel.Visible = false
				sessionImageCaptionLabel.Text = ""
			end
		else
			sessionImageFrame.Visible = false
			sessionImageLabel.Image = ""
			if sessionImageCaptionLabel ~= nil then
				if q.imageAlt ~= nil and string.match(q.imageAlt, "%S") ~= nil then
					sessionImageCaptionLabel.Visible = true
					sessionImageCaptionLabel.Text = string.format("[Ilustrasi: %s]", q.imageAlt)
					sessionImageCaptionLabel.TextSize = scaledFontSize(12)
				else
					sessionImageCaptionLabel.Visible = false
					sessionImageCaptionLabel.Text = ""
				end
			end
		end
	end

	-- Rebuild options cleanly
	table.clear(sessionOptionTextLabels)
	if sessionOptionsContainer ~= nil then
		for _, child in ipairs(sessionOptionsContainer:GetChildren()) do
			if child:IsA("GuiObject") then
				child:Destroy()
			end
		end

		local selectedIdx = answers[q.id]
		for optIdx, optText in ipairs(q.options) do
			local isSelected = (selectedIdx == optIdx)
			local btn = Instance.new("TextButton")
			btn.Name = "Option_" .. getOptionLetter(optIdx)
			btn.LayoutOrder = optIdx
			btn.Size = UDim2.fromScale(1, 0)
			btn.AutomaticSize = Enum.AutomaticSize.Y
			btn.BackgroundColor3 = if isSelected then Colors.PrimaryBlueSoft else Colors.CardBg
			btn.BorderSizePixel = 0
			btn.Text = ""
			btn.AutoButtonColor = true
			btn.Parent = sessionOptionsContainer

			local sizeConstraint = Instance.new("UISizeConstraint")
			sizeConstraint.MinSize = Vector2.new(0, 50)
			sizeConstraint.Parent = btn

			addCorner(btn, 10)
			addStroke(
				btn,
				if isSelected then Colors.PrimaryBlue else Colors.CardBorder,
				if isSelected then 2 else 1
			)
			addPadding(btn, 10, 12, 10, 12)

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
			addCorner(letterChip, 16)

			local letterLabel = Instance.new("TextLabel")
			letterLabel.Size = UDim2.fromScale(1, 1)
			letterLabel.BackgroundTransparency = 1
			letterLabel.Font = Enum.Font.GothamBold
			letterLabel.TextSize = 15
			letterLabel.Text = getOptionLetter(optIdx)
			letterLabel.TextColor3 = if isSelected then Colors.White else Colors.Ink
			letterLabel.Parent = letterChip

			local optLabel = Instance.new("TextLabel")
			optLabel.Name = "OptionText"
			optLabel.Position = UDim2.fromOffset(44, 0)
			optLabel.Size = UDim2.new(1, -44, 0, 0)
			optLabel.AutomaticSize = Enum.AutomaticSize.Y
			optLabel.BackgroundTransparency = 1
			optLabel.Font = if isSelected then Enum.Font.GothamMedium else Enum.Font.Gotham
			optLabel.TextSize = scaledFontSize(15)
			optLabel.TextColor3 = if isSelected then Colors.PrimaryBlue else Colors.Ink
			optLabel.TextXAlignment = Enum.TextXAlignment.Left
			optLabel.TextYAlignment = Enum.TextYAlignment.Center
			optLabel.TextWrapped = true
			optLabel.Text = optText
			optLabel.Parent = row

			local optConstraint = Instance.new("UISizeConstraint")
			optConstraint.MinSize = Vector2.new(0, 32)
			optConstraint.Parent = optLabel

			table.insert(sessionOptionTextLabels, optLabel)

			btn.Activated:Connect(function()
				if sessionSubmitted then
					return
				end
				playClick()
				answers[q.id] = optIdx
				updateSessionProgress()
				updateSessionNavStrip()
				renderCurrentQuestion()
			end)
		end
	end

	-- Scroll card to top when switching questions
	if sessionScroll ~= nil then
		sessionScroll.CanvasPosition = Vector2.new(0, 0)
	end

	-- Flag button state
	local isFlagged = (flagged[q.id] == true)
	if sessionFlagButton ~= nil and sessionFlagLabel ~= nil then
		sessionFlagButton.BackgroundColor3 = if isFlagged then Colors.AmberSoft else Colors.CardBg
		local flagStroke = sessionFlagButton:FindFirstChildOfClass("UIStroke")
		if flagStroke ~= nil then
			flagStroke.Color = if isFlagged then Colors.Amber else Colors.CardBorder
			flagStroke.Thickness = if isFlagged then 2 else 1
		end
		sessionFlagLabel.TextColor3 = if isFlagged then Colors.AmberText else Colors.Ink
		sessionFlagLabel.Text = if isFlagged then "Ditandai Ragu" else "Ragu-ragu"
	end

	-- Prev / Next states
	if sessionPrevButton ~= nil then
		local canPrev = currentQuestionIndex > 1
		sessionPrevButton.Active = canPrev
		sessionPrevButton.AutoButtonColor = canPrev
		sessionPrevButton.BackgroundColor3 = if canPrev then Colors.CardBg else Colors.SoftBg
		sessionPrevButton.TextColor3 = if canPrev then Colors.Ink else Colors.InkSoft
	end
	if sessionNextButton ~= nil then
		local canNext = currentQuestionIndex < total
		sessionNextButton.Active = canNext
		sessionNextButton.AutoButtonColor = canNext
		sessionNextButton.BackgroundColor3 = if canNext then Colors.PrimaryBlue else Colors.SoftBg
		sessionNextButton.TextColor3 = if canNext then Colors.White else Colors.InkSoft
	end

	updateSessionProgress()
	updateSessionNavStrip()

	-- Auto-scroll nav strip so active question button stays visible
	if sessionNavScroll ~= nil then
		local navEntry = sessionNavButtons[currentQuestionIndex]
		if navEntry ~= nil then
			local targetX = math.max(0, (currentQuestionIndex - 1) * 50 - 80)
			sessionNavScroll.CanvasPosition = Vector2.new(targetX, 0)
		end
	end
end

local function buildSessionNavStrip(totalQuestions: number): ()
	table.clear(sessionNavButtons)
	if sessionNavScroll == nil then
		return
	end
	for _, child in ipairs(sessionNavScroll:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	for idx = 1, totalQuestions do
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
		btn.Parent = sessionNavScroll
		addCorner(btn, 8)
		local stroke = addStroke(btn, Colors.CardBorder, 1)

		btn.Activated:Connect(function()
			if sessionSubmitted or idx == currentQuestionIndex then
				return
			end
			playFlip()
			currentQuestionIndex = idx
			setConfirmingSubmit(false)
			renderCurrentQuestion()
		end)

		table.insert(sessionNavButtons, {
			button = btn,
			stroke = stroke,
		})
	end
end

local function buildStatChip(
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
	addCorner(chip, 10)
	addPadding(chip, 6, 8, 6, 8)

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

local function buildPickerPanel(parent: Instance): Frame
	local panel = Instance.new("Frame")
	panel.Name = "PickerPanel"
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundColor3 = Colors.PanelBg
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.Parent = parent
	addCorner(panel, 14)
	addStroke(panel, Colors.CardBorder, 1)

	-- Header (fixed 66px)
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 66)
	header.BackgroundColor3 = Colors.HeaderBg
	header.BorderSizePixel = 0
	header.Parent = panel
	addCorner(header, 14)

	-- Square bottom corners of header
	local headerPatch = Instance.new("Frame")
	headerPatch.Size = UDim2.new(1, 0, 0, 14)
	headerPatch.Position = UDim2.new(0, 0, 1, -14)
	headerPatch.BackgroundColor3 = Colors.HeaderBg
	headerPatch.BorderSizePixel = 0
	headerPatch.Parent = header

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.Position = UDim2.fromOffset(16, 10)
	titleLabel.Size = UDim2.new(1, -184, 0, 26)
	titleLabel.BackgroundTransparency = 1
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.TextSize = 18
	titleLabel.TextColor3 = Colors.HeaderText
	titleLabel.TextXAlignment = Enum.TextXAlignment.Left
	titleLabel.TextTruncate = Enum.TextTruncate.AtEnd
	titleLabel.Text = string.format("Ujian Kelas %d — %s", selectedGrade, Config.SCHOOL_NAME)
	titleLabel.Parent = header
	pickerHeaderTitle = titleLabel

	local subtitleLabel = Instance.new("TextLabel")
	subtitleLabel.Name = "Subtitle"
	subtitleLabel.Position = UDim2.fromOffset(16, 36)
	subtitleLabel.Size = UDim2.new(1, -184, 0, 20)
	subtitleLabel.BackgroundTransparency = 1
	subtitleLabel.Font = Enum.Font.Gotham
	subtitleLabel.TextSize = 12
	subtitleLabel.TextColor3 = Colors.HeaderSubText
	subtitleLabel.TextXAlignment = Enum.TextXAlignment.Left
	subtitleLabel.TextTruncate = Enum.TextTruncate.AtEnd
	subtitleLabel.Text = "Pilih semester, jenis ujian, mata pelajaran, dan mode"
	subtitleLabel.Parent = header

	local headerActions = Instance.new("Frame")
	headerActions.Name = "Actions"
	headerActions.AnchorPoint = Vector2.new(1, 0.5)
	headerActions.Position = UDim2.new(1, -12, 0.5, 0)
	headerActions.Size = UDim2.fromOffset(156, 44)
	headerActions.BackgroundTransparency = 1
	headerActions.Parent = header

	local actionsLayout = Instance.new("UIListLayout")
	actionsLayout.FillDirection = Enum.FillDirection.Horizontal
	actionsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	actionsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	actionsLayout.Padding = UDim.new(0, 8)
	actionsLayout.Parent = headerActions

	local reportBtn = Instance.new("TextButton")
	reportBtn.Name = "ReportButton"
	reportBtn.LayoutOrder = 1
	reportBtn.Size = UDim2.fromOffset(72, 44)
	reportBtn.BackgroundColor3 = Color3.fromRGB(48, 92, 162)
	reportBtn.BorderSizePixel = 0
	reportBtn.Font = Enum.Font.GothamBold
	reportBtn.TextSize = 13
	reportBtn.TextColor3 = Colors.White
	reportBtn.Text = "Rapor"
	reportBtn.Parent = headerActions
	addCorner(reportBtn, 8)
	reportBtn.Activated:Connect(function()
		playClick()
		if callbacks ~= nil then
			callbacks.onOpenReport()
		end
	end)

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.LayoutOrder = 2
	closeBtn.Size = UDim2.fromOffset(72, 44)
	closeBtn.BackgroundColor3 = Color3.fromRGB(238, 242, 246)
	closeBtn.BorderSizePixel = 0
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 13
	closeBtn.TextColor3 = Colors.Ink
	closeBtn.Text = "Tutup"
	closeBtn.Parent = headerActions
	addCorner(closeBtn, 8)
	closeBtn.Activated:Connect(function()
		closeByUser()
	end)

	-- Scrollable body between header (66px) and footer (98px)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Body"
	scroll.Position = UDim2.fromOffset(0, 66)
	scroll.Size = UDim2.new(1, 0, 1, -164)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = Color3.fromRGB(162, 172, 182)
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = panel
	addPadding(scroll, 14, 16, 16, 16)
	pickerScroll = scroll

	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Padding = UDim.new(0, 14)
	bodyLayout.Parent = scroll

	local function makeSectionLabel(order: number, text: string): TextLabel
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
		lbl.Parent = scroll
		return lbl
	end

	-- 1. Semester
	makeSectionLabel(1, "SEMESTER")
	local semRow = Instance.new("Frame")
	semRow.Name = "SemesterRow"
	semRow.LayoutOrder = 2
	semRow.Size = UDim2.new(1, 0, 0, 48)
	semRow.BackgroundTransparency = 1
	semRow.Parent = scroll

	local semLayout = Instance.new("UIGridLayout")
	semLayout.FillDirection = Enum.FillDirection.Horizontal
	semLayout.CellSize = UDim2.new(0.5, -4, 1, 0)
	semLayout.CellPadding = UDim2.fromOffset(8, 0)
	semLayout.SortOrder = Enum.SortOrder.LayoutOrder
	semLayout.Parent = semRow

	for _, sem in ipairs(Config.SEMESTERS) do
		local btn = Instance.new("TextButton")
		btn.Name = "Semester_" .. tostring(sem)
		btn.LayoutOrder = sem
		btn.BackgroundColor3 = Colors.CardBg
		btn.BorderSizePixel = 0
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 14
		btn.TextColor3 = Colors.Ink
		btn.Text = "Semester " .. tostring(sem)
		btn.Parent = semRow
		addCorner(btn, 10)
		addStroke(btn, Colors.CardBorder, 1)
		btn.Activated:Connect(function()
			playClick()
			selectedSemester = sem
			updatePickerState()
		end)
		pickerSemesterButtons[sem] = btn
	end

	-- 2. Jenis Ujian
	makeSectionLabel(3, "JENIS UJIAN")
	local examTypeBox = Instance.new("Frame")
	examTypeBox.Name = "ExamTypeContainer"
	examTypeBox.LayoutOrder = 4
	examTypeBox.Size = UDim2.fromScale(1, 0)
	examTypeBox.AutomaticSize = Enum.AutomaticSize.Y
	examTypeBox.BackgroundTransparency = 1
	examTypeBox.Parent = scroll

	local examTypeGrid = Instance.new("UIGridLayout")
	examTypeGrid.FillDirection = Enum.FillDirection.Horizontal
	examTypeGrid.SortOrder = Enum.SortOrder.LayoutOrder
	examTypeGrid.CellSize = UDim2.fromOffset(220, 48)
	examTypeGrid.CellPadding = UDim2.fromOffset(8, 8)
	examTypeGrid.Parent = examTypeBox
	pickerExamTypeGrid = examTypeGrid

	for idx, def in ipairs(Config.EXAM_TYPES) do
		local btn = Instance.new("TextButton")
		btn.Name = "ExamType_" .. def.code
		btn.LayoutOrder = idx
		btn.BackgroundColor3 = Colors.CardBg
		btn.BorderSizePixel = 0
		btn.Text = ""
		btn.Parent = examTypeBox
		addCorner(btn, 10)
		addStroke(btn, Colors.CardBorder, 1)
		addPadding(btn, 4, 10, 4, 10)

		local lbl = Instance.new("TextLabel")
		lbl.Size = UDim2.fromScale(1, 1)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.GothamBold
		lbl.TextSize = 13
		lbl.TextColor3 = Colors.Ink
		lbl.TextWrapped = true
		lbl.Text = def.label
		lbl.Parent = btn

		btn.Activated:Connect(function()
			playClick()
			selectedExamType = def.code :: Types.ExamType
			updatePickerState()
		end)

		pickerExamTypeButtons[def.code] = {
			button = btn,
			label = lbl,
		}
	end

	-- 3. Mata Pelajaran
	makeSectionLabel(5, "MATA PELAJARAN")
	local subjBox = Instance.new("Frame")
	subjBox.Name = "SubjectContainer"
	subjBox.LayoutOrder = 6
	subjBox.Size = UDim2.fromScale(1, 0)
	subjBox.AutomaticSize = Enum.AutomaticSize.Y
	subjBox.BackgroundTransparency = 1
	subjBox.Parent = scroll

	local subjGrid = Instance.new("UIGridLayout")
	subjGrid.FillDirection = Enum.FillDirection.Horizontal
	subjGrid.SortOrder = Enum.SortOrder.LayoutOrder
	subjGrid.CellSize = UDim2.fromOffset(220, 60)
	subjGrid.CellPadding = UDim2.fromOffset(8, 8)
	subjGrid.Parent = subjBox
	pickerSubjectGrid = subjGrid

	for idx, subj in ipairs(Config.SUBJECTS) do
		local btn = Instance.new("TextButton")
		btn.Name = "Subject_" .. subj.code
		btn.LayoutOrder = idx
		btn.BackgroundColor3 = Colors.CardBg
		btn.BorderSizePixel = 0
		btn.Text = ""
		btn.Parent = subjBox
		addCorner(btn, 10)
		local stroke = addStroke(btn, Colors.CardBorder, 1)
		addPadding(btn, 8, 10, 8, 10)

		local title = Instance.new("TextLabel")
		title.Name = "Title"
		title.Size = UDim2.new(1, 0, 0, 22)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.GothamBold
		title.TextSize = 14
		title.TextColor3 = Colors.Ink
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextTruncate = Enum.TextTruncate.AtEnd
		title.Text = subj.label
		title.Parent = btn

		local badgeFrame = Instance.new("Frame")
		badgeFrame.Name = "Badge"
		badgeFrame.Position = UDim2.fromOffset(0, 24)
		badgeFrame.Size = UDim2.fromOffset(92, 20)
		badgeFrame.AutomaticSize = Enum.AutomaticSize.X
		badgeFrame.BackgroundColor3 = Colors.SoftBg
		badgeFrame.BorderSizePixel = 0
		badgeFrame.Parent = btn
		addCorner(badgeFrame, 6)
		addPadding(badgeFrame, 0, 8, 0, 8)

		local badge = Instance.new("TextLabel")
		badge.Size = UDim2.fromScale(0, 1)
		badge.AutomaticSize = Enum.AutomaticSize.X
		badge.BackgroundTransparency = 1
		badge.Font = Enum.Font.GothamMedium
		badge.TextSize = 11
		badge.TextColor3 = Colors.InkSoft
		badge.Text = "Segera hadir"
		badge.Parent = badgeFrame

		btn.Activated:Connect(function()
			playClick()
			selectedSubject = subj.code
			updatePickerState()
		end)

		pickerSubjectChips[subj.code] = {
			button = btn,
			stroke = stroke,
			title = title,
			badge = badge,
			badgeFrame = badgeFrame,
		}
	end

	-- 4. Mode Durasi
	makeSectionLabel(7, "MODE DURASI")
	local modeBox = Instance.new("Frame")
	modeBox.Name = "ModeContainer"
	modeBox.LayoutOrder = 8
	modeBox.Size = UDim2.fromScale(1, 0)
	modeBox.AutomaticSize = Enum.AutomaticSize.Y
	modeBox.BackgroundTransparency = 1
	modeBox.Parent = scroll

	local modeGrid = Instance.new("UIGridLayout")
	modeGrid.FillDirection = Enum.FillDirection.Horizontal
	modeGrid.SortOrder = Enum.SortOrder.LayoutOrder
	modeGrid.CellSize = UDim2.fromOffset(300, 66)
	modeGrid.CellPadding = UDim2.fromOffset(10, 10)
	modeGrid.Parent = modeBox
	pickerModeGrid = modeGrid

	local modeDefs: { { code: Types.ExamMode, title: string, subtitle: string } } = {
		{ code = "quick_5", title = "Kuis Kilat (5 Soal)", subtitle = "5 soal • 5 menit" },
		{ code = "quick", title = "Mode Cepat — 10 Soal", subtitle = "Latihan singkat" },
		{ code = "real", title = "Mode Asli — Penuh", subtitle = "Durasi penuh paket" },
	}
	for idx, def in ipairs(modeDefs) do
		local btn = Instance.new("TextButton")
		btn.Name = "Mode_" .. def.code
		btn.LayoutOrder = idx
		btn.BackgroundColor3 = Colors.CardBg
		btn.BorderSizePixel = 0
		btn.Text = ""
		btn.Parent = modeBox
		addCorner(btn, 10)
		local stroke = addStroke(btn, Colors.CardBorder, 1)
		addPadding(btn, 10, 14, 10, 14)

		local title = Instance.new("TextLabel")
		title.Size = UDim2.new(1, 0, 0, 24)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.GothamBold
		title.TextSize = 15
		title.TextColor3 = Colors.Ink
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.Text = def.title
		title.Parent = btn

		local subtitle = Instance.new("TextLabel")
		subtitle.Position = UDim2.fromOffset(0, 25)
		subtitle.Size = UDim2.new(1, 0, 0, 20)
		subtitle.BackgroundTransparency = 1
		subtitle.Font = Enum.Font.Gotham
		subtitle.TextSize = 12
		subtitle.TextColor3 = Colors.InkMuted
		subtitle.TextXAlignment = Enum.TextXAlignment.Left
		subtitle.Text = def.subtitle
		subtitle.Parent = btn

		btn.Activated:Connect(function()
			playClick()
			selectedMode = def.code
			updatePickerState()
		end)

		pickerModeButtons[def.code] = {
			button = btn,
			stroke = stroke,
			title = title,
			subtitle = subtitle,
		}
	end

	-- Footer (fixed 98px)
	local footer = Instance.new("Frame")
	footer.Name = "Footer"
	footer.AnchorPoint = Vector2.new(0, 1)
	footer.Position = UDim2.fromScale(0, 1)
	footer.Size = UDim2.new(1, 0, 0, 98)
	footer.BackgroundColor3 = Colors.FooterBg
	footer.BorderSizePixel = 0
	footer.Parent = panel
	addCorner(footer, 14)

	local footerPatch = Instance.new("Frame")
	footerPatch.Size = UDim2.new(1, 0, 0, 14)
	footerPatch.BackgroundColor3 = Colors.FooterBg
	footerPatch.BorderSizePixel = 0
	footerPatch.Parent = footer

	local footerLine = Instance.new("Frame")
	footerLine.Size = UDim2.new(1, 0, 0, 1)
	footerLine.BackgroundColor3 = Colors.CardBorder
	footerLine.BorderSizePixel = 0
	footerLine.Parent = footer

	local hintLabel = Instance.new("TextLabel")
	hintLabel.Name = "Hint"
	hintLabel.Position = UDim2.fromOffset(16, 8)
	hintLabel.Size = UDim2.new(1, -32, 0, 30)
	hintLabel.BackgroundTransparency = 1
	hintLabel.Font = Enum.Font.GothamMedium
	hintLabel.TextSize = 12
	hintLabel.TextColor3 = Colors.InkMuted
	hintLabel.TextXAlignment = Enum.TextXAlignment.Left
	hintLabel.TextWrapped = true
	hintLabel.Text = ""
	hintLabel.Parent = footer
	pickerHintLabel = hintLabel

	local startBtn = Instance.new("TextButton")
	startBtn.Name = "StartExamButton"
	startBtn.Position = UDim2.fromOffset(16, 42)
	startBtn.Size = UDim2.new(1, -32, 0, 48)
	startBtn.BackgroundColor3 = Colors.DisabledBg
	startBtn.BorderSizePixel = 0
	startBtn.Text = ""
	startBtn.Active = false
	startBtn.AutoButtonColor = false
	startBtn.Parent = footer
	addCorner(startBtn, 10)
	pickerStartButton = startBtn

	local startLabel = Instance.new("TextLabel")
	startLabel.Size = UDim2.fromScale(1, 1)
	startLabel.BackgroundTransparency = 1
	startLabel.Font = Enum.Font.GothamBold
	startLabel.TextSize = 16
	startLabel.TextColor3 = Colors.DisabledText
	startLabel.Text = "Mulai Ujian"
	startLabel.Parent = startBtn
	pickerStartLabel = startLabel

	startBtn.Activated:Connect(function()
		local entry =
			findCatalogEntry(selectedGrade, selectedSemester, selectedSubject, selectedExamType)
		if entry == nil then
			playClick()
			ExamUI.showToast("Paket soal belum tersedia untuk pilihan ini.", true)
			return
		end
		playClick()
		local req: Types.ExamRequest = {
			grade = selectedGrade,
			semester = selectedSemester,
			subject = selectedSubject,
			examType = selectedExamType,
			mode = selectedMode,
		}
		lastRequest = req
		if callbacks ~= nil then
			callbacks.onStartExam(req)
		end
	end)

	return panel
end

local function buildSessionPanel(parent: Instance): Frame
	local panel = Instance.new("Frame")
	panel.Name = "SessionPanel"
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundColor3 = Colors.PanelBg
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.Parent = parent
	addCorner(panel, 14)
	addStroke(panel, Colors.CardBorder, 1)

	-- Top bar (70px)
	local header = Instance.new("Frame")
	header.Name = "TopBar"
	header.Size = UDim2.new(1, 0, 0, 70)
	header.BackgroundColor3 = Colors.CardBg
	header.BorderSizePixel = 0
	header.Parent = panel
	addCorner(header, 14)

	local headerPatch = Instance.new("Frame")
	headerPatch.Size = UDim2.new(1, 0, 0, 14)
	headerPatch.Position = UDim2.new(0, 0, 1, -14)
	headerPatch.BackgroundColor3 = Colors.CardBg
	headerPatch.BorderSizePixel = 0
	headerPatch.Parent = header

	local headerLine = Instance.new("Frame")
	headerLine.Position = UDim2.new(0, 0, 1, -1)
	headerLine.Size = UDim2.new(1, 0, 0, 1)
	headerLine.BackgroundColor3 = Colors.CardBorder
	headerLine.BorderSizePixel = 0
	headerLine.Parent = header

	local progressTrack = Instance.new("Frame")
	progressTrack.Name = "ProgressBarTrack"
	progressTrack.AnchorPoint = Vector2.new(0, 1)
	progressTrack.Position = UDim2.new(0, 0, 1, -1)
	progressTrack.Size = UDim2.new(1, 0, 0, 4)
	progressTrack.BackgroundColor3 = Colors.SoftBg
	progressTrack.BorderSizePixel = 0
	progressTrack.ZIndex = 2
	progressTrack.Parent = header

	local progressFill = Instance.new("Frame")
	progressFill.Name = "ProgressBarFill"
	progressFill.Size = UDim2.fromScale(0, 1)
	progressFill.BackgroundColor3 = Colors.Green
	progressFill.BorderSizePixel = 0
	progressFill.ZIndex = 3
	progressFill.Parent = progressTrack
	sessionProgressBarFill = progressFill

	local title = Instance.new("TextLabel")
	title.Name = "SubjectTitle"
	title.Position = UDim2.fromOffset(16, 12)
	title.Size = UDim2.new(1, -210, 0, 26)
	title.BackgroundTransparency = 1
	title.Font = Enum.Font.GothamBold
	title.TextSize = 17
	title.TextColor3 = Colors.PrimaryBlue
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextTruncate = Enum.TextTruncate.AtEnd
	title.Text = "Ujian"
	title.Parent = header
	sessionTitleLabel = title

	local subtitle = Instance.new("TextLabel")
	subtitle.Name = "ExamSubtitle"
	subtitle.Position = UDim2.fromOffset(16, 38)
	subtitle.Size = UDim2.new(1, -210, 0, 20)
	subtitle.BackgroundTransparency = 1
	subtitle.Font = Enum.Font.Gotham
	subtitle.TextSize = 12
	subtitle.TextColor3 = Colors.InkMuted
	subtitle.TextXAlignment = Enum.TextXAlignment.Left
	subtitle.TextTruncate = Enum.TextTruncate.AtEnd
	subtitle.Text = ""
	subtitle.Parent = header
	sessionSubtitleLabel = subtitle

	local statusGroup = Instance.new("Frame")
	statusGroup.Name = "StatusGroup"
	statusGroup.AnchorPoint = Vector2.new(1, 0.5)
	statusGroup.Position = UDim2.new(1, -14, 0.5, 0)
	statusGroup.Size = UDim2.fromOffset(186, 44)
	statusGroup.BackgroundTransparency = 1
	statusGroup.Parent = header

	local progressPill = Instance.new("Frame")
	progressPill.Name = "ProgressPill"
	progressPill.AnchorPoint = Vector2.new(0, 0.5)
	progressPill.Position = UDim2.fromScale(0, 0.5)
	progressPill.Size = UDim2.fromOffset(102, 36)
	progressPill.BackgroundColor3 = Colors.SoftBg
	progressPill.BorderSizePixel = 0
	progressPill.Parent = statusGroup
	addCorner(progressPill, 8)

	local progressLbl = Instance.new("TextLabel")
	progressLbl.Size = UDim2.fromScale(1, 1)
	progressLbl.BackgroundTransparency = 1
	progressLbl.Font = Enum.Font.GothamBold
	progressLbl.TextSize = 12
	progressLbl.TextColor3 = Colors.Ink
	progressLbl.Text = "Terjawab 0/0"
	progressLbl.Parent = progressPill
	sessionProgressLabel = progressLbl

	local timerPill = Instance.new("Frame")
	timerPill.Name = "TimerPill"
	timerPill.AnchorPoint = Vector2.new(1, 0.5)
	timerPill.Position = UDim2.fromScale(1, 0.5)
	timerPill.Size = UDim2.fromOffset(76, 36)
	timerPill.BackgroundColor3 = Colors.PrimaryBlueSoft
	timerPill.BorderSizePixel = 0
	timerPill.Parent = statusGroup
	addCorner(timerPill, 8)
	sessionTimerFrame = timerPill
	sessionTimerStroke = addStroke(timerPill, Colors.PrimaryBlueBorder, 1.5)

	local timerLbl = Instance.new("TextLabel")
	timerLbl.Size = UDim2.fromScale(1, 1)
	timerLbl.BackgroundTransparency = 1
	timerLbl.Font = Enum.Font.GothamBold
	timerLbl.TextSize = 15
	timerLbl.TextColor3 = Colors.PrimaryBlue
	timerLbl.Text = "00:00"
	timerLbl.Parent = timerPill
	sessionTimerLabel = timerLbl

	-- Middle scrollable question card (between 70px header and 118px footer)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "QuestionScroll"
	scroll.Position = UDim2.fromOffset(0, 70)
	scroll.Size = UDim2.new(1, 0, 1, -188)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = Color3.fromRGB(162, 172, 182)
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = panel
	addPadding(scroll, 14, 16, 16, 16)
	sessionScroll = scroll

	local card = Instance.new("Frame")
	card.Name = "QuestionCard"
	card.Size = UDim2.fromScale(1, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BackgroundColor3 = Colors.CardBg
	card.BorderSizePixel = 0
	card.Parent = scroll
	addCorner(card, 12)
	addStroke(card, Colors.CardBorder, 1)
	addPadding(card, 14, 14, 16, 14)

	local cardLayout = Instance.new("UIListLayout")
	cardLayout.SortOrder = Enum.SortOrder.LayoutOrder
	cardLayout.Padding = UDim.new(0, 12)
	cardLayout.Parent = card

	local metaRow = Instance.new("Frame")
	metaRow.Name = "MetaRow"
	metaRow.LayoutOrder = 1
	metaRow.Size = UDim2.new(1, 0, 0, 28)
	metaRow.BackgroundTransparency = 1
	metaRow.Parent = card

	local metaLayout = Instance.new("UIListLayout")
	metaLayout.FillDirection = Enum.FillDirection.Horizontal
	metaLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	metaLayout.Padding = UDim.new(0, 8)
	metaLayout.Parent = metaRow

	local qBadge = Instance.new("Frame")
	qBadge.Name = "QuestionBadge"
	qBadge.LayoutOrder = 1
	qBadge.Size = UDim2.fromOffset(0, 26)
	qBadge.AutomaticSize = Enum.AutomaticSize.X
	qBadge.BackgroundColor3 = Colors.PrimaryBlue
	qBadge.BorderSizePixel = 0
	qBadge.Parent = metaRow
	addCorner(qBadge, 6)
	addPadding(qBadge, 0, 10, 0, 10)

	local qBadgeLbl = Instance.new("TextLabel")
	qBadgeLbl.Size = UDim2.fromScale(0, 1)
	qBadgeLbl.AutomaticSize = Enum.AutomaticSize.X
	qBadgeLbl.BackgroundTransparency = 1
	qBadgeLbl.Font = Enum.Font.GothamBold
	qBadgeLbl.TextSize = 12
	qBadgeLbl.TextColor3 = Colors.White
	qBadgeLbl.Text = "Soal 1 / 1"
	qBadgeLbl.Parent = qBadge
	sessionQuestionBadgeLabel = qBadgeLbl

	local topicBadge = Instance.new("Frame")
	topicBadge.Name = "TopicBadge"
	topicBadge.LayoutOrder = 2
	topicBadge.Size = UDim2.fromOffset(0, 26)
	topicBadge.AutomaticSize = Enum.AutomaticSize.X
	topicBadge.BackgroundColor3 = Colors.GreenSoft
	topicBadge.BorderSizePixel = 0
	topicBadge.Visible = false
	topicBadge.Parent = metaRow
	addCorner(topicBadge, 6)
	addPadding(topicBadge, 0, 10, 0, 10)
	sessionTopicBadgeFrame = topicBadge

	local topicLbl = Instance.new("TextLabel")
	topicLbl.Size = UDim2.fromScale(0, 1)
	topicLbl.AutomaticSize = Enum.AutomaticSize.X
	topicLbl.BackgroundTransparency = 1
	topicLbl.Font = Enum.Font.GothamMedium
	topicLbl.TextSize = 12
	topicLbl.TextColor3 = Colors.GreenText
	topicLbl.Text = ""
	topicLbl.Parent = topicBadge
	sessionTopicBadgeLabel = topicLbl

	local promptLbl = Instance.new("TextLabel")
	promptLbl.Name = "Prompt"
	promptLbl.LayoutOrder = 2
	promptLbl.Size = UDim2.fromScale(1, 0)
	promptLbl.AutomaticSize = Enum.AutomaticSize.Y
	promptLbl.BackgroundTransparency = 1
	promptLbl.Font = Enum.Font.GothamMedium
	promptLbl.TextSize = scaledFontSize(18)
	promptLbl.TextColor3 = Colors.Ink
	promptLbl.TextXAlignment = Enum.TextXAlignment.Left
	promptLbl.TextYAlignment = Enum.TextYAlignment.Top
	promptLbl.TextWrapped = true
	promptLbl.LineHeight = 1.25
	promptLbl.Text = ""
	promptLbl.Parent = card
	sessionPromptLabel = promptLbl

	local imageFrame = Instance.new("Frame")
	imageFrame.Name = "ImageContainer"
	imageFrame.LayoutOrder = 3
	imageFrame.Size = UDim2.new(1, 0, 0, 220)
	imageFrame.BackgroundColor3 = Color3.fromRGB(248, 250, 252)
	imageFrame.BorderSizePixel = 0
	imageFrame.Visible = false
	imageFrame.Parent = card
	addCorner(imageFrame, 10)
	addStroke(imageFrame, Colors.CardBorder, 1)
	addPadding(imageFrame, 8, 8, 8, 8)
	sessionImageFrame = imageFrame

	local img = Instance.new("ImageLabel")
	img.Name = "QuestionImage"
	img.Size = UDim2.fromScale(1, 1)
	img.BackgroundTransparency = 1
	img.ScaleType = Enum.ScaleType.Fit
	img.Image = ""
	img.Parent = imageFrame
	sessionImageLabel = img

	local imgCaption = Instance.new("TextLabel")
	imgCaption.Name = "ImageCaption"
	imgCaption.LayoutOrder = 4
	imgCaption.Size = UDim2.fromScale(1, 0)
	imgCaption.AutomaticSize = Enum.AutomaticSize.Y
	imgCaption.BackgroundTransparency = 1
	imgCaption.Font = Enum.Font.Gotham
	imgCaption.TextSize = scaledFontSize(12)
	imgCaption.TextColor3 = Colors.InkMuted
	imgCaption.TextXAlignment = Enum.TextXAlignment.Left
	imgCaption.TextWrapped = true
	imgCaption.Visible = false
	imgCaption.Text = ""
	imgCaption.Parent = card
	sessionImageCaptionLabel = imgCaption

	local optionsContainer = Instance.new("Frame")
	optionsContainer.Name = "OptionsContainer"
	optionsContainer.LayoutOrder = 5
	optionsContainer.Size = UDim2.fromScale(1, 0)
	optionsContainer.AutomaticSize = Enum.AutomaticSize.Y
	optionsContainer.BackgroundTransparency = 1
	optionsContainer.Parent = card
	sessionOptionsContainer = optionsContainer

	local optionsLayout = Instance.new("UIListLayout")
	optionsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	optionsLayout.Padding = UDim.new(0, 10)
	optionsLayout.Parent = optionsContainer

	-- Footer (118px: 54px nav strip + 64px controls row)
	local footer = Instance.new("Frame")
	footer.Name = "SessionFooter"
	footer.AnchorPoint = Vector2.new(0, 1)
	footer.Position = UDim2.fromScale(0, 1)
	footer.Size = UDim2.new(1, 0, 0, 118)
	footer.BackgroundColor3 = Colors.FooterBg
	footer.BorderSizePixel = 0
	footer.Parent = panel
	addCorner(footer, 14)

	local footerPatch = Instance.new("Frame")
	footerPatch.Size = UDim2.new(1, 0, 0, 14)
	footerPatch.BackgroundColor3 = Colors.FooterBg
	footerPatch.BorderSizePixel = 0
	footerPatch.Parent = footer

	local footerLine = Instance.new("Frame")
	footerLine.Size = UDim2.new(1, 0, 0, 1)
	footerLine.BackgroundColor3 = Colors.CardBorder
	footerLine.BorderSizePixel = 0
	footerLine.Parent = footer

	-- Scrollable number nav strip
	local navScroll = Instance.new("ScrollingFrame")
	navScroll.Name = "NavStrip"
	navScroll.Position = UDim2.fromOffset(12, 6)
	navScroll.Size = UDim2.new(1, -24, 0, 50)
	navScroll.BackgroundTransparency = 1
	navScroll.BorderSizePixel = 0
	navScroll.ScrollingDirection = Enum.ScrollingDirection.X
	navScroll.ScrollBarThickness = 4
	navScroll.ScrollBarImageColor3 = Color3.fromRGB(162, 172, 182)
	navScroll.CanvasSize = UDim2.fromOffset(0, 0)
	navScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	navScroll.Parent = footer
	sessionNavScroll = navScroll

	local navLayout = Instance.new("UIListLayout")
	navLayout.FillDirection = Enum.FillDirection.Horizontal
	navLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	navLayout.SortOrder = Enum.SortOrder.LayoutOrder
	navLayout.Padding = UDim.new(0, 6)
	navLayout.Parent = navScroll

	-- Normal action buttons row
	local actionRow = Instance.new("Frame")
	actionRow.Name = "ActionRow"
	actionRow.Position = UDim2.fromOffset(12, 60)
	actionRow.Size = UDim2.new(1, -24, 0, 48)
	actionRow.BackgroundTransparency = 1
	actionRow.Parent = footer
	sessionActionRow = actionRow

	local actionGrid = Instance.new("UIGridLayout")
	actionGrid.FillDirection = Enum.FillDirection.Horizontal
	actionGrid.SortOrder = Enum.SortOrder.LayoutOrder
	actionGrid.CellSize = UDim2.new(0.25, -5, 1, 0)
	actionGrid.CellPadding = UDim2.fromOffset(6, 0)
	actionGrid.Parent = actionRow

	local prevBtn = Instance.new("TextButton")
	prevBtn.Name = "PrevButton"
	prevBtn.LayoutOrder = 1
	prevBtn.BackgroundColor3 = Colors.CardBg
	prevBtn.BorderSizePixel = 0
	prevBtn.Font = Enum.Font.GothamBold
	prevBtn.TextSize = 13
	prevBtn.TextColor3 = Colors.Ink
	prevBtn.TextWrapped = true
	prevBtn.Text = "Sebelumnya"
	prevBtn.Parent = actionRow
	addCorner(prevBtn, 8)
	addStroke(prevBtn, Colors.CardBorder, 1)
	prevBtn.Activated:Connect(function()
		if sessionSubmitted or currentQuestionIndex <= 1 then
			return
		end
		playFlip()
		currentQuestionIndex -= 1
		renderCurrentQuestion()
	end)
	sessionPrevButton = prevBtn

	local flagBtn = Instance.new("TextButton")
	flagBtn.Name = "FlagButton"
	flagBtn.LayoutOrder = 2
	flagBtn.BackgroundColor3 = Colors.CardBg
	flagBtn.BorderSizePixel = 0
	flagBtn.Text = ""
	flagBtn.Parent = actionRow
	addCorner(flagBtn, 8)
	addStroke(flagBtn, Colors.CardBorder, 1)
	sessionFlagButton = flagBtn

	local flagLbl = Instance.new("TextLabel")
	flagLbl.Size = UDim2.fromScale(1, 1)
	flagLbl.BackgroundTransparency = 1
	flagLbl.Font = Enum.Font.GothamBold
	flagLbl.TextSize = 13
	flagLbl.TextColor3 = Colors.Ink
	flagLbl.TextWrapped = true
	flagLbl.Text = "Ragu-ragu"
	flagLbl.Parent = flagBtn
	sessionFlagLabel = flagLbl

	flagBtn.Activated:Connect(function()
		local session = currentSession
		if session == nil or sessionSubmitted then
			return
		end
		local q = session.questions[currentQuestionIndex]
		if q == nil then
			return
		end
		playClick()
		if flagged[q.id] then
			flagged[q.id] = nil
		else
			flagged[q.id] = true
		end
		renderCurrentQuestion()
	end)

	local nextBtn = Instance.new("TextButton")
	nextBtn.Name = "NextButton"
	nextBtn.LayoutOrder = 3
	nextBtn.BackgroundColor3 = Colors.PrimaryBlue
	nextBtn.BorderSizePixel = 0
	nextBtn.Font = Enum.Font.GothamBold
	nextBtn.TextSize = 13
	nextBtn.TextColor3 = Colors.White
	nextBtn.TextWrapped = true
	nextBtn.Text = "Berikutnya"
	nextBtn.Parent = actionRow
	addCorner(nextBtn, 8)
	nextBtn.Activated:Connect(function()
		local session = currentSession
		if session == nil or sessionSubmitted then
			return
		end
		if currentQuestionIndex < #session.questions then
			playFlip()
			currentQuestionIndex += 1
			renderCurrentQuestion()
		end
	end)
	sessionNextButton = nextBtn

	local submitBtn = Instance.new("TextButton")
	submitBtn.Name = "SubmitButton"
	submitBtn.LayoutOrder = 4
	submitBtn.BackgroundColor3 = Colors.Green
	submitBtn.BorderSizePixel = 0
	submitBtn.Font = Enum.Font.GothamBold
	submitBtn.TextSize = 13
	submitBtn.TextColor3 = Colors.White
	submitBtn.TextWrapped = true
	submitBtn.Text = "Kumpulkan"
	submitBtn.Parent = actionRow
	addCorner(submitBtn, 8)
	submitBtn.Activated:Connect(function()
		if sessionSubmitted then
			return
		end
		playClick()
		setConfirmingSubmit(true)
	end)

	-- Inline confirmation row (replaces actionRow without covering questions)
	local confirmRow = Instance.new("Frame")
	confirmRow.Name = "ConfirmRow"
	confirmRow.Position = UDim2.fromOffset(12, 60)
	confirmRow.Size = UDim2.new(1, -24, 0, 48)
	confirmRow.BackgroundColor3 = Colors.AmberSoft
	confirmRow.BorderSizePixel = 0
	confirmRow.Visible = false
	confirmRow.Parent = footer
	addCorner(confirmRow, 8)
	addStroke(confirmRow, Colors.AmberBorder, 1.5)
	addPadding(confirmRow, 4, 8, 4, 10)
	sessionConfirmRow = confirmRow

	local confirmLbl = Instance.new("TextLabel")
	confirmLbl.Name = "ConfirmText"
	confirmLbl.Size = UDim2.new(1, -206, 1, 0)
	confirmLbl.BackgroundTransparency = 1
	confirmLbl.Font = Enum.Font.GothamBold
	confirmLbl.TextSize = 13
	confirmLbl.TextColor3 = Colors.AmberText
	confirmLbl.TextXAlignment = Enum.TextXAlignment.Left
	confirmLbl.TextWrapped = true
	confirmLbl.Text = "Yakin kumpulkan?"
	confirmLbl.Parent = confirmRow
	sessionConfirmLabel = confirmLbl

	local confirmYesBtn = Instance.new("TextButton")
	confirmYesBtn.Name = "ConfirmYes"
	confirmYesBtn.AnchorPoint = Vector2.new(1, 0.5)
	confirmYesBtn.Position = UDim2.new(1, -78, 0.5, 0)
	confirmYesBtn.Size = UDim2.fromOffset(120, 40)
	confirmYesBtn.BackgroundColor3 = Colors.Green
	confirmYesBtn.BorderSizePixel = 0
	confirmYesBtn.Font = Enum.Font.GothamBold
	confirmYesBtn.TextSize = 13
	confirmYesBtn.TextColor3 = Colors.White
	confirmYesBtn.Text = "Ya, Kumpulkan"
	confirmYesBtn.Parent = confirmRow
	addCorner(confirmYesBtn, 8)
	confirmYesBtn.Activated:Connect(function()
		submitCurrentSession(false)
	end)

	local confirmCancelBtn = Instance.new("TextButton")
	confirmCancelBtn.Name = "ConfirmCancel"
	confirmCancelBtn.AnchorPoint = Vector2.new(1, 0.5)
	confirmCancelBtn.Position = UDim2.fromScale(1, 0.5)
	confirmCancelBtn.Size = UDim2.fromOffset(72, 40)
	confirmCancelBtn.BackgroundColor3 = Colors.CardBg
	confirmCancelBtn.BorderSizePixel = 0
	confirmCancelBtn.Font = Enum.Font.GothamBold
	confirmCancelBtn.TextSize = 13
	confirmCancelBtn.TextColor3 = Colors.Ink
	confirmCancelBtn.Text = "Batal"
	confirmCancelBtn.Parent = confirmRow
	addCorner(confirmCancelBtn, 8)
	addStroke(confirmCancelBtn, Colors.CardBorder, 1)
	confirmCancelBtn.Activated:Connect(function()
		playClick()
		setConfirmingSubmit(false)
	end)

	return panel
end

local function populateResultContent(result: Types.ExamResultPayload): ()
	table.clear(resultScaledLabels)
	if resultScroll == nil then
		return
	end
	for _, child in ipairs(resultScroll:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	if resultHeaderTitle ~= nil then
		resultHeaderTitle.Text = string.format("Hasil Ujian — %s", result.title)
	end

	local wrongCount = 0
	local blankCount = 0
	for _, item in ipairs(result.review) do
		if item.selectedIndex == nil then
			blankCount += 1
		elseif not item.isCorrect then
			wrongCount += 1
		end
	end

	-- Summary hero card
	local hero = Instance.new("Frame")
	hero.Name = "SummaryCard"
	hero.LayoutOrder = 1
	hero.Size = UDim2.fromScale(1, 0)
	hero.AutomaticSize = Enum.AutomaticSize.Y
	hero.BackgroundColor3 = Colors.CardBg
	hero.BorderSizePixel = 0
	hero.Parent = resultScroll
	addCorner(hero, 12)
	addStroke(hero, if result.passed then Colors.GreenBorder else Colors.AmberBorder, 1.5)
	addPadding(hero, 16, 16, 16, 16)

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
	addCorner(scoreCircle, 54)
	addStroke(scoreCircle, if result.passed then Colors.Green else Colors.Amber, 4)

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

	-- Status + optional new record badges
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

	local statusPill = Instance.new("Frame")
	statusPill.LayoutOrder = 1
	statusPill.Size = UDim2.fromOffset(0, 30)
	statusPill.AutomaticSize = Enum.AutomaticSize.X
	statusPill.BackgroundColor3 = if result.passed then Colors.Green else Colors.Amber
	statusPill.BorderSizePixel = 0
	statusPill.Parent = badgeRow
	addCorner(statusPill, 8)
	addPadding(statusPill, 0, 14, 0, 14)

	local statusLbl = Instance.new("TextLabel")
	statusLbl.Size = UDim2.fromScale(0, 1)
	statusLbl.AutomaticSize = Enum.AutomaticSize.X
	statusLbl.BackgroundTransparency = 1
	statusLbl.Font = Enum.Font.GothamBold
	statusLbl.TextSize = 13
	statusLbl.TextColor3 = Colors.White
	statusLbl.Text = if result.passed then "LULUS KKM ≥ 75" else "Perlu Latihan Lagi"
	statusLbl.Parent = statusPill

	if result.isNewBest then
		local recordPill = Instance.new("Frame")
		recordPill.LayoutOrder = 2
		recordPill.Size = UDim2.fromOffset(0, 30)
		recordPill.AutomaticSize = Enum.AutomaticSize.X
		recordPill.BackgroundColor3 = Colors.GoldSoft
		recordPill.BorderSizePixel = 0
		recordPill.Parent = badgeRow
		addCorner(recordPill, 8)
		addStroke(recordPill, Colors.Gold, 1.5)
		addPadding(recordPill, 0, 14, 0, 14)

		local recordLbl = Instance.new("TextLabel")
		recordLbl.Size = UDim2.fromScale(0, 1)
		recordLbl.AutomaticSize = Enum.AutomaticSize.X
		recordLbl.BackgroundTransparency = 1
		recordLbl.Font = Enum.Font.GothamBold
		recordLbl.TextSize = 13
		recordLbl.TextColor3 = Colors.AmberText
		recordLbl.Text = "REKOR BARU!"
		recordLbl.Parent = recordPill
	end

	-- Meta line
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
		getSubjectLabel(result.subject),
		getExamTypeLabel(result.examType)
	)
	metaLbl.Parent = hero

	-- Stats row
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

	buildStatChip(
		statsRow,
		1,
		"Benar",
		tostring(result.correctCount),
		Colors.GreenSoft,
		Colors.GreenText
	)
	buildStatChip(statsRow, 2, "Salah", tostring(wrongCount), Colors.RedSoft, Colors.RedText)
	buildStatChip(statsRow, 3, "Kosong", tostring(blankCount), Colors.SoftBg, Colors.InkMuted)
	buildStatChip(
		statsRow,
		4,
		"Durasi",
		formatTimeMMSS(result.elapsedSeconds),
		Colors.PrimaryBlueSoft,
		Colors.PrimaryBlue
	)

	-- Unlocked achievements
	if #result.unlockedAchievements > 0 then
		local achBox = Instance.new("Frame")
		achBox.Name = "Achievements"
		achBox.LayoutOrder = 5
		achBox.Size = UDim2.fromScale(1, 0)
		achBox.AutomaticSize = Enum.AutomaticSize.Y
		achBox.BackgroundColor3 = Colors.GoldSoft
		achBox.BorderSizePixel = 0
		achBox.Parent = hero
		addCorner(achBox, 10)
		addStroke(achBox, Colors.Gold, 1)
		addPadding(achBox, 10, 12, 10, 12)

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
			local pill = Instance.new("Frame")
			pill.LayoutOrder = idx
			pill.Size = UDim2.fromOffset(0, 26)
			pill.AutomaticSize = Enum.AutomaticSize.X
			pill.BackgroundColor3 = Colors.CardBg
			pill.BorderSizePixel = 0
			pill.Parent = achList
			addCorner(pill, 6)
			addStroke(pill, Colors.Gold, 1)
			addPadding(pill, 0, 10, 0, 10)

			local lbl = Instance.new("TextLabel")
			lbl.Size = UDim2.fromScale(0, 1)
			lbl.AutomaticSize = Enum.AutomaticSize.X
			lbl.BackgroundTransparency = 1
			lbl.Font = Enum.Font.GothamBold
			lbl.TextSize = 12
			lbl.TextColor3 = Colors.AmberText
			lbl.Text = ACHIEVEMENT_TITLES[achId] or achId
			lbl.Parent = pill
		end
	end

	-- Review Section Header
	local revHeader = Instance.new("TextLabel")
	revHeader.Name = "ReviewHeader"
	revHeader.LayoutOrder = 2
	revHeader.Size = UDim2.new(1, 0, 0, 26)
	revHeader.BackgroundTransparency = 1
	revHeader.Font = Enum.Font.GothamBold
	revHeader.TextSize = 16
	revHeader.TextColor3 = Colors.PrimaryBlue
	revHeader.TextXAlignment = Enum.TextXAlignment.Left
	revHeader.Text = "Pembahasan Lengkap"
	revHeader.Parent = resultScroll

	-- Review cards for each item
	for idx, item in ipairs(result.review) do
		local isBlank = (item.selectedIndex == nil)
		local rCard = Instance.new("Frame")
		rCard.Name = "Review_" .. tostring(idx)
		rCard.LayoutOrder = 2 + idx
		rCard.Size = UDim2.fromScale(1, 0)
		rCard.AutomaticSize = Enum.AutomaticSize.Y
		rCard.BackgroundColor3 = Colors.CardBg
		rCard.BorderSizePixel = 0
		rCard.Parent = resultScroll
		addCorner(rCard, 12)
		addStroke(
			rCard,
			if item.isCorrect
				then Colors.GreenBorder
				elseif isBlank then Colors.CardBorder
				else Colors.RedBorder,
			1.5
		)
		addPadding(rCard, 12, 14, 14, 14)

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
		resBadge.BackgroundColor3 = if item.isCorrect
			then Colors.GreenSoft
			elseif isBlank then Colors.SoftBg
			else Colors.RedSoft
		resBadge.BorderSizePixel = 0
		resBadge.Parent = rMeta
		addCorner(resBadge, 6)

		local resBadgeLbl = Instance.new("TextLabel")
		resBadgeLbl.Size = UDim2.fromScale(1, 1)
		resBadgeLbl.BackgroundTransparency = 1
		resBadgeLbl.Font = Enum.Font.GothamBold
		resBadgeLbl.TextSize = 12
		resBadgeLbl.TextColor3 = if item.isCorrect
			then Colors.GreenText
			elseif isBlank then Colors.InkMuted
			else Colors.RedText
		resBadgeLbl.Text = if item.isCorrect then "Benar" elseif isBlank then "Kosong" else "Salah"
		resBadgeLbl.Parent = resBadge

		local qLbl = Instance.new("TextLabel")
		qLbl.LayoutOrder = 2
		qLbl.Size = UDim2.fromScale(1, 0)
		qLbl.AutomaticSize = Enum.AutomaticSize.Y
		qLbl.BackgroundTransparency = 1
		qLbl.Font = Enum.Font.GothamMedium
		qLbl.TextSize = scaledFontSize(15)
		qLbl.TextColor3 = Colors.Ink
		qLbl.TextXAlignment = Enum.TextXAlignment.Left
		qLbl.TextWrapped = true
		qLbl.Text = item.question
		qLbl.Parent = rCard
		table.insert(resultScaledLabels, { label = qLbl, baseSize = 15 })

		-- Answer comparison summary
		local userAnswerText = "Tidak dijawab"
		if item.selectedIndex ~= nil then
			local opt = item.options[item.selectedIndex] or ""
			userAnswerText = string.format("%s. %s", getOptionLetter(item.selectedIndex), opt)
		end
		local correctOpt = item.options[item.correctIndex] or ""
		local correctAnswerText =
			string.format("%s. %s", getOptionLetter(item.correctIndex), correctOpt)

		local userRow = Instance.new("Frame")
		userRow.LayoutOrder = 3
		userRow.Size = UDim2.fromScale(1, 0)
		userRow.AutomaticSize = Enum.AutomaticSize.Y
		userRow.BackgroundColor3 = if item.isCorrect
			then Colors.GreenSoft
			elseif isBlank then Colors.SoftBg
			else Colors.RedSoft
		userRow.BorderSizePixel = 0
		userRow.Parent = rCard
		addCorner(userRow, 8)
		addPadding(userRow, 8, 10, 8, 10)

		local userLbl = Instance.new("TextLabel")
		userLbl.Size = UDim2.fromScale(1, 0)
		userLbl.AutomaticSize = Enum.AutomaticSize.Y
		userLbl.BackgroundTransparency = 1
		userLbl.Font = Enum.Font.GothamMedium
		userLbl.TextSize = scaledFontSize(13)
		userLbl.TextColor3 = if item.isCorrect
			then Colors.GreenText
			elseif isBlank then Colors.InkMuted
			else Colors.RedText
		userLbl.TextXAlignment = Enum.TextXAlignment.Left
		userLbl.TextWrapped = true
		userLbl.Text = "Jawabanmu: " .. userAnswerText
		userLbl.Parent = userRow
		table.insert(resultScaledLabels, { label = userLbl, baseSize = 13 })

		if not item.isCorrect then
			local keyRow = Instance.new("Frame")
			keyRow.LayoutOrder = 4
			keyRow.Size = UDim2.fromScale(1, 0)
			keyRow.AutomaticSize = Enum.AutomaticSize.Y
			keyRow.BackgroundColor3 = Colors.GreenSoft
			keyRow.BorderSizePixel = 0
			keyRow.Parent = rCard
			addCorner(keyRow, 8)
			addPadding(keyRow, 8, 10, 8, 10)

			local keyLbl = Instance.new("TextLabel")
			keyLbl.Size = UDim2.fromScale(1, 0)
			keyLbl.AutomaticSize = Enum.AutomaticSize.Y
			keyLbl.BackgroundTransparency = 1
			keyLbl.Font = Enum.Font.GothamBold
			keyLbl.TextSize = scaledFontSize(13)
			keyLbl.TextColor3 = Colors.GreenText
			keyLbl.TextXAlignment = Enum.TextXAlignment.Left
			keyLbl.TextWrapped = true
			keyLbl.Text = "Kunci Jawaban: " .. correctAnswerText
			keyLbl.Parent = keyRow
			table.insert(resultScaledLabels, { label = keyLbl, baseSize = 13 })
		end

		if string.match(item.explanation, "%S") ~= nil then
			local expBox = Instance.new("Frame")
			expBox.LayoutOrder = 5
			expBox.Size = UDim2.fromScale(1, 0)
			expBox.AutomaticSize = Enum.AutomaticSize.Y
			expBox.BackgroundColor3 = Colors.ExplanationBg
			expBox.BorderSizePixel = 0
			expBox.Parent = rCard
			addCorner(expBox, 8)
			addPadding(expBox, 8, 10, 8, 10)

			local expLbl = Instance.new("TextLabel")
			expLbl.Size = UDim2.fromScale(1, 0)
			expLbl.AutomaticSize = Enum.AutomaticSize.Y
			expLbl.BackgroundTransparency = 1
			expLbl.Font = Enum.Font.Gotham
			expLbl.TextSize = scaledFontSize(13)
			expLbl.TextColor3 = Colors.Ink
			expLbl.TextXAlignment = Enum.TextXAlignment.Left
			expLbl.TextWrapped = true
			expLbl.Text = "Pembahasan: " .. item.explanation
			expLbl.Parent = expBox
			table.insert(resultScaledLabels, { label = expLbl, baseSize = 13 })
		end
	end

	resultScroll.CanvasPosition = Vector2.new(0, 0)
end

local function buildResultPanel(parent: Instance): Frame
	local panel = Instance.new("Frame")
	panel.Name = "ResultPanel"
	panel.Size = UDim2.fromScale(1, 1)
	panel.BackgroundColor3 = Colors.PanelBg
	panel.BorderSizePixel = 0
	panel.Visible = false
	panel.Parent = parent
	addCorner(panel, 14)
	addStroke(panel, Colors.CardBorder, 1)

	-- Header (62px)
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 62)
	header.BackgroundColor3 = Colors.HeaderBg
	header.BorderSizePixel = 0
	header.Parent = panel
	addCorner(header, 14)

	local headerPatch = Instance.new("Frame")
	headerPatch.Size = UDim2.new(1, 0, 0, 14)
	headerPatch.Position = UDim2.new(0, 0, 1, -14)
	headerPatch.BackgroundColor3 = Colors.HeaderBg
	headerPatch.BorderSizePixel = 0
	headerPatch.Parent = header

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Name = "Title"
	titleLbl.Position = UDim2.fromOffset(16, 0)
	titleLbl.Size = UDim2.new(1, -104, 1, 0)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = Enum.Font.GothamBold
	titleLbl.TextSize = 17
	titleLbl.TextColor3 = Colors.HeaderText
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
	titleLbl.Text = "Hasil Ujian"
	titleLbl.Parent = header
	resultHeaderTitle = titleLbl

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.new(1, -12, 0.5, 0)
	closeBtn.Size = UDim2.fromOffset(72, 44)
	closeBtn.BackgroundColor3 = Color3.fromRGB(238, 242, 246)
	closeBtn.BorderSizePixel = 0
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 13
	closeBtn.TextColor3 = Colors.Ink
	closeBtn.Text = "Tutup"
	closeBtn.Parent = header
	addCorner(closeBtn, 8)
	closeBtn.Activated:Connect(function()
		closeByUser()
	end)

	-- Scrollable results + full review
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ResultScroll"
	scroll.Position = UDim2.fromOffset(0, 62)
	scroll.Size = UDim2.new(1, 0, 1, -130)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = Color3.fromRGB(162, 172, 182)
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = panel
	addPadding(scroll, 14, 16, 16, 16)
	resultScroll = scroll

	local listLayout = Instance.new("UIListLayout")
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 12)
	listLayout.Parent = scroll

	-- Footer (68px)
	local footer = Instance.new("Frame")
	footer.Name = "Footer"
	footer.AnchorPoint = Vector2.new(0, 1)
	footer.Position = UDim2.fromScale(0, 1)
	footer.Size = UDim2.new(1, 0, 0, 68)
	footer.BackgroundColor3 = Colors.FooterBg
	footer.BorderSizePixel = 0
	footer.Parent = panel
	addCorner(footer, 14)

	local footerPatch = Instance.new("Frame")
	footerPatch.Size = UDim2.new(1, 0, 0, 14)
	footerPatch.BackgroundColor3 = Colors.FooterBg
	footerPatch.BorderSizePixel = 0
	footerPatch.Parent = footer

	local footerLine = Instance.new("Frame")
	footerLine.Size = UDim2.new(1, 0, 0, 1)
	footerLine.BackgroundColor3 = Colors.CardBorder
	footerLine.BorderSizePixel = 0
	footerLine.Parent = footer

	local btnRow = Instance.new("Frame")
	btnRow.Name = "ButtonRow"
	btnRow.Position = UDim2.fromOffset(12, 10)
	btnRow.Size = UDim2.new(1, -24, 0, 48)
	btnRow.BackgroundTransparency = 1
	btnRow.Parent = footer

	local btnGrid = Instance.new("UIGridLayout")
	btnGrid.FillDirection = Enum.FillDirection.Horizontal
	btnGrid.SortOrder = Enum.SortOrder.LayoutOrder
	btnGrid.CellSize = UDim2.new(1 / 3, -6, 1, 0)
	btnGrid.CellPadding = UDim2.fromOffset(8, 0)
	btnGrid.Parent = btnRow

	local retryBtn = Instance.new("TextButton")
	retryBtn.Name = "RetryButton"
	retryBtn.LayoutOrder = 1
	retryBtn.BackgroundColor3 = Colors.Green
	retryBtn.BorderSizePixel = 0
	retryBtn.Font = Enum.Font.GothamBold
	retryBtn.TextSize = 13
	retryBtn.TextColor3 = Colors.White
	retryBtn.TextWrapped = true
	retryBtn.Text = "Ulangi Ujian"
	retryBtn.Parent = btnRow
	addCorner(retryBtn, 8)
	resultFooterRetryButton = retryBtn

	retryBtn.Activated:Connect(function()
		playClick()
		local req: Types.ExamRequest? = lastRequest
		if req == nil and lastResult ~= nil then
			req = {
				grade = lastResult.grade,
				semester = lastResult.semester,
				subject = lastResult.subject,
				examType = lastResult.examType,
				mode = lastResult.mode,
			}
		end
		if req ~= nil and callbacks ~= nil then
			callbacks.onStartExam(req)
		end
	end)

	local pickOtherBtn = Instance.new("TextButton")
	pickOtherBtn.Name = "PickOtherButton"
	pickOtherBtn.LayoutOrder = 2
	pickOtherBtn.BackgroundColor3 = Colors.PrimaryBlue
	pickOtherBtn.BorderSizePixel = 0
	pickOtherBtn.Font = Enum.Font.GothamBold
	pickOtherBtn.TextSize = 13
	pickOtherBtn.TextColor3 = Colors.White
	pickOtherBtn.TextWrapped = true
	pickOtherBtn.Text = "Pilih Mapel Lain"
	pickOtherBtn.Parent = btnRow
	addCorner(pickOtherBtn, 8)
	pickOtherBtn.Activated:Connect(function()
		playClick()
		local targetGrade = if lastResult ~= nil then lastResult.grade else selectedGrade
		ExamUI.openPicker(targetGrade, catalogEntries)
	end)

	local closeFooterBtn = Instance.new("TextButton")
	closeFooterBtn.Name = "CloseFooterButton"
	closeFooterBtn.LayoutOrder = 3
	closeFooterBtn.BackgroundColor3 = Colors.CardBg
	closeFooterBtn.BorderSizePixel = 0
	closeFooterBtn.Font = Enum.Font.GothamBold
	closeFooterBtn.TextSize = 13
	closeFooterBtn.TextColor3 = Colors.Ink
	closeFooterBtn.TextWrapped = true
	closeFooterBtn.Text = "Tutup"
	closeFooterBtn.Parent = btnRow
	addCorner(closeFooterBtn, 8)
	addStroke(closeFooterBtn, Colors.CardBorder, 1)
	closeFooterBtn.Activated:Connect(function()
		closeByUser()
	end)

	return panel
end

local function buildOverlayNotifications(gui: ScreenGui): ()
	-- Toast notification (top center, non-blocking)
	local toast = Instance.new("Frame")
	toast.Name = "Toast"
	toast.AnchorPoint = Vector2.new(0.5, 0)
	toast.Position = UDim2.new(0.5, 0, 0, 12)
	toast.Size = UDim2.fromScale(0.9, 0)
	toast.AutomaticSize = Enum.AutomaticSize.Y
	toast.BackgroundColor3 = Colors.ToastBg
	toast.BorderSizePixel = 0
	toast.Visible = false
	toast.ZIndex = 50
	toast.Parent = gui
	addCorner(toast, 10)
	local tConstraint = Instance.new("UISizeConstraint")
	tConstraint.MaxSize = Vector2.new(460, 140)
	tConstraint.Parent = toast
	local tStroke = addStroke(toast, Colors.CardBorder, 1)
	addPadding(toast, 10, 16, 10, 16)

	local tLbl = Instance.new("TextLabel")
	tLbl.Size = UDim2.fromScale(1, 0)
	tLbl.AutomaticSize = Enum.AutomaticSize.Y
	tLbl.BackgroundTransparency = 1
	tLbl.Font = Enum.Font.GothamMedium
	tLbl.TextSize = 13
	tLbl.TextColor3 = Colors.White
	tLbl.TextWrapped = true
	tLbl.ZIndex = 51
	tLbl.Text = ""
	tLbl.Parent = toast

	toastFrame = toast
	toastStroke = tStroke
	toastLabel = tLbl

	-- Proctor notice banner (non-blocking top banner with OK button)
	local proctor = Instance.new("Frame")
	proctor.Name = "ProctorNotice"
	proctor.AnchorPoint = Vector2.new(0.5, 0)
	proctor.Position = UDim2.new(0.5, 0, 0, 14)
	proctor.Size = UDim2.fromScale(0.92, 0)
	proctor.AutomaticSize = Enum.AutomaticSize.Y
	proctor.BackgroundColor3 = Colors.ProctorBg
	proctor.BorderSizePixel = 0
	proctor.Visible = false
	proctor.ZIndex = 45
	proctor.Parent = gui
	addCorner(proctor, 12)
	local pConstraint = Instance.new("UISizeConstraint")
	pConstraint.MaxSize = Vector2.new(600, 180)
	pConstraint.Parent = proctor
	addStroke(proctor, Colors.PrimaryBlueBorder, 1.5)
	addPadding(proctor, 10, 12, 10, 14)

	local pLbl = Instance.new("TextLabel")
	pLbl.Size = UDim2.new(1, -68, 0, 0)
	pLbl.AutomaticSize = Enum.AutomaticSize.Y
	pLbl.BackgroundTransparency = 1
	pLbl.Font = Enum.Font.GothamMedium
	pLbl.TextSize = 13
	pLbl.TextColor3 = Colors.White
	pLbl.TextXAlignment = Enum.TextXAlignment.Left
	pLbl.TextWrapped = true
	pLbl.ZIndex = 46
	pLbl.Text = ""
	pLbl.Parent = proctor

	local pOk = Instance.new("TextButton")
	pOk.Name = "DismissProctor"
	pOk.AnchorPoint = Vector2.new(1, 0.5)
	pOk.Position = UDim2.fromScale(1, 0.5)
	pOk.Size = UDim2.fromOffset(56, 44)
	pOk.BackgroundColor3 = Color3.fromRGB(48, 92, 162)
	pOk.BorderSizePixel = 0
	pOk.Font = Enum.Font.GothamBold
	pOk.TextSize = 13
	pOk.TextColor3 = Colors.White
	pOk.ZIndex = 46
	pOk.Text = "OK"
	pOk.Parent = proctor
	addCorner(pOk, 8)
	pOk.Activated:Connect(function()
		playClick()
		proctorGeneration += 1
		proctor.Visible = false
	end)

	proctorFrame = proctor
	proctorLabel = pLbl
end

local function ensureGui(): ScreenGui
	if screenGui ~= nil and screenGui.Parent ~= nil then
		return screenGui
	end

	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild("ExamUI")
	if existing ~= nil then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "ExamUI"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 10
	gui.Parent = playerGui
	screenGui = gui

	local bg = Instance.new("Frame")
	bg.Name = "Backdrop"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Colors.Backdrop
	bg.BackgroundTransparency = 0.45
	bg.BorderSizePixel = 0
	bg.Active = true
	bg.Visible = false
	bg.Parent = gui
	backdrop = bg

	local host = Instance.new("Frame")
	host.Name = "ModalHost"
	host.AnchorPoint = Vector2.new(0.5, 0.5)
	host.Position = UDim2.fromScale(0.5, 0.5)
	host.Size = UDim2.fromScale(0.95, 0.94)
	host.BackgroundTransparency = 1
	host.Visible = false
	host.Parent = gui
	modalHost = host

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MaxSize = Vector2.new(940, 720)
	sizeConstraint.MinSize = Vector2.new(280, 220)
	sizeConstraint.Parent = host

	local scale = Instance.new("UIScale")
	scale.Scale = 1.0
	scale.Parent = host
	modalScale = scale

	pickerPanel = buildPickerPanel(host)
	sessionPanel = buildSessionPanel(host)
	resultPanel = buildResultPanel(host)
	buildOverlayNotifications(gui)

	if currentCameraConn ~= nil then
		currentCameraConn:Disconnect()
	end
	currentCameraConn = workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
		bindCameraViewport()
	end)
	bindCameraViewport()

	if inputBeganConn ~= nil then
		inputBeganConn:Disconnect()
		inputBeganConn = nil
	end
	if guiDestroyingConn ~= nil then
		guiDestroyingConn:Disconnect()
		guiDestroyingConn = nil
	end

	guiDestroyingConn = gui.Destroying:Connect(function()
		if inputBeganConn ~= nil then
			inputBeganConn:Disconnect()
			inputBeganConn = nil
		end
		guiDestroyingConn = nil
	end)

	inputBeganConn = UserInputService.InputBegan:Connect(
		function(input: InputObject, gameProcessed: boolean)
			if gameProcessed or UserInputService:GetFocusedTextBox() ~= nil then
				return
			end
			if currentView ~= "session" or sessionPanel == nil or not sessionPanel.Visible then
				return
			end
			local session = currentSession
			if session == nil or sessionSubmitted then
				return
			end
			if input.UserInputType ~= Enum.UserInputType.Keyboard then
				return
			end

			local key = input.KeyCode
			local optIdx: number? = nil
			if key == Enum.KeyCode.One or key == Enum.KeyCode.A then
				optIdx = 1
			elseif key == Enum.KeyCode.Two or key == Enum.KeyCode.B then
				optIdx = 2
			elseif key == Enum.KeyCode.Three or key == Enum.KeyCode.C then
				optIdx = 3
			elseif key == Enum.KeyCode.Four or key == Enum.KeyCode.D then
				optIdx = 4
			end

			if optIdx ~= nil then
				local q = session.questions[currentQuestionIndex]
				if q ~= nil and optIdx <= #q.options then
					playClick()
					answers[q.id] = optIdx
					updateSessionProgress()
					updateSessionNavStrip()
					renderCurrentQuestion()
				end
			elseif key == Enum.KeyCode.Left then
				if currentQuestionIndex > 1 then
					playFlip()
					currentQuestionIndex -= 1
					renderCurrentQuestion()
				end
			elseif key == Enum.KeyCode.Right then
				if currentQuestionIndex < #session.questions then
					playFlip()
					currentQuestionIndex += 1
					renderCurrentQuestion()
				end
			elseif key == Enum.KeyCode.R then
				local q = session.questions[currentQuestionIndex]
				if q ~= nil then
					playClick()
					if flagged[q.id] then
						flagged[q.id] = nil
					else
						flagged[q.id] = true
					end
					renderCurrentQuestion()
				end
			end
		end
	)

	return gui
end

local function selectDefaultForGrade(grade: number): ()
	if grade ~= 6 and selectedExamType == "aspd_tka" then
		selectedExamType = "sts"
	end

	-- Keep current selection if it already has a pack for this grade
	local currentMatch =
		findCatalogEntry(grade, selectedSemester, selectedSubject, selectedExamType)
	if currentMatch ~= nil then
		return
	end

	-- Prefer first available entry for this grade so "Mulai Ujian" works right away
	for _, entry in ipairs(catalogEntries) do
		if entry.grade == grade then
			selectedSemester = entry.semester
			selectedSubject = entry.subject
			selectedExamType = entry.examType
			return
		end
	end
end

function ExamUI.init(cb: ExamUICallbacks): ()
	callbacks = cb
	ensureGui()
	initialized = true
end

function ExamUI.setCatalog(catalog: { Types.ExamCatalogEntry }): ()
	catalogEntries = table.clone(catalog)
	if currentView == "picker" then
		updatePickerState()
	end
end

function ExamUI.setTextScale(scale: number): ()
	textScale = clampTextScale(scale)
	if sessionPromptLabel ~= nil then
		sessionPromptLabel.TextSize = scaledFontSize(18)
	end
	if sessionImageCaptionLabel ~= nil then
		sessionImageCaptionLabel.TextSize = scaledFontSize(12)
	end
	for _, optLbl in ipairs(sessionOptionTextLabels) do
		if optLbl.Parent ~= nil then
			optLbl.TextSize = scaledFontSize(15)
		end
	end
	for _, entry in ipairs(resultScaledLabels) do
		if entry.label.Parent ~= nil then
			entry.label.TextSize = scaledFontSize(entry.baseSize)
		end
	end
end

function ExamUI.openPicker(grade: number, catalog: { Types.ExamCatalogEntry }): ()
	if not initialized then
		ensureGui()
	end
	stopTimer()
	selectedGrade = math.clamp(math.floor(grade), Config.MIN_GRADE, Config.MAX_GRADE)
	catalogEntries = table.clone(catalog)
	selectDefaultForGrade(selectedGrade)
	updatePickerState()
	if pickerScroll ~= nil then
		pickerScroll.CanvasPosition = Vector2.new(0, 0)
	end
	setPanelVisibility("picker")
end

function ExamUI.openSession(session: Types.ExamSessionPayload): ()
	if not initialized then
		ensureGui()
	end
	stopTimer()

	currentSession = session
	sessionClockStart = os.clock()
	sessionSubmitted = false
	currentQuestionIndex = 1
	answers = {}
	flagged = {}
	lastRequest = {
		grade = session.grade,
		semester = session.semester,
		subject = session.subject,
		examType = session.examType,
		mode = session.mode,
	}

	if sessionTitleLabel ~= nil then
		sessionTitleLabel.Text =
			string.format("%s — Kelas %d", getSubjectLabel(session.subject), session.grade)
	end
	if sessionSubtitleLabel ~= nil then
		local modeLabel = if session.mode == "quick_5"
			then "Kuis Kilat (5 Soal)"
			elseif session.mode == "quick" then "Mode Cepat"
			else "Mode Asli"
		sessionSubtitleLabel.Text = string.format(
			"Semester %d • %s • %s",
			session.semester,
			getExamTypeLabel(session.examType),
			modeLabel
		)
	end

	setConfirmingSubmit(false)
	if sessionProgressBarFill ~= nil then
		sessionProgressBarFill.Size = UDim2.fromScale(0, 1)
	end
	buildSessionNavStrip(#session.questions)
	renderCurrentQuestion()
	renderSessionTimer(session.durationSeconds)
	setPanelVisibility("session")

	local myGen = timerGeneration
	local durationSeconds = math.max(1, session.durationSeconds)
	local lastDisplayed = -1

	task.spawn(function()
		while myGen == timerGeneration and not sessionSubmitted do
			local elapsed = os.clock() - sessionClockStart
			local remaining = math.max(0, math.ceil(durationSeconds - elapsed))
			if remaining ~= lastDisplayed then
				lastDisplayed = remaining
				renderSessionTimer(remaining)
			end
			if remaining <= 0 then
				submitCurrentSession(true)
				return
			end
			task.wait(0.25)
		end
	end)
end

function ExamUI.showResult(result: Types.ExamResultPayload): ()
	if not initialized then
		ensureGui()
	end
	stopTimer()
	sessionSubmitted = true
	lastResult = result
	lastRequest = {
		grade = result.grade,
		semester = result.semester,
		subject = result.subject,
		examType = result.examType,
		mode = result.mode,
	}
	if resultFooterRetryButton ~= nil then
		resultFooterRetryButton.Active = true
	end
	populateResultContent(result)
	setPanelVisibility("result")
end

function ExamUI.showToast(message: string, isError: boolean?): ()
	ensureGui()
	if toastFrame == nil or toastLabel == nil or toastStroke == nil then
		return
	end
	toastGeneration += 1
	local myGen = toastGeneration

	if isError then
		toastFrame.BackgroundColor3 = Colors.Red
		toastStroke.Color = Colors.RedBorder
	else
		toastFrame.BackgroundColor3 = Colors.ToastBg
		toastStroke.Color = Colors.CardBorder
	end
	toastLabel.Text = message
	toastFrame.Visible = true

	task.delay(3.5, function()
		if toastGeneration == myGen and toastFrame ~= nil then
			toastFrame.Visible = false
		end
	end)
end

function ExamUI.showProctorNotice(message: string): ()
	ensureGui()
	if proctorFrame == nil or proctorLabel == nil then
		return
	end
	proctorGeneration += 1
	local myGen = proctorGeneration

	proctorLabel.Text = "Pengawas: " .. message
	proctorFrame.Visible = true

	task.delay(7.0, function()
		if proctorGeneration == myGen and proctorFrame ~= nil then
			proctorFrame.Visible = false
		end
	end)
end

function ExamUI.closeAll(): ()
	closeInternal()
end

function ExamUI.isOpen(): boolean
	return currentView ~= "none"
end

return ExamUI
