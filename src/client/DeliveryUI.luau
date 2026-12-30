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

export type DeliveryUIOptions = {
	playSfx: ((key: string) -> ())?,
	invokeTimeoutSec: number?,
}

type DeliveryJobPayload = {
	activeJob: Types.DeliveryJob?,
	offeredJob: Types.DeliveryJob?,
	completedCount: number,
	combo: number,
	cooldownRemainingSec: number,
}

local GUI_NAME = "DeliveryGui"
local DISPLAY_ORDER = 25
local HEADER_HEIGHT_PX = 54
local MIN_TOUCH_HEIGHT = 44
local ACTION_BUTTON_HEIGHT = 46
local INVOKE_TIMEOUT_DEFAULT = 8

local BaseColors = CompetitionUIHelpers.Colors
local UIv6 = SchoolPalette.UIv6
local Colors = table.freeze({
	Primary = UIv6.DeliveryBlue,
	PrimaryDark = Color3.fromRGB(29, 78, 216),
	Urgent = UIv6.DeliveryUrgent,
	CardBg = BaseColors.White,
	ShellBg = BaseColors.CreamCard,
	ShellBorder = UIv6.DeliveryBlue,
	Surface = BaseColors.SoftSurface,
	Border = BaseColors.SoftBorder,
	Text = BaseColors.SlateText,
	Muted = BaseColors.SlateMuted,
	Success = BaseColors.EmeraldSuccessDark,
	Gold = UIv6.RainBonusGold,
	GoldDark = UIv6.KoperasiGold,
	Disabled = Color3.fromRGB(148, 163, 184),
	White = BaseColors.White,
})

local DeliveryUI = {}

local initialized = false
local isOpenFlag = false
local isBusy = false
local loadToken = 0
local remotesRef: any = nil
local playSfxFn: ((key: string) -> ())? = nil
local invokeTimeoutSec = INVOKE_TIMEOUT_DEFAULT

local activeJob: Types.DeliveryJob? = nil
local offeredJob: Types.DeliveryJob? = nil
local completedCount = 0
local combo = 0
local cooldownEndClock = 0

local screenGui: ScreenGui? = nil
local shell: CompetitionUIHelpers.ModalShell? = nil
local modeBadgeLabel: TextLabel? = nil
local itemLabel: TextLabel? = nil
local recipientLabel: TextLabel? = nil
local routeLabel: TextLabel? = nil
local distanceLabel: TextLabel? = nil
local rewardLabel: TextLabel? = nil
local timerLabel: TextLabel? = nil
local completedValLabel: TextLabel? = nil
local comboValLabel: TextLabel? = nil
local cooldownValLabel: TextLabel? = nil
local statusLabel: TextLabel? = nil
local acceptBtn: TextButton? = nil
local completeBtn: TextButton? = nil
local cancelBtn: TextButton? = nil

local heartbeatConn: RBXScriptConnection? = nil
local deliveryUpdatedConn: RBXScriptConnection? = nil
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

local function formatNodeLabel(nodeId: string): string
	local spaced = string.gsub(nodeId, "_", " ")
	local formatted = string.gsub(spaced, "(%a)([%w]*)", function(first: string, rest: string)
		return string.upper(first) .. rest
	end)
	return formatted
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

local function syncActionButtons(): ()
	local hasActive = activeJob ~= nil
	local hasOffer = offeredJob ~= nil
	local cdLeft = getCooldownRemaining()

	if acceptBtn ~= nil then
		local canAccept = (not isBusy) and (not hasActive) and cdLeft == 0
		acceptBtn.Active = canAccept
		acceptBtn.BackgroundColor3 = if canAccept then Colors.Primary else Colors.Disabled
		acceptBtn.Text = if not hasActive and cdLeft > 0
			then string.format("Tunggu %dd", cdLeft)
			else "Ambil Tugas"
	end

	if completeBtn ~= nil then
		local canComplete = (not isBusy) and hasActive
		completeBtn.Active = canComplete
		completeBtn.BackgroundColor3 = if canComplete then Colors.Success else Colors.Disabled
	end

	if cancelBtn ~= nil then
		local canCancel = (not isBusy) and hasActive
		cancelBtn.Active = canCancel
		cancelBtn.BackgroundColor3 = if canCancel then Colors.Urgent else Colors.Disabled
	end
end

