--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local Types = require(Shared:WaitForChild("Types"))

local CompetitionUIHelpers = require(script.Parent:WaitForChild("CompetitionUIHelpers"))
local RemoteInvokeHelper = require(script.Parent:WaitForChild("RemoteInvokeHelper"))

export type InitOptions = {
	playSfx: ((key: string) -> ())?,
	onSfx: ((key: string) -> ())?,
	onClose: (() -> ())?,
}

local GUI_NAME = "VillageDramaGui"
local DISPLAY_ORDER = 16
local MIN_TOUCH = 44
local HEADER_HEIGHT = 54
local INVOKE_TIMEOUT = 10
local TIMER_INTERVAL_SEC = 1.0

local Colors = CompetitionUIHelpers.Colors
local UIv7 = SchoolPalette.UIv7
local DRAMA_ORANGE = UIv7.DramaOrange
local DRAMA_ORANGE_DARK = Color3.fromRGB(154, 52, 18)
local DRAMA_BG = UIv7.DramaBg
local DRAMA_SURFACE = Color3.fromRGB(62, 39, 30)
local DRAMA_BORDER = Color3.fromRGB(120, 72, 48)
local DRAMA_TEXT = Color3.fromRGB(255, 247, 237)
local DRAMA_MUTED = Color3.fromRGB(214, 184, 162)
local DRAMA_TRACK = Color3.fromRGB(84, 52, 38)

local addCorner = CompetitionUIHelpers.addCorner
local addPadding = CompetitionUIHelpers.addPadding
local addStroke = CompetitionUIHelpers.addStroke
local createButton = CompetitionUIHelpers.createButton
local createCard = CompetitionUIHelpers.createCard
local createLabel = CompetitionUIHelpers.createLabel
local createModalShell = CompetitionUIHelpers.createModalShell
local createProgressBar = CompetitionUIHelpers.createProgressBar
local setProgressBar = CompetitionUIHelpers.setProgressBar

local NODE_LABELS: { [string]: string } = table.freeze({
	taman_ayunan = "Taman Bermain",
	j2_pertigaan = "Pertigaan Jl. Samas",
	kebun_sekolah = "Kebun Sekolah",
	sawah_jalan_masuk = "Jalan Masuk Sawah",
	balai_dusun_depan = "Balai Dusun Cimpon",
	sd_gate_road = "Gerbang SD Cimpon",
})

local STATUS_STYLES = table.freeze({
	info = { bg = Color3.fromRGB(84, 52, 38), fg = DRAMA_TEXT },
	ok = { bg = Color3.fromRGB(20, 83, 45), fg = Color3.fromRGB(220, 252, 231) },
	err = { bg = Color3.fromRGB(127, 29, 29), fg = Color3.fromRGB(254, 226, 226) },
	warn = { bg = Color3.fromRGB(120, 53, 15), fg = Color3.fromRGB(254, 243, 199) },
})

local function makeIdleEvent(): Types.VillageDramaEvent
	return {
		active = false,
		scenarioId = "",
		title = "",
		description = "",
		nodeId = "",
		progress = 0,
		goal = 1,
		participants = 0,
		playerContributed = 0,
		endsAt = 0,
	}
end

local VillageDramaUI = {}

local initialized = false
local panelOpen = false
local isBusy = false
local remotesRef: any = nil
local sfxHook: ((key: string) -> ())? = nil
local onCloseHook: (() -> ())? = nil

local currentEvent: Types.VillageDramaEvent = makeIdleEvent()
local heartbeatAccum = 0

local screenGui: ScreenGui? = nil
local pillButton: TextButton? = nil
local pillTitleLabel: TextLabel? = nil
local pillMetaLabel: TextLabel? = nil
local shell: CompetitionUIHelpers.ModalShell? = nil
local statusBanner: TextLabel? = nil
local activeSection: Frame? = nil
local idleSection: Frame? = nil
local titleLabel: TextLabel? = nil
local descLabel: TextLabel? = nil
local locationLabel: TextLabel? = nil
local progressTextLabel: TextLabel? = nil
local timerLabel: TextLabel? = nil
local progressBar: CompetitionUIHelpers.ProgressBarRefs? = nil
local statsLabel: TextLabel? = nil
local helpButton: TextButton? = nil
local connections: { RBXScriptConnection } = {}

local function playSfx(key: string): ()
	if sfxHook ~= nil then
		pcall(sfxHook, key)
	end
end

