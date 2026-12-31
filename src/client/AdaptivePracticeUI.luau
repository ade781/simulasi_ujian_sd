--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local Types = require(Shared:WaitForChild("Types"))
local RemoteInvokeHelper = require(script.Parent:WaitForChild("RemoteInvokeHelper"))

type AdaptiveMode = "remedial" | "enrichment" | "balanced"
type ViewMode = "setup" | "quiz" | "summary"

type ClientQuestion = {
	id: string,
	prompt: string,
	options: { string },
	topic: string,
	grade: number,
	subject: string,
	difficulty: string,
}

type SessionSummary = {
	sessionId: string,
	grade: number,
	subject: string,
	mode: AdaptiveMode,
	correctCount: number,
	totalCount: number,
	accuracy: number,
	coinsAwarded: number,
	xpAwarded: number,
	completedAt: number,
}

type AggregatedTopic = {
	topic: string,
	correct: number,
	total: number,
	accuracy: number,
}

local GUI_NAME = "AdaptivePracticeGui"
local DEFAULT_QUESTION_COUNT = 5
local BUTTON_MIN_HEIGHT = 44
local OPTION_LETTERS = { "A", "B", "C", "D" }

local MODE_META: {
	{ id: AdaptiveMode, label: string, desc: string }
} = {
	{ id = "remedial", label = "Remidial", desc = "Fokus topik lemah" },
	{ id = "enrichment", label = "Pengayaan", desc = "Tantangan lebih tinggi" },
	{ id = "balanced", label = "Seimbang", desc = "Campuran adaptif" },
}

local MODE_LABELS: { [string]: string } = {
	remedial = "Remidial",
	enrichment = "Pengayaan",
	balanced = "Seimbang",
}

local DIFFICULTY_LABELS: { [string]: string } = {
	easy = "Mudah",
	medium = "Sedang",
	hard = "Sulit",
}

local v4Raw: any = (SchoolPalette :: any).UIv4
local v4: { [string]: Color3 } = if type(v4Raw) == "table" then v4Raw else {}

local Colors = {
	Primary = v4.PrimaryTeal or Color3.fromRGB(13, 148, 136),
	PrimaryLight = v4.PrimaryTealLight or Color3.fromRGB(45, 212, 191),
	Indigo = v4.PrimaryIndigo or Color3.fromRGB(67, 56, 202),
	IndigoDark = v4.PrimaryIndigoDark or Color3.fromRGB(49, 46, 129),
	Gold = v4.GoldTrophy or Color3.fromRGB(234, 179, 8),
	Success = v4.EmeraldSuccess or Color3.fromRGB(16, 185, 129),
	SuccessDark = v4.EmeraldSuccessDark or Color3.fromRGB(5, 150, 105),
	Danger = v4.CrimsonDanger or Color3.fromRGB(220, 38, 38),
	CreamCard = v4.CreamCard or Color3.fromRGB(252, 249, 242),
	CardBorder = v4.CreamCardBorder or Color3.fromRGB(226, 218, 202),
	Muted = v4.SlateMuted or Color3.fromRGB(100, 116, 139),
	Text = v4.SlateText or Color3.fromRGB(30, 41, 59),
	Backdrop = v4.DarkBackdrop or Color3.fromRGB(15, 23, 42),
	White = Color3.fromRGB(255, 255, 255),
	SurfaceSoft = Color3.fromRGB(241, 245, 249),
	OkBg = Color3.fromRGB(209, 250, 229),
	OkText = Color3.fromRGB(6, 95, 70),
	ErrBg = Color3.fromRGB(254, 226, 226),
	ErrText = Color3.fromRGB(153, 27, 27),
	InfoBg = Color3.fromRGB(224, 231, 255),
	InfoText = Color3.fromRGB(55, 48, 163),
	GoldBg = Color3.fromRGB(254, 249, 195),
	GoldText = Color3.fromRGB(133, 77, 14),
}

local subjectLabelByCode: { [string]: string } = {}
for _, subj in ipairs(Config.SUBJECTS) do
	subjectLabelByCode[subj.code] = subj.label
end

local AdaptivePracticeUI = {}

local initialized = false
local isOpen = false
local isBusy = false
local remotesRef: any = nil
local showToggleButton = false
local viewMode: ViewMode = "setup"
local statsRequestToken = 0

local selectedGrade = 4
local selectedSubject = if Config.SUBJECTS[1] ~= nil then Config.SUBJECTS[1].code else "matematika"
local selectedMode: AdaptiveMode = "balanced"
local recommendedMode: AdaptiveMode = "balanced"
local isLoadingStats = false

local statsEntries: { Types.AdaptiveTopicStats } = {}
local weakTopics: { string } = {}
local masteredTopics: { string } = {}

local activeSessionId: string? = nil
local activeQuestions: { ClientQuestion } = {}
local currentQuestionIndex = 1
local selectedAnswerIndex: number? = nil
local answerSubmitted = false
local lastCorrectIndex: number? = nil
local lastIsCorrect = false
local lastExplanation = ""
local lastCompleted = false
local sessionSummary: SessionSummary? = nil

local gui: ScreenGui? = nil
local backdrop: TextButton? = nil
local statusBanner: TextLabel? = nil
local contentScroll: ScrollingFrame? = nil

local connections: { RBXScriptConnection } = {}
local viewConnections: { RBXScriptConnection } = {}

local function trackConn(conn: RBXScriptConnection): ()
	table.insert(connections, conn)
end

local function trackViewConn(conn: RBXScriptConnection): ()
	table.insert(viewConnections, conn)
end

local function clearViewConnections(): ()
	for _, conn in ipairs(viewConnections) do
		if conn.Connected then
			conn:Disconnect()
		end
	end
	table.clear(viewConnections)
end

local function clearAllConnections(): ()
	clearViewConnections()
	for _, conn in ipairs(connections) do
		if conn.Connected then
			conn:Disconnect()
		end
	end
	table.clear(connections)
end

local function addCorner(parent: Instance, radius: number): UICorner
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
	return corner
end

