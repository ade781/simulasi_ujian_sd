--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local Types = require(Shared:WaitForChild("Types"))

local CompetitionUIHelpers = require(script.Parent:WaitForChild("CompetitionUIHelpers"))
local RemoteInvokeHelper = require(script.Parent:WaitForChild("RemoteInvokeHelper"))

export type FarmUIOptions = {
	playSfx: ((key: string) -> ())?,
	invokeTimeoutSec: number?,
}

type PlotPhase = "empty" | "growing" | "ready"

type PlotWidget = {
	card: Frame,
	soilAccent: Frame,
	badgeLabel: TextLabel,
	infoLabel: TextLabel,
	bar: CompetitionUIHelpers.ProgressBarRefs,
	actionBtn: TextButton,
	phase: PlotPhase,
	watered: boolean,
}

type CropButtonRefs = {
	btn: TextButton,
	stroke: UIStroke,
	nameLabel: TextLabel,
	priceLabel: TextLabel,
}

local GUI_NAME = "FarmUIGui"
local DISPLAY_ORDER = 25
local HEADER_HEIGHT_PX = 52
local MIN_TOUCH_HEIGHT = 44
local INVOKE_TIMEOUT_DEFAULT = 8
local COUNTDOWN_INTERVAL_SEC = 0.2

local FARM_CONFIG = Config.FARM_CONFIG
local PLOT_COUNT = FARM_CONFIG.plotCount
local CROP_DEFS: { Types.CropDef } = FARM_CONFIG.crops

local CROPS_BY_ID: { [string]: Types.CropDef } = {}
for _, def in ipairs(CROP_DEFS) do
	CROPS_BY_ID[def.id] = def
end

local Colors = CompetitionUIHelpers.Colors
local UIv6 = SchoolPalette.UIv6

local FarmColors = table.freeze({
	HeaderA = UIv6.KoperasiTeal,
	HeaderB = Colors.EmeraldSuccessDark,
	SoilDry = UIv6.SoilDry,
	SoilWet = UIv6.SoilWet,
	CropGrow = UIv6.CropGrow,
	CropReady = UIv6.CropReady,
	WaterBtn = UIv6.DeliveryBlue,
	SellBtn = UIv6.KoperasiGold,
	BagBg = UIv6.KoperasiBg,
	BagBorder = UIv6.KoperasiTeal,
	MutedBtn = Color3.fromRGB(148, 163, 184),
	EmptyTrack = Color3.fromRGB(226, 232, 240),
	CropUnselectedBg = Color3.fromRGB(255, 255, 255),
	CropSelectedBg = Color3.fromRGB(220, 252, 231),
	StatusInfoBg = Color3.fromRGB(224, 242, 254),
	StatusInfoFg = Color3.fromRGB(12, 74, 110),
	StatusOkBg = Color3.fromRGB(209, 250, 229),
	StatusOkFg = Color3.fromRGB(6, 95, 70),
	StatusWarnBg = Color3.fromRGB(254, 243, 199),
	StatusWarnFg = Color3.fromRGB(146, 64, 14),
	StatusErrBg = Color3.fromRGB(254, 226, 226),
	StatusErrFg = Color3.fromRGB(153, 27, 27),
})

local FarmUI = {}

local initialized = false
local isOpenFlag = false
local isBusy = false
local loadToken = 0
local remotesRef: any = nil
local playSfxFn: ((key: string) -> ())? = nil
local invokeTimeoutSec = INVOKE_TIMEOUT_DEFAULT

local selectedCropId = if #CROP_DEFS > 0 then CROP_DEFS[1].id else "kangkung"
local currentState: Types.FarmState? = nil
local plotDeadlines: { [number]: number } = {}
local plotGrowTotals: { [number]: number } = {}

local screenGui: ScreenGui? = nil
local shell: CompetitionUIHelpers.ModalShell? = nil
local statusLabel: TextLabel? = nil
local bagCountLabel: TextLabel? = nil
local bagDetailLabel: TextLabel? = nil
local bagTotalHarvestLabel: TextLabel? = nil
local sellAllBtn: TextButton? = nil
local plotWidgets: { [number]: PlotWidget } = {}
local cropButtons: { [string]: CropButtonRefs } = {}

local connections: { RBXScriptConnection } = {}
local countdownConn: RBXScriptConnection? = nil
local inputConn: RBXScriptConnection? = nil
local lastTickClock = 0