local function updateTimerDisplay(): ()
	local cdLeft = getCooldownRemaining()
	if cooldownValLabel ~= nil then
		cooldownValLabel.Text = if cdLeft > 0 then string.format("%dd", cdLeft) else "Siap"
		cooldownValLabel.TextColor3 = if cdLeft > 0 then Colors.Urgent else Colors.Success
	end

	if timerLabel ~= nil then
		local job = activeJob
		if job ~= nil and type(job.expiresAt) == "number" then
			local rem = math.max(0, job.expiresAt - os.time())
			timerLabel.Text = string.format("Sisa waktu: %dd", rem)
			timerLabel.TextColor3 = if rem <= 30 then Colors.Urgent else Colors.Muted
		elseif job ~= nil then
			timerLabel.Text = string.format("Min. perjalanan: %.0fd", job.minTravelSec)
			timerLabel.TextColor3 = Colors.Muted
		elseif cdLeft > 0 then
			timerLabel.Text = string.format("Istirahat %dd sebelum tugas baru", cdLeft)
			timerLabel.TextColor3 = Colors.Urgent
		else
			timerLabel.Text = "Siap diantar sekarang!"
			timerLabel.TextColor3 = Colors.Success
		end
	end
end

local function renderState(): ()
	if completedValLabel ~= nil then
		completedValLabel.Text = tostring(completedCount)
	end
	if comboValLabel ~= nil then
		comboValLabel.Text = string.format("x%d", combo)
		comboValLabel.TextColor3 = if combo >= 2 then Colors.GoldDark else Colors.Primary
	end

	local displayJob = activeJob or offeredJob
	if activeJob ~= nil then
		if modeBadgeLabel ~= nil then
			modeBadgeLabel.Text = "SEDANG DIANTAR"
			modeBadgeLabel.BackgroundColor3 = Colors.Urgent
			modeBadgeLabel.TextColor3 = Colors.White
		end
	elseif offeredJob ~= nil then
		if modeBadgeLabel ~= nil then
			modeBadgeLabel.Text = "TUGAS TERSEDIA"
			modeBadgeLabel.BackgroundColor3 = Colors.Primary
			modeBadgeLabel.TextColor3 = Colors.White
		end
	else
		if modeBadgeLabel ~= nil then
			modeBadgeLabel.Text = if getCooldownRemaining() > 0 then "ISTIRAHAT" else "MENUNGGU"
			modeBadgeLabel.BackgroundColor3 = Colors.Disabled
			modeBadgeLabel.TextColor3 = Colors.White
		end
	end

	if displayJob ~= nil then
		if itemLabel ~= nil then
			itemLabel.Text = displayJob.itemLabel
		end
		if recipientLabel ~= nil then
			recipientLabel.Text = "Penerima: " .. displayJob.recipientName
		end
		if routeLabel ~= nil then
			routeLabel.Text = string.format(
				"%s  →  %s",
				formatNodeLabel(displayJob.pickupNode),
				formatNodeLabel(displayJob.dropoffNode)
			)
		end
		if distanceLabel ~= nil then
			distanceLabel.Text = string.format("Jarak: %.1f m", displayJob.distanceM)
		end
		if rewardLabel ~= nil then
			rewardLabel.Text = string.format(
				"Hadiah: +%d Koin  •  +%d XP",
				displayJob.rewardCoins,
				displayJob.rewardXp
			)
		end
	else
		local cdLeft = getCooldownRemaining()
		if itemLabel ~= nil then
			itemLabel.Text = if cdLeft > 0
				then "Istirahat sejenak..."
				else "Belum ada paket tersedia"
		end
		if recipientLabel ~= nil then
			recipientLabel.Text = "Penerima: -"
		end
		if routeLabel ~= nil then
			routeLabel.Text = "-  →  -"
		end
		if distanceLabel ~= nil then
			distanceLabel.Text = "Jarak: -"
		end
		if rewardLabel ~= nil then
			rewardLabel.Text = "Hadiah: -"
		end
	end

	updateTimerDisplay()
	syncActionButtons()
end

local function applyStateTable(raw: any, updateOffered: boolean): ()
	if type(raw) ~= "table" then
		return
	end
	if raw.activeJob ~= nil and type(raw.activeJob) == "table" then
		activeJob = raw.activeJob :: Types.DeliveryJob
	else
		activeJob = nil
	end
	if updateOffered then
		if raw.offeredJob ~= nil and type(raw.offeredJob) == "table" then
			offeredJob = raw.offeredJob :: Types.DeliveryJob
		else
			offeredJob = nil
		end
	elseif activeJob ~= nil then
		offeredJob = nil
	end
	if type(raw.completedCount) == "number" then
		completedCount = math.max(0, math.floor(raw.completedCount))
	end
	if type(raw.combo) == "number" then
		combo = math.max(0, math.floor(raw.combo))
	end
	if type(raw.cooldownRemainingSec) == "number" then
		setCooldown(raw.cooldownRemainingSec)
	end
	renderState()
