--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local Types = require(Shared:WaitForChild("Types"))

type SfxCallback = (key: string) -> ()

type InitOptions = {
	onSfx: SfxCallback?,
}

type SubjectOption = {
	code: string,
	label: string,
}

local GUI_NAME = "DuelUIGui"
local OPTION_LETTERS = table.freeze({ "A", "B", "C", "D" })
local DEFAULT_GRADE = 4
local DEFAULT_SUBJECT = "all"
local DEFAULT_ROUND_SECONDS = 15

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
	DarkSurface = if rawUi and rawUi.DarkSurface
		then rawUi.DarkSurface
		else Color3.fromRGB(30, 41, 59),
	DuelPlayerA = if rawUi and rawUi.DuelPlayerA
		then rawUi.DuelPlayerA
		else Color3.fromRGB(37, 99, 235),
	DuelPlayerB = if rawUi and rawUi.DuelPlayerB
		then rawUi.DuelPlayerB
		else Color3.fromRGB(225, 29, 72),
	White = Color3.fromRGB(255, 255, 255),
	SoftSurface = Color3.fromRGB(241, 245, 249),
	SoftBorder = Color3.fromRGB(203, 213, 225),
	SoftSelected = Color3.fromRGB(224, 231, 255),
})

local SUBJECT_LABEL_MAP: { [string]: string } = {
	all = "Semua Mapel",
}
local SUBJECT_OPTIONS: { SubjectOption } = {
	{ code = "all", label = "Semua Mapel" },
}
for _, def in ipairs(Config.SUBJECTS) do
	SUBJECT_LABEL_MAP[def.code] = def.label
	table.insert(SUBJECT_OPTIONS, { code = def.code, label = def.label })
end

local DuelUI = {}

local remotesRef: any = nil
local onSfxHook: SfxCallback? = nil
local initialized = false
local isOpen = false
local isBusy = false
local isQueued = false

local selectedGrade = DEFAULT_GRADE
local selectedSubject = DEFAULT_SUBJECT
local currentMatch: Types.DuelMatch? = nil
local pendingInvite: Types.DuelMatch? = nil
local answeredMatchId = ""
local answeredRoundIndex = -1
local lastCountdownSec = -1
local lastPlayedMatchId = ""
local activeTimerEndsAt = 0
local activeTimerTotal = DEFAULT_ROUND_SECONDS
local feedbackText = ""
local feedbackColor = Colors.SlateMuted
local statusMessage = "Pilih kelas & mapel, lalu cari lawan duel!"
local lastOpponentUserId: number? = nil
local lastOpponentName = ""

local connections: { RBXScriptConnection } = {}
local timerConn: RBXScriptConnection? = nil

-- UI refs
local screenGui: ScreenGui? = nil
local backdropFrame: Frame? = nil
local lobbyPanel: Frame? = nil
local countdownPanel: Frame? = nil
local playingPanel: Frame? = nil
local finishedPanel: Frame? = nil
local invitePopup: Frame? = nil

local lobbyStatusLabel: TextLabel? = nil
local queueBtn: TextButton? = nil
local queueBtnText: TextLabel? = nil
local gradeButtons: { [number]: TextButton } = {}
local subjectButtons: { [string]: TextButton } = {}
local playersListFrame: ScrollingFrame? = nil

local inviteInfoLabel: TextLabel? = nil
local inviteTimerLabel: TextLabel? = nil

local countdownNumberLabel: TextLabel? = nil
local countdownMatchLabel: TextLabel? = nil
local countdownBarFill: Frame? = nil

local roundBadgeLabel: TextLabel? = nil
local roundTimerLabel: TextLabel? = nil
local roundTimerFill: Frame? = nil
local playerANameLabel: TextLabel? = nil
local playerAScoreLabel: TextLabel? = nil
local playerABarFill: Frame? = nil
local playerBNameLabel: TextLabel? = nil
local playerBScoreLabel: TextLabel? = nil
local playerBBarFill: Frame? = nil
local questionTopicLabel: TextLabel? = nil
local questionPromptLabel: TextLabel? = nil
local answerButtons: { TextButton } = {}
local answerLabels: { TextLabel } = {}
local answerFeedbackLabel: TextLabel? = nil

local finishedTitleLabel: TextLabel? = nil
local finishedSubtitleLabel: TextLabel? = nil
local finishedScoreALabel: TextLabel? = nil
local finishedScoreBLabel: TextLabel? = nil
local rematchBtn: TextButton? = nil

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
		return SUBJECT_LABEL_MAP.all
	end
	return SUBJECT_LABEL_MAP[code] or code
end

local function getMyAndOpponent(
	match: Types.DuelMatch
): (Types.DuelPlayerState?, Types.DuelPlayerState?)
	local myId = getLocalUserId()
	local p1 = match.players[1]
	local p2 = match.players[2]
	if p1 ~= nil and p1.userId == myId then
		return p1, p2
	elseif p2 ~= nil and p2.userId == myId then
		return p2, p1
	end
	return p1, p2
end

local function setLobbyStatus(text: string, isError: boolean?): ()
	statusMessage = text
	if lobbyStatusLabel ~= nil then
		lobbyStatusLabel.Text = statusMessage
		lobbyStatusLabel.TextColor3 = if isError == true
			then Colors.CrimsonDanger
			else Colors.SlateText
	end
end

local function updatePickers(): ()
	for grade, btn in pairs(gradeButtons) do
		local active = grade == selectedGrade
		btn.BackgroundColor3 = if active then Colors.PrimaryIndigo else Colors.SoftSurface
		btn.TextColor3 = if active then Colors.White else Colors.SlateText
	end
	for code, btn in pairs(subjectButtons) do
		local active = code == selectedSubject
		btn.BackgroundColor3 = if active then Colors.PrimaryTeal else Colors.SoftSurface
		btn.TextColor3 = if active then Colors.White else Colors.SlateText
	end
	if queueBtn ~= nil and queueBtnText ~= nil then
		if isQueued then
			queueBtn.BackgroundColor3 = Colors.CrimsonDanger
			queueBtnText.Text = "Batalkan Antrean"
		else
			queueBtn.BackgroundColor3 = Colors.PrimaryIndigo
			queueBtnText.Text = "Cari Lawan Duel"
		end
	end
end

local function updateAnswerFeedback(): ()
	if answerFeedbackLabel ~= nil then
		answerFeedbackLabel.Text = feedbackText
		answerFeedbackLabel.TextColor3 = feedbackColor
		answerFeedbackLabel.Visible = feedbackText ~= ""
	end
end

