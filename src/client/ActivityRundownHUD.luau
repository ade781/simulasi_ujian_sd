--!strict

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local RemoteInvokeHelper = require(script.Parent:WaitForChild("RemoteInvokeHelper"))

export type ActivityRundownPayload = {
	active: boolean?,
	state: string?,
	activityId: string?,
	activityLabel: string?,
	title: string?,
	label: string?,
	code: string?,
	shortCode: string?,
	mode: string?,
	stepIndex: number?,
	totalSteps: number?,
	stepCount: number?,
	stepTitle: string?,
	stepLabel: string?,
	phase: string?,
	speaker: string?,
	subtitle: string?,
	text: string?,
	line: string?,
	progress: number?,
	speed: number?,
	speedMultiplier: number?,
	fast: boolean?,
	isFast: boolean?,
	audioCue: string?,
}

export type InitOptions = {
	onSfx: ((sfxId: string) -> ())?,
	onStateChanged: ((isActive: boolean) -> ())?,
}

type ControlResult = {
	ok: boolean?,
	message: string?,
	speed: number?,
	speedMultiplier: number?,
	fast: boolean?,
	active: boolean?,
}

local GUI_NAME = "ActivityRundownGui"
local ATTR_ACTIVE_RUNDOWN = "ActiveRundown"
local TOP_OFFSET_PX = 58 -- Positioned directly beneath SchoolScheduleUI (10 + 48 px, 0 overlap)
local CONTROL_HEIGHT_PX = 38
local CONTROL_COOLDOWN_SEC = 0.35
local INVOKE_TIMEOUT_SEC = 8

local ACTION_TOGGLE_SPEED = "toggle_speed"
local ACTION_NEXT_STEP = "next"
local ACTION_STOP = "stop"

local Colors = table.freeze({
	PillBg = Color3.fromRGB(17, 24, 28),
	Accent = Color3.fromRGB(15, 118, 110),
	AccentActive = Color3.fromRGB(15, 118, 110),
	AccentSoftText = Color3.fromRGB(153, 246, 228),
	BadgeBg = Color3.fromRGB(24, 38, 43),
	BadgeText = Color3.fromRGB(226, 232, 240),
	SpeakerText = Color3.fromRGB(204, 251, 241),
	SubtitleText = Color3.fromRGB(241, 245, 249),
	ButtonBg = Color3.fromRGB(30, 41, 47),
	ButtonBorder = Color3.fromRGB(51, 65, 75),
	ButtonText = Color3.fromRGB(241, 245, 249),
	ButtonMutedText = Color3.fromRGB(148, 163, 184),
	StopHoverBg = Color3.fromRGB(54, 32, 36),
	StopBorder = Color3.fromRGB(127, 62, 68),
	ProgressTrack = Color3.fromRGB(30, 41, 47),
	White = Color3.fromRGB(255, 255, 255),
})

local SHORT_CODES: { [string]: string } = table.freeze({
	upacara = "UP",
	olahraga = "OR",
	pramuka = "PR",
	istirahat = "IS",
	kantin = "KT",
	wudhu = "WD",
	shalat = "SH",
	wudhu_shalat = "SH",
	perpustakaan = "PP",
	gotong_royong = "GR",
})

local INACTIVE_STATES: { [string]: boolean } = table.freeze({
	idle = true,
	stopped = true,
	finished = true,
	completed = true,
	cancelled = true,
	canceled = true,
})

local ActivityRundownHUD = {}

local activeGui: ScreenGui? = nil
local pillFrame: Frame? = nil
local badgeLabel: TextLabel? = nil
local subtitleLabel: TextLabel? = nil
local progressFill: Frame? = nil
local speedButton: TextButton? = nil
local nextButton: TextButton? = nil
local stopButton: TextButton? = nil

local remotesRef: any = nil
local optsRef: InitOptions? = nil
local isActiveState = false
local isFastMode = false
local isBusy = false
local lastControlAt = 0
local lastActivityId: string? = nil
local lastStepIndex: number? = nil
local audioControllerRef: any = nil
local audioControllerLoaded = false
local activeProgressTween: Tween? = nil
local connections: { RBXScriptConnection } = {}

local function trackConn(conn: RBXScriptConnection): ()
	table.insert(connections, conn)
end