local function playSfx(key: string): ()
	if playSfxFn ~= nil then
		pcall(playSfxFn, key)
	end
end

local function trackConn(conn: RBXScriptConnection): ()
	table.insert(connections, conn)
end

local function clearTrackedConns(): ()
	for _, conn in ipairs(connections) do
		if conn.Connected then
			conn:Disconnect()
		end
	end
	table.clear(connections)
end

local function getRemoteFunction(name: string): RemoteFunction?
	if type(remotesRef) ~= "table" then
		return nil
	end
	local remote = remotesRef[name]
	if typeof(remote) == "Instance" and remote:IsA("RemoteFunction") then
		return remote
	end
	return nil
end

local function setStatus(text: string, kind: "info" | "ok" | "warn" | "err"): ()
	local lbl = statusLabel
	if lbl == nil then
		return
	end
	if kind == "ok" then
		lbl.BackgroundColor3 = FarmColors.StatusOkBg
		lbl.TextColor3 = FarmColors.StatusOkFg
	elseif kind == "warn" then
		lbl.BackgroundColor3 = FarmColors.StatusWarnBg
		lbl.TextColor3 = FarmColors.StatusWarnFg
	elseif kind == "err" then
		lbl.BackgroundColor3 = FarmColors.StatusErrBg
		lbl.TextColor3 = FarmColors.StatusErrFg
	else
		lbl.BackgroundColor3 = FarmColors.StatusInfoBg
		lbl.TextColor3 = FarmColors.StatusInfoFg
	end
	lbl.Text = text
end

local function formatRemaining(sec: number): string
	local whole = math.max(0, math.ceil(sec))
	if whole >= 60 then
		local mins = math.floor(whole / 60)
		local rem = whole % 60
		return string.format("%dm %dd", mins, rem)
	end
	return string.format("%dd", whole)
end

local function getPlotData(idx: number): Types.FarmPlotState?
	local state = currentState
	if state == nil or type(state.plots) ~= "table" then
		return nil
	end
	for _, plot in ipairs(state.plots) do
		if plot.index == idx then
			return plot
		end
	end
	return state.plots[idx]
end

local function computeBagTotals(state: Types.FarmState?): (number, number, string)
	if state == nil or type(state.cropBag) ~= "table" then
		return 0, 0, "Belum ada hasil panen."
	end
	local totalItems = 0
	local totalValue = 0
	local parts: { string } = {}
	for _, def in ipairs(CROP_DEFS) do
		local rawQty = state.cropBag[def.id]
		if type(rawQty) == "number" and rawQty > 0 then
			local qty = math.floor(rawQty)
			if qty > 0 then
				totalItems += qty
				totalValue += qty * def.sellValue
				table.insert(parts, string.format("%s x%d", def.name, qty))
			end
		end
	end
	if totalItems == 0 then
		return 0, 0, "Belum ada hasil panen."
	end
	return totalItems, totalValue, table.concat(parts, ", ")
end

local function updateCropSelectionVisuals(): ()
	for id, refs in pairs(cropButtons) do
		local selected = id == selectedCropId
		refs.btn.BackgroundColor3 = if selected
			then FarmColors.CropSelectedBg
			else FarmColors.CropUnselectedBg
		refs.stroke.Color = if selected
			then FarmColors.HeaderA
			else Colors.CreamCardBorder
		refs.stroke.Thickness = if selected then 2.2 else 1.2
		refs.nameLabel.TextColor3 = if selected
			then FarmColors.HeaderB
			else Colors.SlateText
	end
end

