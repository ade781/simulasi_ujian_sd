--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))

local CompetitionUIHelpers = require(script.Parent:WaitForChild("CompetitionUIHelpers"))
local RemoteInvokeHelper = require(script.Parent:WaitForChild("RemoteInvokeHelper"))

export type PlaygroundUIOptions = {
	playSfx: ((key: string) -> ())?,
	invokeTimeoutSec: number?,
}

local GUI_NAME = "PlaygroundGui"
local DISPLAY_ORDER = 25
local HEADER_HEIGHT_PX = 54
local MIN_TOUCH_HEIGHT = 44
local ACTION_BUTTON_HEIGHT = 46
local INVOKE_TIMEOUT_DEFAULT = 8
local BAR_SPEED_RAD_PER_SEC = 3.2

local GAME_VOLI_RALLY = "voli_rally"
local GAME_AYUNAN_SANTAI = "ayunan_santai"

local BaseColors = CompetitionUIHelpers.Colors
local UIv6 = SchoolPalette.UIv6
local Colors = table.freeze({
	Green = UIv6.PlaygroundGreen,
	GreenDark = Color3.fromRGB(21, 128, 61),
	Gold = UIv6.RainBonusGold,
	GoldDark = UIv6.KoperasiGold,
	Warm = UIv6.KitchenWarm,
	Urgent = UIv6.DeliveryUrgent,
	ShellBg = BaseColors.CreamCard,
	CardBg = BaseColors.White,
	Surface = BaseColors.SoftSurface,
	Border = BaseColors.SoftBorder,
	Text = BaseColors.SlateText,
	Muted = BaseColors.SlateMuted,
	Disabled = Color3.fromRGB(148, 163, 184),
	White = BaseColors.White,
	MarkerDark = Color3.fromRGB(15, 23, 42),
})

local PlaygroundUI = {}

local initialized = false
local isOpenFlag = false
local isBusy = false
local remotesRef: any = nil
local playSfxFn: ((key: string) -> ())? = nil
local invokeTimeoutSec = INVOKE_TIMEOUT_DEFAULT

local cooldownEndClock = 0
local barPhase = 0
local markerRatio = 0.5
local lastCoins = 0
local lastXp = 0
local lastClubPts = 0
local lastScore = 0

local screenGui: ScreenGui? = nil
local shell: CompetitionUIHelpers.ModalShell? = nil
local coinsValLabel: TextLabel? = nil
local xpValLabel: TextLabel? = nil
local clubValLabel: TextLabel? = nil
local cooldownValLabel: TextLabel? = nil
local scoreLabel: TextLabel? = nil
local markerFrame: Frame? = nil
local statusLabel: TextLabel? = nil
local hitBtn: TextButton? = nil
local swingBtn: TextButton? = nil

local heartbeatConn: RBXScriptConnection? = nil
local inputConn: RBXScriptConnection? = nil
local trackedConns: { RBXScriptConnection } = {}

local function trackConn(conn: RBXScriptConnection): ()
	table.insert(trackedConns, conn)
end

local function clearTrackedConns(): ()
	for _, conn in ipairs(trackedConns) do
		if conn.Connected then
			conn:Disconnect()
		end
	end
	table.clear(trackedConns)
end

local function playSfx(key: string): ()
	if playSfxFn ~= nil then
		pcall(playSfxFn, key)
	end
end

local function setStatus(text: string, color: Color3?): ()
	if statusLabel ~= nil then
		statusLabel.Text = text
		statusLabel.TextColor3 = color or Colors.Text
	end
end

local function getCooldownRemaining(): number
	local rem = cooldownEndClock - os.clock()
	if rem <= 0 then
		return 0
	end
	return math.ceil(rem)
end

local function setCooldown(sec: number?): ()
	if type(sec) == "number" and sec > 0 and sec == sec then
		cooldownEndClock = os.clock() + sec
	else
		cooldownEndClock = 0
	end
end

local function computeTimingQuality(ratio: number): number
	local raw = 1 - math.abs(ratio - 0.5) * 2
	return math.clamp(math.floor(raw * 100 + 0.5) / 100, 0, 1)
end