local function disconnectAll(): ()
	for _, conn in ipairs(connections) do
		conn:Disconnect()
	end
	table.clear(connections)
end

local function cancelProgressTween(): ()
	if activeProgressTween ~= nil then
		activeProgressTween:Cancel()
		activeProgressTween = nil
	end
end

local function escapeRichText(text: string): string
	local escaped = string.gsub(text, "&", "&amp;")
	escaped = string.gsub(escaped, "<", "&lt;")
	escaped = string.gsub(escaped, ">", "&gt;")
	return escaped
end

local function pickString(a: any, b: any, c: any): string?
	if type(a) == "string" and a ~= "" then
		return a
	end
	if type(b) == "string" and b ~= "" then
		return b
	end
	if type(c) == "string" and c ~= "" then
		return c
	end
	return nil
end

local function setActiveAttributes(active: boolean): ()
	local localPlayer = Players.LocalPlayer
	if localPlayer then
		localPlayer:SetAttribute(ATTR_ACTIVE_RUNDOWN, active)
		local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
		if playerGui then
			playerGui:SetAttribute(ATTR_ACTIVE_RUNDOWN, active)
		end
	end
end

local function notifySfx(sfxId: string): ()
	local opts = optsRef
	if opts and type(opts.onSfx) == "function" then
		pcall(opts.onSfx, sfxId)
	end
end

local function getAudioController(): any
	if audioControllerLoaded then
		return audioControllerRef
	end
	audioControllerLoaded = true
	local module = script.Parent:FindFirstChild("AudioController")
	if module and module:IsA("ModuleScript") then
		local ok, mod = pcall(require, module)
		if ok then
			audioControllerRef = mod
		end
	end
	return audioControllerRef
end

local function playCeremonyCue(cue: string): ()
	local audio = getAudioController()
	if type(audio) == "table" and type(audio.playCeremonyCue) == "function" then
		pcall(audio.playCeremonyCue, cue)
	else
		notifySfx(cue)
	end
end

local function stopCeremonyAudio(): ()
	local audio = getAudioController()
	if type(audio) == "table" and type(audio.stopCeremonyAudio) == "function" then
		pcall(audio.stopCeremonyAudio)
	end
end

local function notifyStateChanged(active: boolean): ()
	local opts = optsRef
	if opts and type(opts.onStateChanged) == "function" then
		pcall(opts.onStateChanged, active)
	end
end

local function updateButtonStates(): ()
	local dimmed = isBusy
	local speedBtn = speedButton
	if speedBtn then
		speedBtn.Active = not dimmed
		speedBtn.AutoButtonColor = not dimmed
		speedBtn.Text = if isFastMode then "2×" else "1×"
		speedBtn.BackgroundColor3 = if isFastMode then Colors.AccentActive else Colors.ButtonBg
		speedBtn.TextColor3 = if dimmed
			then Colors.ButtonMutedText
			elseif isFastMode then Colors.White
			else Colors.ButtonText
		local stroke = speedBtn:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Color = if isFastMode then Colors.AccentSoftText else Colors.ButtonBorder
			stroke.Transparency = if isFastMode then 0.35 else 0.25
		end
	end

	local nBtn = nextButton
	if nBtn then
		nBtn.Active = not dimmed
		nBtn.AutoButtonColor = not dimmed
		nBtn.TextColor3 = if dimmed then Colors.ButtonMutedText else Colors.ButtonText
	end

	local sBtn = stopButton
	if sBtn then
		sBtn.Active = not dimmed
		sBtn.AutoButtonColor = not dimmed
		sBtn.TextColor3 = if dimmed then Colors.ButtonMutedText else Colors.ButtonText
	end
end

local function setProgress(ratio: number, animate: boolean): ()
	local fill = progressFill
	if not fill then
		return
	end
	local safeRatio = if ratio == ratio then math.clamp(ratio, 0, 1) else 0
	cancelProgressTween()
	if animate and fill.Parent then
		local tween = TweenService:Create(
			fill,
			TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = UDim2.fromScale(safeRatio, 1) }
		)
		activeProgressTween = tween
		tween:Play()
	else
		fill.Size = UDim2.fromScale(safeRatio, 1)
	end
end