local function addStroke(
	parent: Instance,
	color: Color3,
	thickness: number,
	transparency: number?
): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency or 0
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = parent
	return stroke
end

local function addPadding(
	parent: Instance,
	top: number,
	bottom: number,
	left: number,
	right: number
): UIPadding
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, top)
	pad.PaddingBottom = UDim.new(0, bottom)
	pad.PaddingLeft = UDim.new(0, left)
	pad.PaddingRight = UDim.new(0, right)
	pad.Parent = parent
	return pad
end

local function setStatus(message: string, kind: "ok" | "err" | "info"): ()
	local banner = statusBanner
	if not banner then
		return
	end
	if message == "" then
		banner.Visible = false
		return
	end
	banner.Visible = true
	banner.Text = message
	if kind == "ok" then
		banner.BackgroundColor3 = Colors.OkBg
		banner.TextColor3 = Colors.OkText
	elseif kind == "err" then
		banner.BackgroundColor3 = Colors.ErrBg
		banner.TextColor3 = Colors.ErrText
	else
		banner.BackgroundColor3 = Colors.InfoBg
		banner.TextColor3 = Colors.InfoText
	end
end

local function makeCard(parent: Instance, name: string, order: number): Frame
	local card = Instance.new("Frame")
	card.Name = name
	card.LayoutOrder = order
	card.Size = UDim2.fromScale(1, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	card.BackgroundColor3 = Colors.CreamCard
	card.BorderSizePixel = 0
	card.Parent = parent
	addCorner(card, 12)
	addStroke(card, Colors.CardBorder, 1, 0.1)
	addPadding(card, 12, 12, 14, 14)

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8)
	layout.Parent = card

	return card
end

local function makeSectionTitle(parent: Instance, text: string, order: number): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.LayoutOrder = order
	lbl.Size = UDim2.fromScale(1, 0)
	lbl.AutomaticSize = Enum.AutomaticSize.Y
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 14
	lbl.TextColor3 = Colors.Text
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextWrapped = true
	lbl.Text = text
	lbl.Parent = parent
	return lbl
end

local function makeChip(
	parent: Instance,
	text: string,
	bg: Color3,
	fg: Color3,
	order: number
): TextLabel
	local chip = Instance.new("TextLabel")
	chip.LayoutOrder = order
	chip.AutomaticSize = Enum.AutomaticSize.XY
	chip.Size = UDim2.fromScale(0, 0)
	chip.BackgroundColor3 = bg
	chip.Font = Enum.Font.GothamBold
	chip.TextSize = 12
	chip.TextColor3 = fg
	chip.Text = text
	chip.Parent = parent
	addCorner(chip, 8)
	addPadding(chip, 5, 5, 10, 10)
	return chip
end

local function getDifficultyColor(difficulty: string): (Color3, Color3)
	if difficulty == "easy" then
		return Colors.OkBg, Colors.OkText
	elseif difficulty == "hard" then
		return Colors.ErrBg, Colors.ErrText
	end
	return Colors.GoldBg, Colors.GoldText
end

local function getMasteryBarColor(accuracy: number): Color3
	if accuracy >= 0.75 then
		return Colors.Success
	elseif accuracy >= 0.70 then
		return Colors.Gold
	end
	return Colors.Danger
end

local function aggregateByTopic(entries: { Types.AdaptiveTopicStats }): { AggregatedTopic }
	local byTopic: { [string]: AggregatedTopic } = {}
	for _, entry in ipairs(entries) do
		local t = if type(entry.topic) == "string" and entry.topic ~= ""
			then entry.topic
			else "Umum"
		local agg = byTopic[t]
		if agg == nil then
			agg = { topic = t, correct = 0, total = 0, accuracy = 0 }
			byTopic[t] = agg
		end
		agg.correct += if type(entry.correct) == "number" then entry.correct else 0
		agg.total += if type(entry.total) == "number" then entry.total else 0
	end

	local out: { AggregatedTopic } = {}
	for _, agg in pairs(byTopic) do
		if agg.total > 0 then
			agg.accuracy = agg.correct / agg.total
			table.insert(out, agg)
		end
	end

	table.sort(out, function(a: AggregatedTopic, b: AggregatedTopic): boolean
		if a.accuracy ~= b.accuracy then
			return a.accuracy < b.accuracy
		end
		return a.topic < b.topic
	end)
	return out
end

local renderView: () -> ()

local function fetchStats(): ()
	if remotesRef == nil or remotesRef.AdaptiveGetStats == nil then
		return
	end
	statsRequestToken += 1
	local myToken = statsRequestToken
	isLoadingStats = true
	if isOpen and viewMode == "setup" then
		renderView()
	end

	local ok, res = RemoteInvokeHelper.invokeWithTimeout(
		remotesRef.AdaptiveGetStats,
		10,
		selectedGrade,
		selectedSubject
	)
	if myToken ~= statsRequestToken then
		return
	end
	isLoadingStats = false

	if ok and type(res) == "table" then
		local nextStats: { Types.AdaptiveTopicStats } = {}
		if type(res.stats) == "table" then
			for _, item in ipairs(res.stats) do
				if type(item) == "table" then
					table.insert(nextStats, item :: Types.AdaptiveTopicStats)
				end
			end
		end
		statsEntries = nextStats

		if
			res.recommendedMode == "remedial"
			or res.recommendedMode == "enrichment"
			or res.recommendedMode == "balanced"
		then
			recommendedMode = res.recommendedMode
			selectedMode = res.recommendedMode
		else
			recommendedMode = "balanced"
		end

		local nextWeak: { string } = {}
		if type(res.weakTopics) == "table" then
			for _, t in ipairs(res.weakTopics) do
				if type(t) == "string" then
					table.insert(nextWeak, t)
				end
			end
		end
		weakTopics = nextWeak

		local nextMastered: { string } = {}
		if type(res.masteredTopics) == "table" then
			for _, t in ipairs(res.masteredTopics) do
				if type(t) == "string" then
					table.insert(nextMastered, t)
				end
			end
		end
		masteredTopics = nextMastered
	end

	if isOpen and viewMode == "setup" then
		renderView()
	end