local function renderSinglePlot(idx: number, nowClock: number): boolean
	local widget = plotWidgets[idx]
	if widget == nil then
		return false
	end
	local plot = getPlotData(idx)
	local cropId = if plot ~= nil then plot.cropId else nil
	local cropDef = if type(cropId) == "string" then CROPS_BY_ID[cropId] else nil

	if plot == nil or cropDef == nil then
		widget.phase = "empty"
		widget.watered = false
		widget.soilAccent.BackgroundColor3 = FarmColors.SoilDry
		widget.badgeLabel.Text = "Kosong"
		widget.badgeLabel.BackgroundColor3 = FarmColors.EmptyTrack
		widget.badgeLabel.TextColor3 = Colors.SlateMuted
		local selDef = CROPS_BY_ID[selectedCropId]
		widget.infoLabel.Text = if selDef ~= nil
			then string.format("Siap tanam %s", selDef.name)
			else "Pilih benih & tanam"
		CompetitionUIHelpers.setProgressBar(widget.bar, 0, FarmColors.CropGrow)
		widget.actionBtn.Text = "Tanam"
		widget.actionBtn.BackgroundColor3 = if isBusy
			then FarmColors.MutedBtn
			else FarmColors.HeaderB
		widget.actionBtn.TextColor3 = Colors.White
		widget.actionBtn.Active = not isBusy
		return false
	end

	local deadline = plotDeadlines[idx]
	local remaining = if deadline ~= nil
		then math.max(0, deadline - nowClock)
		else math.max(0, plot.remainingSec or 0)
	local isWatered = plot.watered == true
	widget.watered = isWatered

	if remaining <= 0 then
		widget.phase = "ready"
		widget.soilAccent.BackgroundColor3 = FarmColors.CropReady
		widget.badgeLabel.Text = "Siap!"
		widget.badgeLabel.BackgroundColor3 = FarmColors.StatusWarnBg
		widget.badgeLabel.TextColor3 = FarmColors.StatusWarnFg
		widget.infoLabel.Text = string.format("%s • Siap panen", cropDef.name)
		CompetitionUIHelpers.setProgressBar(widget.bar, 1, FarmColors.CropReady)
		widget.actionBtn.Text = "Panen"
		widget.actionBtn.BackgroundColor3 = if isBusy
			then FarmColors.MutedBtn
			else FarmColors.CropReady
		widget.actionBtn.TextColor3 = if isBusy
			then Colors.White
			else Colors.SlateText
		widget.actionBtn.Active = not isBusy
		return false
	end

	widget.phase = "growing"
	widget.soilAccent.BackgroundColor3 = if isWatered
		then FarmColors.SoilWet
		else FarmColors.SoilDry
	widget.badgeLabel.Text = if isWatered then "Disiram" else "Tumbuh"
	widget.badgeLabel.BackgroundColor3 = if isWatered
		then FarmColors.StatusInfoBg
		else FarmColors.StatusOkBg
	widget.badgeLabel.TextColor3 = if isWatered
		then FarmColors.StatusInfoFg
		else FarmColors.StatusOkFg
	widget.infoLabel.Text = string.format(
		"%s • %s",
		cropDef.name,
		formatRemaining(remaining)
	)
	local growTotal = math.max(1, plotGrowTotals[idx] or cropDef.growSec)
	local ratio = math.clamp(1 - (remaining / growTotal), 0.04, 1)
	CompetitionUIHelpers.setProgressBar(widget.bar, ratio, FarmColors.CropGrow)

	if isWatered then
		widget.actionBtn.Text = "Tumbuh..."
		widget.actionBtn.BackgroundColor3 = FarmColors.SoilWet
		widget.actionBtn.TextColor3 = Colors.White
		widget.actionBtn.Active = false
	else
		widget.actionBtn.Text = "Siram"
		widget.actionBtn.BackgroundColor3 = if isBusy
			then FarmColors.MutedBtn
			else FarmColors.WaterBtn
		widget.actionBtn.TextColor3 = Colors.White
		widget.actionBtn.Active = not isBusy
	end
	return true
end

local function stopCountdownLoop(): ()
	if countdownConn ~= nil then
		countdownConn:Disconnect()
		countdownConn = nil
	end
end

local function updateBagSummary(): ()
	local countLbl = bagCountLabel
	local detailLbl = bagDetailLabel
	local totalLbl = bagTotalHarvestLabel
	local sellBtn = sellAllBtn
	local totalItems, totalValue, breakdown = computeBagTotals(currentState)
	if countLbl ~= nil then
		countLbl.Text = string.format("%d item • %d Koin", totalItems, totalValue)
	end
	if detailLbl ~= nil then
		detailLbl.Text = breakdown
	end
	if totalLbl ~= nil then
		local harvested = if currentState ~= nil then currentState.totalHarvested else 0
		totalLbl.Text = string.format("Total panen: %d", harvested)
	end
	if sellBtn ~= nil then
		local canSell = not isBusy and totalItems > 0
		sellBtn.BackgroundColor3 = if canSell
			then FarmColors.SellBtn
			else FarmColors.MutedBtn
		sellBtn.Active = canSell
	end