local function setVisible(active: boolean): ()
	local changed = isActiveState ~= active
	isActiveState = active
	if pillFrame then
		pillFrame.Visible = active
	end
	setActiveAttributes(active)
	if not active then
		cancelProgressTween()
	end
	if changed then
		notifyStateChanged(active)
	end
end

local function resolveIsFast(payload: any): boolean
	if type(payload.fast) == "boolean" then
		return payload.fast
	end
	if type(payload.isFast) == "boolean" then
		return payload.isFast
	end
	local speed = if type(payload.speed) == "number"
		then payload.speed
		elseif type(payload.speedMultiplier) == "number" then payload.speedMultiplier
		else nil
	if speed ~= nil then
		return speed >= 1.5
	end
	return isFastMode
end

local function formatBadgeText(payload: ActivityRundownPayload): string
	local rawId = if type(payload.activityId) == "string"
		then string.lower(payload.activityId)
		else ""
	local code = pickString(payload.shortCode, payload.code, SHORT_CODES[rawId])
	if not code then
		local fallbackTitle = pickString(payload.activityLabel, payload.title, payload.label)
		code = if fallbackTitle then fallbackTitle else "KEG"
	end

	local parts: { string } = { code :: string }
	local stepIndex = if type(payload.stepIndex) == "number"
		then math.max(1, math.floor(payload.stepIndex))
		else nil
	local totalSteps = if type(payload.totalSteps) == "number"
		then math.max(1, math.floor(payload.totalSteps))
		elseif type(payload.stepCount) == "number" then math.max(
			1,
			math.floor(payload.stepCount)
		)
		else nil

	if stepIndex ~= nil and totalSteps ~= nil then
		table.insert(parts, string.format("%d/%d", stepIndex, totalSteps))
	elseif stepIndex ~= nil then
		table.insert(parts, string.format("#%d", stepIndex))
	end

	local stepTitle = pickString(payload.stepTitle, payload.stepLabel, payload.phase)
	if stepTitle then
		table.insert(parts, stepTitle)
	end

	return table.concat(parts, " · ")
end

local function formatSubtitleRichText(payload: ActivityRundownPayload): string
	local speaker = if type(payload.speaker) == "string" and payload.speaker ~= ""
		then payload.speaker
		else nil
	local subtitle = pickString(payload.subtitle, payload.text, payload.line)
		or "Kegiatan sedang berlangsung..."

	if speaker then
		return string.format(
			'<font color="#99F6E4"><b>%s</b></font>  %s',
			escapeRichText(speaker),
			escapeRichText(subtitle)
		)
	end
	return escapeRichText(subtitle)
end

local function applyPayload(rawPayload: any): ()
	if type(rawPayload) ~= "table" then
		setVisible(false)
		return
	end

	local payload = rawPayload :: ActivityRundownPayload
	local stateStr = if type(payload.state) == "string" then string.lower(payload.state) else ""
	local shouldBeActive = if type(payload.active) == "boolean"
		then payload.active
		elseif INACTIVE_STATES[stateStr] then false
		else true

	if not shouldBeActive then
		lastActivityId = nil
		lastStepIndex = nil
		isFastMode = false
		stopCeremonyAudio()
		setProgress(0, false)
		updateButtonStates()
		setVisible(false)
		return
	end

	local currentActivityId: string? = if type(payload.activityId) == "string"
			and payload.activityId ~= ""
		then payload.activityId
		else nil
	local currentStepIndex: number? = if type(payload.stepIndex) == "number"
		then payload.stepIndex
		else nil
	local stepChanged = currentStepIndex ~= lastStepIndex or currentActivityId ~= lastActivityId
	lastActivityId = currentActivityId
	lastStepIndex = currentStepIndex

	if payload.active == true and stepChanged then
		if type(payload.audioCue) == "string" and payload.audioCue ~= "" then
			playCeremonyCue(payload.audioCue)
		else
			stopCeremonyAudio()
		end
	end

	isFastMode = resolveIsFast(payload)
	if badgeLabel then
		badgeLabel.Text = formatBadgeText(payload)
	end
	if subtitleLabel then
		subtitleLabel.Text = formatSubtitleRichText(payload)
	end

	local progress: number
	if type(payload.progress) == "number" then
		progress = payload.progress
	else
		local stepIndex = if type(payload.stepIndex) == "number" then payload.stepIndex else 0
		local totalSteps = if type(payload.totalSteps) == "number"
			then payload.totalSteps
			elseif type(payload.stepCount) == "number" then payload.stepCount
			else 0
		progress = if totalSteps > 0 then stepIndex / totalSteps else 0
	end

	setProgress(progress, isActiveState)
	updateButtonStates()
	setVisible(true)