local function addVList(parent: Instance, gap: number): UIListLayout
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, gap)
	layout.Parent = parent
	return layout
end

local function formatLocation(nodeId: string): string
	if nodeId == "" then
		return "-"
	end
	return NODE_LABELS[nodeId] or nodeId
end

local function formatProximityHint(): string
	if currentEvent.nodeId ~= "" then
		return string.format("Dekati %s untuk membantu.", formatLocation(currentEvent.nodeId))
	end
	return "Dekati lokasi kegiatan warga untuk membantu."
end

local function getRemainingSec(): number
	if not currentEvent.active or currentEvent.endsAt <= 0 then
		return 0
	end
	return math.max(0, math.ceil(currentEvent.endsAt - os.time()))
end

local function formatCountdown(sec: number): string
	local mins = math.floor(sec / 60)
	local rem = sec % 60
	if mins > 0 then
		return string.format("%dm %02dd", mins, rem)
	end
	return string.format("%dd", rem)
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

local function updatePillSlotPosition(): ()
	local pill = pillButton
	if pill == nil then
		return
	end
	local localPlayer = Players.LocalPlayer
	local activeToast = if localPlayer ~= nil
		then localPlayer:GetAttribute("ActiveTopToast")
		else nil
	-- Row 2 (Y=58) by default; shift to Y=98 if GotongRoyong occupies Row 2 so pills never overlap.
	local targetY = if activeToast == "gotong_royong" then 98 else 58
	pill.Position = UDim2.new(0.5, 0, 0, targetY)
end

local function syncVisibility(): ()
	local gui = screenGui
	local pill = pillButton
	local modalShell = shell
	if gui == nil then
		return
	end
	local showPill = currentEvent.active and not panelOpen
	if pill ~= nil then
		updatePillSlotPosition()
		pill.Visible = showPill
	end
	local localPlayer = Players.LocalPlayer
	if localPlayer ~= nil then
		local currentOwner = localPlayer:GetAttribute("ActiveTopToast")
		if showPill then
			if currentOwner == nil or currentOwner == "" then
				localPlayer:SetAttribute("ActiveTopToast", "village_drama")
			end
		elseif currentOwner == "village_drama" then
			localPlayer:SetAttribute("ActiveTopToast", "")
		end
	end
	if modalShell ~= nil then
		modalShell.backdrop.Visible = panelOpen
	end
	gui.Enabled = panelOpen or showPill
end

local function updateDynamicLabels(): ()
	local ev = currentEvent
	local remaining = getRemainingSec()
	local goal = math.max(1, ev.goal)
	local progress = math.clamp(ev.progress, 0, goal)
	local timeText = formatCountdown(remaining)

	if pillTitleLabel ~= nil then
		pillTitleLabel.Text = if ev.title ~= "" then ev.title else "Kegiatan Warga"
	end
	if pillMetaLabel ~= nil then
		pillMetaLabel.Text = string.format("%d/%d • %s", progress, goal, timeText)
	end
	if progressTextLabel ~= nil then
		progressTextLabel.Text = string.format("Progres: %d / %d", progress, goal)
	end
	if timerLabel ~= nil then
		timerLabel.Text = "Sisa: " .. timeText
		timerLabel.TextColor3 = if remaining <= 15 then Colors.GoldTrophy else DRAMA_MUTED
	end
	if progressBar ~= nil then
		setProgressBar(progressBar, progress / goal, DRAMA_ORANGE)
	end
	if statsLabel ~= nil then
		statsLabel.Text = string.format(
			"Peserta: %d warga • Kontribusimu: %d aksi",
			ev.participants,
			ev.playerContributed
		)
	end
end

local function renderView(): ()
	local isActive = currentEvent.active
	if activeSection ~= nil then
		activeSection.Visible = isActive
	end
	if idleSection ~= nil then
		idleSection.Visible = not isActive
	end
	if isActive then
		if titleLabel ~= nil then
			titleLabel.Text = if currentEvent.title ~= ""
				then currentEvent.title
				else "Kegiatan Warga"
		end
		if descLabel ~= nil then
			descLabel.Text = currentEvent.description
		end
		if locationLabel ~= nil then
			locationLabel.Text = "Lokasi: " .. formatLocation(currentEvent.nodeId)
		end
		if helpButton ~= nil then
			helpButton.Active = not isBusy
			helpButton.AutoButtonColor = not isBusy
			helpButton.BackgroundColor3 = if isBusy then DRAMA_MUTED else DRAMA_ORANGE
			helpButton.Text = if isBusy then "Memproses..." else "Bantu Warga"
		end
	end
	updateDynamicLabels()
	syncVisibility()
