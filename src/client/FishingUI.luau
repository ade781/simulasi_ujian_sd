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

export type FishingUIOptions = {
	playSfx: ((key: string) -> ())?,
	invokeTimeoutSec: number?,
}

type CastPhase = "idle" | "waiting" | "bite"

local GUI_NAME = "FishingGui"
local DISPLAY_ORDER = 25
local HEADER_HEIGHT_PX = 54
local MIN_TOUCH_HEIGHT = 44
local ACTION_BUTTON_HEIGHT = 48
local INVOKE_TIMEOUT_DEFAULT = 8

local FISHING_CONFIG = Config.FISHING_CONFIG
local MAX_BAG_TOTAL = FISHING_CONFIG.maxBagTotal
local BITE_WINDOW_SEC = FISHING_CONFIG.biteWindowSec

local UIv5 = SchoolPalette.UIv5
local Colors = table.freeze({
	Backdrop = UIv5.PanelDark,
	Surface = UIv5.PanelSurface,
	WaterDeep = UIv5.WaterDeep,
	WaterFoam = UIv5.WaterFoam,
	TextPrimary = UIv5.TextPrimary,
	TextMuted = UIv5.TextMuted,
	Gold = UIv5.SecretGold,
	Green = UIv5.GotongGreen,
	Fire = UIv5.ComboFire,
	Danger = Color3.fromRGB(220, 38, 38),
	MutedBtn = Color3.fromRGB(71, 85, 105),
	RowBorder = Color3.fromRGB(51, 65, 85),
	CardBorder = Color3.fromRGB(56, 189, 248),
	White = Color3.fromRGB(255, 255, 255),
})

local RARITY_COLORS: { [string]: Color3 } = table.freeze({
	common = UIv5.RarityCommon,
	uncommon = UIv5.RarityUncommon,
	rare = UIv5.RarityRare,
	legendary = UIv5.RarityLegendary,
})

local RARITY_LABELS: { [string]: string } = table.freeze({
	common = "Umum",
	uncommon = "Tak Umum",
	rare = "Langka",
	legendary = "Legendaris",
})

local RARITY_ORDER: { [string]: number } = table.freeze({
	legendary = 4,
	rare = 3,
	uncommon = 2,
	common = 1,
})

local ROD_BY_TIER: { [number]: Types.FishingRodDef } = {}
for _, rod in ipairs(FISHING_CONFIG.rods) do
	ROD_BY_TIER[rod.tier] = rod
end

local SPECIES_BY_ID: { [string]: Types.FishingSpeciesDef } = {}
for _, sp in ipairs(FISHING_CONFIG.species) do
	SPECIES_BY_ID[sp.id] = sp
end

local FishingUI = {}

local initialized = false
local isOpenFlag = false
local isBusy = false
local loadToken = 0
local remotesRef: any = nil
local playSfxFn: ((key: string) -> ())? = nil
local invokeTimeoutSec = INVOKE_TIMEOUT_DEFAULT

local castPhase: CastPhase = "idle"
local clientBiteReadyAt = 0
local clientBiteExpiresAt = 0
local currentState: Types.FishingState? = nil

local screenGui: ScreenGui? = nil
local shell: CompetitionUIHelpers.ModalShell? = nil
local rodValueLabel: TextLabel? = nil
local caughtValueLabel: TextLabel? = nil
local bagSummaryLabel: TextLabel? = nil
local statusLabel: TextLabel? = nil
local bagScroll: ScrollingFrame? = nil
local castBtn: TextButton? = nil
local reelBtn: TextButton? = nil
local sellBtn: TextButton? = nil
local rodButtons: { [string]: TextButton } = {}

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
		statusLabel.TextColor3 = color or Colors.WaterFoam
	end
end

local function getRarityColor(rarity: string?): Color3
	if rarity ~= nil and RARITY_COLORS[rarity] ~= nil then
		return RARITY_COLORS[rarity]
	end
	return UIv5.RarityCommon
end

local function stopCountdownLoop(): ()
	if heartbeatConn ~= nil then
		heartbeatConn:Disconnect()
		heartbeatConn = nil
	end
end