end

local function sendControl(action: string): ()
	local now = os.clock()
	if isBusy or (now - lastControlAt) < CONTROL_COOLDOWN_SEC then
		return
	end

	local controlRemote = if type(remotesRef) == "table"
		then remotesRef.ControlActivityRundown
		else nil
	if not controlRemote then
		if action == ACTION_STOP then
			setVisible(false)
		end
		return
	end

	isBusy = true
	lastControlAt = now
	notifySfx("ui_click")
	updateButtonStates()

	task.spawn(function()
		local ok, rawResult =
			RemoteInvokeHelper.invokeWithTimeout(controlRemote, INVOKE_TIMEOUT_SEC, action)
		isBusy = false

		if not activeGui or not activeGui.Parent then
			return
		end

		if ok and type(rawResult) == "table" then
			local result = rawResult :: ControlResult
			if type(result.fast) == "boolean" then
				isFastMode = result.fast
			elseif type(result.speed) == "number" then
				isFastMode = result.speed >= 1.5
			elseif type(result.speedMultiplier) == "number" then
				isFastMode = result.speedMultiplier >= 1.5
			elseif action == ACTION_TOGGLE_SPEED and result.ok ~= false then
				isFastMode = not isFastMode
			end

			if (action == ACTION_STOP and result.ok ~= false) or result.active == false then
				isFastMode = false
				setProgress(0, false)
				setVisible(false)
			end
		elseif action == ACTION_STOP and ok then
			isFastMode = false
			setProgress(0, false)
			setVisible(false)
		end

		updateButtonStates()
	end)
end

local function addCorner(parent: GuiObject, radiusPx: number): ()
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radiusPx)
	corner.Parent = parent
end

local function addStroke(
	parent: GuiObject,
	color: Color3,
	thickness: number,
	transparency: number?
): UIStroke
	local stroke = Instance.new("UIStroke")
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Color = color
	stroke.Thickness = thickness
	stroke.Transparency = transparency or 0
	stroke.Parent = parent
	return stroke
end

local function makeControlButton(
	parent: Instance,
	name: string,
	labelText: string,
	widthPx: number,
	layoutOrder: number,
	bgColor: Color3,
	borderColor: Color3
): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.LayoutOrder = layoutOrder
	btn.Size = UDim2.fromOffset(widthPx, CONTROL_HEIGHT_PX)
	btn.BackgroundColor3 = bgColor
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = true
	btn.Font = Enum.Font.GothamBold
	btn.Text = labelText
	btn.TextColor3 = Colors.ButtonText
	btn.TextSize = 12
	btn.Parent = parent
	addCorner(btn, 8)
	addStroke(btn, borderColor, 1, 0.25)
	return btn
end

function ActivityRundownHUD.destroy(): ()
	stopCeremonyAudio()
	cancelProgressTween()
	disconnectAll()
	if activeGui ~= nil then
		local guiToDestroy = activeGui
		activeGui = nil
		if guiToDestroy.Parent ~= nil then
			guiToDestroy:Destroy()
		end
	end
	pillFrame = nil
	badgeLabel = nil
	subtitleLabel = nil
	progressFill = nil
	speedButton = nil
	nextButton = nil
	stopButton = nil
	isActiveState = false
	isFastMode = false
	isBusy = false
	lastControlAt = 0
	lastActivityId = nil
	lastStepIndex = nil
	setActiveAttributes(false)
	notifyStateChanged(false)
end

