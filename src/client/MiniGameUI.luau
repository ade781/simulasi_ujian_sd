--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local Types = require(Shared:WaitForChild("Types"))

local CompetitionUIHelpers = require(script.Parent:WaitForChild("CompetitionUIHelpers"))
local RemoteInvokeHelper = require(script.Parent:WaitForChild("RemoteInvokeHelper"))

export type InitOptions = {
	playSfx: ((key: string) -> ())?,
	onSfx: ((key: string) -> ())?,
	onClose: (() -> ())?,
}

type ViewMode = "picker" | "play" | "summary"

type SummaryInfo = {
	gameId: Types.MiniGameId,
	grade: number,
	score: number,
	correctCount: number,
	totalQuestions: number,
	maxCombo: number,
	coinsEarned: number,
	xpEarned: number,
	clubPointsEarned: number,
	capReached: boolean,
}

local GUI_NAME = "MiniGameUIGui"
local DISPLAY_ORDER = 26
local MIN_TOUCH = 44
local INVOKE_TIMEOUT = 10
local OPTION_LETTERS = table.freeze({ "A", "B", "C", "D" })

local Colors = CompetitionUIHelpers.Colors
local UIv5 = SchoolPalette.UIv5
local addCorner = CompetitionUIHelpers.addCorner
local addStroke = CompetitionUIHelpers.addStroke
local addPadding = CompetitionUIHelpers.addPadding
local clearGuiChildren = CompetitionUIHelpers.clearGuiChildren
local createCard = CompetitionUIHelpers.createCard
local createButton = CompetitionUIHelpers.createButton
local createLabel = CompetitionUIHelpers.createLabel
local createModalShell = CompetitionUIHelpers.createModalShell
local createProgressBar = CompetitionUIHelpers.createProgressBar
local setProgressBar = CompetitionUIHelpers.setProgressBar

local GAME_COLORS: { [string]: Color3 } = table.freeze({
	aksara_jawa = UIv5.ClubSeni,
	math_sprint = UIv5.ClubSains,
	ipas_chain = UIv5.GotongGreen,
	bind_spell = UIv5.ClubOlahraga,
})

local STATUS_STYLES = table.freeze({
	info = { bg = Color3.fromRGB(224, 231, 255), fg = Color3.fromRGB(49, 46, 129) },
	ok = { bg = Color3.fromRGB(209, 250, 229), fg = Color3.fromRGB(6, 95, 70) },
	err = { bg = Color3.fromRGB(254, 226, 226), fg = Color3.fromRGB(153, 27, 27) },
	warn = { bg = Color3.fromRGB(254, 243, 199), fg = Color3.fromRGB(146, 64, 14) },
})

local GAME_DEFS = Config.MINIGAME_CONFIG.games
local GAME_BY_ID: { [string]: any } = {}
for _, def in ipairs(GAME_DEFS) do
	GAME_BY_ID[def.id] = def
end

local MiniGameUI = {}

local initialized = false
local panelOpen = false
local isBusy = false
local viewMode: ViewMode = "picker"
local remotesRef: any = nil
local sfxHook: ((key: string) -> ())? = nil
local onCloseHook: (() -> ())? = nil

local selectedGrade = 4
local highlightedGameId: string? = nil
local statsMap: { [string]: Types.MiniGameStatsEntry } = {}

local sessionId: string? = nil
local activeGameId: Types.MiniGameId = "aksara_jawa"
local activeGrade = 4
local questionIndex = 1
local totalQuestions = Config.MINIGAME_CONFIG.questionsPerSession
local currentScore = 0
local currentCombo = 0
local maxCombo = 0
local correctCount = 0
local currentQuestion: Types.MiniGameQuestionClient? = nil
local nextQuestion: Types.MiniGameQuestionClient? = nil

local submitted = false
local selectedOptionIdx: number? = nil
local postSubmitCorrectIdx: number? = nil
local lastIsCorrect = false
local lastExplanation = ""
local sessionFinished = false
local summaryInfo: SummaryInfo? = nil

local screenGui: ScreenGui? = nil
local shell: CompetitionUIHelpers.ModalShell? = nil
local scrollFrame: ScrollingFrame? = nil
local statusBanner: TextLabel? = nil
local contentFrame: Frame? = nil
local connections: { RBXScriptConnection } = {}

local function playSfx(key: string): ()
	if sfxHook ~= nil then
		pcall(sfxHook, key)
	end
end

local function gameColor(gameId: string?): Color3
	if gameId ~= nil and GAME_COLORS[gameId] ~= nil then
		return GAME_COLORS[gameId]
	end
	return Colors.PrimaryIndigo
end

local function gameName(gameId: string?): string
	if gameId ~= nil and GAME_BY_ID[gameId] ~= nil then
		return GAME_BY_ID[gameId].name
	end
	return "Mini-Game"
end