end

local function renderAll(): ()
	updateCropSelectionVisuals()
	local nowClock = os.clock()
	local anyGrowing = false
	for i = 1, PLOT_COUNT do
		if renderSinglePlot(i, nowClock) then
			anyGrowing = true
		end
	end
	updateBagSummary()

	if isOpenFlag and anyGrowing then
		if countdownConn == nil then
			lastTickClock = nowClock
			countdownConn = RunService.Heartbeat:Connect(function()
				if not isOpenFlag then
					stopCountdownLoop()
					return
				end
				local t = os.clock()
				if t - lastTickClock < COUNTDOWN_INTERVAL_SEC then
					return
				end
				lastTickClock = t
				local stillGrowing = false
				for i = 1, PLOT_COUNT do
					if renderSinglePlot(i, t) then
						stillGrowing = true
					end
				end
				if not stillGrowing then
					stopCountdownLoop()
				end
			end)
		end
	else
		stopCountdownLoop()
	end
end

local function applyServerState(state: Types.FarmState): ()
	currentState = state
	local syncClock = os.clock()
	table.clear(plotDeadlines)
	table.clear(plotGrowTotals)
	if type(state.plots) == "table" then
		for i = 1, PLOT_COUNT do
			local plot = getPlotData(i)
			if plot ~= nil and type(plot.cropId) == "string" then
				local def = CROPS_BY_ID[plot.cropId]
				if def ~= nil then
					local rem = if type(plot.remainingSec) == "number"
						and plot.remainingSec >= 0
						then plot.remainingSec
						else 0
					plotDeadlines[i] = syncClock + rem
					plotGrowTotals[i] = math.max(def.growSec, rem)
				end
			end
		end
	end
	renderAll()
end

local function refreshState(): ()
	local rf = getRemoteFunction("FarmGetState")
	if rf == nil then
		setStatus("Layanan kebun belum siap.", "err")
		return
	end
	loadToken += 1
	local myToken = loadToken
	task.spawn(function()
		local ok, res = RemoteInvokeHelper.invokeWithTimeout(rf, invokeTimeoutSec)
		if myToken ~= loadToken or not isOpenFlag then
			return
		end
		if ok and type(res) == "table" and type(res.plots) == "table" then
			applyServerState(res :: Types.FarmState)
			setStatus("Pilih benih lalu kelola 6 petak kebun.", "info")
		else
			setStatus("Gagal memuat data kebun. Coba buka ulang.", "err")
		end
	end)
end

local function invokeFarmAction(
	remoteName: string,
	successSfx: string,
	busyText: string,
	...: any
): ()
	if isBusy then
		return
	end
	local rf = getRemoteFunction(remoteName)
	if rf == nil then
		setStatus("Layanan kebun belum tersedia.", "err")
		return
	end
	local args = table.pack(...)
	isBusy = true
	setStatus(busyText, "info")
	renderAll()

	task.spawn(function()
		local ok, res = RemoteInvokeHelper.invokeWithTimeout(
			rf,
			invokeTimeoutSec,
			table.unpack(args, 1, args.n)
		)
		isBusy = false

		if not ok or type(res) ~= "table" then
			setStatus("Koneksi kebun terputus. Coba lagi.", "err")
			renderAll()
			return
		end

		if res.ok == true then
			playSfx(successSfx)
			local msg = if type(res.message) == "string" and #res.message > 0
				then res.message
				else "Berhasil!"
			setStatus(msg, "ok")
			if type(res.state) == "table" then
				applyServerState(res.state :: Types.FarmState)
			else
				renderAll()
				refreshState()
			end
		else
			local errMsg = if type(res.message) == "string" and #res.message > 0
				then res.message
				else "Aksi kebun gagal. Coba lagi."
			setStatus(errMsg, "warn")
			if type(res.state) == "table" then
				applyServerState(res.state :: Types.FarmState)
			else
				renderAll()
			end
		end
	end)
end