end

local function handleStartSession(): ()
	if isBusy then
		return
	end
	if remotesRef == nil or remotesRef.AdaptiveStartSession == nil then
		setStatus("Layanan latihan adaptif belum tersedia.", "err")
		return
	end

	isBusy = true
	setStatus("Menyiapkan soal adaptif...", "info")

	local ok, res = RemoteInvokeHelper.invokeWithTimeout(
		remotesRef.AdaptiveStartSession,
		10,
		selectedGrade,
		selectedSubject,
		selectedMode,
		DEFAULT_QUESTION_COUNT
	)
	isBusy = false

	if not ok or type(res) ~= "table" then
		setStatus("Gagal memulai sesi latihan. Coba lagi.", "err")
		return
	end
	if res.ok ~= true or type(res.sessionId) ~= "string" or type(res.questions) ~= "table" then
		local msg = if type(res.message) == "string" and res.message ~= ""
			then res.message
			else "Soal belum tersedia untuk pilihan ini."
		setStatus(msg, "err")
		return
	end

	local qs: { ClientQuestion } = {}
	for _, q in ipairs(res.questions) do
		if type(q) == "table" then
			table.insert(qs, q :: ClientQuestion)
		end
	end
	if #qs == 0 then
		setStatus("Soal belum tersedia.", "err")
		return
	end

	activeSessionId = res.sessionId
	activeQuestions = qs
	currentQuestionIndex = 1
	selectedAnswerIndex = nil
	answerSubmitted = false
	lastCorrectIndex = nil
	lastIsCorrect = false
	lastExplanation = ""
	lastCompleted = false
	sessionSummary = nil
	viewMode = "quiz"
	setStatus("", "info")
	renderView()
end

local function handleSubmitAnswer(optionIndex: number): ()
	if isBusy or answerSubmitted then
		return
	end
	local sId = activeSessionId
	local question = activeQuestions[currentQuestionIndex]
	if sId == nil or question == nil then
		return
	end
	if remotesRef == nil or remotesRef.AdaptiveSubmitAnswer == nil then
		setStatus("Layanan pengiriman jawaban belum tersedia.", "err")
		return
	end

	selectedAnswerIndex = optionIndex
	isBusy = true
	setStatus("Memeriksa jawaban...", "info")

	local ok, res = RemoteInvokeHelper.invokeWithTimeout(
		remotesRef.AdaptiveSubmitAnswer,
		10,
		sId,
		question.id,
		optionIndex
	)
	isBusy = false

	if not ok or type(res) ~= "table" or res.ok ~= true then
		selectedAnswerIndex = nil
		local msg = if ok and type(res) == "table" and type(res.message) == "string"
			then res.message
			else "Gagal mengirim jawaban. Coba lagi."
		setStatus(msg, "err")
		return
	end

	answerSubmitted = true
	lastIsCorrect = res.isCorrect == true
	lastCorrectIndex = if type(res.correctIndex) == "number" then res.correctIndex else nil
	lastExplanation = if type(res.explanation) == "string" then res.explanation else ""
	lastCompleted = res.completed == true
	if type(res.sessionSummary) == "table" then
		sessionSummary = res.sessionSummary :: SessionSummary
	end

	setStatus("", "info")
	renderView()
end

local function handleNextQuestion(): ()
	if lastCompleted or currentQuestionIndex >= #activeQuestions then
		viewMode = "summary"
		setStatus("", "info")
		renderView()
		return
	end
	currentQuestionIndex += 1
	selectedAnswerIndex = nil
	answerSubmitted = false
	lastCorrectIndex = nil
	lastIsCorrect = false
	lastExplanation = ""
	setStatus("", "info")
	renderView()
end