end

local function stopTimerLoop(): ()
	if heartbeatConn ~= nil then
		heartbeatConn:Disconnect()
		heartbeatConn = nil
	end
end

local fetchJob: () -> ()

local function startTimerLoop(): ()
	if heartbeatConn ~= nil then
		return
	end
	local lastTick = 0
	local wasCoolingDown = getCooldownRemaining() > 0
	heartbeatConn = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if now - lastTick < 0.25 then
			return
		end
		lastTick = now

		local cdLeft = getCooldownRemaining()
		updateTimerDisplay()
		syncActionButtons()

		if wasCoolingDown and cdLeft == 0 then
			wasCoolingDown = false
			if isOpenFlag and activeJob == nil and offeredJob == nil and not isBusy then
				fetchJob()
			end
		elseif cdLeft > 0 then
			wasCoolingDown = true
		end
	end)
end

fetchJob = function(): ()
	if remotesRef == nil or remotesRef.DeliveryGetJob == nil then
		setStatus("Layanan antar paket belum tersedia.", Colors.Urgent)
		return
	end

	loadToken += 1
	local myToken = loadToken
	task.spawn(function()
		local ok, result = RemoteInvokeHelper.invokeWithTimeout(
			remotesRef.DeliveryGetJob,
			invokeTimeoutSec
		)
		if myToken ~= loadToken then
			return
		end
		if ok and type(result) == "table" then
			applyStateTable(result :: DeliveryJobPayload, true)
			if activeJob ~= nil then
				setStatus("Antar paket ke tujuan lalu tekan Selesai Antar.", Colors.Primary)
			elseif offeredJob ~= nil then
				setStatus("Tugas baru siap diambil!", Colors.Success)
			elseif getCooldownRemaining() > 0 then
				setStatus("Tunggu jeda selesai untuk tugas berikutnya.", Colors.Muted)
			end
		elseif not ok and result == "timeout" then
			setStatus("Koneksi lambat, gagal memuat tugas antar.", Colors.Urgent)
		end
	end)
end

local function handleAccept(): ()
	playSfx("click")
	if isBusy or activeJob ~= nil then
		return
	end
	if getCooldownRemaining() > 0 then
		setStatus(
			string.format("Tunggu %d detik sebelum ambil tugas baru.", getCooldownRemaining()),
			Colors.Urgent
		)
		return
	end
	if remotesRef == nil or remotesRef.DeliveryAccept == nil then
		setStatus("Layanan antar paket belum siap.", Colors.Urgent)
		return
	end

	isBusy = true
	syncActionButtons()
	setStatus("Mengambil tugas pengantaran...", Colors.Primary)

	local jobId = if offeredJob ~= nil then offeredJob.jobId else nil
	local ok, result = RemoteInvokeHelper.invokeWithTimeout(
		remotesRef.DeliveryAccept,
		invokeTimeoutSec,
		jobId
	)
	isBusy = false

	if ok and type(result) == "table" and result.ok == true then
		playSfx("bell_bike")
		if type(result.state) == "table" then
			applyStateTable(result.state, false)
		elseif type(result.job) == "table" then
			activeJob = result.job :: Types.DeliveryJob
			offeredJob = nil
			renderState()
		end
		local msg = if type(result.message) == "string"
			then result.message
			else "Tugas pengantaran diterima!"
		setStatus(msg, Colors.Success)
	else
		if ok and type(result) == "table" and type(result.state) == "table" then
			applyStateTable(result.state, false)
		end
		local msg = if ok and type(result) == "table" and type(result.message) == "string"
			then result.message
			elseif not ok and result == "timeout" then "Koneksi lambat, coba lagi."
			else "Gagal mengambil tugas pengantaran."
		setStatus(msg, Colors.Urgent)
		syncActionButtons()
	end
end