local function handlePlotAction(idx: number): ()
	if isBusy then
		return
	end
	local widget = plotWidgets[idx]
	if widget == nil then
		return
	end
	if widget.phase == "empty" then
		playSfx("click")
		invokeFarmAction(
			"FarmPlant",
			"plant_seed",
			string.format("Menanam di petak %d...", idx),
			idx,
			selectedCropId
		)
	elseif widget.phase == "growing" then
		if widget.watered then
			setStatus(string.format("Petak %d sudah disiram.", idx), "info")
			return
		end
		playSfx("click")
		invokeFarmAction(
			"FarmWater",
			"water_splash",
			string.format("Menyiram petak %d...", idx),
			idx
		)
	elseif widget.phase == "ready" then
		playSfx("click")
		invokeFarmAction(
			"FarmHarvest",
			"harvest_pop",
			string.format("Memanen petak %d...", idx),
			idx
		)
	end
end

local function handleSellAll(): ()
	if isBusy then
		return
	end
	local totalItems = computeBagTotals(currentState)
	if totalItems <= 0 then
		setStatus("Tas hasil panen masih kosong.", "warn")
		return
	end
	invokeFarmAction(
		"FarmSell",
		"click",
		"Menjual semua hasil panen...",
		nil,
		nil
	)
end