local function renderRewards(): ()
	if coinsValLabel ~= nil then
		coinsValLabel.Text = string.format("+%d", lastCoins)
	end
	if xpValLabel ~= nil then
		xpValLabel.Text = string.format("+%d", lastXp)
	end
	if clubValLabel ~= nil then
		clubValLabel.Text = string.format("+%d", lastClubPts)
	end
	if scoreLabel ~= nil then
		scoreLabel.Text = if lastScore > 0
			then string.format("Skor terakhir: %d/5", lastScore)
			else "Tekan Pukul! saat penanda di zona tengah"
	end
end

local function syncCooldownAndButtons(): ()
	local cdLeft = getCooldownRemaining()
	if cooldownValLabel ~= nil then
		cooldownValLabel.Text = if cdLeft > 0 then string.format("%dd", cdLeft) else "Siap"
		cooldownValLabel.TextColor3 = if cdLeft > 0 then Colors.Urgent else Colors.GreenDark
	end

	local canPlay = (not isBusy) and cdLeft == 0
	if hitBtn ~= nil then
		hitBtn.Active = canPlay
		hitBtn.BackgroundColor3 = if canPlay then Colors.Green else Colors.Disabled
		hitBtn.Text = if cdLeft > 0 then string.format("Tunggu %dd", cdLeft) else "Pukul!"
	end
	if swingBtn ~= nil then
		swingBtn.Active = canPlay
		swingBtn.BackgroundColor3 = if canPlay then Colors.Warm else Colors.Disabled
		swingBtn.Text = if cdLeft > 0
			then string.format("Ayunan (%dd)", cdLeft)
			else "Ayunan Santai"
	end
end

local function stopLoop(): ()
	if heartbeatConn ~= nil then
		heartbeatConn:Disconnect()
		heartbeatConn = nil
	end
end

local function startLoop(): ()
	if heartbeatConn ~= nil then
		return
	end
	heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		if isOpenFlag then
			local safeDt = math.clamp(dt, 0, 0.1)
			barPhase += safeDt * BAR_SPEED_RAD_PER_SEC
			markerRatio = 0.5 + 0.48 * math.sin(barPhase)
			if markerFrame ~= nil then
				markerFrame.Position = UDim2.fromScale(markerRatio, 0.5)
			end
		end
		syncCooldownAndButtons()
	end)
end

local function performPlaygroundAction(gameType: string, timingQuality: number?): ()
	playSfx("click")
	if isBusy then
		return
	end
	local cdLeft = getCooldownRemaining()
	if cdLeft > 0 then
		setStatus(
			string.format("Istirahat sebentar, coba lagi dalam %d detik.", cdLeft),
			Colors.Urgent
		)
		return
	end
	if remotesRef == nil or remotesRef.PlaygroundAction == nil then
		setStatus("Layanan taman bermain belum tersedia.", Colors.Urgent)
		return
	end

	isBusy = true
	syncCooldownAndButtons()
	setStatus(
		if gameType == GAME_VOLI_RALLY
			then "Memukul bola reli..."
			else "Berayun santai...",
		Colors.GreenDark
	)

	local ok, result = RemoteInvokeHelper.invokeWithTimeout(
		remotesRef.PlaygroundAction,
		invokeTimeoutSec,
		gameType,
		timingQuality
	)
	isBusy = false

	if ok and type(result) == "table" and result.ok == true then
		playSfx("correct")
		lastCoins = if type(result.coinsEarned) == "number" then result.coinsEarned else 0
		lastXp = if type(result.xpEarned) == "number" then result.xpEarned else 0
		lastClubPts = if type(result.clubPointsEarned) == "number"
			then result.clubPointsEarned
			else 0
		if gameType == GAME_VOLI_RALLY and type(result.score) == "number" then
			lastScore = result.score
		end
		if type(result.state) == "table" then
			setCooldown(result.state.cooldownRemainingSec)
		end
		renderRewards()
		local extra = if result.badgeAwarded == true
			then " [Lencana Baru!]"
			elseif result.titleUnlocked == true then " [Gelar Baru!]"
			else ""
		local msg = if type(result.message) == "string"
			then result.message .. extra
			else "Bermain selesai!" .. extra
		setStatus(msg, Colors.GreenDark)
	else
		if ok and type(result) == "table" then
			local rem = result.cooldownRemainingSec
			if rem == nil and type(result.state) == "table" then
				rem = result.state.cooldownRemainingSec
			end
			if type(rem) == "number" then
				setCooldown(rem)
			end
		end
		local msg = if ok and type(result) == "table" and type(result.message) == "string"
			then result.message
			elseif not ok and result == "timeout" then "Koneksi lambat, coba lagi."
			else "Gagal bermain di taman."
		setStatus(msg, Colors.Urgent)
	end

	syncCooldownAndButtons()