local function handleComplete(): ()
	playSfx("click")
	if isBusy or activeJob == nil then
		return
	end
	if remotesRef == nil or remotesRef.DeliveryComplete == nil then
		setStatus("Layanan antar paket belum siap.", Colors.Urgent)
		return
	end

	isBusy = true
	syncActionButtons()
	setStatus("Memverifikasi pengantaran...", Colors.Primary)

	local ok, result = RemoteInvokeHelper.invokeWithTimeout(
		remotesRef.DeliveryComplete,
		invokeTimeoutSec
	)
	isBusy = false

	if ok and type(result) == "table" and result.ok == true then
		playSfx("delivery_done")
		if type(result.state) == "table" then
			applyStateTable(result.state, true)
		else
			activeJob = nil
			offeredJob = nil
			renderState()
		end
		local extra = if result.badgeAwarded == true
			then " [Lencana Kurir!]"
			elseif result.titleUnlocked == true then " [Gelar Baru!]"
			else ""
		local msg = if type(result.message) == "string"
			then result.message .. extra
			else "Paket terkirim!" .. extra
		setStatus(msg, Colors.Success)
	else
		if ok and type(result) == "table" and type(result.state) == "table" then
			applyStateTable(result.state, false)
		end
		local msg = if ok and type(result) == "table" and type(result.message) == "string"
			then result.message
			elseif not ok and result == "timeout" then "Koneksi lambat, coba lagi."
			else "Belum bisa menyelesaikan pengantaran."
		setStatus(msg, Colors.Urgent)
		syncActionButtons()
	end
end

local function handleCancel(): ()
	playSfx("click")
	if isBusy or activeJob == nil then
		return
	end
	if remotesRef == nil or remotesRef.DeliveryCancel == nil then
		setStatus("Layanan antar paket belum siap.", Colors.Urgent)
		return
	end

	isBusy = true
	syncActionButtons()
	setStatus("Membatalkan pengantaran...", Colors.Muted)

	local ok, result = RemoteInvokeHelper.invokeWithTimeout(
		remotesRef.DeliveryCancel,
		invokeTimeoutSec
	)
	isBusy = false

	if ok and type(result) == "table" and result.ok == true then
		if type(result.state) == "table" then
			applyStateTable(result.state, true)
		else
			activeJob = nil
			offeredJob = nil
			renderState()
		end
		local msg = if type(result.message) == "string"
			then result.message
			else "Pengantaran dibatalkan."
		setStatus(msg, Colors.Muted)
	else
		local msg = if ok and type(result) == "table" and type(result.message) == "string"
			then result.message
			elseif not ok and result == "timeout" then "Koneksi lambat, coba lagi."
			else "Gagal membatalkan pengantaran."
		setStatus(msg, Colors.Urgent)
		syncActionButtons()
	end
end

