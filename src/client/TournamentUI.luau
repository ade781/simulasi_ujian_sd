--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SocialService = game:GetService("SocialService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local Types = require(Shared:WaitForChild("Types"))
local RemoteInvokeHelper = require(script.Parent:WaitForChild("RemoteInvokeHelper"))

type SfxCallback = (key: string) -> ()

type InitOptions = {
	onSfx: SfxCallback?,
}

local GUI_NAME = "TournamentUIGui"
local OPTION_LETTERS = table.freeze({ "A", "B", "C", "D" })
local DEFAULT_ROUND_SECONDS = 12
local LEADERBOARD_LIMIT = 10

local rawUi = (SchoolPalette :: any).UIv4
local Colors = table.freeze({
	PrimaryIndigo = if rawUi and rawUi.PrimaryIndigo
		then rawUi.PrimaryIndigo
		else Color3.fromRGB(67, 56, 202),
	PrimaryIndigoDark = if rawUi and rawUi.PrimaryIndigoDark
		then rawUi.PrimaryIndigoDark
		else Color3.fromRGB(49, 46, 129),
	PrimaryTeal = if rawUi and rawUi.PrimaryTeal
		then rawUi.PrimaryTeal
		else Color3.fromRGB(13, 148, 136),
	GoldTrophy = if rawUi and rawUi.GoldTrophy
		then rawUi.GoldTrophy
		else Color3.fromRGB(234, 179, 8),
	EmeraldSuccess = if rawUi and rawUi.EmeraldSuccess
		then rawUi.EmeraldSuccess
		else Color3.fromRGB(16, 185, 129),
	EmeraldSuccessDark = if rawUi and rawUi.EmeraldSuccessDark
		then rawUi.EmeraldSuccessDark
		else Color3.fromRGB(5, 150, 105),
	CrimsonDanger = if rawUi and rawUi.CrimsonDanger
		then rawUi.CrimsonDanger
		else Color3.fromRGB(220, 38, 38),
	CreamCard = if rawUi and rawUi.CreamCard
		then rawUi.CreamCard
		else Color3.fromRGB(252, 249, 242),
	CreamCardBorder = if rawUi and rawUi.CreamCardBorder
		then rawUi.CreamCardBorder
		else Color3.fromRGB(226, 218, 202),
	SlateMuted = if rawUi and rawUi.SlateMuted
		then rawUi.SlateMuted
		else Color3.fromRGB(100, 116, 139),
	SlateText = if rawUi and rawUi.SlateText
		then rawUi.SlateText
		else Color3.fromRGB(30, 41, 59),
	DarkBackdrop = if rawUi and rawUi.DarkBackdrop
		then rawUi.DarkBackdrop
		else Color3.fromRGB(15, 23, 42),
	White = Color3.fromRGB(255, 255, 255),
	SoftSurface = Color3.fromRGB(241, 245, 249),
	SoftBorder = Color3.fromRGB(203, 213, 225),
	SoftSelected = Color3.fromRGB(224, 231, 255),
	GoldSoft = Color3.fromRGB(254, 249, 195),
})

local SUBJECT_LABELS: { [string]: string } = {}
for _, def in ipairs(Config.SUBJECTS) do
	SUBJECT_LABELS[def.code] = def.label
end

local TournamentUI = {}

local remotesRef: any = nil
local onSfxHook: SfxCallback? = nil
local initialized = false
local isOpen = false
local isBusy = false
local activeTab: "turnamen" | "ranking" = "turnamen"

local currentState: Types.TournamentState? = nil
local answeredTournamentId = ""
local answeredRoundIndex = -1
local answerFeedback = ""
local answerFeedbackColor = Colors.SlateMuted
local actionMessage = ""
local activeTimerEndsAt = 0
local activeTimerTotal = DEFAULT_ROUND_SECONDS

local connections: { RBXScriptConnection } = {}
local timerConn: RBXScriptConnection? = nil

-- UI refs
local screenGui: ScreenGui? = nil
local backdropFrame: Frame? = nil
local tabTurnamenBtn: TextButton? = nil
local tabRankingBtn: TextButton? = nil
local turnamenView: Frame? = nil
local rankingView: Frame? = nil

local statusPillLabel: TextLabel? = nil
local metaInfoLabel: TextLabel? = nil
local timerLabel: TextLabel? = nil
local timerBarFill: Frame? = nil

local lobbySection: Frame? = nil
local lobbyDescLabel: TextLabel? = nil
local joinBtn: TextButton? = nil
local actionMsgLabel: TextLabel? = nil

local activeSection: Frame? = nil
local roundTitleLabel: TextLabel? = nil
local questionPromptLabel: TextLabel? = nil
local answerButtons: { TextButton } = {}
local answerLabels: { TextLabel } = {}
local answerFeedbackLabel: TextLabel? = nil

local standingsScroll: ScrollingFrame? = nil
local leaderboardScroll: ScrollingFrame? = nil
local leaderboardStatusLabel: TextLabel? = nil
local inviteNoticeLabel: TextLabel? = nil

local function playSfx(key: string): ()
	local cb = onSfxHook
	if type(cb) == "function" then
		pcall(cb, key)
	end
end

local function trackConn(conn: RBXScriptConnection): ()
	table.insert(connections, conn)
end

local function stopTimer(): ()
	if timerConn ~= nil then
		timerConn:Disconnect()
		timerConn = nil
	end
end

local function disconnectAll(): ()
	stopTimer()
	for _, conn in ipairs(connections) do
		conn:Disconnect()
	end
	table.clear(connections)
end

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
	stroke.Thickness = thickness or 1.2
	stroke.Parent = parent
	return stroke
end

local function addGradient(parent: GuiObject, c1: Color3, c2: Color3, rotation: number?): UIGradient
	local grad = Instance.new("UIGradient")
	grad.Color = ColorSequence.new(c1, c2)
	grad.Rotation = rotation or 90
	grad.Parent = parent
	return grad
end

local function addPadding(
	parent: GuiObject,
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

local function getLocalUserId(): number
	local lp = Players.LocalPlayer
	return if lp then lp.UserId else 0
end

local function getSubjectLabel(code: string?): string
	if code == nil or code == "" then
		return "Umum"
	end
	return SUBJECT_LABELS[code] or code
end

local function isJoined(state: Types.TournamentState): boolean
	local myId = getLocalUserId()
	for _, entry in ipairs(state.standings) do
		if entry.userId == myId then
			return true
		end
	end
	return false
end

local function setActionMessage(text: string, isError: boolean?): ()
	actionMessage = text
	if actionMsgLabel ~= nil then
		actionMsgLabel.Text = actionMessage
		actionMsgLabel.TextColor3 = if isError == true
			then Colors.CrimsonDanger
			else Colors.EmeraldSuccessDark
		actionMsgLabel.Visible = actionMessage ~= ""
	end
end

local function styleAnswerButtons(
	locked: boolean,
	selectedIdx: number?,
	isCorrect: boolean?
): ()
	for i = 1, 4 do
		local btn = answerButtons[i]
		local lbl = answerLabels[i]
		if btn == nil or lbl == nil then
			continue
		end
		btn.AutoButtonColor = not locked
		btn.Active = not locked
		local bg = Colors.White
		local fg = Colors.SlateText
		if selectedIdx == i then
			if isCorrect == true then
				bg = Colors.EmeraldSuccess
				fg = Colors.White
			elseif isCorrect == false then
				bg = Colors.CrimsonDanger
				fg = Colors.White
			else
				bg = Colors.SoftSelected
				fg = Colors.PrimaryIndigoDark
			end
		elseif locked then
			bg = Colors.SoftSurface
			fg = Colors.SlateMuted
		end
		btn.BackgroundColor3 = bg
		lbl.TextColor3 = fg
	end
end

local function clearList(container: GuiObject?): ()
	if container == nil then
		return
	end
	for _, child in ipairs(container:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end
end

local function renderStandings(standings: { Types.TournamentStanding }): ()
	local container = standingsScroll
	if container == nil then
		return
	end
	clearList(container)

	local myId = getLocalUserId()
	local maxRows = math.min(5, #standings)
	for i = 1, maxRows do
		local entry = standings[i]
		local row = Instance.new("Frame")
		row.Name = "Stand_" .. tostring(i)
		row.LayoutOrder = i
		row.Size = UDim2.new(1, 0, 0, 30)
		local isMe = entry.userId == myId
		row.BackgroundColor3 = if entry.rank == 1
			then Colors.GoldSoft
			elseif isMe then Colors.SoftSelected
			else Colors.White
		row.BorderSizePixel = 0
		row.Parent = container
		addCorner(row, 6)
		addStroke(row, if isMe then Colors.PrimaryIndigo else Colors.SoftBorder, 1)

		local rankLbl = Instance.new("TextLabel")
		rankLbl.BackgroundTransparency = 1
		rankLbl.Position = UDim2.fromScale(0.02, 0)
		rankLbl.Size = UDim2.fromScale(0.14, 1)
		rankLbl.Text = "#" .. tostring(entry.rank)
		rankLbl.TextColor3 = if entry.rank == 1 then Colors.PrimaryIndigoDark else Colors.SlateMuted
		rankLbl.TextSize = 12
		rankLbl.Font = Enum.Font.GothamBlack
		rankLbl.Parent = row

		local nameLbl = Instance.new("TextLabel")
		nameLbl.BackgroundTransparency = 1
		nameLbl.Position = UDim2.fromScale(0.16, 0)
		nameLbl.Size = UDim2.fromScale(0.56, 1)
		nameLbl.Text = entry.displayName .. (if isMe then " (Kamu)" else "")
		nameLbl.TextColor3 = Colors.SlateText
		nameLbl.TextSize = 12
		nameLbl.Font = if isMe then Enum.Font.GothamBold else Enum.Font.GothamMedium
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.Parent = row

		local scoreLbl = Instance.new("TextLabel")
		scoreLbl.AnchorPoint = Vector2.new(1, 0)
		scoreLbl.Position = UDim2.fromScale(0.97, 0)
		scoreLbl.Size = UDim2.fromScale(0.24, 1)
		scoreLbl.BackgroundTransparency = 1
		scoreLbl.Text = string.format("%d pt", entry.score)
		scoreLbl.TextColor3 = Colors.PrimaryIndigoDark
		scoreLbl.TextSize = 12
		scoreLbl.Font = Enum.Font.GothamBold
		scoreLbl.TextXAlignment = Enum.TextXAlignment.Right
		scoreLbl.Parent = row
	end

	if #standings == 0 then
		local empty = Instance.new("TextLabel")
		empty.Size = UDim2.new(1, 0, 0, 28)
		empty.BackgroundTransparency = 1
		empty.Text = "Belum ada peserta terdaftar."
		empty.TextColor3 = Colors.SlateMuted
		empty.TextSize = 12
		empty.Font = Enum.Font.GothamMedium
		empty.Parent = container
	end
end

local function updateTimerVisuals(): ()
	local now = os.time()
	local remaining = math.max(0, activeTimerEndsAt - now)
	local ratio = if activeTimerTotal > 0 then math.clamp(remaining / activeTimerTotal, 0, 1) else 0
	local secInt = math.ceil(remaining)

	if timerLabel ~= nil then
		if activeTimerEndsAt > now then
			timerLabel.Text = string.format("%dd", secInt)
			timerLabel.TextColor3 = if secInt <= 5
				then Colors.CrimsonDanger
				else Colors.SlateText
		else
			timerLabel.Text = "-"
			timerLabel.TextColor3 = Colors.SlateMuted
		end
	end
	if timerBarFill ~= nil then
		timerBarFill.Size = UDim2.fromScale(if activeTimerEndsAt > now then ratio else 0, 1)
		timerBarFill.BackgroundColor3 = if secInt <= 5 and activeTimerEndsAt > now
			then Colors.CrimsonDanger
			else Colors.PrimaryTeal
	end
end

local function ensureTimerRunning(): ()
	local state = currentState
	local needsTimer = false
	if isOpen and state ~= nil then
		if
			state.status == "lobby"
			or state.status == "countdown"
			or state.status == "playing"
		then
			needsTimer = state.roundEndsAt > os.time()
		end
	end

	if not needsTimer then
		stopTimer()
		return
	end
	if timerConn ~= nil then
		return
	end
	local accum = 0
	timerConn = RunService.Heartbeat:Connect(function(dt: number)
		accum += dt
		if accum < 0.1 then
			return
		end
		accum = 0
		updateTimerVisuals()
	end)
end

local function renderTournament(state: Types.TournamentState?): ()
	if state == nil then
		if statusPillLabel ~= nil then
			statusPillLabel.Text = "Menunggu Jadwal"
		end
		if metaInfoLabel ~= nil then
			metaInfoLabel.Text = "Turnamen kelas dibuka saat jam Istirahat."
		end
		if lobbySection ~= nil then
			lobbySection.Visible = true
		end
		if activeSection ~= nil then
			activeSection.Visible = false
		end
		if joinBtn ~= nil then
			joinBtn.Visible = false
		end
		if lobbyDescLabel ~= nil then
			lobbyDescLabel.Text = "Belum ada turnamen aktif saat ini. Cek kembali saat istirahat!"
		end
		renderStandings({})
		activeTimerEndsAt = 0
		updateTimerVisuals()
		ensureTimerRunning()
		return
	end

	local statusText = "Menunggu"
	if state.status == "lobby" then
		statusText = "Lobi Dibuka"
	elseif state.status == "countdown" then
		statusText = "Bersiap!"
	elseif state.status == "playing" then
		statusText = string.format("Ronde %d/%d", state.roundIndex, state.totalRounds)
	elseif state.status == "finished" then
		statusText = "Selesai"
	end

	if statusPillLabel ~= nil then
		statusPillLabel.Text = statusText
	end
	if metaInfoLabel ~= nil then
		metaInfoLabel.Text = string.format(
			"Kelas %d • %s • %d Peserta",
			state.grade,
			getSubjectLabel(state.subject),
			state.participantCount
		)
	end

	local joined = isJoined(state)

	if state.status == "playing" and state.currentQuestion ~= nil then
		local q = state.currentQuestion
		activeTimerEndsAt = state.roundEndsAt
		activeTimerTotal = if q.timeLimitSeconds > 0
			then q.timeLimitSeconds
			else DEFAULT_ROUND_SECONDS

		if lobbySection ~= nil then
			lobbySection.Visible = false
		end
		if activeSection ~= nil then
			activeSection.Visible = true
		end
		if roundTitleLabel ~= nil then
			roundTitleLabel.Text = string.format(
				"Ronde %d / %d • %s",
				state.roundIndex,
				state.totalRounds,
				q.topic
			)
		end
		if questionPromptLabel ~= nil then
			questionPromptLabel.Text = q.prompt
		end
		for i = 1, 4 do
			local lbl = answerLabels[i]
			if lbl ~= nil then
				lbl.Text = string.format("%s. %s", OPTION_LETTERS[i], q.options[i] or "-")
			end
		end

		local alreadyAnswered = answeredTournamentId == state.tournamentId
			and answeredRoundIndex == state.roundIndex
		if not joined then
			styleAnswerButtons(true, nil, nil)
			answerFeedback = "Mode penonton — gabung saat lobi berikutnya."
			answerFeedbackColor = Colors.SlateMuted
		elseif not alreadyAnswered then
			styleAnswerButtons(false, nil, nil)
			if
				answeredTournamentId ~= state.tournamentId
				or answeredRoundIndex ~= state.roundIndex
			then
				answerFeedback = ""
			end
		end

		if answerFeedbackLabel ~= nil then
			answerFeedbackLabel.Text = answerFeedback
			answerFeedbackLabel.TextColor3 = answerFeedbackColor
			answerFeedbackLabel.Visible = answerFeedback ~= ""
		end
	else
		if lobbySection ~= nil then
			lobbySection.Visible = true
		end
		if activeSection ~= nil then
			activeSection.Visible = false
		end

		if state.status == "lobby" then
			activeTimerEndsAt = state.roundEndsAt
			activeTimerTotal = Config.TOURNAMENT_CONFIG.lobbySeconds
			if joinBtn ~= nil then
				joinBtn.Visible = not joined
			end
			if lobbyDescLabel ~= nil then
				lobbyDescLabel.Text = if joined
					then "Kamu sudah terdaftar! Tunggu hitungan mundur mulai."
					else "Lobi terbuka! Tekan Gabung untuk ikut bertanding."
			end
		elseif state.status == "countdown" then
			activeTimerEndsAt = state.roundEndsAt
			activeTimerTotal = 3
			if joinBtn ~= nil then
				joinBtn.Visible = not joined
			end
			if lobbyDescLabel ~= nil then
				lobbyDescLabel.Text = "Turnamen segera dimulai! Bersiaplah..."
			end
		elseif state.status == "finished" then
			activeTimerEndsAt = 0
			if joinBtn ~= nil then
				joinBtn.Visible = false
			end
			local champ = state.standings[1]
			if lobbyDescLabel ~= nil then
				lobbyDescLabel.Text = if champ ~= nil
					then string.format(
						"Juara: %s dengan %d poin!",
						champ.displayName,
						champ.score
					)
					else "Turnamen telah berakhir."
			end
		else
			activeTimerEndsAt = 0
			if joinBtn ~= nil then
				joinBtn.Visible = false
			end
			if lobbyDescLabel ~= nil then
				lobbyDescLabel.Text = "Belum ada turnamen aktif saat ini."
			end
		end
	end

	renderStandings(state.standings)
	updateTimerVisuals()
	ensureTimerRunning()
end

local function fetchTournamentState(): ()
	if remotesRef == nil or remotesRef.TournamentGetState == nil then
		renderTournament(currentState)
		return
	end
	task.spawn(function()
		local ok, res = RemoteInvokeHelper.invokeWithTimeout(
			remotesRef.TournamentGetState,
			10
		)
		if not screenGui or not screenGui.Parent then
			return
		end
		if ok and type(res) == "table" then
			currentState = res :: Types.TournamentState
		end
		renderTournament(currentState)
	end)
end

local function fetchWeeklyLeaderboard(): ()
	local scroll = leaderboardScroll
	local statusLbl = leaderboardStatusLabel
	if scroll == nil or remotesRef == nil or remotesRef.GetWeeklyLeaderboard == nil then
		if statusLbl ~= nil then
			statusLbl.Text = "Ranking mingguan belum tersedia."
		end
		return
	end
	if statusLbl ~= nil then
		statusLbl.Text = "Memuat ranking mingguan..."
	end
	task.spawn(function()
		local ok, entries = RemoteInvokeHelper.invokeWithTimeout(
			remotesRef.GetWeeklyLeaderboard,
			10,
			LEADERBOARD_LIMIT
		)
		if not screenGui or not screenGui.Parent then
			return
		end
		clearList(scroll)
		if not ok or type(entries) ~= "table" then
			if statusLbl ~= nil then
				statusLbl.Text = "Gagal memuat ranking mingguan."
			end
			return
		end
		if #entries == 0 then
			if statusLbl ~= nil then
				statusLbl.Text = "Belum ada poin minggu ini. Ikuti turnamen!"
			end
			return
		end
		if statusLbl ~= nil then
			statusLbl.Text = "Top 10 Juara Mingguan SD Negeri Cimpon"
		end
		local myId = getLocalUserId()
		for i, entryAny in ipairs(entries) do
			local entry = entryAny :: Types.WeeklyRankEntry
			local rank = if type(entry.rank) == "number" and entry.rank > 0 then entry.rank else i
			local isMe = entry.userId == myId

			local row = Instance.new("Frame")
			row.Name = "Rank_" .. tostring(i)
			row.LayoutOrder = i
			row.Size = UDim2.new(1, 0, 0, 38)
			row.BackgroundColor3 = if rank == 1
				then Colors.GoldSoft
				elseif isMe then Colors.SoftSelected
				else Colors.White
			row.BorderSizePixel = 0
			row.Parent = scroll
			addCorner(row, 8)
			addStroke(row, if isMe then Colors.PrimaryIndigo else Colors.SoftBorder, 1)

			local rankBadge = Instance.new("TextLabel")
			rankBadge.BackgroundTransparency = 1
			rankBadge.Position = UDim2.fromScale(0.03, 0)
			rankBadge.Size = UDim2.fromScale(0.14, 1)
			rankBadge.Text = "#" .. tostring(rank)
			rankBadge.TextColor3 = if rank <= 3
				then Colors.PrimaryIndigoDark
				else Colors.SlateMuted
			rankBadge.TextSize = 14
			rankBadge.Font = Enum.Font.GothamBlack
			rankBadge.Parent = row

			local nameLbl = Instance.new("TextLabel")
			nameLbl.BackgroundTransparency = 1
			nameLbl.Position = UDim2.fromScale(0.18, 0)
			nameLbl.Size = UDim2.fromScale(0.52, 1)
			nameLbl.Text = tostring(entry.displayName) .. (if isMe then " (Kamu)" else "")
			nameLbl.TextColor3 = Colors.SlateText
			nameLbl.TextSize = 13
			nameLbl.Font = if isMe then Enum.Font.GothamBold else Enum.Font.GothamMedium
			nameLbl.TextXAlignment = Enum.TextXAlignment.Left
			nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
			nameLbl.Parent = row

			local ptsLbl = Instance.new("TextLabel")
			ptsLbl.AnchorPoint = Vector2.new(1, 0)
			ptsLbl.Position = UDim2.fromScale(0.96, 0)
			ptsLbl.Size = UDim2.fromScale(0.28, 1)
			ptsLbl.BackgroundTransparency = 1
			ptsLbl.Text = string.format("%d poin", math.floor(entry.points or 0))
			ptsLbl.TextColor3 = Colors.PrimaryTeal
			ptsLbl.TextSize = 13
			ptsLbl.Font = Enum.Font.GothamBold
			ptsLbl.TextXAlignment = Enum.TextXAlignment.Right
			ptsLbl.Parent = row
		end
	end)
end

local function switchTab(tab: "turnamen" | "ranking"): ()
	activeTab = tab
	local isTour = tab == "turnamen"
	if turnamenView ~= nil then
		turnamenView.Visible = isTour
	end
	if rankingView ~= nil then
		rankingView.Visible = not isTour
	end
	if tabTurnamenBtn ~= nil then
		tabTurnamenBtn.BackgroundColor3 = if isTour
			then Colors.PrimaryIndigo
			else Colors.SoftSurface
		tabTurnamenBtn.TextColor3 = if isTour then Colors.White else Colors.SlateText
	end
	if tabRankingBtn ~= nil then
		tabRankingBtn.BackgroundColor3 = if not isTour
			then Colors.PrimaryIndigo
			else Colors.SoftSurface
		tabRankingBtn.TextColor3 = if not isTour then Colors.White else Colors.SlateText
	end
	if isTour then
		renderTournament(currentState)
	else
		fetchWeeklyLeaderboard()
	end
	playSfx("click")
end

local function joinTournament(): ()
	if isBusy or remotesRef == nil or remotesRef.TournamentJoin == nil then
		return
	end
	isBusy = true
	playSfx("click")
	setActionMessage("Bergabung ke turnamen...", false)
	task.spawn(function()
		local ok, res = RemoteInvokeHelper.invokeWithTimeout(
			remotesRef.TournamentJoin,
			10
		)
		isBusy = false
		if not screenGui or not screenGui.Parent then
			return
		end
		if ok and type(res) == "table" then
			setActionMessage(
				if type(res.message) == "string" then res.message else "Diproses.",
				res.ok ~= true
			)
			if type(res.state) == "table" then
				currentState = res.state :: Types.TournamentState
				renderTournament(currentState)
			end
		else
			setActionMessage("Gagal bergabung ke turnamen.", true)
		end
	end)
end

local function submitAnswer(answerIndex: number): ()
	local state = currentState
	if state == nil or remotesRef == nil or remotesRef.TournamentSubmitAnswer == nil then
		return
	end
	if state.status ~= "playing" or not isJoined(state) then
		return
	end
	if answeredTournamentId == state.tournamentId and answeredRoundIndex == state.roundIndex then
		return
	end
	if isBusy then
		return
	end

	isBusy = true
	answeredTournamentId = state.tournamentId
	answeredRoundIndex = state.roundIndex
	styleAnswerButtons(true, answerIndex, nil)
	answerFeedback = "Mengirim jawaban..."
	answerFeedbackColor = Colors.SlateMuted
	if answerFeedbackLabel ~= nil then
		answerFeedbackLabel.Text = answerFeedback
		answerFeedbackLabel.TextColor3 = answerFeedbackColor
		answerFeedbackLabel.Visible = true
	end

	local tId = state.tournamentId
	local rIdx = state.roundIndex
	task.spawn(function()
		local ok, res = RemoteInvokeHelper.invokeWithTimeout(
			remotesRef.TournamentSubmitAnswer,
			10,
			tId,
			rIdx,
			answerIndex
		)
		isBusy = false
		if not screenGui or not screenGui.Parent then
			return
		end
		if ok and type(res) == "table" and res.ok == true then
			local isCorrect = res.correct == true
			local pts = if type(res.pointsAdded) == "number" then res.pointsAdded else 0
			styleAnswerButtons(true, answerIndex, isCorrect)
			if isCorrect then
				playSfx("correct")
				answerFeedback = string.format("Benar! +%d poin.", pts)
				answerFeedbackColor = Colors.EmeraldSuccessDark
			else
				playSfx("wrong")
				answerFeedback = "Kurang tepat pada ronde ini."
				answerFeedbackColor = Colors.CrimsonDanger
			end
			if type(res.state) == "table" then
				currentState = res.state :: Types.TournamentState
				renderTournament(currentState)
			end
		else
			answeredTournamentId = ""
			answeredRoundIndex = -1
			styleAnswerButtons(false, nil, nil)
			answerFeedback = if ok and type(res) == "table" and type(res.message) == "string"
				then res.message
				else "Gagal mengirim jawaban."
			answerFeedbackColor = Colors.CrimsonDanger
			if answerFeedbackLabel ~= nil then
				answerFeedbackLabel.Text = answerFeedback
				answerFeedbackLabel.TextColor3 = answerFeedbackColor
				answerFeedbackLabel.Visible = true
			end
		end
	end)
end

local function promptInviteFriends(): ()
	playSfx("invite")
	if remotesRef ~= nil and remotesRef.RecordSocialInvite ~= nil then
		pcall(function()
			remotesRef.RecordSocialInvite:FireServer()
		end)
	end
	local ok = pcall(function()
		local lp = Players.LocalPlayer
		if lp ~= nil then
			SocialService:PromptGameInvite(lp)
		end
	end)
	if inviteNoticeLabel ~= nil then
		inviteNoticeLabel.Text = if ok
			then "Membuka undangan teman..."
			else "Fitur undangan teman belum tersedia di perangkat ini."
		inviteNoticeLabel.Visible = true
		task.delay(3, function()
			if inviteNoticeLabel ~= nil then
				inviteNoticeLabel.Visible = false
			end
		end)
	end
end

function TournamentUI.open(): ()
	if backdropFrame == nil then
		return
	end
	isOpen = true
	backdropFrame.Visible = true
	playSfx("open")
	fetchTournamentState()
	if activeTab == "ranking" then
		fetchWeeklyLeaderboard()
	end
	ensureTimerRunning()
end

function TournamentUI.close(): ()
	isOpen = false
	stopTimer()
	if backdropFrame ~= nil then
		backdropFrame.Visible = false
	end
	playSfx("close")
end

function TournamentUI.toggle(): ()
	if isOpen then
		TournamentUI.close()
	else
		TournamentUI.open()
	end
end

function TournamentUI.init(remotes: any, opts: any?): ()
	remotesRef = remotes
	if type(opts) == "table" and type((opts :: InitOptions).onSfx) == "function" then
		onSfxHook = (opts :: InitOptions).onSfx
	end
	if initialized and screenGui ~= nil and screenGui.Parent ~= nil then
		return
	end

	disconnectAll()
	initialized = true
	isOpen = false
	isBusy = false
	activeTab = "turnamen"
	currentState = nil
	answeredTournamentId = ""
	answeredRoundIndex = -1
	table.clear(answerButtons)
	table.clear(answerLabels)

	local localPlayer = Players.LocalPlayer
	if localPlayer == nil then
		return
	end
	local playerGui = localPlayer:WaitForChild("PlayerGui")
	local existing = playerGui:FindFirstChild(GUI_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 23
	gui.IgnoreGuiInset = false
	gui.Parent = playerGui
	screenGui = gui

	local backdrop = Instance.new("Frame")
	backdrop.Name = "TournamentBackdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Colors.DarkBackdrop
	backdrop.BackgroundTransparency = 0.42
	backdrop.BorderSizePixel = 0
	backdrop.Visible = false
	backdrop.Parent = gui
	backdropFrame = backdrop

	local modal = Instance.new("Frame")
	modal.Name = "TournamentCard"
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Position = UDim2.fromScale(0.5, 0.5)
	modal.Size = UDim2.fromScale(0.92, 0.88)
	modal.BackgroundColor3 = Colors.CreamCard
	modal.BorderSizePixel = 0
	modal.ClipsDescendants = true
	modal.Parent = backdrop
	addCorner(modal, 16)
	addStroke(modal, Colors.CreamCardBorder, 1.5)
	local modalConstraint = Instance.new("UISizeConstraint")
	modalConstraint.MaxSize = Vector2.new(560, 580)
	modalConstraint.MinSize = Vector2.new(280, 300)
	modalConstraint.Parent = modal

	-- Header
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 56)
	header.BackgroundColor3 = Colors.PrimaryTeal
	header.BorderSizePixel = 0
	header.Parent = modal
	addGradient(header, Colors.PrimaryTeal, Colors.PrimaryIndigoDark, 0)

	local headerTitle = Instance.new("TextLabel")
	headerTitle.Position = UDim2.fromOffset(14, 0)
	headerTitle.Size = UDim2.new(1, -112, 1, 0)
	headerTitle.TextTruncate = Enum.TextTruncate.AtEnd
	headerTitle.BackgroundTransparency = 1
	headerTitle.Text = "Turnamen & Ranking"
	headerTitle.TextColor3 = Colors.White
	headerTitle.TextSize = 18
	headerTitle.Font = Enum.Font.GothamBold
	headerTitle.TextXAlignment = Enum.TextXAlignment.Left
	headerTitle.Parent = header

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.new(1, -10, 0.5, 0)
	closeBtn.Size = UDim2.fromOffset(78, 44)
	closeBtn.BackgroundColor3 = Colors.White
	closeBtn.BorderSizePixel = 0
	closeBtn.Text = "Tutup"
	closeBtn.TextColor3 = Colors.PrimaryIndigoDark
	closeBtn.TextSize = 13
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.Parent = header
	addCorner(closeBtn, 8)
	trackConn(closeBtn.Activated:Connect(function()
		TournamentUI.close()
	end))

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Position = UDim2.fromOffset(0, 56)
	body.Size = UDim2.new(1, 0, 1, -56)
	body.BackgroundTransparency = 1
	body.Parent = modal
	addPadding(body, 10, 14, 10, 14)

	-- Tabs row
	local tabsRow = Instance.new("Frame")
	tabsRow.Name = "Tabs"
	tabsRow.Size = UDim2.fromScale(1, 0.085)
	tabsRow.BackgroundTransparency = 1
	tabsRow.Parent = body

	local tBtn = Instance.new("TextButton")
	tBtn.Name = "TabTurnamen"
	tBtn.Size = UDim2.fromScale(0.49, 1)
	tBtn.BackgroundColor3 = Colors.PrimaryIndigo
	tBtn.BorderSizePixel = 0
	tBtn.Text = "Turnamen"
	tBtn.TextColor3 = Colors.White
	tBtn.TextSize = 14
	tBtn.Font = Enum.Font.GothamBold
	tBtn.Parent = tabsRow
	addCorner(tBtn, 8)
	tabTurnamenBtn = tBtn
	trackConn(tBtn.Activated:Connect(function()
		switchTab("turnamen")
	end))

	local rBtn = Instance.new("TextButton")
	rBtn.Name = "TabRanking"
	rBtn.AnchorPoint = Vector2.new(1, 0)
	rBtn.Position = UDim2.fromScale(1, 0)
	rBtn.Size = UDim2.fromScale(0.49, 1)
	rBtn.BackgroundColor3 = Colors.SoftSurface
	rBtn.BorderSizePixel = 0
	rBtn.Text = "Ranking Mingguan"
	rBtn.TextColor3 = Colors.SlateText
	rBtn.TextSize = 14
	rBtn.Font = Enum.Font.GothamBold
	rBtn.Parent = tabsRow
	addCorner(rBtn, 8)
	tabRankingBtn = rBtn
	trackConn(rBtn.Activated:Connect(function()
		switchTab("ranking")
	end))

	-- TAB 1: TURNAMEN
	local tView = Instance.new("Frame")
	tView.Name = "TurnamenView"
	tView.Position = UDim2.fromScale(0, 0.105)
	tView.Size = UDim2.fromScale(1, 0.78)
	tView.BackgroundTransparency = 1
	tView.Parent = body
	turnamenView = tView

	local infoStrip = Instance.new("Frame")
	infoStrip.Size = UDim2.fromScale(1, 0.13)
	infoStrip.BackgroundColor3 = Colors.White
	infoStrip.BorderSizePixel = 0
	infoStrip.Parent = tView
	addCorner(infoStrip, 10)
	addStroke(infoStrip, Colors.SoftBorder, 1)
	addPadding(infoStrip, 6, 10, 6, 10)

	local sPill = Instance.new("TextLabel")
	sPill.Size = UDim2.fromScale(0.32, 0.5)
	sPill.BackgroundColor3 = Colors.GoldTrophy
	sPill.BorderSizePixel = 0
	sPill.Text = "Menunggu"
	sPill.TextColor3 = Colors.SlateText
	sPill.TextSize = 11
	sPill.Font = Enum.Font.GothamBlack
	sPill.Parent = infoStrip
	addCorner(sPill, 6)
	statusPillLabel = sPill

	local tLbl = Instance.new("TextLabel")
	tLbl.AnchorPoint = Vector2.new(1, 0)
	tLbl.Position = UDim2.fromScale(1, 0)
	tLbl.Size = UDim2.fromScale(0.24, 0.5)
	tLbl.BackgroundTransparency = 1
	tLbl.Text = "-"
	tLbl.TextColor3 = Colors.SlateText
	tLbl.TextSize = 13
	tLbl.Font = Enum.Font.GothamBold
	tLbl.TextXAlignment = Enum.TextXAlignment.Right
	tLbl.Parent = infoStrip
	timerLabel = tLbl

	local mInfo = Instance.new("TextLabel")
	mInfo.Position = UDim2.fromScale(0, 0.54)
	mInfo.Size = UDim2.fromScale(0.75, 0.44)
	mInfo.BackgroundTransparency = 1
	mInfo.Text = "Turnamen kelas dibuka saat jam Istirahat."
	mInfo.TextColor3 = Colors.SlateMuted
	mInfo.TextSize = 12
	mInfo.Font = Enum.Font.GothamMedium
	mInfo.TextXAlignment = Enum.TextXAlignment.Left
	mInfo.TextTruncate = Enum.TextTruncate.AtEnd
	mInfo.Parent = infoStrip
	metaInfoLabel = mInfo

	local barTrack = Instance.new("Frame")
	barTrack.AnchorPoint = Vector2.new(1, 1)
	barTrack.Position = UDim2.fromScale(1, 0.94)
	barTrack.Size = UDim2.fromScale(0.24, 0.22)
	barTrack.BackgroundColor3 = Colors.SoftSurface
	barTrack.BorderSizePixel = 0
	barTrack.ClipsDescendants = true
	barTrack.Parent = infoStrip
	addCorner(barTrack, 6)

	local barFill = Instance.new("Frame")
	barFill.Size = UDim2.fromScale(0, 1)
	barFill.BackgroundColor3 = Colors.PrimaryTeal
	barFill.BorderSizePixel = 0
	barFill.Parent = barTrack
	addCorner(barFill, 6)
	timerBarFill = barFill

	-- Lobby / finished section
	local lSec = Instance.new("Frame")
	lSec.Name = "LobbySection"
	lSec.Position = UDim2.fromScale(0, 0.155)
	lSec.Size = UDim2.fromScale(1, 0.46)
	lSec.BackgroundColor3 = Colors.SoftSurface
	lSec.BorderSizePixel = 0
	lSec.Parent = tView
	addCorner(lSec, 12)
	addStroke(lSec, Colors.SoftBorder, 1)
	addPadding(lSec, 12, 14, 12, 14)
	lobbySection = lSec

	local lDesc = Instance.new("TextLabel")
	lDesc.Size = UDim2.fromScale(1, 0.42)
	lDesc.BackgroundTransparency = 1
	lDesc.Text = "Belum ada turnamen aktif saat ini."
	lDesc.TextColor3 = Colors.SlateText
	lDesc.TextSize = 15
	lDesc.Font = Enum.Font.GothamBold
	lDesc.TextWrapped = true
	lDesc.Parent = lSec
	lobbyDescLabel = lDesc

	local jBtn = Instance.new("TextButton")
	jBtn.Name = "JoinTournamentButton"
	jBtn.AnchorPoint = Vector2.new(0.5, 0)
	jBtn.Position = UDim2.fromScale(0.5, 0.48)
	jBtn.Size = UDim2.fromScale(0.76, 0.32)
	jBtn.BackgroundColor3 = Colors.EmeraldSuccess
	jBtn.BorderSizePixel = 0
	jBtn.Text = "Gabung Turnamen"
	jBtn.TextColor3 = Colors.White
	jBtn.TextSize = 16
	jBtn.Font = Enum.Font.GothamBold
	jBtn.Visible = false
	jBtn.Parent = lSec
	addCorner(jBtn, 10)
	joinBtn = jBtn
	trackConn(jBtn.Activated:Connect(joinTournament))

	local aMsg = Instance.new("TextLabel")
	aMsg.Position = UDim2.fromScale(0, 0.84)
	aMsg.Size = UDim2.fromScale(1, 0.16)
	aMsg.BackgroundTransparency = 1
	aMsg.Text = ""
	aMsg.TextColor3 = Colors.EmeraldSuccessDark
	aMsg.TextSize = 12
	aMsg.Font = Enum.Font.GothamBold
	aMsg.Visible = false
	aMsg.Parent = lSec
	actionMsgLabel = aMsg

	-- Active question section
	local actSec = Instance.new("Frame")
	actSec.Name = "ActiveQuestionSection"
	actSec.Position = UDim2.fromScale(0, 0.15)
	actSec.Size = UDim2.fromScale(1, 0.56)
	actSec.BackgroundTransparency = 1
	actSec.Visible = false
	actSec.Parent = tView
	activeSection = actSec

	local rTitle = Instance.new("TextLabel")
	rTitle.Size = UDim2.fromScale(1, 0.10)
	rTitle.BackgroundTransparency = 1
	rTitle.Text = "Ronde 1"
	rTitle.TextColor3 = Colors.PrimaryIndigo
	rTitle.TextSize = 12
	rTitle.Font = Enum.Font.GothamBold
	rTitle.TextXAlignment = Enum.TextXAlignment.Left
	rTitle.Parent = actSec
	roundTitleLabel = rTitle

	local qBox = Instance.new("Frame")
	qBox.Position = UDim2.fromScale(0, 0.11)
	qBox.Size = UDim2.fromScale(1, 0.30)
	qBox.BackgroundColor3 = Colors.White
	qBox.BorderSizePixel = 0
	qBox.Parent = actSec
	addCorner(qBox, 10)
	addStroke(qBox, Colors.CreamCardBorder, 1.2)
	addPadding(qBox, 6, 10, 6, 10)

	local qPrompt = Instance.new("TextLabel")
	qPrompt.Size = UDim2.fromScale(1, 1)
	qPrompt.BackgroundTransparency = 1
	qPrompt.Text = "Memuat soal turnamen..."
	qPrompt.TextColor3 = Colors.SlateText
	qPrompt.TextSize = 14
	qPrompt.Font = Enum.Font.GothamBold
	qPrompt.TextWrapped = true
	qPrompt.TextXAlignment = Enum.TextXAlignment.Left
	qPrompt.Parent = qBox
	questionPromptLabel = qPrompt

	local optsGrid = Instance.new("Frame")
	optsGrid.Position = UDim2.fromScale(0, 0.44)
	optsGrid.Size = UDim2.fromScale(1, 0.46)
	optsGrid.BackgroundTransparency = 1
	optsGrid.Parent = actSec

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.fromScale(0.49, 0.46)
	gridLayout.CellPadding = UDim2.fromScale(0.02, 0.08)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = optsGrid

	for i = 1, 4 do
		local aBtn = Instance.new("TextButton")
		aBtn.Name = "TourOption_" .. tostring(i)
		aBtn.LayoutOrder = i
		aBtn.BackgroundColor3 = Colors.White
		aBtn.BorderSizePixel = 0
		aBtn.Text = ""
		aBtn.Parent = optsGrid
		addCorner(aBtn, 8)
		addStroke(aBtn, Colors.SoftBorder, 1)
		addPadding(aBtn, 2, 8, 2, 8)

		local aLbl = Instance.new("TextLabel")
		aLbl.Size = UDim2.fromScale(1, 1)
		aLbl.BackgroundTransparency = 1
		aLbl.Text = OPTION_LETTERS[i] .. ". -"
		aLbl.TextColor3 = Colors.SlateText
		aLbl.TextSize = 12
		aLbl.Font = Enum.Font.GothamMedium
		aLbl.TextWrapped = true
		aLbl.TextXAlignment = Enum.TextXAlignment.Left
		aLbl.Parent = aBtn

		answerButtons[i] = aBtn
		answerLabels[i] = aLbl
		trackConn(aBtn.Activated:Connect(function()
			submitAnswer(i)
		end))
	end

	local afLbl = Instance.new("TextLabel")
	afLbl.Position = UDim2.fromScale(0, 0.91)
	afLbl.Size = UDim2.fromScale(1, 0.09)
	afLbl.BackgroundTransparency = 1
	afLbl.Text = ""
	afLbl.TextColor3 = Colors.SlateMuted
	afLbl.TextSize = 12
	afLbl.Font = Enum.Font.GothamBold
	afLbl.Visible = false
	afLbl.Parent = actSec
	answerFeedbackLabel = afLbl

	-- Live top standings bar
	local stHeader = Instance.new("TextLabel")
	stHeader.Position = UDim2.fromScale(0, 0.72)
	stHeader.Size = UDim2.fromScale(1, 0.06)
	stHeader.BackgroundTransparency = 1
	stHeader.Text = "Klasemen Sementara"
	stHeader.TextColor3 = Colors.SlateText
	stHeader.TextSize = 12
	stHeader.Font = Enum.Font.GothamBold
	stHeader.TextXAlignment = Enum.TextXAlignment.Left
	stHeader.Parent = tView

	local stScroll = Instance.new("ScrollingFrame")
	stScroll.Name = "StandingsScroll"
	stScroll.Position = UDim2.fromScale(0, 0.785)
	stScroll.Size = UDim2.fromScale(1, 0.215)
	stScroll.BackgroundColor3 = Colors.SoftSurface
	stScroll.BorderSizePixel = 0
	stScroll.ScrollBarThickness = 4
	stScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	stScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	stScroll.Parent = tView
	addCorner(stScroll, 8)
	addPadding(stScroll, 4, 6, 4, 6)
	local stLayout = Instance.new("UIListLayout")
	stLayout.SortOrder = Enum.SortOrder.LayoutOrder
	stLayout.Padding = UDim.new(0, 4)
	stLayout.Parent = stScroll
	standingsScroll = stScroll

	-- TAB 2: RANKING MINGGUAN
	local rView = Instance.new("Frame")
	rView.Name = "RankingView"
	rView.Position = UDim2.fromScale(0, 0.105)
	rView.Size = UDim2.fromScale(1, 0.78)
	rView.BackgroundTransparency = 1
	rView.Visible = false
	rView.Parent = body
	rankingView = rView

	local lbHeaderRow = Instance.new("Frame")
	lbHeaderRow.Size = UDim2.fromScale(1, 0.09)
	lbHeaderRow.BackgroundTransparency = 1
	lbHeaderRow.Parent = rView

	local lbStatus = Instance.new("TextLabel")
	lbStatus.Size = UDim2.fromScale(0.76, 1)
	lbStatus.BackgroundTransparency = 1
	lbStatus.Text = "Top 10 Juara Mingguan SD Negeri Cimpon"
	lbStatus.TextColor3 = Colors.SlateText
	lbStatus.TextSize = 13
	lbStatus.Font = Enum.Font.GothamBold
	lbStatus.TextXAlignment = Enum.TextXAlignment.Left
	lbStatus.TextTruncate = Enum.TextTruncate.AtEnd
	lbStatus.Parent = lbHeaderRow
	leaderboardStatusLabel = lbStatus

	local refreshLbBtn = Instance.new("TextButton")
	refreshLbBtn.Name = "RefreshRankingButton"
	refreshLbBtn.AnchorPoint = Vector2.new(1, 0.5)
	refreshLbBtn.Position = UDim2.fromScale(1, 0.5)
	refreshLbBtn.Size = UDim2.fromScale(0.22, 0.8)
	refreshLbBtn.BackgroundColor3 = Colors.SoftSurface
	refreshLbBtn.BorderSizePixel = 0
	refreshLbBtn.Text = "Segarkan"
	refreshLbBtn.TextColor3 = Colors.PrimaryIndigo
	refreshLbBtn.TextSize = 12
	refreshLbBtn.Font = Enum.Font.GothamBold
	refreshLbBtn.Parent = lbHeaderRow
	addCorner(refreshLbBtn, 6)
	trackConn(refreshLbBtn.Activated:Connect(fetchWeeklyLeaderboard))

	local lbScroll = Instance.new("ScrollingFrame")
	lbScroll.Name = "WeeklyLeaderboardScroll"
	lbScroll.Position = UDim2.fromScale(0, 0.105)
	lbScroll.Size = UDim2.fromScale(1, 0.895)
	lbScroll.BackgroundColor3 = Colors.SoftSurface
	lbScroll.BorderSizePixel = 0
	lbScroll.ScrollBarThickness = 4
	lbScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	lbScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	lbScroll.Parent = rView
	addCorner(lbScroll, 10)
	addStroke(lbScroll, Colors.SoftBorder, 1)
	addPadding(lbScroll, 6, 6, 6, 6)
	local lbLayout = Instance.new("UIListLayout")
	lbLayout.SortOrder = Enum.SortOrder.LayoutOrder
	lbLayout.Padding = UDim.new(0, 5)
	lbLayout.Parent = lbScroll
	leaderboardScroll = lbScroll

	-- Footer: Ajak Teman Mabar
	local footer = Instance.new("Frame")
	footer.Name = "Footer"
	footer.AnchorPoint = Vector2.new(0, 1)
	footer.Position = UDim2.fromScale(0, 1)
	footer.Size = UDim2.fromScale(1, 0.095)
	footer.BackgroundTransparency = 1
	footer.Parent = body

	local inviteFriendsBtn = Instance.new("TextButton")
	inviteFriendsBtn.Name = "InviteFriendsButton"
	inviteFriendsBtn.Size = UDim2.fromScale(1, 1)
	inviteFriendsBtn.BackgroundColor3 = Colors.PrimaryIndigo
	inviteFriendsBtn.BorderSizePixel = 0
	inviteFriendsBtn.Text = "Ajak Teman Mabar"
	inviteFriendsBtn.TextColor3 = Colors.White
	inviteFriendsBtn.TextSize = 14
	inviteFriendsBtn.Font = Enum.Font.GothamBold
	inviteFriendsBtn.Parent = footer
	addCorner(inviteFriendsBtn, 10)
	addGradient(inviteFriendsBtn, Colors.PrimaryIndigo, Colors.PrimaryTeal, 0)
	trackConn(inviteFriendsBtn.Activated:Connect(promptInviteFriends))

	local invNotice = Instance.new("TextLabel")
	invNotice.AnchorPoint = Vector2.new(0.5, 0.5)
	invNotice.Position = UDim2.fromScale(0.5, 0.5)
	invNotice.Size = UDim2.fromScale(0.96, 0.88)
	invNotice.BackgroundColor3 = Colors.CreamCard
	invNotice.BackgroundTransparency = 0.05
	invNotice.BorderSizePixel = 0
	invNotice.ZIndex = 3
	invNotice.Text = ""
	invNotice.TextColor3 = Colors.PrimaryIndigoDark
	invNotice.TextSize = 11
	invNotice.Font = Enum.Font.GothamBold
	invNotice.TextWrapped = true
	invNotice.Visible = false
	invNotice.Parent = footer
	addCorner(invNotice, 8)
	inviteNoticeLabel = invNotice

	-- Wire TournamentStateChanged
	if type(remotes) == "table" and remotes.TournamentStateChanged ~= nil then
		local evt = remotes.TournamentStateChanged
		if evt.OnClientEvent ~= nil then
			trackConn(evt.OnClientEvent:Connect(function(payload: any)
				if type(payload) ~= "table" then
					return
				end
				currentState = payload :: Types.TournamentState
				renderTournament(currentState)
			end))
		end
	end

	-- Escape closes modal
	trackConn(
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed or not isOpen then
				return
			end
			if input.KeyCode == Enum.KeyCode.Escape then
				TournamentUI.close()
			end
		end)
	)

	trackConn(gui.Destroying:Connect(function()
		disconnectAll()
		screenGui = nil
		backdropFrame = nil
		tabTurnamenBtn = nil
		tabRankingBtn = nil
		turnamenView = nil
		rankingView = nil
		statusPillLabel = nil
		metaInfoLabel = nil
		timerLabel = nil
		timerBarFill = nil
		lobbySection = nil
		lobbyDescLabel = nil
		joinBtn = nil
		actionMsgLabel = nil
		activeSection = nil
		roundTitleLabel = nil
		questionPromptLabel = nil
		answerFeedbackLabel = nil
		standingsScroll = nil
		leaderboardScroll = nil
		leaderboardStatusLabel = nil
		inviteNoticeLabel = nil
		initialized = false
		isOpen = false
		isBusy = false
	end))

	renderTournament(nil)
end

return TournamentUI