end

local function buildRewardChip(
	parent: Instance,
	name: string,
	title: string,
	initialVal: string,
	valColor: Color3,
	layoutOrder: number
): TextLabel
	local card = CompetitionUIHelpers.createCard(
		parent,
		name,
		Colors.CardBg,
		Colors.Border,
		10,
		1
	)
	card.LayoutOrder = layoutOrder
	card.Size = UDim2.new(0.24, 0, 1, 0)

	local titleLbl = CompetitionUIHelpers.createLabel(
		card,
		title,
		10,
		Colors.Muted,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Center
	)
	titleLbl.Position = UDim2.fromOffset(2, 5)
	titleLbl.Size = UDim2.new(1, -4, 0, 14)

	local valLbl = CompetitionUIHelpers.createLabel(
		card,
		initialVal,
		14,
		valColor,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	valLbl.Position = UDim2.fromOffset(2, 20)
	valLbl.Size = UDim2.new(1, -4, 0, 22)
	return valLbl
end

local function buildGui(): ()
	if screenGui ~= nil and screenGui.Parent ~= nil then
		return
	end

	local localPlayer = Players.LocalPlayer
	if localPlayer == nil then
		return
	end
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = DISPLAY_ORDER
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local modalShell = CompetitionUIHelpers.createModalShell(gui, {
		title = "Taman Bermain",
		backdropName = "PlaygroundBackdrop",
		cardName = "PlaygroundCard",
		headerColor1 = Colors.Green,
		headerColor2 = Colors.GreenDark,
		cardColor = Colors.ShellBg,
		borderColor = Colors.Green,
		cardSize = UDim2.fromScale(0.92, 0.78),
		maxSize = Vector2.new(460, 480),
		minSize = Vector2.new(290, 300),
		closeText = "Tutup",
		bodyPadTop = 10,
		bodyPadRight = 12,
		bodyPadBottom = 12,
		bodyPadLeft = 12,
	})

	modalShell.header.Size = UDim2.new(1, 0, 0, HEADER_HEIGHT_PX)
	modalShell.body.Position = UDim2.fromOffset(0, HEADER_HEIGHT_PX)
	modalShell.body.Size = UDim2.new(1, 0, 1, -HEADER_HEIGHT_PX)
	modalShell.closeButton.Size = UDim2.fromOffset(74, MIN_TOUCH_HEIGHT)
	modalShell.closeButton.TextColor3 = Colors.GreenDark
	trackConn(modalShell.closeButton.Activated:Connect(function()
		PlaygroundUI.close()
	end))

	local body = modalShell.body
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ContentScroll"
	scroll.Size = UDim2.fromScale(1, 1)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 4
	scroll.ScrollBarImageColor3 = Colors.Border
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroll.Parent = body

	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.FillDirection = Enum.FillDirection.Vertical
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Padding = UDim.new(0, 8)
	bodyLayout.Parent = scroll

	local statsRow = Instance.new("Frame")
	statsRow.Name = "StatsRow"
	statsRow.LayoutOrder = 1
	statsRow.Size = UDim2.new(1, 0, 0, 46)
	statsRow.BackgroundTransparency = 1
	statsRow.Parent = scroll

	local statsLayout = Instance.new("UIListLayout")
	statsLayout.FillDirection = Enum.FillDirection.Horizontal
	statsLayout.HorizontalFlex = Enum.UIFlexAlignment.Fill
	statsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	statsLayout.Padding = UDim.new(0, 6)
	statsLayout.Parent = statsRow

	coinsValLabel = buildRewardChip(statsRow, "CoinsChip", "Koin", "+0", Colors.GoldDark, 1)
	xpValLabel = buildRewardChip(statsRow, "XpChip", "XP", "+0", Colors.GreenDark, 2)
	clubValLabel = buildRewardChip(statsRow, "ClubChip", "Klub", "+0", Colors.Warm, 3)
	cooldownValLabel = buildRewardChip(
		statsRow,
		"CooldownChip",
		"Jeda",
		"Siap",
		Colors.GreenDark,
		4
	)

	local voliCard = CompetitionUIHelpers.createCard(
		scroll,
		"VoliRallyCard",
		Colors.CardBg,
		Colors.Green,
		12,
		1.2
	)
	voliCard.LayoutOrder = 2
	voliCard.Size = UDim2.new(1, 0, 0, 144)
	CompetitionUIHelpers.addPadding(voliCard, 10, 12, 10, 12)

	local voliTitle = CompetitionUIHelpers.createLabel(
		voliCard,
		"Voli / Badminton Reli",
		15,
		Colors.GreenDark,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	voliTitle.Size = UDim2.new(1, 0, 0, 20)

	local newScoreLbl = CompetitionUIHelpers.createLabel(
		voliCard,
		"Tekan Pukul! saat penanda di zona tengah",
		12,
		Colors.Muted,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	newScoreLbl.Position = UDim2.fromOffset(0, 21)
	newScoreLbl.Size = UDim2.new(1, 0, 0, 16)
	newScoreLbl.TextTruncate = Enum.TextTruncate.AtEnd
	scoreLabel = newScoreLbl

	local track = Instance.new("Frame")
	track.Name = "TimingTrack"
	track.Position = UDim2.fromOffset(0, 44)
	track.Size = UDim2.new(1, 0, 0, 24)
	track.BackgroundColor3 = Color3.fromRGB(226, 232, 240)
	track.BorderSizePixel = 0
	track.ClipsDescendants = true
	track.Parent = voliCard
	CompetitionUIHelpers.addCorner(track, 8)
	CompetitionUIHelpers.addStroke(track, Colors.Border, 1)

	local midZone = Instance.new("Frame")
	midZone.Name = "GoodZone"
	midZone.AnchorPoint = Vector2.new(0.5, 0.5)
	midZone.Position = UDim2.fromScale(0.5, 0.5)
	midZone.Size = UDim2.fromScale(0.46, 1)
	midZone.BackgroundColor3 = Color3.fromRGB(134, 239, 172)
	midZone.BorderSizePixel = 0
	midZone.Parent = track

	local sweetZone = Instance.new("Frame")
	sweetZone.Name = "SweetZone"
	sweetZone.AnchorPoint = Vector2.new(0.5, 0.5)
	sweetZone.Position = UDim2.fromScale(0.5, 0.5)
	sweetZone.Size = UDim2.fromScale(0.18, 1)
	sweetZone.BackgroundColor3 = Colors.Gold
	sweetZone.BorderSizePixel = 0
	sweetZone.Parent = track

	local newMarker = Instance.new("Frame")
	newMarker.Name = "TimingMarker"
	newMarker.AnchorPoint = Vector2.new(0.5, 0.5)
	newMarker.Position = UDim2.fromScale(0.5, 0.5)
	newMarker.Size = UDim2.new(0, 8, 1, 0)
	newMarker.BackgroundColor3 = Colors.MarkerDark
	newMarker.BorderSizePixel = 0
	newMarker.ZIndex = 3
	newMarker.Parent = track
	CompetitionUIHelpers.addCorner(newMarker, 4)
	markerFrame = newMarker

	local newHitBtn = CompetitionUIHelpers.createButton(voliCard, {
		name = "HitButton",
		text = "Pukul!",
		bgColor = Colors.Green,
		textColor = Colors.White,
		textSize = 14,
		anchorPoint = Vector2.new(0, 1),
		position = UDim2.fromScale(0, 1),
		size = UDim2.new(1, 0, 0, ACTION_BUTTON_HEIGHT),
		cornerRadius = 10,
	})
	newHitBtn.AutoButtonColor = false
	trackConn(newHitBtn.Activated:Connect(function()
		local quality = computeTimingQuality(markerRatio)
		performPlaygroundAction(GAME_VOLI_RALLY, quality)
	end))
	hitBtn = newHitBtn

	local swingCard = CompetitionUIHelpers.createCard(
		scroll,
		"SwingCard",
		Colors.CardBg,
		Colors.Warm,
		12,
		1.2
	)
	swingCard.LayoutOrder = 3
	swingCard.Size = UDim2.new(1, 0, 0, 88)
	CompetitionUIHelpers.addPadding(swingCard, 10, 12, 10, 12)

	local swingDesc = CompetitionUIHelpers.createLabel(
		swingCard,
		"Ayunan santai untuk melepas penat dan dapat bonus.",
		12,
		Colors.Muted,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	swingDesc.Size = UDim2.new(1, 0, 0, 18)
	swingDesc.TextTruncate = Enum.TextTruncate.AtEnd

	local newSwingBtn = CompetitionUIHelpers.createButton(swingCard, {
		name = "SwingButton",
		text = "Ayunan Santai",
		bgColor = Colors.Warm,
		textColor = Colors.White,
		textSize = 14,
		anchorPoint = Vector2.new(0, 1),
		position = UDim2.fromScale(0, 1),
		size = UDim2.new(1, 0, 0, ACTION_BUTTON_HEIGHT),
		cornerRadius = 10,
	})
	newSwingBtn.AutoButtonColor = false
	trackConn(newSwingBtn.Activated:Connect(function()
		performPlaygroundAction(GAME_AYUNAN_SANTAI, nil)
	end))
	swingBtn = newSwingBtn

	local statusCard = CompetitionUIHelpers.createCard(
		scroll,
		"StatusCard",
		Colors.Surface,
		Colors.Border,
		10,
		1
	)
	statusCard.LayoutOrder = 4
	statusCard.Size = UDim2.new(1, 0, 0, 44)

	local newStatusLbl = CompetitionUIHelpers.createLabel(
		statusCard,
		"Pilih permainan untuk mulai bersenang-senang!",
		12,
		Colors.Text,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Center
	)
	newStatusLbl.Position = UDim2.fromOffset(8, 2)
	newStatusLbl.Size = UDim2.new(1, -16, 1, -4)
	newStatusLbl.TextWrapped = true
	statusLabel = newStatusLbl

	gui.Destroying:Connect(function()
		stopLoop()
		if inputConn ~= nil then
			inputConn:Disconnect()
			inputConn = nil
		end
		clearTrackedConns()
		screenGui = nil
		shell = nil
		coinsValLabel = nil
		xpValLabel = nil
		clubValLabel = nil
		cooldownValLabel = nil
		scoreLabel = nil
		markerFrame = nil
		statusLabel = nil
		hitBtn = nil
		swingBtn = nil
		isOpenFlag = false
	end)

	screenGui = gui
	shell = modalShell
	renderRewards()
	syncCooldownAndButtons()
end

function PlaygroundUI.isOpen(): boolean
	return isOpenFlag
end

function PlaygroundUI.open(): ()
	if not initialized then
		return
	end
	buildGui()
	if shell == nil then
		return
	end
	isOpenFlag = true
	shell.backdrop.Visible = true
	playSfx("open")
	renderRewards()
	syncCooldownAndButtons()
	startLoop()
end

function PlaygroundUI.close(): ()
	if not isOpenFlag then
		return
	end
	isOpenFlag = false
	stopLoop()
	if shell ~= nil then
		shell.backdrop.Visible = false
	end
	playSfx("close")
end

function PlaygroundUI.toggle(): ()
	if isOpenFlag then
		PlaygroundUI.close()
	else
		PlaygroundUI.open()
	end
end

function PlaygroundUI.init(remotes: any, opts: PlaygroundUIOptions?): ()
	remotesRef = remotes
	if type(opts) == "table" then
		playSfxFn = opts.playSfx
		if type(opts.invokeTimeoutSec) == "number" and opts.invokeTimeoutSec > 0 then
			invokeTimeoutSec = opts.invokeTimeoutSec
		end
	else
		playSfxFn = nil
		invokeTimeoutSec = INVOKE_TIMEOUT_DEFAULT
	end

	if inputConn ~= nil then
		inputConn:Disconnect()
		inputConn = nil
	end
	inputConn = UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed or not isOpenFlag then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape then
			PlaygroundUI.close()
		end
	end)

	initialized = true
	buildGui()
end

return PlaygroundUI