local function isRodOwnedInState(rod: Types.FishingRodDef, state: Types.FishingState?): boolean
	if rod.coinPrice == 0 then
		return true
	end
	if state == nil then
		return false
	end
	if type(state.rodTier) == "number" and rod.tier <= state.rodTier then
		return true
	end
	if type(state.ownedRods) == "table" then
		for _, id in ipairs(state.ownedRods) do
			if id == rod.id then
				return true
			end
		end
	end
	return false
end

local function shortRodName(name: string): string
	return (string.gsub(name, "^Joran%s+", ""))
end

local function renderRodButtons(state: Types.FishingState?): ()
	local activeTier = if state ~= nil and type(state.rodTier) == "number" then state.rodTier else 1
	for _, rod in ipairs(FISHING_CONFIG.rods) do
		local btn = rodButtons[rod.id]
		if btn ~= nil then
			local owned = isRodOwnedInState(rod, state)
			local equipped = rod.tier == activeTier
			local label = shortRodName(rod.name)
			if equipped then
				btn.Text = string.format("%s\nDipakai", label)
				btn.BackgroundColor3 = Colors.WaterDeep
				btn.TextColor3 = Colors.White
			elseif owned then
				btn.Text = string.format("%s\nDimiliki", label)
				btn.BackgroundColor3 = Colors.Surface
				btn.TextColor3 = Colors.WaterFoam
			else
				btn.Text = string.format("%s\n%d Koin", label, rod.coinPrice)
				btn.BackgroundColor3 = if isBusy then Colors.MutedBtn else Colors.Gold
				btn.TextColor3 = if isBusy then Colors.TextPrimary else Colors.Backdrop
			end
			btn.Active = (not isBusy) and (not owned)
		end
	end
end

local function syncActionButtons(): ()
	if castBtn ~= nil then
		local canCast = (not isBusy) and castPhase == "idle"
		castBtn.BackgroundColor3 = if canCast then Colors.WaterDeep else Colors.MutedBtn
		castBtn.Text = if castPhase == "waiting" then "Menunggu..." else "Lempar Kail"
	end

	if reelBtn ~= nil then
		if castPhase == "bite" then
			reelBtn.BackgroundColor3 = Colors.Gold
			reelBtn.TextColor3 = Colors.Backdrop
		elseif castPhase == "waiting" then
			reelBtn.BackgroundColor3 = Colors.MutedBtn
			reelBtn.TextColor3 = Colors.TextPrimary
		else
			reelBtn.BackgroundColor3 = Colors.Surface
			reelBtn.TextColor3 = Colors.TextMuted
			reelBtn.Text = "Tarik!"
		end
	end

	if sellBtn ~= nil then
		sellBtn.BackgroundColor3 = if isBusy then Colors.MutedBtn else Colors.Green
	end

	renderRodButtons(currentState)
end

local function startCountdownLoop(): ()
	if heartbeatConn ~= nil then
		return
	end
	heartbeatConn = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		if castPhase == "waiting" then
			local rem = clientBiteReadyAt - now
			if rem > 0 then
				setStatus(string.format("Kail di air... tunggu %.1fd", rem), Colors.WaterFoam)
				if reelBtn ~= nil then
					reelBtn.Text = string.format("Tunggu (%.1fd)", rem)
				end
			else
				castPhase = "bite"
				playSfx("fish_bite")
				syncActionButtons()
				setStatus("Ikan menggigit! Tekan Tarik! sekarang!", Colors.Gold)
			end
		elseif castPhase == "bite" then
			local winRem = clientBiteExpiresAt - now
			if winRem <= 0 then
				castPhase = "idle"
				stopCountdownLoop()
				syncActionButtons()
				setStatus("Ikan lepas! Lempar kail lagi.", Colors.Fire)
			else
				local pulse = 0.5 + 0.5 * math.sin(now * 14)
				if reelBtn ~= nil then
					reelBtn.BackgroundColor3 = Colors.Gold:Lerp(Colors.Fire, pulse * 0.5)
					reelBtn.Text = string.format("Tarik! (%.1fd)", winRem)
				end
			end
		else
			stopCountdownLoop()
			syncActionButtons()
		end
	end)
end