local function clearContent(): ()
	clearViewConnections()
	local scroll = contentScroll
	if not scroll then
		return
	end
	for _, child in ipairs(scroll:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function renderSetupView(scroll: ScrollingFrame): ()
	-- Grade & Subject selector card
	local filterCard = makeCard(scroll, "FilterCard", 1)
	makeSectionTitle(filterCard, "1. Pilih Kelas & Mata Pelajaran", 1)

	local gradeRow = Instance.new("Frame")
	gradeRow.LayoutOrder = 2
	gradeRow.Size = UDim2.new(1, 0, 0, BUTTON_MIN_HEIGHT)
	gradeRow.BackgroundTransparency = 1
	gradeRow.Parent = filterCard

	local gradeLayout = Instance.new("UIListLayout")
	gradeLayout.FillDirection = Enum.FillDirection.Horizontal
	gradeLayout.HorizontalFlex = Enum.UIFlexAlignment.Fill
	gradeLayout.Padding = UDim.new(0, 6)
	gradeLayout.Parent = gradeRow

	for grade = Config.MIN_GRADE, Config.MAX_GRADE do
		local active = selectedGrade == grade
		local gBtn = Instance.new("TextButton")
		gBtn.Name = "Grade_" .. tostring(grade)
		gBtn.Size = UDim2.fromScale(0.15, 1)
		gBtn.BackgroundColor3 = if active then Colors.Indigo else Colors.White
		gBtn.Font = Enum.Font.GothamBold
		gBtn.TextSize = 13
		gBtn.TextColor3 = if active then Colors.White else Colors.Text
		gBtn.Text = string.format("Kls %d", grade)
		gBtn.AutoButtonColor = true
		gBtn.Parent = gradeRow
		addCorner(gBtn, 8)
		addStroke(gBtn, if active then Colors.Indigo else Colors.CardBorder, 1, 0)

		trackViewConn(gBtn.Activated:Connect(function()
			if selectedGrade == grade then
				return
			end
			selectedGrade = grade
			task.spawn(fetchStats)
		end))
	end

	local subjectWrap = Instance.new("Frame")
	subjectWrap.LayoutOrder = 3
	subjectWrap.Size = UDim2.fromScale(1, 0)
	subjectWrap.AutomaticSize = Enum.AutomaticSize.Y
	subjectWrap.BackgroundTransparency = 1
	subjectWrap.Parent = filterCard

	local subjLayout = Instance.new("UIListLayout")
	subjLayout.FillDirection = Enum.FillDirection.Horizontal
	subjLayout.Wraps = true
	subjLayout.Padding = UDim.new(0, 6)
	subjLayout.Parent = subjectWrap

	for idx, subj in ipairs(Config.SUBJECTS) do
		local active = selectedSubject == subj.code
		local sBtn = Instance.new("TextButton")
		sBtn.Name = "Subject_" .. subj.code
		sBtn.LayoutOrder = idx
		sBtn.AutomaticSize = Enum.AutomaticSize.X
		sBtn.Size = UDim2.fromOffset(0, BUTTON_MIN_HEIGHT)
		sBtn.BackgroundColor3 = if active then Colors.Primary else Colors.White
		sBtn.Font = Enum.Font.GothamBold
		sBtn.TextSize = 12
		sBtn.TextColor3 = if active then Colors.White else Colors.Text
		sBtn.Text = subj.label
		sBtn.AutoButtonColor = true
		sBtn.Parent = subjectWrap
		addCorner(sBtn, 8)
		addStroke(sBtn, if active then Colors.Primary else Colors.CardBorder, 1, 0)
		addPadding(sBtn, 0, 0, 10, 10)

		trackViewConn(sBtn.Activated:Connect(function()
			if selectedSubject == subj.code then
				return
			end
			selectedSubject = subj.code
			task.spawn(fetchStats)
		end))
	end

	-- Topic mastery chart card
	local statsCard = makeCard(scroll, "MasteryChartCard", 2)
	makeSectionTitle(statsCard, "2. Penguasaan Topik", 1)

	local recRow = Instance.new("Frame")
	recRow.LayoutOrder = 2
	recRow.Size = UDim2.fromScale(1, 0)
	recRow.AutomaticSize = Enum.AutomaticSize.Y
	recRow.BackgroundTransparency = 1
	recRow.Parent = statsCard

	local recLayout = Instance.new("UIListLayout")
	recLayout.FillDirection = Enum.FillDirection.Horizontal
	recLayout.Wraps = true
	recLayout.Padding = UDim.new(0, 6)
	recLayout.Parent = recRow

	local recLabel = MODE_LABELS[recommendedMode] or "Seimbang"
	makeChip(
		recRow,
		string.format("Rekomendasi: %s", recLabel),
		Colors.InfoBg,
		Colors.InfoText,
		1
	)
	if #weakTopics > 0 then
		makeChip(
			recRow,
			string.format("Perlu latihan: %s", table.concat(weakTopics, ", ")),
			Colors.ErrBg,
			Colors.ErrText,
			2
		)
	end
	if #masteredTopics > 0 then
		makeChip(
			recRow,
			string.format("Dikuasai: %s", table.concat(masteredTopics, ", ")),
			Colors.OkBg,
			Colors.OkText,
			3
		)
	end

	local aggregated = aggregateByTopic(statsEntries)
	if isLoadingStats then
		local loadLbl = Instance.new("TextLabel")
		loadLbl.LayoutOrder = 3
		loadLbl.Size = UDim2.fromScale(1, 0)
		loadLbl.AutomaticSize = Enum.AutomaticSize.Y
		loadLbl.BackgroundTransparency = 1
		loadLbl.Font = Enum.Font.Gotham
		loadLbl.TextSize = 13
		loadLbl.TextColor3 = Colors.Muted
		loadLbl.TextXAlignment = Enum.TextXAlignment.Left
		loadLbl.Text = "Memuat statistik penguasaan topik..."
		loadLbl.Parent = statsCard
	elseif #aggregated == 0 then
		local emptyLbl = Instance.new("TextLabel")
		emptyLbl.LayoutOrder = 3
		emptyLbl.Size = UDim2.fromScale(1, 0)
		emptyLbl.AutomaticSize = Enum.AutomaticSize.Y
		emptyLbl.BackgroundTransparency = 1
		emptyLbl.Font = Enum.Font.Gotham
		emptyLbl.TextSize = 13
		emptyLbl.TextColor3 = Colors.Muted
		emptyLbl.TextXAlignment = Enum.TextXAlignment.Left
		emptyLbl.TextWrapped = true
		emptyLbl.Text = "Belum ada riwayat latihan untuk pilihan ini. Yuk mulai sesi pertama!"
		emptyLbl.Parent = statsCard
	else
		local chartContainer = Instance.new("Frame")
		chartContainer.Name = "MasteryBars"
		chartContainer.LayoutOrder = 3
		chartContainer.Size = UDim2.fromScale(1, 0)
		chartContainer.AutomaticSize = Enum.AutomaticSize.Y
		chartContainer.BackgroundTransparency = 1
		chartContainer.Parent = statsCard

		local chartLayout = Instance.new("UIListLayout")
		chartLayout.FillDirection = Enum.FillDirection.Vertical
		chartLayout.SortOrder = Enum.SortOrder.LayoutOrder
		chartLayout.Padding = UDim.new(0, 8)
		chartLayout.Parent = chartContainer

		for idx, item in ipairs(aggregated) do
			local pct = math.clamp(math.floor(item.accuracy * 100 + 0.5), 0, 100)
			local barRow = Instance.new("Frame")
			barRow.LayoutOrder = idx
			barRow.Size = UDim2.fromScale(1, 0)
			barRow.AutomaticSize = Enum.AutomaticSize.Y
			barRow.BackgroundTransparency = 1
			barRow.Parent = chartContainer

			local rLayout = Instance.new("UIListLayout")
			rLayout.FillDirection = Enum.FillDirection.Vertical
			rLayout.Padding = UDim.new(0, 3)
			rLayout.Parent = barRow

			local headRow = Instance.new("Frame")
			headRow.Size = UDim2.new(1, 0, 0, 18)
			headRow.BackgroundTransparency = 1
			headRow.Parent = barRow

			local topicLbl = Instance.new("TextLabel")
			topicLbl.Size = UDim2.new(0.68, 0, 1, 0)
			topicLbl.BackgroundTransparency = 1
			topicLbl.Font = Enum.Font.GothamBold
			topicLbl.TextSize = 12
			topicLbl.TextColor3 = Colors.Text
			topicLbl.TextXAlignment = Enum.TextXAlignment.Left
			topicLbl.TextTruncate = Enum.TextTruncate.AtEnd
			topicLbl.Text = item.topic
			topicLbl.Parent = headRow

			local pctLbl = Instance.new("TextLabel")
			pctLbl.AnchorPoint = Vector2.new(1, 0)
			pctLbl.Position = UDim2.fromScale(1, 0)
			pctLbl.Size = UDim2.new(0.32, 0, 1, 0)
			pctLbl.BackgroundTransparency = 1
			pctLbl.Font = Enum.Font.GothamMedium
			pctLbl.TextSize = 12
			pctLbl.TextColor3 = Colors.Muted
			pctLbl.TextXAlignment = Enum.TextXAlignment.Right
			pctLbl.Text = string.format("%d/%d • %d%%", item.correct, item.total, pct)
			pctLbl.Parent = headRow

			local track = Instance.new("Frame")
			track.Size = UDim2.new(1, 0, 0, 10)
			track.BackgroundColor3 = Colors.SurfaceSoft
			track.BorderSizePixel = 0
			track.ClipsDescendants = true
			track.Parent = barRow
			addCorner(track, 5)

			local fill = Instance.new("Frame")
			fill.Size = UDim2.fromScale(math.clamp(item.accuracy, 0, 1), 1)
			fill.BackgroundColor3 = getMasteryBarColor(item.accuracy)
			fill.BorderSizePixel = 0
			fill.Parent = track
			addCorner(fill, 5)
		end
	end

	-- Mode selector card
	local modeCard = makeCard(scroll, "ModeCard", 3)
	makeSectionTitle(modeCard, "3. Pilih Mode Latihan", 1)

	local modeRow = Instance.new("Frame")
	modeRow.LayoutOrder = 2
	modeRow.Size = UDim2.new(1, 0, 0, 58)
	modeRow.BackgroundTransparency = 1
	modeRow.Parent = modeCard

	local modeLayout = Instance.new("UIListLayout")
	modeLayout.FillDirection = Enum.FillDirection.Horizontal
	modeLayout.HorizontalFlex = Enum.UIFlexAlignment.Fill
	modeLayout.Padding = UDim.new(0, 8)
	modeLayout.Parent = modeRow

	for _, meta in ipairs(MODE_META) do
		local active = selectedMode == meta.id
		local isRec = recommendedMode == meta.id
		local mBtn = Instance.new("TextButton")
		mBtn.Name = "Mode_" .. meta.id
		mBtn.Size = UDim2.fromScale(0.32, 1)
		mBtn.BackgroundColor3 = if active then Colors.Primary else Colors.White
		mBtn.Font = Enum.Font.GothamBold
		mBtn.TextSize = 13
		mBtn.TextColor3 = if active then Colors.White else Colors.Text
		mBtn.TextWrapped = true
		mBtn.Text = if isRec
			then string.format("%s ★\n%s", meta.label, meta.desc)
			else string.format("%s\n%s", meta.label, meta.desc)
		mBtn.AutoButtonColor = true
		mBtn.Parent = modeRow
		addCorner(mBtn, 10)
		addStroke(
			mBtn,
			if active then Colors.Primary else Colors.CardBorder,
			if active then 2 else 1,
			0
		)
		addPadding(mBtn, 4, 4, 6, 6)

		trackViewConn(mBtn.Activated:Connect(function()
			selectedMode = meta.id
			renderView()
		end))
	end

	-- Start CTA
	local startBtn = Instance.new("TextButton")
	startBtn.Name = "StartPracticeButton"
	startBtn.LayoutOrder = 4
	startBtn.Size = UDim2.new(1, 0, 0, BUTTON_MIN_HEIGHT + 4)
	startBtn.BackgroundColor3 = Colors.Indigo
	startBtn.Font = Enum.Font.GothamBold
	startBtn.TextSize = 15
	startBtn.TextColor3 = Colors.White
	startBtn.Text = string.format(
		"Mulai Latihan (%d Soal • %s)",
		DEFAULT_QUESTION_COUNT,
		MODE_LABELS[selectedMode] or "Seimbang"
	)
	startBtn.AutoButtonColor = true
	startBtn.Parent = scroll
	addCorner(startBtn, 10)

	trackViewConn(startBtn.Activated:Connect(function()
		handleStartSession()
	end))
end

local function renderQuizView(scroll: ScrollingFrame): ()
	local question = activeQuestions[currentQuestionIndex]
	if question == nil then
		viewMode = "setup"
		renderView()
		return
	end

	local totalQ = #activeQuestions

	-- Top progress card
	local progCard = makeCard(scroll, "QuizProgressCard", 1)
	local metaRow = Instance.new("Frame")
	metaRow.LayoutOrder = 1
	metaRow.Size = UDim2.fromScale(1, 0)
	metaRow.AutomaticSize = Enum.AutomaticSize.Y
	metaRow.BackgroundTransparency = 1
	metaRow.Parent = progCard

	local metaLayout = Instance.new("UIListLayout")
	metaLayout.FillDirection = Enum.FillDirection.Horizontal
	metaLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	metaLayout.Wraps = true
	metaLayout.Padding = UDim.new(0, 6)
	metaLayout.Parent = metaRow

	makeChip(
		metaRow,
		string.format("Soal %d / %d", currentQuestionIndex, totalQ),
		Colors.InfoBg,
		Colors.InfoText,
		1
	)
	makeChip(metaRow, question.topic, Colors.SurfaceSoft, Colors.Text, 2)
	local diffBg, diffFg = getDifficultyColor(question.difficulty)
	makeChip(metaRow, DIFFICULTY_LABELS[question.difficulty] or "Sedang", diffBg, diffFg, 3)

	local track = Instance.new("Frame")
	track.LayoutOrder = 2
	track.Size = UDim2.new(1, 0, 0, 8)
	track.BackgroundColor3 = Colors.SurfaceSoft
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.Parent = progCard
	addCorner(track, 4)

	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(math.clamp(currentQuestionIndex / math.max(1, totalQ), 0, 1), 1)
	fill.BackgroundColor3 = Colors.Primary
	fill.BorderSizePixel = 0
	fill.Parent = track
	addCorner(fill, 4)

	-- Prompt card
	local promptCard = makeCard(scroll, "PromptCard", 2)
	local promptLbl = Instance.new("TextLabel")
	promptLbl.LayoutOrder = 1
	promptLbl.Size = UDim2.fromScale(1, 0)
	promptLbl.AutomaticSize = Enum.AutomaticSize.Y
	promptLbl.BackgroundTransparency = 1
	promptLbl.Font = Enum.Font.GothamBold
	promptLbl.TextSize = 16
	promptLbl.TextColor3 = Colors.Text
	promptLbl.TextXAlignment = Enum.TextXAlignment.Left
	promptLbl.TextWrapped = true
	promptLbl.Text = question.prompt
	promptLbl.Parent = promptCard

	-- Options
	for idx, optText in ipairs(question.options) do
		local letter = OPTION_LETTERS[idx] or tostring(idx)
		local bg = Colors.White
		local fg = Colors.Text
		local border = Colors.CardBorder
		local thickness = 1

		if answerSubmitted then
			if lastCorrectIndex == idx then
				bg = Colors.OkBg
				fg = Colors.OkText
				border = Colors.Success
				thickness = 2
			elseif selectedAnswerIndex == idx and not lastIsCorrect then
				bg = Colors.ErrBg
				fg = Colors.ErrText
				border = Colors.Danger
				thickness = 2
			end
		end

		local optBtn = Instance.new("TextButton")
		optBtn.Name = "Option_" .. tostring(idx)
		optBtn.LayoutOrder = idx + 2
		optBtn.Size = UDim2.new(1, 0, 0, BUTTON_MIN_HEIGHT + 4)
		optBtn.AutomaticSize = Enum.AutomaticSize.Y
		optBtn.BackgroundColor3 = bg
		optBtn.Font = Enum.Font.GothamMedium
		optBtn.TextSize = 14
		optBtn.TextColor3 = fg
		optBtn.TextXAlignment = Enum.TextXAlignment.Left
		optBtn.TextWrapped = true
		optBtn.Text = string.format("%s.  %s", letter, optText)
		optBtn.AutoButtonColor = not answerSubmitted
		optBtn.Parent = scroll
		addCorner(optBtn, 10)
		addStroke(optBtn, border, thickness, 0)
		addPadding(optBtn, 10, 10, 14, 14)

		trackViewConn(optBtn.Activated:Connect(function()
			handleSubmitAnswer(idx)
		end))
	end

	-- Instant explanation card after answering
	if answerSubmitted then
		local expCard = makeCard(scroll, "ExplanationCard", 10)
		expCard.BackgroundColor3 = if lastIsCorrect then Colors.OkBg else Colors.ErrBg

		local resTitle = makeSectionTitle(
			expCard,
			if lastIsCorrect
				then "Jawabanmu Benar! Hebat!"
				else "Belum Tepat — Yuk Pelajari Pembahasannya:",
			1
		)
		resTitle.TextColor3 = if lastIsCorrect then Colors.OkText else Colors.ErrText

		local expText = Instance.new("TextLabel")
		expText.LayoutOrder = 2
		expText.Size = UDim2.fromScale(1, 0)
		expText.AutomaticSize = Enum.AutomaticSize.Y
		expText.BackgroundTransparency = 1
		expText.Font = Enum.Font.Gotham
		expText.TextSize = 13
		expText.TextColor3 = Colors.Text
		expText.TextXAlignment = Enum.TextXAlignment.Left
		expText.TextWrapped = true
		expText.Text = if lastExplanation ~= ""
			then lastExplanation
			else "Terus berlatih untuk memperkuat pemahamanmu!"
		expText.Parent = expCard

		local nextBtn = Instance.new("TextButton")
		nextBtn.Name = "NextQuestionButton"
		nextBtn.LayoutOrder = 11
		nextBtn.Size = UDim2.new(1, 0, 0, BUTTON_MIN_HEIGHT + 2)
		nextBtn.BackgroundColor3 = Colors.Indigo
		nextBtn.Font = Enum.Font.GothamBold
		nextBtn.TextSize = 15
		nextBtn.TextColor3 = Colors.White
		nextBtn.Text = if lastCompleted then "Lihat Ringkasan" else "Soal Berikutnya"
		nextBtn.AutoButtonColor = true
		nextBtn.Parent = scroll
		addCorner(nextBtn, 10)

		trackViewConn(nextBtn.Activated:Connect(function()
			handleNextQuestion()
		end))
	end
end

local function renderSummaryView(scroll: ScrollingFrame): ()
	local sum = sessionSummary
	local correctCount = if sum ~= nil then sum.correctCount else 0
	local totalCount = if sum ~= nil then sum.totalCount else #activeQuestions
	local acc = if sum ~= nil then sum.accuracy else 0
	local pct = math.clamp(math.floor(acc * 100 + 0.5), 0, 100)
	local coinsAwarded = if sum ~= nil then sum.coinsAwarded else 0
	local xpAwarded = if sum ~= nil then sum.xpAwarded else 0
	local modeText = MODE_LABELS[if sum ~= nil then sum.mode else selectedMode] or "Seimbang"
	local subjText = subjectLabelByCode[selectedSubject] or selectedSubject

	local heroCard = makeCard(scroll, "SummaryHeroCard", 1)
	makeSectionTitle(heroCard, "Sesi Latihan Selesai!", 1)

	local scoreLbl = Instance.new("TextLabel")
	scoreLbl.LayoutOrder = 2
	scoreLbl.Size = UDim2.fromScale(1, 0)
	scoreLbl.AutomaticSize = Enum.AutomaticSize.Y
	scoreLbl.BackgroundTransparency = 1
	scoreLbl.Font = Enum.Font.GothamBold
	scoreLbl.TextSize = 36
	scoreLbl.TextColor3 = getMasteryBarColor(acc)
	scoreLbl.TextXAlignment = Enum.TextXAlignment.Left
	scoreLbl.Text = string.format("%d%%", pct)
	scoreLbl.Parent = heroCard

	local detailLbl = Instance.new("TextLabel")
	detailLbl.LayoutOrder = 3
	detailLbl.Size = UDim2.fromScale(1, 0)
	detailLbl.AutomaticSize = Enum.AutomaticSize.Y
	detailLbl.BackgroundTransparency = 1
	detailLbl.Font = Enum.Font.GothamMedium
	detailLbl.TextSize = 14
	detailLbl.TextColor3 = Colors.Text
	detailLbl.TextXAlignment = Enum.TextXAlignment.Left
	detailLbl.TextWrapped = true
	detailLbl.Text = string.format(
		"Benar %d dari %d soal • Kelas %d • %s • Mode %s",
		correctCount,
		totalCount,
		selectedGrade,
		subjText,
		modeText
	)
	detailLbl.Parent = heroCard

	local rewardRow = Instance.new("Frame")
	rewardRow.LayoutOrder = 4
	rewardRow.Size = UDim2.fromScale(1, 0)
	rewardRow.AutomaticSize = Enum.AutomaticSize.Y
	rewardRow.BackgroundTransparency = 1
	rewardRow.Parent = heroCard

	local rewardLayout = Instance.new("UIListLayout")
	rewardLayout.FillDirection = Enum.FillDirection.Horizontal
	rewardLayout.Wraps = true
	rewardLayout.Padding = UDim.new(0, 8)
	rewardLayout.Parent = rewardRow

	makeChip(rewardRow, string.format("+%d Koin", coinsAwarded), Colors.GoldBg, Colors.GoldText, 1)
	makeChip(rewardRow, string.format("+%d XP", xpAwarded), Colors.InfoBg, Colors.InfoText, 2)

	local actions = Instance.new("Frame")
	actions.LayoutOrder = 2
	actions.Size = UDim2.new(1, 0, 0, BUTTON_MIN_HEIGHT + 2)
	actions.BackgroundTransparency = 1
	actions.Parent = scroll

	local actLayout = Instance.new("UIListLayout")
	actLayout.FillDirection = Enum.FillDirection.Horizontal
	actLayout.HorizontalFlex = Enum.UIFlexAlignment.Fill
	actLayout.Padding = UDim.new(0, 10)
	actLayout.Parent = actions

	local retryBtn = Instance.new("TextButton")
	retryBtn.Name = "RetryButton"
	retryBtn.Size = UDim2.fromScale(0.48, 1)
	retryBtn.BackgroundColor3 = Colors.Primary
	retryBtn.Font = Enum.Font.GothamBold
	retryBtn.TextSize = 14
	retryBtn.TextColor3 = Colors.White
	retryBtn.Text = "Latihan Lagi"
	retryBtn.AutoButtonColor = true
	retryBtn.Parent = actions
	addCorner(retryBtn, 10)

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "DoneCloseButton"
	closeBtn.Size = UDim2.fromScale(0.48, 1)
	closeBtn.BackgroundColor3 = Colors.White
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 14
	closeBtn.TextColor3 = Colors.Text
	closeBtn.Text = "Tutup"
	closeBtn.AutoButtonColor = true
	closeBtn.Parent = actions
	addCorner(closeBtn, 10)
	addStroke(closeBtn, Colors.CardBorder, 1, 0)

	trackViewConn(retryBtn.Activated:Connect(function()
		viewMode = "setup"
		setStatus("", "info")
		renderView()
		task.spawn(fetchStats)
	end))
	trackViewConn(closeBtn.Activated:Connect(function()
		AdaptivePracticeUI.close()
	end))
end

renderView = function()
	local scroll = contentScroll
	if not scroll then
		return
	end
	clearContent()
	if viewMode == "setup" then
		renderSetupView(scroll)
	elseif viewMode == "quiz" then
		renderQuizView(scroll)
	else
		renderSummaryView(scroll)
	end
	scroll.CanvasPosition = Vector2.zero
end

local function buildGui(): ScreenGui
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild(GUI_NAME)
	if existing and existing:IsA("ScreenGui") then
		existing:Destroy()
	end

	local screenGui = Instance.new("ScreenGui")
	screenGui.Name = GUI_NAME
	screenGui.ResetOnSpawn = false
	screenGui.DisplayOrder = 23
	screenGui.IgnoreGuiInset = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	if showToggleButton then
		local toggleBtn = Instance.new("TextButton")
		toggleBtn.Name = "AdaptiveToggleButton"
		toggleBtn.Position = UDim2.fromScale(0.02, 0.20)
		toggleBtn.Size = UDim2.fromOffset(128, BUTTON_MIN_HEIGHT)
		toggleBtn.BackgroundColor3 = Colors.Primary
		toggleBtn.Font = Enum.Font.GothamBold
		toggleBtn.TextSize = 13
		toggleBtn.TextColor3 = Colors.White
		toggleBtn.Text = "Latihan Adaptif"
		toggleBtn.AutoButtonColor = true
		toggleBtn.Parent = screenGui
		addCorner(toggleBtn, 10)
		addStroke(toggleBtn, Colors.PrimaryLight, 1.5, 0.25)

		trackConn(toggleBtn.Activated:Connect(function()
			AdaptivePracticeUI.toggle()
		end))
	end

	local modalBackdrop = Instance.new("TextButton")
	modalBackdrop.Name = "Backdrop"
	modalBackdrop.Size = UDim2.fromScale(1, 1)
	modalBackdrop.BackgroundColor3 = Colors.Backdrop
	modalBackdrop.BackgroundTransparency = 0.45
	modalBackdrop.BorderSizePixel = 0
	modalBackdrop.Text = ""
	modalBackdrop.AutoButtonColor = false
	modalBackdrop.Visible = false
	modalBackdrop.Parent = screenGui

	trackConn(modalBackdrop.Activated:Connect(function()
		AdaptivePracticeUI.close()
	end))

	local panel = Instance.new("Frame")
	panel.Name = "ModalPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.5)
	panel.Size = UDim2.fromScale(0.92, 0.88)
	panel.BackgroundColor3 = Colors.SurfaceSoft
	panel.BorderSizePixel = 0
	panel.ClipsDescendants = true
	panel.Active = true
	panel.Parent = modalBackdrop
	addCorner(panel, 16)
	addStroke(panel, Colors.CardBorder, 1.5, 0.1)

	local constraint = Instance.new("UISizeConstraint")
	constraint.MinSize = Vector2.new(300, 290)
	constraint.MaxSize = Vector2.new(680, 620)
	constraint.Parent = panel

	-- Header
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 74)
	header.BackgroundColor3 = Colors.IndigoDark
	header.BorderSizePixel = 0
	header.Parent = panel
	addPadding(header, 10, 10, 16, 12)

	local titleLbl = Instance.new("TextLabel")
	titleLbl.Name = "Title"
	titleLbl.Size = UDim2.new(1, -56, 0, 26)
	titleLbl.BackgroundTransparency = 1
	titleLbl.Font = Enum.Font.GothamBold
	titleLbl.TextSize = 18
	titleLbl.TextColor3 = Colors.White
	titleLbl.TextXAlignment = Enum.TextXAlignment.Left
	titleLbl.Text = "Latihan Adaptif"
	titleLbl.Parent = header

	local subLbl = Instance.new("TextLabel")
	subLbl.Position = UDim2.fromOffset(0, 28)
	subLbl.Size = UDim2.new(1, -56, 0, 22)
	subLbl.BackgroundTransparency = 1
	subLbl.Font = Enum.Font.Gotham
	subLbl.TextSize = 12
	subLbl.TextColor3 = Colors.PrimaryLight
	subLbl.TextXAlignment = Enum.TextXAlignment.Left
	subLbl.Text = "Soal otomatis menyesuaikan kemampuanmu"
	subLbl.Parent = header

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.fromScale(1, 0.5)
	closeBtn.Size = UDim2.fromOffset(BUTTON_MIN_HEIGHT, BUTTON_MIN_HEIGHT)
	closeBtn.BackgroundColor3 = Colors.White
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 18
	closeBtn.TextColor3 = Colors.Danger
	closeBtn.Text = "X"
	closeBtn.AutoButtonColor = true
	closeBtn.Parent = header
	addCorner(closeBtn, 10)

	trackConn(closeBtn.Activated:Connect(function()
		AdaptivePracticeUI.close()
	end))

	-- Body
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Position = UDim2.fromOffset(0, 74)
	body.Size = UDim2.new(1, 0, 1, -74)
	body.BackgroundTransparency = 1
	body.Parent = panel
	addPadding(body, 12, 12, 14, 14)

	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.FillDirection = Enum.FillDirection.Vertical
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Padding = UDim.new(0, 10)
	bodyLayout.Parent = body

	local banner = Instance.new("TextLabel")
	banner.Name = "StatusBanner"
	banner.LayoutOrder = 1
	banner.Size = UDim2.fromScale(1, 0)
	banner.AutomaticSize = Enum.AutomaticSize.Y
	banner.BackgroundColor3 = Colors.InfoBg
	banner.Font = Enum.Font.GothamMedium
	banner.TextSize = 13
	banner.TextColor3 = Colors.InfoText
	banner.TextWrapped = true
	banner.Visible = false
	banner.Parent = body
	addCorner(banner, 8)
	addPadding(banner, 8, 8, 12, 12)

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ContentScroll"
	scroll.LayoutOrder = 2
	scroll.Size = UDim2.fromScale(1, 0.85)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroll.ScrollBarThickness = 6
	scroll.ScrollBarImageColor3 = Colors.Muted
	scroll.Parent = body
	addPadding(scroll, 2, 8, 2, 8)

	local flex = Instance.new("UIFlexItem")
	flex.FlexMode = Enum.UIFlexMode.Fill
	flex.Parent = scroll

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 10)
	listLayout.Parent = scroll

	trackConn(
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed then
				return
			end
			if isOpen and input.KeyCode == Enum.KeyCode.Escape then
				AdaptivePracticeUI.close()
			end
		end)
	)

	trackConn(screenGui.Destroying:Connect(function()
		clearAllConnections()
		gui = nil
		backdrop = nil
		statusBanner = nil
		contentScroll = nil
		isOpen = false
		isBusy = false
		initialized = false
	end))

	backdrop = modalBackdrop
	statusBanner = banner
	contentScroll = scroll

	return screenGui