end

local function applyEvent(raw: any, fromBroadcast: boolean): boolean
	if type(raw) ~= "table" then
		return false
	end
	local wasActive = currentEvent.active
	local nextActive = raw.active == true
	local nextScenarioId = if type(raw.scenarioId) == "string" then raw.scenarioId else ""
	local nextGoal = if type(raw.goal) == "number" and raw.goal >= 1
		then math.floor(raw.goal)
		else 1
	local nextProgress = if type(raw.progress) == "number" and raw.progress >= 0
		then math.floor(raw.progress)
		else 0
	local nextParticipants = if type(raw.participants) == "number"
			and raw.participants >= 0
		then math.floor(raw.participants)
		else 0
	local nextEndsAt = if type(raw.endsAt) == "number" and raw.endsAt >= 0 then raw.endsAt else 0
	local nextContrib = if type(raw.playerContributed) == "number"
			and raw.playerContributed >= 0
		then math.floor(raw.playerContributed)
		else 0

	-- Server broadcasts omit per-player contributions, so keep ours for the same event.
	if
		fromBroadcast
		and nextActive
		and wasActive
		and nextScenarioId ~= ""
		and nextScenarioId == currentEvent.scenarioId
		and nextContrib == 0
		and currentEvent.playerContributed > 0
	then
		nextContrib = currentEvent.playerContributed
	end

	currentEvent = {
		active = nextActive,
		scenarioId = nextScenarioId,
		title = if type(raw.title) == "string" then raw.title else "",
		description = if type(raw.description) == "string" then raw.description else "",
		nodeId = if type(raw.nodeId) == "string" then raw.nodeId else "",
		progress = nextProgress,
		goal = nextGoal,
		participants = nextParticipants,
		playerContributed = nextContrib,
		endsAt = nextEndsAt,
	}

	if not wasActive and nextActive then
		playSfx("drama_alert")
	end

	renderView()
	return true
end

local function refreshData(): ()
	local rf = if remotesRef ~= nil then remotesRef.GetVillageDrama else nil
	if rf == nil then
		return
	end
	local ok, res = RemoteInvokeHelper.invokeWithTimeout(rf, INVOKE_TIMEOUT)
	if not ok then
		if panelOpen then
			local msg = if res == "timeout"
				then "Koneksi melebihi batas waktu. Coba lagi."
				else "Gagal memuat kegiatan warga."
			setStatus(msg, "err")
		end
		return
	end
	if type(res) ~= "table" then
		return
	end
	if res.ok == true and type(res.event) == "table" then
		applyEvent(res.event, false)
	elseif panelOpen and type(res.message) == "string" and res.message ~= "" then
		setStatus(res.message, "warn")
	end
end

local function handleHelp(): ()
	if isBusy then
		return
	end
	playSfx("button_click")

	local rf = if remotesRef ~= nil then remotesRef.JoinVillageDrama else nil
	if rf == nil then
		setStatus("Layanan kegiatan warga belum tersedia.", "err")
		return
	end

	isBusy = true
	setStatus("Mengirim bantuan ke lokasi warga...", "info")
	renderView()

	local ok, res = RemoteInvokeHelper.invokeWithTimeout(rf, INVOKE_TIMEOUT, nil)
	isBusy = false

	if not ok then
		local msg = if res == "timeout"
			then "Koneksi melebihi batas waktu. Coba lagi."
			else "Gagal menghubungi layanan warga."
		setStatus(msg, "err")
		renderView()
		return
	end

	if type(res) ~= "table" then
		setStatus("Respons server tidak valid.", "err")
		renderView()
		return
	end

	if type(res.event) == "table" then
		applyEvent(res.event, false)
	end

	local msg = if type(res.message) == "string" and res.message ~= ""
		then res.message
		elseif res.ok == true then "Terima kasih sudah membantu warga!"
		else "Belum dapat bergabung kegiatan."

	if res.ok == true then
		setStatus(msg, "ok")
	elseif res.reason == "too_far" then
		local farMsg = if currentEvent.nodeId ~= "" then formatProximityHint() else msg
		setStatus(farMsg, "warn")
	else
		local kind: "warn" | "err" = if res.reason == "cooldown"
				or res.reason == "inactive"
			then "warn"
			else "err"
		setStatus(msg, kind)
	end
	renderView()
end