local function buildStatChip(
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
	card.Size = UDim2.new(0.32, 0, 1, 0)

	local titleLbl = CompetitionUIHelpers.createLabel(
		card,
		title,
		11,
		Colors.Muted,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Center
	)
	titleLbl.Position = UDim2.fromOffset(4, 5)
	titleLbl.Size = UDim2.new(1, -8, 0, 15)

	local valLbl = CompetitionUIHelpers.createLabel(
		card,
		initialVal,
		15,
		valColor,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	valLbl.Position = UDim2.fromOffset(4, 21)
	valLbl.Size = UDim2.new(1, -8, 0, 22)
	return valLbl
end

local function disconnectDeliveryUpdated(): ()
	if deliveryUpdatedConn ~= nil then
		deliveryUpdatedConn:Disconnect()
		deliveryUpdatedConn = nil
	end
end

local function bindDeliveryUpdated(): ()
	disconnectDeliveryUpdated()
	if remotesRef == nil or remotesRef.DeliveryUpdated == nil then
		return
	end
	deliveryUpdatedConn = remotesRef.DeliveryUpdated.OnClientEvent:Connect(function(state: any)
		if type(state) ~= "table" then
			return
		end
		local prevActive = activeJob ~= nil
		applyStateTable(state, false)
		if isOpenFlag and prevActive and activeJob == nil and getCooldownRemaining() == 0 then
			fetchJob()
		end
	end)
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
		title = "Antar Paket Dusun",
		backdropName = "DeliveryBackdrop",
		cardName = "DeliveryCard",
		headerColor1 = Colors.Primary,
		headerColor2 = Colors.PrimaryDark,
		cardColor = Colors.ShellBg,
		borderColor = Colors.ShellBorder,
		cardSize = UDim2.fromScale(0.92, 0.72),
		maxSize = Vector2.new(460, 440),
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
	modalShell.closeButton.TextColor3 = Colors.PrimaryDark
	trackConn(modalShell.closeButton.Activated:Connect(function()
		DeliveryUI.close()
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
	statsRow.Size = UDim2.new(1, 0, 0, 48)
	statsRow.BackgroundTransparency = 1
	statsRow.Parent = scroll

	local statsLayout = Instance.new("UIListLayout")
	statsLayout.FillDirection = Enum.FillDirection.Horizontal
	statsLayout.HorizontalFlex = Enum.UIFlexAlignment.Fill
	statsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	statsLayout.Padding = UDim.new(0, 6)
	statsLayout.Parent = statsRow

	completedValLabel = buildStatChip(statsRow, "CompletedChip", "Selesai", "0", Colors.Text, 1)
	comboValLabel = buildStatChip(statsRow, "ComboChip", "Combo", "x0", Colors.Primary, 2)
	cooldownValLabel = buildStatChip(statsRow, "CooldownChip", "Status", "Siap", Colors.Success, 3)

	local jobCard = CompetitionUIHelpers.createCard(
		scroll,
		"JobCard",
		Colors.CardBg,
		Colors.Border,
		12,
		1.2
	)
	jobCard.LayoutOrder = 2
	jobCard.Size = UDim2.new(1, 0, 0, 148)
	CompetitionUIHelpers.addPadding(jobCard, 10, 12, 10, 12)

	local badge = CompetitionUIHelpers.createLabel(
		jobCard,
		"MEMUAT",
		10,
		Colors.White,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	badge.Name = "ModeBadge"
	badge.BackgroundTransparency = 0
	badge.BackgroundColor3 = Colors.Primary
	badge.Size = UDim2.fromOffset(112, 22)
	CompetitionUIHelpers.addCorner(badge, 6)
	modeBadgeLabel = badge

	local newItemLbl = CompetitionUIHelpers.createLabel(
		jobCard,
		"Memuat tugas antar...",
		16,
		Colors.Text,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	newItemLbl.Position = UDim2.fromOffset(0, 26)
	newItemLbl.Size = UDim2.new(1, 0, 0, 22)
	newItemLbl.TextTruncate = Enum.TextTruncate.AtEnd
	itemLabel = newItemLbl

	local newRecipLbl = CompetitionUIHelpers.createLabel(
		jobCard,
		"Penerima: -",
		13,
		Colors.Text,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	newRecipLbl.Position = UDim2.fromOffset(0, 49)
	newRecipLbl.Size = UDim2.new(1, 0, 0, 18)
	newRecipLbl.TextTruncate = Enum.TextTruncate.AtEnd
	recipientLabel = newRecipLbl

	local newRouteLbl = CompetitionUIHelpers.createLabel(
		jobCard,
		"-  →  -",
		12,
		Colors.PrimaryDark,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	newRouteLbl.Position = UDim2.fromOffset(0, 69)
	newRouteLbl.Size = UDim2.new(1, 0, 0, 18)
	newRouteLbl.TextTruncate = Enum.TextTruncate.AtEnd
	routeLabel = newRouteLbl

	local newDistLbl = CompetitionUIHelpers.createLabel(
		jobCard,
		"Jarak: -",
		12,
		Colors.Muted,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	newDistLbl.Position = UDim2.fromOffset(0, 89)
	newDistLbl.Size = UDim2.new(1, 0, 0, 16)
	distanceLabel = newDistLbl

	local newRewardLbl = CompetitionUIHelpers.createLabel(
		jobCard,
		"Hadiah: -",
		13,
		Colors.Success,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	newRewardLbl.Position = UDim2.fromOffset(0, 106)
	newRewardLbl.Size = UDim2.new(1, 0, 0, 18)
	rewardLabel = newRewardLbl

	local newTimerLbl = CompetitionUIHelpers.createLabel(
		jobCard,
		"",
		11,
		Colors.Muted,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Right
	)
	newTimerLbl.AnchorPoint = Vector2.new(1, 0)
	newTimerLbl.Position = UDim2.fromScale(1, 0)
	newTimerLbl.Size = UDim2.new(1, -118, 0, 22)
	newTimerLbl.TextTruncate = Enum.TextTruncate.AtEnd
	timerLabel = newTimerLbl

	local statusCard = CompetitionUIHelpers.createCard(
		scroll,
		"StatusCard",
		Colors.Surface,
		Colors.Border,
		10,
		1
	)
	statusCard.LayoutOrder = 3
	statusCard.Size = UDim2.new(1, 0, 0, 44)

	local newStatusLbl = CompetitionUIHelpers.createLabel(
		statusCard,
		"Tekan Ambil Tugas untuk mulai mengantar paket.",
		12,
		Colors.Text,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Center
	)
	newStatusLbl.Position = UDim2.fromOffset(8, 2)
	newStatusLbl.Size = UDim2.new(1, -16, 1, -4)
	newStatusLbl.TextWrapped = true
	statusLabel = newStatusLbl

	local btnRow = Instance.new("Frame")
	btnRow.Name = "ActionRow"
	btnRow.LayoutOrder = 4
	btnRow.Size = UDim2.new(1, 0, 0, ACTION_BUTTON_HEIGHT)
	btnRow.BackgroundTransparency = 1
	btnRow.Parent = scroll

	local btnLayout = Instance.new("UIListLayout")
	btnLayout.FillDirection = Enum.FillDirection.Horizontal
	btnLayout.HorizontalFlex = Enum.UIFlexAlignment.Fill
	btnLayout.SortOrder = Enum.SortOrder.LayoutOrder
	btnLayout.Padding = UDim.new(0, 6)
	btnLayout.Parent = btnRow

	local newAcceptBtn = CompetitionUIHelpers.createButton(btnRow, {
		name = "AcceptButton",
		text = "Ambil Tugas",
		bgColor = Colors.Primary,
		textColor = Colors.White,
		textSize = 13,
		size = UDim2.new(0.34, 0, 1, 0),
		layoutOrder = 1,
		cornerRadius = 10,
	})
	newAcceptBtn.AutoButtonColor = false
	trackConn(newAcceptBtn.Activated:Connect(handleAccept))
	acceptBtn = newAcceptBtn

	local newCompleteBtn = CompetitionUIHelpers.createButton(btnRow, {
		name = "CompleteButton",
		text = "Selesai Antar",
		bgColor = Colors.Success,
		textColor = Colors.White,
		textSize = 13,
		size = UDim2.new(0.36, 0, 1, 0),
		layoutOrder = 2,
		cornerRadius = 10,
	})
	newCompleteBtn.AutoButtonColor = false
	trackConn(newCompleteBtn.Activated:Connect(handleComplete))
	completeBtn = newCompleteBtn

	local newCancelBtn = CompetitionUIHelpers.createButton(btnRow, {
		name = "CancelButton",
		text = "Batal",
		bgColor = Colors.Urgent,
		textColor = Colors.White,
		textSize = 13,
		size = UDim2.new(0.24, 0, 1, 0),
		layoutOrder = 3,
		cornerRadius = 10,
	})
	newCancelBtn.AutoButtonColor = false
	trackConn(newCancelBtn.Activated:Connect(handleCancel))
	cancelBtn = newCancelBtn

	gui.Destroying:Connect(function()
		stopTimerLoop()
		disconnectDeliveryUpdated()
		if inputConn ~= nil then
			inputConn:Disconnect()
			inputConn = nil
		end
		clearTrackedConns()
		screenGui = nil
		shell = nil
		modeBadgeLabel = nil
		itemLabel = nil
		recipientLabel = nil
		routeLabel = nil
		distanceLabel = nil
		rewardLabel = nil
		timerLabel = nil
		completedValLabel = nil
		comboValLabel = nil
		cooldownValLabel = nil
		statusLabel = nil
		acceptBtn = nil
		completeBtn = nil
		cancelBtn = nil
		isOpenFlag = false
	end)

	screenGui = gui
	shell = modalShell
	renderState()
end

function DeliveryUI.isOpen(): boolean
	return isOpenFlag
end

function DeliveryUI.open(): ()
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
	renderState()
	startTimerLoop()
	fetchJob()
end

function DeliveryUI.close(): ()
	if not isOpenFlag then
		return
	end
	isOpenFlag = false
	stopTimerLoop()
	if shell ~= nil then
		shell.backdrop.Visible = false
	end
	playSfx("close")
end

function DeliveryUI.toggle(): ()
	if isOpenFlag then
		DeliveryUI.close()
	else
		DeliveryUI.open()
	end
end

function DeliveryUI.init(remotes: any, opts: DeliveryUIOptions?): ()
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
			DeliveryUI.close()
		end
	end)

	bindDeliveryUpdated()
	initialized = true
	buildGui()
end

return DeliveryUI