local function renderFishBag(state: Types.FishingState?): ()
	local scroll = bagScroll
	if scroll == nil then
		return
	end
	CompetitionUIHelpers.clearGuiChildren(scroll)

	local entries: { { def: Types.FishingSpeciesDef, qty: number } } = {}
	local totalQty = 0
	if state ~= nil and type(state.fishBag) == "table" then
		for speciesId, rawQty in pairs(state.fishBag) do
			if type(rawQty) == "number" and rawQty > 0 then
				local def = SPECIES_BY_ID[speciesId]
				if def ~= nil then
					local qty = math.floor(rawQty)
					if qty > 0 then
						totalQty += qty
						table.insert(entries, { def = def, qty = qty })
					end
				end
			end
		end
	end

	table.sort(entries, function(a, b)
		local ra = RARITY_ORDER[a.def.rarity] or 0
		local rb = RARITY_ORDER[b.def.rarity] or 0
		if ra ~= rb then
			return ra > rb
		end
		return a.def.coinValue > b.def.coinValue
	end)

	if bagSummaryLabel ~= nil then
		bagSummaryLabel.Text = string.format("Tas Ikan (%d/%d)", totalQty, MAX_BAG_TOTAL)
	end

	if #entries == 0 then
		local emptyLbl = CompetitionUIHelpers.createLabel(
			scroll,
			"Tas masih kosong. Lempar kail untuk memancing!",
			13,
			Colors.TextMuted,
			Enum.Font.GothamMedium,
			Enum.TextXAlignment.Center
		)
		emptyLbl.Name = "EmptyBagLabel"
		emptyLbl.Size = UDim2.new(1, 0, 0, 56)
		emptyLbl.TextWrapped = true
		scroll.CanvasSize = UDim2.fromOffset(0, 60)
		return
	end

	for idx, entry in ipairs(entries) do
		local def = entry.def
		local rarityColor = getRarityColor(def.rarity)
		local row = CompetitionUIHelpers.createCard(
			scroll,
			"FishRow_" .. def.id,
			Colors.Backdrop,
			Colors.RowBorder,
			8,
			1
		)
		row.Size = UDim2.new(1, -4, 0, 46)
		row.LayoutOrder = idx

		local stripe = Instance.new("Frame")
		stripe.Name = "RarityStripe"
		stripe.Size = UDim2.new(0, 5, 1, -10)
		stripe.Position = UDim2.fromOffset(6, 5)
		stripe.BackgroundColor3 = rarityColor
		stripe.BorderSizePixel = 0
		stripe.Parent = row
		CompetitionUIHelpers.addCorner(stripe, 3)

		local nameLbl = CompetitionUIHelpers.createLabel(
			row,
			string.format("%s  x%d", def.name, entry.qty),
			14,
			Colors.TextPrimary,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		nameLbl.Position = UDim2.fromOffset(18, 4)
		nameLbl.Size = UDim2.new(0.62, -18, 0, 20)
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd

		local rarityText = RARITY_LABELS[def.rarity] or def.rarity
		local subLbl = CompetitionUIHelpers.createLabel(
			row,
			rarityText,
			11,
			rarityColor,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Left
		)
		subLbl.Position = UDim2.fromOffset(18, 24)
		subLbl.Size = UDim2.new(0.62, -18, 0, 18)

		local valueLbl = CompetitionUIHelpers.createLabel(
			row,
			string.format("%d Koin", def.coinValue * entry.qty),
			13,
			Colors.Gold,
			Enum.Font.GothamBold,
			Enum.TextXAlignment.Right
		)
		valueLbl.AnchorPoint = Vector2.new(1, 0.5)
		valueLbl.Position = UDim2.new(1, -10, 0.5, 0)
		valueLbl.Size = UDim2.new(0.36, -6, 0, 24)
	end

	local totalHeight = #entries * 52
	scroll.CanvasSize = UDim2.fromOffset(0, totalHeight)
end

local function renderState(state: Types.FishingState?): ()
	currentState = state
	local tier = if state ~= nil and type(state.rodTier) == "number" then state.rodTier else 1
	local rodDef = ROD_BY_TIER[tier]
	local rodName = if rodDef ~= nil then rodDef.name else "Joran Bambu"

	if rodValueLabel ~= nil then
		rodValueLabel.Text = string.format("T%d · %s", tier, rodName)
	end
	if caughtValueLabel ~= nil then
		local caught = if state ~= nil and type(state.totalCaught) == "number"
			then state.totalCaught
			else 0
		caughtValueLabel.Text = tostring(caught)
	end

	renderFishBag(state)
	syncActionButtons()
end

local function refreshState(): ()
	if remotesRef == nil or remotesRef.FishingGetState == nil then
		return
	end
	loadToken += 1
	local myToken = loadToken

	task.spawn(function()
		local ok, result = RemoteInvokeHelper.invokeWithTimeout(
			remotesRef.FishingGetState,
			invokeTimeoutSec
		)
		if myToken ~= loadToken then
			return
		end
		if ok and type(result) == "table" then
			renderState(result :: Types.FishingState)
		end
	end)
end

local function handleCast(): ()
	playSfx("click")
	if isBusy then
		return
	end
	if castPhase ~= "idle" then
		setStatus("Kail masih terlempar di air!", Colors.WaterFoam)
		return
	end
	if remotesRef == nil or remotesRef.FishingCast == nil then
		setStatus("Layanan memancing belum siap.", Colors.Fire)
		return
	end

	isBusy = true
	syncActionButtons()
	setStatus("Melempar kail...", Colors.WaterFoam)

	local ok, result = RemoteInvokeHelper.invokeWithTimeout(
		remotesRef.FishingCast,
		invokeTimeoutSec
	)
	isBusy = false

	if ok and type(result) == "table" and result.ok == true then
		local rawWait = result.biteWaitSec
		local waitSec = if type(rawWait) == "number" and rawWait > 0 and rawWait == rawWait
			then rawWait
			else 3.0
		-- Track countdown strictly with client os.clock() + server-returned wait duration.
		clientBiteReadyAt = os.clock() + waitSec
		clientBiteExpiresAt = clientBiteReadyAt + BITE_WINDOW_SEC
		castPhase = "waiting"
		syncActionButtons()
		startCountdownLoop()
		setStatus(string.format("Kail di air... tunggu %.1fd", waitSec), Colors.WaterFoam)
	else
		local msg = if ok and type(result) == "table" and type(result.message) == "string"
			then result.message
			elseif not ok and result == "timeout" then "Koneksi lambat, coba lempar lagi."
			else "Gagal melempar kail."
		setStatus(msg, Colors.Fire)
		syncActionButtons()
	end
end

local function handleReel(): ()
	playSfx("click")
	if isBusy then
		return
	end
	if castPhase == "idle" then
		setStatus("Lempar kail dulu sebelum menarik!", Colors.TextMuted)
		return
	end
	if remotesRef == nil or remotesRef.FishingReel == nil then
		setStatus("Layanan memancing belum siap.", Colors.Fire)
		return
	end

	isBusy = true
	stopCountdownLoop()
	castPhase = "idle"
	syncActionButtons()
	setStatus("Menarik kail...", Colors.WaterFoam)

	local ok, result = RemoteInvokeHelper.invokeWithTimeout(
		remotesRef.FishingReel,
		invokeTimeoutSec
	)
	isBusy = false

	if ok and type(result) == "table" and result.ok == true then
		playSfx("fish_catch")
		local rarityColor = getRarityColor(result.rarity)
		local name = if type(result.speciesName) == "string" then result.speciesName else "Ikan"
		local xp = if type(result.xpAdded) == "number" then result.xpAdded else 0
		local extra = if result.badgeAwarded == true
			then " [Lencana Baru!]"
			elseif result.isNewBest == true then " [Rekor!]"
			else ""
		setStatus(string.format("Dapat %s! (+%d XP)%s", name, xp, extra), rarityColor)
		refreshState()
	else
		local msg = if ok and type(result) == "table" and type(result.message) == "string"
			then result.message
			elseif not ok and result == "timeout" then "Koneksi lambat, coba lempar ulang."
			else "Ikan lepas dari kail."
		setStatus(msg, Colors.Fire)
		syncActionButtons()
	end
end

local function handleBuyRod(rod: Types.FishingRodDef): ()
	playSfx("click")
	if isBusy then
		return
	end
	if isRodOwnedInState(rod, currentState) then
		setStatus(string.format("%s sudah kamu miliki.", rod.name), Colors.WaterFoam)
		return
	end
	if remotesRef == nil or remotesRef.FishingBuyRod == nil then
		setStatus("Toko joran belum siap.", Colors.Fire)
		return
	end

	isBusy = true
	syncActionButtons()
	setStatus(string.format("Membeli %s...", rod.name), Colors.WaterFoam)

	local ok, result = RemoteInvokeHelper.invokeWithTimeout(
		remotesRef.FishingBuyRod,
		invokeTimeoutSec,
		rod.id
	)
	isBusy = false

	if ok and type(result) == "table" and result.ok == true then
		playSfx("fish_catch")
		local msg = if type(result.message) == "string"
			then result.message
			else string.format("Berhasil membeli %s!", rod.name)
		setStatus(msg, Colors.Gold)
		if currentState ~= nil then
			if type(result.rodTier) == "number" then
				currentState.rodTier = result.rodTier
			end
			if type(result.ownedRods) == "table" then
				currentState.ownedRods = result.ownedRods
			end
			renderState(currentState)
		end
		refreshState()
	else
		local msg = if ok and type(result) == "table" and type(result.message) == "string"
			then result.message
			elseif not ok and result == "timeout" then "Koneksi lambat, coba beli lagi."
			else string.format("Gagal membeli %s.", rod.name)
		setStatus(msg, Colors.Fire)
		syncActionButtons()
	end
end

local function handleSellAll(): ()
	playSfx("click")
	if isBusy then
		return
	end
	if remotesRef == nil or remotesRef.FishingSellAll == nil then
		setStatus("Layanan jual ikan belum siap.", Colors.Fire)
		return
	end

	isBusy = true
	syncActionButtons()
	setStatus("Menjual semua ikan...", Colors.WaterFoam)

	local ok, result = RemoteInvokeHelper.invokeWithTimeout(
		remotesRef.FishingSellAll,
		invokeTimeoutSec
	)
	isBusy = false

	if ok and type(result) == "table" and result.ok == true then
		local msg = if type(result.message) == "string"
			then result.message
			else "Semua ikan terjual!"
		setStatus(msg, Colors.Gold)
		refreshState()
	else
		local msg = if ok and type(result) == "table" and type(result.message) == "string"
			then result.message
			elseif not ok and result == "timeout" then "Koneksi lambat, coba jual lagi."
			else "Gagal menjual ikan."
		setStatus(msg, Colors.Fire)
		syncActionButtons()
	end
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
		title = "Nana Pancing",
		backdropName = "FishingBackdrop",
		cardName = "FishingCard",
		headerColor1 = Colors.WaterDeep,
		headerColor2 = Colors.Backdrop,
		cardColor = Colors.Backdrop,
		borderColor = Colors.CardBorder,
		cardSize = UDim2.fromScale(0.92, 0.84),
		maxSize = Vector2.new(480, 560),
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
	modalShell.closeButton.TextColor3 = Colors.WaterDeep
	trackConn(modalShell.closeButton.Activated:Connect(function()
		FishingUI.close()
	end))

	local body = modalShell.body
	local statsRow = Instance.new("Frame")
	statsRow.Name = "StatsRow"
	statsRow.Size = UDim2.new(1, 0, 0, 58)
	statsRow.BackgroundTransparency = 1
	statsRow.Parent = body

	local rodCard = CompetitionUIHelpers.createCard(
		statsRow,
		"RodCard",
		Colors.Surface,
		Colors.RowBorder,
		10,
		1
	)
	rodCard.Size = UDim2.new(0.6, -4, 1, 0)

	local rodTitle = CompetitionUIHelpers.createLabel(
		rodCard,
		"Joran Aktif",
		11,
		Colors.TextMuted,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Left
	)
	rodTitle.Position = UDim2.fromOffset(10, 6)
	rodTitle.Size = UDim2.new(1, -20, 0, 16)

	local newRodVal = CompetitionUIHelpers.createLabel(
		rodCard,
		"T1 · Joran Bambu",
		14,
		Colors.WaterFoam,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	newRodVal.Position = UDim2.fromOffset(10, 24)
	newRodVal.Size = UDim2.new(1, -20, 0, 26)
	newRodVal.TextTruncate = Enum.TextTruncate.AtEnd
	rodValueLabel = newRodVal

	local caughtCard = CompetitionUIHelpers.createCard(
		statsRow,
		"CaughtCard",
		Colors.Surface,
		Colors.RowBorder,
		10,
		1
	)
	caughtCard.AnchorPoint = Vector2.new(1, 0)
	caughtCard.Position = UDim2.fromScale(1, 0)
	caughtCard.Size = UDim2.new(0.4, -4, 1, 0)

	local caughtTitle = CompetitionUIHelpers.createLabel(
		caughtCard,
		"Total Tangkapan",
		11,
		Colors.TextMuted,
		Enum.Font.GothamMedium,
		Enum.TextXAlignment.Center
	)
	caughtTitle.Position = UDim2.fromOffset(6, 6)
	caughtTitle.Size = UDim2.new(1, -12, 0, 16)

	local newCaughtVal = CompetitionUIHelpers.createLabel(
		caughtCard,
		"0",
		18,
		Colors.Gold,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	newCaughtVal.Position = UDim2.fromOffset(6, 22)
	newCaughtVal.Size = UDim2.new(1, -12, 0, 30)
	caughtValueLabel = newCaughtVal

	local statusCard = CompetitionUIHelpers.createCard(
		body,
		"StatusCard",
		Colors.Surface,
		Colors.CardBorder,
		10,
		1
	)
	statusCard.Position = UDim2.fromOffset(0, 66)
	statusCard.Size = UDim2.new(1, 0, 0, 44)

	local newStatusLbl = CompetitionUIHelpers.createLabel(
		statusCard,
		"Siap memancing! Tekan Lempar Kail.",
		13,
		Colors.WaterFoam,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Center
	)
	newStatusLbl.Position = UDim2.fromOffset(10, 2)
	newStatusLbl.Size = UDim2.new(1, -20, 1, -4)
	newStatusLbl.TextWrapped = true
	statusLabel = newStatusLbl

	local rodShopLabel = CompetitionUIHelpers.createLabel(
		body,
		"Upgrade Joran (Koin)",
		12,
		Colors.TextPrimary,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	rodShopLabel.Name = "RodShopLabel"
	rodShopLabel.Position = UDim2.fromOffset(2, 114)
	rodShopLabel.Size = UDim2.new(1, -4, 0, 16)

	local rodRow = Instance.new("Frame")
	rodRow.Name = "RodUpgradeRow"
	rodRow.Position = UDim2.fromOffset(0, 132)
	rodRow.Size = UDim2.new(1, 0, 0, MIN_TOUCH_HEIGHT)
	rodRow.BackgroundTransparency = 1
	rodRow.Parent = body

	local rodLayout = Instance.new("UIListLayout")
	rodLayout.FillDirection = Enum.FillDirection.Horizontal
	rodLayout.HorizontalFlex = Enum.UIFlexAlignment.Fill
	rodLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rodLayout.Padding = UDim.new(0, 6)
	rodLayout.Parent = rodRow

	table.clear(rodButtons)
	for idx, rod in ipairs(FISHING_CONFIG.rods) do
		local rodBtn = CompetitionUIHelpers.createButton(rodRow, {
			name = "RodBtn_" .. rod.id,
			text = shortRodName(rod.name),
			bgColor = Colors.Surface,
			textColor = Colors.TextPrimary,
			textSize = 11,
			size = UDim2.new(0.32, 0, 1, 0),
			layoutOrder = idx,
			cornerRadius = 8,
			strokeColor = Colors.RowBorder,
			strokeThickness = 1,
		})
		rodBtn.AutoButtonColor = false
		rodBtn.TextWrapped = true
		trackConn(rodBtn.Activated:Connect(function()
			handleBuyRod(rod)
		end))
		rodButtons[rod.id] = rodBtn
	end

	local newBagSummaryLbl = CompetitionUIHelpers.createLabel(
		body,
		string.format("Tas Ikan (0/%d)", MAX_BAG_TOTAL),
		13,
		Colors.TextPrimary,
		Enum.Font.GothamBold,
		Enum.TextXAlignment.Left
	)
	newBagSummaryLbl.Position = UDim2.fromOffset(2, 182)
	newBagSummaryLbl.Size = UDim2.new(1, -4, 0, 20)
	bagSummaryLabel = newBagSummaryLbl

	local bagCard = CompetitionUIHelpers.createCard(
		body,
		"BagCard",
		Colors.Surface,
		Colors.RowBorder,
		10,
		1
	)
	bagCard.Position = UDim2.fromOffset(0, 204)
	bagCard.Size = UDim2.new(1, 0, 1, -314)

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "BagScroll"
	scroll.Position = UDim2.fromOffset(8, 8)
	scroll.Size = UDim2.new(1, -16, 1, -16)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 5
	scroll.ScrollBarImageColor3 = Colors.CardBorder
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.Parent = bagCard

	local listLayout = Instance.new("UIListLayout")
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Padding = UDim.new(0, 6)
	listLayout.Parent = scroll
	bagScroll = scroll

	local actionRow = Instance.new("Frame")
	actionRow.Name = "ActionRow"
	actionRow.AnchorPoint = Vector2.new(0, 1)
	actionRow.Position = UDim2.new(0, 0, 1, -56)
	actionRow.Size = UDim2.new(1, 0, 0, ACTION_BUTTON_HEIGHT)
	actionRow.BackgroundTransparency = 1
	actionRow.Parent = body

	local newCastBtn = CompetitionUIHelpers.createButton(actionRow, {
		name = "CastButton",
		text = "Lempar Kail",
		bgColor = Colors.WaterDeep,
		textColor = Colors.White,
		textSize = 14,
		size = UDim2.new(0.5, -4, 0, ACTION_BUTTON_HEIGHT),
		cornerRadius = 10,
		strokeColor = Colors.CardBorder,
		strokeThickness = 1,
	})
	newCastBtn.AutoButtonColor = false
	trackConn(newCastBtn.Activated:Connect(handleCast))
	castBtn = newCastBtn

	local newReelBtn = CompetitionUIHelpers.createButton(actionRow, {
		name = "ReelButton",
		text = "Tarik!",
		bgColor = Colors.Surface,
		textColor = Colors.TextMuted,
		textSize = 14,
		anchorPoint = Vector2.new(1, 0),
		position = UDim2.fromScale(1, 0),
		size = UDim2.new(0.5, -4, 0, ACTION_BUTTON_HEIGHT),
		cornerRadius = 10,
		strokeColor = Colors.Gold,
		strokeThickness = 1.2,
	})
	newReelBtn.AutoButtonColor = false
	trackConn(newReelBtn.Activated:Connect(handleReel))
	reelBtn = newReelBtn

	local newSellBtn = CompetitionUIHelpers.createButton(body, {
		name = "SellAllButton",
		text = "Jual Semua",
		bgColor = Colors.Green,
		textColor = Colors.White,
		textSize = 14,
		anchorPoint = Vector2.new(0, 1),
		position = UDim2.fromScale(0, 1),
		size = UDim2.new(1, 0, 0, ACTION_BUTTON_HEIGHT),
		cornerRadius = 10,
	})
	newSellBtn.AutoButtonColor = false
	trackConn(newSellBtn.Activated:Connect(handleSellAll))
	sellBtn = newSellBtn

	gui.Destroying:Connect(function()
		stopCountdownLoop()
		if inputConn ~= nil then
			inputConn:Disconnect()
			inputConn = nil
		end
		clearTrackedConns()
		table.clear(rodButtons)
		screenGui = nil
		shell = nil
		rodValueLabel = nil
		caughtValueLabel = nil
		bagSummaryLabel = nil
		statusLabel = nil
		bagScroll = nil
		castBtn = nil
		reelBtn = nil
		sellBtn = nil
		isOpenFlag = false
	end)

	screenGui = gui
	shell = modalShell
	renderState(currentState)
end

function FishingUI.isOpen(): boolean
	return isOpenFlag
end

function FishingUI.open(): ()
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

	local now = os.clock()
	if castPhase ~= "idle" then
		if now > clientBiteExpiresAt then
			castPhase = "idle"
			stopCountdownLoop()
			setStatus("Ikan lepas! Lempar kail lagi.", Colors.Fire)
		else
			if now >= clientBiteReadyAt then
				castPhase = "bite"
			end
			startCountdownLoop()
		end
	end

	syncActionButtons()
	refreshState()
end

function FishingUI.close(): ()
	if not isOpenFlag then
		return
	end
	isOpenFlag = false
	stopCountdownLoop()
	if shell ~= nil then
		shell.backdrop.Visible = false
	end
	playSfx("close")
end

function FishingUI.toggle(): ()
	if isOpenFlag then
		FishingUI.close()
	else
		FishingUI.open()
	end
end

function FishingUI.init(remotes: any, opts: FishingUIOptions?): ()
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
			FishingUI.close()
		end
	end)

	initialized = true
	buildGui()
end

return FishingUI