local function buildCropStrip(parent: Instance): ()
	local section = Instance.new("Frame")
	section.Name = "CropSection"
	section.LayoutOrder = 2
	section.Size = UDim2.new(1, 0, 0, 82)
	section.BackgroundTransparency = 1
	section.Parent = parent

	local heading = CompetitionUIHelpers.createLabel(
		section,
		string.format("Pilih Benih (%d Tanaman)", #CROP_DEFS),
		12,
		Colors.SlateText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	heading.Size = UDim2.new(1, 0, 0, 18)

	local strip = Instance.new("ScrollingFrame")
	strip.Name = "CropStrip"
	strip.Position = UDim2.new(0, 0, 0, 22)
	strip.Size = UDim2.new(1, 0, 0, 60)
	strip.BackgroundTransparency = 1
	strip.BorderSizePixel = 0
	strip.ScrollingDirection = Enum.ScrollingDirection.X
	strip.AutomaticCanvasSize = Enum.AutomaticSize.X
	strip.CanvasSize = UDim2.fromOffset(0, 0)
	strip.ScrollBarThickness = 4
	strip.ScrollBarImageColor3 = FarmColors.HeaderA
	strip.Parent = section
	CompetitionUIHelpers.addPadding(strip, 2, 2, 6, 2)

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Horizontal
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 6)
	listLayout.Parent = strip

	table.clear(cropButtons)
	for i, def in ipairs(CROP_DEFS) do
		local btn = Instance.new("TextButton")
		btn.Name = "Crop_" .. def.id
		btn.LayoutOrder = i
		btn.Size = UDim2.new(0, 118, 0, 50)
		btn.BackgroundColor3 = FarmColors.CropUnselectedBg
		btn.BorderSizePixel = 0
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.Parent = strip
		CompetitionUIHelpers.addCorner(btn, 10)
		local stroke = CompetitionUIHelpers.addStroke(btn, Colors.CreamCardBorder, 1.2)
		CompetitionUIHelpers.addPadding(btn, 4, 6, 4, 6)

		local nameLbl = CompetitionUIHelpers.createLabel(
			btn,
			def.name,
			12,
			Colors.SlateText,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		nameLbl.Size = UDim2.new(1, 0, 0, 20)
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd

		local priceLbl = CompetitionUIHelpers.createLabel(
			btn,
			string.format("Beli %d | Jual %d", def.seedCost, def.sellValue),
			10,
			Colors.SlateMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Center
		)
		priceLbl.Position = UDim2.new(0, 0, 0, 21)
		priceLbl.Size = UDim2.new(1, 0, 0, 18)
		priceLbl.TextTruncate = Enum.TextTruncate.AtEnd

		cropButtons[def.id] = {
			btn = btn,
			stroke = stroke,
			nameLabel = nameLbl,
			priceLabel = priceLbl,
		}

		local cropId = def.id
		trackConn(btn.Activated:Connect(function()
			if selectedCropId == cropId then
				return
			end
			selectedCropId = cropId
			playSfx("click")
			renderAll()
		end))
	end
end

local function buildPlotGrid(parent: Instance): ()
	local section = Instance.new("Frame")
	section.Name = "PlotSection"
	section.LayoutOrder = 3
	section.Size = UDim2.new(1, 0, 0, 0)
	section.AutomaticSize = Enum.AutomaticSize.Y
	section.BackgroundTransparency = 1
	section.Parent = parent

	local heading = CompetitionUIHelpers.createLabel(
		section,
		string.format("Petak Kebun (%d Petak)", PLOT_COUNT),
		12,
		Colors.SlateText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	heading.Size = UDim2.new(1, 0, 0, 18)

	local grid = Instance.new("Frame")
	grid.Name = "PlotGrid"
	grid.Position = UDim2.new(0, 0, 0, 22)
	grid.Size = UDim2.new(1, 0, 0, 0)
	grid.AutomaticSize = Enum.AutomaticSize.Y
	grid.BackgroundTransparency = 1
	grid.Parent = section

	local gridLayout = Instance.new("UIGridLayout")
	gridLayout.CellSize = UDim2.new(0.5, -4, 0, 124)
	gridLayout.CellPadding = UDim2.new(0, 8, 0, 8)
	gridLayout.SortOrder = Enum.SortOrder.LayoutOrder
	gridLayout.Parent = grid

	table.clear(plotWidgets)
	for i = 1, PLOT_COUNT do
		local card = CompetitionUIHelpers.createCard(
			grid,
			string.format("PlotCard_%d", i),
			Colors.White,
			Colors.CreamCardBorder,
			12,
			1.2
		)
		card.LayoutOrder = i
		card.ClipsDescendants = true

		local soilAccent = Instance.new("Frame")
		soilAccent.Name = "SoilAccent"
		soilAccent.Size = UDim2.new(1, 0, 0, 5)
		soilAccent.BackgroundColor3 = FarmColors.SoilDry
		soilAccent.BorderSizePixel = 0
		soilAccent.Parent = card

		local inner = Instance.new("Frame")
		inner.Name = "Inner"
		inner.Position = UDim2.new(0, 0, 0, 5)
		inner.Size = UDim2.new(1, 0, 1, -5)
		inner.BackgroundTransparency = 1
		inner.Parent = card
		CompetitionUIHelpers.addPadding(inner, 6, 8, 8, 8)

		local titleLbl = CompetitionUIHelpers.createLabel(
			inner,
			string.format("Petak %d", i),
			13,
			Colors.SlateText,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		titleLbl.Size = UDim2.new(0.52, 0, 0, 20)

		local badgeLbl = CompetitionUIHelpers.createLabel(
			inner,
			"Kosong",
			10,
			Colors.SlateMuted,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Center
		)
		badgeLbl.AnchorPoint = Vector2.new(1, 0)
		badgeLbl.Position = UDim2.new(1, 0, 0, 0)
		badgeLbl.Size = UDim2.new(0.46, 0, 0, 20)
		badgeLbl.BackgroundTransparency = 0
		badgeLbl.BackgroundColor3 = FarmColors.EmptyTrack
		CompetitionUIHelpers.addCorner(badgeLbl, 6)

		local infoLbl = CompetitionUIHelpers.createLabel(
			inner,
			"Pilih benih & tanam",
			11,
			Colors.SlateMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Left
		)
		infoLbl.Position = UDim2.new(0, 0, 0, 24)
		infoLbl.Size = UDim2.new(1, 0, 0, 18)
		infoLbl.TextTruncate = Enum.TextTruncate.AtEnd

		local bar = CompetitionUIHelpers.createProgressBar(
			inner,
			"GrowBar",
			UDim2.new(1, 0, 0, 8),
			UDim2.new(0, 0, 0, 46),
			FarmColors.EmptyTrack,
			FarmColors.CropGrow,
			4,
			0
		)

		local actionBtn = CompetitionUIHelpers.createButton(inner, {
			name = "ActionButton",
			text = "Tanam",
			bgColor = FarmColors.HeaderB,
			textColor = Colors.White,
			textSize = 13,
			cornerRadius = 8,
			anchorPoint = Vector2.new(0, 1),
			position = UDim2.new(0, 0, 1, 0),
			size = UDim2.new(1, 0, 0, MIN_TOUCH_HEIGHT),
		})
		actionBtn.AutoButtonColor = false

		plotWidgets[i] = {
			card = card,
			soilAccent = soilAccent,
			badgeLabel = badgeLbl,
			infoLabel = infoLbl,
			bar = bar,
			actionBtn = actionBtn,
			phase = "empty",
			watered = false,
		}

		local plotIdx = i
		trackConn(actionBtn.Activated:Connect(function()
			handlePlotAction(plotIdx)
		end))
	end
end

local function buildBagSection(parent: Instance): ()
	local card = CompetitionUIHelpers.createCard(
		parent,
		"BagSection",
		FarmColors.BagBg,
		FarmColors.BagBorder,
		12,
		1.2
	)
	card.LayoutOrder = 4
	card.Size = UDim2.new(1, 0, 0, 0)
	card.AutomaticSize = Enum.AutomaticSize.Y
	CompetitionUIHelpers.addPadding(card, 8, 10, 10, 10)

	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = card

	local headerRow = Instance.new("Frame")
	headerRow.Name = "BagHeader"
	headerRow.LayoutOrder = 1
	headerRow.Size = UDim2.new(1, 0, 0, 20)
	headerRow.BackgroundTransparency = 1
	headerRow.Parent = card

	local bagTitle = CompetitionUIHelpers.createLabel(
		headerRow,
		"Tas Panen",
		13,
		FarmColors.HeaderA,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	bagTitle.Size = UDim2.new(0.45, 0, 1, 0)

	local countLbl = CompetitionUIHelpers.createLabel(
		headerRow,
		"0 item • 0 Koin",
		12,
		Colors.SlateText,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Right
	)
	countLbl.AnchorPoint = Vector2.new(1, 0)
	countLbl.Position = UDim2.fromScale(1, 0)
	countLbl.Size = UDim2.new(0.55, 0, 1, 0)
	bagCountLabel = countLbl

	local detailLbl = CompetitionUIHelpers.createLabel(
		card,
		"Belum ada hasil panen.",
		11,
		Colors.SlateMuted,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	detailLbl.LayoutOrder = 2
	detailLbl.Size = UDim2.new(1, 0, 0, 0)
	detailLbl.AutomaticSize = Enum.AutomaticSize.Y
	detailLbl.TextWrapped = true
	bagDetailLabel = detailLbl

	local totalLbl = CompetitionUIHelpers.createLabel(
		card,
		"Total panen: 0",
		11,
		FarmColors.HeaderB,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	totalLbl.LayoutOrder = 3
	totalLbl.Size = UDim2.new(1, 0, 0, 16)
	bagTotalHarvestLabel = totalLbl

	local sellBtn = CompetitionUIHelpers.createButton(card, {
		name = "SellAllButton",
		text = "Jual Semua",
		bgColor = FarmColors.MutedBtn,
		textColor = Colors.White,
		textSize = 14,
		cornerRadius = 8,
		layoutOrder = 4,
		size = UDim2.new(1, 0, 0, MIN_TOUCH_HEIGHT),
	})
	sellBtn.AutoButtonColor = false
	sellBtn.Active = false
	sellAllBtn = sellBtn

	trackConn(sellBtn.Activated:Connect(handleSellAll))
end

local function buildGui(): ()
	if screenGui ~= nil and screenGui.Parent ~= nil then
		return
	end
	local player = Players.LocalPlayer
	if player == nil then
		return
	end
	local playerGui = player:WaitForChild("PlayerGui")

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.DisplayOrder = DISPLAY_ORDER
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Enabled = false
	gui.Parent = playerGui

	local modalShell = CompetitionUIHelpers.createModalShell(gui, {
		title = "Kebun Sekolah",
		backdropName = "FarmBackdrop",
		cardName = "FarmCard",
		headerColor1 = FarmColors.HeaderA,
		headerColor2 = FarmColors.HeaderB,
		cardColor = Colors.CreamCard,
		borderColor = FarmColors.SoilDry,
		cardSize = UDim2.fromScale(0.94, 0.90),
		maxSize = Vector2.new(580, 620),
		minSize = Vector2.new(300, 300),
		closeText = "Tutup",
		bodyPadTop = 8,
		bodyPadRight = 10,
		bodyPadBottom = 8,
		bodyPadLeft = 10,
	})

	modalShell.header.Size = UDim2.new(1, 0, 0, HEADER_HEIGHT_PX)
	modalShell.body.Position = UDim2.new(0, 0, 0, HEADER_HEIGHT_PX)
	modalShell.body.Size = UDim2.new(1, 0, 1, -HEADER_HEIGHT_PX)
	modalShell.titleLabel.Size = UDim2.new(1, -104, 1, 0)
	modalShell.closeButton.Size = UDim2.new(0, 78, 0, MIN_TOUCH_HEIGHT)
	modalShell.closeButton.AutoButtonColor = false

	local scroller = Instance.new("ScrollingFrame")
	scroller.Name = "FarmBodyScroll"
	scroller.Size = UDim2.fromScale(1, 1)
	scroller.BackgroundTransparency = 1
	scroller.BorderSizePixel = 0
	scroller.AutomaticCanvasSize = Enum.AutomaticSize.Y
	scroller.CanvasSize = UDim2.fromOffset(0, 0)
	scroller.ScrollBarThickness = 5
	scroller.ScrollBarImageColor3 = FarmColors.HeaderA
	scroller.Parent = modalShell.body
	CompetitionUIHelpers.addPadding(scroller, 0, 4, 4, 0)

	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Padding = UDim.new(0, 8)
	bodyLayout.Parent = scroller

	local statusLbl = CompetitionUIHelpers.createLabel(
		scroller,
		"Pilih benih lalu kelola 6 petak kebun.",
		12,
		FarmColors.StatusInfoFg,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Center
	)
	statusLbl.Name = "StatusBanner"
	statusLbl.LayoutOrder = 1
	statusLbl.Size = UDim2.new(1, 0, 0, 28)
	statusLbl.BackgroundTransparency = 0
	statusLbl.BackgroundColor3 = FarmColors.StatusInfoBg
	statusLbl.TextTruncate = Enum.TextTruncate.AtEnd
	CompetitionUIHelpers.addCorner(statusLbl, 8)
	statusLabel = statusLbl

	buildCropStrip(scroller)
	buildPlotGrid(scroller)
	buildBagSection(scroller)

	trackConn(modalShell.closeButton.Activated:Connect(function()
		FarmUI.close()
	end))

	inputConn = UserInputService.InputBegan:Connect(
		function(input: InputObject, gameProcessed: boolean)
			if gameProcessed or not isOpenFlag then
				return
			end
			if input.KeyCode == Enum.KeyCode.Escape then
				FarmUI.close()
			end
		end
	)

	gui.Destroying:Connect(function()
		stopCountdownLoop()
		if inputConn ~= nil then
			inputConn:Disconnect()
			inputConn = nil
		end
		clearTrackedConns()
		table.clear(plotWidgets)
		table.clear(cropButtons)
		table.clear(plotDeadlines)
		table.clear(plotGrowTotals)
		statusLabel = nil
		bagCountLabel = nil
		bagDetailLabel = nil
		bagTotalHarvestLabel = nil
		sellAllBtn = nil
		screenGui = nil
		shell = nil
		isOpenFlag = false
	end)

	screenGui = gui
	shell = modalShell
	renderAll()
end

function FarmUI.init(remotes: any, opts: FarmUIOptions?): ()
	remotesRef = remotes
	if type(opts) == "table" then
		playSfxFn = opts.playSfx
		if type(opts.invokeTimeoutSec) == "number" and opts.invokeTimeoutSec > 0 then
			invokeTimeoutSec = opts.invokeTimeoutSec
		else
			invokeTimeoutSec = INVOKE_TIMEOUT_DEFAULT
		end
	else
		playSfxFn = nil
		invokeTimeoutSec = INVOKE_TIMEOUT_DEFAULT
	end
	initialized = true
	buildGui()
end

function FarmUI.open(): ()
	if not initialized then
		return
	end
	buildGui()
	local gui = screenGui
	local modalShell = shell
	if gui == nil or modalShell == nil then
		return
	end
	isOpenFlag = true
	gui.Enabled = true
	modalShell.backdrop.Visible = true
	playSfx("open")
	renderAll()
	refreshState()
end

function FarmUI.close(): ()
	if not isOpenFlag then
		return
	end
	isOpenFlag = false
	loadToken += 1
	stopCountdownLoop()
	if shell ~= nil then
		shell.backdrop.Visible = false
	end
	if screenGui ~= nil then
		screenGui.Enabled = false
	end
	playSfx("close")
end

function FarmUI.toggle(): ()
	if isOpenFlag then
		FarmUI.close()
	else
		FarmUI.open()
	end
end

function FarmUI.isOpen(): boolean
	return isOpenFlag
end

return FarmUI