local function styleAnswerButtons(
	locked: boolean,
	selectedIdx: number?,
	correctIdx: number?,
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
		elseif correctIdx ~= nil and correctIdx == i then
			bg = Colors.EmeraldSuccess
			fg = Colors.White
		elseif locked then
			bg = Colors.SoftSurface
			fg = Colors.SlateMuted
		end

		btn.BackgroundColor3 = bg
		lbl.TextColor3 = fg
	end
end

local function refreshNearbyPlayers(): ()
	local list = playersListFrame
	if list == nil then
		return
	end
	for _, child in ipairs(list:GetChildren()) do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	local lp = Players.LocalPlayer
	local count = 0
	for _, other in ipairs(Players:GetPlayers()) do
		if lp ~= nil and other.UserId == lp.UserId then
			continue
		end
		count += 1
		local row = Instance.new("Frame")
		row.Name = "PlayerRow_" .. tostring(other.UserId)
		row.LayoutOrder = count
		row.Size = UDim2.new(1, 0, 0, 38)
		row.BackgroundColor3 = Colors.SoftSurface
		row.BorderSizePixel = 0
		row.Parent = list
		addCorner(row, 8)

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Name = "PlayerName"
		nameLbl.BackgroundTransparency = 1
		nameLbl.Position = UDim2.fromScale(0.03, 0)
		nameLbl.Size = UDim2.fromScale(0.62, 1)
		nameLbl.Text = if other.DisplayName ~= "" then other.DisplayName else other.Name
		nameLbl.TextColor3 = Colors.SlateText
		nameLbl.TextSize = 13
		nameLbl.Font = Enum.Font.GothamMedium
		nameLbl.TextXAlignment = Enum.TextXAlignment.Left
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl.Parent = row

		local inviteBtn = Instance.new("TextButton")
		inviteBtn.Name = "InviteBtn"
		inviteBtn.AnchorPoint = Vector2.new(1, 0.5)
		inviteBtn.Position = UDim2.fromScale(0.97, 0.5)
		inviteBtn.Size = UDim2.fromScale(0.28, 0.78)
		inviteBtn.BackgroundColor3 = Colors.PrimaryTeal
		inviteBtn.BorderSizePixel = 0
		inviteBtn.Text = "Tantang"
		inviteBtn.TextColor3 = Colors.White
		inviteBtn.TextSize = 12
		inviteBtn.Font = Enum.Font.GothamBold
		inviteBtn.Parent = row
		addCorner(inviteBtn, 6)

		local targetId = other.UserId
		local targetName = nameLbl.Text
		inviteBtn.Activated:Connect(function()
			if isBusy or remotesRef == nil or remotesRef.DuelInvite == nil then
				return
			end
			isBusy = true
			playSfx("invite")
			setLobbyStatus("Mengirim undangan ke " .. targetName .. "...", false)
			task.spawn(function()
				local ok, res = pcall(function()
					return remotesRef.DuelInvite:InvokeServer(
						targetId,
						selectedGrade,
						selectedSubject
					)
				end)
				isBusy = false
				if not screenGui or not screenGui.Parent then
					return
				end
				if ok and type(res) == "table" then
					setLobbyStatus(
						if type(res.message) == "string"
							then res.message
							else "Undangan dikirim.",
						res.ok ~= true
					)
				else
					setLobbyStatus("Gagal mengirim undangan duel.", true)
				end
			end)
		end)
	end

	if count == 0 then
		local empty = Instance.new("TextLabel")
		empty.Name = "EmptyPlayers"
		empty.Size = UDim2.new(1, 0, 0, 34)
		empty.BackgroundTransparency = 1
		empty.Text = "Belum ada pemain lain di server."
		empty.TextColor3 = Colors.SlateMuted
		empty.TextSize = 12
		empty.Font = Enum.Font.GothamMedium
		empty.Parent = list
	end
end

local function updateTimerVisuals(): ()
	local now = os.time()
	local remaining = math.max(0, activeTimerEndsAt - now)
	local ratio = if activeTimerTotal > 0 then math.clamp(remaining / activeTimerTotal, 0, 1) else 0
	local secInt = math.ceil(remaining)

	if pendingInvite ~= nil and invitePopup ~= nil and invitePopup.Visible then
		local inviteRem = math.max(0, pendingInvite.roundEndsAt - now)
		if inviteTimerLabel ~= nil then
			inviteTimerLabel.Text = string.format("Kedaluwarsa dalam %dd", math.ceil(inviteRem))
		end
	end

	local match = currentMatch
	if match == nil then
		return
	end

	if match.status == "countdown" then
		if countdownNumberLabel ~= nil then
			countdownNumberLabel.Text = if secInt > 0 then tostring(secInt) else "MULAI!"
		end
		if countdownBarFill ~= nil then
			countdownBarFill.Size = UDim2.fromScale(ratio, 1)
		end
		if secInt ~= lastCountdownSec then
			lastCountdownSec = secInt
			if secInt > 0 then
				playSfx("countdown")
			end
		end
	elseif match.status == "playing" or match.status == "sudden_death" then
		if roundTimerLabel ~= nil then
			roundTimerLabel.Text = string.format("%dd", secInt)
			roundTimerLabel.TextColor3 = if secInt <= 5
				then Colors.CrimsonDanger
				else Colors.SlateText
		end
		if roundTimerFill ~= nil then
			roundTimerFill.Size = UDim2.fromScale(ratio, 1)
			roundTimerFill.BackgroundColor3 = if secInt <= 5
				then Colors.CrimsonDanger
				else Colors.PrimaryTeal
		end
	end
end

local function ensureTimerRunning(): ()
	local needsTimer = pendingInvite ~= nil
	if currentMatch ~= nil then
		local st = currentMatch.status
		if st == "countdown" or st == "playing" or st == "sudden_death" then
			needsTimer = true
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

local function showPanel(mode: "lobby" | "countdown" | "playing" | "finished"): ()
	if lobbyPanel ~= nil then
		lobbyPanel.Visible = mode == "lobby"
	end
	if countdownPanel ~= nil then
		countdownPanel.Visible = mode == "countdown"
	end
	if playingPanel ~= nil then
		playingPanel.Visible = mode == "playing"
	end
	if finishedPanel ~= nil then
		finishedPanel.Visible = mode == "finished"
	end
end

local function renderInvitePopup(): ()
	local popup = invitePopup
	if popup == nil then
		return
	end
	local invite = pendingInvite
	if invite == nil then
		popup.Visible = false
		return
	end

	local inviter = invite.players[1]
	local inviterName = if inviter ~= nil then inviter.displayName else "Pemain"
	if inviteInfoLabel ~= nil then
		inviteInfoLabel.Text = string.format(
			"%s mengajak duel Kelas %d • %s",
			inviterName,
			invite.grade,
			getSubjectLabel(invite.subject)
		)
	end
	popup.Visible = true
	updateTimerVisuals()
	ensureTimerRunning()
end

local function renderMatch(match: Types.DuelMatch?): ()
	if match == nil or match.status == "idle" then
		showPanel("lobby")
		updatePickers()
		refreshNearbyPlayers()
		ensureTimerRunning()
		return
	end

	local me, opp = getMyAndOpponent(match)
	if opp ~= nil then
		lastOpponentUserId = opp.userId
		lastOpponentName = opp.displayName
	end

	if match.status == "invited" then
		local inviter = match.players[1]
		local isInviter = inviter ~= nil and inviter.userId == getLocalUserId()
		if isInviter then
			pendingInvite = nil
			setLobbyStatus(
				"Menunggu "
					.. (if opp ~= nil then opp.displayName else "lawan")
					.. " merespons undangan...",
				false
			)
			showPanel("lobby")
		else
			pendingInvite = match
			playSfx("invite")
		end
		renderInvitePopup()
		ensureTimerRunning()
		return
	end

	-- Match is active or finished; clear invite popup if matching
	if pendingInvite ~= nil and pendingInvite.matchId == match.matchId then
		pendingInvite = nil
		renderInvitePopup()
	end

	if match.status == "countdown" then
		isQueued = false
		lastPlayedMatchId = match.matchId
		activeTimerEndsAt = match.roundEndsAt
		activeTimerTotal = Config.DUEL_CONFIG.countdownSeconds
		lastCountdownSec = -1
		if countdownMatchLabel ~= nil then
			local aName = if me ~= nil then me.displayName else "Kamu"
			local bName = if opp ~= nil then opp.displayName else "Lawan"
			countdownMatchLabel.Text = string.format(
				"%s  VS  %s\nKelas %d • %s",
				aName,
				bName,
				match.grade,
				getSubjectLabel(match.subject)
			)
		end
		showPanel("countdown")
		if not isOpen then
			DuelUI.open()
		end
		updateTimerVisuals()
		ensureTimerRunning()
		return
	end

	if match.status == "playing" or match.status == "sudden_death" then
		isQueued = false
		local q = match.currentQuestion
		activeTimerEndsAt = match.roundEndsAt
		activeTimerTotal = if q ~= nil and q.timeLimitSeconds > 0
			then q.timeLimitSeconds
			else DEFAULT_ROUND_SECONDS

		local isNewRound = answeredMatchId ~= match.matchId
			or answeredRoundIndex ~= match.roundIndex
		if isNewRound then
			feedbackText = ""
			feedbackColor = Colors.SlateMuted
		end

		if roundBadgeLabel ~= nil then
			if match.isSuddenDeath then
				roundBadgeLabel.Text = "SUDDEN DEATH!"
				roundBadgeLabel.TextColor3 = Colors.CrimsonDanger
			else
				roundBadgeLabel.Text = string.format(
					"Ronde %d / %d",
					match.roundIndex,
					match.totalRounds
				)
				roundBadgeLabel.TextColor3 = Colors.PrimaryIndigo
			end
		end

		local scoreA = if me ~= nil then me.score else 0
		local scoreB = if opp ~= nil then opp.score else 0
		local maxScore = math.max(100, scoreA, scoreB)

		if playerANameLabel ~= nil then
			local streakA = if me ~= nil and me.streak >= 2
				then string.format(" (🔥%d)", me.streak)
				else ""
			playerANameLabel.Text = (if me ~= nil then me.displayName else "Kamu") .. streakA
		end
		if playerAScoreLabel ~= nil then
			playerAScoreLabel.Text = tostring(scoreA)
		end
		if playerABarFill ~= nil then
			playerABarFill.Size = UDim2.fromScale(math.clamp(scoreA / maxScore, 0.04, 1), 1)
		end

		if playerBNameLabel ~= nil then
			local streakB = if opp ~= nil and opp.streak >= 2
				then string.format(" (🔥%d)", opp.streak)
				else ""
			playerBNameLabel.Text = (if opp ~= nil then opp.displayName else "Lawan") .. streakB
		end
		if playerBScoreLabel ~= nil then
			playerBScoreLabel.Text = tostring(scoreB)
		end
		if playerBBarFill ~= nil then
			playerBBarFill.Size = UDim2.fromScale(math.clamp(scoreB / maxScore, 0.04, 1), 1)
		end

		if q ~= nil then
			if questionTopicLabel ~= nil then
				questionTopicLabel.Text = string.format(
					"Kelas %d • %s • %s",
					q.grade,
					getSubjectLabel(q.subject),
					q.topic
				)
			end
			if questionPromptLabel ~= nil then
				questionPromptLabel.Text = q.prompt
			end
			for i = 1, 4 do
				local lbl = answerLabels[i]
				if lbl ~= nil then
					local opt = q.options[i] or "-"
					lbl.Text = string.format("%s. %s", OPTION_LETTERS[i], opt)
				end
			end
		end

		local alreadyAnswered = answeredMatchId == match.matchId
			and answeredRoundIndex == match.roundIndex
		if not alreadyAnswered then
			styleAnswerButtons(false, nil, nil, nil)
		end
		updateAnswerFeedback()
		showPanel("playing")
		if not isOpen then
			DuelUI.open()
		end
		updateTimerVisuals()
		ensureTimerRunning()
		return
	end

	if match.status == "finished" then
		isQueued = false
		stopTimer()
		local myId = getLocalUserId()
		local title = "Seri!"
		local subtitle = "Skor kalian imbang."
		local titleColor = Colors.GoldTrophy
		if match.winnerUserId == nil then
			if lastPlayedMatchId ~= match.matchId and match.roundIndex == 0 then
				-- Expired/declined invite
				setLobbyStatus("Undangan duel berakhir atau ditolak.", false)
				currentMatch = nil
				showPanel("lobby")
				updatePickers()
				return
			end
			playSfx("draw")
		elseif match.winnerUserId == myId then
			title = "Kamu Menang!"
			subtitle = "Hebat! Terus pertahankan prestasimu."
			titleColor = Colors.EmeraldSuccessDark
			playSfx("win")
		else
			title = "Tetap Semangat!"
			subtitle = "Belajar lagi lalu coba rematch."
			titleColor = Colors.CrimsonDanger
			playSfx("lose")
		end

		if finishedTitleLabel ~= nil then
			finishedTitleLabel.Text = title
			finishedTitleLabel.TextColor3 = titleColor
		end
		if finishedSubtitleLabel ~= nil then
			finishedSubtitleLabel.Text = subtitle
		end
		if finishedScoreALabel ~= nil then
			finishedScoreALabel.Text = string.format(
				"%s\n%d Poin",
				if me ~= nil then me.displayName else "Kamu",
				if me ~= nil then me.score else 0
			)
		end
		if finishedScoreBLabel ~= nil then
			finishedScoreBLabel.Text = string.format(
				"%s\n%d Poin",
				if opp ~= nil then opp.displayName else "Lawan",
				if opp ~= nil then opp.score else 0
			)
		end
		if rematchBtn ~= nil then
			rematchBtn.Visible = lastOpponentUserId ~= nil
		end
		showPanel("finished")
		if not isOpen then
			DuelUI.open()
		end
	end
end

local function submitAnswer(answerIndex: number): ()
	local match = currentMatch
	if match == nil or remotesRef == nil or remotesRef.DuelSubmitAnswer == nil then
		return
	end
	if match.status ~= "playing" and match.status ~= "sudden_death" then
		return
	end
	if answeredMatchId == match.matchId and answeredRoundIndex == match.roundIndex then
		return
	end
	if isBusy then
		return
	end

	isBusy = true
	answeredMatchId = match.matchId
	answeredRoundIndex = match.roundIndex
	styleAnswerButtons(true, answerIndex, nil, nil)
	feedbackText = "Mengirim jawaban..."
	feedbackColor = Colors.SlateMuted
	updateAnswerFeedback()

	local matchId = match.matchId
	local roundIndex = match.roundIndex
	task.spawn(function()
		local ok, res = pcall(function()
			return remotesRef.DuelSubmitAnswer:InvokeServer(matchId, roundIndex, answerIndex)
		end)
		isBusy = false
		if not screenGui or not screenGui.Parent then
			return
		end
		if ok and type(res) == "table" then
			if res.ok == true then
				local isCorrect = res.correct == true
				local pts = if type(res.pointsAdded) == "number" then res.pointsAdded else 0
				styleAnswerButtons(true, answerIndex, nil, isCorrect)
				if isCorrect then
					playSfx("correct")
					feedbackText = string.format("Benar! +%d poin. Menunggu lawan...", pts)
					feedbackColor = Colors.EmeraldSuccessDark
				else
					playSfx("wrong")
					feedbackText = "Kurang tepat. Menunggu lawan..."
					feedbackColor = Colors.CrimsonDanger
				end
				updateAnswerFeedback()
				if type(res.match) == "table" then
					currentMatch = res.match :: Types.DuelMatch
					renderMatch(currentMatch)
				end
			else
				answeredMatchId = ""
				answeredRoundIndex = -1
				styleAnswerButtons(false, nil, nil, nil)
				feedbackText = if type(res.message) == "string"
					then res.message
					else "Jawaban belum diterima."
				feedbackColor = Colors.CrimsonDanger
				updateAnswerFeedback()
			end
		else
			answeredMatchId = ""
			answeredRoundIndex = -1
			styleAnswerButtons(false, nil, nil, nil)
			feedbackText = "Gagal mengirim jawaban."
			feedbackColor = Colors.CrimsonDanger
			updateAnswerFeedback()
		end
	end)
end

local function toggleQueue(): ()
	if isBusy or remotesRef == nil then
		return
	end
	if isQueued then
		if remotesRef.DuelLeaveQueue == nil then
			return
		end
		isBusy = true
		playSfx("click")
		setLobbyStatus("Keluar dari antrean...", false)
		task.spawn(function()
			local ok, res = pcall(function()
				return remotesRef.DuelLeaveQueue:InvokeServer()
			end)
			isBusy = false
			if not screenGui or not screenGui.Parent then
				return
			end
			isQueued = false
			updatePickers()
			if ok and type(res) == "table" and type(res.message) == "string" then
				setLobbyStatus(res.message, res.ok ~= true)
			else
				setLobbyStatus("Berhasil keluar dari antrean.", false)
			end
		end)
		return
	end

	if remotesRef.DuelJoinQueue == nil then
		setLobbyStatus("Layanan antrean duel belum siap.", true)
		return
	end
	isBusy = true
	playSfx("click")
	setLobbyStatus("Masuk antrean duel...", false)
	task.spawn(function()
		local ok, res = pcall(function()
			return remotesRef.DuelJoinQueue:InvokeServer(selectedGrade, selectedSubject)
		end)
		isBusy = false
		if not screenGui or not screenGui.Parent then
			return
		end
		if ok and type(res) == "table" then
			if res.matched == true then
				isQueued = false
				setLobbyStatus("Lawan ditemukan! Bersiap...", false)
			elseif res.queued == true or res.ok == true then
				isQueued = true
				setLobbyStatus(
					if type(res.message) == "string"
						then res.message
						else "Mencari lawan duel...",
					false
				)
			else
				isQueued = false
				setLobbyStatus(
					if type(res.message) == "string"
						then res.message
						else "Gagal masuk antrean.",
					true
				)
			end
		else
			isQueued = false
			setLobbyStatus("Gagal menghubungi server duel.", true)
		end
		updatePickers()
	end)
end

local function respondInvite(accept: boolean): ()
	local invite = pendingInvite
	if invite == nil or isBusy or remotesRef == nil or remotesRef.DuelRespond == nil then
		return
	end
	isBusy = true
	playSfx("click")
	local matchId = invite.matchId
	task.spawn(function()
		local ok, res = pcall(function()
			return remotesRef.DuelRespond:InvokeServer(matchId, accept)
		end)
		isBusy = false
		if not screenGui or not screenGui.Parent then
			return
		end
		pendingInvite = nil
		renderInvitePopup()
		if ok and type(res) == "table" and res.ok ~= true then
			setLobbyStatus(
				if type(res.message) == "string"
					then res.message
					else "Undangan sudah tidak berlaku.",
				true
			)
		end
	end)
end

local function requestRematch(): ()
	local oppId = lastOpponentUserId
	if oppId == nil or isBusy or remotesRef == nil or remotesRef.DuelInvite == nil then
		currentMatch = nil
		renderMatch(nil)
		return
	end
	isBusy = true
	playSfx("invite")
	task.spawn(function()
		local ok, res = pcall(function()
			return remotesRef.DuelInvite:InvokeServer(oppId, selectedGrade, selectedSubject)
		end)
		isBusy = false
		if not screenGui or not screenGui.Parent then
			return
		end
		currentMatch = nil
		if ok and type(res) == "table" then
			setLobbyStatus(
				if type(res.message) == "string"
					then res.message
					else "Undangan rematch dikirim ke " .. lastOpponentName .. ".",
				res.ok ~= true
			)
		else
			setLobbyStatus("Gagal mengirim undangan rematch.", true)
		end
		renderMatch(nil)
	end)
end

function DuelUI.open(): ()
	if backdropFrame == nil then
		return
	end
	isOpen = true
	backdropFrame.Visible = true
	playSfx("open")
	if currentMatch == nil or currentMatch.status == "idle" or currentMatch.status == "invited" then
		refreshNearbyPlayers()
		updatePickers()
		showPanel("lobby")
	end
end

function DuelUI.close(): ()
	isOpen = false
	if backdropFrame ~= nil then
		backdropFrame.Visible = false
	end
	playSfx("close")
end

function DuelUI.toggle(): ()
	if isOpen then
		DuelUI.close()
	else
		DuelUI.open()
	end
end

function DuelUI.init(remotes: any, opts: any?): ()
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
	isQueued = false
	currentMatch = nil
	pendingInvite = nil
	answeredMatchId = ""
	answeredRoundIndex = -1
	table.clear(gradeButtons)
	table.clear(subjectButtons)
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
	gui.DisplayOrder = 22
	gui.IgnoreGuiInset = false
	gui.Parent = playerGui
	screenGui = gui

	-- Floating incoming invite popup (visible even when main modal is closed)
	local popup = Instance.new("Frame")
	popup.Name = "DuelInvitePopup"
	popup.AnchorPoint = Vector2.new(0.5, 0)
	popup.Position = UDim2.fromScale(0.5, 0.12)
	popup.Size = UDim2.fromScale(0.84, 0.16)
	popup.BackgroundColor3 = Colors.CreamCard
	popup.BorderSizePixel = 0
	popup.Visible = false
	popup.Parent = gui
	addCorner(popup, 14)
	addStroke(popup, Colors.PrimaryIndigo, 2)
	local popupConstraint = Instance.new("UISizeConstraint")
	popupConstraint.MaxSize = Vector2.new(400, 128)
	popupConstraint.MinSize = Vector2.new(260, 108)
	popupConstraint.Parent = popup
	addPadding(popup, 10, 12, 10, 12)
	invitePopup = popup

	local invTitle = Instance.new("TextLabel")
	invTitle.Name = "InviteTitle"
	invTitle.Size = UDim2.fromScale(0.65, 0.24)
	invTitle.BackgroundTransparency = 1
	invTitle.Text = "Undangan Duel 1v1"
	invTitle.TextColor3 = Colors.PrimaryIndigoDark
	invTitle.TextSize = 15
	invTitle.Font = Enum.Font.GothamBold
	invTitle.TextXAlignment = Enum.TextXAlignment.Left
	invTitle.Parent = popup

	local invTimer = Instance.new("TextLabel")
	invTimer.Name = "InviteTimer"
	invTimer.AnchorPoint = Vector2.new(1, 0)
	invTimer.Position = UDim2.fromScale(1, 0)
	invTimer.Size = UDim2.fromScale(0.35, 0.24)
	invTimer.BackgroundTransparency = 1
	invTimer.Text = "20d"
	invTimer.TextColor3 = Colors.CrimsonDanger
	invTimer.TextSize = 12
	invTimer.Font = Enum.Font.GothamBold
	invTimer.TextXAlignment = Enum.TextXAlignment.Right
	invTimer.Parent = popup
	inviteTimerLabel = invTimer

	local invInfo = Instance.new("TextLabel")
	invInfo.Name = "InviteInfo"
	invInfo.Position = UDim2.fromScale(0, 0.25)
	invInfo.Size = UDim2.fromScale(1, 0.30)
	invInfo.BackgroundTransparency = 1
	invInfo.Text = "Pemain mengajak duel..."
	invInfo.TextColor3 = Colors.SlateText
	invInfo.TextSize = 13
	invInfo.Font = Enum.Font.GothamMedium
	invInfo.TextWrapped = true
	invInfo.TextXAlignment = Enum.TextXAlignment.Left
	invInfo.Parent = popup
	inviteInfoLabel = invInfo

	local invActions = Instance.new("Frame")
	invActions.Name = "InviteActions"
	invActions.Position = UDim2.fromScale(0, 0.62)
	invActions.Size = UDim2.fromScale(1, 0.38)
	invActions.BackgroundTransparency = 1
	invActions.Parent = popup

	local acceptBtn = Instance.new("TextButton")
	acceptBtn.Name = "AcceptButton"
	acceptBtn.Size = UDim2.fromScale(0.48, 1)
	acceptBtn.BackgroundColor3 = Colors.EmeraldSuccess
	acceptBtn.BorderSizePixel = 0
	acceptBtn.Text = "Terima"
	acceptBtn.TextColor3 = Colors.White
	acceptBtn.TextSize = 14
	acceptBtn.Font = Enum.Font.GothamBold
	acceptBtn.Parent = invActions
	addCorner(acceptBtn, 8)
	trackConn(acceptBtn.Activated:Connect(function()
		respondInvite(true)
	end))

	local declineBtn = Instance.new("TextButton")
	declineBtn.Name = "DeclineButton"
	declineBtn.AnchorPoint = Vector2.new(1, 0)
	declineBtn.Position = UDim2.fromScale(1, 0)
	declineBtn.Size = UDim2.fromScale(0.48, 1)
	declineBtn.BackgroundColor3 = Colors.CrimsonDanger
	declineBtn.BorderSizePixel = 0
	declineBtn.Text = "Tolak"
	declineBtn.TextColor3 = Colors.White
	declineBtn.TextSize = 14
	declineBtn.Font = Enum.Font.GothamBold
	declineBtn.Parent = invActions
	addCorner(declineBtn, 8)
	trackConn(declineBtn.Activated:Connect(function()
		respondInvite(false)
	end))

	-- Modal backdrop
	local backdrop = Instance.new("Frame")
	backdrop.Name = "DuelBackdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Colors.DarkBackdrop
	backdrop.BackgroundTransparency = 0.42
	backdrop.BorderSizePixel = 0
	backdrop.Visible = false
	backdrop.Parent = gui
	backdropFrame = backdrop

	local modal = Instance.new("Frame")
	modal.Name = "DuelCard"
	modal.AnchorPoint = Vector2.new(0.5, 0.5)
	modal.Position = UDim2.fromScale(0.5, 0.5)
	modal.Size = UDim2.fromScale(0.92, 0.86)
	modal.BackgroundColor3 = Colors.CreamCard
	modal.BorderSizePixel = 0
	modal.ClipsDescendants = true
	modal.Parent = backdrop
	addCorner(modal, 16)
	addStroke(modal, Colors.CreamCardBorder, 1.5)
	local modalConstraint = Instance.new("UISizeConstraint")
	modalConstraint.MaxSize = Vector2.new(540, 560)
	modalConstraint.MinSize = Vector2.new(280, 380)
	modalConstraint.Parent = modal

	-- Header
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.fromScale(1, 0.11)
	header.BackgroundColor3 = Colors.PrimaryIndigo
	header.BorderSizePixel = 0
	header.Parent = modal
	addGradient(header, Colors.PrimaryIndigo, Colors.PrimaryIndigoDark, 0)

	local headerTitle = Instance.new("TextLabel")
	headerTitle.Name = "Title"
	headerTitle.BackgroundTransparency = 1
	headerTitle.Position = UDim2.fromScale(0.04, 0)
	headerTitle.Size = UDim2.fromScale(0.72, 1)
	headerTitle.Text = "Duel Cerdas 1v1"
	headerTitle.TextColor3 = Colors.White
	headerTitle.TextSize = 18
	headerTitle.Font = Enum.Font.GothamBold
	headerTitle.TextXAlignment = Enum.TextXAlignment.Left
	headerTitle.Parent = header

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseButton"
	closeBtn.AnchorPoint = Vector2.new(1, 0.5)
	closeBtn.Position = UDim2.fromScale(0.97, 0.5)
	closeBtn.Size = UDim2.fromScale(0.18, 0.68)
	closeBtn.BackgroundColor3 = Colors.White
	closeBtn.BorderSizePixel = 0
	closeBtn.Text = "Tutup"
	closeBtn.TextColor3 = Colors.PrimaryIndigoDark
	closeBtn.TextSize = 13
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.Parent = header
	addCorner(closeBtn, 8)
	trackConn(closeBtn.Activated:Connect(function()
		DuelUI.close()
	end))

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Position = UDim2.fromScale(0, 0.11)
	body.Size = UDim2.fromScale(1, 0.89)
	body.BackgroundTransparency = 1
	body.Parent = modal
	addPadding(body, 12, 14, 12, 14)

	-- 1. LOBBY / QUEUE PANEL
	local lobby = Instance.new("Frame")
	lobby.Name = "LobbyPanel"
	lobby.Size = UDim2.fromScale(1, 1)
	lobby.BackgroundTransparency = 1
	lobby.Parent = body
	lobbyPanel = lobby

	local statusBox = Instance.new("Frame")
	statusBox.Name = "StatusBox"
	statusBox.Size = UDim2.fromScale(1, 0.10)
	statusBox.BackgroundColor3 = Colors.SoftSurface
	statusBox.BorderSizePixel = 0
	statusBox.Parent = lobby
	addCorner(statusBox, 10)
	addStroke(statusBox, Colors.SoftBorder, 1)
	addPadding(statusBox, 4, 10, 4, 10)

	local statusLbl = Instance.new("TextLabel")
	statusLbl.Name = "StatusLabel"
	statusLbl.Size = UDim2.fromScale(1, 1)
	statusLbl.BackgroundTransparency = 1
	statusLbl.Text = statusMessage
	statusLbl.TextColor3 = Colors.SlateText
	statusLbl.TextSize = 13
	statusLbl.Font = Enum.Font.GothamMedium
	statusLbl.TextWrapped = true
	statusLbl.TextXAlignment = Enum.TextXAlignment.Left
	statusLbl.Parent = statusBox
	lobbyStatusLabel = statusLbl

	local gradeHeader = Instance.new("TextLabel")
	gradeHeader.Position = UDim2.fromScale(0, 0.12)
	gradeHeader.Size = UDim2.fromScale(1, 0.06)
	gradeHeader.BackgroundTransparency = 1
	gradeHeader.Text = "Pilih Kelas (1 - 6)"
	gradeHeader.TextColor3 = Colors.SlateText
	gradeHeader.TextSize = 13
	gradeHeader.Font = Enum.Font.GothamBold
	gradeHeader.TextXAlignment = Enum.TextXAlignment.Left
	gradeHeader.Parent = lobby

	local gradeRow = Instance.new("Frame")
	gradeRow.Name = "GradePicker"
	gradeRow.Position = UDim2.fromScale(0, 0.18)
	gradeRow.Size = UDim2.fromScale(1, 0.10)
	gradeRow.BackgroundTransparency = 1
	gradeRow.Parent = lobby

	local gradeLayout = Instance.new("UIListLayout")
	gradeLayout.FillDirection = Enum.FillDirection.Horizontal
	gradeLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	gradeLayout.Padding = UDim.new(0.016, 0)
	gradeLayout.Parent = gradeRow

	for g = Config.MIN_GRADE, Config.MAX_GRADE do
		local gBtn = Instance.new("TextButton")
		gBtn.Name = "Grade_" .. tostring(g)
		gBtn.Size = UDim2.fromScale(0.153, 1)
		gBtn.BackgroundColor3 = Colors.SoftSurface
		gBtn.BorderSizePixel = 0
		gBtn.Text = "K" .. tostring(g)
		gBtn.TextColor3 = Colors.SlateText
		gBtn.TextSize = 14
		gBtn.Font = Enum.Font.GothamBold
		gBtn.Parent = gradeRow
		addCorner(gBtn, 8)
		addStroke(gBtn, Colors.SoftBorder, 1)
		gradeButtons[g] = gBtn
		trackConn(gBtn.Activated:Connect(function()
			if isQueued then
				return
			end
			selectedGrade = g
			playSfx("click")
			updatePickers()
		end))
	end

	local subjectHeader = Instance.new("TextLabel")
	subjectHeader.Position = UDim2.fromScale(0, 0.30)
	subjectHeader.Size = UDim2.fromScale(1, 0.06)
	subjectHeader.BackgroundTransparency = 1
	subjectHeader.Text = "Pilih Mata Pelajaran"
	subjectHeader.TextColor3 = Colors.SlateText
	subjectHeader.TextSize = 13
	subjectHeader.Font = Enum.Font.GothamBold
	subjectHeader.TextXAlignment = Enum.TextXAlignment.Left
	subjectHeader.Parent = lobby

	local subjectScroll = Instance.new("ScrollingFrame")
	subjectScroll.Name = "SubjectPicker"
	subjectScroll.Position = UDim2.fromScale(0, 0.36)
	subjectScroll.Size = UDim2.fromScale(1, 0.14)
	subjectScroll.BackgroundTransparency = 1
	subjectScroll.BorderSizePixel = 0
	subjectScroll.ScrollBarThickness = 4
	subjectScroll.AutomaticCanvasSize = Enum.AutomaticSize.X
	subjectScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	subjectScroll.ScrollingDirection = Enum.ScrollingDirection.X
	subjectScroll.Parent = lobby

	local subjectLayout = Instance.new("UIListLayout")
	subjectLayout.FillDirection = Enum.FillDirection.Horizontal
	subjectLayout.Padding = UDim.new(0, 6)
	subjectLayout.Parent = subjectScroll

	for i, opt in ipairs(SUBJECT_OPTIONS) do
		local sBtn = Instance.new("TextButton")
		sBtn.Name = "Subj_" .. opt.code
		sBtn.LayoutOrder = i
		sBtn.Size = UDim2.new(0, 0, 0.85, 0)
		sBtn.AutomaticSize = Enum.AutomaticSize.X
		sBtn.BackgroundColor3 = Colors.SoftSurface
		sBtn.BorderSizePixel = 0
		sBtn.Text = opt.label
		sBtn.TextColor3 = Colors.SlateText
		sBtn.TextSize = 12
		sBtn.Font = Enum.Font.GothamBold
		sBtn.Parent = subjectScroll
		addCorner(sBtn, 8)
		addStroke(sBtn, Colors.SoftBorder, 1)
		addPadding(sBtn, 0, 12, 0, 12)
		subjectButtons[opt.code] = sBtn
		trackConn(sBtn.Activated:Connect(function()
			if isQueued then
				return
			end
			selectedSubject = opt.code
			playSfx("click")
			updatePickers()
		end))
	end

	local qBtn = Instance.new("TextButton")
	qBtn.Name = "QueueButton"
	qBtn.Position = UDim2.fromScale(0, 0.52)
	qBtn.Size = UDim2.fromScale(1, 0.12)
	qBtn.BackgroundColor3 = Colors.PrimaryIndigo
	qBtn.BorderSizePixel = 0
	qBtn.Text = ""
	qBtn.Parent = lobby
	addCorner(qBtn, 10)
	queueBtn = qBtn

	local qLbl = Instance.new("TextLabel")
	qLbl.Size = UDim2.fromScale(1, 1)
	qLbl.BackgroundTransparency = 1
	qLbl.Text = "Cari Lawan Duel"
	qLbl.TextColor3 = Colors.White
	qLbl.TextSize = 16
	qLbl.Font = Enum.Font.GothamBold
	qLbl.Parent = qBtn
	queueBtnText = qLbl
	trackConn(qBtn.Activated:Connect(toggleQueue))

	local inviteHeader = Instance.new("TextLabel")
	inviteHeader.Position = UDim2.fromScale(0, 0.67)
	inviteHeader.Size = UDim2.fromScale(0.7, 0.06)
	inviteHeader.BackgroundTransparency = 1
	inviteHeader.Text = "Atau Tantang Teman di Server"
	inviteHeader.TextColor3 = Colors.SlateText
	inviteHeader.TextSize = 13
	inviteHeader.Font = Enum.Font.GothamBold
	inviteHeader.TextXAlignment = Enum.TextXAlignment.Left
	inviteHeader.Parent = lobby

	local refreshBtn = Instance.new("TextButton")
	refreshBtn.Name = "RefreshPlayersButton"
	refreshBtn.AnchorPoint = Vector2.new(1, 0)
	refreshBtn.Position = UDim2.fromScale(1, 0.665)
	refreshBtn.Size = UDim2.fromScale(0.22, 0.065)
	refreshBtn.BackgroundColor3 = Colors.SoftSurface
	refreshBtn.BorderSizePixel = 0
	refreshBtn.Text = "Segarkan"
	refreshBtn.TextColor3 = Colors.PrimaryIndigo
	refreshBtn.TextSize = 11
	refreshBtn.Font = Enum.Font.GothamBold
	refreshBtn.Parent = lobby
	addCorner(refreshBtn, 6)
	trackConn(refreshBtn.Activated:Connect(refreshNearbyPlayers))

	local pScroll = Instance.new("ScrollingFrame")
	pScroll.Name = "PlayersList"
	pScroll.Position = UDim2.fromScale(0, 0.74)
	pScroll.Size = UDim2.fromScale(1, 0.26)
	pScroll.BackgroundColor3 = Colors.White
	pScroll.BorderSizePixel = 0
	pScroll.ScrollBarThickness = 4
	pScroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	pScroll.CanvasSize = UDim2.new(0, 0, 0, 0)
	pScroll.Parent = lobby
	addCorner(pScroll, 10)
	addStroke(pScroll, Colors.SoftBorder, 1)
	addPadding(pScroll, 6, 6, 6, 6)
	local pLayout = Instance.new("UIListLayout")
	pLayout.SortOrder = Enum.SortOrder.LayoutOrder
	pLayout.Padding = UDim.new(0, 5)
	pLayout.Parent = pScroll
	playersListFrame = pScroll

	-- 2. COUNTDOWN PANEL
	local cdPanel = Instance.new("Frame")
	cdPanel.Name = "CountdownPanel"
	cdPanel.Size = UDim2.fromScale(1, 1)
	cdPanel.BackgroundColor3 = Colors.DarkSurface
	cdPanel.BorderSizePixel = 0
	cdPanel.Visible = false
	cdPanel.Parent = body
	addCorner(cdPanel, 14)
	addGradient(cdPanel, Colors.PrimaryIndigoDark, Colors.DarkSurface, 90)
	countdownPanel = cdPanel

	local cdMatch = Instance.new("TextLabel")
	cdMatch.Name = "MatchInfo"
	cdMatch.Position = UDim2.fromScale(0.06, 0.14)
	cdMatch.Size = UDim2.fromScale(0.88, 0.20)
	cdMatch.BackgroundTransparency = 1
	cdMatch.Text = "Bersiap Duel!"
	cdMatch.TextColor3 = Colors.CreamCard
	cdMatch.TextSize = 18
	cdMatch.Font = Enum.Font.GothamBold
	cdMatch.TextWrapped = true
	cdMatch.Parent = cdPanel
	countdownMatchLabel = cdMatch

	local cdNum = Instance.new("TextLabel")
	cdNum.Name = "CountdownNumber"
	cdNum.Position = UDim2.fromScale(0.1, 0.36)
	cdNum.Size = UDim2.fromScale(0.8, 0.36)
	cdNum.BackgroundTransparency = 1
	cdNum.Text = "3"
	cdNum.TextColor3 = Colors.GoldTrophy
	cdNum.TextSize = 72
	cdNum.Font = Enum.Font.GothamBlack
	cdNum.Parent = cdPanel
	countdownNumberLabel = cdNum

	local cdTrack = Instance.new("Frame")
	cdTrack.Position = UDim2.fromScale(0.15, 0.78)
	cdTrack.Size = UDim2.fromScale(0.7, 0.04)
	cdTrack.BackgroundColor3 = Colors.DarkBackdrop
	cdTrack.BorderSizePixel = 0
	cdTrack.ClipsDescendants = true
	cdTrack.Parent = cdPanel
	addCorner(cdTrack, 8)

	local cdFill = Instance.new("Frame")
	cdFill.Size = UDim2.fromScale(1, 1)
	cdFill.BackgroundColor3 = Colors.GoldTrophy
	cdFill.BorderSizePixel = 0
	cdFill.Parent = cdTrack
	addCorner(cdFill, 8)
	countdownBarFill = cdFill

	-- 3. PLAYING PANEL
	local playPanel = Instance.new("Frame")
	playPanel.Name = "PlayingPanel"
	playPanel.Size = UDim2.fromScale(1, 1)
	playPanel.BackgroundTransparency = 1
	playPanel.Visible = false
	playPanel.Parent = body
	playingPanel = playPanel

	local topMeta = Instance.new("Frame")
	topMeta.Size = UDim2.fromScale(1, 0.08)
	topMeta.BackgroundTransparency = 1
	topMeta.Parent = playPanel

	local rBadge = Instance.new("TextLabel")
	rBadge.Size = UDim2.fromScale(0.55, 1)
	rBadge.BackgroundTransparency = 1
	rBadge.Text = "Ronde 1 / 5"
	rBadge.TextColor3 = Colors.PrimaryIndigo
	rBadge.TextSize = 15
	rBadge.Font = Enum.Font.GothamBold
	rBadge.TextXAlignment = Enum.TextXAlignment.Left
	rBadge.Parent = topMeta
	roundBadgeLabel = rBadge

	local rTimer = Instance.new("TextLabel")
	rTimer.AnchorPoint = Vector2.new(1, 0)
	rTimer.Position = UDim2.fromScale(1, 0)
	rTimer.Size = UDim2.fromScale(0.35, 1)
	rTimer.BackgroundTransparency = 1
	rTimer.Text = "15d"
	rTimer.TextColor3 = Colors.SlateText
	rTimer.TextSize = 15
	rTimer.Font = Enum.Font.GothamBold
	rTimer.TextXAlignment = Enum.TextXAlignment.Right
	rTimer.Parent = topMeta
	roundTimerLabel = rTimer

	local timerTrack = Instance.new("Frame")
	timerTrack.Position = UDim2.fromScale(0, 0.085)
	timerTrack.Size = UDim2.fromScale(1, 0.025)
	timerTrack.BackgroundColor3 = Colors.SoftBorder
	timerTrack.BorderSizePixel = 0
	timerTrack.ClipsDescendants = true
	timerTrack.Parent = playPanel
	addCorner(timerTrack, 6)

	local timerFill = Instance.new("Frame")
	timerFill.Size = UDim2.fromScale(1, 1)
	timerFill.BackgroundColor3 = Colors.PrimaryTeal
	timerFill.BorderSizePixel = 0
	timerFill.Parent = timerTrack
	addCorner(timerFill, 6)
	roundTimerFill = timerFill

	-- Both players' score progress bars
	local scoreRow = Instance.new("Frame")
	scoreRow.Name = "ScoreBars"
	scoreRow.Position = UDim2.fromScale(0, 0.13)
	scoreRow.Size = UDim2.fromScale(1, 0.14)
	scoreRow.BackgroundColor3 = Colors.White
	scoreRow.BorderSizePixel = 0
	scoreRow.Parent = playPanel
	addCorner(scoreRow, 10)
	addStroke(scoreRow, Colors.SoftBorder, 1)
	addPadding(scoreRow, 6, 10, 6, 10)

	local pAFrame = Instance.new("Frame")
	pAFrame.Size = UDim2.fromScale(0.47, 1)
	pAFrame.BackgroundTransparency = 1
	pAFrame.Parent = scoreRow

	local pAName = Instance.new("TextLabel")
	pAName.Size = UDim2.fromScale(0.72, 0.5)
	pAName.BackgroundTransparency = 1
	pAName.Text = "Kamu"
	pAName.TextColor3 = Colors.DuelPlayerA
	pAName.TextSize = 12
	pAName.Font = Enum.Font.GothamBold
	pAName.TextXAlignment = Enum.TextXAlignment.Left
	pAName.TextTruncate = Enum.TextTruncate.AtEnd
	pAName.Parent = pAFrame
	playerANameLabel = pAName

	local pAScore = Instance.new("TextLabel")
	pAScore.AnchorPoint = Vector2.new(1, 0)
	pAScore.Position = UDim2.fromScale(1, 0)
	pAScore.Size = UDim2.fromScale(0.28, 0.5)
	pAScore.BackgroundTransparency = 1
	pAScore.Text = "0"
	pAScore.TextColor3 = Colors.SlateText
	pAScore.TextSize = 13
	pAScore.Font = Enum.Font.GothamBold
	pAScore.TextXAlignment = Enum.TextXAlignment.Right
	pAScore.Parent = pAFrame
	playerAScoreLabel = pAScore

	local pATrack = Instance.new("Frame")
	pATrack.Position = UDim2.fromScale(0, 0.62)
	pATrack.Size = UDim2.fromScale(1, 0.30)
	pATrack.BackgroundColor3 = Colors.SoftSurface
	pATrack.BorderSizePixel = 0
	pATrack.ClipsDescendants = true
	pATrack.Parent = pAFrame
	addCorner(pATrack, 6)

	local pAFill = Instance.new("Frame")
	pAFill.Size = UDim2.fromScale(0.05, 1)
	pAFill.BackgroundColor3 = Colors.DuelPlayerA
	pAFill.BorderSizePixel = 0
	pAFill.Parent = pATrack
	addCorner(pAFill, 6)
	playerABarFill = pAFill

	local pBFrame = Instance.new("Frame")
	pBFrame.AnchorPoint = Vector2.new(1, 0)
	pBFrame.Position = UDim2.fromScale(1, 0)
	pBFrame.Size = UDim2.fromScale(0.47, 1)
	pBFrame.BackgroundTransparency = 1
	pBFrame.Parent = scoreRow

	local pBName = Instance.new("TextLabel")
	pBName.Size = UDim2.fromScale(0.72, 0.5)
	pBName.BackgroundTransparency = 1
	pBName.Text = "Lawan"
	pBName.TextColor3 = Colors.DuelPlayerB
	pBName.TextSize = 12
	pBName.Font = Enum.Font.GothamBold
	pBName.TextXAlignment = Enum.TextXAlignment.Left
	pBName.TextTruncate = Enum.TextTruncate.AtEnd
	pBName.Parent = pBFrame
	playerBNameLabel = pBName

	local pBScore = Instance.new("TextLabel")
	pBScore.AnchorPoint = Vector2.new(1, 0)
	pBScore.Position = UDim2.fromScale(1, 0)
	pBScore.Size = UDim2.fromScale(0.28, 0.5)
	pBScore.BackgroundTransparency = 1
	pBScore.Text = "0"
	pBScore.TextColor3 = Colors.SlateText
	pBScore.TextSize = 13
	pBScore.Font = Enum.Font.GothamBold
	pBScore.TextXAlignment = Enum.TextXAlignment.Right
	pBScore.Parent = pBFrame
	playerBScoreLabel = pBScore

	local pBTrack = Instance.new("Frame")
	pBTrack.Position = UDim2.fromScale(0, 0.62)
	pBTrack.Size = UDim2.fromScale(1, 0.30)
	pBTrack.BackgroundColor3 = Colors.SoftSurface
	pBTrack.BorderSizePixel = 0
	pBTrack.ClipsDescendants = true
	pBTrack.Parent = pBFrame
	addCorner(pBTrack, 6)

	local pBFill = Instance.new("Frame")
	pBFill.Size = UDim2.fromScale(0.05, 1)
	pBFill.BackgroundColor3 = Colors.DuelPlayerB
	pBFill.BorderSizePixel = 0
	pBFill.Parent = pBTrack
	addCorner(pBFill, 6)
	playerBBarFill = pBFill

	-- Question card
	local qCard = Instance.new("Frame")
	qCard.Position = UDim2.fromScale(0, 0.29)
	qCard.Size = UDim2.fromScale(1, 0.24)
	qCard.BackgroundColor3 = Colors.White
	qCard.BorderSizePixel = 0
	qCard.Parent = playPanel
	addCorner(qCard, 12)
	addStroke(qCard, Colors.CreamCardBorder, 1.2)
	addPadding(qCard, 8, 12, 8, 12)

	local qTopic = Instance.new("TextLabel")
	qTopic.Size = UDim2.fromScale(1, 0.22)
	qTopic.BackgroundTransparency = 1
	qTopic.Text = "Matematika"
	qTopic.TextColor3 = Colors.SlateMuted
	qTopic.TextSize = 11
	qTopic.Font = Enum.Font.GothamBold
	qTopic.TextXAlignment = Enum.TextXAlignment.Left
	qTopic.TextTruncate = Enum.TextTruncate.AtEnd
	qTopic.Parent = qCard
	questionTopicLabel = qTopic

	local qPrompt = Instance.new("TextLabel")
	qPrompt.Position = UDim2.fromScale(0, 0.24)
	qPrompt.Size = UDim2.fromScale(1, 0.76)
	qPrompt.BackgroundTransparency = 1
	qPrompt.Text = "Memuat soal..."
	qPrompt.TextColor3 = Colors.SlateText
	qPrompt.TextSize = 15
	qPrompt.Font = Enum.Font.GothamBold
	qPrompt.TextWrapped = true
	qPrompt.TextXAlignment = Enum.TextXAlignment.Left
	qPrompt.TextYAlignment = Enum.TextYAlignment.Center
	qPrompt.Parent = qCard
	questionPromptLabel = qPrompt

	-- 4 Answer buttons
	local optsFrame = Instance.new("Frame")
	optsFrame.Position = UDim2.fromScale(0, 0.55)
	optsFrame.Size = UDim2.fromScale(1, 0.37)
	optsFrame.BackgroundTransparency = 1
	optsFrame.Parent = playPanel

	local optsLayout = Instance.new("UIListLayout")
	optsLayout.Padding = UDim.new(0.03, 0)
	optsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	optsLayout.Parent = optsFrame

	for i = 1, 4 do
		local aBtn = Instance.new("TextButton")
		aBtn.Name = "Option_" .. tostring(i)
		aBtn.LayoutOrder = i
		aBtn.Size = UDim2.fromScale(1, 0.225)
		aBtn.BackgroundColor3 = Colors.White
		aBtn.BorderSizePixel = 0
		aBtn.Text = ""
		aBtn.Parent = optsFrame
		addCorner(aBtn, 10)
		addStroke(aBtn, Colors.SoftBorder, 1.2)
		addPadding(aBtn, 0, 10, 0, 12)

		local aLbl = Instance.new("TextLabel")
		aLbl.Size = UDim2.fromScale(1, 1)
		aLbl.BackgroundTransparency = 1
		aLbl.Text = OPTION_LETTERS[i] .. ". -"
		aLbl.TextColor3 = Colors.SlateText
		aLbl.TextSize = 14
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

	local fbLbl = Instance.new("TextLabel")
	fbLbl.Name = "AnswerFeedback"
	fbLbl.Position = UDim2.fromScale(0, 0.935)
	fbLbl.Size = UDim2.fromScale(1, 0.065)
	fbLbl.BackgroundTransparency = 1
	fbLbl.Text = ""
	fbLbl.TextColor3 = Colors.SlateMuted
	fbLbl.TextSize = 13
	fbLbl.Font = Enum.Font.GothamBold
	fbLbl.Visible = false
	fbLbl.Parent = playPanel
	answerFeedbackLabel = fbLbl

	-- 4. FINISHED PANEL
	local finPanel = Instance.new("Frame")
	finPanel.Name = "FinishedPanel"
	finPanel.Size = UDim2.fromScale(1, 1)
	finPanel.BackgroundTransparency = 1
	finPanel.Visible = false
	finPanel.Parent = body
	finishedPanel = finPanel

	local finTitle = Instance.new("TextLabel")
	finTitle.Position = UDim2.fromScale(0.05, 0.08)
	finTitle.Size = UDim2.fromScale(0.9, 0.14)
	finTitle.BackgroundTransparency = 1
	finTitle.Text = "Hasil Duel"
	finTitle.TextColor3 = Colors.PrimaryIndigoDark
	finTitle.TextSize = 26
	finTitle.Font = Enum.Font.GothamBlack
	finTitle.Parent = finPanel
	finishedTitleLabel = finTitle

	local finSub = Instance.new("TextLabel")
	finSub.Position = UDim2.fromScale(0.05, 0.22)
	finSub.Size = UDim2.fromScale(0.9, 0.10)
	finSub.BackgroundTransparency = 1
	finSub.Text = ""
	finSub.TextColor3 = Colors.SlateMuted
	finSub.TextSize = 14
	finSub.Font = Enum.Font.GothamMedium
	finSub.TextWrapped = true
	finSub.Parent = finPanel
	finishedSubtitleLabel = finSub

	local finScores = Instance.new("Frame")
	finScores.Position = UDim2.fromScale(0.05, 0.36)
	finScores.Size = UDim2.fromScale(0.9, 0.26)
	finScores.BackgroundColor3 = Colors.White
	finScores.BorderSizePixel = 0
	finScores.Parent = finPanel
	addCorner(finScores, 12)
	addStroke(finScores, Colors.CreamCardBorder, 1.5)

	local finA = Instance.new("TextLabel")
	finA.Size = UDim2.fromScale(0.5, 1)
	finA.BackgroundTransparency = 1
	finA.Text = "Kamu\n0 Poin"
	finA.TextColor3 = Colors.DuelPlayerA
	finA.TextSize = 18
	finA.Font = Enum.Font.GothamBold
	finA.TextWrapped = true
	finA.Parent = finScores
	finishedScoreALabel = finA

	local finB = Instance.new("TextLabel")
	finB.Position = UDim2.fromScale(0.5, 0)
	finB.Size = UDim2.fromScale(0.5, 1)
	finB.BackgroundTransparency = 1
	finB.Text = "Lawan\n0 Poin"
	finB.TextColor3 = Colors.DuelPlayerB
	finB.TextSize = 18
	finB.Font = Enum.Font.GothamBold
	finB.TextWrapped = true
	finB.Parent = finScores
	finishedScoreBLabel = finB

	local finActions = Instance.new("Frame")
	finActions.Position = UDim2.fromScale(0.05, 0.70)
	finActions.Size = UDim2.fromScale(0.9, 0.24)
	finActions.BackgroundTransparency = 1
	finActions.Parent = finPanel

	local rBtn = Instance.new("TextButton")
	rBtn.Name = "RematchButton"
	rBtn.Size = UDim2.fromScale(1, 0.45)
	rBtn.BackgroundColor3 = Colors.PrimaryIndigo
	rBtn.BorderSizePixel = 0
	rBtn.Text = "Rematch"
	rBtn.TextColor3 = Colors.White
	rBtn.TextSize = 15
	rBtn.Font = Enum.Font.GothamBold
	rBtn.Parent = finActions
	addCorner(rBtn, 10)
	rematchBtn = rBtn
	trackConn(rBtn.Activated:Connect(requestRematch))

	local backBtn = Instance.new("TextButton")
	backBtn.Name = "BackToQueueButton"
	backBtn.Position = UDim2.fromScale(0, 0.55)
	backBtn.Size = UDim2.fromScale(0.48, 0.45)
	backBtn.BackgroundColor3 = Colors.PrimaryTeal
	backBtn.BorderSizePixel = 0
	backBtn.Text = "Lobi Duel"
	backBtn.TextColor3 = Colors.White
	backBtn.TextSize = 14
	backBtn.Font = Enum.Font.GothamBold
	backBtn.Parent = finActions
	addCorner(backBtn, 10)
	trackConn(backBtn.Activated:Connect(function()
		playSfx("click")
		currentMatch = nil
		renderMatch(nil)
	end))

	local finCloseBtn = Instance.new("TextButton")
	finCloseBtn.Name = "FinishedCloseButton"
	finCloseBtn.AnchorPoint = Vector2.new(1, 0)
	finCloseBtn.Position = UDim2.fromScale(1, 0.55)
	finCloseBtn.Size = UDim2.fromScale(0.48, 0.45)
	finCloseBtn.BackgroundColor3 = Colors.SoftSurface
	finCloseBtn.BorderSizePixel = 0
	finCloseBtn.Text = "Tutup"
	finCloseBtn.TextColor3 = Colors.SlateText
	finCloseBtn.TextSize = 14
	finCloseBtn.Font = Enum.Font.GothamBold
	finCloseBtn.Parent = finActions
	addCorner(finCloseBtn, 10)
	trackConn(finCloseBtn.Activated:Connect(function()
		currentMatch = nil
		DuelUI.close()
	end))

	-- Wire DuelStateChanged
	if type(remotes) == "table" and remotes.DuelStateChanged ~= nil then
		local evt = remotes.DuelStateChanged
		if evt.OnClientEvent ~= nil then
			trackConn(evt.OnClientEvent:Connect(function(payload: any)
				if type(payload) ~= "table" then
					return
				end
				currentMatch = payload :: Types.DuelMatch
				renderMatch(currentMatch)
			end))
		end
	end

	-- Escape key closes modal
	trackConn(
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed or not isOpen then
				return
			end
			if input.KeyCode == Enum.KeyCode.Escape then
				DuelUI.close()
			end
		end)
	)

	-- Keep player list updated gently when lobby is open
	trackConn(Players.PlayerAdded:Connect(function()
		if isOpen and (currentMatch == nil or currentMatch.status == "idle") then
			refreshNearbyPlayers()
		end
	end))
	trackConn(Players.PlayerRemoving:Connect(function()
		if isOpen and (currentMatch == nil or currentMatch.status == "idle") then
			refreshNearbyPlayers()
		end
	end))

	trackConn(gui.Destroying:Connect(function()
		disconnectAll()
		screenGui = nil
		backdropFrame = nil
		lobbyPanel = nil
		countdownPanel = nil
		playingPanel = nil
		finishedPanel = nil
		invitePopup = nil
		lobbyStatusLabel = nil
		queueBtn = nil
		queueBtnText = nil
		playersListFrame = nil
		inviteInfoLabel = nil
		inviteTimerLabel = nil
		countdownNumberLabel = nil
		countdownMatchLabel = nil
		countdownBarFill = nil
		roundBadgeLabel = nil
		roundTimerLabel = nil
		roundTimerFill = nil
		playerANameLabel = nil
		playerAScoreLabel = nil
		playerABarFill = nil
		playerBNameLabel = nil
		playerBScoreLabel = nil
		playerBBarFill = nil
		questionTopicLabel = nil
		questionPromptLabel = nil
		answerFeedbackLabel = nil
		finishedTitleLabel = nil
		finishedSubtitleLabel = nil
		finishedScoreALabel = nil
		finishedScoreBLabel = nil
		rematchBtn = nil
		initialized = false
		isOpen = false
		isBusy = false
		isQueued = false
	end))

	updatePickers()
	renderMatch(nil)
end

return DuelUI
