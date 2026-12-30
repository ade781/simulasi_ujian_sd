--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local SchoolPalette = require(Shared:WaitForChild("SchoolPalette"))
local Types = require(Shared:WaitForChild("Types"))
local RemoteInvokeHelper = require(script.Parent:WaitForChild("RemoteInvokeHelper"))

type LockerTab = "loker" | "kosmetik" | "preset"

local GUI_NAME = "LockerGui"
local DEFAULT_THEME_ID = "theme_cimpon_klasik"
local DEFAULT_UNIFORM_ID = "merah_putih"
local MAX_PRESETS = 4
local MAX_PRESET_NAME_LEN = 24
local MAX_DECOR_VALUE_LEN = 32
local BUTTON_MIN_HEIGHT = 44

local v4Raw: any = (SchoolPalette :: any).UIv4
local v4: { [string]: Color3 } = if type(v4Raw) == "table" then v4Raw else {}

local Colors = {
	Primary = v4.PrimaryIndigo or Color3.fromRGB(67, 56, 202),
	PrimaryDark = v4.PrimaryIndigoDark or Color3.fromRGB(49, 46, 129),
	Teal = v4.PrimaryTeal or Color3.fromRGB(13, 148, 136),
	TealLight = v4.PrimaryTealLight or Color3.fromRGB(45, 212, 191),
	Gold = v4.GoldTrophy or Color3.fromRGB(234, 179, 8),
	GoldLight = v4.GoldTrophyLight or Color3.fromRGB(253, 224, 71),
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

local CATEGORY_LABELS: { [string]: string } = {
	bag = "Tas",
	shoes = "Sepatu",
	hat = "Topi",
	theme = "Tema",
	trail = "Jejak",
}

local DECOR_SLOTS: { { key: string, label: string, presets: { string } } } = {
	{
		key = "stiker",
		label = "Stiker Loker",
		presets = { "", "Bintang", "Juara Kelas", "Cimpon Hebat", "Semangat!" },
	},
	{
		key = "poster",
		label = "Poster Mini",
		presets = { "", "Peta DIY", "Pancasila", "Jadwal Belajar", "Sains Seru" },
	},
	{
		key = "tanaman",
		label = "Tanaman Hias",
		presets = { "", "Kaktus Mini", "Lidah Mertua", "Melati Kecil", "Sirih Gading" },
	},
}

local uniformLabelById: { [string]: string } = {}
for _, u in ipairs(Config.UNIFORMS) do
	uniformLabelById[u.id] = u.label
end

local cosmeticById: { [string]: Config.CosmeticItemDef } = {}
local themeItems: { Config.CosmeticItemDef } = {}
for _, item in ipairs(Config.COSMETIC_CATALOG) do
	cosmeticById[item.id] = item
	if item.category == "theme" then
		table.insert(themeItems, item)
	end
end

local LockerUI = {}

local initialized = false
local isOpen = false
local isBusy = false
local activeTab: LockerTab = "loker"
local remotesRef: any = nil
local showToggleButton = false
local loadToken = 0

local lockerState: Types.LockerConfig = {
	slotIndex = 0,
	ownerUserId = nil,
	ownerName = "-",
	theme = DEFAULT_THEME_ID,
	decor = {},
	trophyIds = {},
	equippedUniform = DEFAULT_UNIFORM_ID,
	equippedCosmetics = {},
}

local profileV2: Types.ProfileV2? = nil
local coins: number? = nil
local stars: number? = nil

local draftThemeId = DEFAULT_THEME_ID
local draftDecor: { [string]: string } = {}
local draftPresetName = ""

local gui: ScreenGui? = nil
local backdrop: TextButton? = nil
local statusBanner: TextLabel? = nil
local contentScroll: ScrollingFrame? = nil
local tabButtons: { [LockerTab]: TextButton } = {}
local coinsChip: TextLabel? = nil
local starsChip: TextLabel? = nil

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

local function trimString(value: string): string
	return (string.gsub(value, "^%s*(.-)%s*$", "%1"))
end

local function rgbToColor3(rgb: Config.RgbColor): Color3
	return Color3.fromRGB(rgb.r, rgb.g, rgb.b)
end

local function isItemFree(item: Config.CosmeticItemDef): boolean
	return item.coinPrice == 0 and item.starPrice == 0
end

local function isCosmeticOwned(item: Config.CosmeticItemDef): boolean
	if isItemFree(item) then
		return true
	end
	local prof = profileV2
	if prof ~= nil and type(prof.ownedCosmetics) == "table" then
		return prof.ownedCosmetics[item.id] == true
	end
	return false
end

local function getEquippedCosmetics(): { [string]: string }
	local out: { [string]: string } = {}
	if type(lockerState.equippedCosmetics) == "table" then
		for k, v in pairs(lockerState.equippedCosmetics) do
			if type(k) == "string" and type(v) == "string" then
				out[k] = v
			end
		end
	end
	local prof = profileV2
	if prof ~= nil and type(prof.equippedCosmetics) == "table" then
		for k, v in pairs(prof.equippedCosmetics) do
			if type(k) == "string" and type(v) == "string" then
				out[k] = v
			end
		end
	end
	return out
end

local function isCosmeticEquipped(item: Config.CosmeticItemDef): boolean
	local equipped = getEquippedCosmetics()
	return equipped[item.category] == item.id
end

local function getUniformLabel(uniformId: string): string
	return uniformLabelById[uniformId] or uniformId
end

local function getCosmeticLabel(cosmeticId: string): string
	local item = cosmeticById[cosmeticId]
	return if item ~= nil then item.label else cosmeticId
end

local function countMapEntries(map: { [string]: any }): number
	local n = 0
	for _ in pairs(map) do
		n += 1
	end
	return n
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

local function updateBalanceChips(): ()
	if coinsChip then
		coinsChip.Visible = coins ~= nil
		if coins ~= nil then
			coinsChip.Text = string.format("Koin: %d", coins)
		end
	end
	if starsChip then
		starsChip.Visible = stars ~= nil
		if stars ~= nil then
			starsChip.Text = string.format("Bintang: %d", stars)
		end
	end
end

local function updateTabStyles(): ()
	for tabId, btn in pairs(tabButtons) do
		local active = tabId == activeTab
		btn.BackgroundColor3 = if active then Colors.Primary else Colors.SurfaceSoft
		btn.TextColor3 = if active then Colors.White else Colors.Text
	end
end

local function applyLockerSnapshot(raw: any, resetDraft: boolean): boolean
	if type(raw) ~= "table" then
		return false
	end
	local decorCopy: { [string]: string } = {}
	if type(raw.decor) == "table" then
		for k, v in pairs(raw.decor) do
			if type(k) == "string" and type(v) == "string" then
				decorCopy[k] = v
			end
		end
	end
	local trophies: { string } = {}
	if type(raw.trophyIds) == "table" then
		for _, t in ipairs(raw.trophyIds) do
			if type(t) == "string" then
				table.insert(trophies, t)
			end
		end
	end
	local equippedCopy: { [string]: string } = {}
	if type(raw.equippedCosmetics) == "table" then
		for k, v in pairs(raw.equippedCosmetics) do
			if type(k) == "string" and type(v) == "string" then
				equippedCopy[k] = v
			end
		end
	end

	lockerState = {
		slotIndex = if type(raw.slotIndex) == "number" then math.floor(raw.slotIndex) else 0,
		ownerUserId = if type(raw.ownerUserId) == "number" then raw.ownerUserId else nil,
		ownerName = if type(raw.ownerName) == "string" and raw.ownerName ~= ""
			then raw.ownerName
			else "-",
		theme = if type(raw.theme) == "string" and raw.theme ~= ""
			then raw.theme
			else DEFAULT_THEME_ID,
		decor = decorCopy,
		trophyIds = trophies,
		equippedUniform = if type(raw.equippedUniform) == "string" and raw.equippedUniform ~= ""
			then raw.equippedUniform
			else DEFAULT_UNIFORM_ID,
		equippedCosmetics = equippedCopy,
	}

	if resetDraft then
		draftThemeId = lockerState.theme
		draftDecor = table.clone(decorCopy)
	end
	return true
end

local function applyEconomySnapshot(raw: any): ()
	if type(raw) ~= "table" then
		return
	end
	if type(raw.coins) == "number" then
		coins = math.max(0, math.floor(raw.coins))
	end
	if type(raw.disciplineStars) == "number" then
		stars = math.max(0, math.floor(raw.disciplineStars))
	end
	updateBalanceChips()
end

local renderActiveTab: () -> ()

local function fetchAllState(resetDraft: boolean): ()
	if remotesRef == nil then
		return
	end
	loadToken += 1
	local myToken = loadToken

	local lockerOk, lockerRes = false, nil
	if remotesRef.GetLockerState ~= nil then
		lockerOk, lockerRes = RemoteInvokeHelper.invokeWithTimeout(
			remotesRef.GetLockerState,
			10
		)
	end

	local profOk, profRes = false, nil
	if remotesRef.GetProfileV2 ~= nil then
		profOk, profRes = RemoteInvokeHelper.invokeWithTimeout(
			remotesRef.GetProfileV2,
			10
		)
	end

	local ecoOk, ecoRes = false, nil
	if remotesRef.GetEconomyProfile ~= nil then
		ecoOk, ecoRes = RemoteInvokeHelper.invokeWithTimeout(
			remotesRef.GetEconomyProfile,
			10
		)
	end

	if myToken ~= loadToken then
		return
	end

	if profOk and type(profRes) == "table" then
		profileV2 = profRes :: Types.ProfileV2
	end
	if lockerOk then
		applyLockerSnapshot(lockerRes, resetDraft)
	end
	if ecoOk then
		applyEconomySnapshot(ecoRes)
	end

	if isOpen then
		renderActiveTab()
	end
end

local function makeCard(parent: Instance, name: string, layoutOrder: number): Frame
	local card = Instance.new("Frame")
	card.Name = name
	card.LayoutOrder = layoutOrder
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

local function handleSaveLocker(): ()
	if isBusy then
		return
	end
	if remotesRef == nil or remotesRef.SaveLockerConfig == nil then
		setStatus("Layanan loker belum tersedia.", "err")
		return
	end

	local payloadDecor: { [string]: string } = {}
	for key, val in pairs(draftDecor) do
		local cleaned = trimString(val)
		if cleaned ~= "" then
			payloadDecor[key] = string.sub(cleaned, 1, MAX_DECOR_VALUE_LEN)
		end
	end

	isBusy = true
	setStatus("Menyimpan pengaturan loker...", "info")
	local ok, res = RemoteInvokeHelper.invokeWithTimeout(
		remotesRef.SaveLockerConfig,
		10,
		draftThemeId,
		payloadDecor
	)
	isBusy = false

	if not ok or type(res) ~= "table" then
		setStatus("Gagal terhubung ke server loker. Coba lagi.", "err")
		return
	end

	if res.locker ~= nil then
		applyLockerSnapshot(res.locker, true)
	end

	local msg = if type(res.message) == "string" and res.message ~= ""
		then res.message
		else (if res.ok == true then "Loker tersimpan!" else "Gagal menyimpan loker.")
	setStatus(msg, if res.ok == true then "ok" else "err")
	renderActiveTab()
end

local function handleCosmeticAction(item: Config.CosmeticItemDef): ()
	if isBusy then
		return
	end
	local owned = isCosmeticOwned(item)
	local equipped = isCosmeticEquipped(item)
	if equipped then
		setStatus(string.format("%s sedang dipakai.", item.label), "info")
		return
	end

	local remote = if owned then remotesRef.EquipCosmetic else remotesRef.BuyCosmetic
	if remotesRef == nil or remote == nil then
		setStatus("Layanan kosmetik belum tersedia.", "err")
		return
	end

	isBusy = true
	local actionVerb = if owned then "Memasang" else "Membeli"
	setStatus(string.format("%s %s...", actionVerb, item.label), "info")

	local ok, res = RemoteInvokeHelper.invokeWithTimeout(remote, 10, item.id)
	isBusy = false

	if not ok or type(res) ~= "table" then
		setStatus("Gagal memproses kosmetik. Coba lagi.", "err")
		return
	end

	if type(res.profile) == "table" then
		profileV2 = res.profile :: Types.ProfileV2
		if item.category == "theme" and res.ok == true then
			lockerState.theme = item.id
			draftThemeId = item.id
		end
	end
	if res.economy ~= nil then
		applyEconomySnapshot(res.economy)
	end

	local msg = if type(res.message) == "string" and res.message ~= ""
		then res.message
		else (if res.ok == true then "Berhasil diperbarui!" else "Gagal memproses item.")
	setStatus(msg, if res.ok == true then "ok" else "err")
	renderActiveTab()
end

local function handleSavePreset(): ()
	if isBusy then
		return
	end
	local cleanName = trimString(draftPresetName)
	if #cleanName < 1 or #cleanName > MAX_PRESET_NAME_LEN then
		setStatus(
			string.format("Nama preset harus 1 sampai %d karakter.", MAX_PRESET_NAME_LEN),
			"err"
		)
		return
	end
	if remotesRef == nil or remotesRef.SaveUniformPreset == nil then
		setStatus("Layanan preset belum tersedia.", "err")
		return
	end

	local currentUniform = lockerState.equippedUniform or DEFAULT_UNIFORM_ID
	local currentCosmetics = getEquippedCosmetics()

	isBusy = true
	setStatus(string.format("Menyimpan preset '%s'...", cleanName), "info")
	local ok, res = RemoteInvokeHelper.invokeWithTimeout(
		remotesRef.SaveUniformPreset,
		10,
		cleanName,
		currentUniform,
		currentCosmetics
	)
	isBusy = false

	if not ok or type(res) ~= "table" then
		setStatus("Gagal menyimpan preset. Coba lagi.", "err")
		return
	end

	if type(res.presets) == "table" and profileV2 ~= nil then
		profileV2.uniformPresets = res.presets
	end
	if res.ok == true then
		draftPresetName = ""
	end

	local msg = if type(res.message) == "string" and res.message ~= ""
		then res.message
		else (if res.ok == true then "Preset tersimpan!" else "Gagal menyimpan preset.")
	setStatus(msg, if res.ok == true then "ok" else "err")
	renderActiveTab()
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

local function renderLokerTab(scroll: ScrollingFrame): ()
	-- Identity & trophies summary card
	local infoCard = makeCard(scroll, "LockerInfoCard", 1)
	local slotText = if lockerState.slotIndex > 0
		then string.format("Loker #%d", lockerState.slotIndex)
		else "Loker Belum Terpasang"
	makeSectionTitle(
		infoCard,
		string.format("%s  •  Pemilik: %s", slotText, lockerState.ownerName),
		1
	)

	local uniformInfo = Instance.new("TextLabel")
	uniformInfo.LayoutOrder = 2
	uniformInfo.Size = UDim2.fromScale(1, 0)
	uniformInfo.AutomaticSize = Enum.AutomaticSize.Y
	uniformInfo.BackgroundTransparency = 1
	uniformInfo.Font = Enum.Font.Gotham
	uniformInfo.TextSize = 13
	uniformInfo.TextColor3 = Colors.Muted
	uniformInfo.TextXAlignment = Enum.TextXAlignment.Left
	uniformInfo.Text = string.format(
		"Seragam aktif: %s",
		getUniformLabel(lockerState.equippedUniform)
	)
	uniformInfo.Parent = infoCard

	local trophyWrap = Instance.new("Frame")
	trophyWrap.LayoutOrder = 3
	trophyWrap.Size = UDim2.fromScale(1, 0)
	trophyWrap.AutomaticSize = Enum.AutomaticSize.Y
	trophyWrap.BackgroundTransparency = 1
	trophyWrap.Parent = infoCard

	local trophyLayout = Instance.new("UIListLayout")
	trophyLayout.FillDirection = Enum.FillDirection.Horizontal
	trophyLayout.Wraps = true
	trophyLayout.Padding = UDim.new(0, 6)
	trophyLayout.Parent = trophyWrap

	local trophies = lockerState.trophyIds
	if #trophies == 0 then
		makeChip(trophyWrap, "Belum ada piala", Colors.SurfaceSoft, Colors.Muted, 1)
	else
		for idx, trophyId in ipairs(trophies) do
			makeChip(
				trophyWrap,
				string.format("Piala: %s", trophyId),
				Colors.GoldBg,
				Colors.GoldText,
				idx
			)
		end
	end

	-- Theme selector card
	local themeCard = makeCard(scroll, "ThemeSelectorCard", 2)
	makeSectionTitle(themeCard, "Tema Warna Loker", 1)

	local themeRow = Instance.new("Frame")
	themeRow.LayoutOrder = 2
	themeRow.Size = UDim2.fromScale(1, 0)
	themeRow.AutomaticSize = Enum.AutomaticSize.Y
	themeRow.BackgroundTransparency = 1
	themeRow.Parent = themeCard

	local themeLayout = Instance.new("UIListLayout")
	themeLayout.FillDirection = Enum.FillDirection.Vertical
	themeLayout.SortOrder = Enum.SortOrder.LayoutOrder
	themeLayout.Padding = UDim.new(0, 6)
	themeLayout.Parent = themeRow

	for idx, theme in ipairs(themeItems) do
		local owned = isCosmeticOwned(theme)
		local selected = draftThemeId == theme.id

		local btn = Instance.new("TextButton")
		btn.Name = "Theme_" .. theme.id
		btn.LayoutOrder = idx
		btn.Size = UDim2.new(1, 0, 0, BUTTON_MIN_HEIGHT)
		btn.BackgroundColor3 = if selected then Colors.InfoBg else Colors.White
		btn.Text = ""
		btn.AutoButtonColor = true
		btn.Parent = themeRow
		addCorner(btn, 10)
		addStroke(
			btn,
			if selected then Colors.Primary else Colors.CardBorder,
			if selected then 2 else 1,
			0
		)
		addPadding(btn, 6, 6, 10, 12)

		local swatch = Instance.new("Frame")
		swatch.AnchorPoint = Vector2.new(0, 0.5)
		swatch.Position = UDim2.fromScale(0, 0.5)
		swatch.Size = UDim2.fromOffset(26, 26)
		swatch.BackgroundColor3 = rgbToColor3(theme.color)
		swatch.BorderSizePixel = 0
		swatch.Parent = btn
		addCorner(swatch, 6)
		addStroke(swatch, rgbToColor3(theme.accent), 2, 0.1)

		local lbl = Instance.new("TextLabel")
		lbl.Position = UDim2.fromOffset(36, 0)
		lbl.Size = UDim2.new(1, -130, 1, 0)
		lbl.BackgroundTransparency = 1
		lbl.Font = Enum.Font.GothamBold
		lbl.TextSize = 13
		lbl.TextColor3 = Colors.Text
		lbl.TextXAlignment = Enum.TextXAlignment.Left
		lbl.Text = theme.label
		lbl.Parent = btn

		local tag = Instance.new("TextLabel")
		tag.AnchorPoint = Vector2.new(1, 0.5)
		tag.Position = UDim2.fromScale(1, 0.5)
		tag.AutomaticSize = Enum.AutomaticSize.X
		tag.Size = UDim2.fromOffset(0, 24)
		tag.BackgroundColor3 = if selected
			then Colors.Primary
			elseif owned then Colors.OkBg
			else Colors.GoldBg
		tag.Font = Enum.Font.GothamBold
		tag.TextSize = 11
		tag.TextColor3 = if selected
			then Colors.White
			elseif owned then Colors.OkText
			else Colors.GoldText
		tag.Text = if selected then "Dipilih" elseif owned then "Dimiliki" else "Beli di Kosmetik"
		tag.Parent = btn
		addCorner(tag, 6)
		addPadding(tag, 0, 0, 8, 8)

		trackViewConn(btn.Activated:Connect(function()
			if not owned then
				setStatus(
					string.format("Beli '%s' dulu di tab Kosmetik (Koin & Bintang).", theme.label),
					"info"
				)
				return
			end
			draftThemeId = theme.id
			renderActiveTab()
		end))
	end

	-- Decor selector card (stiker, poster, tanaman)
	local decorCard = makeCard(scroll, "DecorCard", 3)
	makeSectionTitle(decorCard, "Dekorasi Loker (Stiker, Poster, Tanaman)", 1)

	for slotIdx, slot in ipairs(DECOR_SLOTS) do
		local block = Instance.new("Frame")
		block.Name = "Decor_" .. slot.key
		block.LayoutOrder = slotIdx + 1
		block.Size = UDim2.fromScale(1, 0)
		block.AutomaticSize = Enum.AutomaticSize.Y
		block.BackgroundTransparency = 1
		block.Parent = decorCard

		local blockLayout = Instance.new("UIListLayout")
		blockLayout.FillDirection = Enum.FillDirection.Vertical
		blockLayout.SortOrder = Enum.SortOrder.LayoutOrder
		blockLayout.Padding = UDim.new(0, 5)
		blockLayout.Parent = block

		local fieldLbl = Instance.new("TextLabel")
		fieldLbl.LayoutOrder = 1
		fieldLbl.Size = UDim2.fromScale(1, 0)
		fieldLbl.AutomaticSize = Enum.AutomaticSize.Y
		fieldLbl.BackgroundTransparency = 1
		fieldLbl.Font = Enum.Font.GothamBold
		fieldLbl.TextSize = 12
		fieldLbl.TextColor3 = Colors.Muted
		fieldLbl.TextXAlignment = Enum.TextXAlignment.Left
		fieldLbl.Text = slot.label
		fieldLbl.Parent = block

		local box = Instance.new("TextBox")
		box.LayoutOrder = 2
		box.Size = UDim2.new(1, 0, 0, BUTTON_MIN_HEIGHT)
		box.BackgroundColor3 = Colors.White
		box.ClearTextOnFocus = false
		box.Font = Enum.Font.Gotham
		box.TextSize = 13
		box.TextColor3 = Colors.Text
		box.PlaceholderColor3 = Colors.Muted
		box.PlaceholderText = "Tulis catatan/nama (maks 32 karakter) atau pilih di bawah..."
		box.TextXAlignment = Enum.TextXAlignment.Left
		box.Text = draftDecor[slot.key] or ""
		box.Parent = block
		addCorner(box, 8)
		addStroke(box, Colors.CardBorder, 1, 0)
		addPadding(box, 0, 0, 10, 10)

		trackViewConn(box:GetPropertyChangedSignal("Text"):Connect(function()
			if #box.Text > MAX_DECOR_VALUE_LEN then
				box.Text = string.sub(box.Text, 1, MAX_DECOR_VALUE_LEN)
			end
			draftDecor[slot.key] = box.Text
		end))

		local presetRow = Instance.new("Frame")
		presetRow.LayoutOrder = 3
		presetRow.Size = UDim2.fromScale(1, 0)
		presetRow.AutomaticSize = Enum.AutomaticSize.Y
		presetRow.BackgroundTransparency = 1
		presetRow.Parent = block

		local presetLayout = Instance.new("UIListLayout")
		presetLayout.FillDirection = Enum.FillDirection.Horizontal
		presetLayout.Wraps = true
		presetLayout.Padding = UDim.new(0, 6)
		presetLayout.Parent = presetRow

		for pIdx, presetVal in ipairs(slot.presets) do
			local isChosen = (draftDecor[slot.key] or "") == presetVal
			local chipBtn = Instance.new("TextButton")
			chipBtn.LayoutOrder = pIdx
			chipBtn.AutomaticSize = Enum.AutomaticSize.X
			chipBtn.Size = UDim2.fromOffset(0, BUTTON_MIN_HEIGHT)
			chipBtn.BackgroundColor3 = if isChosen then Colors.Teal else Colors.SurfaceSoft
			chipBtn.Font = Enum.Font.GothamMedium
			chipBtn.TextSize = 12
			chipBtn.TextColor3 = if isChosen then Colors.White else Colors.Text
			chipBtn.Text = if presetVal == "" then "Kosong" else presetVal
			chipBtn.AutoButtonColor = true
			chipBtn.Parent = presetRow
			addCorner(chipBtn, 8)
			addPadding(chipBtn, 0, 0, 10, 10)

			trackViewConn(chipBtn.Activated:Connect(function()
				draftDecor[slot.key] = presetVal
				renderActiveTab()
			end))
		end
	end

	-- Save button
	local saveBtn = Instance.new("TextButton")
	saveBtn.Name = "SaveLockerButton"
	saveBtn.LayoutOrder = 4
	saveBtn.Size = UDim2.new(1, 0, 0, BUTTON_MIN_HEIGHT + 2)
	saveBtn.BackgroundColor3 = Colors.Success
	saveBtn.Font = Enum.Font.GothamBold
	saveBtn.TextSize = 15
	saveBtn.TextColor3 = Colors.White
	saveBtn.Text = "Simpan Pengaturan Loker"
	saveBtn.AutoButtonColor = true
	saveBtn.Parent = scroll
	addCorner(saveBtn, 10)

	trackViewConn(saveBtn.Activated:Connect(function()
		handleSaveLocker()
	end))
end

local function formatItemPrice(item: Config.CosmeticItemDef): string
	if isItemFree(item) then
		return "Gratis"
	end
	local parts: { string } = {}
	if item.coinPrice > 0 then
		table.insert(parts, string.format("%d Koin", item.coinPrice))
	end
	if item.starPrice > 0 then
		table.insert(parts, string.format("%d Bintang", item.starPrice))
	end
	return table.concat(parts, " + ")
end

local function renderKosmetikTab(scroll: ScrollingFrame): ()
	local noteCard = makeCard(scroll, "CosmeticNoteCard", 1)
	makeSectionTitle(
		noteCard,
		string.format(
			"Katalog Kosmetik (%d item) — 100%% Koin & Bintang Disiplin",
			#Config.COSMETIC_CATALOG
		),
		1
	)

	for idx, item in ipairs(Config.COSMETIC_CATALOG) do
		local owned = isCosmeticOwned(item)
		local equipped = isCosmeticEquipped(item)
		local catLabel = CATEGORY_LABELS[item.category] or item.category

		local row = Instance.new("Frame")
		row.Name = "Cosmetic_" .. item.id
		row.LayoutOrder = idx + 1
		row.Size = UDim2.new(1, 0, 0, 72)
		row.BackgroundColor3 = Colors.CreamCard
		row.BorderSizePixel = 0
		row.Parent = scroll
		addCorner(row, 10)
		addStroke(
			row,
			if equipped then Colors.Teal else Colors.CardBorder,
			if equipped then 2 else 1,
			0
		)
		addPadding(row, 10, 10, 12, 12)

		local swatch = Instance.new("Frame")
		swatch.AnchorPoint = Vector2.new(0, 0.5)
		swatch.Position = UDim2.fromScale(0, 0.5)
		swatch.Size = UDim2.fromOffset(44, 44)
		swatch.BackgroundColor3 = rgbToColor3(item.color)
		swatch.BorderSizePixel = 0
		swatch.Parent = row
		addCorner(swatch, 10)
		addStroke(swatch, rgbToColor3(item.accent), 3, 0.05)

		local info = Instance.new("Frame")
		info.Position = UDim2.fromOffset(56, 0)
		info.Size = UDim2.new(1, -182, 1, 0)
		info.BackgroundTransparency = 1
		info.Parent = row

		local title = Instance.new("TextLabel")
		title.Size = UDim2.new(1, 0, 0, 24)
		title.BackgroundTransparency = 1
		title.Font = Enum.Font.GothamBold
		title.TextSize = 14
		title.TextColor3 = Colors.Text
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextTruncate = Enum.TextTruncate.AtEnd
		title.Text = item.label
		title.Parent = info

		local stateText = if equipped
			then string.format("%s • Sedang Dipakai", catLabel)
			elseif owned then string.format("%s • Dimiliki", catLabel)
			else string.format("%s • %s", catLabel, formatItemPrice(item))

		local sub = Instance.new("TextLabel")
		sub.Position = UDim2.fromOffset(0, 24)
		sub.Size = UDim2.new(1, 0, 0, 22)
		sub.BackgroundTransparency = 1
		sub.Font = Enum.Font.GothamMedium
		sub.TextSize = 12
		sub.TextColor3 = if equipped
			then Colors.SuccessDark
			elseif owned then Colors.Muted
			else Colors.GoldText
		sub.TextXAlignment = Enum.TextXAlignment.Left
		sub.Text = stateText
		sub.Parent = info

		local btn = Instance.new("TextButton")
		btn.Name = "ActionButton"
		btn.AnchorPoint = Vector2.new(1, 0.5)
		btn.Position = UDim2.fromScale(1, 0.5)
		btn.Size = UDim2.fromOffset(118, BUTTON_MIN_HEIGHT)
		btn.Font = Enum.Font.GothamBold
		btn.TextSize = 13
		btn.AutoButtonColor = not equipped
		btn.Parent = row
		addCorner(btn, 8)

		if equipped then
			btn.BackgroundColor3 = Colors.OkBg
			btn.TextColor3 = Colors.OkText
			btn.Text = "Dipakai"
		elseif owned then
			btn.BackgroundColor3 = Colors.Teal
			btn.TextColor3 = Colors.White
			btn.Text = "Pakai"
		else
			btn.BackgroundColor3 = Colors.GoldBg
			btn.TextColor3 = Colors.GoldText
			btn.Text = "Beli"
			addStroke(btn, Colors.Gold, 1, 0.25)
		end

		trackViewConn(btn.Activated:Connect(function()
			handleCosmeticAction(item)
		end))
	end
end

local function formatCosmeticsSummary(cosmeticsMap: { [string]: string }?): string
	if type(cosmeticsMap) ~= "table" then
		return "Tanpa kosmetik tambahan"
	end
	local parts: { string } = {}
	for cat, cosId in pairs(cosmeticsMap) do
		if type(cat) == "string" and type(cosId) == "string" and cosId ~= "" then
			table.insert(parts, getCosmeticLabel(cosId))
		end
	end
	table.sort(parts)
	if #parts == 0 then
		return "Tanpa kosmetik tambahan"
	end
	return table.concat(parts, ", ")
end

local function renderPresetTab(scroll: ScrollingFrame): ()
	local currentCard = makeCard(scroll, "CurrentLoadoutCard", 1)
	makeSectionTitle(currentCard, "Simpan Penampilan Saat Ini sebagai Preset", 1)

	local summary = Instance.new("TextLabel")
	summary.LayoutOrder = 2
	summary.Size = UDim2.fromScale(1, 0)
	summary.AutomaticSize = Enum.AutomaticSize.Y
	summary.BackgroundTransparency = 1
	summary.Font = Enum.Font.Gotham
	summary.TextSize = 13
	summary.TextColor3 = Colors.Muted
	summary.TextXAlignment = Enum.TextXAlignment.Left
	summary.TextWrapped = true
	summary.Text = string.format(
		"Seragam: %s\nKosmetik: %s",
		getUniformLabel(lockerState.equippedUniform),
		formatCosmeticsSummary(getEquippedCosmetics())
	)
	summary.Parent = currentCard

	local nameBox = Instance.new("TextBox")
	nameBox.Name = "PresetNameBox"
	nameBox.LayoutOrder = 3
	nameBox.Size = UDim2.new(1, 0, 0, BUTTON_MIN_HEIGHT)
	nameBox.BackgroundColor3 = Colors.White
	nameBox.ClearTextOnFocus = false
	nameBox.Font = Enum.Font.Gotham
	nameBox.TextSize = 14
	nameBox.TextColor3 = Colors.Text
	nameBox.PlaceholderColor3 = Colors.Muted
	nameBox.PlaceholderText = "Nama preset (1–24 karakter), mis. Upacara Senin"
	nameBox.TextXAlignment = Enum.TextXAlignment.Left
	nameBox.Text = draftPresetName
	nameBox.Parent = currentCard
	addCorner(nameBox, 8)
	addStroke(nameBox, Colors.CardBorder, 1, 0)
	addPadding(nameBox, 0, 0, 12, 12)

	local counterLbl = Instance.new("TextLabel")
	counterLbl.LayoutOrder = 4
	counterLbl.Size = UDim2.fromScale(1, 0)
	counterLbl.AutomaticSize = Enum.AutomaticSize.Y
	counterLbl.BackgroundTransparency = 1
	counterLbl.Font = Enum.Font.Gotham
	counterLbl.TextSize = 11
	counterLbl.TextColor3 = Colors.Muted
	counterLbl.TextXAlignment = Enum.TextXAlignment.Right
	counterLbl.Text = string.format("%d / %d karakter", #draftPresetName, MAX_PRESET_NAME_LEN)
	counterLbl.Parent = currentCard

	trackViewConn(nameBox:GetPropertyChangedSignal("Text"):Connect(function()
		if #nameBox.Text > MAX_PRESET_NAME_LEN then
			nameBox.Text = string.sub(nameBox.Text, 1, MAX_PRESET_NAME_LEN)
		end
		draftPresetName = nameBox.Text
		counterLbl.Text = string.format("%d / %d karakter", #draftPresetName, MAX_PRESET_NAME_LEN)
	end))

	local saveBtn = Instance.new("TextButton")
	saveBtn.Name = "SavePresetButton"
	saveBtn.LayoutOrder = 5
	saveBtn.Size = UDim2.new(1, 0, 0, BUTTON_MIN_HEIGHT)
	saveBtn.BackgroundColor3 = Colors.Primary
	saveBtn.Font = Enum.Font.GothamBold
	saveBtn.TextSize = 14
	saveBtn.TextColor3 = Colors.White
	saveBtn.Text = "Simpan Preset"
	saveBtn.AutoButtonColor = true
	saveBtn.Parent = currentCard
	addCorner(saveBtn, 10)

	trackViewConn(saveBtn.Activated:Connect(function()
		handleSavePreset()
	end))

	local presets = if profileV2 ~= nil and type(profileV2.uniformPresets) == "table"
		then profileV2.uniformPresets
		else {}
	local presetNames: { string } = {}
	for name in pairs(presets) do
		if type(name) == "string" then
			table.insert(presetNames, name)
		end
	end
	table.sort(presetNames)

	local listCard = makeCard(scroll, "SavedPresetsCard", 2)
	makeSectionTitle(
		listCard,
		string.format("Preset Tersimpan (%d / %d)", countMapEntries(presets), MAX_PRESETS),
		1
	)

	if #presetNames == 0 then
		local emptyLbl = Instance.new("TextLabel")
		emptyLbl.LayoutOrder = 2
		emptyLbl.Size = UDim2.fromScale(1, 0)
		emptyLbl.AutomaticSize = Enum.AutomaticSize.Y
		emptyLbl.BackgroundTransparency = 1
		emptyLbl.Font = Enum.Font.Gotham
		emptyLbl.TextSize = 13
		emptyLbl.TextColor3 = Colors.Muted
		emptyLbl.TextXAlignment = Enum.TextXAlignment.Left
		emptyLbl.Text = "Belum ada preset tersimpan. Tulis nama preset di atas lalu klik Simpan."
		emptyLbl.Parent = listCard
	else
		for idx, pName in ipairs(presetNames) do
			local entry = presets[pName]
			local row = Instance.new("Frame")
			row.LayoutOrder = idx + 1
			row.Size = UDim2.fromScale(1, 0)
			row.AutomaticSize = Enum.AutomaticSize.Y
			row.BackgroundColor3 = Colors.White
			row.BorderSizePixel = 0
			row.Parent = listCard
			addCorner(row, 8)
			addStroke(row, Colors.CardBorder, 1, 0.15)
			addPadding(row, 8, 8, 12, 12)

			local rLayout = Instance.new("UIListLayout")
			rLayout.FillDirection = Enum.FillDirection.Vertical
			rLayout.Padding = UDim.new(0, 3)
			rLayout.Parent = row

			local title = Instance.new("TextLabel")
			title.Size = UDim2.fromScale(1, 0)
			title.AutomaticSize = Enum.AutomaticSize.Y
			title.BackgroundTransparency = 1
			title.Font = Enum.Font.GothamBold
			title.TextSize = 13
			title.TextColor3 = Colors.Text
			title.TextXAlignment = Enum.TextXAlignment.Left
			title.Text = pName
			title.Parent = row

			local uLabel = if type(entry) == "table" and type(entry.uniformId) == "string"
				then getUniformLabel(entry.uniformId)
				else "-"
			local cMap = if type(entry) == "table" then entry.cosmetics else nil
			local detail = Instance.new("TextLabel")
			detail.Size = UDim2.fromScale(1, 0)
			detail.AutomaticSize = Enum.AutomaticSize.Y
			detail.BackgroundTransparency = 1
			detail.Font = Enum.Font.Gotham
			detail.TextSize = 12
			detail.TextColor3 = Colors.Muted
			detail.TextXAlignment = Enum.TextXAlignment.Left
			detail.TextWrapped = true
			detail.Text = string.format("%s • %s", uLabel, formatCosmeticsSummary(cMap))
			detail.Parent = row
		end
	end
end

renderActiveTab = function()
	local scroll = contentScroll
	if not scroll then
		return
	end
	clearContent()
	if activeTab == "loker" then
		renderLokerTab(scroll)
	elseif activeTab == "kosmetik" then
		renderKosmetikTab(scroll)
	else
		renderPresetTab(scroll)
	end
	scroll.CanvasPosition = Vector2.zero
end

local function switchTab(tab: LockerTab): ()
	activeTab = tab
	updateTabStyles()
	setStatus("", "info")
	renderActiveTab()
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
	screenGui.DisplayOrder = 22
	screenGui.IgnoreGuiInset = false
	screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	screenGui.Parent = playerGui

	if showToggleButton then
		local toggleBtn = Instance.new("TextButton")
		toggleBtn.Name = "LockerToggleButton"
		toggleBtn.Position = UDim2.fromScale(0.02, 0.12)
		toggleBtn.Size = UDim2.fromOffset(112, BUTTON_MIN_HEIGHT)
		toggleBtn.BackgroundColor3 = Colors.Primary
		toggleBtn.Font = Enum.Font.GothamBold
		toggleBtn.TextSize = 13
		toggleBtn.TextColor3 = Colors.White
		toggleBtn.Text = "Loker Siswa"
		toggleBtn.AutoButtonColor = true
		toggleBtn.Parent = screenGui
		addCorner(toggleBtn, 10)
		addStroke(toggleBtn, Colors.TealLight, 1.5, 0.25)

		trackConn(toggleBtn.Activated:Connect(function()
			LockerUI.toggle()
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
		LockerUI.close()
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
	constraint.MinSize = Vector2.new(300, 360)
	constraint.MaxSize = Vector2.new(680, 620)
	constraint.Parent = panel

	-- Header
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 80)
	header.BackgroundColor3 = Colors.PrimaryDark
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
	titleLbl.Text = "Loker & Kosmetik Siswa"
	titleLbl.Parent = header

	local balRow = Instance.new("Frame")
	balRow.Position = UDim2.fromOffset(0, 32)
	balRow.Size = UDim2.new(1, -56, 0, 28)
	balRow.BackgroundTransparency = 1
	balRow.Parent = header

	local balLayout = Instance.new("UIListLayout")
	balLayout.FillDirection = Enum.FillDirection.Horizontal
	balLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	balLayout.Padding = UDim.new(0, 8)
	balLayout.Parent = balRow

	local cChip = makeChip(balRow, "Koin: 0", Colors.GoldBg, Colors.GoldText, 1)
	cChip.Visible = false
	local sChip = makeChip(balRow, "Bintang: 0", Colors.InfoBg, Colors.InfoText, 2)
	sChip.Visible = false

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
		LockerUI.close()
	end))

	-- Body
	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Position = UDim2.fromOffset(0, 80)
	body.Size = UDim2.new(1, 0, 1, -80)
	body.BackgroundTransparency = 1
	body.Parent = panel
	addPadding(body, 12, 12, 14, 14)

	local bodyLayout = Instance.new("UIListLayout")
	bodyLayout.FillDirection = Enum.FillDirection.Vertical
	bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
	bodyLayout.Padding = UDim.new(0, 10)
	bodyLayout.Parent = body

	-- Tab Bar
	local tabBar = Instance.new("Frame")
	tabBar.Name = "TabBar"
	tabBar.LayoutOrder = 1
	tabBar.Size = UDim2.new(1, 0, 0, BUTTON_MIN_HEIGHT)
	tabBar.BackgroundTransparency = 1
	tabBar.Parent = body

	local tabLayout = Instance.new("UIListLayout")
	tabLayout.FillDirection = Enum.FillDirection.Horizontal
	tabLayout.HorizontalFlex = Enum.UIFlexAlignment.Fill
	tabLayout.Padding = UDim.new(0, 8)
	tabLayout.Parent = tabBar

	local tabs: { { id: LockerTab, label: string } } = {
		{ id = "loker", label = "Loker" },
		{ id = "kosmetik", label = "Kosmetik" },
		{ id = "preset", label = "Preset" },
	}
	table.clear(tabButtons)
	for _, tabDef in ipairs(tabs) do
		local tBtn = Instance.new("TextButton")
		tBtn.Name = "Tab_" .. tabDef.id
		tBtn.Size = UDim2.fromScale(0.32, 1)
		tBtn.Font = Enum.Font.GothamBold
		tBtn.TextSize = 14
		tBtn.Text = tabDef.label
		tBtn.AutoButtonColor = true
		tBtn.Parent = tabBar
		addCorner(tBtn, 10)
		tabButtons[tabDef.id] = tBtn

		trackConn(tBtn.Activated:Connect(function()
			switchTab(tabDef.id)
		end))
	end

	-- Inline status banner
	local banner = Instance.new("TextLabel")
	banner.Name = "StatusBanner"
	banner.LayoutOrder = 2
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

	-- Scrollable content
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ContentScroll"
	scroll.LayoutOrder = 3
	scroll.Size = UDim2.fromScale(1, 0.78)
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
				LockerUI.close()
			end
		end)
	)

	trackConn(screenGui.Destroying:Connect(function()
		clearAllConnections()
		gui = nil
		backdrop = nil
		statusBanner = nil
		contentScroll = nil
		coinsChip = nil
		starsChip = nil
		table.clear(tabButtons)
		isOpen = false
		isBusy = false
		initialized = false
	end))

	backdrop = modalBackdrop
	statusBanner = banner
	contentScroll = scroll
	coinsChip = cChip
	starsChip = sChip

	updateBalanceChips()
	updateTabStyles()
	return screenGui
end

function LockerUI.init(remotes: any, opts: any?): ()
	remotesRef = remotes
	if type(opts) == "table" and type(opts.showToggleButton) == "boolean" then
		showToggleButton = opts.showToggleButton
	end
	if initialized and gui and gui.Parent then
		return
	end
	initialized = true
	gui = buildGui()
end

function LockerUI.open(): ()
	if not initialized or not gui or not gui.Parent then
		LockerUI.init(remotesRef, nil)
	end
	isOpen = true
	if backdrop then
		backdrop.Visible = true
	end
	setStatus("", "info")
	updateTabStyles()
	renderActiveTab()
	task.spawn(fetchAllState, true)
end

function LockerUI.close(): ()
	isOpen = false
	if backdrop then
		backdrop.Visible = false
	end
	setStatus("", "info")
end

function LockerUI.toggle(): ()
	if isOpen then
		LockerUI.close()
	else
		LockerUI.open()
	end
end

return LockerUI