local function buildFloatingPill(gui: ScreenGui): ()
	local pill = createButton(gui, {
		name = "DramaFloatingPill",
		anchorPoint = Vector2.new(0.5, 0),
		position = UDim2.new(0.5, 0, 0, 58),
		size = UDim2.new(0.88, 0, 0, 44),
		bgColor = Color3.fromRGB(17, 24, 28),
		text = "",
		cornerRadius = 22,
		strokeColor = DRAMA_ORANGE,
		strokeThickness = 1.2,
	})
	pill.BackgroundTransparency = 0.2
	pill.Visible = false

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(210, MIN_TOUCH)
	sizeConstraint.MaxSize = Vector2.new(336, 46)
	sizeConstraint.Parent = pill

	local dot = Instance.new("Frame")
	dot.Name = "AlertDot"
	dot.AnchorPoint = Vector2.new(0, 0.5)
	dot.Position = UDim2.new(0, 12, 0.5, 0)
	dot.Size = UDim2.fromOffset(10, 10)
	dot.BackgroundColor3 = DRAMA_ORANGE
	dot.BorderSizePixel = 0
	dot.Parent = pill
	addCorner(dot, 999)

	local pTitle = createLabel(
		pill,
		"Kegiatan Warga",
		13,
		DRAMA_TEXT,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	pTitle.Name = "PillTitle"
	pTitle.Position = UDim2.fromOffset(30, 4)
	pTitle.Size = UDim2.new(1, -118, 0, 20)
	pTitle.TextTruncate = Enum.TextTruncate.AtEnd
	pillTitleLabel = pTitle

	local pSub = createLabel(
		pill,
		"Ketuk untuk bantu warga",
		11,
		DRAMA_MUTED,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	pSub.Name = "PillHint"
	pSub.Position = UDim2.fromOffset(30, 23)
	pSub.Size = UDim2.new(1, -118, 0, 16)
	pSub.TextTruncate = Enum.TextTruncate.AtEnd

	local pMeta = createLabel(
		pill,
		"0/1 • 0d",
		12,
		DRAMA_ORANGE,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Right
	)
	pMeta.Name = "PillMeta"
	pMeta.AnchorPoint = Vector2.new(1, 0.5)
	pMeta.Position = UDim2.new(1, -14, 0.5, 0)
	pMeta.Size = UDim2.fromOffset(80, 24)
	pillMetaLabel = pMeta

	pillButton = pill
	table.insert(
		connections,
		pill.Activated:Connect(function()
			playSfx("button_click")
			VillageDramaUI.open()
		end)
	)
end

local function buildModal(gui: ScreenGui): ()
	local modalShell = createModalShell(gui, {
		title = "Kegiatan Warga",
		backdropName = "DramaBackdrop",
		cardName = "DramaCard",
		headerColor1 = DRAMA_ORANGE,
		headerColor2 = DRAMA_ORANGE_DARK,
		cardColor = DRAMA_BG,
		borderColor = DRAMA_ORANGE,
		cardSize = UDim2.fromScale(0.92, 0.72),
		maxSize = Vector2.new(460, 440),
		minSize = Vector2.new(280, 260),
		closeText = "Tutup",
		bodyPadTop = 10,
		bodyPadRight = 12,
		bodyPadBottom = 12,
		bodyPadLeft = 12,
	})
	shell = modalShell

	modalShell.header.Size = UDim2.new(1, 0, 0, HEADER_HEIGHT)
	modalShell.body.Position = UDim2.fromOffset(0, HEADER_HEIGHT)
	modalShell.body.Size = UDim2.new(1, 0, 1, -HEADER_HEIGHT)
	modalShell.closeButton.Size = UDim2.fromOffset(78, MIN_TOUCH)

	local scroller = Instance.new("ScrollingFrame")
	scroller.Name = "DramaScroll"
	scroller.BackgroundTransparency = 1
	scroller.BorderSizePixel = 0
	scroller.Size = UDim2.fromScale(1, 1)
	scroller.ScrollBarThickness = 4
	scroller.CanvasSize = UDim2.new(0, 0, 0, 0)
	scroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroller.Parent = modalShell.body
	addVList(scroller, 10)
	addPadding(scroller, 2, 4, 6, 2)

	local banner =
		createLabel(scroller, "", 12, DRAMA_TEXT, Enum.Font.GothamBold, Enum.TextXAlignment.Center)
	banner.Name = "StatusBanner"
	banner.LayoutOrder = 1
	banner.BackgroundTransparency = 0
	banner.BackgroundColor3 = STATUS_STYLES.info.bg
	banner.Size = UDim2.fromScale(1, 0)
	banner.AutomaticSize = Enum.AutomaticSize.Y
	banner.TextWrapped = true
	banner.Visible = false
	addCorner(banner, 8)
	addPadding(banner, 8, 10, 8, 10)
	statusBanner = banner

	local active = Instance.new("Frame")
	active.Name = "ActiveSection"
	active.LayoutOrder = 2
	active.Size = UDim2.fromScale(1, 0)
	active.AutomaticSize = Enum.AutomaticSize.Y
	active.BackgroundTransparency = 1
	active.Visible = false
	active.Parent = scroller
	addVList(active, 10)
	activeSection = active

	local infoCard = createCard(active, "ScenarioCard", DRAMA_SURFACE, DRAMA_BORDER, 12, 1.2)
	infoCard.LayoutOrder = 1
	infoCard.Size = UDim2.fromScale(1, 0)
	infoCard.AutomaticSize = Enum.AutomaticSize.Y
	addPadding(infoCard, 12, 12, 12, 12)
	addVList(infoCard, 6)

	local scTitle =
		createLabel(infoCard, "", 16, DRAMA_TEXT, Enum.Font.GothamBold, Enum.TextXAlignment.Left)
	scTitle.LayoutOrder = 1
	scTitle.Size = UDim2.fromScale(1, 0)
	scTitle.AutomaticSize = Enum.AutomaticSize.Y
	scTitle.TextWrapped = true
	titleLabel = scTitle

	local scDesc =
		createLabel(infoCard, "", 13, DRAMA_MUTED, Enum.Font.GothamMedium, Enum.TextXAlignment.Left)
	scDesc.LayoutOrder = 2
	scDesc.Size = UDim2.fromScale(1, 0)
	scDesc.AutomaticSize = Enum.AutomaticSize.Y
	scDesc.TextWrapped = true
	descLabel = scDesc

	local locChip = Instance.new("Frame")
	locChip.LayoutOrder = 3
	locChip.Size = UDim2.fromOffset(0, 26)
	locChip.AutomaticSize = Enum.AutomaticSize.X
	locChip.BackgroundColor3 = DRAMA_TRACK
	locChip.BorderSizePixel = 0
	locChip.Parent = infoCard
	addCorner(locChip, 8)
	addStroke(locChip, DRAMA_ORANGE, 1)
	addPadding(locChip, 0, 10, 0, 10)

	local locLbl = createLabel(
		locChip,
		"Lokasi: -",
		12,
		DRAMA_TEXT,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	locLbl.Size = UDim2.fromOffset(0, 26)
	locLbl.AutomaticSize = Enum.AutomaticSize.X
	locationLabel = locLbl

	local progCard = createCard(active, "ProgressCard", DRAMA_SURFACE, DRAMA_BORDER, 12, 1.2)
	progCard.LayoutOrder = 2
	progCard.Size = UDim2.fromScale(1, 0)
	progCard.AutomaticSize = Enum.AutomaticSize.Y
	addPadding(progCard, 12, 12, 12, 12)
	addVList(progCard, 8)

	local metaRow = Instance.new("Frame")
	metaRow.LayoutOrder = 1
	metaRow.Size = UDim2.new(1, 0, 0, 20)
	metaRow.BackgroundTransparency = 1
	metaRow.Parent = progCard

	local pText = createLabel(
		metaRow,
		"Progres: 0 / 1",
		13,
		DRAMA_TEXT,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	pText.Size = UDim2.fromScale(0.55, 1)
	progressTextLabel = pText

	local tLbl = createLabel(
		metaRow,
		"Sisa: 0d",
		13,
		DRAMA_MUTED,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Right
	)
	tLbl.AnchorPoint = Vector2.new(1, 0)
	tLbl.Position = UDim2.fromScale(1, 0)
	tLbl.Size = UDim2.fromScale(0.45, 1)
	timerLabel = tLbl

	local pBar = createProgressBar(
		progCard,
		"DramaProgressBar",
		UDim2.new(1, 0, 0, 12),
		nil,
		DRAMA_TRACK,
		DRAMA_ORANGE,
		6,
		0
	)
	pBar.track.LayoutOrder = 2
	progressBar = pBar

	local sLbl = createLabel(
		progCard,
		"Peserta: 0 warga • Kontribusimu: 0 aksi",
		12,
		DRAMA_MUTED,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	sLbl.LayoutOrder = 3
	sLbl.Size = UDim2.fromScale(1, 0)
	sLbl.AutomaticSize = Enum.AutomaticSize.Y
	sLbl.TextWrapped = true
	statsLabel = sLbl

	local btn = createButton(active, {
		name = "HelpButton",
		layoutOrder = 3,
		size = UDim2.new(1, 0, 0, 48),
		bgColor = DRAMA_ORANGE,
		text = "Bantu Warga",
		textColor = Colors.White,
		textSize = 15,
		font = Enum.Font.GothamBold,
		cornerRadius = 10,
	})
	helpButton = btn
	table.insert(
		connections,
		btn.Activated:Connect(function()
			handleHelp()
		end)
	)

	local idle = createCard(scroller, "IdleSection", DRAMA_SURFACE, DRAMA_BORDER, 12, 1.2)
	idle.LayoutOrder = 3
	idle.Size = UDim2.fromScale(1, 0)
	idle.AutomaticSize = Enum.AutomaticSize.Y
	addPadding(idle, 20, 16, 20, 16)
	addVList(idle, 6)
	idleSection = idle

	local idleTitle = createLabel(
		idle,
		"Belum ada kegiatan warga aktif saat ini.",
		15,
		DRAMA_TEXT,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	idleTitle.LayoutOrder = 1
	idleTitle.Size = UDim2.fromScale(1, 0)
	idleTitle.AutomaticSize = Enum.AutomaticSize.Y
	idleTitle.TextWrapped = true

	local idleHint = createLabel(
		idle,
		"Notifikasi akan muncul otomatis di atas layar saat warga butuh bantuan.",
		12,
		DRAMA_MUTED,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Center
	)
	idleHint.LayoutOrder = 2
	idleHint.Size = UDim2.fromScale(1, 0)
	idleHint.AutomaticSize = Enum.AutomaticSize.Y
	idleHint.TextWrapped = true

	table.insert(
		connections,
		modalShell.closeButton.Activated:Connect(function()
			VillageDramaUI.close()
		end)
	)
end

local function connectEvents(gui: ScreenGui): ()
	if remotesRef ~= nil and remotesRef.VillageDramaUpdated ~= nil then
		table.insert(
			connections,
			remotesRef.VillageDramaUpdated.OnClientEvent:Connect(function(payload: any)
				applyEvent(payload, true)
			end)
		)
	end

	table.insert(
		connections,
		RunService.Heartbeat:Connect(function(dt: number)
			if not currentEvent.active then
				heartbeatAccum = 0
				return
			end
			heartbeatAccum += dt
			if heartbeatAccum < TIMER_INTERVAL_SEC then
				return
			end
			heartbeatAccum = 0
			updateDynamicLabels()
		end)
	)

	local localPlayer = Players.LocalPlayer
	if localPlayer ~= nil then
		table.insert(
			connections,
			localPlayer:GetAttributeChangedSignal("ActiveTopToast"):Connect(function()
				updatePillSlotPosition()
			end)
		)
	end

	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed or not panelOpen then
				return
			end
			if input.KeyCode == Enum.KeyCode.Escape then
				VillageDramaUI.close()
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
		pillButton = nil
		pillTitleLabel = nil
		pillMetaLabel = nil
		shell = nil
		statusBanner = nil
		activeSection = nil
		idleSection = nil
		titleLabel = nil
		descLabel = nil
		locationLabel = nil
		progressTextLabel = nil
		timerLabel = nil
		progressBar = nil
		statsLabel = nil
		helpButton = nil
		panelOpen = false
		initialized = false
		isBusy = false
		heartbeatAccum = 0
	end)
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

	buildFloatingPill(gui)
	buildModal(gui)
	connectEvents(gui)
end

function VillageDramaUI.init(remotes: any, opts: InitOptions?): ()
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
	task.spawn(refreshData)
end

function VillageDramaUI.open(): ()
	if not initialized then
		return
	end
	panelOpen = true
	if currentEvent.active and currentEvent.nodeId ~= "" then
		setStatus(formatProximityHint(), "info")
	else
		setStatus("", "info")
	end
	renderView()
	task.spawn(refreshData)
end

function VillageDramaUI.close(): ()
	if not panelOpen then
		return
	end
	panelOpen = false
	playSfx("button_click")
	syncVisibility()
	if onCloseHook ~= nil then
		pcall(onCloseHook)
	end
end

function VillageDramaUI.isOpen(): boolean
	return panelOpen
end

return VillageDramaUI