end

function AdaptivePracticeUI.init(remotes: any, opts: any?): ()
	remotesRef = remotes
	if type(opts) == "table" then
		if type(opts.showToggleButton) == "boolean" then
			showToggleButton = opts.showToggleButton
		end
		if
			type(opts.grade) == "number"
			and opts.grade >= Config.MIN_GRADE
			and opts.grade <= Config.MAX_GRADE
		then
			selectedGrade = math.floor(opts.grade)
		end
		if type(opts.subject) == "string" and subjectLabelByCode[opts.subject] ~= nil then
			selectedSubject = opts.subject
		end
	end
	if initialized and gui and gui.Parent then
		return
	end
	initialized = true
	gui = buildGui()
end

function AdaptivePracticeUI.open(): ()
	if not initialized or not gui or not gui.Parent then
		AdaptivePracticeUI.init(remotesRef, nil)
	end
	isOpen = true
	if backdrop then
		backdrop.Visible = true
	end
	if viewMode == "summary" then
		viewMode = "setup"
	end
	setStatus("", "info")
	renderView()
	if viewMode == "setup" then
		task.spawn(fetchStats)
	end
end

function AdaptivePracticeUI.close(): ()
	isOpen = false
	if backdrop then
		backdrop.Visible = false
	end
	setStatus("", "info")
end

function AdaptivePracticeUI.toggle(): ()
	if isOpen then
		AdaptivePracticeUI.close()
	else
		AdaptivePracticeUI.open()
	end
end

return AdaptivePracticeUI