function ActivityRundownHUD.init(remotes: any, opts: InitOptions?): ()
	remotesRef = remotes
	optsRef = opts

	if activeGui ~= nil and activeGui.Parent ~= nil then
		return
	end

	disconnectAll()
	cancelProgressTween()
	isActiveState = false
	isFastMode = false
	isBusy = false
	lastControlAt = 0
	lastActivityId = nil
	lastStepIndex = nil

	local localPlayer = Players.LocalPlayer
	if not localPlayer then
		return
	end
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild(GUI_NAME)
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 9
	gui.IgnoreGuiInset = false
	gui.Parent = playerGui
	activeGui = gui

	setActiveAttributes(false)

	-- Top-center row 2 pill directly below SchoolScheduleUI (Y = 58 px, zero overlap, zero BlurEffect)
	local pill = Instance.new("Frame")
	pill.Name = "RundownSubtitlePill"
	pill.AnchorPoint = Vector2.new(0.5, 0)
	pill.Position = UDim2.new(0.5, 0, 0, TOP_OFFSET_PX)
	pill.Size = UDim2.fromScale(0.92, 0)
	pill.AutomaticSize = Enum.AutomaticSize.Y
	pill.BackgroundColor3 = Colors.PillBg
	pill.BackgroundTransparency = 0.16
	pill.BorderSizePixel = 0
	pill.ClipsDescendants = true
	pill.Visible = false
	pill.Parent = gui
	addCorner(pill, 12)
	addStroke(pill, Colors.Accent, 1, 0.2)
	pillFrame = pill

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(280, 0)
	sizeConstraint.MaxSize = Vector2.new(540, 220)
	sizeConstraint.Parent = pill

	local pillLayout = Instance.new("UIListLayout")
	pillLayout.SortOrder = Enum.SortOrder.LayoutOrder
	pillLayout.Padding = UDim.new(0, 0)
	pillLayout.Parent = pill

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.LayoutOrder = 1
	content.Size = UDim2.fromScale(1, 0)
	content.AutomaticSize = Enum.AutomaticSize.Y
	content.BackgroundTransparency = 1
	content.Parent = pill

	local contentPad = Instance.new("UIPadding")
	contentPad.PaddingTop = UDim.new(0, 8)
	contentPad.PaddingRight = UDim.new(0, 10)
	contentPad.PaddingBottom = UDim.new(0, 8)
	contentPad.PaddingLeft = UDim.new(0, 12)
	contentPad.Parent = content

	local contentLayout = Instance.new("UIListLayout")
	contentLayout.SortOrder = Enum.SortOrder.LayoutOrder
	contentLayout.Padding = UDim.new(0, 6)
	contentLayout.Parent = content

	-- Top row: step badge + 3 touch-friendly controls (38 px tall)
	local topRow = Instance.new("Frame")
	topRow.Name = "TopRow"
	topRow.LayoutOrder = 1
	topRow.Size = UDim2.new(1, 0, 0, CONTROL_HEIGHT_PX)
	topRow.BackgroundTransparency = 1
	topRow.Parent = content

	local badgeWrap = Instance.new("Frame")
	badgeWrap.Name = "PhaseBadge"
	badgeWrap.AnchorPoint = Vector2.new(0, 0.5)
	badgeWrap.Position = UDim2.fromScale(0, 0.5)
	badgeWrap.Size = UDim2.new(1, -178, 0, 26)
	badgeWrap.BackgroundColor3 = Colors.BadgeBg
	badgeWrap.BorderSizePixel = 0
	badgeWrap.Parent = topRow
	addCorner(badgeWrap, 6)
	addStroke(badgeWrap, Colors.Accent, 1, 0.55)

	local badgePad = Instance.new("UIPadding")
	badgePad.PaddingLeft = UDim.new(0, 8)
	badgePad.PaddingRight = UDim.new(0, 8)
	badgePad.Parent = badgeWrap

	local badge = Instance.new("TextLabel")
	badge.Name = "PhaseBadgeText"
	badge.Size = UDim2.fromScale(1, 1)
	badge.BackgroundTransparency = 1
	badge.Font = Enum.Font.GothamBold
	badge.Text = "UP · 1/1 · Persiapan"
	badge.TextColor3 = Colors.BadgeText
	badge.TextSize = 11
	badge.TextXAlignment = Enum.TextXAlignment.Left
	badge.TextYAlignment = Enum.TextYAlignment.Center
	badge.TextTruncate = Enum.TextTruncate.AtEnd
	badge.Parent = badgeWrap
	badgeLabel = badge

	local controls = Instance.new("Frame")
	controls.Name = "Controls"
	controls.AnchorPoint = Vector2.new(1, 0.5)
	controls.Position = UDim2.fromScale(1, 0.5)
	controls.Size = UDim2.fromOffset(170, CONTROL_HEIGHT_PX)
	controls.BackgroundTransparency = 1
	controls.Parent = topRow

	local controlsLayout = Instance.new("UIListLayout")
	controlsLayout.FillDirection = Enum.FillDirection.Horizontal
	controlsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	controlsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	controlsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	controlsLayout.Padding = UDim.new(0, 6)
	controlsLayout.Parent = controls

	local speedBtn = makeControlButton(
		controls,
		"SpeedToggleButton",
		"1×",
		44,
		1,
		Colors.ButtonBg,
		Colors.ButtonBorder
	)
	speedButton = speedBtn

	local nBtn = makeControlButton(
		controls,
		"NextStepButton",
		"Lanjut",
		60,
		2,
		Colors.ButtonBg,
		Colors.ButtonBorder
	)
	nextButton = nBtn

	local sBtn = makeControlButton(
		controls,
		"StopRundownButton",
		"Tutup",
		54,
		3,
		Colors.StopHoverBg,
		Colors.StopBorder
	)
	stopButton = sBtn

	trackConn(speedBtn.Activated:Connect(function()
		sendControl(ACTION_TOGGLE_SPEED)
	end))
	trackConn(nBtn.Activated:Connect(function()
		sendControl(ACTION_NEXT_STEP)
	end))
	trackConn(sBtn.Activated:Connect(function()
		sendControl(ACTION_STOP)
	end))

	-- Bottom row: speaker + readable subtitle
	local sub = Instance.new("TextLabel")
	sub.Name = "SubtitleLabel"
	sub.LayoutOrder = 2
	sub.Size = UDim2.fromScale(1, 0)
	sub.AutomaticSize = Enum.AutomaticSize.Y
	sub.BackgroundTransparency = 1
	sub.RichText = true
	sub.Font = Enum.Font.GothamMedium
	sub.Text = ""
	sub.TextColor3 = Colors.SubtitleText
	sub.TextSize = 13
	sub.LineHeight = 1.2
	sub.TextWrapped = true
	sub.TextXAlignment = Enum.TextXAlignment.Left
	sub.TextYAlignment = Enum.TextYAlignment.Top
	sub.Parent = content
	subtitleLabel = sub

	-- Slim 3 px progress bar along bottom edge of pill
	local track = Instance.new("Frame")
	track.Name = "ProgressTrack"
	track.LayoutOrder = 2
	track.Size = UDim2.new(1, 0, 0, 3)
	track.BackgroundColor3 = Colors.ProgressTrack
	track.BorderSizePixel = 0
	track.Parent = pill

	local fill = Instance.new("Frame")
	fill.Name = "ProgressFill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = Colors.Accent
	fill.BorderSizePixel = 0
	fill.Parent = track
	progressFill = fill

	updateButtonStates()

	if type(remotes) == "table" then
		local updatedRemote = remotes.ActivityRundownUpdated
		if updatedRemote ~= nil and updatedRemote.OnClientEvent ~= nil then
			trackConn(updatedRemote.OnClientEvent:Connect(function(payload: any)
				applyPayload(payload)
			end))
		end

		local getStateRemote = remotes.GetActivityRundownState
		if getStateRemote ~= nil then
			task.spawn(function()
				local ok, initialPayload =
					RemoteInvokeHelper.invokeWithTimeout(getStateRemote, INVOKE_TIMEOUT_SEC)
				if ok and activeGui == gui and gui.Parent ~= nil and initialPayload ~= nil then
					applyPayload(initialPayload)
				end
			end)
		end
	end

	trackConn(gui.Destroying:Connect(function()
		stopCeremonyAudio()
		cancelProgressTween()
		disconnectAll()
		if activeGui == gui then
			activeGui = nil
			pillFrame = nil
			badgeLabel = nil
			subtitleLabel = nil
			progressFill = nil
			speedButton = nil
			nextButton = nil
			stopButton = nil
			isActiveState = false
			isFastMode = false
			isBusy = false
			lastControlAt = 0
			lastActivityId = nil
			lastStepIndex = nil
			setActiveAttributes(false)
			notifyStateChanged(false)
		end
	end))
end

return ActivityRundownHUD