local function setStatus(msg: string, kind: "info" | "ok" | "err" | "warn"): ()
	local banner = statusBanner
	if banner == nil then
		return
	end
	if msg == "" then
		banner.Visible = false
		return
	end
	local st = STATUS_STYLES[kind]
	banner.BackgroundColor3 = st.bg
	banner.TextColor3 = st.fg
	banner.Text = msg
	banner.Visible = true
end

local function addVList(parent: Instance, gap: number): UIListLayout
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, gap)
	layout.Parent = parent
	return layout
end

local function makeAutoCard(
	parent: Instance,
	name: string,
	order: number,
	bgColor: Color3,
	borderColor: Color3,
	strokeThick: number?
): Frame
	local card = createCard(parent, name, bgColor, borderColor, 12, strokeThick or 1.2)
	card.LayoutOrder = order
	card.Size = UDim2.fromScale(1, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	addPadding(card, 10, 12, 10, 12)
	return card
end

local function numField(tbl: any, ...: string): number?
	if type(tbl) ~= "table" then
		return nil
	end
	for _, key in ipairs({ ... }) do
		local val = tbl[key]
		if type(val) == "number" then
			return val
		end
	end
	return nil
end

local function parseStats(raw: any): { [string]: Types.MiniGameStatsEntry }?
	if type(raw) ~= "table" then
		return nil
	end
	local src = if type(raw.stats) == "table" then raw.stats else raw
	local out: { [string]: Types.MiniGameStatsEntry } = {}
	for _, def in ipairs(GAME_DEFS) do
		local entry = src[def.id]
		if type(entry) == "table" then
			out[def.id] = {
				bestScore = if type(entry.bestScore) == "number" then entry.bestScore else 0,
				plays = if type(entry.plays) == "number" then entry.plays else 0,
				lastPlayedDay = if type(entry.lastPlayedDay) == "string"
					then entry.lastPlayedDay
					else "",
				rewardsToday = if type(entry.rewardsToday) == "number"
					then entry.rewardsToday
					else 0,
			}
		end
	end
	return out
end

local function parseQuestion(raw: any): Types.MiniGameQuestionClient?
	if type(raw) ~= "table" or type(raw.prompt) ~= "string" then
		return nil
	end
	if type(raw.options) ~= "table" or #raw.options == 0 then
		return nil
	end
	local opts: { string } = {}
	for _, opt in ipairs(raw.options) do
		table.insert(opts, tostring(opt))
	end
	local gid: Types.MiniGameId = activeGameId
	if type(raw.gameId) == "string" and GAME_BY_ID[raw.gameId] ~= nil then
		gid = raw.gameId :: Types.MiniGameId
	end
	local hintStr: string? = if type(raw.hint) == "string" and raw.hint ~= ""
		then raw.hint
		else nil
	return {
		id = if type(raw.id) == "string" then raw.id else "",
		gameId = gid,
		prompt = raw.prompt,
		options = opts,
		grade = if type(raw.grade) == "number" then raw.grade else activeGrade,
		hint = hintStr,
	}
end

local function extractSummary(res: any): SummaryInfo
	local src = if type(res.summary) == "table"
		then res.summary
		elseif type(res.rewards) == "table" then res.rewards
		else res
	local coins = numField(src, "coinsEarned", "coinsAwarded", "rewardCoins", "coins")
		or numField(res, "coinsEarned", "coinsAwarded", "rewardCoins", "coins")
		or 0
	local xp = numField(src, "xpEarned", "xpAwarded", "rewardXp", "xp")
		or numField(res, "xpEarned", "xpAwarded", "rewardXp", "xp")
		or 0
	local clubPts = numField(
		src,
		"clubPointsEarned",
		"clubPointsAwarded",
		"clubPoints",
		"rewardClubPoints"
	)
		or numField(res, "clubPointsEarned", "clubPointsAwarded", "clubPoints")
		or 0
	local finalCorrect = numField(src, "correctCount") or correctCount
	local finalTotal = numField(src, "totalQuestions", "totalCount") or totalQuestions
	local finalScore = numField(src, "score", "totalScore") or currentScore
	local finalMaxCombo = numField(src, "maxCombo") or maxCombo
	local capFlag = (
		type(src) == "table"
		and (src.capReached == true or src.rewardEligible == false)
	)
		or res.capReached == true
		or res.dailyCapReached == true
		or res.rewardEligible == false

	return {
		gameId = activeGameId,
		grade = activeGrade,
		score = finalScore,
		correctCount = finalCorrect,
		totalQuestions = finalTotal,
		maxCombo = finalMaxCombo,
		coinsEarned = math.max(0, math.floor(coins)),
		xpEarned = math.max(0, math.floor(xp)),
		clubPointsEarned = math.max(0, math.floor(clubPts)),
		capReached = capFlag,
	}
end

local renderView: () -> ()
local refreshStats: () -> ()

local function startGame(gameId: Types.MiniGameId, grade: number): ()
	if isBusy then
		return
	end
	local rf = if remotesRef ~= nil then remotesRef.MiniGameStart else nil
	if rf == nil then
		setStatus("Layanan mini-game belum tersedia.", "err")
		return
	end

	playSfx("click")
	isBusy = true
	setStatus("Memulai " .. gameName(gameId) .. "...", "info")

	local ok, res = RemoteInvokeHelper.invokeWithTimeout(rf, INVOKE_TIMEOUT, gameId, grade)
	isBusy = false

	if not ok then
		local errMsg = if res == "timeout"
			then "Koneksi ke server melebihi batas waktu. Coba lagi."
			else "Gagal memulai mini-game."
		setStatus(errMsg, "err")
		return
	end

	if type(res) ~= "table" or res.ok ~= true then
		local msg = if type(res) == "table" and type(res.message) == "string"
			then res.message
			else "Mini-game belum bisa dimulai. Tunggu sebentar."
		playSfx("wrong")
		setStatus(msg, "warn")
		return
	end

	local sess = if type(res.session) == "table" then res.session else res
	local rawQuestion = res.question
	local q = parseQuestion(rawQuestion)
	local sId = if type(sess.sessionId) == "string" then sess.sessionId else nil
	if sId == nil or sId == "" or q == nil then
		setStatus("Data soal mini-game tidak valid.", "err")
		return
	end

	sessionId = sId
	activeGameId = gameId
	activeGrade = grade
	questionIndex = numField(sess, "questionIndex") or 1
	totalQuestions = numField(sess, "totalQuestions")
		or Config.MINIGAME_CONFIG.questionsPerSession
	currentScore = numField(sess, "score") or 0
	currentCombo = numField(sess, "combo") or 0
	maxCombo = currentCombo
	correctCount = 0
	currentQuestion = q
	nextQuestion = nil
	submitted = false
	selectedOptionIdx = nil
	postSubmitCorrectIdx = nil
	lastIsCorrect = false
	lastExplanation = ""
	sessionFinished = false
	summaryInfo = nil
	viewMode = "play"
	setStatus("", "info")

	local scroller = scrollFrame
	if scroller ~= nil then
		scroller.CanvasPosition = Vector2.zero
	end
	renderView()
end

local function submitAnswer(optionIdx: number): ()
	if isBusy or submitted then
		return
	end
	local sId = sessionId
	if sId == nil or currentQuestion == nil then
		return
	end
	local rf = if remotesRef ~= nil then remotesRef.MiniGameSubmit else nil
	if rf == nil then
		setStatus("Layanan jawaban mini-game belum tersedia.", "err")
		return
	end

	isBusy = true
	selectedOptionIdx = optionIdx
	setStatus("Memeriksa jawaban...", "info")

	local ok, res = RemoteInvokeHelper.invokeWithTimeout(rf, INVOKE_TIMEOUT, sId, optionIdx)
	isBusy = false

	if not ok or type(res) ~= "table" or res.ok ~= true then
		selectedOptionIdx = nil
		local msg = if res == "timeout"
			then "Koneksi ke server melebihi batas waktu. Coba lagi."
			elseif type(res) == "table" and type(res.message) == "string" then res.message
			else "Gagal mengirim jawaban. Coba lagi."
		setStatus(msg, "err")
		return
	end

	-- Post-submit only: read authoritative correctIndex solely from submit response.
	submitted = true
	lastIsCorrect = res.isCorrect == true
	postSubmitCorrectIdx = if type(res.correctIndex) == "number"
		then math.floor(res.correctIndex)
		else nil
	lastExplanation = if type(res.explanation) == "string" then res.explanation else ""

	local sess = if type(res.session) == "table" then res.session else res
	local srvScore = numField(sess, "score")
	local srvCombo = numField(sess, "combo")
	if srvScore ~= nil then
		currentScore = srvScore
	end
	if srvCombo ~= nil then
		currentCombo = srvCombo
	elseif lastIsCorrect then
		currentCombo += 1
	else
		currentCombo = 0
	end
	if currentCombo > maxCombo then
		maxCombo = currentCombo
	end
	if lastIsCorrect then
		correctCount += 1
		if currentCombo >= 2 then
			playSfx("minigame_combo")
		else
			playSfx("correct")
		end
	else
		playSfx("wrong")
	end

	nextQuestion = parseQuestion(res.nextQuestion)
	sessionFinished = res.completed == true or res.finished == true or nextQuestion == nil
	if sessionFinished then
		summaryInfo = extractSummary(res)
	end

	setStatus("", "info")
	renderView()
end

local function handleNext(): ()
	playSfx("click")
	if sessionFinished or nextQuestion == nil then
		if summaryInfo == nil then
			summaryInfo = {
				gameId = activeGameId,
				grade = activeGrade,
				score = currentScore,
				correctCount = correctCount,
				totalQuestions = totalQuestions,
				maxCombo = maxCombo,
				coinsEarned = 0,
				xpEarned = 0,
				clubPointsEarned = 0,
				capReached = false,
			}
		end
		viewMode = "summary"
		playSfx("win")
		task.spawn(refreshStats)
		renderView()
		return
	end

	questionIndex += 1
	currentQuestion = nextQuestion
	nextQuestion = nil
	submitted = false
	selectedOptionIdx = nil
	postSubmitCorrectIdx = nil
	lastIsCorrect = false
	lastExplanation = ""
	local scroller = scrollFrame
	if scroller ~= nil then
		scroller.CanvasPosition = Vector2.zero
	end
	renderView()
end

local function returnToPicker(): ()
	playSfx("click")
	viewMode = "picker"
	sessionId = nil
	currentQuestion = nil
	nextQuestion = nil
	submitted = false
	selectedOptionIdx = nil
	postSubmitCorrectIdx = nil
	setStatus("", "info")
	renderView()
	task.spawn(refreshStats)
end

local function renderPicker(container: Frame): ()
	addVList(container, 10)

	local gradeCard = makeAutoCard(
		container,
		"GradeCard",
		1,
		Colors.White,
		Colors.CreamCardBorder,
		1.2
	)
	addVList(gradeCard, 8)

	local gradeLbl = createLabel(
		gradeCard,
		"Pilih Kelas",
		13,
		Colors.SlateText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	gradeLbl.LayoutOrder = 1
	gradeLbl.Size = UDim2.new(1, 0, 0, 18)

	local gradeRow = Instance.new("Frame")
	gradeRow.LayoutOrder = 2
	gradeRow.Size = UDim2.new(1, 0, 0, MIN_TOUCH)
	gradeRow.BackgroundTransparency = 1
	gradeRow.Parent = gradeCard

	local grid = Instance.new("UIGridLayout")
	grid.CellSize = UDim2.new(1 / 6, -5, 1, 0)
	grid.CellPadding = UDim2.fromOffset(6, 0)
	grid.SortOrder = Enum.SortOrder.LayoutOrder
	grid.Parent = gradeRow

	for g = Config.MIN_GRADE, Config.MAX_GRADE do
		local active = selectedGrade == g
		local gBtn = createButton(gradeRow, {
			name = "GradeBtn_" .. tostring(g),
			layoutOrder = g,
			bgColor = if active then Colors.PrimaryIndigo else Colors.SoftSurface,
			text = tostring(g),
			textColor = if active then Colors.White else Colors.SlateText,
			textSize = 14,
			cornerRadius = 10,
			strokeColor = if active then Colors.PrimaryIndigoDark else Colors.SoftBorder,
			strokeThickness = 1.2,
		})
		local chosen = g
		gBtn.Activated:Connect(function()
			if selectedGrade == chosen then
				return
			end
			playSfx("click")
			selectedGrade = chosen
			renderView()
		end)
	end

	local listTitle = createLabel(
		container,
		"Pilih Mini-Game",
		15,
		Colors.SlateText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	listTitle.LayoutOrder = 2
	listTitle.Size = UDim2.new(1, 0, 0, 22)

	local capPerGame = Config.MINIGAME_CONFIG.dailyRewardCapPerGame
	for idx, def in ipairs(GAME_DEFS) do
		local color = gameColor(def.id)
		local isHi = highlightedGameId == def.id
		local st = statsMap[def.id]
		local bestScore = if st ~= nil then st.bestScore else 0
		local plays = if st ~= nil then st.plays else 0
		local rewardsToday = if st ~= nil then st.rewardsToday else 0

		local card = makeAutoCard(
			container,
			"GameCard_" .. def.id,
			2 + idx,
			if isHi then Color3.fromRGB(255, 251, 235) else Colors.White,
			color,
			if isHi then 2.4 else 1.3
		)

		local strip = Instance.new("Frame")
		strip.Size = UDim2.new(0, 6, 1, 20)
		strip.Position = UDim2.new(0, -12, 0, -10)
		strip.BackgroundColor3 = color
		strip.BorderSizePixel = 0
		strip.Parent = card
		addCorner(strip, 3)

		local col = Instance.new("Frame")
		col.Position = UDim2.fromOffset(2, 0)
		col.Size = UDim2.new(1, -100, 0, 0)
		col.AutomaticSize = Enum.AutomaticSize.Y
		col.BackgroundTransparency = 1
		col.Parent = card
		addVList(col, 4)

		local titleLbl = createLabel(
			col,
			def.name,
			15,
			color,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		titleLbl.LayoutOrder = 1
		titleLbl.Size = UDim2.new(1, 0, 0, 20)
		titleLbl.TextTruncate = Enum.TextTruncate.AtEnd

		local descLbl = createLabel(
			col,
			def.description,
			12,
			Colors.SlateText,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Left
		)
		descLbl.LayoutOrder = 2
		descLbl.Size = UDim2.fromScale(1, 0)
		descLbl.AutomaticSize = Enum.AutomaticSize.Y
		descLbl.TextWrapped = true

		local statText = string.format(
			"Terbaik: %d  |  Main: %dx  |  Hadiah hari ini: %d/%d",
			bestScore,
			plays,
			rewardsToday,
			capPerGame
		)
		local statLbl = createLabel(
			col,
			statText,
			11,
			Colors.SlateMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Left
		)
		statLbl.LayoutOrder = 3
		statLbl.Size = UDim2.fromScale(1, 0)
		statLbl.AutomaticSize = Enum.AutomaticSize.Y
		statLbl.TextWrapped = true

		local playBtn = createButton(card, {
			name = "PlayBtn_" .. def.id,
			anchorPoint = Vector2.new(1, 0.5),
			position = UDim2.fromScale(1, 0.5),
			size = UDim2.fromOffset(86, MIN_TOUCH),
			bgColor = color,
			text = "Main",
			textColor = Colors.White,
			textSize = 14,
			cornerRadius = 10,
		})
		playBtn.Active = not isBusy
		playBtn.AutoButtonColor = not isBusy
		local targetGame = def.id :: Types.MiniGameId
		playBtn.Activated:Connect(function()
			startGame(targetGame, selectedGrade)
		end)
	end
end

local function renderPlay(container: Frame): ()
	local q = currentQuestion
	if q == nil then
		returnToPicker()
		return
	end

	addVList(container, 10)
	local accent = gameColor(activeGameId)

	local topBar = Instance.new("Frame")
	topBar.LayoutOrder = 1
	topBar.Size = UDim2.new(1, 0, 0, 28)
	topBar.BackgroundTransparency = 1
	topBar.Parent = container

	local progText = string.format(
		"%s  •  Soal %d / %d",
		gameName(activeGameId),
		math.min(questionIndex, totalQuestions),
		totalQuestions
	)
	local progLbl = createLabel(
		topBar,
		progText,
		13,
		accent,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	progLbl.Size = UDim2.new(0.62, 0, 1, 0)
	progLbl.TextTruncate = Enum.TextTruncate.AtEnd

	local comboBg = if currentCombo >= 2 then UIv5.ComboFire else Colors.SoftSurface
	local comboFg = if currentCombo >= 2 then Colors.White else Colors.SlateText
	local comboBadge = Instance.new("Frame")
	comboBadge.AnchorPoint = Vector2.new(1, 0.5)
	comboBadge.Position = UDim2.fromScale(1, 0.5)
	comboBadge.Size = UDim2.fromOffset(104, 26)
	comboBadge.BackgroundColor3 = comboBg
	comboBadge.BorderSizePixel = 0
	comboBadge.Parent = topBar
	addCorner(comboBadge, 999)

	local comboText = if currentCombo >= 2
		then string.format("COMBO x%d!", currentCombo)
		else string.format("Skor: %d", currentScore)
	local comboLbl = createLabel(
		comboBadge,
		comboText,
		12,
		comboFg,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	comboLbl.Size = UDim2.fromScale(1, 1)

	local ratio = if totalQuestions > 0 then questionIndex / totalQuestions else 0
	local progBar = createProgressBar(
		container,
		"QuestionProgressBar",
		UDim2.new(1, 0, 0, 8),
		nil,
		Colors.SoftBorder,
		accent,
		6,
		ratio
	)
	progBar.track.LayoutOrder = 2
	setProgressBar(progBar, ratio, accent)

	local qCard = makeAutoCard(container, "QuestionCard", 3, Colors.White, accent, 1.5)
	addVList(qCard, 8)

	local promptLbl = createLabel(
		qCard,
		q.prompt,
		16,
		Colors.SlateText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	promptLbl.LayoutOrder = 1
	promptLbl.Size = UDim2.fromScale(1, 0)
	promptLbl.AutomaticSize = Enum.AutomaticSize.Y
	promptLbl.TextWrapped = true

	if q.hint ~= nil and q.hint ~= "" then
		local hintBox = createCard(
			qCard,
			"HintBox",
			Color3.fromRGB(254, 249, 195),
			UIv5.SecretBorder,
			8,
			1
		)
		hintBox.LayoutOrder = 2
		hintBox.Size = UDim2.fromScale(1, 0)
		hintBox.AutomaticSize = Enum.AutomaticSize.Y
		addPadding(hintBox, 6, 10, 6, 10)

		local hintLbl = createLabel(
			hintBox,
			"Petunjuk: " .. q.hint,
			12,
			Color3.fromRGB(113, 63, 18),
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Left
		)
		hintLbl.Size = UDim2.fromScale(1, 0)
		hintLbl.AutomaticSize = Enum.AutomaticSize.Y
		hintLbl.TextWrapped = true
	end

	local optsWrap = Instance.new("Frame")
	optsWrap.LayoutOrder = 4
	optsWrap.Size = UDim2.fromScale(1, 0)
	optsWrap.AutomaticSize = Enum.AutomaticSize.Y
	optsWrap.BackgroundTransparency = 1
	optsWrap.Parent = container
	addVList(optsWrap, 8)

	for i, optText in ipairs(q.options) do
		local letter = OPTION_LETTERS[i] or tostring(i)
		local bg = Colors.White
		local border = Colors.SoftBorder
		local fg = Colors.SlateText

		if submitted then
			if postSubmitCorrectIdx == i - 1 then
				bg = UIv5.CorrectSoft
				border = Colors.EmeraldSuccessDark
				fg = Color3.fromRGB(6, 95, 70)
			elseif selectedOptionIdx == i - 1 and not lastIsCorrect then
				bg = UIv5.WrongSoft
				border = Colors.CrimsonDanger
				fg = Color3.fromRGB(153, 27, 27)
			end
		elseif selectedOptionIdx == i - 1 then
			bg = Colors.SoftSelected
			border = accent
		end

		local optBtn = createButton(optsWrap, {
			name = "OptionBtn_" .. tostring(i),
			layoutOrder = i,
			size = UDim2.new(1, 0, 0, 50),
			automaticSize = Enum.AutomaticSize.Y,
			bgColor = bg,
			text = "",
			textColor = fg,
			cornerRadius = 10,
			strokeColor = border,
			strokeThickness = 1.6,
		})
		optBtn.Active = not submitted and not isBusy
		optBtn.AutoButtonColor = not submitted and not isBusy
		addPadding(optBtn, 10, 12, 10, 12)

		local optLbl = createLabel(
			optBtn,
			string.format("%s.  %s", letter, optText),
			14,
			fg,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		optLbl.Size = UDim2.fromScale(1, 0)
		optLbl.AutomaticSize = Enum.AutomaticSize.Y
		optLbl.TextWrapped = true

		local chosenIdx = i - 1
		optBtn.Activated:Connect(function()
			submitAnswer(chosenIdx)
		end)
	end

	if submitted then
		local fbBg = if lastIsCorrect then UIv5.CorrectSoft else UIv5.WrongSoft
		local fbBorder = if lastIsCorrect then Colors.EmeraldSuccessDark else Colors.CrimsonDanger
		local fbTitleFg = if lastIsCorrect
			then Color3.fromRGB(6, 95, 70)
			else Color3.fromRGB(153, 27, 27)

		local fbCard = makeAutoCard(container, "FeedbackCard", 5, fbBg, fbBorder, 1.4)
		addVList(fbCard, 4)

		local headline = if lastIsCorrect
			then (if currentCombo >= 2
				then string.format("Benar! Combo x%d terus menyala!", currentCombo)
				else "Benar! Jawabanmu tepat.")
			else "Kurang tepat. Yuk lihat pembahasannya!"
		local fbTitle = createLabel(
			fbCard,
			headline,
			14,
			fbTitleFg,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		fbTitle.LayoutOrder = 1
		fbTitle.Size = UDim2.fromScale(1, 0)
		fbTitle.AutomaticSize = Enum.AutomaticSize.Y
		fbTitle.TextWrapped = true

		if lastExplanation ~= "" then
			local expLbl = createLabel(
				fbCard,
				lastExplanation,
				12,
				Colors.SlateText,
				Enum.Font.GothamMedium,
				Enum.TextXAlignment.Left
			)
			expLbl.LayoutOrder = 2
			expLbl.Size = UDim2.fromScale(1, 0)
			expLbl.AutomaticSize = Enum.AutomaticSize.Y
			expLbl.TextWrapped = true
		end

		local nextBtn = createButton(container, {
			name = "NextQuestionBtn",
			layoutOrder = 6,
			size = UDim2.new(1, 0, 0, 48),
			bgColor = Colors.EmeraldSuccessDark,
			text = if sessionFinished then "Lihat Ringkasan" else "Soal Berikutnya",
			textColor = Colors.White,
			textSize = 15,
			cornerRadius = 10,
		})
		nextBtn.Activated:Connect(handleNext)
	end

	local exitBtn = createButton(container, {
		name = "ExitQuizBtn",
		layoutOrder = 7,
		size = UDim2.new(1, 0, 0, MIN_TOUCH),
		bgColor = Colors.SoftSurface,
		text = "Kembali ke Daftar Game",
		textColor = Colors.SlateMuted,
		textSize = 13,
		cornerRadius = 10,
		strokeColor = Colors.SoftBorder,
		strokeThickness = 1,
	})
	exitBtn.Activated:Connect(returnToPicker)
end

local function renderSummary(container: Frame): ()
	local sum = summaryInfo
	if sum == nil then
		returnToPicker()
		return
	end

	addVList(container, 12)
	local accent = gameColor(sum.gameId)

	local card = makeAutoCard(container, "SummaryCard", 1, Colors.White, accent, 2)
	addVList(card, 10)

	local titleLbl = createLabel(
		card,
		"Sesi Selesai!",
		20,
		accent,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	titleLbl.LayoutOrder = 1
	titleLbl.Size = UDim2.new(1, 0, 0, 28)

	local subLbl = createLabel(
		card,
		string.format("%s  •  Kelas %d", gameName(sum.gameId), sum.grade),
		13,
		Colors.SlateMuted,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Center
	)
	subLbl.LayoutOrder = 2
	subLbl.Size = UDim2.new(1, 0, 0, 18)

	local scoreLbl = createLabel(
		card,
		string.format(
			"Benar: %d / %d  |  Skor: %d  |  Combo Maks: x%d",
			sum.correctCount,
			sum.totalQuestions,
			sum.score,
			sum.maxCombo
		),
		13,
		Colors.SlateText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	scoreLbl.LayoutOrder = 3
	scoreLbl.Size = UDim2.fromScale(1, 0)
	scoreLbl.AutomaticSize = Enum.AutomaticSize.Y
	scoreLbl.TextWrapped = true

	local rewardsRow = Instance.new("Frame")
	rewardsRow.LayoutOrder = 4
	rewardsRow.Size = UDim2.new(1, 0, 0, 62)
	rewardsRow.BackgroundTransparency = 1
	rewardsRow.Parent = card

	local rGrid = Instance.new("UIGridLayout")
	rGrid.CellSize = UDim2.new(1 / 3, -6, 1, 0)
	rGrid.CellPadding = UDim2.fromOffset(8, 0)
	rGrid.SortOrder = Enum.SortOrder.LayoutOrder
	rGrid.Parent = rewardsRow

	local rewardTiles = {
		{ label = "Koin", val = "+" .. tostring(sum.coinsEarned), fg = Colors.GoldTrophy },
		{ label = "XP", val = "+" .. tostring(sum.xpEarned), fg = Colors.PrimaryIndigo },
		{ label = "Poin Klub", val = "+" .. tostring(sum.clubPointsEarned), fg = accent },
	}
	for i, tile in ipairs(rewardTiles) do
		local box = createCard(
			rewardsRow,
			"RewardTile_" .. tostring(i),
			Colors.SoftSurface,
			Colors.SoftBorder,
			10,
			1
		)
		box.LayoutOrder = i
		local lbl = createLabel(
			box,
			string.format("%s\n%s", tile.label, tile.val),
			13,
			tile.fg,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		lbl.Size = UDim2.fromScale(1, 1)
	end

	if sum.capReached then
		local capLbl = createLabel(
			card,
			"Batas hadiah harian untuk game ini sudah tercapai. Latihan tetap terbuka!",
			11,
			STATUS_STYLES.warn.fg,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Center
		)
		capLbl.LayoutOrder = 5
		capLbl.Size = UDim2.fromScale(1, 0)
		capLbl.AutomaticSize = Enum.AutomaticSize.Y
		capLbl.TextWrapped = true
	end

	local replayBtn = createButton(container, {
		name = "ReplayBtn",
		layoutOrder = 2,
		size = UDim2.new(1, 0, 0, 48),
		bgColor = accent,
		text = "Main Lagi",
		textColor = Colors.White,
		textSize = 15,
		cornerRadius = 10,
	})
	replayBtn.Activated:Connect(function()
		startGame(sum.gameId, sum.grade)
	end)

	local backBtn = createButton(container, {
		name = "BackToPickerBtn",
		layoutOrder = 3,
		size = UDim2.new(1, 0, 0, MIN_TOUCH),
		bgColor = Colors.SoftSurface,
		text = "Pilih Mini-Game Lain",
		textColor = Colors.SlateText,
		textSize = 13,
		cornerRadius = 10,
		strokeColor = Colors.SoftBorder,
		strokeThickness = 1,
	})
	backBtn.Activated:Connect(returnToPicker)
end

renderView = function(): ()
	local container = contentFrame
	if container == nil then
		return
	end
	clearGuiChildren(container)
	if viewMode == "play" then
		renderPlay(container)
	elseif viewMode == "summary" then
		renderSummary(container)
	else
		renderPicker(container)
	end
end

refreshStats = function(): ()
	local rf = if remotesRef ~= nil then remotesRef.MiniGameGetStats else nil
	if rf == nil then
		return
	end
	local ok, res = RemoteInvokeHelper.invokeWithTimeout(rf, INVOKE_TIMEOUT)
	if ok then
		local parsed = parseStats(res)
		if parsed ~= nil then
			statsMap = parsed
			if panelOpen and viewMode == "picker" then
				renderView()
			end
		end
	end
end

local function buildGui(): ()
	local player = Players.LocalPlayer
	if player == nil then
		return
	end
	local playerGui = player:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild(GUI_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = DISPLAY_ORDER
	gui.Enabled = false
	gui.Parent = playerGui
	screenGui = gui

	local modalShell = createModalShell(gui, {
		title = "Mini-Game Edukasi",
		backdropName = "MiniGameBackdrop",
		cardName = "MiniGameCard",
		headerColor1 = Colors.PrimaryIndigo,
		headerColor2 = Colors.PrimaryTeal,
		cardSize = UDim2.fromScale(0.94, 0.88),
		maxSize = Vector2.new(580, 660),
		minSize = Vector2.new(300, 300),
		headerHeightScale = 0.10,
		closeText = "Tutup",
		bodyPadTop = 10,
		bodyPadRight = 10,
		bodyPadBottom = 10,
		bodyPadLeft = 10,
	})
	shell = modalShell

	-- Enforce >= 44px touch target on close button across all viewports.
	modalShell.closeButton.Size = UDim2.fromOffset(78, MIN_TOUCH)
	local headerConstraint = Instance.new("UISizeConstraint")
	headerConstraint.MinSize = Vector2.new(0, 56)
	headerConstraint.Parent = modalShell.header

	local banner = createLabel(
		modalShell.body,
		"",
		12,
		STATUS_STYLES.info.fg,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	banner.Name = "StatusBanner"
	banner.BackgroundTransparency = 0
	banner.BackgroundColor3 = STATUS_STYLES.info.bg
	banner.Size = UDim2.new(1, 0, 0, 34)
	banner.TextWrapped = true
	banner.Visible = false
	addCorner(banner, 8)
	addPadding(banner, 4, 8, 4, 8)
	statusBanner = banner

	local scroller = Instance.new("ScrollingFrame")
	scroller.Name = "MiniGameScroll"
	scroller.BackgroundTransparency = 1
	scroller.BorderSizePixel = 0
	scroller.Size = UDim2.new(1, 0, 1, -42)
	scroller.Position = UDim2.fromOffset(0, 42)
	scroller.ScrollBarThickness = 5
	scroller.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroller.Parent = modalShell.body
	addPadding(scroller, 2, 6, 12, 2)
	scrollFrame = scroller

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Size = UDim2.fromScale(1, 0)
	content.AutomaticSize = Enum.AutomaticSize.Y
	content.BackgroundTransparency = 1
	content.Parent = scroller
	contentFrame = content

	table.insert(
		connections,
		modalShell.closeButton.Activated:Connect(function()
			MiniGameUI.close()
		end)
	)
	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed or not panelOpen then
				return
			end
			if input.KeyCode == Enum.KeyCode.Escape then
				MiniGameUI.close()
			end
		end)
	)

	gui.Destroying:Connect(function()
		for _, conn in ipairs(connections) do
			if conn.Connected then
				conn:Disconnect()
			end
		end
		table.clear(connections)
		screenGui = nil
		shell = nil
		panelOpen = false
		initialized = false
	end)
end

function MiniGameUI.init(remotes: any, opts: InitOptions?): ()
	remotesRef = remotes
	if opts ~= nil then
		sfxHook = opts.playSfx or opts.onSfx
		onCloseHook = opts.onClose
	end
	if initialized then
		return
	end
	initialized = true
	buildGui()
	renderView()
end

function MiniGameUI.open(gameId: string?): ()
	if not initialized then
		return
	end
	highlightedGameId = if type(gameId) == "string" and GAME_BY_ID[gameId] ~= nil
		then gameId
		else nil
	viewMode = "picker"
	panelOpen = true
	setStatus("", "info")
	local gui = screenGui
	local modalShell = shell
	if gui ~= nil then
		gui.Enabled = true
	end
	if modalShell ~= nil then
		modalShell.backdrop.Visible = true
	end
	local scroller = scrollFrame
	if scroller ~= nil then
		scroller.CanvasPosition = Vector2.zero
	end
	playSfx("open")
	renderView()
	task.spawn(refreshStats)
end

function MiniGameUI.close(): ()
	if not panelOpen then
		return
	end
	panelOpen = false
	highlightedGameId = nil
	local gui = screenGui
	local modalShell = shell
	if modalShell ~= nil then
		modalShell.backdrop.Visible = false
	end
	if gui ~= nil then
		gui.Enabled = false
	end
	playSfx("close")
	if onCloseHook ~= nil then
		pcall(onCloseHook)
	end
end

function MiniGameUI.toggle(): ()
	if panelOpen then
		MiniGameUI.close()
	else
		MiniGameUI.open()
	end
end

function MiniGameUI.isOpen(): boolean
	return panelOpen
end

return MiniGameUI
